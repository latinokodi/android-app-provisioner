---
name: apk-acquisition
description: Find, download, verify, and install Android APKs from official vendor channels, with correct per-architecture variant selection and pre-install verification. Use when downloading apps for sideloading, choosing between universal and arch-specific builds, verifying a download before installing, or installing a batch of APKs and needing per-app result reporting.
---

# APK Acquisition and Installation

## Source hierarchy

Prefer, in order:

1. **The vendor's own release channel** — their site, GitHub Releases, F-Droid.
   Decompiled from the publisher, hash verifiable, no third party.
2. **The user's own local files** — fully controlled, no network trust needed.
3. **A reputable mirror** — only with hash verification and explicit consent.

Never silently fall back to option 3. Ask first:

> "This app is only distributed through Google Play, so there is no official
> standalone APK. A mirror can supply it, but you should confirm the download
> yourself. Do you want me to proceed, or will you provide the file?"

**Do not assume the device has an app store.** Many Fire TV builds have the Amazon
Appstore rather than Play Store, generic boxes often ship with none, and a fresh
emulator has Play Store *installed but not signed in* — so it can install nothing
until an account is added. Probe before planning around it:

```powershell
.\scripts\adb.ps1 -Action shell -Command "pm list packages com.android.vending com.amazon.venezia"
.\scripts\adb.ps1 -Action shell -Command "dumpsys account | findstr com.google"
```

**A vendor may publish an APK its own app page never links to.** Before concluding an
app has no standalone build, check the domain directly. Downloader by AFTVnews
advertises only Play Store and the Amazon Appstore, yet serves a valid APK at
`https://www.aftvnews.com/downloader.apk`.

> **Verified per-app URLs, version-resolution recipes and mirror-safety rules:
> [`reference/apk-sources.md`](../../reference/apk-sources.md).** Consult it before
> resolving any URL by hand — it records which apps have which ABIs, which channels
> have conflicting signing keys, and which apps ship no `x86_64` build at all.

## Resolve the vendor's real asset URL

Do not construct release URLs by guessing. Read them from the API:

```powershell
# GitHub-hosted projects
$r = Invoke-RestMethod "https://api.github.com/repos/<owner>/<repo>/releases?per_page=5" `
       -Headers @{ 'User-Agent'='provisioner' }
$r | Select-Object tag_name, prerelease, published_at,
     @{n='apk';e={($_.assets | Where-Object name -like '*.apk' | ForEach-Object {
        "$($_.name) ($([math]::Round($_.size/1MB,1))MB)" }) -join ', '}}
```

Then ask which channel:

> "There is a stable release and two newer betas. Stable is what most people want.
> Do you want the latest stable, or the newest beta?"

Default to **stable** unless the user asks otherwise, and say so explicitly.

## Choosing the variant

Devices report an ABI list. Match the first entry.

```powershell
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist
```

| Device list starts with | Choose |
|---|---|
| `x86_64` | `x86_64` build |
| `arm64-v8a` | `arm64-v8a` build |
| `armeabi-v7a` | `armeabi-v7a` build |

If the publisher only offers `universal`, take it — it is larger but correct.

**Emulator reality check:** most emulators on Intel/AMD hosts report `x86_64`
while advertising ARM compatibility. Always use the x86_64 build there; the ARM
translation layer is not what you want for a media app.

## Verify before installing

```powershell
.\scripts\apk-verify.ps1 -Path .\cache\apks
```

Confirm three things:

| Field | Why it matters |
|---|---|
| `Package` | Confirms you got the app you think you got |
| `Version` | Confirms the release matches the one you chose |
| `ABIs` | If native code is present and your device ABI is absent, install will fail |

The script also emits a SHA-256 per file. Record it — it is how you prove you
installed the same bytes twice.

## Install

```powershell
.\scripts\install.ps1 -ApkDir .\cache\apks
```

Flags used and why:

| Flag | Effect | Why |
|---|---|---|
| `-r` | replace existing | re-installing over a prior attempt |
| `-g` | grant runtime permissions | avoids first-run permission dialogs blocking automation |

The batch continues past individual failures. That is deliberate: one bad APK
should not leave the rest uninstalled.

## Interpreting failures

| Error | Meaning | Fix |
|---|---|---|
| `INSTALL_FAILED_NO_MATCHING_ABIS` | wrong architecture | re-download the right variant |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | older build over newer | install newer, or uninstall first |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | different signing key | uninstall (wipes data) then install |
| `INSTALL_FAILED_INSUFFICIENT_STORAGE` | device full | free space, or move the APK staging dir |

Full detail in [`error-catalog.md`](../../reference/error-catalog.md).

## After installing

Never report success on install alone:

```powershell
.\scripts\launch-verify.ps1 -Package <pkg1>, <pkg2>
```

This resolves each app's actual launcher activity, starts it, and checks the crash
buffer. Three outcomes matter:

1. **Component not found** — the app has no standard `MAIN/LAUNCHER` filter. The
   script handles this via `cmd package resolve-activity`; hardcoding
   `.MainActivity` would have failed here.
2. **`Status: ok`** — started.
3. **Crash buffer entry** — started then died. Capture the first exception.

## Retaining the artifacts

Keep the APKs until verification passes. A deleted download plus a failed install
means re-fetching, possibly from a source that has since changed. Store them next
to the toolkit under `cache/apks/`, and add that directory to your `.gitignore` so
downloaded binaries never end up in version control.

## Checklist

- [ ] Source is the vendor's official channel, or the user consented to a mirror
- [ ] Variant matches the device's first ABI
- [ ] `apk-verify.ps1` shows the expected package, version and ABI
- [ ] SHA-256 recorded
- [ ] `install.ps1` reports Success for every intended app
- [ ] `launch-verify.ps1` reports started and no crash
