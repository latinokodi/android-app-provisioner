#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Fetch an APK, record its hash, and refuse to keep bytes that do not match.

.DESCRIPTION
    Every download path in this toolkit ends the same way: fetch, hash, then
    prove the bytes are the ones you meant. This script makes that one step.

    It streams with curl.exe (Invoke-WebRequest buffers a 300-400 MB APK in
    memory and stalls), supports resuming, and writes <file>.sha256 beside the
    download so the hash survives the shell session. When credential values are
    needed it reads them from VARIABLES.txt in-process — never from the command
    line, where they would land in shell history.

    Three modes of verification, in the order they should be used:

      1. -ExpectedSha256 <hex>     verify against a hash you obtained elsewhere
      2. -TrustVendorChecksums     fetch SHA256SUMS.txt from the same release and
                                   match it (couch-tv publishes one)
      3. neither                   download, record the hash, and say plainly
                                   that the hash is unverified

.PARAMETER Url
    The URL to fetch.

.PARAMETER App
    Registry id (e.g. kodi, couch-tv). When given instead of -Url, the script asks
    resolve-app.ps1 for the pinned URL for this device's ABI, and falls back to the
    vendor index if the pin is dead. This is the normal path; -Url is for a
    one-off.

.PARAMETER Abi
    Device ABI list for -App, most-preferred first. Defaults to the value in
    $env:DEVICE_ABI, then to the first device's abilist if adb is available.

.PARAMETER OutFile
    Destination path. Usually under cache/apks. With -App and no -OutFile the name
    is derived from the app and ABI.

.PARAMETER ExpectedSha256
    Hex digest the download must match. Case-insensitive. Ignored when the resolver
    supplied a pinned hash and the URL came from a fallback (a new release means a
    new hash, and enforcing the old one would be wrong).

.PARAMETER TrustVendorChecksums
    Look for SHA256SUMS.txt one directory above the asset on the same host and
    verify against the line naming this file.

.PARAMETER Retries
    curl --retry count. Default 3.

.PARAMETER Force
    Overwrite an existing file (otherwise an existing file is left alone and
    re-hashed, which is usually what you want).

.EXAMPLE
    .\apk-download.ps1 -Url https://example.com/app.apk -OutFile ..\cache\apks\app.apk

.EXAMPLE
    .\apk-download.ps1 -Url $url -OutFile ..\cache\apks\couch-tv-home.apk -TrustVendorChecksums
#>
[CmdletBinding()]
param(
    [string]$Url,

    [string]$App,
    [string[]]$Abi,

    [string]$OutFile,

    [string]$ExpectedSha256,

    [switch]$TrustVendorChecksums,

    [int]$Retries = 3,

    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# --- resolve from the registry when an app was named -----------------------
if ($App) {
    $resolver = Join-Path $PSScriptRoot 'resolve-app.ps1'
    if (-not (Test-Path $resolver)) { throw "resolve-app.ps1 missing; cannot resolve -App $App" }

    if (-not $Abi -or $Abi.Count -eq 0) {
        if ($env:DEVICE_ABI) {
            $Abi = $env:DEVICE_ABI -split '[,\s]+' | Where-Object { $_ }
        } else {
            # Ask the device rather than assuming the host arch.
            $adb = Join-Path $PSScriptRoot '..' 'adb' 'adb.exe'
            if (-not (Test-Path $adb)) {
                $onPath = Get-Command adb -ErrorAction SilentlyContinue
                if ($onPath) { $adb = $onPath.Source }
            }
            if ($adb) {
                $list = (& $adb shell getprop ro.product.cpu.abilist 2>$null) -join ''
                if ($list.Trim()) { $Abi = $list.Trim() -split ',' }
            }
        }
    }

    $resolveArgs = @{ App = $App; Json = $true }
    if ($Abi) { $resolveArgs['Abi'] = $Abi }

    $plan = & $resolver @resolveArgs | ConvertFrom-Json
    if ($plan.Status -eq 'unresolved' -or $plan.Status -eq 'dead') {
        throw @"
Could not resolve a download for '$App'.

  status: $($plan.Status)
  detail: $($plan.Detail)

The pinned URL is dead and the vendor fallback did not produce a working link.
Read the `resolve:` recipe for this app in reference/registry/apps.yaml, or ask
the user for the APK file.
"@
    }

    $Url = $plan.Url
    if (-not $OutFile) {
        $safeAbi = if ($plan.Abi) { $plan.Abi -replace '[^A-Za-z0-9_.-]', '_' } else { 'apk' }
        $OutFile = Join-Path $PSScriptRoot '..' 'cache' 'apks' "$($plan.Id)-$safeAbi.apk"
    }

    # A pinned hash only applies to the pinned URL. After a fallback the vendor has
    # released something new, so enforcing the old digest would fail wrongly — but
    # we still pass it along as a reference, because a re-release that happens to be
    # byte-identical is worth reporting as such.
    if (-not $ExpectedSha256 -and $plan.Sha256) {
        if ($plan.Source -like 'pinned*') {
            $ExpectedSha256 = $plan.Sha256
        } else {
            $ReferenceSha256 = $plan.Sha256
        }
    }
    # A pin we abandoned during fallback: not enforceable, but worth comparing.
    if (-not $ExpectedSha256 -and -not $ReferenceSha256 -and $plan.PreviousSha256) {
        $ReferenceSha256 = $plan.PreviousSha256
    }
    if (-not $TrustVendorChecksums -and $plan.VendorChecksums) {
        $TrustVendorChecksums = $true
    }

    Write-Host "Resolved $App -> $($plan.Abi) from $(if ($plan.Source) { $plan.Source } else { 'resolver' })" -ForegroundColor Cyan
}

if (-not $Url) { throw 'Pass -Url <url> or -App <registry-id>.' }
if (-not $OutFile) { throw 'Pass -OutFile with -Url.' }

# $ReferenceSha256 may already have been set while resolving -App; do not reset it.
if (-not (Test-Path variable:ReferenceSha256)) { $ReferenceSha256 = $null }

function Get-Sha256([string]$path) {
    (Get-FileHash $path -Algorithm SHA256).Hash.ToLower()
}

# --- fetch -----------------------------------------------------------------
$dir = Split-Path $OutFile -Parent
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }

