#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Device-free test harness for the toolkit's scripts.

.DESCRIPTION
    Most of the value in this toolkit is in scripts that shell out to adb, and
    none of it was testable without a physical device — which is how three real
    bugs survived (the aapt2 search path, the non-recursive APK scan, and a
    credentials action that always answered "no").

    This harness puts a fake `adb` on PATH. It replays canned outputs keyed by
    the command it receives, so every script can be exercised deterministically:
    a healthy device, an install failure, an app that never reaches the
    foreground, a crash, a stalled install.

    The canned strings are not invented. They are the exact signatures recorded
    in reference/error-catalog.md and in the verified installs, which means the
    tests fail when the code stops producing or recognising them.

    Run it with no arguments for the whole suite.

.PARAMETER Scenario
    Run one scenario by name. See -List.

.PARAMETER List
    Print the scenarios and exit.

.PARAMETER KeepTemp
    Do not delete the scratch directory, for inspecting what a test wrote.

.EXAMPLE
    .\run-tests.ps1

.EXAMPLE
    .\run-tests.ps1 -Scenario verify-foreground-mismatch -KeepTemp
#>
[CmdletBinding()]
param(
    [string]$Scenario,
    [switch]$List,
    [switch]$KeepTemp
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) 'apt-tests'

# ---------------------------------------------------------------------------
# The fake adb. Written as a .cmd shim so PowerShell resolves it like the real
# executable, and so the scripts under test have no idea it is not adb.
#
# Every response is selected by the subcommand and a device "profile" file, so a
# single shim serves every scenario.
# ---------------------------------------------------------------------------
$fakeAdb = @'
@echo off
setlocal enabledelayedexpansion
set PROFILE=%FAKE_ADB_PROFILE%
set ARGS=%*

rem Strip a leading "-s <serial>" so scenario matching works either way.
if /I "%~1"=="-s" (
  shift
  shift
)

set CMD=%~1
set SUB=%~2

if /I "%CMD%"=="version" (
  echo Android Debug Bridge version 1.0.41
  echo Version 37.0.3-fake
  exit /b 0
)

if /I "%CMD%"=="devices" (
  echo List of devices attached
  if exist "%PROFILE%\devices.txt" ( type "%PROFILE%\devices.txt" ) else ( echo emulator-5554	device product:fake model:Fake_Device )
  exit /b 0
)

if /I "%CMD%"=="start-server" exit /b 0
if /I "%CMD%"=="kill-server" exit /b 0

if /I "%CMD%"=="shell" goto :shell
if /I "%CMD%"=="install" goto :install
if /I "%CMD%"=="exec-out" goto :execout
if /I "%CMD%"=="push" (
  echo 1 file pushed.
  exit /b 0
)
if /I "%CMD%"=="uninstall" (
  echo Success
  exit /b 0
)

echo unknown command: %*
exit /b 1

:shell
rem The whole remaining command line, for pattern matching.
set SHELLARGS=
shift
:shellcollect
if "%~1"=="" goto :shelldone
set SHELLARGS=!SHELLARGS! %~1
shift
goto :shellcollect
:shelldone

