#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Lint the skill: docs, scripts, registry and error catalog must agree.

.DESCRIPTION
    Everything here has actually broken at least once:

      * a reference to an E-* id that has no entry in the error catalog
      * a script printing an error signature that disagrees with the catalog
      * a relative link to a file that does not exist
      * generated docs that are out of date with the registry
      * a script referenced in the docs that does not exist
      * a sub-skill that exists but nothing ever tells the agent to load
      * a script invoked with a parameter it does not declare

    None of that is caught by reading the prose, and all of it is cheap to check
    mechanically. Run this before committing.

.PARAMETER Fix
    Not supported for most checks; kept so callers can pass it harmlessly.
    Generated-doc drift is fixed by running scripts/gen-docs.ps1.

.EXAMPLE
    .\lint.ps1

.EXAMPLE
    .\lint.ps1 -Verbose
#>
[CmdletBinding()]
param(
    [switch]$SkipDocs,
    [switch]$CheckOffering
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$problems = [System.Collections.ArrayList]::new()
$checked = 0

function Add-Problem([string]$area, [string]$detail) {
    [void]$problems.Add([pscustomobject]@{ Area = $area; Detail = $detail })
}

function Get-AllDocs {
    Get-ChildItem $root -Recurse -Include *.md -File |
        Where-Object {
            $_.FullName -notmatch '\\cache\\' -and
            $_.FullName -notmatch '\\state\\' -and
            $_.FullName -notmatch '\\scripts\\dev\\'   # one-off migration helpers
        }
}

function Get-AllScripts {
    Get-ChildItem $root -Recurse -Include *.ps1 -File |
        Where-Object { $_.FullName -notmatch '\\state\\' -and $_.FullName -notmatch '\\tests\\' }
}

# --- 1. error-catalog ids: defined vs referenced ---------------------------
Write-Verbose 'Checking error-catalog id coverage...'
$catalogPath = Join-Path $root 'reference' 'error-catalog.md'
if (-not (Test-Path $catalogPath)) {
    Add-Problem 'error-catalog' 'reference/error-catalog.md is missing'
} else {
    $catalogText = [System.IO.File]::ReadAllText($catalogPath)
    $defined = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($m in [regex]::Matches($catalogText, '^### (?<id>E-[A-Z0-9]+(?:-[A-Z0-9]+)*)', 'Multiline')) {
        [void]$defined.Add($m.Groups['id'].Value)
    }
    $checked++

    $referenced = @{}
    foreach ($f in (Get-AllDocs) + (Get-AllScripts)) {
        $text = [System.IO.File]::ReadAllText($f.FullName)
        # Require at least two segments and a word boundary that excludes words
        # like "E-MAIL": a real id always continues with a known suffix family.
        foreach ($m in [regex]::Matches($text, '(?<![A-Za-z-])E-[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+\b')) {
            $id = $m.Value
            # Skip things that merely look like ids (e.g. E-MAIL).
            if (-not $referenced.ContainsKey($id)) { $referenced[$id] = @() }
            $referenced[$id] += $f.FullName.Substring($root.Length + 1)
        }
    }

    foreach ($id in $referenced.Keys) {
        if (-not $defined.Contains($id)) {
            # A bare family prefix such as "E-INSTALL" is prose, not an id.
            $isPrefixOfKnown = @($defined | Where-Object { $_ -like "$id-*" }).Count -gt 0
            if ($isPrefixOfKnown) { continue }
            Add-Problem 'error-catalog' "referenced but not defined: $id (in $(($referenced[$id] | Select-Object -Unique) -join ', '))"
        }
    }
}

# --- 2. scripts must not print a signature the catalog contradicts ---------
Write-Verbose 'Checking error signatures printed by scripts...'
$signatureMap = @{
    'E-INSTALL-ABI'     = 'INSTALL_FAILED_NO_MATCHING_ABIS'
    'E-INSTALL-DOWN'    = 'INSTALL_FAILED_VERSION_DOWNGRADE'
    'E-INSTALL-EXIST'   = 'INSTALL_FAILED_UPDATE_INCOMPATIBLE'
    'E-INSTALL-SDK'     = 'INSTALL_FAILED_OLDER_SDK'
    'E-INSTALL-VERIFY'  = 'INSTALL_FAILED_VERIFICATION_FAILURE'
    'E-INSTALL-STORAGE' = 'INSTALL_FAILED_INSUFFICIENT_STORAGE'
}
$checked++

foreach ($s in Get-AllScripts) {
    $lines = Get-Content $s.FullName
    foreach ($line in $lines) {
        foreach ($id in $signatureMap.Keys) {
            if ($line -notmatch [regex]::Escape($id)) { continue }
            $expected = $signatureMap[$id]
            # Only police lines that actually name a signature.
            if ($line -match 'INSTALL_FAILED_[A-Z_]+') {
                $named = [regex]::Match($line, 'INSTALL_FAILED_[A-Z_]+').Value
                if ($named -ne $expected) {
                    Add-Problem 'signature-drift' ("{0}: {1} is paired with {2}, catalog says {3}" -f `
                        $s.Name, $id, $named, $expected)
                }
            }
        }
    }
}

# --- 3. relative markdown links resolve ------------------------------------
Write-Verbose 'Checking relative links...'
$checked++
foreach ($f in Get-AllDocs) {
    $text = [System.IO.File]::ReadAllText($f.FullName)
    foreach ($m in [regex]::Matches($text, '\]\((?<target>[^)#\s]+)(?:#[^)]*)?\)')) {
        $t = $m.Groups['target'].Value
        if ($t -match '^(https?:|mailto:|#)') { continue }
        # Skip template placeholders and code-ish fragments.
        if ($t -match '^[<>$]' -or $t -match '\.ps1$' -and $t -match '<') { continue }

        $resolved = Join-Path (Split-Path $f.FullName -Parent) $t
        if (-not (Test-Path $resolved)) {
            Add-Problem 'dead-link' ("{0}: {1}" -f $f.FullName.Substring($root.Length + 1), $t)
        }
    }
}

# --- 4. scripts named in docs exist ---------------------------------------
Write-Verbose 'Checking script references...'
$checked++
$scriptsOnDisk = @{}
foreach ($s in Get-AllScripts) { $scriptsOnDisk[$s.Name] = $true }
# Scripts under tests/ are legitimate references in the docs but are not part of
# the toolkit proper, so add them to the known set.
Get-ChildItem (Join-Path $root 'tests') -Filter *.ps1 -File -ErrorAction SilentlyContinue |
    ForEach-Object { $scriptsOnDisk[$_.Name] = $true }
# Files we have not written yet but intend to; keep this list explicit and short.
$knownMissing = @{}

foreach ($f in Get-AllDocs) {
    $text = [System.IO.File]::ReadAllText($f.FullName)
    foreach ($m in [regex]::Matches($text, '(?<name>[a-z0-9-]+\.ps1)')) {
        $name = $m.Groups['name'].Value
        if (-not $scriptsOnDisk.ContainsKey($name) -and -not $knownMissing.ContainsKey($name)) {
            Add-Problem 'missing-script' ("{0} references {1}, which does not exist" -f `
                $f.FullName.Substring($root.Length + 1), $name)
        }
    }
}

# --- 5. sub-skills are reachable from SKILL.md ----------------------------
Write-Verbose 'Checking sub-skill reachability...'
$checked++
$skillRoot = Join-Path $root 'SKILL.md'
if (Test-Path $skillRoot) {
    $skillText = [System.IO.File]::ReadAllText($skillRoot)
    # A sub-skill counts as reachable if SKILL.md or the orchestrator names it.
    $orch = Join-Path $root 'agents' 'provisioning-orchestrator.md'
    $orchText = if (Test-Path $orch) { [System.IO.File]::ReadAllText($orch) } else { '' }
    # Accept either README: the Spanish one is the default, the English one is a
    # technical companion. Naming a sub-skill in either counts as reachable, so
    # switching the default language cannot silently orphan a skill.
    $readmeText = ''
    foreach ($candidate in @('README.md', 'README.en.md', 'README.es.md')) {
        $p = Join-Path $root $candidate
        if (Test-Path $p) { $readmeText += [System.IO.File]::ReadAllText($p) + "`n" }
    }

    foreach ($dir in Get-ChildItem (Join-Path $root 'skills') -Directory) {
        $name = $dir.Name
        if ($skillText -notmatch [regex]::Escape($name) -and
            $orchText -notmatch [regex]::Escape($name) -and
            $readmeText -notmatch [regex]::Escape($name)) {
            Add-Problem 'orphan-skill' "skills/$name is never referenced from SKILL.md, the orchestrator or README"
        }
    }
}

# --- 6. generated docs match the registry --------------------------------
if (-not $SkipDocs) {
    Write-Verbose 'Checking generated docs...'
    $checked++
    $gen = Join-Path $PSScriptRoot 'gen-docs.ps1'
    if (Test-Path $gen) {
        $out = & $gen -Check 2>&1
        if ($LASTEXITCODE -ne 0) {
            Add-Problem 'generated-docs' (($out | Where-Object { $_ -match 'Out of date' }) -join '; ')
        }
    } else {
        Add-Problem 'generated-docs' 'scripts/gen-docs.ps1 is missing'
    }
}

# --- 7. app packages in the registry are internally consistent ------------
Write-Verbose 'Checking registry consistency...'
$checked++
$registry = Join-Path $root 'reference' 'registry' 'apps.yaml'
if (Test-Path $registry) {
    $regText = [System.IO.File]::ReadAllText($registry)
    $pkgs = @([regex]::Matches($regText, '(?m)^\s+package:\s*(?<p>[A-Za-z0-9_.]+)\s*$') | ForEach-Object { $_.Groups['p'].Value })
    $dup = $pkgs | Group-Object | Where-Object Count -gt 1
    foreach ($d in $dup) {
        Add-Problem 'registry' "duplicate package in apps.yaml: $($d.Name) ($($d.Count)x)"
    }
    # Every app needs a category the generator knows how to render.
    $knownCats = @('media', 'browser', 'emulator', 'utility', 'downloader', 'launcher')
    foreach ($m in [regex]::Matches($regText, '(?m)^\s+category:\s*(?<c>\S+)\s*$')) {
        $c = $m.Groups['c'].Value
        if ($c -notin $knownCats) {
            Add-Problem 'registry' "unknown category '$c' - the generator will not render it"
        }
    }
} else {
    Add-Problem 'registry' 'reference/registry/apps.yaml is missing'
}

# --- 8. every schema variable is in the template and vice versa -----------
Write-Verbose 'Checking VARIABLES schema against the template...'
$checked++
$varsScript = Join-Path $root 'scripts' 'variables.ps1'
$template = Join-Path $root 'templates' 'VARIABLES.example.txt'
if ((Test-Path $varsScript) -and (Test-Path $template)) {
    $varsText = [System.IO.File]::ReadAllText($varsScript)
    $tmplText = [System.IO.File]::ReadAllText($template)

    $schemaNames = @([regex]::Matches($varsText, "Name\s*=\s*'(?<n>[A-Z][A-Z0-9_]+)'") |
                     ForEach-Object { $_.Groups['n'].Value })
    $tmplNames = @([regex]::Matches($tmplText, '(?m)^(?<n>[A-Z][A-Z0-9_]+)\s*=') |
                   ForEach-Object { $_.Groups['n'].Value })

    foreach ($n in $schemaNames) {
        if ($n -notin $tmplNames) {
            Add-Problem 'variables-schema' "$n is validated by variables.ps1 but absent from templates/VARIABLES.example.txt"
        }
    }
    foreach ($n in $tmplNames) {
        if ($n -notin $schemaNames) {
            Add-Problem 'variables-schema' "$n is in the template but unknown to variables.ps1 (it would never be checked)"
        }
    }

    # The POSIX schema must agree, or the two hosts behave differently.
    $posixVars = Join-Path $root 'scripts' 'posix' 'variables.sh'
    if (Test-Path $posixVars) {
        $posixText = [System.IO.File]::ReadAllText($posixVars)
        $posixNames = @([regex]::Matches($posixText, '(?m)^(?<n>[A-Z][A-Z0-9_]+)\|') |
                        ForEach-Object { $_.Groups['n'].Value })
        foreach ($n in $schemaNames) {
            if ($n -notin $posixNames) {
                Add-Problem 'variables-schema' "$n is in variables.ps1 but missing from posix/variables.sh"
            }
        }
    }
} else {
    Add-Problem 'variables-schema' 'variables.ps1 or templates/VARIABLES.example.txt is missing'
}

# --- 9. POSIX and PowerShell script sets cover the same operations --------
# Every operation an agent performs ON A DEVICE must exist in both script sets:
# Windows uses PowerShell, macOS/Linux use bash, and a missing twin means the
# skill silently does not work on one of them.
#
# Two scripts are deliberately pwsh-only and excluded here:
#   gen-docs.ps1  - a single generator, so the docs cannot differ between hosts.
#                   It runs on Linux/macOS under pwsh 7, which is installable.
#   lint.ps1      - developer tooling, same reasoning; never runs on a device.
# Duplicating either would mean two renderers that drift apart, which is exactly
# the problem gen-docs was created to fix.
Write-Verbose 'Checking script-set parity...'
$checked++
$pwshOnly = @('gen-docs.ps1', 'lint.ps1')
$psNames = @(Get-ChildItem (Join-Path $root 'scripts') -Filter *.ps1 -File |
             Where-Object { $_.Name -notin $pwshOnly } |
             ForEach-Object { $_.BaseName })
$posixNames = @(Get-ChildItem (Join-Path $root 'scripts' 'posix') -Filter *.sh -File |
                ForEach-Object { $_.BaseName })
foreach ($n in $psNames) {
    if ($n -notin $posixNames) {
        Add-Problem 'parity' "scripts/$n.ps1 has no scripts/posix/$n.sh equivalent"
    }
}
foreach ($n in $posixNames) {
    if ($n -notin $psNames) {
        Add-Problem 'parity' "scripts/posix/$n.sh has no scripts/$n.ps1 equivalent"
    }
}

# --- 10. shell scripts must be LF, or bash refuses to parse them ----------
# Editing a .sh on Windows silently writes CRLF and breaks the first function
# declaration. .gitattributes prevents it on checkout; this catches a local edit.
Write-Verbose 'Checking shell script line endings...'
$checked++
foreach ($sh in Get-ChildItem (Join-Path $root 'scripts' 'posix') -Filter *.sh -File) {
    $bytes = [System.IO.File]::ReadAllBytes($sh.FullName)
    for ($i = 0; $i -lt $bytes.Length - 1; $i++) {
        if ($bytes[$i] -eq 13 -and $bytes[$i + 1] -eq 10) {
            Add-Problem 'line-endings' "scripts/posix/$($sh.Name) has CRLF endings; bash will fail on it. Convert to LF."
            break
        }
    }
}

# --- 11. every app declares its post-install setup steps ------------------
# An app with no setup: block is one an agent has no instructions for after
# install — which is how browsers and file managers ended up unconfigured.
Write-Verbose 'Checking setup coverage...'
$checked++
if (Test-Path $registry) {
    . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
    try {
        $doc = Read-AppRegistry -Path $registry
    } catch {
        Add-Problem 'setup-coverage' $_.Exception.Message
        $doc = $null
    }

    if ($doc) {
        foreach ($a in @($doc['apps'])) {
            $steps = @($a['setup'] | Where-Object { $_ })
            if ($steps.Count -eq 0) {
                Add-Problem 'setup-coverage' "$($a['id']) has no setup: steps - nothing tells an agent what to do after installing it"
                continue
            }
            foreach ($s in $steps) {
                if (-not $s['kind']) {
                    Add-Problem 'setup-coverage' "$($a['id'])/$($s['step']) has no kind (auto|manual|offer)"
                }
                if (-not $s['how']) {
                    Add-Problem 'setup-coverage' "$($a['id'])/$($s['step']) has no how - the user cannot act on it"
                }
                # An auto step with no check is a claim we cannot verify.
                if ($s['kind'] -eq 'auto' -and -not $s['check']) {
                    Add-Problem 'setup-coverage' "$($a['id'])/$($s['step']) is auto but records no check - its effect cannot be verified"
                }
            }
        }
    }
}

# --- the offering rule -----------------------------------------------------
# The skill must present apps as choices. A "baseline set installed every time"
# is the failure mode this check exists to prevent: it turns a catalogue of real
# apps into an unrequested bulk install, which is how a user ends up with two
# competing streaming clients and a launcher they never asked for.
if ($CheckOffering) {
    $skillDoc = Join-Path $root 'SKILL.md'
    $intakeDoc = Join-Path $root 'skills' 'intake' 'SKILL.md'

    foreach ($doc in @($skillDoc, $intakeDoc)) {
        if (-not (Test-Path $doc)) { Add-Problem 'offering' "missing $doc"; continue }
        $text = [System.IO.File]::ReadAllText($doc)
        $checked++

        # Patterns that turn the catalogue into a mandate.
        $mandates = @(
            'installed \*\*every time',
            'is installed every time',
            'These nine apps',
            'They are not a\s*\n?\s*menu: do not ask',
            'do not ask which ones'
        )
        foreach ($pat in $mandates) {
            if ($text -match $pat) {
                Add-Problem 'offering' "$(Split-Path $doc -Leaf) mandates a fixed app set ('$pat') - apps must be offered, not assumed"
            }
        }

        # Positive requirement: the doc must tell the agent to name the real app.
        if ($doc -eq $intakeDoc -and $text -notmatch 'Never show a bare category') {
            Add-Problem 'offering' 'intake must forbid bare categories - apps are named, never implied'
        }
    }

    # Every app named in the intake tables must exist in the registry, and vice
    # versa for the categories the tables claim to cover. A name the registry
    # cannot resolve is an install that fails three steps later.
    . (Join-Path $root 'scripts' 'lib' 'registry.ps1')
    $doc2 = Read-AppRegistry -Path (Join-Path $root 'reference' 'registry' 'apps.yaml')
    $registryPkgs = @{}
    foreach ($a in @($doc2['apps'])) { $registryPkgs[$a['package']] = $a['id'] }

    $intakeText = [System.IO.File]::ReadAllText($intakeDoc)
    $namedPkgs = [regex]::Matches($intakeText, '`([a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)+)`') |
        ForEach-Object { $_.Groups[1].Value } |
        Where-Object { $_ -match '\.' } |
        Select-Object -Unique

    foreach ($pkg in $namedPkgs) {
        # Only check things that look like an Android *package* id.
        if ($pkg -notmatch '^(org|com|io|app|me|ru|infinityloop)\b') { continue }
        if ($pkg -match '\.(md|ps1|json|txt|apk|sh|yaml)$') { continue }
        # A launch activity is "<package>.<ActivityClass>" — an uppercase segment
        # after the package. Those are not apps and must not be looked up.
        if ($pkg -match '\.[A-Z]') { continue }
        if (-not $registryPkgs.ContainsKey($pkg)) {
            Add-Problem 'offering' "intake names '$pkg' but the registry has no such app - the agent would promise an install it cannot resolve"
        }
    }
}

# --- report ---------------------------------------------------------------
Write-Host ''
if ($problems.Count -eq 0) {
    if ($CheckOffering) { Write-Host "offering rule respected ($checked doc(s) checked)." -ForegroundColor Green }
    else { Write-Host "Lint passed ($checked checks)." -ForegroundColor Green }
    exit 0
}

Write-Host "$($problems.Count) problem(s):" -ForegroundColor Red
foreach ($group in $problems | Group-Object Area) {
    Write-Host ''
    Write-Host "  [$($group.Name)]" -ForegroundColor Yellow
    foreach ($p in $group.Group) { Write-Host "    - $($p.Detail)" }
}
exit 1
