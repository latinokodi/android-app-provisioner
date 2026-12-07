#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Resolve a download for one app, using a pinned URL first and falling back to
    the vendor's release index when that URL is dead.

.DESCRIPTION
    The registry carries, per app, a map of known-good direct URLs keyed by ABI.
    That is the primary path: fast, pinned, hash-checked, and it works even when a
    vendor's API is rate-limited or their index page changes shape.

    Dead links are a fact of life though — a vendor re-cuts a release, a filename
    embeds a version, a repo moves. So the fallback is not an afterthought, it is
    step two of a documented order:

      1. pinned URL for the device ABI      (registry `urls:`)
      2. if that 404s or hashes wrong       (registry `resolve:` recipe)
      3. verify ABI + hash before install   (always)

    The output is a plan — URL, expected hash, expected size — which
    apk-download.ps1 then consumes. Nothing here installs.

.PARAMETER App
    Registry id, e.g. kodi, cromite, couch-tv.

.PARAMETER Abi
    Device ABI list, most-preferred first. Pass the output of
    `adb shell getprop ro.product.cpu.abilist`, or a single value.
    Defaults to 'universal' when omitted, which matches apps that ship one APK.

.PARAMETER AllowFallback
    When the pinned URL is dead, run the app's `resolve` recipe. On by default —
    pass -NoFallback to see only the pinned answer.

.PARAMETER All
    Print the plan for every app in the registry, for a given -Abi.

.PARAMETER Json
    Emit the plan as JSON.

.EXAMPLE
    .\resolve-app.ps1 -App kodi -Abi x86_64,x86

.EXAMPLE
    $abi = (.\adb.ps1 -Action prop -Prop ro.product.cpu.abilist) -split ','
    .\resolve-app.ps1 -App cromite -Abi $abi -Json

.EXAMPLE
    .\resolve-app.ps1 -All -Abi arm64-v8a,armeabi-v7a
#>
[CmdletBinding()]
param(
    [string]$App,
    [string[]]$Abi,
    [switch]$All,
    [switch]$NoFallback,
    [switch]$Json,
    [string]$Registry = (Join-Path $PSScriptRoot '..' 'reference' 'registry' 'apps.yaml')
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Registry)) { throw "Registry not found: $Registry" }

# One registry reader, shared. It used to be extracted from gen-docs.ps1 by string
# search, which broke silently the moment that file was reordered.
. (Join-Path $PSScriptRoot 'lib' 'registry.ps1')

$RegistryPath = Get-RegistryPath -Override $Registry
try {
    $doc = Read-AppRegistry -Path $RegistryPath
} catch {
    # Report the cause, not a PowerShell stack trace: an agent reading this needs
    # one actionable line, not a call-site dump.
    Write-Host "Cannot read the app registry: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "  file: $RegistryPath" -ForegroundColor DarkGray
    Write-Host "  fix : correct reference/registry/apps.yaml, then run .\scripts\gen-docs.ps1" -ForegroundColor DarkGray
    exit 1
}
$apps = @($doc['apps'])
if (-not $All -and -not $App) { throw 'Pass -App <id> or -All.' }
. (Join-Path $PSScriptRoot 'lib' 'http.ps1')


# Device ABI preference order.
#
# Add the compatibility fallbacks a real device implies: an x86_64 device runs
# 32-bit x86, and an arm64 device runs armeabi-v7a. Without this, a device that
# reports only x86_64 misses Kodi's pin entirely and falls through to the slower
# vendor path for no reason.
if (-not $Abi -or $Abi.Count -eq 0) { $Abi = @('universal') }
$abiOrder = @($Abi | ForEach-Object { $_.Trim() } | Where-Object { $_ })

