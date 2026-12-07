#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Read VARIABLES.txt in-process, so credentials never touch a command line.

.DESCRIPTION
    This is the contract the credentials phases describe, implemented once.

    Three rules, all of them load-bearing:

      1. The file is read in-process and never passed to another program as an
         argument. A password on a command line lands in shell history and in
         the process table.
      2. Values are returned as objects, and the only formatter that can print
         them masks them. Nothing here writes a value to the console or to a file.
      3. Parsing is deliberately literal: split on the FIRST '=' (manifest URLs
         contain '=' in query strings), tolerate a UTF-8 BOM, skip blanks and
         '#', and treat every value as opaque.

    Dot-source it to get the functions in your session, or invoke it with a
    -Get / -Test switch for a one-shot answer:

        . .\scripts\lib\variables.ps1        # dot-source: functions available
        Get-VariableValue -Name TMDB_API_KEY

        .\scripts\lib\variables.ps1 -Test    # exit 0 when the file parses

.PARAMETER File
    Path to VARIABLES.txt. Defaults to <toolkit>/VARIABLES.txt, then
    <toolkit>/cache/VARIABLES.txt.

.PARAMETER Name
    With -Get: the single variable to return. Without it, returns every pair.

.PARAMETER Get
    Print the requested value to stdout without masking. Use only when the
    value is about to be consumed by code in the same pipeline, never for
    display.

.PARAMETER Test
    Parse and validate shape. Exit 0 if readable, 1 otherwise.

.PARAMETER Show
    Print names with masked fingerprints.

.EXAMPLE
    . .\scripts\lib\variables.ps1
    $vars = Get-AllVariables
    $key  = $vars['TMDB_API_KEY']
#>
[CmdletBinding()]
param(
    [string]$File,
    [string]$Name,
    [switch]$Get,
    [switch]$Test,
    [switch]$Show
)

$ErrorActionPreference = 'Stop'

function Resolve-VariablesFile {
    param([string]$Explicit)

    if ($Explicit) {
        if (-not (Test-Path $Explicit)) { throw "VARIABLES file not found: $Explicit" }
        return (Resolve-Path $Explicit).Path
    }

    # Dot-sourcing does not reliably bind -File, so the resolved path is derived
    # from this file's own location: scripts/lib/ -> toolkit root.
    #
    # A caller that dot-sources only a *substring* of this file (config-session.ps1
    # does, to avoid running the one-shot modes) gets an empty $PSScriptRoot. It
    # records this library's path in $script:libFile instead, so fall back to that
    # rather than resolving against the process working directory.
    $here = if ($PSScriptRoot) { $PSScriptRoot }
            elseif ($script:libFile) { Split-Path $script:libFile -Parent }
            else { $null }
    if (-not $here) { return $null }

    $root = Split-Path (Split-Path $here -Parent) -Parent
    $candidates = @(
        (Join-Path $root 'VARIABLES.txt'),
        (Join-Path $root 'cache' 'VARIABLES.txt'),
        (Join-Path $root 'scripts' 'VARIABLES.txt')
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { return (Resolve-Path $c).Path }
    }

    # Honour an environment override last, so a caller can point at a different
    # profile without editing files. This is the documented escape hatch.
    if ($env:VARIABLES_FILE -and (Test-Path $env:VARIABLES_FILE)) {
        return (Resolve-Path $env:VARIABLES_FILE).Path
    }
    return $null
}

# The path used by the convenience functions when no explicit one is passed.
$script:VARIABLES_FILE_PATH = Resolve-VariablesFile -Explicit $File

function Read-VariablesContent {
    param([string]$Path)

    if (-not $Path) { return [ordered]@{} }

    $map = [ordered]@{}
    $raw = [System.IO.File]::ReadAllText($Path)

    # Strip a UTF-8 BOM. Windows editors add one silently and it becomes part of
    # the first key name, which then never matches.
    if ($raw.Length -gt 0 -and [int]$raw[0] -eq 0xFEFF) { $raw = $raw.Substring(1) }

    foreach ($line in ($raw -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line.TrimStart().StartsWith('#')) { continue }

        # First '=' only: manifest URLs legitimately contain several.
        $idx = $line.IndexOf('=')
        if ($idx -lt 1) { continue }

        $k = $line.Substring(0, $idx).Trim()
        $v = $line.Substring($idx + 1).Trim()
        if ($k) { $map[$k] = $v }
    }
    return $map
}

