#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Concurrent URL liveness checking, shared by resolve-app and check-urls.

.DESCRIPTION
    A single HEAD costs ~450 ms on a cold connection (DNS + TLS), so checking the
    whole registry sequentially took 6 s in resolve-app and 14 s in check-urls.
    Both now do every check in one concurrent batch, which costs roughly one round
    trip regardless of how many URLs there are.

    Dot-source this file, then call Test-UrlAliveBatch. It is deliberately a small
    module rather than duplicated code in two scripts: the previous duplication is
    exactly how the `-o $null` bug survived in one copy.
#>
[CmdletBinding()]
param()

$script:CurlSink = if ($IsWindows -or $env:OS -eq 'Windows_NT') { 'NUL' } else { '/dev/null' }

function Get-CurlExe {
    $c = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    return $null
}

function Test-UrlAlive {
    <#
        One URL. Falls back to Invoke-WebRequest when curl is absent.
        A HEAD request is not universally supported, so this uses -I and accepts
        any 2xx.
    #>
    param(
        [string]$Url,
        [int]$TimeoutSec = 25
    )

    if (-not $Url) { return $false }

    $curl = Get-CurlExe
    if ($curl) {
        # -o NUL, not `-o $null`: PowerShell turns $null into an empty argument and
        # curl then treats the URL as the output target, so every check "fails".
        $code = & $curl -sIL --max-time $TimeoutSec -o $script:CurlSink -w '%{http_code}' $Url 2>$null
        return ("$code".Trim() -match '^2\d\d$')
    }

    try {
        $r = Invoke-WebRequest -Uri $Url -Method Head -TimeoutSec $TimeoutSec -UseBasicParsing
        return ($r.StatusCode -ge 200 -and $r.StatusCode -lt 300)
    } catch { return $false }
}

function Test-UrlAliveBatch {
    <#
        Many URLs, one wait. Returns a hashtable of url -> $true/$false.
        Every process is started before any is awaited, so total wall time is the
        slowest single request rather than the sum.
    #>
    param(
        [string[]]$Urls,
        [int]$TimeoutSec = 25
    )

    $results = @{}
    $unique = @($Urls | Where-Object { $_ } | Select-Object -Unique)
    if ($unique.Count -eq 0) { return $results }

    $curl = Get-CurlExe
    if (-not $curl) {
        foreach ($u in $unique) { $results[$u] = Test-UrlAlive -Url $u -TimeoutSec $TimeoutSec }
        return $results
    }

    $pending = foreach ($u in $unique) {
        $psi = [System.Diagnostics.ProcessStartInfo]::new($curl)
        foreach ($a in @('-sIL', '--max-time', "$TimeoutSec", '-o', $script:CurlSink, '-w', '%{http_code}', $u)) {
            $psi.ArgumentList.Add("$a")
        }
        $psi.RedirectStandardOutput = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        [pscustomobject]@{ Url = $u; Proc = [System.Diagnostics.Process]::Start($psi) }
    }
    $pending = @($pending)

    foreach ($p in $pending) {
        $outTask = $p.Proc.StandardOutput.ReadToEndAsync()
        $p.Proc.WaitForExit(($TimeoutSec + 5) * 1000) | Out-Null
        if (-not $p.Proc.HasExited) {
            try { $p.Proc.Kill() } catch { }
            $results[$p.Url] = $false
            continue
        }
        $results[$p.Url] = ("$($outTask.Result)".Trim() -match '^2\d\d$')
    }

    return $results
}

function Get-UrlStatusCode {
    <#
        The raw HTTP code, for reporting. $null means curl could not get one (DNS
        failure, timeout) which callers render as 000.
    #>
    param(
        [string]$Url,
        [int]$TimeoutSec = 25
    )
    if (-not $Url) { return $null }
    $curl = Get-CurlExe
    if (-not $curl) { return $null }
    $code = & $curl -sIL --max-time $TimeoutSec -o $script:CurlSink -w '%{http_code}' $Url 2>$null
    $code = "$code".Trim()
    if ($code -match '^\d{3}$') { return $code }
    return '000'
}

function Get-UrlStatusCodeBatch {
    <#
        Every URL's status code in one concurrent pass. Returns url -> '200' etc.
        This is what check-urls uses so the audit reports real codes rather than
        just a boolean.
    #>
    param(
        [string[]]$Urls,
        [int]$TimeoutSec = 25
    )

    $results = @{}
    $unique = @($Urls | Where-Object { $_ } | Select-Object -Unique)
    if ($unique.Count -eq 0) { return $results }

    $curl = Get-CurlExe
    if (-not $curl) {
        foreach ($u in $unique) { $results[$u] = if (Test-UrlAlive -Url $u -TimeoutSec $TimeoutSec) { '200' } else { '000' } }
        return $results
    }

    $pending = foreach ($u in $unique) {
        $psi = [System.Diagnostics.ProcessStartInfo]::new($curl)
        foreach ($a in @('-sIL', '--max-time', "$TimeoutSec", '-o', $script:CurlSink, '-w', '%{http_code}', $u)) {
            $psi.ArgumentList.Add("$a")
        }
        $psi.RedirectStandardOutput = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        [pscustomobject]@{ Url = $u; Proc = [System.Diagnostics.Process]::Start($psi) }
    }
    $pending = @($pending)

    foreach ($p in $pending) {
        $outTask = $p.Proc.StandardOutput.ReadToEndAsync()
        $p.Proc.WaitForExit(($TimeoutSec + 5) * 1000) | Out-Null
        if (-not $p.Proc.HasExited) {
            try { $p.Proc.Kill() } catch { }
            $results[$p.Url] = '000'
            continue
        }
        $code = "$($outTask.Result)".Trim()
        $results[$p.Url] = if ($code -match '^\d{3}$') { $code } else { '000' }
    }

    return $results
}
