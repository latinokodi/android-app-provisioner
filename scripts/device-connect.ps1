#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Connect to a real TV device over network ADB, or pair a wireless-debugging
    device. Emulator support exists but is opt-in.

.DESCRIPTION
    Most users are on Fire TV, Android TV, Google TV, a TV box, or an Android
    smart TV. Those devices are reached over the LAN on port 5555, not over USB,
    and they are never at 127.0.0.1.

    This script:
      * discovers advertising devices via mDNS
      * connects to a named host on the correct port
      * pairs an Android 11+ wireless-debugging device (code-based)
      * reports device state and suggests the fix for each failure

    Emulator targets are only attempted with -Emulator, because applying emulator
    defaults to real hardware is the most common cause of a dead-end here.

.PARAMETER HostAddress
    The device's LAN IP, e.g. 192.168.1.42

.PARAMETER Port
    ADB port. Defaults to 5555 (standard for Fire TV, Android TV, most boxes).

.PARAMETER Emulator
    Target a local emulator on 127.0.0.1. Requires -Port.

.PARAMETER Discover
    List devices advertising _adb-tls-connect / _adb._tcp on the LAN.

.PARAMETER Pair
    Pair an Android 11+ wireless-debugging device using a 6-digit code.

.PARAMETER PairPort
    The pairing port shown on the device (differs from the connect port).

.PARAMETER PairCode
    The 6-digit pairing code. If omitted, the script reads $env:PAIR_CODE, then
    PAIR_CODE from VARIABLES.txt, then prompts. Never pass it on the command line
    if you can avoid it: it lands in shell history and the process table.

.EXAMPLE
    .\device-connect.ps1 -HostAddress 192.168.1.42

.EXAMPLE
    .\device-connect.ps1 -Discover

.EXAMPLE
    .\device-connect.ps1 -Pair -HostAddress 192.168.1.50 -PairPort 41234

.EXAMPLE
    .\device-connect.ps1 -Emulator -Port <vendor-port>
#>
[CmdletBinding(DefaultParameterSetName = 'Connect')]
param(
    [Parameter(ParameterSetName = 'Connect', Mandatory)]
    [Parameter(ParameterSetName = 'Pair', Mandatory)]
    [string]$HostAddress,

    [Parameter(ParameterSetName = 'Connect')]
    [Parameter(ParameterSetName = 'Emulator')]
    [int]$Port = 5555,

    [Parameter(ParameterSetName = 'Discover', Mandatory)]
    [switch]$Discover,

    [Parameter(ParameterSetName = 'Pair', Mandatory)]
    [switch]$Pair,

    [Parameter(ParameterSetName = 'Pair')]
    [int]$PairPort,

    [Parameter(ParameterSetName = 'Pair')]
    [string]$PairCode,

    [Parameter(ParameterSetName = 'Emulator', Mandatory)]
    [switch]$Emulator,

    [int]$TimeoutSeconds = 15
)

$ErrorActionPreference = 'Stop'
$adbExe = Join-Path $PSScriptRoot '..' 'adb' 'adb.exe'
if (-not (Test-Path $adbExe)) {
    $onPath = Get-Command adb -ErrorAction SilentlyContinue
    if ($onPath) { $adbExe = $onPath.Source } else { throw 'ADB not found. Run: .\adb.ps1 -Action setup' }
}

function Invoke-Adb { param([string[]]$A) & $adbExe @A 2>&1 }

function Invoke-AdbWithTimeout {
    <#
        `adb connect` blocks for the OS TCP timeout (~20s per address) when a host
        silently drops packets, which is the normal case on an isolated Wi-Fi
        network. -TimeoutSeconds existed but was never applied; this makes it real.
        Returns $null on timeout so callers can distinguish "no answer" from "refused".
    #>
    param([string[]]$A, [int]$Seconds = 15)

    $psi = [System.Diagnostics.ProcessStartInfo]::new($adbExe)
    foreach ($x in $A) { $psi.ArgumentList.Add($x) }
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($psi)
    $out = $proc.StandardOutput.ReadToEndAsync()
    $err = $proc.StandardError.ReadToEndAsync()

    if (-not $proc.WaitForExit($Seconds * 1000)) {
        try { $proc.Kill() } catch { }
        return $null
    }
    return @(($out.Result + $err.Result) -split "`r?`n" | Where-Object { $_ -ne '' })
}

function Show-State {
    param([string]$Serial)
    $out = (Invoke-Adb @('devices')) -join "`n"
    $line = ($out -split "`n" | Where-Object { $_ -like "$Serial*" }) -join ''

    if (-not $line) {
        Write-Host '  state: not listed' -ForegroundColor Red
        Write-Host '  -> device may be asleep, on another subnet, or AP isolation is on' -ForegroundColor DarkGray
        Write-Host '  -> confirm ADB debugging is still enabled on the device' -ForegroundColor DarkGray
        return $false
    }
    if ($line -match '\sunauthorized') {
        Write-Host '  state: unauthorized' -ForegroundColor Yellow
        Write-Host '  -> a prompt is waiting ON THE TV: "Allow USB debugging?"' -ForegroundColor DarkGray
        Write-Host '  -> tick "Always allow from this computer", then press Allow' -ForegroundColor DarkGray
        Write-Host '  -> if no prompt appears, revoke authorisations on the device and retry' -ForegroundColor DarkGray
        return $false
    }
    if ($line -match '\soffline') {
        Write-Host '  state: offline' -ForegroundColor Yellow
        Write-Host '  -> stale server handle; running kill-server and retrying' -ForegroundColor DarkGray
        Invoke-Adb @('kill-server') | Out-Null
        Start-Sleep -Seconds 1
        Invoke-Adb @('start-server') | Out-Null
        Invoke-Adb @('connect', $Serial) | Out-Null
        return (Show-State -Serial $Serial)
    }

    Write-Host '  state: device (ready)' -ForegroundColor Green

    $model = (Invoke-Adb @('-s', $Serial, 'shell', 'getprop ro.product.model')) -join ''
    $abi = (Invoke-Adb @('-s', $Serial, 'shell', 'getprop ro.product.cpu.abilist')) -join ''
    if ($model.Trim()) {
        Write-Host "  model: $($model.Trim())" -ForegroundColor DarkGray
        Write-Host '  -> confirm this matches the device the user expects' -ForegroundColor DarkGray
    }
    if ($abi.Trim()) {
        Write-Host "  abi  : $($abi.Trim())" -ForegroundColor DarkGray
    }
    return $true
}

