#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Install every APK under a directory, with per-app reporting and a run record.

.DESCRIPTION
    Installs each .apk with -r (replace existing) and -g (grant runtime
    permissions), reports Success/Failure individually, and does not abort the
    whole batch when one app fails — a single bad APK should not block the rest.

    Three behaviours that matter in practice:

      * The scan is RECURSIVE by default. APKs live under cache/apks/<category>/,
        and a non-recursive scan silently skips the browsers and Stremio.
      * -DryRun prints the install plan and touches nothing.
      * When `adb install` stalls (a known Android 14 behaviour where it waits on
        an on-screen confirmation that never appears), the APK is pushed and
        installed through `pm install` instead, after -InstallTimeout seconds.

    Every attempted install is appended to state/runs/<timestamp>.json, and
    state/install-manifest.json is rewritten with what is now on the device. That
    is what makes a later "show me what we did" or "revert this" possible.

.PARAMETER ApkDir
    Directory containing .apk files. Scanned recursively.

.PARAMETER Filter
    Optional wildcard to install only matching files, e.g. "kodi*".

.PARAMETER NoGrant
    Do not auto-grant runtime permissions.

.PARAMETER DryRun
    Show what would be installed, then stop.

.PARAMETER NoRecurse
    Limit the scan to the top directory only.

.PARAMETER InstallTimeout
    Seconds before an install is treated as stalled and retried via pm install.
    Default 180.

.EXAMPLE
    .\install.ps1 -ApkDir ..\cache\apks -DryRun

.EXAMPLE
    .\install.ps1 -ApkDir ..\cache\apks -Filter 'kodi*'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ApkDir,

    [string]$Filter = '*.apk',
    [switch]$NoGrant,
    [switch]$DryRun,
    [switch]$NoRecurse,
    [int]$InstallTimeout = 180,
    [string]$Serial,

    [string]$StateDir = (Join-Path $PSScriptRoot '..' 'state')
)

$ErrorActionPreference = 'Stop'

$adbScript = Join-Path $PSScriptRoot 'adb.ps1'
if (-not (Test-Path $adbScript)) { throw "adb.ps1 not found next to this script." }

if (-not (Test-Path $ApkDir)) { throw "ApkDir not found: $ApkDir" }
$apks = @(Get-ChildItem $ApkDir -Filter $Filter -Recurse:(-not $NoRecurse) -File |
          Sort-Object FullName)
if ($apks.Count -eq 0) {
    $where = if ($NoRecurse) { $ApkDir } else { "$ApkDir (recursively)" }
    throw "No APKs matching '$Filter' in $where"
}

. (Join-Path $PSScriptRoot 'lib' 'adb-path.ps1')
$adbExe = Get-AdbExe -Required

function Invoke-Adb {
    param([string[]]$A)
    $call = @()
    if ($Serial) { $call += @('-s', $Serial) }
    & $adbExe @($call + $A) 2>&1
}

# --- pre-flight: identify the target and its ABIs --------------------------
if (-not $DryRun) {
    $sdk = ((Invoke-Adb @('shell', 'getprop ro.build.version.sdk')) -join '').Trim()
    $abi = ((Invoke-Adb @('shell', 'getprop ro.product.cpu.abilist')) -join '').Trim()
    $model = ((Invoke-Adb @('shell', 'getprop ro.product.model')) -join '').Trim()
    Write-Host "Target : $model  (SDK $sdk)" -ForegroundColor DarkGray
    Write-Host "ABIs   : $abi" -ForegroundColor DarkGray
} else {
    $abi = ''
}

Write-Host "`n$($apks.Count) package(s) matched '$Filter'`n" -ForegroundColor Cyan