if ($abiOrder -contains 'x86_64' -and $abiOrder -notcontains 'x86') {
    $abiOrder = $abiOrder | ForEach-Object { if ($_ -eq 'x86_64') { @('x86_64', 'x86') } else { $_ } }
}
if ($abiOrder -contains 'arm64-v8a' -and $abiOrder -notcontains 'armeabi-v7a') {
    $abiOrder = $abiOrder | ForEach-Object { if ($_ -eq 'arm64-v8a') { @('arm64-v8a', 'armeabi-v7a') } else { $_ } }
}
$abiOrder = @($abiOrder)
if ($abiOrder -notcontains 'universal') { $abiOrder += 'universal' }

function Resolve-PinnedUrl {
    param($AppEntry, [string[]]$Order)

    $urls = $AppEntry['urls']
    if (-not $urls) { return $null }

    foreach ($a in $Order) {
        if (-not $urls.Contains($a)) { continue }
        $entry = $urls[$a]
        if (-not $entry -or -not $entry['url']) { continue }
        return [pscustomobject]@{
            Abi     = $a
            Url     = $entry['url']
            Sha256  = $entry['sha256']
            SizeMB  = $entry['sizeMB']
            Version = $entry['version']
            Source  = 'pinned'
            VendorChecksums = $entry['vendorChecksums']
        }
    }
    return $null
}

