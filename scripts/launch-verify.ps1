#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Launch an app and prove it actually started.

.DESCRIPTION
    "It installed" is not "it works". This resolves the app's real launcher
    activity (many apps do not expose a standard MAIN/LAUNCHER component),
    starts it with am start -W, and then checks the crash buffer for a fresh
    entry. Reports three signals: resolved component, start result, crash state.

.PARAMETER Package
    One or more package names, e.g. org.example.app

.PARAMETER WaitSeconds
    How long to let the app settle before reading the crash buffer.

.EXAMPLE
    .\launch-verify.ps1 -Package org.xbmc.kodi, com.example.client
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string[]]$Package,

    [int]$WaitSeconds = 4,
    [string]$Serial
)

$ErrorActionPreference = 'Stop'
$adbScript = Join-Path $PSScriptRoot 'adb.ps1'

function Run-Adb([string]$cmd) {
    & $adbScript -Action shell -Command $cmd -Serial $Serial 2>&1
}

$crashBefore = (Run-Adb 'logcat -d -b crash -t 1') -join "`n"

$results = foreach ($pkg in $Package) {
    Write-Host "`n=== $pkg ===" -ForegroundColor Cyan

    # Not every app declares a MAIN/LAUNCHER intent filter. Ask the system.
    $resolve = (Run-Adb "cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg") -join ' '
    $component = [regex]::Match($resolve, '([A-Za-z0-9_.]+/[A-Za-z0-9_.$]+)').Groups[1].Value

    if (-not $component -or $component -notmatch '/') {
        Write-Host '  no launcher activity resolved' -ForegroundColor Yellow
        [pscustomobject]@{ Package = $pkg; Component = '(none)'; Started = 'NO'; Crashed = '?' }
        continue
    }

    Write-Host "  component: $component" -ForegroundColor DarkGray

    $start = (Run-Adb "am start -W -n $component") -join ' '
    $ok = $start -match 'Status: ok'
    $already = $start -match 'delivered to currently running top-most instance'

    if ($ok) {
        Write-Host ('  start: {0}' -f $(if ($already) { 'already running' } else { 'OK' })) -ForegroundColor Green
    } else {
        Write-Host "  start: FAILED" -ForegroundColor Red
        Write-Host "  $start" -ForegroundColor DarkGray
    }

    Start-Sleep -Seconds $WaitSeconds

    $crashNow = (Run-Adb 'logcat -d -b crash -t 1') -join "`n"
    $newCrash = ($crashNow -ne $crashBefore) -and ($crashNow -match $pkg)

    if ($newCrash) {
        Write-Host '  crash buffer: NEW ENTRY for this package' -ForegroundColor Red
    } else {
        Write-Host '  crash buffer: clean' -ForegroundColor Green
    }

    [pscustomobject]@{
        Package   = $pkg
        Component = $component
        Started   = if ($ok) { 'YES' } else { 'NO' }
        Crashed   = if ($newCrash) { 'YES' } else { 'no' }
    }
}

Write-Host ''
$results | Format-Table -AutoSize

$bad = @($results | Where-Object { $_.Started -eq 'NO' -or $_.Crashed -eq 'YES' })
if ($bad.Count -gt 0) {
    Write-Host "$($bad.Count) app(s) did not start cleanly." -ForegroundColor Yellow
    Write-Host 'Check reference/error-catalog.md -> E-APP-NO-LAUNCHER / E-APP-CRASH' -ForegroundColor DarkGray
    exit 1
}
Write-Host 'All apps launched cleanly.' -ForegroundColor Green
