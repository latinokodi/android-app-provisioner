---
name: optional-debloat
description: Optionally reduce ads, telemetry and bloat on an Android TV or Google TV device by disabling packages (never uninstalling), with mandatory backup, safety exclusions and a guaranteed restore path. Uses the CleanYourTV methodology at https://github.com/Gathin23/cleanyourtv. Use only when the user explicitly asks to debloat, remove ads, or clean up their TV, and always offer the reasons why they might not want to.
---

# Optional: Debloat an Android TV / Google TV

> **This is optional and the user must choose it.** Never run any of this as part
> of a normal provisioning flow. Provisioning installs and configures; this removes
> things. Offer it at the end, separately, and accept "no" the first time.

## What this can and cannot do

| Can | Cannot |
|---|---|
| Disable manufacturer telemetry and ad packages | Free up storage by deleting apps (packages stay on disk) |
| Stop recommendation rows and sponsored content | Fix a TV that is already broken |
| Reduce background services | Work on Samsung Tizen, LG webOS, Roku OS, Vidaa, or most Fire OS builds |
| Be fully reversed | Be done safely without a backup |

**Not applicable to:** Samsung, LG, Roku, and other non-Android smart TVs. Point the
user at `https://cleanyour.tv/not-android` for those — it turns off tracking with
the remote only.

**Fire OS caveat:** many Fire OS firmware builds refuse `pm disable-user` with a
`SecurityException`, refuse `pm uninstall --user 0` with
`DELETE_FAILED_INTERNAL_ERROR`, and report success for `pm hide` while changing
nothing. Check `pm list packages -d` rather than trusting an exit code. If nothing
is disablable, say so plainly — there is nothing to do here.

## Before you ask, understand the risk

Disabling the wrong package can **brick the boot** or **kill the input/HDMI path**.
Documented real-world failures in that project include a set that never booted
again after an over-aggressive list, and a board that lost its Input key and CEC
after a factory-menu package was merely *launched*.

Treat this as a destructive operation.

## Step 1 — Ask, with the real trade-offs

> "Debloating means disabling preinstalled apps. Nothing is uninstalled, and I'll
> write a restore script — but it can go wrong. On some TVs a wrong package means a
> boot loop, and a few boards lose their Input key or HDMI switching. It also does
> not work on Fire OS in most cases.
>
> Do you want to (a) skip it, (b) proceed with a backup and small batches, or
> (c) look at the known-safe list for your exact model first?"

Default recommendation: **skip it** unless the user has a concrete complaint (slow
home screen, ads, a specific app they want gone).

## Step 2 — Mandatory backup

Nothing gets disabled before this exists.

Capture:

```bash
pm list packages                 # everything installed
pm list packages -d              # already disabled
getprop                          # device identity
settings list system
settings list secure
settings list global
```

Write a restore script that re-enables every package you disable:

```bash
pm enable <package>
```

Tell the user where the backup lives. This is not optional.

## Step 3 — Classify before acting

Sort installed packages into buckets and show the user the list **before** changing
anything:

| Bucket | Examples of what to look for | Default |
|---|---|---|
| Manufacturer telemetry / analytics | vendor analytics, crash reporters | disable |
| Manufacturer ad / recommendation | patchwall-style rows, sponsored content providers | disable |
| Duplicate background services | repeated share/cast helpers, "cleaners" | ask |
| Preinstalled apps | vendor apps, demos | ask |
| Streaming apps | Netflix, Prime Video, etc. | **never without asking** |
| Voice assistant / Chromecast / Miracast | — | **never without asking** |
| Firmware update service | — | **never without asking** |

Package names lie. A package called `com.vendor.service` may be the HDMI input
handler. Inspect before disabling:

```bash
dumpsys package <name> | head -60
```

That shows its activities and services without starting it. **Never launch** a
package whose name suggests factory, production, AT or a service menu, even
read-only — on some boards opening one flips a factory flag that disables Play
Services, Netflix and Chromecast permanently.

## Step 4 — Absolute exclusions

Never disable, under any circumstances:

- `android`
- `com.android.systemui`
- `com.android.settings`, `com.android.tv.settings`
- `com.android.phone`
- `com.android.shell`
- `com.android.packageinstaller` / package installer
- `com.android.permissioncontroller`
- ext services / ext shared (both `com.google.android.*` and `android.ext.*` forms)
- `com.google.android.overlay.modules*`
- `com.android.providers.*` (contacts, calendar, user dictionary)
- Google Play Store and Play Services
- TV middleware: `com.cltv.mal`, `com.mediatek.tis`, `com.mediatek.tv.service`,
  `com.mediatek.tv.agent`
- The TV app / tuner / input framework, remote and Bluetooth pairing services, the
  on-screen keyboard
- The stock launcher — **unless** you have already installed a working replacement
  and confirmed Home opens it after a reboot

If a package could plausibly be any of these, leave it.

## Step 5 — Disable in small batches

```bash
pm disable-user --user 0 <package>
```

Rules that matter:

- **One `pm` command per shell invocation.** Chaining them can silently stop after
  the first.
- **Batch size: a few at a time**, then verify, then continue. A batch can take
  something load-bearing with it and you cannot tell which.
- **After the last batch, wait ~15 seconds before rebooting** (or run
  `adb shell sync`). Android flushes package state to disk about ten seconds after
  a change; rebooting immediately boots with the old state.
- Then reboot **once** and compare:
  ```bash
  pm list packages -d
  ```
  Some firmware re-enables packages at every boot from its own list. Note those
  instead of fighting them.

## Step 6 — Verify visually

After each batch, look at the TV:

```bash
# inject a key press, then capture
adb shell input keyevent DPAD_RIGHT
adb shell screencap -p /sdcard/s.png
adb pull /sdcard/s.png
```

Caveats: Live TV, HDMI inputs and Netflix often return **0-byte screenshots** — that
is the TV, not a broken device. Fall back to:

```bash
dumpsys activity activities | grep -i ResumedActivity
```

If screenshots show an app you already left, byte for byte, `screencap` is
returning a stale frame; force-stop that app and capture again.

## Step 7 — Optional: ad-blocking DNS

Offer as a separate extra, not automatically:

```bash
settings put global private_dns_specifier dns.adguard-dns.com
settings put global private_dns_mode hostname
```

Undo:

```bash
settings put global private_dns_mode opportunistic
```

Tell the user two things:

1. **It does not block YouTube ads.** YouTube serves ads from the same domain as
   the video.
2. **If their router already filters DNS** (Pi-hole, AdGuard Home, a VPN with domain
   rules, a fake-IP proxy), Private DNS goes *around* it and those rules stop
   applying. Router-level blocking is the better choice there.

## Step 8 — Restore, and prove it works

Write and test the restore script **before** the session ends:

```bash
pm enable <each package you disabled>
```

Then:

1. Close network ADB: turn off Wireless debugging and Network/ADB debugging on the
   TV.
2. Reboot and confirm port 5555 no longer answers.
3. Tell the user ADB is now closed for security.

Port 5555 is plaintext. On firmware with `ro.adb.secure=0`, any device on the LAN
can get a shell.

## The one-line summary for the user

> "Nothing was uninstalled. Everything can be re-enabled. Here is the restore
> script, and here is where the backup of your original package list is."

Only say that after you have verified the restore script actually runs.

## Upstream

The methodology, per-device notes and safety checks this skill summarises come from
**https://github.com/Gathin23/cleanyourtv**. That repository carries
per-model guidance, a curated safe list, and issue reports for specific boards. When
the user's model is unusual, consult it directly rather than improvising — it has
device-specific exclusions you will not infer.
