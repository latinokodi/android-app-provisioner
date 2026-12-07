#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Audit every known URL in the registry: is it reachable, and is its hash still right?

.DESCRIPTION
    The registry pins direct download URLs so a provisioning run does not depend on
    a vendor's API being up. The cost of pinning is that pins rot. This script is
    what keeps that cost from landing on a user mid-run.

    For every `urls:` entry it reports one of:

      ok        reachable, and the recorded hash is unverified-but-uncontradicted
      verified  reachable, downloaded, and the hash matches the registry exactly
      nohash    reachable, but no hash recorded yet (fill it in)
      drifted   reachable, but the bytes no longer match the recorded hash
                — the vendor re-cut the release. Update the pin or the hash.
      dead      not reachable. The resolver will fall back to the vendor recipe;
                update the pinned URL to make the fast path work again.

    -VerifyHash downloads the file, which is the only way to know. It is skipped by
    default because a full pass is about 1.6 GB.

    Read-only: it never writes the registry. The `-Fix` hint at the end tells you
    which entries need attention and what to do about each.

.PARAMETER Abi
    Limit to entries for these ABIs. Default: every entry.

.PARAMETER VerifyHash
    Download each candidate and compare. Slow, authoritative.

.PARAMETER App
    Limit to one app id.

.PARAMETER Json
    Machine-readable report.

.EXAMPLE
    .\check-urls.ps1

.EXAMPLE
    .\check-urls.ps1 -App couch-tv -VerifyHash

.EXAMPLE
    .\check-urls.ps1 -Abi x86_64 -VerifyHash -Json
#>
[CmdletBinding()]
param(
    [string[]]$Abi,
    [switch]$VerifyHash,
    [string]$App,
    [switch]$Json,
    [int]$TimeoutSec = 25,
    [string]$Registry = (Join-Path $PSScriptRoot '..' 'reference' 'registry' 'apps.yaml')
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Registry)) { throw "Registry not found: $Registry" }

# One registry reader, shared.
. (Join-Path $PSScriptRoot 'lib' 'registry.ps1')

try {
    $doc = Read-AppRegistry -Path (Get-RegistryPath -Override $Registry)
} catch {
    Write-Host "Cannot read the app registry: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "  fix: correct reference/registry/apps.yaml, then run .\scripts\gen-docs.ps1" -ForegroundColor DarkGray
    exit 1
}
$apps = @($doc['apps'])
if ($App) { $apps = @($apps | Where-Object { $_['id'] -eq $App -or $_['name'] -eq $App }) }
. (Join-Path $PSScriptRoot 'lib' 'http.ps1')

# Collect every candidate URL first, so all the liveness checks can run in one
# concurrent batch instead of one blocking HEAD per row. Sequential costs ~450 ms
# per URL; the batch costs about one round trip for the whole registry.
$allUrls = @()
foreach ($a in $apps) {
    $u = $a['urls']
    if (-not $u) { continue }
    foreach ($abiKey in $u.Keys) {
        if ($Abi -and $abiKey -notin @($Abi)) { continue }
        $candidate = $u[$abiKey]['url']
        if ($candidate -and $candidate -ne 'null') { $allUrls += $candidate }
    }
}
$statusCodes = Get-UrlStatusCodeBatch -Urls $allUrls -TimeoutSec $TimeoutSec

