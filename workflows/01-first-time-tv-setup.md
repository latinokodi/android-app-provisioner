# Workflow 01 — First-Time Setup on a TV Device

**Goal:** take a brand-new Fire TV / Android TV / Google TV / TV box from
"unboxed" to "apps installed and configured".

**Audience:** a user who has never used ADB.

**Time:** 20–40 minutes, most of it spent at the TV with a remote.

---

## Prerequisites

- The TV device and this computer on the **same network**
- The remote control in hand
- `VARIABLES.txt` filled in if any app needs credentials

---

## Step 1 — Prepare the device (user does this, you guide)

Ask which device family, then give only that family's path. Do not dump all of
them on the user.

> "Which device is it? Fire TV, Google TV, Android TV, a box, or a smart TV?"

Then walk through [`device-preparation`](../skills/device-preparation/SKILL.md) for their family.

**Checkpoint:** the user reports the ADB toggle is ON and reads back the IP
address from the screen.

---

## Step 2 — Connect

```powershell
.\scripts\device-connect.ps1 -Discover
```

If nothing advertises (normal on FireOS):

```powershell
.\scripts\device-connect.ps1 -HostAddress <ip-from-user>
```

**Checkpoint:** state is `device`, and the user confirms the RSA prompt on the TV.

If the state is `unauthorized`, stop and have them press Allow — do not continue.

---

## Step 3 — Confirm the target

```powershell
.\scripts\adb.ps1 -Action prop -Prop ro.product.model
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist
```

Ask: *"The device reports model X and architecture Y. Does that match your TV?"*

**Why this matters:** almost every TV is ARM. If you see `x86_64` from something the
user called a TV, you may not be on it — confirm before downloading. And if the ABI
list has 32-bit only (`armeabi-v7a`), an arm64 APK will fail with
`INSTALL_FAILED_NO_MATCHING_ABIS`.

---

## Step 4 — Decide what to install

Ask, then offer by category. **Name the real app and package — never a bare
category.** A category label ("a download helper") hides which app is meant until
the wrong one is already installed.

Offer the category the user described, listing every option in it, and let them
choose. Do not work from a fixed list: [`reference/app-index.md`](../reference/app-index.md)
is generated from the registry and is always current.

| The user wants | Candidates (name each, let them pick) |
|---|---|
| A media centre | **Kodi** `org.xbmc.kodi` |
| Streaming with debrid | **Nuvio** `com.nuvio.tv`, **Stremio** `com.stremio.one` |
| Video without an account | **NewPipe** `org.schabi.newpipe`, **PipePipe** `InfinityLoop1309.NewPipeEnhanced`, **TubeHaus** `io.github.biolend83.tubehaus` |
| Music | **SimpMusic** `com.maxrave.simpmusic`, **Musike** `app.musike.android` |
| A browser | **Bare** `org.barebrowser`, **Cromite** `org.cromite.cromite`, **Iceraven** `io.github.forkmaintainers.iceraven`, **Brave** `com.brave.browser` |
| Torrent streaming | **TorrServe MatriX** `ru.yourok.torrserve` + **VLC** `org.videolan.vlc` |
| Utilities | **Material Files** `me.zhanghai.android.files`, **F-Droid** `org.fdroid.fdroid`, **Downloader** `com.esaba.downloader` |
| Retro games | **Lemuroid** `com.swordfish.lemuroid`, **RetroArch** `com.retroarch` |

**Before promising any of them on a TV, check the launcher category.** An app that
declares only `CATEGORY_LAUNCHER` will not appear in an Android TV launcher, no
matter how well it runs. Measured: **Bare** and **SimpMusic** are phone-only.
Read it from the APK, once:

```powershell
aapt dump xmltree <app>.apk AndroidManifest.xml | Select-String 'LEANBACK_LAUNCHER'
```

If it is phone-only and the target is a TV, say so now and offer the three real
options: a launcher that lists all apps (`couch-tv`, Projectivy), a TV build from
the project if one exists, or an explicit "you open this one over ADB or from such
a launcher". See `E-APP-INVISIBLE-ON-TV` in [`error-catalog.md`](../reference/error-catalog.md).

If the user names an app you did not list, resolve **that** app's official source —
do not swap in a similar one. Check the vendor's own domain before assuming an app has
no standalone APK: Downloader by AFTVnews documents only Play Store and the Amazon
Appstore, yet serves a valid APK at `https://www.aftvnews.com/downloader.apk`.

Most TV devices have no Play Store access for sideloaded apps, which is exactly why
ADB is being used. Probe before planning around a store:

```powershell
.\scripts\adb.ps1 -Action shell -Command "pm list packages com.android.vending"
```

See [`reference/apk-sources.md`](../reference/apk-sources.md) for verified URLs.

---

## Step 5 — Acquire

For each app, resolve the vendor's real URL, then ask which channel:

> "There's a stable release and a newer beta. Stable is what I'd pick. Which?"

Pick the ABI variant matching step 3.

```powershell
.\scripts\apk-verify.ps1 -Path .\apks
```

**Checkpoint:** every APK shows the expected package, version, and an ABI your
device supports.

---

## Step 6 — Install

```powershell
.\scripts\install.ps1 -ApkDir .\apks
```

Then verify launch:

```powershell
.\scripts\verify.ps1 -Package <pkg1>, <pkg2> -ExpectText <label>
```

**Checkpoint:** every app reports started, no crash. Ask the user to confirm the
app icon appears in their launcher — on some TV launchers a sideloaded app does not
appear until a reboot.

---

## Step 7 — Configure

Load the relevant sub-skill:

- Cloud client → [`cloud-client-config`](../skills/cloud-client-config/SKILL.md)
- Kodi → [`kodi-provisioning`](../skills/kodi-provisioning/SKILL.md)

**Checkpoint per app:** verified on the device, not just on the server.

---

## Step 8 — Harden

Advise the user:

> "ADB debugging is still on. On a shared network that means anyone who can reach
> the device can get a shell. I'd turn it off now that we're done — you can always
> re-enable it."

Then:

- Turn ADB debugging off on the device
- Keep the APKs until the user confirms everything works
- Tell them where any backups are

---

## Failure fast-paths

| Where it breaks | Go to |
|---|---|
| Device not found | `error-catalog.md` → E-DEVICE-404 |
| Connection refused | E-DEVICE-REFUSED (ADB toggle got reset) |
| Unauthorized | E-DEVICE-UNAUTHORIZED (prompt on TV) |
| Wrong install error | E-INSTALL-* |
| App won't start | E-APP-NO-LAUNCHER / E-APP-CRASH |
| Config not taking effect | E-SETTINGS-REVERTED / E-PREFS-LIVE-WRITE |
