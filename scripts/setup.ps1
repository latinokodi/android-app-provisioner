#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Turn an installed app into a configured one, by asking at each step.

.DESCRIPTION
    Installing is half the job. Every app has post-install setup — an account to
    create, a folder to pick, a permission to grant, a dock to populate — and that
    work was documented only as scattered warnings, so an agent had no way to walk
    a user through it.

    Each app's steps live in the registry under `setup:`, classified by who can do
    them:

      auto    the toolkit can do it over adb right now
      manual  only the user can, on the device, with the remote
      offer   optional; ask rather than assume

    This script reports what remains for a package, runs the `auto` steps that have
    a known adb command, and prints exactly what to tell the user for the rest. It
    never performs a `manual` step and never a password: those are the user's.

.PARAMETER Package
    One or more installed package names, or registry ids.

.PARAMETER All
    Every app in the registry that is currently installed on the device.

.PARAMETER Only
    Limit to one class of step: auto, manual or offer.

.PARAMETER Run
    Actually perform the `auto` steps. Without it you get the plan only, which is
    the safe default: some steps grant sensitive permissions.

.PARAMETER Yes
    Do not prompt before each auto step.

.PARAMETER Json
    Machine-readable plan.

.EXAMPLE
    .\setup.ps1 -Package org.xbmc.kodi

.EXAMPLE
    .\setup.ps1 -All

.EXAMPLE
    .\setup.ps1 -Package lemuroid -Run
#>
[CmdletBinding()]
param(
    [string[]]$Package,
    [switch]$All,
    [ValidateSet('auto', 'manual', 'offer')]
    [string]$Only,
    [switch]$Run,
    [switch]$Yes,
    [switch]$Json,
    [string]$Serial,
    [string]$Registry = (Join-Path $PSScriptRoot '..' 'reference' 'registry' 'apps.yaml')
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'lib' 'registry.ps1')
. (Join-Path $PSScriptRoot 'lib' 'adb-path.ps1')

$adbExe = Get-AdbExe -Required

function Invoke-Adb {
    param([string[]]$A)
    $call = @()
    if ($Serial) { $call += @('-s', $Serial) }
    & $adbExe @($call + $A) 2>&1
}

function Get-InstalledPackages {
    $out = (Invoke-Adb @('shell', 'pm list packages -3')) -join "`n"
    return @([regex]::Matches($out, 'package:(?<p>[A-Za-z0-9_.]+)') |
             ForEach-Object { $_.Groups['p'].Value })
}

function Test-StepCheck {
    <#
        A recorded verification succeeded when the device output contains every
        expected substring. Absence of an expectation means "the command ran", not
        "the world changed" — so callers must not treat that as verified.
    #>
    param([string]$Output, [string]$Expect)

    if (-not $Expect) { return $true }
    foreach ($needle in ($Expect -split '\|')) {
        $n = $needle.Trim()
        if ($n -and $Output -notmatch [regex]::Escape($n)) { return $false }
    }
    return $true
}