Invoke-Adb @('start-server') | Out-Null

switch ($PSCmdlet.ParameterSetName) {

    'Discover' {
        Write-Host 'Looking for devices advertising ADB over the network...' -ForegroundColor Cyan
        $mdns = (Invoke-Adb @('mdns', 'services')) -join "`n"
        if ($mdns -match '_adb') {
            Write-Host $mdns
            Write-Host "`nConnect with: .\device-connect.ps1 -HostAddress <IP>" -ForegroundColor DarkGray
        } else {
            Write-Host 'No advertising devices found.' -ForegroundColor Yellow
            Write-Host @'
This is normal for FireOS and many TV boxes, which do not advertise over mDNS.

Get the address from the device itself:
  Fire TV      : Settings > My Fire TV > About > Network
  Google TV    : Settings > Network & Internet > <your network> > IP address
  Android TV   : Settings > Network & Internet
  TV box       : Settings > Network, or your router's client list
'@ -ForegroundColor DarkGray
        }
    }

    'Pair' {
        if (-not $PairPort) { throw '-PairPort is required. Use the port shown under "Pair device with pairing code".' }

        if (-not $PairCode) {
            # Resolve from the environment or VARIABLES.txt before prompting.
            # The skill's own rule is that a secret never appears on a command
            # line, where it lands in shell history and the process table.
            $PairCode = $env:PAIR_CODE
        }
        if (-not $PairCode) {
            $lib = Join-Path $PSScriptRoot 'lib' 'variables.ps1'
            if (Test-Path $lib) {
                try {
                    $PairCode = & $lib -Get -Name 'PAIR_CODE' 2>$null
                } catch { $PairCode = $null }
            }
        }
        if (-not $PairCode) {
            $sec = Read-Host 'Enter the 6-digit pairing code shown on the device'
            $PairCode = $sec
        }
        Write-Host "Pairing $HostAddress`:$PairPort ..." -ForegroundColor Cyan
        $out = (Invoke-Adb @('pair', "${HostAddress}:${PairPort}", $PairCode)) -join "`n"
        Write-Host $out
        if ($out -notmatch 'Successfully paired') {
            Write-Host 'Pairing failed. The code expires in ~2 minutes; retry with a fresh one.' -ForegroundColor Red
            exit 1
        }
        Write-Host "`nNow connect on the OTHER port shown on the same screen (not $PairPort)." -ForegroundColor Yellow
        Write-Host "  .\device-connect.ps1 -HostAddress $HostAddress -Port <connect-port>" -ForegroundColor DarkGray
    }

    'Emulator' {
        if ($Port -eq 5555) {
            Write-Host 'Note: you specified -Emulator but left the default port 5555.' -ForegroundColor Yellow
            Write-Host 'Emulator ports vary by vendor; see reference/device-connections.md' -ForegroundColor DarkGray
        }
        Write-Host "Connecting to local emulator 127.0.0.1:$Port ..." -ForegroundColor Cyan
        Invoke-Adb @('connect', "127.0.0.1:$Port") | Out-Null
        Write-Host ''
        Show-State -Serial "127.0.0.1:$Port" | Out-Null
    }

    'Connect' {
        $serial = "${HostAddress}:${Port}"
        Write-Host "Connecting to $serial ..." -ForegroundColor Cyan

        $lines = Invoke-AdbWithTimeout @('connect', $serial) -Seconds $TimeoutSeconds
        if ($null -eq $lines) {
            Write-Host "No answer within ${TimeoutSeconds}s." -ForegroundColor Yellow
            Write-Host @'
A silent timeout (as opposed to "connection refused") is the signature of AP
isolation or a firewall DROP rule: the packets are being discarded rather than
rejected. Check, in this order:

  1. Your router is not isolating wireless clients (AP isolation / guest network)
  2. A firewall on this computer allows outbound TCP 5555
  3. The device is awake and on the same subnet
'@ -ForegroundColor Yellow
            exit 1
        }

        $out = ($lines) -join "`n"
        Write-Host $out

        if ($out -match 'cannot connect|refused|timed out|No route') {
            Write-Host @'

Unable to reach the device. Check, in this order:

  1. ADB debugging is ON in the device's developer options
  2. The device is awake (not sleeping)
  3. The address is correct and the device is on the same subnet
  4. Your router is not isolating wireless clients (AP isolation / guest network)
  5. A firewall on this computer allows outbound TCP 5555
'@ -ForegroundColor Yellow
            exit 1
        }

        Write-Host ''
        $ok = Show-State -Serial $serial
        if (-not $ok) { exit 1 }

        Write-Host "`nReady. Use -Serial $serial with the other scripts." -ForegroundColor Green
    }
}