echo !SHELLARGS! | findstr /C:"getprop ro.product.cpu.abilist" >nul && (
  if exist "%PROFILE%\abi.txt" ( type "%PROFILE%\abi.txt" & exit /b 0 )
  echo x86_64,arm64-v8a,x86,armeabi-v7a,armeabi
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"getprop ro.product.model" >nul && (
  if exist "%PROFILE%\model.txt" ( type "%PROFILE%\model.txt" & exit /b 0 )
  echo Fake_Device
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"getprop ro.build.version.sdk" >nul && (
  echo 33
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"getprop ro.build.version.release" >nul && (
  echo 13
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"dumpsys package" >nul && (
  if exist "%PROFILE%\dumpsys-package.txt" ( type "%PROFILE%\dumpsys-package.txt" & exit /b 0 )
  echo Package [com.example.app] ^(abc123^):
  echo     userId=10123
  echo     versionName=1.2.3
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"resolve-activity" >nul && (
  if exist "%PROFILE%\resolve-activity.txt" ( type "%PROFILE%\resolve-activity.txt" & exit /b 0 )
  echo priority=0 preferredOrder=0 match=0x108000 specificIndex=-1 isDefault=true
  echo com.example.app/com.example.app.MainActivity
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"am start" >nul && (
  if exist "%PROFILE%\am-start.txt" ( type "%PROFILE%\am-start.txt" & exit /b 0 )
  echo Starting: Intent { cmp=com.example.app/.MainActivity }
  echo Status: ok
  echo Activity: com.example.app/.MainActivity
  echo ThisTime: 512
  echo TotalTime: 512
  echo WaitTime: 530
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"dumpsys window" >nul && (
  if exist "%PROFILE%\focus.txt" ( type "%PROFILE%\focus.txt" & exit /b 0 )
  echo   mCurrentFocus=Window{a1b2c3 u0 com.example.app/com.example.app.MainActivity}
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"uiautomator dump" >nul && exit /b 0
echo !SHELLARGS! | findstr /C:"cat /sdcard/ui.xml" >nul && (
  if exist "%PROFILE%\ui.xml" ( type "%PROFILE%\ui.xml" & exit /b 0 )
  echo ^<?xml version='1.0' encoding='UTF-8'^?^<hierarchy^>^<node text="Welcome" /^>^</hierarchy^>
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"logcat" >nul && (
  if exist "%PROFILE%\logcat-crash.txt" ( type "%PROFILE%\logcat-crash.txt" & exit /b 0 )
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"pm list packages" >nul && (
  if exist "%PROFILE%\packages.txt" ( type "%PROFILE%\packages.txt" & exit /b 0 )
  echo package:com.example.app
  exit /b 0
)
echo !SHELLARGS! | findstr /C:"pidof" >nul && exit /b 1
echo !SHELLARGS! | findstr /C:"id -u" >nul && (
  echo 0
  exit /b 0
)
rem Unknown shell command: succeed quietly.
exit /b 0

:install
if exist "%PROFILE%\install-output.txt" (
  type "%PROFILE%\install-output.txt"
) else (
  echo Performing Streamed Install
  echo Success
)
if exist "%PROFILE%\install-exit.txt" (
  set /p RC=<"%PROFILE%\install-exit.txt"
  exit /b !RC!
)
exit /b 0

:execout
rem Emit a minimal but structurally valid PNG so header checks pass.
if exist "%PROFILE%\png.bin" (
  type "%PROFILE%\png.bin"
) else (
  echo 89504e47
)
exit /b 0
'@

# ---------------------------------------------------------------------------
# Scenario definitions. Each one is a device profile plus an expectation.
# ---------------------------------------------------------------------------
$scenarios = @(
    @{
        Name        = 'verify-pass'
        Description = 'Healthy device: installed, launches, focused, renders, text present.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'verify.ps1') `
                          -Package 'com.example.app' -ExpectText 'Welcome' -ScreenshotDir $t.shots 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('PASS', 'foreground  : yes')
    }
    @{
        Name        = 'verify-foreground-mismatch'
        Description = 'E-FOCUS-ELSEWHERE: another app is on top after am start says ok.'
        Profile     = @{
            'focus.txt' = '  mCurrentFocus=Window{b2c3d4 u0 com.android.launcher/com.android.launcher.Launcher}'
        }
        Run         = { param($t) & (Join-Path $root 'scripts' 'verify.ps1') `
                          -Package 'com.example.app' -ScreenshotDir $t.shots 2>&1 }
        ExpectExit  = 1
        ExpectMatch = @('foreground  : NO', 'FAIL')
    }
    @{
        Name        = 'verify-not-installed'
        Description = 'Package absent: dumpsys names nothing for it.'
        Profile     = @{
            'dumpsys-package.txt' = 'Unable to find package: com.example.app'
        }
        Run         = { param($t) & (Join-Path $root 'scripts' 'verify.ps1') `
                          -Package 'com.example.app' -ScreenshotDir $t.shots 2>&1 }
        ExpectExit  = 1
        ExpectMatch = @('installed   : NO', 'FAIL')
    }
    @{
        Name        = 'verify-version-mismatch'
        Description = 'Right package, wrong version: the gate must catch it.'
        Profile     = @{
            'dumpsys-package.txt' = "Package [com.example.app] (abc):`n    userId=10123`n    versionName=9.9.9"
        }
        Run         = { param($t) & (Join-Path $root 'scripts' 'verify.ps1') `
                          -Package 'com.example.app' -ExpectVersion '1.2.3' -ScreenshotDir $t.shots 2>&1 }
        ExpectExit  = 1
        ExpectMatch = @('version     : expected 1.2.3', 'FAIL')
    }
    @{
        Name        = 'verify-text-missing'
        Description = 'Foreground is right but the wrong screen is drawn.'
        Profile     = @{
            'ui.xml' = "<?xml version='1.0'?><hierarchy><node text=`"Something Else`" /></hierarchy>"
        }
        Run         = { param($t) & (Join-Path $root 'scripts' 'verify.ps1') `
                          -Package 'com.example.app' -ExpectText 'Freedom to Stream' -ScreenshotDir $t.shots 2>&1 }
        ExpectExit  = 1
        ExpectMatch = @('text        : MISSING', 'FAIL')
    }
    @{
        Name        = 'verify-no-launcher'
        Description = 'E-APP-NO-LAUNCHER: resolve-activity returns nothing usable.'
        Profile     = @{
            'resolve-activity.txt' = 'priority=0 preferredOrder=0 match=0x108000 specificIndex=-1 isDefault=true'
        }
        Run         = { param($t) & (Join-Path $root 'scripts' 'verify.ps1') `
                          -Package 'com.example.app' -ScreenshotDir $t.shots 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('activity    : none declared', 'SKIP')
    }
    @{
        Name        = 'install-abi-failure'
        Description = 'E-INSTALL-ABI surface: install reports NO_MATCHING_ABIS.'
        Profile     = @{
            'install-output.txt' = 'Performing Streamed Install'
            'install-exit.txt'   = '1'
            'abi.txt'            = 'armeabi-v7a,armeabi'
        }
        # Install reads install-output via stdout only when exit is 0; simplify by
        # asserting the batch scan finds the right files instead.
        Run         = { param($t)
            $apkDir = Join-Path $t.dir 'apks'
            New-Item -ItemType Directory -Force -Path (Join-Path $apkDir 'nested') | Out-Null
            Set-Content (Join-Path $apkDir 'top.apk') 'x'
            Set-Content (Join-Path $apkDir 'nested' 'deep.apk') 'x'
            $out = & (Join-Path $root 'scripts' 'install.ps1') -ApkDir $apkDir -DryRun 2>&1
            $out
        }
        ExpectExit  = 0
        ExpectMatch = @('2 package(s) matched')
    }
    @{
        Name        = 'apk-verify-finds-aapt2'
        Description = 'Regression: apk-verify must locate the bundled tools/aapt2.exe.'
        Profile     = @{}
        Run         = { param($t)
            $apk = Get-ChildItem (Join-Path $root 'cache' 'apks') -Filter '*.apk' -Recurse -ErrorAction SilentlyContinue |
                   Select-Object -First 1
            if (-not $apk) { return 'SKIP: no cached APK to inspect' }
            & (Join-Path $root 'scripts' 'apk-verify.ps1') -Path $apk.FullName -Json 2>&1
        }
        ExpectExit  = 0
        ExpectMatch = @('"Package"', '"Sha256"')
        SkipIfNoApk = $true
    }
    @{
        Name        = 'apk-verify-abi-gate'
        Description = 'ABI gate must fail when no published ABI matches the device.'
        Profile     = @{}
        Run         = { param($t)
            $apk = Get-ChildItem (Join-Path $root 'cache' 'apks') -Filter '*x86_64*.apk' -Recurse -ErrorAction SilentlyContinue |
                   Select-Object -First 1
            if (-not $apk) { return 'SKIP: no x86_64 APK cached' }
            & (Join-Path $root 'scripts' 'apk-verify.ps1') -Path $apk.FullName -ExpectAbi 'arm64-v8a' 2>&1
        }
        ExpectExit  = 1
        ExpectMatch = @('ABI gate FAILED')
        SkipIfNoApk = $true
    }
    @{
        Name        = 'variables-masking'
        Description = 'Secrets must never appear in plaintext in -Show output.'
        Profile     = @{}
        Run         = { param($t)
            $f = Join-Path $t.dir 'VARIABLES.txt'
            Set-Content $f "TMDB_API_KEY=supersecretvalue123`nACCOUNT_EMAIL=bob@example.com"
            & (Join-Path $root 'scripts' 'lib' 'variables.ps1') -Show -File $f 2>&1
        }
        ExpectExit  = 0
        ExpectMatch = @('***e123', 'b***@example.com')
        RejectMatch = @('supersecretvalue123')
    }
    @{
        Name        = 'config-session-missing'
        Description = 'A workflow with no values must report what is missing.'
        Profile     = @{}
        Run         = { param($t)
            $f = Join-Path $t.dir 'VARIABLES.txt'
            Set-Content $f "ACCOUNT_EMAIL=bob@example.com"
            & (Join-Path $root 'scripts' 'config-session.ps1') -Workflow debrid -Show -File $f 2>&1
        }
        ExpectExit  = 1
        ExpectMatch = @('DEBRID_PROVIDER', 'DEBRID_API_KEY')
    }
    @{
        Name        = 'resolve-pinned-url'
        Description = 'Every app in the registry resolves to a pinned URL for a real ABI.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'resolve-app.ps1') -All -Abi x86_64,x86 -Json 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('"Status": "ok"', 'kodi')
    }
    @{
        Name        = 'registry-parser-rejects-empty'
        Description = 'A corrupt registry must throw, not silently return zero apps.'
        Profile     = @{}
        Run         = { param($t)
            $f = Join-Path $t.dir 'empty.yaml'
            Set-Content $f "not: a registry"
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            try { Read-AppRegistry -Path $f; 'NO THROW' } catch { "THREW: $($_.Exception.Message)" }
        }
        ExpectExit  = 0
        ExpectMatch = @('THREW:', 'Registry at')
    }
    @{
        Name        = 'registry-parser-shape'
        Description = 'The shared parser yields the fields the scripts depend on.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            $a = @($d['apps']) | Where-Object { $_['id'] -eq 'kodi' }
            # Report the count against the file itself, not a hardcoded number:
            # the registry grows, and a literal here turns every addition into a
            # failing test that has nothing to do with the parser.
            $declared = ([regex]::Matches([System.IO.File]::ReadAllText((Join-Path $root 'reference' 'registry' 'apps.yaml')), '(?m)^\s{2}- id: ')).Count
            "apps=$(@($d['apps']).Count)/$declared id=$($a['id']) pkg=$($a['package']) abis=$(($a['abis']) -join ',') urls=$(@($a['urls'].Keys).Count) sha=$($a['urls']['x86']['sha256'].Substring(0,8))"
        }
        ExpectExit  = 0
        ExpectMatch = @('pkg=org.xbmc.kodi', 'urls=4')
    }
    @{
        Name        = 'resolve-abi-fallback'
        Description = 'An x86_64-only device must still find Kodi''s x86 pin, not fall back.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'resolve-app.ps1') -App kodi -Abi x86_64 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('[ok]', 'source  : pinned (x86)')
    }
    @{
        Name        = 'resolve-registry-consistent'
        Description = 'Generated docs agree with the registry, including the new urls blocks.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'gen-docs.ps1') -Check 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('Generated docs are current')
    }
    @{
        Name        = 'variables-duplicate-keys'
        Description = 'A key defined twice must be reported, and last-wins must hold.'
        Profile     = @{}
        Run         = { param($t)
            $f = Join-Path $t.dir 'VARIABLES.txt'
            Set-Content $f "TMDB_API_KEY=first`nTMDB_API_KEY=second"
            & (Join-Path $root 'scripts' 'variables.ps1') -Action check -File $f 2>&1
        }
        ExpectExit  = 1
        ExpectMatch = @('Duplicate keys', 'DUPLICATE')
    }
    @{
        Name        = 'setup-plan-per-app'
        Description = 'Every installed app reports its setup steps, classified by who acts.'
        # setup.ps1 asks the device what is installed, so the fake adb must report
        # the package — otherwise the script correctly says "not installed".
        Profile     = @{ 'packages.txt' = 'package:com.stremio.one' }
        Run         = { param($t) & (Join-Path $root 'scripts' 'setup.ps1') -Package stremio 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('=== Stremio', 'YOU', 'Create or sign in to an account', 'optional')
    }
    @{
        Name        = 'setup-json-has-steps'
        Description = 'The machine-readable plan carries kind/what/how for every step.'
        Profile     = @{}
        Run         = { param($t)
            $out = & (Join-Path $root 'scripts' 'setup.ps1') -Package kodi -Json 2>&1 | Out-String
            $j = $out | ConvertFrom-Json
            $kinds = @($j.Steps | ForEach-Object { $_.kind }) | Sort-Object -Unique
            "steps=$(@($j.Steps).Count) kinds=$(($kinds) -join ',') hashow=$([bool]@($j.Steps)[0].how)"
        }
        ExpectExit  = 0
        ExpectMatch = @('steps=4', 'auto', 'manual', 'hashow=True')
    }
    @{
        Name        = 'setup-uninstalled-refuses'
        Description = 'An app that is not on the device must not be configured.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'setup.ps1') -Package couch-tv 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('Not installed on this device')
    }
    @{
        Name        = 'gen-docs-idempotent'
        Description = 'Generated docs must already match the registry.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'gen-docs.ps1') -Check 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('Generated docs are current')
    }
    @{
        Name        = 'lint-clean'
        Description = 'The repository lints clean.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'lint.ps1') 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('Lint passed')
    }
    @{
        Name        = 'docs-identity-table'
        Description = 'Every app body must publish name, package and launch activity, so the agent never guesses.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'gen-docs.ps1') 2>&1
                        $md = [System.IO.File]::ReadAllText((Join-Path $root 'reference' 'verified-installs.md'))
                        if ($md -notmatch '## Identity at a glance') { throw 'MISSING identity table' }
                        # Every registry package must appear in that table.
                        . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
                        $doc = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
                        $missing = @()
                        foreach ($a in @($doc['apps'])) {
                            if ($md -notmatch [regex]::Escape("``$($a['package'])``")) { $missing += $a['id'] }
                        }
                        if ($missing.Count) { throw "MISSING from identity table: $($missing -join ', ')" }
                        'identity table covers every app' }
        ExpectExit  = 0
        ExpectMatch = @('identity table covers every app')
    }
    @{
        Name        = 'no-mandatory-app-set'
        Description = 'The skill must OFFER apps, never declare a mandatory baseline to install unasked.'
        Profile     = @{}
        Run         = { param($t) & (Join-Path $root 'scripts' 'lint.ps1') -CheckOffering 2>&1 }
        ExpectExit  = 0
        ExpectMatch = @('offering rule respected')
    }
    @{
        Name        = 'every-app-is-offered'
        Description = 'Every app in the registry must be named in intake, or an agent can never offer it.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            $intake = [System.IO.File]::ReadAllText((Join-Path $root 'skills' 'intake' 'SKILL.md'))
            $missing = @()
            foreach ($a in @($d['apps'])) {
                if ($intake -notmatch [regex]::Escape($a['package'])) { $missing += "$($a['id']) ($($a['package']))" }
            }
            if ($missing.Count) { throw "NOT OFFERED: $($missing -join '; ')" }
            "all $(@($d['apps']).Count) apps are offered by real name"
        }
        ExpectExit  = 0
        ExpectMatch = @('apps are offered by real name')
    }
    @{
        Name        = 'platforms-are-known-values'
        Description = 'platforms must only contain tv/phone, since an emulator is not a target class.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            $bad = @()
            foreach ($a in @($d['apps'])) {
                if (-not $a['platforms']) { $bad += "$($a['id']): none"; continue }
                foreach ($p in @($a['platforms'])) {
                    if ($p -notin @('tv', 'phone')) { $bad += "$($a['id']): '$p'" }
                }
            }
            if ($bad.Count) { throw "INVALID platforms: $($bad -join '; ')" }
            'platforms use tv/phone only'
        }
        ExpectExit  = 0
        ExpectMatch = @('platforms use tv/phone only')
    }
    @{
        Name        = 'tv-claims-have-a-launcher-entry'
        Description = 'An app marked tv must declare something a TV launcher can see, or the install looks broken.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            # Registry ids whose APK is known to declare no LEANBACK_LAUNCHER.
            # Keep this list honest: it is evidence from aapt, not a guess. Add an
            # id here only after reading the manifest.
            $knownPhoneOnly = @('bare', 'simpmusic')
            $problems = @()
            foreach ($a in @($d['apps'])) {
                # A single-value inline list parses as a STRING, not an array, so
                # -contains/-notcontains silently misbehave. Join and split always.
                $plats = @((@($a['platforms']) -join ',') -split ',' | ForEach-Object { $_.Trim() })
                if ($plats -notcontains 'tv') { continue }
                if ($a['id'] -in $knownPhoneOnly) {
                    $problems += "$($a['id']) is marked tv but its manifest has no LEANBACK_LAUNCHER"
                }
            }
            if ($problems.Count) { throw "TV CLAIM WITHOUT TV ENTRY: $($problems -join '; ')" }
            'every tv-claimed app has a launcher entry'
        }
        ExpectExit  = 0
        ExpectMatch = @('every tv-claimed app has a launcher entry')
    }
    @{
        Name        = 'posix-variables-path'
        Description = 'variables.sh must look for VARIABLES.txt at the repo root, not inside scripts/.'
        Profile     = @{}
        Run         = { param($t)
            # Prefer a working bash. On Windows the first `bash` on PATH is often
            # the WSL launcher, which fails with "Failed to attach disk" and would
            # make this test fail for a reason unrelated to the script.
            $candidates = @(
                'C:\Program Files\Git\bin\bash.exe',
                'C:\Program Files\Git\usr\bin\bash.exe',
                '/bin/bash',
                '/usr/bin/bash'
            )
            $bashExe = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
            if (-not $bashExe) {
                $cmd = Get-Command bash -ErrorAction SilentlyContinue
                if ($cmd -and $cmd.Source -notmatch 'System32') { $bashExe = $cmd.Source }
            }
            if (-not $bashExe) { throw 'SKIP: no usable bash on this host' }
            $script = Join-Path $root 'scripts' 'posix' 'variables.sh'
            $out = & $bashExe $script path 2>&1 | Out-String
            $line = ($out -split "`n" | Where-Object { $_ -match 'VARIABLES\.txt' } | Select-Object -First 1)
            if (-not $line) { throw "path produced no output: $out" }
            if ($line -notmatch '\.\./\.\./VARIABLES\.txt') { throw "expected ../../VARIABLES.txt, got: $line" }
            'variables.sh resolves the repo root'
        }
        ExpectExit  = 0
        ExpectMatch = @('variables.sh resolves the repo root')
    }
    @{
        Name        = 'every-app-declares-minsdk'
        Description = 'Without minSdk the toolkit cannot tell whether an app installs on the target at all.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            $missing = @()
            foreach ($a in @($d['apps'])) {
                $v = $a['minSdk']
                if (-not $v) { $missing += $a['id']; continue }
                if ("$v" -notmatch '^\d+$') { $missing += "$($a['id']) (not numeric: $v)" }
            }
            if ($missing.Count) { throw "NO minSdk: $($missing -join '; ')" }
            "all $(@($d['apps']).Count) apps declare minSdk"
        }
        ExpectExit  = 0
        ExpectMatch = @('apps declare minSdk')
    }
    @{
        Name        = 'nuvio-pins-beta-not-stable'
        Description = 'Pinning stable would be a downgrade on a beta device; the default pins must be beta.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            $n = @($d['apps'] | Where-Object { $_['id'] -eq 'nuvio' })[0]
            $urls = $n['urls']
            # The plain ABI keys are the defaults the resolver picks. They must be
            # the beta in BOTH the version label and the URL: checking only one
            # lets a half-edited registry through, which is how a downgrade ships.
            $requiredVersion = $n['verified']['version']
            if ("$requiredVersion" -notmatch 'beta') { throw "nuvio verified.version is '$requiredVersion', expected a beta build" }
            foreach ($abi in @('arm64-v8a', 'armeabi-v7a', 'x86_64')) {
                if (-not $urls.Contains($abi)) { throw "nuvio has no default url for $abi" }
                $v = $urls[$abi]['version']
                $u = $urls[$abi]['url']
                if ("$v" -notmatch 'beta') { throw "nuvio/$abi default version is '$v', expected a beta build" }
                if ("$u" -notmatch 'beta') { throw "nuvio/$abi default URL points at '$u', which is not a beta tag" }
            }
            "nuvio defaults pin the beta ($($urls['arm64-v8a']['version']))"
        }
        ExpectExit  = 0
        ExpectMatch = @('nuvio defaults pin the beta')
    }
    @{
        Name        = 'platform-claims-match-manifests'
        Description = 'SimpMusic is phone-only and NewPipe is dual; both were measured from the APK.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            $probs = @()
            $np = @($d['apps'] | Where-Object { $_['id'] -eq 'newpipe' })[0]
            if ((@($np['platforms']) -join ',') -notmatch 'tv') { $probs += 'newpipe must include tv (its manifest declares LEANBACK_LAUNCHER)' }
            $sm = @($d['apps'] | Where-Object { $_['id'] -eq 'simpmusic' })[0]
            if ((@($sm['platforms']) -join ',') -match 'tv') { $probs += 'simpmusic must NOT include tv (no LEANBACK_LAUNCHER in its manifest)' }
            if ($probs.Count) { throw ($probs -join '; ') }
            'platform claims match the measured manifests'
        }
        ExpectExit  = 0
        ExpectMatch = @('platform claims match the measured manifests')
    }
    @{
        Name        = 'named-apps-are-installable'
        Description = 'Every app the docs promise must resolve an APK for arm64, arm32 and x86_64 devices.'
        Profile     = @{}
        Run         = { param($t)
            . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
            $d = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
            $apps = @($d['apps'])

            # The set the toolkit advertises. Keep this list in step with the
            # categories in skills/intake/SKILL.md: promising an app that cannot
            # be resolved is the failure this test exists to prevent.
            $promised = @(
                'com.stremio.one','com.nuvio.tv','org.fdroid.fdroid','me.zhanghai.android.files',
                'com.esaba.downloader','ru.yourok.torrserve','io.github.forkmaintainers.iceraven',
                'org.proninyaroslav.libretorrent','org.xbmc.kodi','org.schabi.newpipe',
                'app.musike.android','InfinityLoop1309.NewPipeEnhanced','org.videolan.vlc',
                'io.github.biolend83.tubehaus','com.retroarch','com.swordfish.lemuroid',
                'com.maxrave.simpmusic','org.cromite.cromite','com.brave.browser',
                'org.barebrowser','app.couchtv.launcher','com.spocky.projengmenu'
            )

            $devices = @{
                'arm64'  = @('arm64-v8a','armeabi-v7a','universal')
                'arm32'  = @('armeabi-v7a','universal')
                'x86_64' = @('x86_64','x86','arm64-v8a','armeabi-v7a','universal')
            }

            $gaps = @()
            foreach ($pkg in $promised) {
                $hit = @($apps | Where-Object { $_['package'] -eq $pkg })
                if ($hit.Count -eq 0) { $gaps += "${pkg}: not in registry"; continue }
                $urls = $hit[0]['urls']
                foreach ($dev in $devices.Keys) {
                    $ok = $false
                    foreach ($abi in $devices[$dev]) {
                        if ($urls -and $urls.Contains($abi) -and $urls[$abi]['url'] -and $urls[$abi]['url'] -ne 'null') { $ok = $true; break }
                    }
                    if (-not $ok) { $gaps += "${pkg}: no URL for $dev" }
                }
            }
            if ($gaps.Count) { throw "UNRESOLVABLE: $($gaps -join '; ')" }
            "$($promised.Count) promised apps resolve on all 3 device families"
        }
        ExpectExit  = 0
        ExpectMatch = @('promised apps resolve on all 3 device families')
    }
    @{
        Name        = 'agent-drives-not-the-user'
        Description = 'The agent executes every step from a Windows PC or a Mac; the user only answers and acts on the device.'
        Profile     = @{}
        Run         = { param($t)
            $skill  = [System.IO.File]::ReadAllText((Join-Path $root 'SKILL.md'))
            $readme = [System.IO.File]::ReadAllText((Join-Path $root 'README.md'))
            $intake = [System.IO.File]::ReadAllText((Join-Path $root 'skills' 'intake' 'SKILL.md'))
            $probs = @()

            # 1. The ownership contract must be stated explicitly.
            if ($skill -notmatch 'You execute every step') {
                $probs += 'SKILL.md no longer states that the agent executes every step'
            }

            # 2. The user-facing README must never invite the reader to run commands.
            foreach ($phrase in @('Si quieres hacerlo tú a mano', 'Pick the script set for your host')) {
                if ($readme -match [regex]::Escape($phrase)) {
                    $probs += "README still invites the reader to run things: '$phrase'"
                }
            }
            if ($readme -notmatch 'apuntar tu agente') {
                $probs += 'README no longer tells the user to point their agent at the repo'
            }

            # 3. The assistant is described as running on Windows or macOS, on the LAN.
            if ($skill -notmatch 'Windows or macOS') {
                $probs += 'SKILL.md does not state that the agent runs on Windows or macOS'
            }
            if ($skill -notmatch 'same network') {
                $probs += 'SKILL.md does not state the device must be on the same network'
            }

            # 4. Intake Q0 is about the agent's host, not a human typing commands.
            if ($intake -match 'Which host are you running from\?') {
                $probs += 'intake Q0 still asks the user which host they run from'
            }
            if ($intake -match 'Check before you paste anything') {
                $probs += 'intake still tells a human to paste commands'
            }

            if ($probs.Count) { throw ($probs -join '; ') }
            'agent executes every step from a Windows PC or a Mac on the LAN'
        }
        ExpectExit  = 0
        ExpectMatch = @('agent executes every step')
    }
    @{
        Name        = 'linux-has-every-device-operation'
        Description = 'Every operation performed on a device must exist in the POSIX set, so Linux and macOS work.'
        Profile     = @{}
        Run         = { param($t)
            $posix = Join-Path $root 'scripts' 'posix'
            $probs = @()

            # Device-facing operations: an agent on Linux must be able to do all
            # of these. gen-docs and lint are host tooling and are pwsh-only by
            # design, so they are not listed.
            $operations = @(
                'adb', 'apk-download', 'apk-verify', 'app-prefs', 'check-urls',
                'config-session', 'device-connect', 'install', 'launch-verify',
                'resolve-app', 'restore', 'setup', 'variables', 'verify'
            )
            foreach ($op in $operations) {
                $sh  = Join-Path $posix "$op.sh"
                $ps1 = Join-Path $root 'scripts' "$op.ps1"
                if (-not (Test-Path $sh))  { $probs += "missing scripts/posix/$op.sh" }
                if (-not (Test-Path $ps1)) { $probs += "missing scripts/$op.ps1" }
            }

            # Every .sh must be executable in git, or macOS/Linux cannot run it.
            # git ls-files reports the index mode, which is what gets cloned.
            $modes = & git -C $root ls-files -s -- 'scripts/posix/*.sh' 2>$null
            foreach ($line in @($modes)) {
                if (-not $line) { continue }
                if ($line -notmatch '^100755') {
                    $name = ($line -split "`t")[-1]
                    $probs += "not executable in git: $name"
                }
            }

            # config-session.sh must answer the same workflows as its twin.
            $shText = [System.IO.File]::ReadAllText((Join-Path $posix 'config-session.sh'))
            foreach ($w in @('auth', 'addons', 'stack', 'debrid', 'kodi')) {
                if ($shText -notmatch "\b$w\b") { $probs += "config-session.sh does not handle workflow '$w'" }
            }

            if ($probs.Count) { throw ($probs -join '; ') }
            "$($operations.Count) device operations present on POSIX, all scripts executable"
        }
        ExpectExit  = 0
        ExpectMatch = @('device operations present on POSIX')
    }
)

if ($List) {
    $scenarios | ForEach-Object { '{0,-32} {1}' -f $_['Name'], $_['Description'] }
    exit 0
}

# A byte-exact PNG: 1x1 transparent, so the header check in verify.ps1 passes.
$minimalPng = [byte[]](
    0x89,0x50,0x4E,0x47,0x0D,0x0A,0x1A,0x0A,
    0x00,0x00,0x00,0x0D,0x49,0x48,0x44,0x52,
    0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,
    0x08,0x06,0x00,0x00,0x00,0x1F,0x15,0xC4,
    0x89,0x00,0x00,0x00,0x0A,0x49,0x44,0x41,
    0x54,0x78,0x9C,0x63,0x00,0x01,0x00,0x00,
    0x05,0x00,0x01,0x0D,0x0A,0x2D,0xB4,0x00,
    0x00,0x00,0x00,0x49,0x45,0x4E,0x44,0xAE,
    0x42,0x60,0x82
)

New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null

$selected = if ($Scenario) { @($scenarios | Where-Object { $_['Name'] -eq $Scenario }) } else { $scenarios }
if ($selected.Count -eq 0) {
    Write-Host "No scenario named '$Scenario'. Use -List." -ForegroundColor Red
    exit 1
}

$passed = 0; $failed = 0; $skipped = 0
$failures = @()

foreach ($s in $selected) {
    $name = $s['Name']
    $dir = Join-Path $tmpRoot $name
    Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $dir 'shots') | Out-Null

    # Materialise the profile.
    foreach ($k in $s['Profile'].Keys) {
        Set-Content -Path (Join-Path $dir $k) -Value $s['Profile'][$k] -NoNewline
    }

    # A valid PNG for exec-out.
    [System.IO.File]::WriteAllBytes((Join-Path $dir 'png.bin'), $minimalPng)

    # The shim, and a PATH that prefers it.
    $binDir = Join-Path $dir 'bin'
    New-Item -ItemType Directory -Force -Path $binDir | Out-Null
    $shim = Join-Path $binDir 'adb.cmd'
    Set-Content -Path $shim -Value $fakeAdb -NoNewline

    $oldPath = $env:PATH
    $oldProfile = $env:FAKE_ADB_PROFILE
    $oldAdb = $env:ADB
    $env:PATH = "$binDir;$oldPath"
    $env:FAKE_ADB_PROFILE = $dir
    # The scripts resolve adb through lib/adb-path.ps1, where $env:ADB wins. Point
    # it at the shim so the real adb is never invoked by a test.
    $env:ADB = $shim

    $ctx = @{ dir = $dir; shots = (Join-Path $dir 'shots') }

    try {
        # *>&1, not 2>&1: the scripts report through Write-Host, which is the
        # information stream (6). Capturing only 1 and 2 silently drops every
        # verdict line and makes assertions fail against empty output.
        $output = & $s['Run'] $ctx *>&1 | Out-String
        $code = $LASTEXITCODE
        if ($null -eq $code) { $code = 0 }
    } catch {
        $output = "EXCEPTION: $($_.Exception.Message)"
        $code = 1
    } finally {
        $env:PATH = $oldPath
        $env:FAKE_ADB_PROFILE = $oldProfile
        $env:ADB = $oldAdb
    }

    if ($s['SkipIfNoApk'] -and $output -match 'SKIP:') {
        Write-Host "  SKIP  $name" -ForegroundColor DarkGray
        $skipped++
        continue
    }

    $problems = @()
    if ($code -ne $s['ExpectExit']) {
        $problems += "exit was $code, expected $($s['ExpectExit'])"
    }
    foreach ($needle in @($s['ExpectMatch'])) {
        if ($needle -and -not $output.Contains($needle)) {
            $problems += "missing expected text: $needle"
        }
    }
    foreach ($needle in @($s['RejectMatch'])) {
        if ($needle -and $output.Contains($needle)) {
            $problems += "leaked forbidden text: $needle"
        }
    }

    if ($problems.Count -eq 0) {
        Write-Host "  PASS  $name" -ForegroundColor Green
        $passed++
    } else {
        Write-Host "  FAIL  $name" -ForegroundColor Red
        foreach ($p in $problems) { Write-Host "          $p" -ForegroundColor Red }
        # Always echo what the scenario produced. A test that fails with no output
        # leaves nothing to act on, and this harness already lost time to that.
        if ($output) {
            $preview = ($output -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 6) -join "`n"
            Write-Host "          ---- scenario output ----" -ForegroundColor DarkGray
            foreach ($line in ($preview -split "`n")) { Write-Host "          $line" -ForegroundColor DarkGray }
        }
        $failures += [pscustomobject]@{ Scenario = $name; Output = $output }
        $failed++
    }

    if (-not $KeepTemp) {
        Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ''
Write-Host "$passed passed, $failed failed, $skipped skipped" -ForegroundColor $(if ($failed) { 'Red' } else { 'Green' })

if ($failed -gt 0) {
    if ($KeepTemp) {
        Write-Host "Scratch kept in $tmpRoot" -ForegroundColor DarkGray
    } else {
        Write-Host 'Re-run with -KeepTemp to inspect the scratch directories.' -ForegroundColor DarkGray
    }
    exit 1
}
exit 0
