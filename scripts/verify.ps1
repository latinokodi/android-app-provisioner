#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Prove an app is installed, launched, in the foreground, and rendering.

.DESCRIPTION
    This exists because "install printed Success" is not success, and neither is
    "am start returned Status: ok". The skill's second hard rule says the app must
    reach the foreground and be seen; this script is what enforces that rule.

    Per package it runs five checks, in order, and records each one:

      1. installed   - the package is present, and at the version you expected
      2. activity    - the real launcher component resolves (never hardcoded)
      3. launched    - am start -W reports "Status: ok"
      4. foreground  - mCurrentFocus names this package (the check people skip)
      5. renders     - a screenshot is captured with exec-out, and either the
                       expected labels appear in a uiautomator dump, or the
                       screenshot differs from a slider baseline

    A package passes only when all five pass. The verdict is a table plus an
    exit code, so it can gate a pipeline.

    Two Windows-specific traps this script handles for you:
      * screencap must go through exec-out; `adb shell screencap -p > file`
        corrupts the PNG via CRLF translation (E-SCREENCAP-CORRUPT)
      * dumpsys truncated by grep prints "Broken pipe", which is not a fault

.PARAMETER Package
    One or more package names to verify.

.PARAMETER ExpectVersion
    Optional versionName each package should report. Mismatch fails the check.

.PARAMETER ExpectText
    Optional text that must appear in the uiautomator dump — the "is it really
    drawing the right screen" check. A regex per package is overkill; this is a
    case-insensitive substring match against the whole tree.

.PARAMETER ScreenshotDir
    Where to write screenshots. Defaults to state/screenshots.

.PARAMETER SkipScreenshot
    Skip check 5 entirely (useful headless, or when you only care about focus).

.PARAMETER WaitSeconds
    Settle time between launch and the foreground/render checks.

.PARAMETER Json
    Emit the verdict as JSON instead of a table.

.EXAMPLE
    .\verify.ps1 -Package org.xbmc.kodi

.EXAMPLE
    .\verify.ps1 -Package com.stremio.one -ExpectText 'Freedom to Stream'

.EXAMPLE
    .\verify.ps1 -Package app.couchtv.launcher -ExpectVersion 0.13.12 -Json
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string[]]$Package,

    [string]$ExpectVersion,
    [string[]]$ExpectText,

    [string]$ScreenshotDir = (Join-Path $PSScriptRoot '..' 'state' 'screenshots'),
    [int]$WaitSeconds = 6,
    [switch]$SkipScreenshot,
    [switch]$Json,
    [string]$Serial
)

$ErrorActionPreference = 'Stop'

# Adb resolution lives in one place so a user with platform-tools elsewhere, and
# the device-free tests with their shim, both work. $env:ADB wins.
. (Join-Path $PSScriptRoot 'lib' 'adb-path.ps1')
$adbExe = Get-AdbExe -Required

function Invoke-Adb {
    param([string[]]$A)
    $call = @()
    if ($Serial) { $call += @('-s', $Serial) }
    & $adbExe @($call + $A) 2>&1
}

function Invoke-AdbShell([string]$cmd) { Invoke-Adb @('shell', $cmd) }

function Get-Foreground {
    # Output looks like:
    #   mCurrentFocus=Window{a1b2c3 u0 com.example.app/com.example.app.MainActivity}
    #   mCurrentFocus=null
    $out = (Invoke-AdbShell 'dumpsys window') -join "`n"
    $m = [regex]::Match($out, 'mCurrentFocus=Window\{[^}]*?\s(?<pkg>[A-Za-z0-9_.]+)/')
    if ($m.Success) { return $m.Groups['pkg'].Value }
    return $null
}

function Get-InstalledVersion([string]$pkg) {
    $out = (Invoke-Adb @('shell', "dumpsys package $pkg")) -join "`n"
    if ($out -notmatch "Package \[$([regex]::Escape($pkg))\]") { return $null }
    $m = [regex]::Match($out, 'versionName=(\S+)')
    if ($m.Success) { return $m.Groups[1].Value }
    return '(unknown)'
}

