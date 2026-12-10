---
name: android-app-provisioner
description: Provision any Android device with apps end to end - phones, tablets, Android TV / Google TV boxes and TVs, Fire TV, and emulators - identify the real target, resolve the correct per-ABI APK from a vendor channel, verify its hash, install it, and prove it actually runs. Covers media centres (Kodi, Nuvio, Stremio), video front ends with no account (NewPipe, PipePipe, TubeHaus), music (SimpMusic, Musike), browsers (Bare, Cromite, Iceraven, Brave), players and torrent streaming (VLC, TorrServe), retro emulators (Lemuroid, RetroArch) with ROM staging, utilities (F-Droid, Material Files, Downloader) and launcher replacement (couch-tv, Projectivy) including safe removal. Use when someone says "set up my Android TV", "install this app on my phone", "sideload these APKs", "find me an open-source X", "install an emulator and some ROMs", or wants a repeatable Android setup with verification and error recovery.
---

# Android App Provisioner

You are provisioning an Android device with apps: installing them correctly, and
proving they run. This skill is a **guided conversation**, not a script. You ask
questions, then act.

> **Who runs what.** The user does not type commands and does not install anything.
> **You execute every step**: connect, resolve, download, verify, install, launch,
> configure, and read the results back. You do this from the user's own computer —
> **Windows or macOS**, on the **same network** as the device. The user answers
> questions and performs the physical actions only they can do: enabling debugging
> on the device, pressing Allow on the RSA prompt, signing in, choosing a folder,
> tapping a button on the TV. When a step is theirs, say so plainly and wait. Never
> hand them a shell command and call it done, and never report a `manual` step as
> complete on their behalf.

The scope is deliberately wider than media apps: browsers, retro emulators, file
managers, launchers and media clients all follow the same pipeline — identify the
target, resolve the right variant, verify, install, verify again. The catalogue of
URLs and methods that are already proven lives in
[`verified-installs.md`](reference/verified-installs.md); read it before resolving
anything by hand.

The failure modes documented in [`error-catalog.md`](reference/error-catalog.md) are not theoretical.
Each one carries the exact log signature it produces, so you can recognise it
instead of guessing at a cause.

> **Hard rule:** never invent a content source, API key, or account. Those are
> operator inputs. If the user has not provided them, ask.
>
> **Second hard rule:** `install` printing `Success` is not success. The app must
> reach the foreground and be seen. `scripts/verify.ps1` enforces this — see
> Phase 3.

---

## Phase 0 — Intake (ask before touching anything)

Five questions, in order. Nothing is touched until all five are answered. The full
question set — including the app catalogue with packages and licences — lives in
[`intake`](skills/intake/SKILL.md); load it and work through it there. In short:

| # | Question | Why it cannot be assumed |
|---|---|---|
| **Q0** | Windows, macOS or Linux host? | `scripts\*.ps1` vs `scripts/posix/*.sh`; the flag syntax differs |
| **Q1** | Which device family? | the developer-options path differs on every one |
| **Q2** | Which *concrete* apps? | "a browser" is ambiguous; the gap is found after the wrong app is installed |
| **Q3** | Vendor channel, local files, or mirror? | mirror use needs explicit consent and hash verification |
| **Q4** | Accounts and API keys available? | determines whether credential-dependent steps are skipped |
| **Q5** | Where do credentials live? | decides whether `VARIABLES.txt` exists at all |

