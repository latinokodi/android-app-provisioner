#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Inspect an APK's identity and architecture before installing it.

.DESCRIPTION
    Reads package name, version, minimum/target SDK and the native-code (ABI) list
    straight out of the APK manifest. Use this to confirm a download matches the
    target device before spending time on an install that will only fail with
    INSTALL_FAILED_NO_MATCHING_ABIS.

    Uses aapt2 to dump the badging metadata. The bundled copy at tools/aapt2.exe
    is found automatically; aapt2 and aapt are both accepted, because aapt2 is
    what Google ships in modern build-tools and aapt is the legacy name.

.PARAMETER Path
    One or more .apk files, or a directory to scan. Directories are scanned
    recursively, so a nested layout such as cache/apks/browsers/*.apk is found.

.PARAMETER AaptPath
    Explicit path to aapt2.exe / aapt2 / aapt.

.EXAMPLE
    .\apk-verify.ps1 -Path ..\cache\apks
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string[]]$Path,

    [string]$AaptPath,

    # Emit JSON instead of a table — for install/verify pipelines.
    [switch]$Json,

    # Gate: fail if an APK's native ABIs share nothing with this list, e.g.
    # -ExpectAbi 'x86_64','x86','arm64-v8a'.
    [string[]]$ExpectAbi
)

$ErrorActionPreference = 'Stop'

# Prefer aapt2, fall back to aapt. Both print the same "badging" lines that this
# script parses, so either works.
$AaptNames = @('aapt2.exe', 'aapt2', 'aapt.exe', 'aapt')

function Find-Aapt {
    if ($AaptPath) {
        if (-not (Test-Path $AaptPath)) { throw "aapt not found at $AaptPath" }
        return $AaptPath
    }

    # The toolkit ships tools/aapt2.exe so a clean checkout works with no
    # Android SDK installed. Check the toolkit's own directories first.
    $excluding = @(
        (Join-Path $PSScriptRoot '..' 'tools'),
        (Join-Path $PSScriptRoot '..' 'adb')
    )
    foreach ($dir in $excluding) {
        if (-not (Test-Path $dir)) { continue }
        foreach ($n in $AaptNames) {
            $p = Join-Path $dir $n
            if (Test-Path $p) { return $p }
        }
    }

    $roots = @(
        $env:ANDROID_HOME,
        $env:ANDROID_SDK_ROOT,
        (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
    ) | Where-Object { $_ -and (Test-Path $_) }

    foreach ($r in $roots) {
        foreach ($n in $AaptNames) {
            $hit = Get-ChildItem -Path $r -Recurse -Filter $n -ErrorAction SilentlyContinue |
                   Select-Object -First 1
            if ($hit) { return $hit.FullName }
        }
    }

    foreach ($n in $AaptNames) {
        $onPath = Get-Command $n -ErrorAction SilentlyContinue
        if ($onPath) { return $onPath.Source }
    }

    throw @'
aapt2 not found.

The toolkit ships one at tools/aapt2.exe. If that file is missing, fetch it:

  .\scripts\adb.ps1 -Action setup-tools

or point at an existing build-tools copy:

  .\scripts\apk-verify.ps1 -Path <apk> -AaptPath C:\Android\Sdk\build-tools\<ver>\aapt2.exe
'@
}

function Get-AaptKind([string]$p) {
    if ((Split-Path $p -Leaf) -match '^aapt2') { return 'aapt2' } else { return 'aapt' }
}

$aapt = Find-Aapt
$aaptKind = Get-AaptKind $aapt

# aapt2 needs the "dump" subcommand before "badging"; aapt takes "dump badging"
# directly. Both emit identical lines from here on.
function Get-Badging([string]$apk) {
    if ($aaptKind -eq 'aapt2') {
        & $aapt dump badging $apk 2>&1
    } else {
        & $aapt dump badging $apk 2>&1
    }
}

$files = foreach ($p in $Path) {
    if (Test-Path $p -PathType Container) {
        # Recurse: the toolkit stores APKs under cache/apks/<category>/, and a
        # non-recursive scan silently misses browsers, kodi and stremio.
        Get-ChildItem $p -Filter *.apk -Recurse
    } else {
        Get-Item $p
    }
}
$files = @($files)
if ($files.Count -eq 0) { throw "No .apk files found under: $($Path -join ', ')" }

$rows = foreach ($f in $files) {
    $badging = Get-Badging $f.FullName

    $pkg = [regex]::Match($badging, "package: name='([^']+)'")
    $verCode = [regex]::Match($badging, "versionCode='([^']*)'")
    $verName = [regex]::Match($badging, "versionName='([^']*)'")
    $label = [regex]::Match($badging, "application-label:'([^']*)'")
    $minSdk = [regex]::Match($badging, "sdkVersion:'([^']*)'")
    $tgtSdk = [regex]::Match($badging, "targetSdkVersion:'([^']*)'")
    $native = [regex]::Matches($badging, "native-code: (.+)") | Select-Object -First 1

    $abis = @()
    if ($native.Success) {
        $abis = [regex]::Matches($native.Groups[1].Value, "'([^']+)'") |
                ForEach-Object { $_.Groups[1].Value }
    }

    [pscustomobject]@{
        File      = $f.Name
        Package   = $pkg.Groups[1].Value
        Version   = $verName.Groups[1].Value
        VersionCode = $verCode.Groups[1].Value
        Label     = $label.Groups[1].Value
        MinSdk    = $minSdk.Groups[1].Value
        TargetSdk = $tgtSdk.Groups[1].Value
        ABIs      = ($abis -join ', ')
        SizeMB    = [math]::Round($f.Length / 1MB, 2)
        Sha256    = (Get-FileHash $f.FullName -Algorithm SHA256).Hash
    }
}

if ($Json) {
    # Machine-readable form, for install/verify pipelines.
    $rows | ConvertTo-Json -Depth 4
    exit 0
}

$rows | Format-Table -AutoSize -Wrap

Write-Host "`nCross-check the ABIs column against the device's own list:" -ForegroundColor DarkGray
Write-Host '  .\adb.ps1 -Action prop -Prop ro.product.cpu.abilist' -ForegroundColor DarkGray
Write-Host 'If the APK exposes native code but the device ABI is absent, the install will fail.' -ForegroundColor Yellow

# Optional gate: fail loudly when an APK cannot run on the given ABI list.
if ($ExpectAbi) {
    $deviceAbis = $ExpectAbi | ForEach-Object { $_.Trim() } | Where-Object { $_ }
    $bad = @()
    foreach ($r in $rows) {
        if (-not $r.ABIs) { continue }   # pure-Java APK: installs anywhere
        $apkAbis = $r.ABIs -split ',\s*'
        $match = $false
        foreach ($a in $apkAbis) {
            if ($deviceAbis -contains $a) { $match = $true; break }
        }
        if (-not $match) {
            $bad += "{0} ({1}) has no ABI in common with the device ({2})" -f `
                $r.File, $r.ABIs, ($deviceAbis -join ', ')
        }
    }
    if ($bad.Count -gt 0) {
        Write-Host "`nABI gate FAILED - do not install:" -ForegroundColor Red
        $bad | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
        Write-Host 'See reference/error-catalog.md -> E-INSTALL-ABI' -ForegroundColor DarkGray
        exit 1
    }
    Write-Host "`nABI gate passed for: $($deviceAbis -join ', ')" -ForegroundColor Green
}