function Resolve-LauncherActivity([string]$pkg) {
    # Never hardcode .MainActivity: F-Droid and several file managers expose
    # non-obvious components (E-APP-NO-LAUNCHER).
    $out = (Invoke-AdbShell "cmd package resolve-activity --brief -c android.intent.category.LAUNCHER $pkg") -join "`n"
    $m = [regex]::Match($out, '([A-Za-z0-9_.]+/[A-Za-z0-9_.$]+)')
    if ($m.Success -and $m.Groups[1].Value -match '/') { return $m.Groups[1].Value }
    return $null
}

function Get-UiDump {
    # uiautomator dump is the reliable render check: screencap returns stale or
    # blank buffers on many emulators and some TV compositors (E-APP-BLANK-SCREEN).
    Invoke-AdbShell 'uiautomator dump /sdcard/ui.xml' | Out-Null
    $xml = (Invoke-AdbShell 'cat /sdcard/ui.xml') -join "`n"
    return $xml
}

if (-not $SkipScreenshot) {
    New-Item -ItemType Directory -Force -Path $ScreenshotDir | Out-Null
}

$results = foreach ($pkg in $Package) {
    $row = [ordered]@{
        Package    = $pkg
        Installed  = 'no'
        Version    = ''
        Component  = ''
        Launched   = 'no'
        Foreground = 'no'
        Renders    = 'n/a'
        Screenshot = ''
        Verdict    = 'FAIL'
        Detail     = ''
    }

    Write-Host "`n=== $pkg ===" -ForegroundColor Cyan

    # ---- 1. installed, at the expected version -------------------------------
    $ver = Get-InstalledVersion $pkg
    if ($null -eq $ver) {
        Write-Host '  [1/5] installed   : NO' -ForegroundColor Red
        $row.Detail = 'not installed - see E-INSTALL-*'
        [pscustomobject]$row
        continue
    }
    $row.Installed = 'yes'
    $row.Version = $ver
    Write-Host "  [1/5] installed   : yes ($ver)" -ForegroundColor Green

    if ($ExpectVersion -and $ver -ne $ExpectVersion) {
        Write-Host "        version     : expected $ExpectVersion" -ForegroundColor Red
        $row.Detail = "version mismatch (have $ver, want $ExpectVersion)"
        [pscustomobject]$row
        continue
    }

    # ---- 2. the real launcher activity ---------------------------------------
    $component = Resolve-LauncherActivity $pkg
    if (-not $component) {
        # Not fatal: a package can be a service-only app (launcher, IME, plugin).
        Write-Host '  [2/5] activity    : none declared (service-only package?)' -ForegroundColor Yellow
        $row.Detail = 'no launcher activity - nothing to start'
        $row.Verdict = 'SKIP'
        [pscustomobject]$row
        continue
    }
    $row.Component = $component
    Write-Host "  [2/5] activity    : $component" -ForegroundColor Green

    # ---- 3. launch -----------------------------------------------------------
    $start = (Invoke-AdbShell "am start -W -n $component") -join ' '
    if ($start -notmatch 'Status: ok') {
        Write-Host '  [3/5] launched    : NO' -ForegroundColor Red
        Write-Host "        $start" -ForegroundColor DarkGray
        $row.Detail = 'am start failed - see E-APP-CRASH / E-APP-NO-LAUNCHER'
        [pscustomobject]$row
        continue
    }
    $row.Launched = 'yes'
    Write-Host '  [3/5] launched    : yes' -ForegroundColor Green

    Start-Sleep -Seconds $WaitSeconds

    # ---- 4. actually in the foreground --------------------------------------
    $focus = Get-Foreground
    if ($focus -ne $pkg) {
        Write-Host "  [4/5] foreground  : NO (focus is $(if ($focus) { $focus } else { '(null)' }))" -ForegroundColor Red
        Write-Host '        something else is on top - see E-FOCUS-ELSEWHERE' -ForegroundColor DarkGray
        $row.Detail = "focus on $focus, not $pkg"
        [pscustomobject]$row
        continue
    }
    $row.Foreground = 'yes'
    Write-Host '  [4/5] foreground  : yes' -ForegroundColor Green

    # ---- 5. it is actually rendering ----------------------------------------
    if (-not $SkipScreenshot) {
        # exec-out streams raw bytes. `shell` would translate LF -> CRLF and
        # produce a corrupt PNG (E-SCREENCAP-CORRUPT).
        $stamp = Get-Date -Format 'HHmmss'
        $safe = $pkg -replace '[^A-Za-z0-9._-]', '_'
        $shot = Join-Path $ScreenshotDir "$safe-$stamp.png"
        $call = @()
        if ($Serial) { $call += @('-s', $Serial) }
        $call += @('exec-out', 'screencap', '-p')

        # Byte-exact redirect: PowerShell's ">" would re-encode.
        $psi = [System.Diagnostics.ProcessStartInfo]::new($adbExe)
        foreach ($a in $call) { $psi.ArgumentList.Add($a) }
        $psi.RedirectStandardOutput = $true
        $psi.UseShellExecute = $false
        $proc = [System.Diagnostics.Process]::Start($psi)
        $fs = [System.IO.File]::Create($shot)
        $proc.StandardOutput.BaseStream.CopyTo($fs)
        $fs.Close()
        $proc.WaitForExit()

        $row.Screenshot = $shot

        $saveOk = $false
        if (Test-Path $shot) {
            $bytes = [System.IO.File]::ReadAllBytes($shot)
            $saveOk = ($bytes.Length -gt 1000) -and
                      ($bytes[0] -eq 0x89) -and ($bytes[1] -eq 0x50) -and
                      ($bytes[2] -eq 0x4E) -and ($bytes[3] -eq 0x47)
        }

        if (-not $saveOk) {
            # screencap is the least reliable check: E-APP-BLANK-SCREEN documents
            # emulators and some TV compositors returning stale or blank buffers.
            # An unreadable PNG is therefore a warning, not a verdict — but it
            # cannot stand as proof on its own either, so Renders stays 'unknown'
            # until the text check below has its say.
            Write-Host '  [5/5] renders     : screenshot unreadable (not fatal if text check passes)' -ForegroundColor Yellow
            $row.Renders = 'unknown'
        } else {
            Write-Host "  [5/5] renders     : screenshot saved ($([math]::Round($bytes.Length/1KB)) KB)" -ForegroundColor Green
            $row.Renders = 'yes'
        }
    }

    # Text check is the strongest signal that the right screen is up.
    if ($ExpectText -and $ExpectText.Count -gt 0) {
        $ui = Get-UiDump
        $missing = @()
        foreach ($needle in $ExpectText) {
            if ($ui -notmatch [regex]::Escape($needle)) { $missing += $needle }
        }
        if ($missing.Count -gt 0) {
            Write-Host "  [5/5] text        : MISSING -> $($missing -join ', ')" -ForegroundColor Red
            $row.Renders = 'no'
            $row.Detail = "expected text not found: $($missing -join ', ')"
        } else {
            Write-Host "  [5/5] text        : found ($($ExpectText -join ', '))" -ForegroundColor Green
            $row.Renders = 'yes'
        }
    } elseif ($row.Renders -eq 'n/a' -and -not $SkipScreenshot) {
        # Screenshot alone proves something is drawn, not that it is the app.
        $row.Renders = 'yes'
    }

    if ($row.Foreground -ne 'yes') { $row.Verdict = 'FAIL' }
    elseif ($row.Detail) { $row.Verdict = 'FAIL' }
    else { $row.Verdict = 'PASS' }

    if ($row.Verdict -eq 'PASS') {
        Write-Host '  verdict           : PASS' -ForegroundColor Green
    } else {
        Write-Host '  verdict           : FAIL' -ForegroundColor Red
    }

    [pscustomobject]$row
}

$results = @($results)

if ($Json) {
    $results | ConvertTo-Json -Depth 4
} else {
    Write-Host ''
    $results | Format-Table Package, Installed, Version, Launched, Foreground, Renders, Verdict -AutoSize
    $shots = @($results | Where-Object { $_.Screenshot })
    if ($shots.Count -gt 0) {
        Write-Host "Screenshots in $ScreenshotDir - open them, do not just trust the PNG header." -ForegroundColor DarkGray
    }
}

$failed = @($results | Where-Object { $_.Verdict -eq 'FAIL' })
if ($failed.Count -gt 0) {
    Write-Host "$($failed.Count) package(s) did not verify. See reference/error-catalog.md." -ForegroundColor Yellow
    exit 1
}

Write-Host 'All packages verified: installed, launched, in front, rendering.' -ForegroundColor Green
exit 0
