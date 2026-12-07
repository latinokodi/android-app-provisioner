---
name: adb-device-control
description: Establish and maintain ADB control over an Android device or emulator — install a minimal ADB, detect the device, identify emulator ports, resolve unauthorized/offline states, and choose APK variants by ABI. Use when a device is not appearing, ADB is not installed, or you need to confirm what hardware you are actually talking to before installing anything.
---

# ADB Device Control

## Install a minimal ADB

The official download is the whole `platform-tools` bundle: adb, fastboot,
sqlite3, mke2fs, hprof-conv, and more. If you only need ADB, keep four files.

```powershell
.\scripts\adb.ps1 -Action setup
```

This fetches
`https://dl.google.com/android/repository/platform-tools-latest-windows.zip`,
extracts it to a staging dir, copies only `adb.exe`, `AdbWinApi.dll`,
`AdbWinUsbApi.dll`, and the licence/version files, then deletes the bundle.

Result: roughly 9–10 MB instead of ~30 MB, and no fastboot to accidentally invoke.

> ADB still writes its key material to `%USERPROFILE%\.android`. That is outside
> the toolkit folder by design; it is the canonical location and moving it breaks
> other tools.

## Detect

```powershell
.\scripts\adb.ps1 -Action detect
```

Reading the output:

| State | Meaning | Next step |
|---|---|---|
| `device` | Ready | proceed |
| `unauthorized` | RSA prompt pending | accept on the device |
| `offline` | Server holds a stale handle | `adb kill-server`, re-detect |
| *(nothing)* | Not running, asleep, or ADB off | see [`device-connections.md`](../../reference/device-connections.md) |

## Find a missing device

Real TV hardware is found by **address**, not by port guessing. Ask the user to read
the IP from the device's own network screen; the paths per family are in
[`device-connections.md`](../../reference/device-connections.md).

If you must enumerate listeners — for example to confirm an emulator is running on
this machine — do it on the host, and only when the user has said they are on an
emulator:

```powershell
Get-NetTCPConnection -State Listen |
  Where-Object { $_.LocalAddress -in '127.0.0.1','0.0.0.0' } |
  Select-Object LocalPort, OwningProcess | Sort-Object LocalPort

Get-Process -Id <pid> | Select-Object ProcessName, Path
```

Then connect on port 5555:

```powershell
.\scripts\device-connect.ps1 -HostAddress <ip>
```

## Identify the device before you trust it

TV boxes and emulators routinely report model strings that do not match what the
user described. The model is cosmetic; the ABI and SDK level determine whether an
APK will run.

```powershell
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist
.\scripts\adb.ps1 -Action prop -Prop ro.build.version.sdk
.\scripts\adb.ps1 -Action prop -Prop ro.build.version.release
```

**Real TV hardware is ARM.** If a device the user called a Firestick or an Android
TV box reports `x86_64`, stop — you are on the wrong target.

Ask: *does the ABI list include the architecture of every APK I plan to install?*

### Two properties the guest cannot spoof

An emulator sets `ro.product.model`, `ro.product.brand`, `ro.product.manufacturer`
and `ro.hardware` from the profile it is imitating. A MuMu instance can report
`SM-F946B` (a Galaxy Z Fold 5) and `ro.hardware=Samsung` while being neither.

```powershell
# ABI list: x86_64 on an Intel host is an emulator, never a phone or a TV
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist

# hypervisor fingerprint: "vbox" is VirtualBox, the base of the MuMu/MEmu lineage
.\scripts\adb.ps1 -Action prop -Prop ro.build.hv.platform
```

On Windows the strongest tell is which host process owns the ADB port:

```powershell
Get-NetTCPConnection -LocalPort 5555 -State Listen |
  Select-Object OwningProcess | ForEach-Object { Get-Process -Id $_.OwningProcess }
# MuMuVMMHeadless.exe / HD-Player.exe / NemuPlayer.exe → an emulator, whatever the model says
```

`ro.hardware` reporting `Samsung` proves nothing. The ABI list and the owning host
process are the tells that cannot be faked by the guest.

See `E-EMU-SPOOFED-MODEL` in [`error-catalog.md`](../../reference/error-catalog.md).

### Emulator port collisions

Emulators expose several ports for the same instance. Connecting to more than one
creates duplicate entries that break batch scripting — the same app installs twice,
or a script targets the wrong serial.

| Emulator | Ports commonly answering |
|---|---|
| MuMu Player | `5555`, `7555`, `16384` |
| NoxPlayer | `62001`, `62025`, `62026` |
| LDPlayer | `5555`, `5557` |
| MEmu | varies per install |
| BlueStacks 5 | `5555` |
| Android Studio AVD | `5555` |
| Waydroid | `5555` |

Check `adb devices -l` and compare `transport_id` before assuming you have two
targets. Keep exactly one connection per instance and pin it with `-s <serial>` in
every later command. See `E-EMU-DUPLICATE-SERIALS`.

## Root detection

Some configuration work needs root; most does not. Check rather than assume:

```powershell
.\scripts\adb.ps1 -Action shell -Command "su -c id"
```

`uid=0(root)` means root is available. An empty result or a permission error means
it is not — design around it, do not try to escalate.

## Choosing APK variants

Given a device ABI list, pick the first entry and match:

- Device reports `x86_64, arm64-v8a, ...` → prefer an `x86_64` build
- Device reports `arm64-v8a, ...` → prefer `arm64-v8a`
- Publisher offers only `universal` → use it, accept the larger size

Always confirm the chosen file with `scripts/apk-verify.ps1` before installing.

## Multiple devices

Every command then needs `-Serial`. Never rely on ordering.

## Guardrails

- Do not run `adb root` on production hardware; it may void the boot state.
- Do not write to `/data/data` unless the app is force-stopped.
- Do not trust `screencap` on emulators as proof of rendering.