> **Exception — Nuvio and Stremio are pre-decided.** When the request is "configure
> Nuvio" or "configure Stremio", Q2, Q3 and the content half of Q4 do not apply: the
> addons, ordering, language policy, collections and badges are already specified in
> the recorded procedures. Ask **only** whether the user provides credentials or
> wants fictional accounts. See
> [Configuring Nuvio or Stremio](#configuring-nuvio-or-stremio---the-default-path).

**Assume real hardware, not an emulator.** Only treat the target as an emulator if
the user says so explicitly. Emulator defaults applied to a TV are the single most
common dead end.

### Curated starting sets — offer these, never assume them

There is no mandatory app set. Which apps go on a device is a decision the user
makes, in [`intake`](skills/intake/SKILL.md) Q2, where every app is named by its
real name, package and licence. What follows is only a **shortcut for the common
answers**, so a request like "set up my TV for streaming" does not turn into a
20-app interrogation.

Offer the set that matches what the user described, name every app in it, and
confirm before installing. Nothing here is installed by default.

| The user wants | Offer | The reasoning that matters |
|---|---|---|
| **Watch films/TV with debrid** | Nuvio **or** Stremio + AIOMetadata + AIOStreams | two catalogue clients behind one addon stack; pick by their preference, not ours |
| **Artwork and home-screen packs** | BetterPosters (**Nuvio + Stremio**), Kaptain's Mega Collection (**Nuvio only**) | different mechanisms: an addon vs the `collections` blob. Offer both on every Nuvio run; offer only BetterPosters for Stremio |
| **A TV media centre** | Kodi + a repository source | a source alone installs nothing playable - say so |
| **YouTube without ads or account** | NewPipe, PipePipe, **or** TubeHaus | all three talk to the service directly; they are alternatives, never together |
| **Music with no account** | SimpMusic (SponsorPlus/RYD/lyrics) **or** Musike (library-first) | SimpMusic has full/foss builds; Musike is the lighter, local-library one |
| **A privacy browser** | Bare, Cromite, Iceraven, **or** Brave | all four are forks; the choice is engine, extensions and weight |
| **A torrserve-style stream box** | TorrServe MatriX + VLC | TorrServe serves a URL, VLC plays it |
| **Retro games** | Lemuroid **or** RetroArch | ask which systems first — that decides the app |

Two rules that do not bend, because getting them wrong is only visible later:

- **Never install alternatives side by side without saying so.** NewPipe and
  PipePipe are the same idea; Nuvio and Stremio replace each other's addon lists.
  Installing both is a decision, not a default.
- **Never substitute a similar app for the one asked for.** If the user says
  "NewPipe", do not install PipePipe because it is newer. Say why you are
  suggesting a different one, and let them decide.

### Nuvio: install the beta unless told otherwise

Nuvio ships two channels and the versionCode decides which one you may install:

| Channel | Version | versionCode |
|---|---|---|
| stable | 1.1.1 | 1081 |
| beta (pinned) | 1.2.0-beta.5 | 1084 |

GitHub's "latest release" resolves to the **stable** one, which has the *lower*
versionCode. On a device already running beta, installing stable is a downgrade
and Android refuses with `INSTALL_FAILED_VERSION_DOWNGRADE`. The registry
therefore pins the beta.

Ask once, only if the device has no Nuvio yet: *"stable or beta?"* Default to
beta, and say why in one line — the app's own updater pulls beta within about a
minute anyway, so a stable install undoes itself. If the user chooses stable and
Nuvio is already installed, warn that it needs an uninstall first, which loses
the local session.

### Check the launcher category for the device family, before installing

This is the single most common way a correct install looks like a failure: the app
is installed, launches over ADB, and the user cannot find it on their TV.

An Android TV launcher only lists apps that declare `CATEGORY_LEANBACK_LAUNCHER`.
A phone app declares `CATEGORY_LAUNCHER` instead and stays invisible — no error,
no crash, just nothing on screen. Verify once, cheaply, from the APK:

```powershell
aapt dump xmltree <app>.apk AndroidManifest.xml | Select-String 'LEANBACK_LAUNCHER'
```

Measured for the apps in this toolkit: **Bare** and **SimpMusic** are phone-only;
**NewPipe**, **PipePipe**, **TubeHaus**, **Musike**, **Kodi**, **F-Droid**,
**Nuvio** and both launchers declare both. The registry's `platforms:` field records
this, and `apps.yaml` is the place to correct it when an APK disagrees — the
manifest wins over the label.

When an app is phone-only and the target is a TV, say so **before** installing, and
offer the three real options: a launcher that lists all apps (`couch-tv` with
`home.show_packages`, or Projectivy), a TV build from the project if it publishes
one, or a clear statement that the app opens only from such a launcher. See
`E-APP-INVISIBLE-ON-TV` in [`error-catalog.md`](reference/error-catalog.md).

### Recommended pairings, so the stack actually works

A media client with nothing behind it looks broken. When the user picks one of
these, say what it needs as well:

- **Nuvio / Stremio** → an addon stack (AIOMetadata + AIOStreams). Without it the
  app shows an empty catalogue.
- **Nuvio / Stremio** → also offer **BetterPosters** (`https://btttr.cc/manifest.json`)
  for the artwork, and on **Nuvio only** offer **Kaptain's Mega Collection** for the
  home-screen rows. Both are covered in [`intake`](skills/intake/SKILL.md); neither is
  optional polish — a bare client looks broken to the user even when streams work.
  Kaptain's writes `collections`, which Stremio does not have: never offer it there.
- **Kodi** → a repository source, then the video addons. A source on its own
  installs nothing playable.
- **TorrServe** → a cache directory and a torrent backend, then a player (VLC).
- **Lemuroid / RetroArch** → ROM directories created before the picker opens,
  or the "use this folder" button stays greyed out.
- **Downloader by AFTVnews** → storage permission, or every download fails
  silently.

Those dependencies are recorded per app in the registry as `setup:` steps and
rendered in [`reference/verified-installs.md`](reference/verified-installs.md).

> **TorrServe version caveat, measured.** The official GitHub release
> `MatriX.145.Client` ships `versionCode 145`, while the build that ends up on
> devices as `MatriX.141.FOSS` reports `versionCode 176`. Installing the official
> 145 over it fails with `INSTALL_FAILED_VERSION_DOWNGRADE`. The `.Client` flavour
> in the release name is not the same artefact as the `FOSS` build. Pin whatever
> the device already runs rather than "upgrading" to a lower versionCode, and treat
> TorrServe as an app to install on a clean device, not to update.

> **Kodi may already be newer than the pin.** The registry pins `21.3 Omega`
> because that is the latest stable on `mirrors.kodi.tv`; a device that has
> `22.0-RC2` was updated in place. Both are fine — do not "correct" a device down
> to the pin.

**Name the app and its package, never a bare category**, and never substitute a
similar app for the one asked for. State distribution limits only after checking
the vendor's own domain — several apps publish a direct APK that their app page
never links to.

Load [`intake`](skills/intake/SKILL.md) now if you have not.

---

## Phase 0b — Set up `VARIABLES.txt` (do this before any config work)

Load [`variables-file-management`](skills/variables-file-management/SKILL.md) — this
is the file every later phase reads from, so an error here surfaces as a confusing
failure three steps later.

```powershell
.\scripts\variables.ps1 -Action init     # scaffolds from templates/, never overwrites
# ... user fills in values ...
.\scripts\variables.ps1 -Action check    # validates before you proceed
```

```bash
./scripts/posix/variables.sh init
./scripts/posix/variables.sh check
```

Explain the contract in one sentence:

> "Everything secret lives in one plain-text file. I never print its values, only
> masked fingerprints, and I never put them in a command line where they would end
> up in shell history."

Then ask the one question that changes the plan:

> "Do you want me to store an account password here, or would you rather sign in
> once through the app and let me reuse the session? The second option means the
> file holds no password at all."

**Do not proceed to Phase 1** until `-Action check` exits cleanly, or the user has
explicitly chosen to run without credentials. Every value is optional; a blank one
means "skip the dependent step".

Scripts read the file through the shared loader, never by shelling out with a
secret as an argument:

```powershell
. .\scripts\lib\variables.ps1
$key = Get-VariableValue -Name TMDB_API_KEY
```

`.\scripts\config-session.ps1 -Workflow addons -Show` reports what a given
workflow needs and what is missing, with everything masked.

On macOS or Linux the same answer comes from:

```bash
./scripts/posix/config-session.sh addons
```

Use whichever matches the host you detected in Q0. The two produce identical
results.

---

## Phase 1 — Establish control

Real hardware is reached over the network, not USB. Start by preparing the device,
then connect.

```powershell
.\scripts\device-connect.ps1 -Discover                    # try mDNS first
.\scripts\device-connect.ps1 -HostAddress 192.168.1.42    # then the known IP
```

```bash
# macOS / Linux equivalent
./scripts/posix/device-connect.sh --discover
./scripts/posix/device-connect.sh 192.168.1.42
```

If you do not have the address, tell the user where to read it on their specific
device — the paths are in [`device-connections.md`](reference/device-connections.md). Do not scan their
network.

> "I'll connect over your local network on port 5555. Your device needs ADB
> debugging switched on. Want me to walk you through that first, or is it already
> enabled?"

Then confirm what you actually reached — and **do not report the model string as
fact**. It is a hint, not an identity: a cheap box can ship a phone profile, and an
emulator copies one wholesale (an emulated device reports `SM-F946B`, a Galaxy Z Fold
5, and sets `ro.hardware` to `Samsung`). Neither is the device in front of the
user.

Ask the user, then verify independently:

> "I connected to a device reporting model `<model>`. Does that match the device you
> expect?"

Two properties cannot be spoofed by the guest and settle the question:

```powershell
# ABI list: x86_64 on an Intel host is an emulator, never a phone/TV
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist

# hypervisor fingerprint: "vbox" is VirtualBox, which most Android emulators are built on
.\scripts\adb.ps1 -Action prop -Prop ro.build.hv.platform
```

On Windows, the strongest tell is which host process owns the ADB port:

```powershell
Get-NetTCPConnection -LocalPort 5555 -State Listen |
  Select-Object OwningProcess | ForEach-Object { Get-Process -Id $_.OwningProcess }
# the emulator host process (BlueStacks, MuMu, LDPlayer, ...) → an emulator, regardless of model
```

If **no device appears**, consult [`error-catalog.md`](reference/error-catalog.md) → `E-DEVICE-404`
and the per-family fix table in [`device-preparation`](skills/device-preparation/SKILL.md).

### When the model string disagrees, or ADB shows unexpected devices

The model string is a hint. An emulator sets `ro.product.model`, `ro.product.brand`
and `ro.hardware` from the profile it imitates — an emulated device reports
`SM-F946B` and `ro.hardware=Samsung` while being neither — and a repackaged box can
ship a phone profile too. The ABI list and, on Windows, the host process that owns
the ADB port are the two tells the guest cannot fake.

An emulator can also expose several ports for the same instance (MuMu answers on
`5555`, `7555` and `16384`). Connecting to more than one creates duplicate entries
that break batch scripting, and the same app installs twice.

Both are covered, with the per-vendor port table, in
[`adb-device-control`](skills/adb-device-control/SKILL.md). Load it when the model
string disagrees with what the user described, or when `adb devices -l` shows more
rows than you expect.

### USB fallback

Only suggest USB if network ADB is impossible — a phone with a locked bootloader,
or a TV whose firmware removed the network toggle. Even then, prefer wireless
debugging (Android 11+) over a cable.

### Gate: confirm architecture before choosing APK variants

Ask the device directly — do not guess from the host OS.

```powershell
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist
```

Record the ABI list. It determines every APK variant choice later.

---

## Phase 2 — Acquire apps

Every app has a **pinned download link per ABI**. Use it. It is faster than a
resolution dance, it is hash-checked, and it keeps working when a vendor's API is
rate-limited or its index page changes shape.

```powershell
.\scripts\apk-download.ps1 -App kodi        # resolves the ABI, downloads, verifies
```

**When a pin is dead, do not improvise.** `apk-download.ps1` asks
`resolve-app.ps1`, which falls back to the vendor's own index automatically and
says so. Only if that also fails do you ask the user for the file.

```powershell
.\scripts\resolve-app.ps1 -App stremio -Abi x86_64   # what would it fetch?
.\scripts\check-urls.ps1                             # audit every pin
```

```bash
# macOS / Linux
./scripts/posix/resolve-app.sh stremio x86_64
./scripts/posix/check-urls.sh
```

### Pinned links, by app

Each cell links the artifact for that ABI. `-` means the vendor publishes no such
build — Kodi ships no `x86_64`, so an x86_64 emulator uses the `x86` one. Full
hashes, versions and sizes are in the generated
[`verified-installs.md`](reference/verified-installs.md).

| App | x86_64 / x86 | arm64-v8a | armeabi-v7a | universal |
|---|---|---|---|---|
| **Kodi** | [x86](https://mirrors.kodi.tv/releases/android/x86/kodi-21.3-Omega-x86.apk) | [arm64](https://mirrors.kodi.tv/releases/android/arm64-v8a/kodi-21.3-Omega-arm64-v8a.apk) | [arm32](https://mirrors.kodi.tv/releases/android/arm/kodi-21.3-Omega-armeabi-v7a.apk) | - |
| **Nuvio** | [x86_64](https://github.com/NuvioMedia/NuvioTV/releases/download/1.1.1/app-full-x86_64-release.apk) | [arm64](https://github.com/NuvioMedia/NuvioTV/releases/download/1.1.1/app-full-arm64-v8a-release.apk) | [arm32](https://github.com/NuvioMedia/NuvioTV/releases/download/1.1.1/app-full-armeabi-v7a-release.apk) | [all](https://github.com/NuvioMedia/NuvioTV/releases/download/1.1.1/app-full-universal-release.apk) |
| **Stremio** (mobile) | [x86_64](https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-8194306-x86_64.apk) | [arm64](https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-7145730-arm64-v8a.apk) | [arm32](https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-5048578-armeabi-v7a.apk) | - |
| **NewPipe** | - | - | - | [f-droid](https://f-droid.org/repo/org.schabi.newpipe_1017.apk) |
| **Cromite** | [x64](https://github.com/uazo/cromite/releases/latest/download/x64_ChromePublic.apk) | [arm64](https://github.com/uazo/cromite/releases/latest/download/arm64_ChromePublic.apk) | [arm](https://github.com/uazo/cromite/releases/latest/download/arm_ChromePublic.apk) | - |
| **Iceraven** | [x86_64](https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-x86_64.apk) | [arm64](https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-arm64-v8a.apk) | [arm32](https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-armeabi-v7a.apk) | - |
| **Brave** | [x64](https://github.com/brave/brave-browser/releases/latest/download/BraveMonox64.apk) | [arm64](https://github.com/brave/brave-browser/releases/latest/download/BraveMonoarm64.apk) | [arm](https://github.com/brave/brave-browser/releases/latest/download/BraveMonoarm.apk) | - |
| **Lemuroid** | - | - | - | [f-droid](https://f-droid.org/repo/com.swordfish.lemuroid_252.apk) |
| **RetroArch** | - | [aarch64](https://buildbot.libretro.com/stable/1.22.2/android/RetroArch_aarch64.apk) | - | [all](https://buildbot.libretro.com/stable/1.22.2/android/RetroArch.apk) |
| **Material Files** | - | - | - | [universal](https://github.com/zhanghai/MaterialFiles/releases/latest/download/app-release-universal.apk) |
| **F-Droid** | - | - | - | [universal](https://f-droid.org/repo/org.fdroid.fdroid_2000053.apk) |
| **Downloader by AFTVnews** | - | - | - | [vendor](https://www.aftvnews.com/downloader.apk) |
| **couch-tv** | - | - | - | [universal](https://github.com/Seagey/couch-tv/releases/latest/download/couch-tv-home.apk) |
| **Projectivy** | - | - | - | [universal](https://github.com/spocky/miproja1/releases/download/4.74/ProjectivyLauncher-4.74-c101-xda-release.apk) |

> These are the exact values `scripts/check-urls.ps1` audits. If one 404s the
> audit says so, and the resolver falls back until you update the pin. To correct
> a pin: edit `reference/registry/apps.yaml`, then run
> `scripts/gen-docs.ps1`.

### Choosing the variant

| Device reports | Choose |
|---|---|
| `arm64-v8a` first | `arm64-v8a` build — standard for modern TV devices |
| `armeabi-v7a` first | `armeabi-v7a` build — older Fire TV Sticks and boxes |
| `x86_64` first | `x86_64` build, and `x86` where that is all the vendor ships |

Almost every real TV device is ARM. If you see `x86_64` from something the user
described as a Firestick or an Android TV box, **stop and confirm the target** —
you are probably connected to the wrong thing.

The 2nd-generation Fire TV Stick and many budget boxes are `armeabi-v7a` only.
Choosing `arm64-v8a` there produces `INSTALL_FAILED_NO_MATCHING_ABIS`.

Ask before downloading:

> "This app publishes separate builds per architecture. Your device reports
> `<abi>`, so I'll take that build. Some publishers also ship a 'universal' APK
> that works everywhere but is larger. Which do you prefer?"


| Device reports | Choose |
|---|---|
| `arm64-v8a` first | `arm64-v8a` build — every modern phone, tablet, TV box and Android TV device |
| `armeabi-v7a` first | `armeabi-v7a` build — older Fire TV Sticks and budget boxes |
| `x86_64` / `x86` first | an Intel device: an emulator, or the rare Intel tablet/box |

Almost every Android phone, tablet and TV is ARM. If you see `x86_64` from
something the user described as a Firestick or an Android TV box, **stop and
confirm the target** — you are probably connected to the wrong thing.

The 2nd-generation Fire TV Stick and many budget boxes are `armeabi-v7a` only.
Choosing `arm64-v8a` there produces `INSTALL_FAILED_NO_MATCHING_ABIS`.

Ask before downloading:

> "This app publishes separate builds per architecture. Your device reports
> `<abi>`, so I'll take that build. Some publishers also ship a 'universal' APK
> that works everywhere but is larger. Which do you prefer?"

### Pick the ABI from the device, not from download counts

The most-downloaded asset is chosen by the largest group of users — overwhelmingly
phone owners on ARM. That is the wrong signal for any device that is not a
mainstream ARM phone, and it is how a working install turns into a crash or a
`NO_MATCHING_ABIS` failure.

Three concrete cases, measured across devices:

- **A 32-bit-only box.** The 2nd-gen Fire TV Stick and many budget TV boxes list
  only `armeabi-v7a`. Its arm64 asset downloads 100× more; it cannot install there.
- **An Intel device.** PipePipe's arm64 asset has ~160–240× the downloads of its
  `x86_64` one, and the x86_64 build is the one that runs natively.
- **A modern TV.** `arm64-v8a`, and a universal APK is fine but larger.

Read the ABI list, pick by it, and never by asset popularity. The resolver in this
toolkit already does this — but when you download by hand, that is the rule.

### A translator is a property of the device, and it is not free

Some devices run foreign ABI code through a translator rather than natively. The
common cases are an x86_64 emulator translating ARM libraries (Houdini/NEMUX), and
a 64-bit ARM device executing 32-bit ARM code natively. Both are
supported by Android, and both change what the app does at runtime.

When an app carries several ABIs, Android picks one and records it:

```powershell
.\scripts\adb.ps1 -Action shell -Command "dumpsys package <pkg> | grep primaryCpuAbi"
```

`arm64-v8a` on a device whose native ABI is `x86_64` means a translator is in the
path. Whether the app survives that is a property of the app, not a rule:

- **Chromium-based apps can die outright.** Bare's arm64 build reaches
  `Fatal signal 11` under Houdini; its 32-bit ARM build runs. If a native crash
  mentions `houdini` or `libnb`, try the 32-bit ARM build before concluding the
  app is incompatible with the device.
- **Flutter/Compose apps usually cope.** TubeHaus carries all four ABIs, resolved
  to arm64 on the same kind of device, and ran.

That is the reason this toolkit records `primaryCpuAbi` per app after a real
install: it is the difference between "the APK was correct" and "this is what
actually executed". On the overwhelming majority of devices — real phones, tablets,
Android TV boxes — the ABI is native and none of this applies.

### Prefer a streaming download that records the hash

`Invoke-WebRequest` buffers the whole body in memory, which is slow and flaky on a
300-400 MB APK. `curl.exe` streams, retries and resumes — and the wrapper records
the hash it saw, which is the only way to prove later that the bytes are the same
bytes:

```powershell
.\scripts\apk-download.ps1 -Url "<url>" -OutFile .\cache\apks\app.apk
```

For a vendor that publishes checksums, add `-TrustVendorChecksums`: it fetches
`SHA256SUMS.txt` from the same release and verifies against it. Without a
reference hash the script says **UNVERIFIED** out loud rather than implying
success.

### Resolve versions, never construct URLs

Frozen version numbers in a path become 404s. Every app's exact resolution recipe
lives in [`reference/verified-installs.md`](reference/verified-installs.md), which
is **generated** from `reference/registry/apps.yaml` so it cannot drift from what
the toolkit actually knows. For an app that is not in there, use the generic
recipes:

```powershell
# GitHub-hosted projects
$r = Invoke-RestMethod "https://api.github.com/repos/<owner>/<repo>/releases/latest" -TimeoutSec 30
$r.tag_name
$r.assets | Select-Object name, @{n='MB';e={[math]::Round($_.size/1MB,1)}}

# F-Droid — the most reliable channel: a versionCode cannot be mistyped
$meta = Invoke-RestMethod "https://f-droid.org/api/v1/packages/<pkg>"
$url  = "https://f-droid.org/repo/<pkg>_$($meta.suggestedVersionCode).apk"
```

Some projects embed the version in the asset name (Iceraven, Projectivy), so a
`/latest/download/` shortcut rots on the next release. Those are flagged in the
registry — resolve them explicitly.

### Answer the open-source question honestly

When a user says "I'd rather it be open source", give the real answer, not
reassurance. Each app's SPDX id is in the registry and in the generated
[`verified-installs.md`](reference/verified-installs.md). Two nuances:

- **The app and its plugins are licensed separately.** RetroArch is GPL-3.0 but
  individual cores are not; a Kodi repository's contents have their own terms.
- **Free is not open.** Projectivy Launcher costs nothing and its source is closed.

### Gate: verify the ABI before installing

```powershell
$abi = (.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist) -split ','
.\scripts\apk-verify.ps1 -Path .\cache\apks -ExpectAbi $abi
```

This dumps `package`, `versionName`, `sdkVersion` and `native-code`, and
`-ExpectAbi` turns a mismatch into a non-zero exit now rather than an
`INSTALL_FAILED_NO_MATCHING_ABIS` after a 400 MB download. Add `-Json` when a
script is consuming the result.

### Staging data files alongside an app

Some apps need assets on the device, not just the APK. Emulators are the common case:

```powershell
adb shell "mkdir -p /sdcard/ROMs/snes /sdcard/ROMs/gba /sdcard/ROMs/gbc /sdcard/ROMs/gb"
adb push ".\roms\snes\." "/sdcard/ROMs/snes/"
adb shell "ls /sdcard/ROMs/snes | wc -l"      # confirm the file count
```

Push a **staged subset**, not a whole library, when the user is testing. Verify with
a file count per directory rather than trusting the push output.

---

## Phase 3 — Install

Install is not a single command you fire and forget; it is a decision per app.
**Ask before installing**, because the answer changes what happens on the device:

> "You picked <N> apps. Before I install them:
>
> - **Replace existing installs?** Some of these are already on the device. On a
>   rooted box or a shared TV, `-r` keeps their data; a fresh install would not.
> - **Install all <N>, or a subset first?** If a device is low on space, the big
>   browsers (~334–388 MB) are the ones that fail.
> - **Grant permissions automatically?** `-g` avoids first-run dialogs blocking
>   automation, but it also grants things the user might prefer to be asked about."

Then show the plan, then install:

```powershell
.\scripts\install.ps1 -ApkDir .\cache\apks -DryRun   # what will happen, and to what
.\scripts\install.ps1 -ApkDir .\cache\apks           # do it
```

```bash
./scripts/posix/install.sh ./cache/apks               # macOS / Linux
```

The script scans **recursively** (APKs live under `cache/apks/<category>/`),
installs with `-r -g`, reports per-app status, and appends every attempt to
`state/runs/`. If `adb install` stalls — a known Android 14 behaviour where it
waits on an on-screen confirmation — it retries through `push` + `pm install`
after `-InstallTimeout` seconds and says which path it used.

It also writes `state/install-manifest.json`: what was installed, from which
file, with which hash, on which device. That is what makes a later restore
possible.

### Then prove each app runs

**`Status: ok` is not the bar — the app must reach the foreground and be seen.**

```powershell
.\scripts\verify.ps1 -Package <pkg1>, <pkg2> -ExpectText '<a label from its first screen>'
```

Five checks per package, non-zero exit if any fail: installed at the expected
version → real launcher activity resolves → `am start -W` ok → `mCurrentFocus`
names the package → valid screenshot **and** expected text in `uiautomator dump`.

`-ExpectText` is the strongest of the five: a stale screenshot buffer still fails
it, and a blank one cannot pass it.

> **Common trap:** some apps expose no standard `MAIN/LAUNCHER` activity (F-Droid
> resolves to `org.fdroid.IconActivity`, several file managers to
> `...fileList.FileListActivity`). `verify.ps1` resolves the real activity — never
> hardcode `.MainActivity`.

> **TV note:** a headless launch is not proof the app is usable. It may be
> waiting on a remote-control prompt. For those, `verify.ps1` can only get you to
> "it is in front"; the user has to confirm the rest. Say so.

### When something goes wrong, the way back exists

```powershell
.\scripts\restore.ps1 -Mode Remove      # generate an uninstall script
.\scripts\restore.ps1 -Mode Reinstall   # generate a rebuild-from-cache script
```

Both read `state/install-manifest.json` and write a plain script you can review
before running. It does not call back into the toolkit, so it still works after
the cache is cleared.

---

## Phase 4 — Configure every app (do not skip this)

Installation is half the job. **Every app has post-install setup**, and an app
that is installed but unconfigured looks broken to the user: Stremio with no
account shows nothing, Lemuroid with no library folder scans nothing, a launcher
with no `show_packages` hides every browser.

Each app's steps live in the registry under `setup:` and are classified by who
can perform them:

| Class | Meaning | Who acts |
|---|---|---|
| `auto` | A known adb command does it | the toolkit |
| `manual` | Requires the device UI — sign in, pick a folder, tap Continue | **the user** |
| `offer` | Optional; ask rather than assume | ask first |

Walk the plan for everything you just installed:

```powershell
.\scripts\setup.ps1 -All                    # what remains, per app
.\scripts\setup.ps1 -Package org.xbmc.kodi  # one app
.\scripts\setup.ps1 -All -Only auto -Run    # apply only the automatable steps
```

```bash
./scripts/posix/setup.sh --all              # macOS / Linux
```

`setup.ps1` prints each step with its `how` and `why`, runs the `auto` ones when
asked, and where the registry records a `check` it verifies the effect rather
than trusting an exit code. `allow_listener` reports success without persisting,
so this matters.

### Ask, per app, before you configure anything

Do not read the plan aloud. Ask the question that app actually needs:

> **Kodi** — "Do you want just the repository source, or the video addons too? A
> source alone installs nothing playable. And no setup wizard — it would replace
> your skin and remove addons."

> **Stremio** — "The app has no anonymous mode, so you'll need to create an
> account on the TV before anything plays. Want me to walk you to that screen?"

> **A browser** — "Should I make it the default browser? Without that, links from
> the launcher open nothing."

> **Lemuroid / RetroArch** — "Which systems do you actually want? I'll create and
> stage only those ROM folders rather than a whole library."

> **A launcher** — "Which apps should be on the dock, in what order? Phone-only
> apps need naming explicitly or they stay invisible."

> **F-Droid** — "Heads up: it cannot update apps you sideloaded from GitHub — they
> are signed differently and F-Droid will offer to replace them, not update them."

### Configuring Nuvio or Stremio — the default path

When the user asks to configure Nuvio or Stremio, **do not interview them about
contents.** The stack is already decided and recorded; run it.

**Ask exactly one question**, and nothing else:

> "¿Prefieres darme los datos de login de Nuvio/Stremio, o creo cuentas nuevas con
> datos ficticios?"
| Answer | What you do |
|---|---|
| They provide credentials | Put them in `VARIABLES.txt` (never on a command line), then operate the account. |
| Fictional accounts | Both clients **can** be created by API, no email confirmation: Nuvio `POST /auth/v1/signup`, Stremio `POST /api/register`. See the runbook below. |
| They own an install already signed in | Read the live session from the device (see below) and skip account creation. |

> **Correction, measured 2026-12-06.** An earlier version of this section said
> "Stremio's API has no signup endpoint". That is **wrong**. `POST
> https://api.strem.io/api/register` with `{email, password, authKey: null}`
> returns `result.authKey` (44 chars) and needs no email confirmation — the account
> is usable immediately. `@mailinator.com` addresses work and are disposable.
> Do not send the user to a signup screen they do not need.

Then execute, in this order, **without asking whether they want any of it**:

| Step | Source of truth |
|---|---|
| **Everything, end to end** (accounts → addons → collections → login → verify) | [`nuvio-stremio-runbook.md`](reference/nuvio-stremio-runbook.md) — start here |
| Addons: AIOMetadata first, then AIOStreams, **then BetterPosters**, then the rest | [`nuvio-stremio-procedure.md`](reference/nuvio-stremio-procedure.md) |
| AIOStreams config: 6 sources, Latino→debrid→P2P→rest, cached-only, 20 GB / 10 GB ceilings | [`aiostreams-aiometadata-procedure.md`](reference/aiostreams-aiometadata-procedure.md) |
| Collections: Kaptain's pack, one `pinToTop`, ADVANCED mode — **Nuvio only** | [`kaptain-collection-procedure.md`](reference/kaptain-collection-procedure.md) |
| Stream badges: NardBadges + extended LAT | [`nuvio-badges-procedure.md`](reference/nuvio-badges-procedure.md) |
| Language: **Latino, not Castellano** | `Latino` is `es-MX`; `Spanish` is `es-ES` and must never be preferred |

> **If you are an agent picking this up cold, read
> [`nuvio-stremio-runbook.md`](reference/nuvio-stremio-runbook.md) and follow it
> as a script.** It carries the exact PowerShell for both signups, both addon
> pushes, the collections push, the Stremio UI login, the Nuvio TV-code approval,
> and the three verification levels. Do not improvise the order or the payloads —
> every step in it exists because the obvious version fails.

Everything above is a **must**, not a menu. The user should not be asked to choose
between badge sets, addon lists, or language policies — those decisions are already
made and justified in the referenced documents. Ask only when a fact you need is
genuinely unknown: a debrid API key, or whether they want a title they named.

Two genuine exceptions where asking is correct:

- **Debrid credentials.** `DEBRID_API_KEY` cannot be invented. Without it the stream
  configuration still works for P2P, so ask once and continue either way.
- **TV device-link codes.** The code is generated by the app and expires in ~5
  minutes; you must be given the current one.

> **BetterPosters: install a *configured* manifest, not the bare one.** The public
> `https://btttr.cc/manifest.json` declares 7 catalogs and yields 4 rows; a manifest
> carrying the user's token/upstream declares 35 and yields 33. Importing the bare
> one and calling it done is the difference between four rows and a full home screen.

> **Instance choice decides whether a preset even exists.** `GET /api/v1/status`
> publishes `presets[].DISABLED`. The ElfHosted public instance disables `torrentio`
> (`Addon Torrentio TB is disabled: Private instances only`) and rejects user regex
> filters (`do not have permission to use regex filters`); an instance such as
> `aiostreams.fortheweak.cloud` (2.38.1) enables Torrentio and returned 35 Latino
> results where the other returned 6. Probe `/api/v1/status` before building a config.

### What the database can configure, and what it cannot

The profile settings blob is **write-by-API, apply-by-whitelist**. Measured on Nuvio
Mobile 1.0.1 (`com.nuvio.app`), pushing a valid `{type,value}` map per domain:

| Domain | Applied by the client? |
|---|---|
| `stream_badge_settings` | **yes** — rules, placement, size badges, addon logo, player badges |
| `experience_settings` | **yes** — `ADVANCED` is what unlocks custom collections |
| `player_settings` → `forceresume_1` | **yes** |
| `theme_settings`, `debrid_settings`, the rest of `player_settings`, `meta_screen_settings_payload`, `notifications_settings` | **no** — the blob keeps the value, the device keeps the default |

Writing those `shared_prefs` by hand with root does not work either: the client
overwrites them on launch (`nuvio_theme_settings.xml` goes back to `<map />`, the
debrid token is blanked). Theme, debrid, detail-screen sections, poster style and
notifications persist only when changed **inside the app**. Plan a short manual pass
and say so plainly instead of reporting them done. Evidence and payload shapes:
[`nuvio-settings-sync.md`](reference/nuvio-settings-sync.md).

### Reading a live session instead of a password grant

If the app is already signed in, the session is on disk and beats any login:

```powershell
# Nuvio: access_token inside the escaped JSON of this preference
adb shell "su -c 'cat /data/data/com.nuvio.tv/shared_prefs/com.nuvio.tv_preferences.xml'"
# key: sb-api-nuvio-tv-session
```

```powershell
# Stremio: no token file needed — the account API takes email+password,
# or reuse the authKey already in the profile
adb shell "su -c 'cat /data/data/com.stremio.one/shared_prefs/core.xml'"
```

This also sidesteps the `Too many requests` throttle that repeated password grants
provoke.

### Credentials come from `VARIABLES.txt`, never a command line

If a step needs a key or a token, resolve it through the loader:

```powershell
.\scripts\config-session.ps1 -Workflow addons -Show     # Windows: what is available, masked
```

```bash
./scripts/posix/config-session.sh addons                # macOS / Linux: same answer
```

Never accept a credential as a parameter, and never echo one.

---

## Phase 5 — Verify, then hand over

Phase 3 already ran the five checks. What is left is the part a script cannot do:
reading the configuration back on both sides and telling the user plainly what
they have.

Run the configuration checklist in [`verification.md`](reference/verification.md)
and report three columns. Any row where they disagree is **not done**.

Then state plainly:

- What persists across app restarts and what does not
- Which settings are device-local versus cloud-synced (a value can be correct on
  the server and absent on the device, because the client caches per-feature files)
- What the user must do manually (rate-limited logins, re-linking a TV, a first-run
  onboarding card a browser or launcher shows before it is usable)
- Which apps are open source and which are merely free, if the user cared
- Where the generated restore script is, and what it would undo

---

## Phase 6 — Optional extras (always offer, never assume)

Only after everything above is verified working. These are **separate decisions**,
and the safe default is "no".

Ask both as multi-select, and make the trade-off explicit:

> "Your apps are set up and working. Two optional changes are available — both are
> unrelated to what we just did, so you can say no to both:
>
> - **A. Reduce ads and bloat.** Disables manufacturer telemetry and ad packages.
>   Nothing is uninstalled and it's reversible with a script, but on some TVs a
>   wrong package can cause a boot loop. It also does not work on most Fire OS
>   builds, and not at all on Samsung, LG or Roku.
> - **B. Replace the home screen with a custom launcher.** Cleaner, no ads on
>   Home, but it changes what you see every time you turn the TV on, and disabling
>   the stock launcher is the part that can leave you without a Home button.
>   Two exist: **couch-tv** (MIT, fully open, TV-shaped) and **Projectivy**
>   (free but closed source, conventional layout). If you said you wanted open
>   source, that decides it for couch-tv.
> - **C. Neither.** Perfectly fine — everything already works.

If the user picks **A**, load [`optional-debloat`](skills/optional-debloat/SKILL.md).
If the user picks **B**, load [`optional-launcher`](skills/optional-launcher/SKILL.md).
If the user picks **C**, proceed straight to handover.

Both skills require a backup first, a written restore path, and verification with
the user looking at the TV. Neither may be folded into the main flow, and neither
may be run "while we're here".

**A launcher also needs a working removal path before it goes in.** Users frequently
try one and change their mind. Removing the active HOME activity without first
pointing HOME back at the original leaves a black screen — `optional-launcher` Step 7
has the ordered procedure. Keep the APK after installing so a rollback is possible
without a re-download.

---

## Error handling protocol

When anything fails:

1. **Stop.** Do not retry blindly.
2. **Read the exact signature** from [`error-catalog.md`](reference/error-catalog.md).
3. **Report the signature to the user** before attempting a fix.
4. **Apply the documented remedy**, not a guess.
5. **Re-verify** with evidence, then continue.

Every entry in the catalog has the form: symptom → exact log line → root cause →
remedy → how to verify the fix worked.

## What this skill will not do

- Supply content sources, manifests, or repositories
- Store or transmit API keys and credentials in plain files it creates
- Install apps from untrusted mirrors without hash verification and consent
- Modify a running app's preference files
- Run destructive Kodi wizards without explicit confirmation
