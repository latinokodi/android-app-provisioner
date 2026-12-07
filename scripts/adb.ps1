#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Minimal ADB toolkit — download, detect, and query Android devices.

.DESCRIPTION
    Installs only the files ADB actually needs (adb.exe plus the two Windows USB
    bridge DLLs) instead of the full platform-tools bundle, which also ships
    fastboot, sqlite3, mke2fs and other binaries that are irrelevant if all you
    want to do is talk to a running device.

.PARAMETER Action
    setup        Download and install a minimal ADB into ./adb
    setup-tools  Fetch aapt2 into ./tools (needed by apk-verify)
    detect       Start the server and list attached devices
    prop         Read a system property from the selected device
    shell        Run an arbitrary shell command
    connect      Connect to a network/emulator endpoint

.PARAMETER Prop
    Property name for -Action prop.

.PARAMETER Endpoint
    host:port for -Action connect.

.PARAMETER Command
    Shell command for -Action shell.

.PARAMETER Serial
    Target device serial. Defaults to the single attached device.

.EXAMPLE
    .\adb.ps1 -Action setup
    .\adb.ps1 -Action detect
    .\adb.ps1 -Action prop -Prop ro.product.cpu.abilist
#>
[CmdletBinding()]
param(
    [ValidateSet('setup', 'setup-tools', 'detect', 'prop', 'shell', 'connect', 'verify')]
    [string]$Action = 'detect',

    [string]$Prop,
    [string]$Endpoint,
    [string]$Command,
    [string]$Serial,

    [string]$InstallDir = (Join-Path $PSScriptRoot '..' 'adb'),
    [string]$ToolsDir = (Join-Path $PSScriptRoot '..' 'tools')
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# Official Google-hosted platform-tools. This is the only upstream we trust.
$PlatformToolsUrl = 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip'

function Get-AdbPath {
    $candidates = @(
        (Join-Path $InstallDir 'adb.exe'),
        (Join-Path $InstallDir 'adb')
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { return $c }
    }
    $onPath = Get-Command adb -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    throw "ADB not found. Run: $($MyInvocation.MyCommand.Name) -Action setup"
}

function Invoke-Adb {
    param([string[]]$AdbArgs)
    $adb = Get-AdbPath
    $final = @()
    if ($Serial) { $final += @('-s', $Serial) }
    $final += $AdbArgs
    & $adb @final 2>&1
}

function Resolve-Serial {
    if ($Serial) { return $Serial }
    $lines = & (Get-AdbPath) devices 2>&1 |
             Select-Object -Skip 1 |
             Where-Object { $_ -match '\s+device\s*$' -or $_ -match '\s+device\s' }
    $serials = @($lines | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ })
    if ($serials.Count -eq 1) { return $serials[0] }
    if ($serials.Count -eq 0) { throw 'No authorised device attached. See reference/error-catalog.md (E-DEVICE-404).' }
    throw "Multiple devices attached ($($serials -join ', ')). Pass -Serial explicitly."
}

