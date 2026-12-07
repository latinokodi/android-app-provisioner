#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Regenerate the per-app reference docs from reference/registry/apps.yaml.

.DESCRIPTION
    Two reference files used to duplicate the same per-app facts and had already
    drifted apart (Brave was recorded at 1.100.58 in one file while the cached
    APK was 1.100.59; the quick indexes covered different sets of apps).

    Now reference/registry/apps.yaml is the only place an app is described, and
    this script renders:

      reference/verified-installs.md   - the operational catalogue, per app
      reference/apk-sources.md         - the channel / resolution recipes
      reference/app-index.md           - one table covering every app

    Both generated files carry a DO-NOT-EDIT banner. Running this script twice
    produces identical output, so it is safe in a pre-commit check.

.PARAMETER Registry
    Path to apps.yaml. Defaults to reference/registry/apps.yaml.

.PARAMETER Check
    Do not write; exit 1 if any generated file is out of date. Use in CI.

.EXAMPLE
    .\gen-docs.ps1

.EXAMPLE
    .\gen-docs.ps1 -Check
#>
[CmdletBinding()]
param(
    [string]$Registry = (Join-Path $PSScriptRoot '..' 'reference' 'registry' 'apps.yaml'),
    [switch]$Check
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Registry)) { throw "Registry not found: $Registry" }

# --- registry reader ------------------------------------------------------
# The YAML-subset reader lives in lib/registry.ps1 so resolve-app.ps1 and
# check-urls.ps1 use the same interpretation instead of borrowing this file's
# source text.
. (Join-Path $PSScriptRoot 'lib' 'registry.ps1')
try {
    $doc = Read-AppRegistry -Path $Registry
} catch {
    Write-Host "Cannot read the app registry: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "  fix: correct reference/registry/apps.yaml, then run .\scripts\gen-docs.ps1" -ForegroundColor DarkGray
    exit 1
}

$apps = @($doc['apps'])

if ($apps.Count -eq 0) { throw "No apps parsed from $Registry" }

$registryRel = 'registry/apps.yaml'
$banner = @"
<!-- GENERATED FILE - DO NOT EDIT.
     Source of truth: $registryRel
     Regenerate with : .\scripts\gen-docs.ps1
     Verify with     : .\scripts\gen-docs.ps1 -Check -->

"@

function Format-Abis($abis) {
    if (-not $abis -or @($abis).Count -eq 0) { return 'none (pure Java)' }
    return (@($abis) -join ', ')
}

function Format-Hash($h) {
    if (-not $h -or $h -eq 'null') { return 'not recorded (metadata-only verification)' }
    return "``$h``"
}


# Render the urls: map as a table the reader can copy from directly.
function Format-UrlTable($app) {
    $urls = $app['urls']
    if (-not $urls -or $urls.Keys.Count -eq 0) { return $null }

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine('| ABI | Version | Size | Link |')
    [void]$sb.AppendLine('|---|---|---|---|')
    foreach ($abi in $urls.Keys) {
        $e = $urls[$abi]
        $url = $e['url']
        $ver = if ($e['version'] -and $e['version'] -ne 'null') { $e['version'] } else { '—' }
        $size = if ($e['sizeMB'] -and $e['sizeMB'] -ne 'null') { "$($e['sizeMB']) MB" } else { '—' }
        $link = if ($url -and $url -ne 'null') { "<$url>" } else { '_not published for this ABI_' }
        [void]$sb.AppendLine("| ``$abi`` | $ver | $size | $link |")
    }

    # Any entry carrying a hash is worth summarising below the table.
    $withHash = @($urls.Keys | Where-Object { $urls[$_]['sha256'] -and $urls[$_]['sha256'] -ne 'null' })
    if ($withHash.Count -gt 0) {
        [void]$sb.AppendLine()
        [void]$sb.AppendLine('SHA-256 of the links above:')
        [void]$sb.AppendLine()
        foreach ($abi in $withHash) {
            [void]$sb.AppendLine("- ``$abi``: ``$($urls[$abi]['sha256'])``")
        }
    }
    return $sb.ToString().TrimEnd()
}

function Get-Notes($a) {
    if (-not $a['notes']) { return '' }
    return $a['notes'].Trim()
}

function Get-Gotchas($a) {
    $g = @($a['gotchas'])
    if ($g.Count -eq 0 -or ($g.Count -eq 1 -and -not $g[0])) { return @() }
    return $g | Where-Object { $_ }
}