$haveFile = Test-Path $OutFile
if ($haveFile -and -not $Force) {
    Write-Host "Already present, not re-downloading: $OutFile" -ForegroundColor Yellow
    Write-Host '  Pass -Force to overwrite.' -ForegroundColor DarkGray
} else {
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if (-not $curl) { $curl = Get-Command curl -ErrorAction SilentlyContinue }
    if (-not $curl) { throw 'curl not found. It ships with Windows 10+; otherwise use Invoke-WebRequest manually.' }

    Write-Host "Fetching $Url" -ForegroundColor Cyan
    $args = @(
        '-sL', '--fail', '--retry', $Retries, '--retry-delay', '2',
        '--connect-timeout', '30', '-o', $OutFile, $Url
    )
    if ($Force -and $haveFile) { $args = @('-s', '-C', '-') + $args[1..($args.Count - 1)] }

    & $curl.Source @args
    if ($LASTEXITCODE -ne 0) {
        throw "Download failed (curl exit $LASTEXITCODE). Check the URL, or the source may be offline."
    }
}

if (-not (Test-Path $OutFile)) { throw "Download produced no file at $OutFile" }

$actual = Get-Sha256 $OutFile
$sizeMb = [math]::Round((Get-Item $OutFile).Length / 1MB, 2)
Write-Host "Downloaded: $sizeMb MB" -ForegroundColor Green
Write-Host "SHA-256   : $actual" -ForegroundColor DarkGray

# Always persist the hash next to the artifact: it is the only way to prove
# later that the bytes are the same bytes.
Set-Content -Path "$OutFile.sha256" -Value "$actual  $(Split-Path $OutFile -Leaf)" -Encoding ascii

# --- verify ----------------------------------------------------------------
$expected = $ExpectedSha256

if (-not $expected -and $TrustVendorChecksums) {
    # couch-tv and a few others publish SHA256SUMS.txt beside the release asset.
    $sumsUrl = if ($Url -match '/releases/download/[^/]+/(?<asset>[^/]+)$') {
        ($Url -replace '/releases/download/([^/]+)/.*$', '/releases/download/$1/SHA256SUMS.txt')
    } else {
        (Split-Path $Url -Parent) + '/SHA256SUMS.txt'
    }

    Write-Host "Looking for vendor checksums: $sumsUrl" -ForegroundColor DarkGray
    try {
        $sums = (Invoke-WebRequest $sumsUrl -UseBasicParsing -TimeoutSec 30).Content
        $leaf = Split-Path $OutFile -Leaf
        # SHA256SUMS lines are "<hash>  <filename>"; older formats use " *file".
        $line = ($sums -split "`n" | Where-Object { $_ -match [regex]::Escape($leaf) } | Select-Object -First 1)
        if ($line) {
            $expected = (($line -replace '^\s*([0-9A-Fa-f]{64}).*$', '$1')).Trim().ToLower()
            Write-Host "  vendor expects: $expected" -ForegroundColor DarkGray
        } else {
            Write-Host "  no line for $leaf in SHA256SUMS.txt" -ForegroundColor Yellow
        }
    } catch {
        Write-Host "  could not fetch checksums: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

if ($expected) {
    $expected = $expected.Trim().ToLower()
    if ($actual -ne $expected) {
        Write-Host ''
        Write-Host 'SHA-256 MISMATCH — the bytes are not what you asked for.' -ForegroundColor Red
        Write-Host "  expected: $expected" -ForegroundColor Red
        Write-Host "  actual  : $actual" -ForegroundColor Red
        Write-Host 'Do not install this file. Re-fetch from the vendor, or ask for the file.' -ForegroundColor Yellow
        exit 1
    }
    Write-Host 'SHA-256 verified.' -ForegroundColor Green
} elseif ($ReferenceSha256) {
    Write-Host ''
    Write-Host 'Resolved from the vendor after a dead pin, so the old hash cannot be enforced.' -ForegroundColor Yellow
    if ($actual -eq $ReferenceSha256.Trim().ToLower()) {
        Write-Host '  The bytes are nevertheless identical to the recorded pin - safe to install.' -ForegroundColor Green
    } else {
        Write-Host "  recorded pin: $($ReferenceSha256.ToLower())" -ForegroundColor DarkGray
        Write-Host "  downloaded  : $actual" -ForegroundColor DarkGray
        Write-Host '  A newer release. Verify identity and ABI before installing:' -ForegroundColor DarkGray
        Write-Host "    .\apk-verify.ps1 -Path $OutFile" -ForegroundColor DarkGray
        Write-Host '  If it checks out, update the pin and its hash in the registry.' -ForegroundColor DarkGray
    }
} else {
    Write-Host ''
    Write-Host 'No reference hash available — this download is UNVERIFIED.' -ForegroundColor Yellow
    Write-Host 'Before installing, confirm package, version and ABI:' -ForegroundColor DarkGray
    Write-Host "  .\apk-verify.ps1 -Path $OutFile" -ForegroundColor DarkGray
}

Write-Host ''
Write-Host "Hash recorded: $OutFile.sha256" -ForegroundColor DarkGray