function Resolve-FromVendor {
    <#
        Step two. The recipe in the registry is prose, because every vendor's
        index is shaped differently; these are the three shapes that cover every
        app in the toolkit. When a recipe needs something more exotic than this,
        the registry says so in `notes` and the agent reads it.
    #>
    param($AppEntry, [string[]]$Order)

    $channel = $AppEntry['channel']
    $pkg = $AppEntry['package']
    $resolved = $null

    switch ($channel) {
        'github' {
            $repo = $AppEntry['github']
            if (-not $repo) {
                # Derive from the first pinned URL: github.com/<o>/<r>/releases/...
                $firstUrl = (@($AppEntry['urls'].Values) | Where-Object { $_['url'] } |
                             ForEach-Object { $_['url'] } | Select-Object -First 1)
                if ($firstUrl -match '^https://github\.com/(?<o>[^/]+)/(?<r>[^/]+)/releases') {
                    $repo = "$($Matches['o'])/$($Matches['r'])"
                }
            }
            if (-not $repo) { return $null }

            try {
                $rel = Invoke-RestMethod "https://api.github.com/repos/$repo/releases?per_page=8" `
                         -Headers @{ 'User-Agent' = 'android-app-provisioner' } -TimeoutSec 30
                # Stable first; only fall to a prerelease if there is no stable.
                $pick = @($rel | Where-Object { -not $_.prerelease }) | Select-Object -First 1
                if (-not $pick) { $pick = $rel | Select-Object -First 1 }
                if (-not $pick) { return $null }

                $assets = @($pick.assets | Where-Object { $_.name -like '*.apk' })
                $asset = $null
                foreach ($a in $Order) {
                    $asset = $assets | Where-Object { $_.name -match "(^|[-_])$([regex]::Escape($a))([-_.]|$)" } |
                             Select-Object -First 1
                    if ($asset) { break }
                }
                if (-not $asset) { $asset = $assets | Select-Object -First 1 }
                if (-not $asset) { return $null }

                $resolved = [pscustomobject]@{
                    Abi     = $Order[0]
                    Url     = $asset.browser_download_url
                    Sha256  = $null
                    SizeMB  = [math]::Round($asset.size / 1MB, 2)
                    Version = $pick.tag_name
                    Source  = "vendor-api ($repo@$($pick.tag_name))"
                    VendorChecksums = $null
                }
            } catch { return $null }
        }

        'f-droid' {
            if (-not $pkg) { return $null }
            try {
                $meta = Invoke-RestMethod "https://f-droid.org/api/v1/packages/$pkg" -TimeoutSec 30
                if (-not $meta.suggestedVersionCode) { return $null }
                $resolved = [pscustomobject]@{
                    Abi     = 'universal'
                    Url     = "https://f-droid.org/repo/${pkg}_$($meta.suggestedVersionCode).apk"
                    Sha256  = $null
                    SizeMB  = $null
                    Version = (@($meta.packages) | Where-Object { $_.versionCode -eq $meta.suggestedVersionCode } |
                               Select-Object -First 1).versionName
                    Source  = "f-droid-api (versionCode $($meta.suggestedVersionCode))"
                    VendorChecksums = $null
                }
            } catch { return $null }
        }

        'vendor' {
            # A vendor index is scraped, which is fragile by nature. Do the one case
            # that is written down: Kodi's mirror, which is a plain directory listing.
            if ($AppEntry['id'] -eq 'kodi') {
                try {
                    $archDir = @{ 'x86' = 'x86'; 'x86_64' = 'x86'; 'arm64-v8a' = 'arm64-v8a'; 'armeabi-v7a' = 'arm' }
                    $arch = $null
                    foreach ($a in $Order) { if ($archDir.ContainsKey($a)) { $arch = $archDir[$a]; break } }
                    if ($arch) {
                        $page = Invoke-WebRequest "https://mirrors.kodi.tv/releases/android/$arch/" -UseBasicParsing -TimeoutSec 30
                        $cand = $page.Links.href | Where-Object { $_ -match '^kodi-[\d.]+-[A-Za-z]+-' + $arch + '\.apk$' } |
                                Sort-Object { [version](($_ -split '-')[1]) } -Descending | Select-Object -First 1
                        if ($cand) {
                            $resolved = [pscustomobject]@{
                                Abi     = $Order[0]
                                Url     = "https://mirrors.kodi.tv/releases/android/$arch/$cand"
                                Sha256  = $null
                                SizeMB  = $null
                                Version = ($cand -split '-')[1]
                                Source  = 'vendor-index (kodi mirror)'
                                VendorChecksums = $null
                            }
                        }
                    }
                } catch { return $null }
            }
        }
    }

    return $resolved
}

$wanted = if ($All) { $apps } else {
    $hit = $apps | Where-Object { $_['id'] -eq $App -or $_['package'] -eq $App -or $_['name'] -eq $App }
    if (-not $hit) { throw "No app '$App' in the registry. Try -All, or check reference/app-index.md." }
    @($hit)
}

# --- pass 1: pick a candidate per app, no network yet ----------------------
$candidates = foreach ($a in $wanted) {
    $pinned = Resolve-PinnedUrl -AppEntry $a -Order $abiOrder
    [pscustomobject]@{
        App    = $a
        Pinned = $pinned
    }
}
$candidates = @($candidates)

# --- pass 2: check every distinct pinned URL in one concurrent batch -------
$urlsToCheck = @($candidates | Where-Object { $_.Pinned } | ForEach-Object { $_.Pinned.Url })
$alive = Test-UrlAliveBatch -Urls $urlsToCheck

# --- pass 3: build the plan, consulting the batch result -------------------
$plans = foreach ($c in $candidates) {
    $a = $c.App
    $pinned = $c.Pinned

    $plan = [ordered]@{
        Id      = $a['id']
        Name    = $a['name']
        Package = $a['package']
        Abi     = $null
        Url     = $null
        Sha256  = $null
        # The hash of the pin we had to abandon. Kept so the caller can report
        # "the replacement is byte-identical" or "this is genuinely a new release".
        PreviousSha256 = $null
        SizeMB  = $null
        Version = $null
        Source  = $null
        Status  = 'unresolved'
        Detail  = ''
        VendorChecksums = $null
    }

    if ($pinned) {
        $plan.Abi = $pinned.Abi
        $plan.Url = $pinned.Url
        $plan.Sha256 = $pinned.Sha256
        $plan.SizeMB = $pinned.SizeMB
        $plan.Version = $pinned.Version
        $plan.Source = "pinned ($($pinned.Abi))"
        $plan.VendorChecksums = $pinned.VendorChecksums

        if ($alive[$pinned.Url]) {
            $plan.Status = 'ok'
            $plan.Detail = 'pinned URL answered'

            # An app whose pin is arm64 on an x86_64 device means the app has no
            # x86 build and the emulator will translate it — which for some apps
            # (Bare) crashes at launch while the 32-bit arm build runs. Flag it
            # rather than reporting a bare "ok", and point at the entry's own
            # pin_status, which is where the measured answer lives.
            $abiWarn = $a['abi_warning']
            if ($abiWarn -and $abiOrder -contains 'x86_64' -and $pinned.Abi -in @('arm64-v8a', 'armeabi-v7a')) {
                $plan.Detail = "pinned URL answered — WARNING: $abiWarn"
                if ($plan.PSObject.Properties.Name -notcontains 'Warning') {
                    $plan | Add-Member -NotePropertyName Warning -NotePropertyValue $abiWarn
                }
            }

            [pscustomobject]$plan
            continue
        }

        if ($NoFallback) {
            $plan.Status = 'dead'
            $plan.Detail = 'pinned URL is dead (-NoFallback, so no attempt to recover)'
            [pscustomobject]$plan
            continue
        }

        $plan.Detail = 'pinned URL is dead; trying the vendor'
        $plan.PreviousSha256 = $pinned.Sha256
    } else {
        # No pinned URL for this ABI at all - go straight to the recipe.
        $plan.Detail = 'no pinned URL for this ABI'
        if ($NoFallback) {
            [pscustomobject]$plan
            continue
        }
    }

    # --- the slow path, only for apps that actually need it ----------------
    $alt = Resolve-FromVendor -AppEntry $a -Order $abiOrder
    if ($alt) {
        $plan.Abi = $alt.Abi
        $plan.Url = $alt.Url
        $plan.Sha256 = $null          # a new release means a new hash
        $plan.SizeMB = $alt.SizeMB
        $plan.Version = $alt.Version
        $plan.Source = $alt.Source
        $reachable = Test-UrlAlive $alt.Url
        $plan.Status = if ($reachable) { 'recovered' } else { 'unresolved' }
        if ($reachable) {
            $plan.Detail = if ($pinned) {
                'pinned URL dead, vendor index gave a working replacement'
            } else {
                'resolved from the vendor index'
            }
        } else {
            $plan.Detail = 'pinned URL dead and the vendor replacement is also unreachable'
        }
    } else {
        $plan.Status = 'unresolved'
        $plan.Detail = if ($pinned) {
            'pinned URL dead and no vendor fallback applied for this channel'
        } else {
            'no pinned URL for this ABI and no vendor fallback applied'
        }
    }

    [pscustomobject]$plan
}
$plans = @($plans)

if ($Json) {
    $plans | ConvertTo-Json -Depth 4
    exit 0
}

foreach ($p in $plans) {
    $colour = switch ($p.Status) {
        'ok'         { 'Green' }
        'recovered'  { 'Yellow' }
        default      { 'Red' }
    }
    Write-Host "$($p.Name)  [$($p.Status)]" -ForegroundColor $colour
    if ($p.Url) {
        Write-Host "  url     : $($p.Url)" -ForegroundColor DarkGray
        Write-Host "  abi     : $($p.Abi)    version: $(if ($p.Version) { $p.Version } else { '?' })" -ForegroundColor DarkGray
        if ($p.Sha256) { Write-Host "  sha256  : $($p.Sha256)" -ForegroundColor DarkGray }
        else { Write-Host "  sha256  : (unknown - verify after download)" -ForegroundColor Yellow }
        Write-Host "  source  : $($p.Source)" -ForegroundColor DarkGray
    }
    if ($p.Detail) { Write-Host "  detail  : $($p.Detail)" -ForegroundColor DarkGray }
    Write-Host ''
}

$bad = @($plans | Where-Object { $_.Status -in 'dead', 'unresolved' })
if ($bad.Count -gt 0) {
    Write-Host "$($bad.Count) of $($plans.Count) could not be resolved." -ForegroundColor Yellow
    Write-Host 'Next: read the `resolve:` recipe for that app in the registry, or ask the user for the APK.' -ForegroundColor DarkGray
    exit 1
}
exit 0
