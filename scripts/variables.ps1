#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Create, validate, and audit the central VARIABLES.txt file.

.DESCRIPTION
    VARIABLES.txt holds the operator's accounts, API keys and manifest URLs. This
    script scaffolds it, validates it without ever printing secret values, and
    reports which entries the toolkit actually consumes.

    Parsing rules enforced here (and mirrored in the Python readers):
      * split on the FIRST '=' only   -> manifest URLs contain '=' in query strings
      * trim whitespace              -> copy-paste artefacts
      * skip blank lines and '#'
      * tolerate a UTF-8 BOM         -> Windows editors add one silently
      * treat every value as opaque  -> no interpolation, no quote stripping

.PARAMETER Action
    init    Create VARIABLES.txt from the template (never overwrites)
    check   Validate presence/format of required variables
    show    List variable names with masked fingerprints
    used    Show which variables the scripts reference
    path    Print the resolved file path

.PARAMETER File
    Path to VARIABLES.txt. Defaults to ../VARIABLES.txt relative to this script.

.EXAMPLE
    .\variables.ps1 -Action init
    .\variables.ps1 -Action check
#>
[CmdletBinding()]
param(
    [ValidateSet('init', 'check', 'show', 'used', 'path')]
    [string]$Action = 'check',

    [string]$File = (Join-Path $PSScriptRoot '..' 'VARIABLES.txt')
)

$ErrorActionPreference = 'Stop'

# Variables the toolkit knows about. 'Required' is advisory; check reports
# MISSING only for entries marked required.
#
# Keep this list in step with templates/VARIABLES.example.txt. The lint script
# checks that every name here appears there, and that every name referenced by a
# script appears here.
$Schema = @(
    # --- cloud-synced client account ---
    @{ Name = 'ACCOUNT_EMAIL';       Required = $false; Kind = 'email';  Note = 'Sign-in e-mail for a cloud-synced client' }
    @{ Name = 'ACCOUNT_PASSWORD';    Required = $false; Kind = 'secret'; Note = 'Prefer a refresh token or manual login instead' }
    @{ Name = 'REFRESH_TOKEN';       Required = $false; Kind = 'secret'; Note = 'Shortest-lived credential; preferred over a password' }

    # --- metadata and ratings providers ---
    @{ Name = 'TMDB_API_KEY';        Required = $false; Kind = 'key';    Note = 'Metadata provider key' }
    @{ Name = 'TVDB_API_KEY';        Required = $false; Kind = 'key';    Note = 'Alternative art provider; required only if selected' }
    @{ Name = 'FANART_API_KEY';      Required = $false; Kind = 'key';    Note = 'Required when an art provider is set to fanart' }
    @{ Name = 'MDBLIST_API_KEY';     Required = $false; Kind = 'key';    Note = 'Ratings provider key' }

    # --- addon stack (aiostreams / aiometadata) ---
    @{ Name = 'INSTANCE_URL';        Required = $false; Kind = 'url';    Note = 'AIOStreams instance base URL' }
    @{ Name = 'AIO_USER_UUID';       Required = $false; Kind = 'secret'; Note = 'AIOStreams user id for the config API' }
    @{ Name = 'MANIFEST_PRIMARY';    Required = $false; Kind = 'url';    Note = 'Primary addon manifest' }
    @{ Name = 'MANIFEST_SECONDARY';  Required = $false; Kind = 'url';    Note = 'Secondary addon manifest' }

    # --- debrid ---
    @{ Name = 'DEBRID_PROVIDER';     Required = $false; Kind = 'text';   Note = 'realdebrid | torbox | premiumize | easynews' }
    @{ Name = 'DEBRID_API_KEY';      Required = $false; Kind = 'secret'; Note = 'Debrid provider API token' }

    # --- Kodi ---
    @{ Name = 'KODI_WEB_URL';        Required = $false; Kind = 'url';    Note = 'Optional Kodi JSON-RPC endpoint, e.g. http://host:8080/jsonrpc' }
    @{ Name = 'KODI_WEB_USER';       Required = $false; Kind = 'text';   Note = 'Kodi web server username' }
    @{ Name = 'KODI_WEB_PASS';       Required = $false; Kind = 'secret'; Note = 'Kodi web server password' }

    # --- ephemeral, for wireless pairing ---
    @{ Name = 'PAIR_CODE';           Required = $false; Kind = 'secret'; Note = '6-digit wireless-debugging code; prefer the env var over the CLI' }
)