function Get-AllVariables {
    <#
        Returns every key/value pair. This is the function other scripts call.
        It deliberately has no display path: it returns data, and printing is
        somebody else's decision.
    #>
    param([string]$Path)

    $p = if ($Path) { $Path } else { Resolve-VariablesFile }
    return Read-VariablesContent -Path $p
}

function Get-VariableValue {
    <#
        Returns one value, or $null when absent. Throws only when the file
        itself is unreadable — a missing key is a normal condition that callers
        check for, not an exception.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [string]$Path
    )

    $vars = Get-AllVariables -Path $Path
    if ($vars.Contains($Name)) { return $vars[$Name] }
    return $null
}

function Test-VariablePresent {
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [string]$Path
    )
    $v = Get-VariableValue -Name $Name -Path $Path
    return (-not [string]::IsNullOrWhiteSpace($v))
}

function Format-MaskedValue {
    <#
        The ONLY formatter in the toolkit permitted to render a credential.
        Everything it returns is safe to print.
    #>
    param(
        [string]$Value,
        [string]$Kind = 'secret'
    )

    if ([string]::IsNullOrEmpty($Value)) { return '(empty)' }

    switch ($Kind) {
        'email' {
            $at = $Value.IndexOf('@')
            if ($at -gt 1) { return $Value.Substring(0, 1) + '***' + $Value.Substring($at) }
            return '***'
        }
        'url' {
            try {
                $u = [uri]$Value
                return "$($u.Scheme)://$($u.Host)/...($($Value.Length) chars)"
            } catch { return "...($($Value.Length) chars)" }
        }
        default {
            $tail = if ($Value.Length -ge 4) { $Value.Substring($Value.Length - 4) } else { '****' }
            return "***$tail ($($Value.Length) chars)"
        }
    }
}

# --- one-shot modes --------------------------------------------------------
if ($Get) {
    $value = if ($Name) { Get-VariableValue -Name $Name -Path $File }
             else { Get-AllVariables -Path $File }
    if ($null -eq $value) { exit 1 }
<#
.SYNOPSIS
    Resolve a named credential from VARIABLES.txt for use in-process.

.DESCRIPTION
    The one supported way to get a secret into a script. Reads the file
    directly; never shells out; never writes the value anywhere it could be
    logged. Returns $null when the key is absent so callers can branch.

.PARAMETER Name
    Variable name, e.g. TMDB_API_KEY.

.PARAMETER File
    Override the VARIABLES.txt path.

.EXAMPLE
    $token = Get-VariableValue "REFRESH_TOKEN"
    if (-not $token) { throw "REFRESH_TOKEN missing from VARIABLES.txt" }
#>
    # Deliberately emit the raw value as the only output. When this is used as
    # `$x = .\variables-lib.ps1 -Get -Name X`, the value goes into a variable,
    # not a console line. Do not add Write-Host here.
    if ($Name) { Write-Output $value } else { $value | ConvertTo-Json -Depth 3 }
    exit 0
}

if ($Test) {
    $path = Resolve-VariablesFile -Explicit $File
    if (-not $path) {
        Write-Host 'VARIABLES.txt not found (that is allowed: run without credentials).' -ForegroundColor Yellow
        exit 0
    }
    try {
        $vars = Read-VariablesContent -Path $path
        Write-Host "Parsed $($vars.Count) variable(s) from $path" -ForegroundColor Green
        $empty = @($vars.Keys | Where-Object { [string]::IsNullOrWhiteSpace($vars[$_]) })
        if ($empty.Count -gt 0) {
            Write-Host "  blank values (fine, treated as absent): $($empty -join ', ')" -ForegroundColor DarkGray
        }
        exit 0
    } catch {
        Write-Host "Unreadable: $($_.Exception.Message)" -ForegroundColor Red
        exit 1
    }
}

if ($Show) {
    $path = Resolve-VariablesFile -Explicit $File
    if (-not $path) { Write-Host 'No VARIABLES.txt found.' -ForegroundColor Yellow; exit 1 }
    $vars = Read-VariablesContent -Path $path
    Write-Host "Variables in $path (masked)`n" -ForegroundColor Cyan
    foreach ($k in $vars.Keys) {
        $kind = if ($k -match 'EMAIL') { 'email' } elseif ($k -match 'URL|MANIFEST') { 'url' } else { 'secret' }
        '{0,-26} {1}' -f $k, (Format-MaskedValue -Value $vars[$k] -Kind $kind)
    }
    exit 0
}