# Render the setup: steps as a table an agent can act on directly.
function Format-SetupTable($app) {
    $steps = @($app['setup'] | Where-Object { $_ })
    if ($steps.Count -eq 0) { return $null }

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine('| # | Who | Step | How |')
    [void]$sb.AppendLine('|---|---|---|---|')
    $i = 0
    foreach ($s in $steps) {
        $i++
        $who = switch ($s['kind']) {
            'auto'   { 'toolkit' }
            'manual' { '**you**' }
            'offer'  { 'optional' }
            default  { $s['kind'] }
        }
        $how = $s['how'] -replace '\|', '\|'
        [void]$sb.AppendLine("| $i | $who | $($s['what']) | $how |")
    }

    # `why` is the part that stops a step being skipped as pointless.
    $withWhy = @($steps | Where-Object { $_['why'] })
    if ($withWhy.Count -gt 0) {
        [void]$sb.AppendLine()
        foreach ($s in $withWhy) {
            [void]$sb.AppendLine("- **$($s['step'])** — $($s['why'])")
        }
    }
    return $sb.ToString().TrimEnd()
}

# --- render verified-installs.md ------------------------------------------
$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine($banner)
[void]$sb.AppendLine('# Verified Installs — URL and method per app')
[void]$sb.AppendLine()
[void]$sb.AppendLine(@'
Every entry records **the exact resolution recipe**, **the variant naming**, and
**the non-obvious thing that costs time**. A hash is present only where a real
artifact was fetched and hashed; `not recorded` means the version was confirmed
from release metadata but no bytes were kept to hash.

How a download is chosen, in order:

1. **The pinned URL for the device ABI** — below, per app. Fast and hash-checked.
2. **The vendor's own index**, if that pin is dead. `resolve-app.ps1` does this
   automatically; you do not have to notice the failure.
3. **Ask the user for the APK**, if the vendor is also unreachable.

```powershell
.\scripts\apk-download.ps1 -App kodi            # resolve, download, verify hash
.\scripts\resolve-app.ps1 -App kodi -Abi x86_64,x86   # what would it fetch?
.\scripts\check-urls.ps1                        # audit every pin
```

A hash is present only where a real artifact was fetched and hashed. `not
recorded` means the version was confirmed but no bytes were kept — the download
is still usable, but confirm identity with `apk-verify.ps1` afterwards.
'@)
[void]$sb.AppendLine()

# Quick index
[void]$sb.AppendLine('## Quick index')
[void]$sb.AppendLine()
[void]$sb.AppendLine('| App | Package | Licence | Channel | Verified version |')
[void]$sb.AppendLine('|---|---|---|---|---|')
foreach ($a in $apps) {
    $ver = if ($a['verified'] -and $a['verified']['version']) { $a['verified']['version'] } else { '—' }
    [void]$sb.AppendLine("| **$($a['name'])** | ``$($a['package'])`` | $($a['licence']) | $($a['channel']) | $ver |")
}
[void]$sb.AppendLine()

# App name -> package -> launchable activity -> the URL a device would fetch.
# The launch activity matters because two apps here report none through aapt:
# Bare's launcher entry is an activity-alias, and playing guess-the-dot-MainActivity
# produces a headless launch that "succeeds" while showing nothing.
[void]$sb.AppendLine('## Identity at a glance')
[void]$sb.AppendLine()
[void]$sb.AppendLine('What to launch, and what to fetch. A blank activity means the APK does not')
[void]$sb.AppendLine('declare a plain `MAIN/LAUNCHER` activity — resolve it on the device with')
[void]$sb.AppendLine('`cmd package resolve-activity --brief <pkg>` rather than assuming `.MainActivity`.')
[void]$sb.AppendLine()
[void]$sb.AppendLine('| App | Package | Platforms | Activity | Primary URL |')
[void]$sb.AppendLine('|---|---|---|---|---|')
foreach ($a in $apps) {
    $act = if ($a['launch_activity']) { "``$($a['launch_activity'])``" } else { '_resolve on device_' }
    $plats = if (@($a['platforms']).Count) { @($a['platforms']) -join ', ' } else { '—' }
    $urls = $a['urls']
    $firstUrl = $null
    if ($urls -and $urls.Keys.Count -gt 0) {
        foreach ($k in $urls.Keys) {
            $u = $urls[$k]['url']
            if ($u -and $u -ne 'null') { $firstUrl = $u; break }
        }
    }
    $urlCell = if ($firstUrl) { "<$firstUrl>" } else { '—' }
    [void]$sb.AppendLine("| **$($a['name'])** | ``$($a['package'])`` | $plats | $act | $urlCell |")
}
[void]$sb.AppendLine()

$categories = @(
    @{ Key = 'media';      Title = 'Media clients' }
    @{ Key = 'browser';    Title = 'Browsers' }
    @{ Key = 'emulator';   Title = 'Emulators' }
    @{ Key = 'utility';    Title = 'Utilities' }
    @{ Key = 'downloader'; Title = 'Downloaders' }
    @{ Key = 'launcher';   Title = 'Launchers' }
)

foreach ($cat in $categories) {
    $inCat = @($apps | Where-Object { $_['category'] -eq $cat.Key })
    if ($inCat.Count -eq 0) { continue }

    [void]$sb.AppendLine("## $($cat.Title)")
    [void]$sb.AppendLine()

    foreach ($a in $inCat) {
        [void]$sb.AppendLine("### $($a['name']) — ``$($a['package'])``")
        [void]$sb.AppendLine()
        [void]$sb.AppendLine("Licence: **$($a['licence'])** · Channel: ``$($a['channel'])`` · Platforms: $(@($a['platforms']) -join ', ')")
        [void]$sb.AppendLine()
        [void]$sb.AppendLine('**Resolve the current version:**')
        [void]$sb.AppendLine()
        [void]$sb.AppendLine('```')
        [void]$sb.AppendLine((($a['resolve'] -as [string]).Trim()))
        [void]$sb.AppendLine('```')
        [void]$sb.AppendLine()
        if ($a['notes']) {
            [void]$sb.AppendLine('**Why it is the way it is:**')
            [void]$sb.AppendLine()
            [void]$sb.AppendLine((($a['notes'] -as [string]).Trim()))
            [void]$sb.AppendLine()
        }
        [void]$sb.AppendLine("Asset naming: ``$($a['format'])``")
        [void]$sb.AppendLine()

        $urlTable = Format-UrlTable $a
        if ($urlTable) {
            [void]$sb.AppendLine('**Known-good download links:**')
            [void]$sb.AppendLine()
            [void]$sb.AppendLine($urlTable)
            [void]$sb.AppendLine()
        }

        [void]$sb.AppendLine("| Field | Value |")
        [void]$sb.AppendLine("|---|---|")
        if ($a['verified']) {
            [void]$sb.AppendLine("| Verified version | ``$($a['verified']['version'])`` |")
            [void]$sb.AppendLine("| Size | $($a['verified']['sizeMB']) MB |")
            [void]$sb.AppendLine("| SHA-256 | $(Format-Hash $a['verified']['sha256']) |")
        }
        if ($a['launch_activity']) {
            [void]$sb.AppendLine("| Launch activity | ``$($a['launch_activity'])`` |")
        }
        if ($a['minSdk']) {
            [void]$sb.AppendLine("| Minimum Android | API $($a['minSdk']) |")
        }
        [void]$sb.AppendLine("| Published ABIs | $(Format-Abis $a['abis']) |")
        [void]$sb.AppendLine()

        $g = Get-Gotchas $a
        if ($g.Count -gt 0) {
            [void]$sb.AppendLine('**What goes wrong:**')
            [void]$sb.AppendLine()
            foreach ($item in $g) { [void]$sb.AppendLine("- $item") }
            [void]$sb.AppendLine()
        }

        $setupTable = Format-SetupTable $a
        if ($setupTable) {
            [void]$sb.AppendLine('**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:')
            [void]$sb.AppendLine()
            [void]$sb.AppendLine($setupTable)
            [void]$sb.AppendLine()
            [void]$sb.AppendLine('```powershell')
            [void]$sb.AppendLine(".\scripts\setup.ps1 -Package $($a['package'])")
            [void]$sb.AppendLine('```')
            [void]$sb.AppendLine()
        }
    }
}

[void]$sb.AppendLine('## Verification that actually proves something')
[void]$sb.AppendLine()
[void]$sb.AppendLine(@'
`install` printing `Success` proves the APK was written to disk. It does not
prove the app runs. Use the verifier, which enforces all five checks and exits
non-zero when one fails:

```powershell
.\scripts\verify.ps1 -Package <pkg> -ExpectText '<a label on the first screen>'
```
'@)
[void]$sb.AppendLine()
[void]$sb.AppendLine('## Licence answers, since people ask')
[void]$sb.AppendLine()
[void]$sb.AppendLine('| App | SPDX / status | What that means for the user |')
[void]$sb.AppendLine('|---|---|---|')
foreach ($a in $apps) {
    $meaning = switch -wildcard ($a['licence']) {
        'GPL*'        { 'Fully open; can be forked and rebuilt' }
        'MPL*'        { 'Open, file-level copyleft' }
        'MIT'         { 'Permissive, most open' }
        'Apache*'     { 'Permissive, with a patent grant' }
        'mixed'       { 'Open core with a closed client — free is not open here' }
        'proprietary' { 'Free to use, source closed' }
        default       { 'See the app entry' }
    }
    [void]$sb.AppendLine("| $($a['name']) | ``$($a['licence'])`` | $meaning |")
}
[void]$sb.AppendLine()
[void]$sb.AppendLine(@'
When a user says "I'd prefer open source", separate *the app* from *the
cores/addons it loads* — RetroArch is GPL but some cores are not, and a Kodi
repository's contents have their own terms.
'@)

# --- render apk-sources.md ------------------------------------------------
$sb2 = [System.Text.StringBuilder]::new()
[void]$sb2.AppendLine($banner)
[void]$sb2.AppendLine('# APK Sources — channels and resolution recipes')
[void]$sb2.AppendLine()
[void]$sb2.AppendLine(@'
Where each app actually comes from, and how to resolve the current version
without constructing a URL by hand.

- **Resolve, don't guess.** Read the version from the vendor's API or index.
- **Verify before install.** Confirm package, version and ABI; record the hash.
'@)
[void]$sb2.AppendLine()
[void]$sb2.AppendLine('## Source hierarchy')
[void]$sb2.AppendLine()
[void]$sb2.AppendLine('| Tier | Source | Trust | When to use |')
[void]$sb2.AppendLine('|---|---|---|---|')
[void]$sb2.AppendLine('| 1 | Vendor release channel — own domain, GitHub Releases, F-Droid | Highest | Default |')
[void]$sb2.AppendLine('| 2 | User''s own local `.apk` files | High | When the vendor has no public build |')
[void]$sb2.AppendLine('| 3 | Reputable mirror (APKMirror, Uptodown, APKPure) | Low | Only with explicit consent **and** hash verification |')
[void]$sb2.AppendLine('| 4 | Google Play / Amazon Appstore via the device | N/A | Only when a store is present and the user is signed in |')
[void]$sb2.AppendLine()
[void]$sb2.AppendLine(@'
**A store is not always available.** Probe before planning around it:

```powershell
.\scripts\adb.ps1 -Action shell -Command "pm list packages com.android.vending com.amazon.venezia"
.\scripts\adb.ps1 -Action shell -Command "dumpsys account | grep -c com.google"   # 0 = no usable account
```
'@)
[void]$sb2.AppendLine()
[void]$sb2.AppendLine('## Channels')
[void]$sb2.AppendLine()
[void]$sb2.AppendLine('| App | Channel | Endpoint | Resolve by |')
[void]$sb2.AppendLine('|---|---|---|---|')
foreach ($a in $apps) {
    $endpoint = switch ($a['channel']) {
        'github'  { "``api.github.com/repos/.../releases``" }
        'f-droid' { '``f-droid.org/api/v1/packages/<pkg>``' }
        'vendor'  { 'vendor index page' }
        default   { '—' }
    }
    $resolve = (Get-Notes $a) -split "`n" | Select-Object -First 1
    [void]$sb2.AppendLine("| $($a['name']) | ``$($a['channel'])`` | $endpoint | $resolve |")
}
[void]$sb2.AppendLine()
[void]$sb2.AppendLine('## Per-app recipes')
[void]$sb2.AppendLine()
foreach ($a in $apps) {
    [void]$sb2.AppendLine("### $($a['name']) — ``$($a['package'])``")
    [void]$sb2.AppendLine()
    [void]$sb2.AppendLine((Get-Notes $a))
    [void]$sb2.AppendLine()
    foreach ($line in @("Asset naming: ``$($a['format'])``",
                        "Published ABIs: $(Format-Abis $a['abis'])",
                        "Verified: $(if ($a['verified']) { "``$($a['verified']['version'])`` ($($a['verified']['sizeMB']) MB)" } else { '—' })")) {
        [void]$sb2.AppendLine("- $line")
    }
    $urlTable = Format-UrlTable $a
    if ($urlTable) {
        [void]$sb2.AppendLine()
        [void]$sb2.AppendLine('**Pinned links:**')
        [void]$sb2.AppendLine()
        [void]$sb2.AppendLine($urlTable)
    }
    [void]$sb2.AppendLine()
    $g = Get-Gotchas $a
    if ($g.Count -gt 0) {
        [void]$sb2.AppendLine('- Watch out:')
        foreach ($item in $g) { [void]$sb2.AppendLine("  - $item") }
    }
    [void]$sb2.AppendLine()
}

[void]$sb2.AppendLine('## Using a mirror (Tier 3) safely')
[void]$sb2.AppendLine()
[void]$sb2.AppendLine(@'
Only with consent, and only with verification:

```powershell
# 1. Fetch and hash in one step (the script records the hash it saw)
.\scripts\apk-download.ps1 -Url <mirror-url> -OutFile .\cache\apks\app.apk

# 2. Confirm identity and ABI before installing
.\scripts\apk-verify.ps1 -Path .\cache\apks\app.apk

# 3. Cross-check the hash against a second, independent source
```

Red flags that mean stop: no published hash, an XAPK/APKS bundle when you asked
for an APK, a version newer than the vendor's own release, or a package name that
differs from the vendor's by one character.
'@)

# --- render app-index.md --------------------------------------------------
$sb3 = [System.Text.StringBuilder]::new()
[void]$sb3.AppendLine($banner)
[void]$sb3.AppendLine('# App Index')
[void]$sb3.AppendLine()
[void]$sb3.AppendLine('Every app the toolkit knows about, in one table. Generated from')
[void]$sb3.AppendLine("``$registryRel``.")
[void]$sb3.AppendLine()
[void]$sb3.AppendLine('| App | Package | Licence | Category | ABI match | Verified version |')
[void]$sb3.AppendLine('|---|---|---|---|---|---|')
foreach ($a in $apps | Sort-Object { $_['category'] }, { $_['name'] }) {
    $abi = Format-Abis $a['abis']
    $ver = if ($a['verified']) { $a['verified']['version'] } else { '—' }
    [void]$sb3.AppendLine("| $($a['name']) | ``$($a['package'])`` | $($a['licence']) | $($a['category']) | $abi | $ver |")
}
[void]$sb3.AppendLine()
[void]$sb3.AppendLine('## Verification coverage')
[void]$sb3.AppendLine()
$hashed = @($apps | Where-Object { $_['verified'] -and $_['verified']['sha256'] -and $_['verified']['sha256'] -ne 'null' })
[void]$sb3.AppendLine("$($hashed.Count) of $($apps.Count) entries have a recorded SHA-256 from a real fetched artifact.")
[void]$sb3.AppendLine()
[void]$sb3.AppendLine('The rest were confirmed from release metadata. Their hashes are unknown rather')
[void]$sb3.AppendLine('than absent, and should be recorded the first time each is actually installed.')

# --- write -----------------------------------------------------------------
$outputs = @(
    @{ Path = (Join-Path $PSScriptRoot '..' 'reference' 'verified-installs.md'); Content = $sb.ToString() }
    @{ Path = (Join-Path $PSScriptRoot '..' 'reference' 'apk-sources.md');      Content = $sb2.ToString() }
    @{ Path = (Join-Path $PSScriptRoot '..' 'reference' 'app-index.md');        Content = $sb3.ToString() }
)

$stale = @()
foreach ($o in $outputs) {
    $existing = if (Test-Path $o.Path) { [System.IO.File]::ReadAllText($o.Path) } else { '' }
    $new = ($o.Content -replace "`r`n", "`n").TrimEnd() + "`n"
    $old = ($existing -replace "`r`n", "`n").TrimEnd() + "`n"

    if ($Check) {
        # Compare as normalised text, not as raw bytes: the only thing that
        # matters is whether the rendered content matches.
        if (($new -replace "`r`n", "`n") -ne ($old -replace "`r`n", "`n")) {
            $stale += (Split-Path $o.Path -Leaf)
        }
    } else {
        [System.IO.File]::WriteAllText($o.Path, $new)
        Write-Host "wrote $($o.Path)" -ForegroundColor DarkGray
    }
}

if ($Check) {
    if ($stale.Count -gt 0) {
        Write-Host "Out of date: $($stale -join ', ')" -ForegroundColor Red
        Write-Host 'Run: .\scripts\gen-docs.ps1' -ForegroundColor Yellow
        exit 1
    }
    Write-Host "Generated docs are current ($($apps.Count) apps)." -ForegroundColor Green
    exit 0
}

Write-Host "Rendered $($apps.Count) apps into 3 files." -ForegroundColor Green
