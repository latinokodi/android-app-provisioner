#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Load the credentials a cloud-synced client run needs, and report what is available.

.DESCRIPTION
    The cloud-client-config skill tells an agent to authenticate, configure
    profiles, push addon lists and set per-platform blobs. Every one of those
    steps needs a value from VARIABLES.txt, and there was no supported way to
    get one — so the skill could only describe the rule, not follow it.

    This script is that path. It reads the file in-process (see
    scripts/lib/variables.ps1), resolves what the selected workflow needs, and
    returns a session object. It never prints a secret: `-Show` masks, and the
    returned object is meant to be consumed, not dumped.

    Two things it will not do:

      * Accept a credential as a parameter. A password on a command line is in
        shell history and in the process table; there is no safe version of that.
      * Guess a missing value. A blank key is reported as missing, and the caller
        decides whether to ask the user, fall back to a session, or skip the step.

.PARAMETER Workflow
    What you are about to do, which determines the required set:

      auth      ACCOUNT_EMAIL + (REFRESH_TOKEN or ACCOUNT_PASSWORD)
      addons    MANIFEST_PRIMARY (MANIFEST_SECONDARY optional)
      stack     INSTANCE_URL + AIO_USER_UUID
      debrid    DEBRID_PROVIDER + DEBRID_API_KEY
      kodi      KODI_WEB_URL (credentials optional)
      all       report everything

.PARAMETER Show
    Print a masked table. Safe for a console.

.PARAMETER Json
    Emit the resolved values as JSON. Contains secrets — pipe it somewhere they
    belong, never to a log file or a chat.

.EXAMPLE
    .\config-session.ps1 -Workflow addons -Show

.EXAMPLE
    $s = .\config-session.ps1 -Workflow stack
    if ($s.missing.Count -gt 0) { throw "Missing: $($s.missing -join ', ')" }
#>
[CmdletBinding()]
param(
    [ValidateSet('auth', 'addons', 'stack', 'debrid', 'kodi', 'all')]
    [string]$Workflow = 'all',

    [switch]$Show,
    [switch]$Json,
    [string]$File
)

$ErrorActionPreference = 'Stop'

# Dot-source the library's functions only. Dot-sourcing the file directly would
# also execute its param block and one-shot modes, which emit output.
$lib = Join-Path $PSScriptRoot 'lib' 'variables.ps1'
if (-not (Test-Path $lib)) { throw "Missing $lib" }
$libSource = [System.IO.File]::ReadAllText($lib)
$funcStart = $libSource.IndexOf('function Resolve-VariablesFile')
$oneShot = $libSource.IndexOf('# --- one-shot modes')
if ($funcStart -lt 0 -or $oneShot -lt 0) { throw "Unexpected structure in $lib" }
# Set before dot-sourcing: the extracted fragment runs its own path resolution at
# load time, and with $PSScriptRoot empty inside a scriptblock it needs this hint
# to know where the toolkit root is.
$script:libFile = $lib
. ([scriptblock]::Create($libSource.Substring($funcStart, $oneShot - $funcStart)))
$script:libFile = $lib

# What each workflow genuinely requires, and what is merely useful.
$requirements = @{
    auth   = @{
        Required = @('ACCOUNT_EMAIL')
        # Wrap in a comma so PowerShell keeps this as a list-of-lists; a bare
        # single-element array collapses and the loop then iterates its strings.
        AnyOf    = ,@('REFRESH_TOKEN', 'ACCOUNT_PASSWORD')
        Optional = @()
    }
    addons = @{
        Required = @('MANIFEST_PRIMARY')
        AnyOf    = @()
        Optional = @('MANIFEST_SECONDARY')
    }
    stack  = @{
        Required = @('INSTANCE_URL', 'AIO_USER_UUID')
        AnyOf    = @()
        Optional = @('DEBRID_API_KEY', 'TMDB_API_KEY', 'TVDB_API_KEY', 'FANART_API_KEY', 'MDBLIST_API_KEY')
    }
    debrid = @{
        Required = @('DEBRID_PROVIDER', 'DEBRID_API_KEY')
        AnyOf    = @()
        Optional = @()
    }
    kodi   = @{
        Required = @('KODI_WEB_URL')
        AnyOf    = @()
        Optional = @('KODI_WEB_USER', 'KODI_WEB_PASS')
    }
    all    = @{
        Required = @()
        AnyOf    = @()
        Optional = @()
    }
}

$vars = if ($File) { Get-AllVariables -Path $File } else { Get-AllVariables }

$spec = $requirements[$Workflow]
$missing = [System.Collections.Generic.List[string]]::new()
$present = [ordered]@{}

foreach ($k in $spec.Required) {
    if (Test-VariablePresent -Name $k -Path $File) { $present[$k] = $vars[$k] }
    else { $missing.Add($k) }
}

foreach ($group in $spec.AnyOf) {
    # Normalise: a group may arrive as a scalar after hashtable flattening.
    $candidates = @($group)
    if ($candidates.Count -eq 0) { continue }

    $found = @($candidates | Where-Object { Test-VariablePresent -Name $_ -Path $File })
    if ($found.Count -gt 0) {
        $present[$found[0]] = $vars[$found[0]]
    } else {
        $missing.Add("one of: $($candidates -join ', ')")
    }
}

foreach ($k in $spec.Optional) {
    if (Test-VariablePresent -Name $k -Path $File) { $present[$k] = $vars[$k] }
}

if ($Json) {
    [pscustomobject]@{
        workflow = $Workflow
        values   = $present
        missing  = @($missing)
    } | ConvertTo-Json -Depth 4
    exit 0
}

if ($Show) {
    Write-Host "Workflow: $Workflow`n" -ForegroundColor Cyan
    if ($present.Count -gt 0) {
        Write-Host 'Available:' -ForegroundColor Green
        foreach ($k in $present.Keys) {
            $kind = switch -Regex ($k) {
                'EMAIL'          { 'email' }
                'URL'            { 'url' }
                default          { 'secret' }
            }
            '  {0,-22} {1}' -f $k, (Format-MaskedValue -Value $present[$k] -Kind $kind)
        }
    } else {
        Write-Host 'Nothing resolved for this workflow.' -ForegroundColor Yellow
    }

    Write-Host ''
    if ($missing.Count -gt 0) {
        Write-Host 'Missing:' -ForegroundColor Yellow
        foreach ($m in $missing) { Write-Host "  $m" }
        Write-Host ''
        Write-Host 'Ask the user to add these to VARIABLES.txt, or choose the path that' -ForegroundColor DarkGray
        Write-Host 'needs no credentials (sign in through the app once and reuse the session).' -ForegroundColor DarkGray
        exit 1
    }
    Write-Host 'All required values present.' -ForegroundColor Green
    exit 0
}

# Default: return the session object for the caller to use in-process.
[pscustomobject]@{
    Workflow = $Workflow
    Values   = $present
    Missing  = @($missing)
    Ready    = ($missing.Count -eq 0)
}