function Resolve-Target {
    return [System.IO.Path]::GetFullPath($File)
}

function Read-Variables([string]$path) {
    if (-not (Test-Path $path)) { return $null }

    $map = [ordered]@{}
    $raw = [System.IO.File]::ReadAllText($path)
    # Strip a UTF-8 BOM if present.
    if ($raw.Length -gt 0 -and $raw[0] -eq [char]0xFEFF) { $raw = $raw.Substring(1) }

    foreach ($line in ($raw -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line.TrimStart().StartsWith('#')) { continue }
        $idx = $line.IndexOf('=')
        if ($idx -lt 1) { continue }
        # First '=' only: URLs legitimately contain more.
        $k = $line.Substring(0, $idx).Trim()
        $v = $line.Substring($idx + 1)   # preserve inner spaces, trim ends
        $v = $v.Trim()
        # Later occurrences win, and an ordered dictionary keeps first position
        # with the new value, which is what a reader expects from .env semantics.
        if ($k) { $map[$k] = $v }
    }
    return $map
}

function Get-DuplicateKeys([string]$path) {
    if (-not (Test-Path $path)) { return @() }
    $raw = [System.IO.File]::ReadAllText($path)
    if ($raw.Length -gt 0 -and $raw[0] -eq [char]0xFEFF) { $raw = $raw.Substring(1) }
    $names = foreach ($line in ($raw -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line.TrimStart().StartsWith('#')) { continue }
        $idx = $line.IndexOf('=')
        if ($idx -lt 1) { continue }
        $line.Substring(0, $idx).Trim()
    }
    return @($names | Group-Object | Where-Object Count -gt 1 | ForEach-Object { $_.Name })
}

function Mask-Value([string]$v, [string]$kind) {
    if ([string]::IsNullOrEmpty($v)) { return '(empty)' }
    if ($kind -eq 'email') {
        $at = $v.IndexOf('@')
        if ($at -gt 1) { return $v.Substring(0, 1) + '***' + $v.Substring($at) }
        return '***'
    }
    if ($kind -eq 'url') {
        try {
            $u = [uri]$v
            return "$($u.Scheme)://$($u.Host)/...($($v.Length) chars)"
        } catch { return "...($($v.Length) chars)" }
    }
    $tail = if ($v.Length -ge 4) { $v.Substring($v.Length - 4) } else { '****' }
    return "***$tail ($($v.Length) chars)"
}

function Test-Suspicious($var, [string]$value) {
    if ([string]::IsNullOrEmpty($value)) { return $false }
    switch ($var.Kind) {
        'url'    { return -not ($value -match '^https?://') }
        'email'  { return -not ($value -match '^\S+@\S+\.\S+$') }
        'key'    { return ($value -match '^https?://') }
        default  { return $false }
    }
}

$target = Resolve-Target