# --- pick the apps --------------------------------------------------------
try {
    $doc = Read-AppRegistry -Path $Registry
} catch {
    Write-Host "Cannot read the app registry: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
$apps = @($doc['apps'])

$installed = @(Get-InstalledPackages)

$wanted = if ($All) {
    @($apps | Where-Object { $installed -contains $_['package'] })
} else {
    if (-not $Package) { throw 'Pass -Package <pkg|id> or -All.' }
    $hits = foreach ($want in $Package) {
        $hit = $apps | Where-Object {
            $_['package'] -eq $want -or $_['id'] -eq $want -or $_['name'] -eq $want
        } | Select-Object -First 1
        if (-not $hit) {
            Write-Host "No app '$want' in the registry - skipping." -ForegroundColor Yellow
            continue
        }
        $hit
    }
    @($hits)
}

if ($wanted.Count -eq 0) {
    Write-Host 'Nothing to configure.' -ForegroundColor Yellow
    exit 0
}

# --- build the plan -------------------------------------------------------
$plan = foreach ($a in $wanted) {
    $steps = @($a['setup'] | Where-Object { $_ })
    if ($Only) { $steps = @($steps | Where-Object { $_['kind'] -eq $Only }) }

    [pscustomobject]@{
        Id      = $a['id']
        Name    = $a['name']
        Package = $a['package']
        Installed = ($installed -contains $a['package'])
        Steps   = $steps
    }
}
$plan = @($plan)

if ($Json) {
    $plan | Select-Object Id, Name, Package, Installed, @{n='Steps';e={$_.Steps}} | ConvertTo-Json -Depth 5
    exit 0
}

# --- walk it --------------------------------------------------------------
$executed = 0
$failed = 0

foreach ($entry in $plan) {
    Write-Host ''
    Write-Host "=== $($entry.Name)  [$($entry.Package)] ===" -ForegroundColor Cyan

    if (-not $entry.Installed) {
        Write-Host '  Not installed on this device - install it first (Phase 3), then come back.' -ForegroundColor Yellow
        continue
    }

    if ($entry.Steps.Count -eq 0) {
        Write-Host '  No setup steps recorded for this app.' -ForegroundColor DarkGray
        continue
    }

    $i = 0
    foreach ($step in $entry.Steps) {
        $i++
        $kind = $step['kind']
        $label = switch ($kind) {
            'auto'   { 'toolkit' }
            'manual' { 'YOU     ' }
            'offer'  { 'optional' }
            default  { $kind }
        }
        $colour = switch ($kind) {
            'auto'   { 'Green' }
            'manual' { 'Yellow' }
            'offer'  { 'DarkGray' }
            default  { 'White' }
        }

        Write-Host ("  [{0}] {1}  {2}" -f $i, $label, $step['what']) -ForegroundColor $colour
        Write-Host ("       how: {0}" -f $step['how']) -ForegroundColor DarkGray
        if ($step['why']) {
            Write-Host ("       why: {0}" -f $step['why']) -ForegroundColor DarkGray
        }

        if ($kind -ne 'auto' -or -not $Run) { continue }

        # Only steps with a concrete adb command are executable. The `how` field is
        # prose for a human, so the command has to be recognisable.
        #
        # The registry writes these as:  adb shell "mkdir -p /a /b"
        # The quotes are for a human's shell, not for adb: passing them through
        # makes the device's sh look for a binary called "pm grant ...". Strip them.
        $cmd = $null
        if ($step['how'] -match 'adb (?:shell|pull|push|install)\s+(?<c>.+)$') {
            $cmd = $Matches['c'].Trim()
            if ($cmd -match '^"(?<inner>.*)"$' -or $cmd -match '^''(?<inner>.*)''$') { $cmd = $Matches['inner'] }
        }

        if (-not $cmd) {
            Write-Host '       (no automatable command recorded - treat as manual)' -ForegroundColor DarkGray
            continue
        }

        # Not every recorded command is a shell command; push/pull are adb verbs.
        $verb = if ($step['how'] -match 'adb (shell|pull|push|install)') { $Matches[1] } else { 'shell' }
        $adbArgs = if ($verb -eq 'shell') { @('shell', $cmd) } else { @($verb) + ($cmd -split '\s+') }

        if (-not $Yes) {
            $answer = Read-Host "       Run this now? [y/N]"
            if ($answer -notmatch '^[Yy]') {
                Write-Host '       skipped' -ForegroundColor DarkGray
                continue
            }
        }

        Write-Host "       > adb $($adbArgs -join ' ')" -ForegroundColor DarkGray
        $out = (Invoke-Adb $adbArgs) -join "`n"
        if ($out.Trim()) { Write-Host "       $($out.Trim())" -ForegroundColor DarkGray }

        # adb printing nothing and exiting 0 is not proof the step took effect.
        # `cmd notification allow_listener` in particular reports success without
        # persisting, and `pm grant` can be a no-op on a restricted build. Where the
        # registry records a check, run it.
        $verdict = 'applied'
        # A shell-level complaint means the command never ran, even though adb
        # returns 0. "no closing quote" is the one that caught us: the quoting was
        # wrong, so the device's sh rejected the whole line.
        if ($out -match 'Exception|Error|denied|not found|not allowed|no closing quote|syntax error|unexpected token') {
            $verdict = 'failed'
        }

        if ($step['check']) {
            $checkArgs = @('shell') + ($step['check'] -replace '^adb shell ', '').Split(';')
            $checkOut = (Invoke-Adb $checkArgs) -join "`n"
            if ($verdict -eq 'applied' -and -not (Test-StepCheck $checkOut $step['expect'])) {
                $verdict = 'unverified'
            }
        }

        switch ($verdict) {
            'applied'    { $executed++ }
            'failed'     { $failed++ }
            'unverified' {
                Write-Host '       reported success but the check disagrees - see error-catalog.md' -ForegroundColor Yellow
                $failed++
            }
        }
        if ($verdict -ne 'applied') {
            Write-Host "       $verdict" -ForegroundColor Red
        }
    }
}

Write-Host ''
if (-not $Run) {
    Write-Host 'Plan only. Re-run with -Run to apply the toolkit-step commands.' -ForegroundColor DarkGray
}
Write-Host "$executed toolkit step(s) applied, $failed failed." -ForegroundColor $(if ($failed) { 'Yellow' } else { 'Green' })
Write-Host 'Anything labelled YOU needs the user to act on the device - do not report it done for them.' -ForegroundColor DarkGray
exit $(if ($failed) { 1 } else { 0 })