$rows = foreach ($a in $apps) {
    $urls = $a['urls']
    if (-not $urls) { continue }

    foreach ($abiKey in $urls.Keys) {
        if ($Abi -and $abiKey -notin @($Abi)) { continue }
        $e = $urls[$abiKey]
        $url = $e['url']
        if (-not $url) { continue }   # explicit "we do not publish this ABI"

        $recorded = $e['sha256']
        if ($recorded -eq 'null') { $recorded = $null }

        $code = if ($statusCodes.ContainsKey($url)) { $statusCodes[$url] } else { Get-UrlStatusCode -Url $url -TimeoutSec $TimeoutSec }
        $alive = $code -match '^2\d\d$'

        $status = 'dead'
        $note = ''
        $actual = $null

        if (-not $alive) {
            $status = 'dead'
            $note = "HTTP $code"
        } elseif ($VerifyHash -and $recorded) {
            $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("chk-" + [guid]::NewGuid() + '.apk')
            try {
                & $curl.Source -sL --fail --max-time 600 -o $tmp $url 2>$null
                if ($LASTEXITCODE -eq 0 -and (Test-Path $tmp)) {
                    $actual = (Get-FileHash $tmp -Algorithm SHA256).Hash
                    if ($actual -eq $recorded) {
                        $status = 'verified'
                    } else {
                        $status = 'drifted'
                        $note = 'bytes differ from the recorded hash'
                    }
                } else {
                    $status = 'dead'
                    $note = 'download failed'
                }
            } finally {
                Remove-Item $tmp -Force -ErrorAction SilentlyContinue
            }
        } elseif (-not $recorded) {
            $status = 'nohash'
            $note = 'reachable; hash never recorded'
        } else {
            $status = 'ok'
            $note = 'reachable; hash not re-checked (pass -VerifyHash)'
        }

        [pscustomobject]@{
            App      = $a['id']
            Abi      = $abiKey
            Version  = $e['version']
            Http     = $code
            Status   = $status
            SizeMB   = $e['sizeMB']
            Recorded = $recorded
            Actual   = $actual
            Note     = $note
            Url      = $url
        }
    }
}

$rows = @($rows)
if ($rows.Count -eq 0) {
    Write-Host 'No URLs matched the filter.' -ForegroundColor Yellow
    exit 0
}
# A `url: null` entry means the vendor does not publish that ABI at all. It is
# skipped at collection time, not reported as a dead link.

if ($Json) {
    $rows | ConvertTo-Json -Depth 4
} else {
    $rows | Sort-Object App, Abi |
        Format-Table App, Abi, Version, Http, Status, SizeMB, Note -AutoSize -Wrap | Out-String | Write-Host
}

$byStatus = $rows | Group-Object Status | ForEach-Object { "$($_.Count) $($_.Name)" }
Write-Host ''
Write-Host "Checked $($rows.Count) URL(s): $($byStatus -join ', ')" -ForegroundColor Cyan

$needsWork = @($rows | Where-Object { $_.Status -in 'dead', 'drifted', 'nohash' })
if ($needsWork.Count -eq 0) {
    Write-Host 'Every pinned URL is reachable and consistent with the registry.' -ForegroundColor Green
    exit 0
}

Write-Host ''
Write-Host 'Needs attention:' -ForegroundColor Yellow
foreach ($r in $needsWork) {
    switch ($r.Status) {
        'dead' {
            Write-Host "  $($r.App)/$($r.Abi): URL is dead ($($r.Http))." -ForegroundColor Red
            Write-Host "    The resolver will fall back to the vendor recipe, so runs still work —" -ForegroundColor DarkGray
            Write-Host "    but update the pin:  $($r.Url)" -ForegroundColor DarkGray
        }
        'drifted' {
            Write-Host "  $($r.App)/$($r.Abi): hash drifted — the vendor re-cut this release." -ForegroundColor Red
            Write-Host "    recorded: $($r.Recorded)" -ForegroundColor DarkGray
            Write-Host "    actual  : $($r.Actual)" -ForegroundColor DarkGray
            Write-Host '    Confirm the new bytes with apk-verify, then update both the hash and sizeMB.' -ForegroundColor DarkGray
        }
        'nohash' {
            Write-Host "  $($r.App)/$($r.Abi): no hash recorded." -ForegroundColor Yellow
            Write-Host '    Run with -VerifyHash on a known-good download and paste the value in.' -ForegroundColor DarkGray
        }
    }
}
exit 1
