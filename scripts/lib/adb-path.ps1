#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Resolve the adb executable, honouring an explicit override.

.DESCRIPTION
    Every script needs the same three-step lookup, and having it duplicated is how
    they drifted. Precedence:

      1. $env:ADB            — explicit override, also what the test harness uses
      2. <toolkit>/adb/adb.exe  — the minimal install created by adb.ps1 -Action setup
      3. adb on PATH

    $env:ADB exists for two real reasons: a user may have a platform-tools copy
    somewhere unusual, and the device-free tests need to substitute a shim. It is
    not a convenience parameter.

    Dot-source this file, then call Get-AdbExe. It never throws on a missing adb
    unless -Required is set, so callers can produce their own error message with
    the right remediation in it.
#>
[CmdletBinding()]
param()

function Get-AdbExe {
    param(
        [switch]$Required
    )

    if ($env:ADB -and (Test-Path $env:ADB)) {
        return (Resolve-Path $env:ADB).Path
    }

    $local = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'adb' 'adb.exe'
    if (Test-Path $local) { return $local }

    $onPath = Get-Command adb -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }

    if ($Required) {
        throw @'
ADB not found.

  Windows : .\scripts\adb.ps1 -Action setup
  macOS/Linux : ./scripts/posix/adb.sh setup

Or point at an existing binary:
  $env:ADB = 'C:\path\to\adb.exe'
'@
    }
    return $null
}