switch ($Action) {

    'setup' {
        New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
        $zip = Join-Path ([System.IO.Path]::GetTempPath()) 'platform-tools.zip'

        Write-Host '[1/5] Downloading official platform-tools...' -ForegroundColor Cyan
        Invoke-WebRequest -Uri $PlatformToolsUrl -OutFile $zip -UseBasicParsing

        Write-Host '[2/5] Extracting...' -ForegroundColor Cyan
        $staging = Join-Path ([System.IO.Path]::GetTempPath()) ("pt-" + [guid]::NewGuid())
        Expand-Archive -Path $zip -DestinationPath $staging -Force

        # Only the files required to talk to a device. Everything else is noise.
        Write-Host '[3/5] Copying minimal set...' -ForegroundColor Cyan
        $src = Join-Path $staging 'platform-tools'
        $keep = @('adb.exe', 'AdbWinApi.dll', 'AdbWinUsbApi.dll', 'NOTICE.txt', 'source.properties')
        foreach ($f in $keep) {
            $p = Join-Path $src $f
            if (Test-Path $p) { Copy-Item $p -Destination $InstallDir -Force }
        }

        Write-Host '[4/5] Cleaning up...' -ForegroundColor Cyan
        Remove-Item -Recurse -Force $staging -ErrorAction SilentlyContinue
        Remove-Item -Force $zip -ErrorAction SilentlyContinue

        Write-Host '[5/5] Verifying...' -ForegroundColor Cyan
        $adb = Join-Path $InstallDir 'adb.exe'
        & $adb version

        $sizeMb = [math]::Round(((Get-ChildItem $InstallDir -File | Measure-Object Length -Sum).Sum / 1MB), 2)
        Write-Host "`nInstalled to $InstallDir ($sizeMb MB)" -ForegroundColor Green
        Write-Host 'Note: ADB stores keys in %USERPROFILE%\.android, outside this folder.'
    }

    'setup-tools' {
        # apk-verify needs aapt2. Google ships it inside build-tools, which is a
        # large download; the standalone build-tools zip is the smallest official
        # source. Prefer an existing copy over downloading anything.
        New-Item -ItemType Directory -Force -Path $ToolsDir | Out-Null
        $dest = Join-Path $ToolsDir 'aapt2.exe'

        if (Test-Path $dest) {
            Write-Host "aapt2 already present: $dest" -ForegroundColor Green
            & $dest version
            exit 0
        }

        # 1. Borrow one from an installed SDK, if there is one.
        $sdkRoots = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT,
                      (Join-Path $env:LOCALAPPDATA 'Android\Sdk')) |
                    Where-Object { $_ -and (Test-Path $_) }
        foreach ($root in $sdkRoots) {
            $hit = Get-ChildItem (Join-Path $root 'build-tools') -Recurse -Filter 'aapt2.exe' `
                     -ErrorAction SilentlyContinue |
                   Sort-Object FullName -Descending | Select-Object -First 1
            if ($hit) {
                Copy-Item $hit.FullName -Destination $dest -Force
                Write-Host "Copied aapt2 from $($hit.FullName)" -ForegroundColor Green
                & $dest version
                exit 0
            }
        }

        Write-Host 'No local aapt2 found. Downloading Android command-line tools...' -ForegroundColor Cyan
        Write-Host '  (this is a ~130 MB download; interrupt with Ctrl+C and set it up manually if you prefer)' -ForegroundColor DarkGray

        $zip = Join-Path ([System.IO.Path]::GetTempPath()) 'cmdline-tools.zip'
        $url = 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip'
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing

        $staging = Join-Path ([System.IO.Path]::GetTempPath()) ("bt-" + [guid]::NewGuid())
        Expand-Archive -Path $zip -DestinationPath $staging -Force

        $found = Get-ChildItem $staging -Recurse -Filter 'aapt2.exe' -ErrorAction SilentlyContinue |
                 Select-Object -First 1
        if (-not $found) { throw 'aapt2.exe was not inside the downloaded bundle.' }

        Copy-Item $found.FullName -Destination $dest -Force
        Remove-Item -Recurse -Force $staging -ErrorAction SilentlyContinue
        Remove-Item -Force $zip -ErrorAction SilentlyContinue

        Write-Host "Installed $dest" -ForegroundColor Green
        & $dest version
    }

    'verify' {
        # One-shot environment check: is the toolkit usable right now?
        $problems = @()

        try { $adb = Get-AdbPath } catch { $adb = $null; $problems += 'adb missing - run: .\adb.ps1 -Action setup' }
        if ($adb) {
            $v = (& $adb version 2>&1 | Select-Object -First 1)
            Write-Host "adb   : $v" -ForegroundColor Green
        }

        $aapt2 = Join-Path $ToolsDir 'aapt2.exe'
        if (Test-Path $aapt2) {
            Write-Host "aapt2 : $aapt2" -ForegroundColor Green
        } else {
            $problems += 'aapt2 missing - run: .\adb.ps1 -Action setup-tools'
        }

        if ($problems.Count -gt 0) {
            Write-Host ''
            foreach ($p in $problems) { Write-Host "  ! $p" -ForegroundColor Yellow }
            exit 1
        }
        Write-Host ''
        Write-Host 'Environment ready.' -ForegroundColor Green
    }

    'detect' {
        & (Get-AdbPath) start-server 2>&1 | Out-Null
        Write-Host '=== Attached devices ===' -ForegroundColor Cyan
        & (Get-AdbPath) devices -l
        Write-Host "`nEmulator target? Check reference/device-connections.md for the port." -ForegroundColor DarkGray
    }

    'connect' {
        if (-not $Endpoint) { throw '-Endpoint host:port is required.' }
        & (Get-AdbPath) connect $Endpoint
    }

    'prop' {
        if (-not $Prop) { throw '-Prop is required.' }
        $Serial = Resolve-Serial
        (Invoke-Adb @('shell', "getprop $Prop")) -join "`n"
    }

    'shell' {
        if (-not $Command) { throw '-Command is required.' }
        $Serial = Resolve-Serial
        Invoke-Adb @('shell', $Command)
    }
}