# --- the install plan ------------------------------------------------------
$plan = foreach ($apk in $apks) {
    [pscustomobject]@{
        File    = $apk.Name
        Folder  = $apk.Directory.Name
        SizeMB  = [math]::Round($apk.Length / 1MB, 1)
        Sha256  = (Get-FileHash $apk.FullName -Algorithm SHA256).Hash
        Full    = $apk.FullName
    }
}
$plan = @($plan)

if ($DryRun) {
    $plan | Format-Table Folder, File, SizeMB -AutoSize
    Write-Host "Dry run: nothing installed. Re-run without -DryRun to proceed." -ForegroundColor Yellow
    Write-Host 'Tip: verify ABIs first with:  .\apk-verify.ps1 -Path <ApkDir> -ExpectAbi <abi-list>' -ForegroundColor DarkGray
    exit 0
}

# --- install ---------------------------------------------------------------
$results = foreach ($item in $plan) {
    Write-Host ("[{0}] {1} MB  ({2})" -f $item.File, $item.SizeMB, $item.Folder) -ForegroundColor White

    $flags = @('install')
    if (-not $NoGrant) { $flags += '-g' }
    $flags += @('-r', $item.Full)

    $call = @()
    if ($Serial) { $call += @('-s', $Serial) }
    $call += $flags

    $status = 'FAILED'
    $reason = ''
    $method = 'adb install'

    # Run adb with a timeout. A stalled install is a real, documented failure
    # mode on Android 14; it is not a slow install.
    $psi = [System.Diagnostics.ProcessStartInfo]::new($adbExe)
    foreach ($a in $call) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEndAsync()
    $stderr = $proc.StandardError.ReadToEndAsync()
    $finished = $proc.WaitForExit($InstallTimeout * 1000)

    if (-not $finished) {
        $proc.Kill()
        Write-Host "  stalled after ${InstallTimeout}s - retrying via pm install" -ForegroundColor Yellow
        $method = 'pm install'

        # Push, then install over the shell. This bypasses the on-screen
        # confirmation the stalled path was waiting for.
        $remote = "/data/local/tmp/$($item.File)"
        Invoke-Adb @('push', $item.Full, $remote) | Out-Null
        $pmFlags = if ($NoGrant) { '-r' } else { '-r -g' }
        $raw = (Invoke-Adb @('shell', "pm install $pmFlags $remote")) -join "`n"
        Invoke-Adb @('shell', "rm -f $remote") | Out-Null
        $text = $raw.Trim()
        if ($text -match '^Success') { $status = 'OK' } else { $reason = $text }
    } else {
        $text = (($stdout.Result + $stderr.Result) -join "`n").Trim()
        if ($text -match 'Success') { $status = 'OK' }
        else {
            foreach ($pattern in @('INSTALL_FAILED_[A-Z_]+', 'Failure \[[^\]]+\]', 'Error: .+')) {
                $m = [regex]::Match($text, $pattern)
                if ($m.Success) { $reason = $m.Value; break }
            }
            if (-not $reason) { $reason = ($text -split "`n" | Select-Object -Last 1) }
        }
    }

    [pscustomobject]@{
        Apk    = $item.File
        Folder = $item.Folder
        Status = $status
        Method = $method
        Reason = $reason
        Sha256 = $item.Sha256
    }
}

$results = @($results)
Write-Host ''
$results | Format-Table Apk, Status, Method, Reason -AutoSize -Wrap

# --- record the run --------------------------------------------------------
New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$runFile = Join-Path $StateDir "runs\$stamp.json"
New-Item -ItemType Directory -Force -Path (Split-Path $runFile -Parent) | Out-Null

$record = [ordered]@{
    startedAt = (Get-Date).ToString('o')
    apkDir    = (Resolve-Path $ApkDir).Path
    filter    = $Filter
    serial    = $Serial
    results   = $results
}
$record | ConvertTo-Json -Depth 5 | Set-Content -Path $runFile -Encoding utf8NoBOM
Write-Host "`nRun recorded: $runFile" -ForegroundColor DarkGray