switch ($Action) {

    'path' {
        $target
        Write-Host ('exists: ' + (Test-Path $target)) -ForegroundColor DarkGray
    }

    'init' {
        if (Test-Path $target) {
            Write-Host "VARIABLES.txt already exists at $target" -ForegroundColor Yellow
            Write-Host 'Not overwriting. Edit it directly, or move it aside first.' -ForegroundColor DarkGray
            exit 0
        }

        # Single source of truth: the template. An inline copy here would drift
        # from templates/VARIABLES.example.txt the first time a key is added.
        $templatePath = Join-Path $PSScriptRoot '..' 'templates' 'VARIABLES.example.txt'
        if (-not (Test-Path $templatePath)) {
            throw "Template missing: $templatePath. Restore it from the repository."
        }
        $template = [System.IO.File]::ReadAllText($templatePath)

        $dir = Split-Path $target -Parent
        if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        Set-Content -Path $target -Value $template -Encoding utf8NoBOM
        Write-Host "Created $target" -ForegroundColor Green

        # Restrictive permissions where the platform supports it.
        if ($IsWindows) {
            try {
                icacls $target /inheritance:r /grant:r "$($env:USERNAME):(R,W)" | Out-Null
            } catch { Write-Host '  (could not tighten ACL; do it manually)' -ForegroundColor DarkGray }
        } else {
            & chmod 600 $target
        }

        # Add an ignore rule if we are inside a git repo.
        $gitRoot = Split-Path $PSScriptRoot -Parent
        while ($gitRoot -and -not (Test-Path (Join-Path $gitRoot '.git'))) {
            $parent = Split-Path $gitRoot -Parent
            if ($parent -eq $gitRoot) { $gitRoot = $null; break }
            $gitRoot = $parent
        }
        if ($gitRoot) {
            $ignore = Join-Path $gitRoot '.gitignore'
            $rule = 'VARIABLES.txt'
            $existing = if (Test-Path $ignore) { Get-Content $ignore -Raw } else { '' }
            if ($existing -notmatch [regex]::Escape($rule)) {
                Add-Content -Path $ignore -Value "`n# credentials`n$rule`nbackups/`napks/`n"
                Write-Host "Added '$rule' to $ignore" -ForegroundColor Green
            }
        } else {
            Write-Host 'Not a git repo: no .gitignore rule added. Do not commit this file.' -ForegroundColor DarkGray
        }

        Write-Host "`nNext: fill in the values, then run:" -ForegroundColor Cyan
        Write-Host '  .\variables.ps1 -Action check' -ForegroundColor DarkGray
    }

    'check' {
        if (-not (Test-Path $target)) {
            Write-Host "VARIABLES.txt not found at $target" -ForegroundColor Red
            Write-Host 'Run: .\variables.ps1 -Action init' -ForegroundColor DarkGray
            exit 1
        }

        $vars = Read-Variables $target
        Write-Host "Validating $target`n" -ForegroundColor Cyan

        $rows = foreach ($v in $Schema) {
            $present = $vars.Contains($v.Name)
            $val = if ($present) { $vars[$v.Name] } else { $null }

            $status =
                if (-not $present) { if ($v.Required) { 'MISSING' } else { 'absent' } }
                elseif ([string]::IsNullOrWhiteSpace($val)) { if ($v.Required) { 'EMPTY' } else { 'blank' } }
                elseif ($val -match '^<.*>$' -or $val -eq 'change-me') { 'PLACEHOLDER' }
                elseif (Test-Suspicious $v $val) { 'SUSPICIOUS' }
                else { 'OK' }

            [pscustomobject]@{
                Variable = $v.Name
                Status   = $status
                Value    = Mask-Value $val $v.Kind
                Note     = $v.Note
            }
        }

        # Out-String explicitly: mixing Format-Table with later Write-Host in the
        # same captured stream makes PowerShell emit a formatting-conflict error.
        $rows | Format-Table -AutoSize -Wrap | Out-String | Write-Host

        # Unknown keys are not errors, but worth surfacing.
        $known = $Schema.Name
        $extra = @($vars.Keys | Where-Object { $_ -notin $known })
        if ($extra.Count -gt 0) {
            Write-Host "Additional variables present: $($extra -join ', ')" -ForegroundColor DarkGray
        }

        # A key defined twice is almost always an accident, and the two entries
        # can hold different values. Say so rather than silently picking one.
        $dups = @(Get-DuplicateKeys $target)
        if ($dups.Count -gt 0) {
            Write-Host "Duplicate keys (the last occurrence wins): $($dups -join ', ')" -ForegroundColor Yellow
        }

        $problems = @($rows | Where-Object { $_.Status -in 'MISSING', 'EMPTY', 'PLACEHOLDER', 'SUSPICIOUS' })
        if ($dups.Count -gt 0) { $problems += [pscustomobject]@{ Variable = ($dups -join ','); Status = 'DUPLICATE' } }
        Write-Host ''
        if ($problems.Count -eq 0) {
            Write-Host 'All present variables look valid.' -ForegroundColor Green
            exit 0
        }
        Write-Host "$($problems.Count) issue(s) need attention:" -ForegroundColor Yellow
        foreach ($p in $problems) {
            Write-Host ("  {0,-22} {1}" -f $p.Variable, $p.Status) -ForegroundColor Yellow
        }
        exit 1
    }

    'show' {
        $vars = Read-Variables $target
        if (-not $vars) { throw "VARIABLES.txt not found at $target" }
        Write-Host "Variables in $target (values masked)`n" -ForegroundColor Cyan
        foreach ($k in $vars.Keys) {
            $schema = $Schema | Where-Object Name -eq $k
            $kind = if ($schema) { $schema.Kind } else { 'secret' }
            "{0,-24} {1}" -f $k, (Mask-Value $vars[$k] $kind)
        }
    }

    'used' {
        # Which variables do the scripts actually read?
        #
        # The previous version of this action grepped for a "V['KEY']" pattern
        # that appears nowhere in the codebase, so it always reported "no" for
        # everything. This version looks for the names the code really uses:
        # Get-VariableValue / Get-VariablePresent from scripts/lib/variables.ps1,
        # and get_variable / require_variable in the POSIX scripts.
        $patterns = @(
            'Get-VariableValue\s+(?:-Name\s+)?[''"]?(?<n>[A-Z][A-Z0-9_]+)',
            'Get-VariablePresent\s+(?:-Name\s+)?[''"]?(?<n>[A-Z][A-Z0-9_]+)',
            'get_variable\s+[''"]?(?<n>[A-Z][A-Z0-9_]+)',
            'require_variable\s+[''"]?(?<n>[A-Z][A-Z0-9_]+)',
            # Declarative requirement tables, e.g. Required = @('X', 'Y')
            '(?:Required|Optional|AnyOf)\s*=\s*[^\r\n]*',
            'VARIABLES\.(?<n>[A-Z][A-Z0-9_]+)'
        )

        $referenced = @{}
        $searchRoots = @(
            (Join-Path $PSScriptRoot '*.ps1'),
            (Join-Path $PSScriptRoot 'lib' '*.ps1'),
            (Join-Path $PSScriptRoot 'posix' '*.sh')
        )
        foreach ($glob in $searchRoots) {
            foreach ($s in Get-ChildItem $glob -ErrorAction SilentlyContinue) {
                if ($s.Name -eq 'variables.ps1') { continue }   # skip self
                $content = [System.IO.File]::ReadAllText($s.FullName)
                foreach ($p in $patterns) {
                    foreach ($m in [regex]::Matches($content, $p)) {
                        if ($m.Groups['n'].Success) {
                            $referenced[$m.Groups['n'].Value] = $s.Name
                        } else {
                            # Requirement tables list names as quoted strings.
                            foreach ($q in [regex]::Matches($m.Value, "'(?<n>[A-Z][A-Z0-9_]+)'")) {
                                $referenced[$q.Groups['n'].Value] = $s.Name
                            }
                        }
                    }
                }
            }
        }

        $vars = Read-Variables $target
        Write-Host 'Variable                    In file  Consumed by' -ForegroundColor Cyan
        Write-Host '--------------------------- --------- ---------------------------'

        $names = @($Schema.Name) + @($vars.Keys) | Select-Object -Unique | Sort-Object
        $orphans = 0
        foreach ($k in $names) {
            if (-not $k) { continue }
            $inFile = if ($vars -and $vars.Contains($k)) { 'yes' } else { 'no' }
            $by = if ($referenced.ContainsKey($k)) { $referenced[$k] } else { '—' }
            if (-not $referenced.ContainsKey($k) -and $inFile -eq 'yes') { $orphans++ }
            '{0,-27} {1,-9} {2}' -f $k, $inFile, $by
        }

        Write-Host ''
        if ($orphans -gt 0) {
            Write-Host "$orphans variable(s) set in the file but read by nothing." -ForegroundColor Yellow
            Write-Host 'Either wire them up, or delete them so the file stops implying support.' -ForegroundColor DarkGray
        }
    }
}
