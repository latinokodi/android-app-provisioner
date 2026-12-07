#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Safe read/write helper for an app's SharedPreferences XML files.

.DESCRIPTION
    Editing an app's preferences is powerful and easy to get wrong. This script
    enforces the three rules that matter:

      1. NEVER write while the app process is alive. Android caches
         SharedPreferences in memory and flushes the stale copy over your edit
         when the process exits. This script force-stops first and refuses to
         continue if the process persists.
      2. ALWAYS back up before writing.
      3. ALWAYS restore the correct owner and mode after writing, or the app
         silently loses read access on next start.

.PARAMETER Package
    Target package, e.g. org.example.app

.PARAMETER Action
    list   Show the current preference files
    read   Print one preference file
    write  Push a local XML file into the app's prefs (app is stopped first)
    backup Pull all preference files to a local directory
    stop   Force-stop the package

.PARAMETER Name
    Preference file name without .xml, e.g. "player_settings".

.PARAMETER LocalFile
    Local XML file to push for -Action write.

.EXAMPLE
    .\app-prefs.ps1 -Package com.example.app -Action list
    .\app-prefs.ps1 -Package com.example.app -Action read -Name player_settings
    .\app-prefs.ps1 -Package com.example.app -Action write -Name player_settings -LocalFile .\new.xml
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Package,

    [ValidateSet('list', 'read', 'write', 'backup', 'stop')]
    [string]$Action = 'list',

    [string]$Name,
    [string]$LocalFile,
    [string]$Serial,
    [string]$BackupDir = (Join-Path $PSScriptRoot '..' 'backups')
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib' 'adb-path.ps1')
$adbExe = Get-AdbExe -Required

$call = @()
if ($Serial) { $call += @('-s', $Serial) }

function Invoke-Adb { param([string[]]$A) & $adbExe @($call + $A) 2>&1 }
function Parse-Uid([string]$pkg) {
    $out = (Invoke-Adb @('shell', "dumpsys package $pkg | grep -m1 userId=")) -join ' '
    $m = [regex]::Match($out, 'userId=(\d+)')
    if (-not $m.Success) { throw "Could not read uid for $pkg" }
    return $m.Groups[1].Value
}

# Root is required to touch /data/data. Verify rather than assume.
$isRoot = ((Invoke-Adb @('shell', 'id -u')) -join '').Trim() -eq '0'
if (-not $isRoot) {
    throw @'
Not running as root. Preference files live in /data/data/<pkg>/shared_prefs,
which is unreadable without root.

Do this instead:
  - Configure through the app UI, OR
  - Use a rooted emulator, OR
  - Use adb backup / a rooted workflow your device supports.
'@
}

$prefsDir = "/data/data/$Package/shared_prefs"

switch ($Action) {

    'stop' {
        Invoke-Adb @('shell', "am force-stop $Package") | Out-Null
        Start-Sleep -Milliseconds 700
        $still = (Invoke-Adb @('shell', "pidof $Package")) -join ''
        if ($still.Trim()) {
            Write-Host "Process still alive after force-stop. Refusing to write." -ForegroundColor Red
            Write-Host "Remaining pid: $($still.Trim())" -ForegroundColor DarkGray
            exit 1
        }
        Write-Host 'App stopped; safe to write preferences.' -ForegroundColor Green
    }

    'list' {
        Invoke-Adb @('shell', "ls -l $prefsDir")
    }

    'read' {
        if (-not $Name) { throw '-Name is required for read.' }
        Invoke-Adb @('shell', "cat $prefsDir/$Name.xml")
    }

    'backup' {
        New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $dest = Join-Path $BackupDir "$Package-$stamp"
        New-Item -ItemType Directory -Force -Path $dest | Out-Null

        $files = (Invoke-Adb @('shell', "ls $prefsDir")) -join "`n"
        $count = 0
        foreach ($f in ($files -split "`n" | Where-Object { $_ -match '\.xml$' })) {
            $remote = "$prefsDir/$($f.Trim())"
            & $adbExe @($call + @('pull', $remote, (Join-Path $dest $f.Trim()))) 2>&1 | Out-Null
            $count++
        }
        Write-Host "Backed up $count file(s) to $dest" -ForegroundColor Green
    }

    'write' {
        if (-not $Name) { throw '-Name is required for write.' }
        if (-not $LocalFile) { throw '-LocalFile is required for write.' }
        if (-not (Test-Path $LocalFile)) { throw "LocalFile not found: $LocalFile" }

        # Rule 1: app must be dead.
        Invoke-Adb @('shell', "am force-stop $Package") | Out-Null
        Start-Sleep -Milliseconds 800
        $pidAlive = ((Invoke-Adb @('shell', "pidof $Package")) -join '').Trim()
        if ($pidAlive) { throw "Refusing to write: $Package still running (pid $pidAlive)." }

        # Rule 2: back up first.
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $bdir = Join-Path $BackupDir "$Package-$stamp"
        New-Item -ItemType Directory -Force -Path $bdir | Out-Null
        & $adbExe @($call + @('pull', "$prefsDir/$Name.xml", (Join-Path $bdir "$Name.xml"))) 2>&1 | Out-Null

        # Write, then Rule 3: fix ownership/mode.
        $tmp = "/data/local/tmp/$Name.xml"
        & $adbExe @($call + @('push', $LocalFile, $tmp)) 2>&1 | Out-Null

        $uid = Parse-Uid $Package
        Invoke-Adb @('shell', "cp $tmp $prefsDir/$Name.xml && chown u0_a$uid:u0_a$uid $prefsDir/$Name.xml && chmod 660 $prefsDir/$Name.xml && ls -l $prefsDir/$Name.xml")

        Write-Host "`nWrote $Name.xml. Backup in $bdir" -ForegroundColor Green
        Write-Host 'Start the app once now so it loads the value; do not push again afterwards.' -ForegroundColor Yellow
    }
}