# --- maintain the install manifest -----------------------------------------
# state/install-manifest.json is the durable answer to "what is on this device
# and how did it get there". A run record is per-invocation; the manifest is
# cumulative, keyed by APK filename, and is what restore generation reads.
$manifestPath = Join-Path $StateDir 'install-manifest.json'
$manifest = @{}
if (Test-Path $manifestPath) {
    try {
        $existing = Get-Content $manifestPath -Raw | ConvertFrom-Json
        foreach ($e in @($existing.entries)) {
            if ($e -and $e.apk) { $manifest[$e.apk] = $e }
        }
    } catch {
        Write-Host "  (existing manifest unreadable, starting fresh)" -ForegroundColor Yellow
    }
}

# Resolve package identity for every APK we succeeded with, from the APK itself.
$aapt2 = Join-Path $PSScriptRoot '..' 'tools' 'aapt2.exe'
$pkgMap = @{}
if ((Test-Path $aapt2) -and $results.Count -gt 0) {
    $apkPaths = @($plan | ForEach-Object { $_.Full })
    $json = & (Join-Path $PSScriptRoot 'apk-verify.ps1') -Path $apkPaths -Json 2>$null
    if ($json) {
        foreach ($row in @($json | ConvertFrom-Json)) {
            $pkgMap[$row.File] = $row
        }
    }
}

foreach ($r in $results) {
    $info = $pkgMap[$r.Apk]
    $manifest[$r.Apk] = [ordered]@{
        apk          = $r.Apk
        folder       = $r.Folder
        package      = if ($info) { $info.Package } else { $null }
        versionName  = if ($info) { $info.Version } else { $null }
        versionCode  = if ($info) { $info.VersionCode } else { $null }
        abis         = if ($info) { $info.ABIs } else { $null }
        sha256       = $r.Sha256
        status       = $r.Status
        method       = $r.Method
        installedAt  = (Get-Date).ToString('o')
        device       = $model
        deviceAbis   = $abi
    }
}

[ordered]@{
    updatedAt = (Get-Date).ToString('o')
    device    = $model
    entries   = @($manifest.Values | Sort-Object { $_.apk })
} | ConvertTo-Json -Depth 6 | Set-Content -Path $manifestPath -Encoding utf8NoBOM
Write-Host "Manifest updated: $manifestPath" -ForegroundColor DarkGray

$failed = @($results | Where-Object Status -eq 'FAILED')
if ($failed.Count -gt 0) {
    Write-Host "$($failed.Count) install(s) failed. See reference/error-catalog.md:" -ForegroundColor Yellow
    Write-Host '  E-INSTALL-ABI   INSTALL_FAILED_NO_MATCHING_ABIS   -> wrong architecture' -ForegroundColor DarkGray
    Write-Host '  E-INSTALL-DOWN  INSTALL_FAILED_VERSION_DOWNGRADE  -> remove the newer build first' -ForegroundColor DarkGray
    Write-Host '  E-INSTALL-EXIST INSTALL_FAILED_UPDATE_INCOMPATIBLE-> signature mismatch, uninstall first' -ForegroundColor DarkGray
    Write-Host '  E-INSTALL-SDK   INSTALL_FAILED_OLDER_SDK          -> APK needs a newer Android' -ForegroundColor DarkGray
    Write-Host '  E-INSTALL-VERIFY INSTALL_FAILED_VERIFICATION_FAILURE -> firmware refuses sideloads' -ForegroundColor DarkGray
    Write-Host '  E-INSTALL-STALL adb install hangs (Android 14)    -> retried automatically via pm install' -ForegroundColor DarkGray
    Write-Host '  E-INSTALL-STORAGE INSTALL_FAILED_INSUFFICIENT_STORAGE -> device full' -ForegroundColor DarkGray
    exit 1
}

Write-Host 'All installs succeeded. Now prove they run: .\verify.ps1 -Package <pkg>' -ForegroundColor Green
