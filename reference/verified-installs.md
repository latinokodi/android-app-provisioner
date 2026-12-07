<!-- GENERATED FILE - DO NOT EDIT.
     Source of truth: registry/apps.yaml
     Regenerate with : .\scripts\gen-docs.ps1
     Verify with     : .\scripts\gen-docs.ps1 -Check -->

# Verified Installs — URL and method per app

Every entry records **the exact resolution recipe**, **the variant naming**, and
**the non-obvious thing that costs time**. A hash is present only where a real
artifact was fetched and hashed; `not recorded` means the version was confirmed
from release metadata but no bytes were kept to hash.

How a download is chosen, in order:

1. **The pinned URL for the device ABI** — below, per app. Fast and hash-checked.
2. **The vendor's own index**, if that pin is dead. `resolve-app.ps1` does this
   automatically; you do not have to notice the failure.
3. **Ask the user for the APK**, if the vendor is also unreachable.

```powershell
.\scripts\apk-download.ps1 -App kodi            # resolve, download, verify hash
.\scripts\resolve-app.ps1 -App kodi -Abi x86_64,x86   # what would it fetch?
.\scripts\check-urls.ps1                        # audit every pin
```

A hash is present only where a real artifact was fetched and hashed. `not
recorded` means the version was confirmed but no bytes were kept — the download
is still usable, but confirm identity with `apk-verify.ps1` afterwards.

## Quick index

| App | Package | Licence | Channel | Verified version |
|---|---|---|---|---|
| **VLC** | `org.videolan.vlc` | GPL-2.0 | f-droid | 3.7.2 |
| **TorrServe MatriX** | `ru.yourok.torrserve` | open-source | github | MatriX.145.Client |
| **Kodi** | `org.xbmc.kodi` | GPL-2.0 | vendor | 21.3 |
| **Nuvio** | `com.nuvio.tv` | source-available | github | 1.2.0-beta.5 |
| **Stremio** | `com.stremio.one` | mixed | vendor | 2.3.2 |
| **NewPipe** | `org.schabi.newpipe` | GPL-3.0 | f-droid | 0.29.3 |
| **PipePipe** | `InfinityLoop1309.NewPipeEnhanced` | GPL-3.0 | github | 5.6.2 |
| **TubeHaus** | `io.github.biolend83.tubehaus` | AGPL-3.0 | github | 2.6.0 |
| **Musike** | `app.musike.android` | MIT | github | 1.6.0 |
| **SimpMusic** | `com.maxrave.simpmusic` | GPL-3.0 | github | 2.7.0 |
| **Bare** | `org.barebrowser` | BSD-3-Clause | github | 2.0.10 |
| **Cromite** | `org.cromite.cromite` | GPL-3.0 | github | 153.0.8010.37 |
| **Iceraven** | `io.github.forkmaintainers.iceraven` | MPL-2.0 | github | 2.53.1 |
| **Brave** | `com.brave.browser` | MPL-2.0 | github | 1.100.59 |
| **Lemuroid** | `com.swordfish.lemuroid` | GPL-3.0 | f-droid | 1.17.0 |
| **RetroArch** | `com.retroarch` | GPL-3.0 | vendor | 1.22.2 |
| **Material Files** | `me.zhanghai.android.files` | Apache-2.0 | github | 1.7.5 |
| **F-Droid** | `org.fdroid.fdroid` | GPL-3.0 | f-droid | 2.0.3 |
| **LibreTorrent** | `org.proninyaroslav.libretorrent` | GPL-3.0 | github | 4.1.1 |
| **Downloader by AFTVnews** | `com.esaba.downloader` | proprietary | vendor | 2.0.4-ForGoogleAndroidDevices |
| **couch-tv** | `app.couchtv.launcher` | MIT | github | 0.13.12 |
| **Projectivy Launcher** | `com.spocky.projengmenu` | proprietary | github | 4.74 |

## Identity at a glance

What to launch, and what to fetch. A blank activity means the APK does not
declare a plain `MAIN/LAUNCHER` activity — resolve it on the device with
`cmd package resolve-activity --brief <pkg>` rather than assuming `.MainActivity`.

| App | Package | Platforms | Activity | Primary URL |
|---|---|---|---|---|
| **VLC** | `org.videolan.vlc` | tv, phone | _resolve on device_ | <https://f-droid.org/repo/org.videolan.vlc_13070208.apk> |
| **TorrServe MatriX** | `ru.yourok.torrserve` | tv, phone | _resolve on device_ | <https://github.com/YouROK/TorrServe/releases/download/MatriX.145.Client/TorrServe_MatriX.145.Client.apk> |
| **Kodi** | `org.xbmc.kodi` | tv, phone | _resolve on device_ | <https://mirrors.kodi.tv/releases/android/x86/kodi-21.3-Omega-x86.apk> |
| **Nuvio** | `com.nuvio.tv` | tv, phone | `com.nuvio.tv.launcher.AppIconDefault` | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.2.0-beta.5/app-full-x86_64-release.apk> |
| **Stremio** | `com.stremio.one` | tv, phone | _resolve on device_ | <https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-8194306-x86_64.apk> |
| **NewPipe** | `org.schabi.newpipe` | phone, tv | _resolve on device_ | <https://f-droid.org/repo/org.schabi.newpipe_1017.apk> |
| **PipePipe** | `InfinityLoop1309.NewPipeEnhanced` | phone, tv | `org.schabi.newpipe.MainActivity` | <https://github.com/InfinityLoop1308/PipePipe/releases/download/v5.6.2/PipePipe_5.6.2-x86_64-release.apk> |
| **TubeHaus** | `io.github.biolend83.tubehaus` | tv, phone | `app.tubehaus.android.MainActivity` | <https://github.com/biolend83/tubehaus/releases/download/app-v2.6.0/TubeHaus-2.6.0.apk> |
| **Musike** | `app.musike.android` | phone, tv | `app.musike.android.MainActivity` | <https://github.com/Ernani1234/musike/releases/download/v1.6.0/Musike-Setup-1.6.0-Android.apk> |
| **SimpMusic** | `com.maxrave.simpmusic` | phone | `com.maxrave.simpmusic.AppIconLiquidGlass` | <https://github.com/maxrave-dev/SimpMusic/releases/download/v2.7.0/SimpMusic-full-x86_64-release.apk> |
| **Bare** | `org.barebrowser` | phone | `com.google.android.apps.chrome.Main` | <https://github.com/BareBrowser/bare-browser/releases/download/v2.0.10/Bare-2.0.10-arm64-v8a.apk> |
| **Cromite** | `org.cromite.cromite` | phone, tv | _resolve on device_ | <https://github.com/uazo/cromite/releases/latest/download/x64_ChromePublic.apk> |
| **Iceraven** | `io.github.forkmaintainers.iceraven` | phone, tv | _resolve on device_ | <https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-x86_64.apk> |
| **Brave** | `com.brave.browser` | phone, tv | _resolve on device_ | <https://github.com/brave/brave-browser/releases/latest/download/BraveMonox64.apk> |
| **Lemuroid** | `com.swordfish.lemuroid` | tv, phone | _resolve on device_ | <https://f-droid.org/repo/com.swordfish.lemuroid_252.apk> |
| **RetroArch** | `com.retroarch` | tv, phone | _resolve on device_ | <https://buildbot.libretro.com/stable/1.22.2/android/RetroArch.apk> |
| **Material Files** | `me.zhanghai.android.files` | tv, phone | _resolve on device_ | <https://github.com/zhanghai/MaterialFiles/releases/latest/download/app-release-universal.apk> |
| **F-Droid** | `org.fdroid.fdroid` | tv, phone | _resolve on device_ | <https://f-droid.org/repo/org.fdroid.fdroid_2000053.apk> |
| **LibreTorrent** | `org.proninyaroslav.libretorrent` | tv, phone | _resolve on device_ | <https://github.com/proninyaroslav/libretorrent/releases/download/4.1.1/LibreTorrent-4.1.1-x86_64.apk> |
| **Downloader by AFTVnews** | `com.esaba.downloader` | tv, phone | _resolve on device_ | <https://www.aftvnews.com/downloader.apk> |
| **couch-tv** | `app.couchtv.launcher` | tv | _resolve on device_ | <https://github.com/Seagey/couch-tv/releases/latest/download/couch-tv-home.apk> |
| **Projectivy Launcher** | `com.spocky.projengmenu` | tv | _resolve on device_ | <https://github.com/spocky/miproja1/releases/download/4.74/ProjectivyLauncher-4.74-c101-xda-release.apk> |

## Media clients

### VLC — `org.videolan.vlc`

Licence: **GPL-2.0** · Channel: `f-droid` · Platforms: tv, phone

**Resolve the current version:**

```
VLC's GitHub org (videolan/vlc-android) publishes no APK releases, so
F-Droid is the only official channel:
GET https://f-droid.org/api/v1/packages/org.videolan.vlc
then https://f-droid.org/repo/org.videolan.vlc_<suggestedVersionCode>.apk
```

**Why it is the way it is:**

Plays essentially anything, locally or over the network. The F-Droid build is
the one to pin; videolan/vlc-android has no APK releases to resolve against.

Asset naming: `org.videolan.vlc_<versionCode>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 3.7.2 | 49.08 MB | <https://f-droid.org/repo/org.videolan.vlc_13070208.apk> |

SHA-256 of the links above:

- `universal`: `727693D59C4D678C046386812A103209A25423460C9D22E38E12460F12402AB6`

| Field | Value |
|---|---|
| Verified version | `3.7.2` |
| Size | 49.08 MB |
| SHA-256 | `727693D59C4D678C046386812A103209A25423460C9D22E38E12460F12402AB6` |
| Minimum Android | API 17 |
| Published ABIs | x86_64, arm64-v8a, x86, armeabi-v7a |

**What goes wrong:**

- No official GitHub APK releases - do not look for a videolan/vlc-android release asset

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | optional | Offer it as the system player | Settings > Video > Default player, or accept the first-run prompt. |

- **default-player** — Without it, external playback from a file manager or browser opens nothing.

```powershell
.\scripts\setup.ps1 -Package org.videolan.vlc
```

### Kodi — `org.xbmc.kodi`

Licence: **GPL-2.0** · Channel: `vendor` · Platforms: tv, phone

**Resolve the current version:**

```
Browse https://mirrors.kodi.tv/releases/android/<arch>/ and take the
highest kodi-<version>-<codename>-<arch>.apk. There is no JSON API.
Arch directories are arm, arm64-v8a and x86 — x86_64 does NOT exist.
```

**Why it is the way it is:**

No x86_64 build exists. An emulator reporting x86_64 as its first ABI
almost always also lists x86, and the x86 build is the correct one there.
Kodi 22 releases are marked RC in the version string (22.0-RC2) and live in
a different mirror path from the 21.x stable line.

Asset naming: `kodi-<version>-<codename>-<arch>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | — | — | _not published for this ABI_ |
| `x86` | 21.3 | 66.6 MB | <https://mirrors.kodi.tv/releases/android/x86/kodi-21.3-Omega-x86.apk> |
| `arm64-v8a` | 21.3 | 65.01 MB | <https://mirrors.kodi.tv/releases/android/arm64-v8a/kodi-21.3-Omega-arm64-v8a.apk> |
| `armeabi-v7a` | 21.3 | 64.69 MB | <https://mirrors.kodi.tv/releases/android/arm/kodi-21.3-Omega-armeabi-v7a.apk> |

SHA-256 of the links above:

- `x86`: `CF53A43522743F937EC0644991C625DA0796D5705FB2081BD005430927FE7755`
- `arm64-v8a`: `34E7526705A038FA12F70161D0C1CC38F10DEB0FEE305B46FBD46FF015D05B44`
- `armeabi-v7a`: `12D75E895649F68F217E42C2D881A94FD3177D7B9A7937825852AED545520CC8`

| Field | Value |
|---|---|
| Verified version | `21.3` |
| Size | 66.6 MB |
| SHA-256 | `CF53A43522743F937EC0644991C625DA0796D5705FB2081BD005430927FE7755` |
| Minimum Android | API 21 |
| Published ABIs | x86 |

**What goes wrong:**

- org.xbmc.kodi has no x86_64 asset — do not look for one
- userdata lives in /sdcard/Android/data/org.xbmc.kodi/files/.kodi
- sources.xml is rewritten from memory on exit — stop Kodi before writing

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Launch Kodi once so it creates /sdcard/Android/data/org.xbmc.kodi/files/.kodi | Start the app and wait for the home screen, then close it. |
| 2 | optional | Add the repository source | Context menu on the source > Add source, or push userdata/sources.xml with Kodi stopped. |
| 3 | optional | Install the video addons and their dependency chain | Add-ons > Install from repository > <repo> > Video add-ons |
| 4 | toolkit | Snapshot guisettings.xml before any wizard | adb shell "ls /sdcard/Android/data/org.xbmc.kodi/files/.kodi/userdata/guisettings.xml" |

- **create-data-dir** — Writing sources.xml before the tree exists fails silently.
- **add-source** — A source alone installs nothing playable - say so before doing it.
- **install-addons** — Let Kodi resolve the script.module chain rather than pushing files.
- **snapshot-skin** — Wizards rewrite the skin and remove addons it did not install.

```powershell
.\scripts\setup.ps1 -Package org.xbmc.kodi
```

### Nuvio — `com.nuvio.tv`

Licence: **source-available** · Channel: `github` · Platforms: tv, phone

**Resolve the current version:**

```
TWO channels, and the versionCode decides which you may install:

  stable : GET https://api.github.com/repos/NuvioMedia/NuvioTV/releases
           non-prerelease, currently 1.1.1 (versionCode 1081)
  beta   : the newest prerelease, currently 1.2.0-beta.5 (versionCode 1084)

"Latest from GitHub" is ambiguous and the naive answer is wrong. GitHub's
/releases/latest returns the STABLE release, which has the LOWER versionCode.
Installing it over a beta is a downgrade, and Android refuses with
INSTALL_FAILED_VERSION_DOWNGRADE (it failed outright on Android 9).

DEFAULT TO BETA. The toolkit pins the newest prerelease because that is what
is in use and what the app's own updater installs anyway; pinning stable just
creates a downgrade you then have to undo. Use stable only when the user asks
for it explicitly, and only on a device with no Nuvio installed.
```

**Why it is the way it is:**

Supabase-backed: accounts, profiles, addons and settings all live in the
vendor's cloud and are configured through their Server API. See the
cloud-client-config skill before touching any of it.

Ships a separate mobile build under a different package (1.x, phone-only,
no LEANBACK_LAUNCHER). The two are not interchangeable and the TV build is
the one this entry pins.

Asset naming: `app-full-<abi>-release.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 1.2.0-beta.5 | 76.12 MB | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.2.0-beta.5/app-full-x86_64-release.apk> |
| `arm64-v8a` | 1.2.0-beta.5 | 72.86 MB | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.2.0-beta.5/app-full-arm64-v8a-release.apk> |
| `armeabi-v7a` | 1.2.0-beta.5 | 69.85 MB | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.2.0-beta.5/app-full-armeabi-v7a-release.apk> |
| `universal` | 1.2.0-beta.5 | 206.18 MB | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.2.0-beta.5/app-full-universal-release.apk> |
| `stable-x86_64` | 1.1.1 | 54.54 MB | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.1.1/app-full-x86_64-release.apk> |
| `stable-arm64-v8a` | 1.1.1 | 52.93 MB | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.1.1/app-full-arm64-v8a-release.apk> |
| `stable-armeabi-v7a` | 1.1.1 | 51.09 MB | <https://github.com/NuvioMedia/NuvioTV/releases/download/1.1.1/app-full-armeabi-v7a-release.apk> |

SHA-256 of the links above:

- `x86_64`: `B03B98D568CA704D696D24B1BEDCEB14A3DBA5C5549538C6F3DD65730EA93DF8`
- `arm64-v8a`: `D73309E2735A34EDDE3C42D480AB1B9EA30F9D702B92F077EE025BBB57AF612F`
- `armeabi-v7a`: `1679D396BE26A7DFBE636EDFE67965A2B821556DC5351DFB319297284F43D475`
- `universal`: `87A6EE1BE18A78D397C95BDCE666992A3AC2D5573834E138CEAF993C86BE4B16`
- `stable-x86_64`: `8A208CAA5E6E61516EA67C24C1638CBDB045012EF23B366D65F884D10AFDAEB2`
- `stable-arm64-v8a`: `0F3418E39457C48216D9E62CA79B7C5A40501891812E6750F65A997FA3149683`
- `stable-armeabi-v7a`: `66692CDA6435DBC84CE7CA0F7AF645EF2B925AA9EBCC865D13D123A8B11E2222`

| Field | Value |
|---|---|
| Verified version | `1.2.0-beta.5` |
| Size | 76.12 MB |
| SHA-256 | `B03B98D568CA704D696D24B1BEDCEB14A3DBA5C5549538C6F3DD65730EA93DF8` |
| Launch activity | `com.nuvio.tv.launcher.AppIconDefault` |
| Minimum Android | API 24 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- Full-replace endpoints delete anything you omit
- Settings blobs are per-platform and every feature value must be a JSON object
- The client pushes its empty defaults upward on boot if its cache is empty
- GitHub 'latest release' is the STABLE 1.1.1, LOWER versionCode than beta - installing it is a downgrade and fails with INSTALL_FAILED_VERSION_DOWNGRADE
- The app auto-updates itself within ~1 minute of first launch and will undo a deliberate downgrade unless its updater is disabled
- The TV device-link flow is not in the server API docs: nuvio.tv/link + RPC get_device_login_session / approve_device_login_session
- get_device_login_session is permission-denied with only the publishable key - it requires a signed-in session
- signup does not require email confirmation, so an @example.com account works immediately
- custom collections only appear in ADVANCED experience mode (features.experience_settings.mode)
- sync_push_collections replaces the whole blob - an empty array deletes every collection
- every value under settings features must be a JSON object, or the blob is silently ignored
- settings features use DataStore shape: key -> {type,value}, not the nested object the web client posts
- stream badges: max 3 imported URLs, raw URL only, and one badge per groupId wins by array order

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Create the account or sign in | On the device, complete the app's own sign-in screen. |
| 2 | optional | Reconcile profiles to the set the user wants | .\scripts\config-session.ps1 -Workflow auth -Show, then the cloud-client-config skill. |
| 3 | optional | Replace or merge the addon list | Pull, merge, push the complete list via the sync API. |
| 4 | optional | Set language and player preferences | Push the per-platform settings blob (mobile and tv are separate rows). |

- **sign-in** — The API is configured against a session; there is no anonymous mode.
- **profiles** — Profiles are indexed, and pushing a partial list deletes the slots you omit.
- **addons** — sync_push_addons is a full replace - a partial push deletes the rest.
- **settings** — Every feature value must be a JSON object or the app silently keeps defaults.

```powershell
.\scripts\setup.ps1 -Package com.nuvio.tv
```

### Stremio — `com.stremio.one`

Licence: **mixed** · Channel: `vendor` · Platforms: tv, phone

**Resolve the current version:**

```
There is no API and dl.strem.io/android/ is not browsable. Scrape the
vendor's own downloads page for dl.strem.io/android/<channel>/<file>.apk
links, then pick the channel and the ABI from that list.
```

**Why it is the way it is:**

Two builds share the package name com.stremio.one — a mobile build (2.x)
and an Android TV build (1.x). They cannot coexist: installing one replaces
the other. The version numbers are NOT comparable across builds, so never
"upgrade" a TV build because the mobile number looks higher.

Licence is genuinely mixed: stremio-core is MIT, stremio-web is GPL-2.0,
stremio-shell is GPL-3.0, and the Android client itself is closed.

Asset naming: `com.stremio.one-<version>-<versionCode>-<abi>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 2.3.2 | 94.09 MB | <https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-8194306-x86_64.apk> |
| `arm64-v8a` | 2.3.2 | 89.94 MB | <https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-7145730-arm64-v8a.apk> |
| `armeabi-v7a` | 2.3.2 | 86.06 MB | <https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-5048578-armeabi-v7a.apk> |

SHA-256 of the links above:

- `x86_64`: `B874A17EBFC34B9FCDFFF008726BE1D6873C5C7405380AE274A556072A54E1DE`
- `arm64-v8a`: `B5AD3FEF7F47A37C30E578252368A8C16F886186BF4157F095DCD32358E6C91D`
- `armeabi-v7a`: `FB79F0D1398C2422819173E85A1B6D6D68543E1FC9CF24A5FFD724BB63903235`

| Field | Value |
|---|---|
| Verified version | `2.3.2` |
| Size | 94.09 MB |
| SHA-256 | `B874A17EBFC34B9FCDFFF008726BE1D6873C5C7405380AE274A556072A54E1DE` |
| Minimum Android | API 23 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- Two builds, one package name — they replace each other
- No anonymous mode: the app is unusable until an account exists
- Advertises CATEGORY_LAUNCHER, not LEANBACK — a TV launcher may hide it
- screencap can return a stale buffer on emulators; use uiautomator dump instead

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Create or sign in to an account | On the "Freedom to Stream" screen - Sign up, or Log in. |
| 2 | **you** | Enable the addons the user wants | Addons tab > install from the community list. |
| 3 | optional | Choose the internal or external player | Settings > Playback. |

- **account** — There is no anonymous mode; until an account exists the app shows nothing.
- **enable-addons** — A fresh install has no stream sources enabled, so playback appears broken.
- **player** — On some TVs the internal player cannot decode HEVC/10-bit.

```powershell
.\scripts\setup.ps1 -Package com.stremio.one
```

### NewPipe — `org.schabi.newpipe`

Licence: **GPL-3.0** · Channel: `f-droid` · Platforms: phone, tv

**Resolve the current version:**

```
GET https://f-droid.org/api/v1/packages/org.schabi.newpipe
and use https://f-droid.org/repo/org.schabi.newpipe_<suggestedVersionCode>.apk
The GitHub release (TeamNewPipe/NewPipe) carries the same version but a
DIFFERENT signing key, so the two channels are not interchangeable.
```

**Why it is the way it is:**

A front end for the streaming service: no account, no Google services, and
no content of its own — it plays what upstream serves.

The F-Droid pin and the GitHub release are the same version signed with
different keys. Pick a channel before the first install; switching later
needs an uninstall and loses the local database.

Asset naming: `org.schabi.newpipe_<versionCode>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 0.29.3 | 16.19 MB | <https://f-droid.org/repo/org.schabi.newpipe_1017.apk> |

SHA-256 of the links above:

- `universal`: `576228432FD261AB3D34B30EA9D5A23B3D53022E18C98F5B5E2E18B885988F05`

| Field | Value |
|---|---|
| Verified version | `0.29.3` |
| Size | 16.19 MB |
| SHA-256 | `576228432FD261AB3D34B30EA9D5A23B3D53022E18C98F5B5E2E18B885988F05` |
| Minimum Android | API 23 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- F-Droid and GitHub builds cannot update each other — INSTALL_FAILED_UPDATE_INCOMPATIBLE
- The GitHub release ships NewPipe_v<version>.apk and a _apksigner31 variant for Android 11+
- If playback is blank, check the service in Settings, not the APK

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | optional | Import an existing NewPipe subscription export | Settings > Content > Import database (or Import subscriptions) and pick the .json file pushed to /sdcard/Download. |
| 2 | optional | Choose which streaming service is the default | Settings > Content > Default service, then reorder the tabs. |

- **import-subscriptions** — A fresh install starts with an empty feed, which users read as a broken app.
- **pick-service** — NewPipe ships several services; the first tab decides what the app opens on.

```powershell
.\scripts\setup.ps1 -Package org.schabi.newpipe
```

### PipePipe — `InfinityLoop1309.NewPipeEnhanced`

Licence: **GPL-3.0** · Channel: `github` · Platforms: phone, tv

**Resolve the current version:**

```
GET https://api.github.com/repos/InfinityLoop1308/PipePipe/releases?per_page=5
and take the newest non-prerelease. Assets are per ABI with the version in the
name, so /latest/download/ rots:
  PipePipe_<version>-<abi>-release.apk
abi is one of arm64-v8a, armeabi-v7a, x86, x86_64 — x86_64 exists, so an
Intel emulator never needs an ARM translator.
F-Droid also carries it as InfinityLoop1309.NewPipeEnhanced but LAGS behind
GitHub by a release or two; prefer GitHub for a new install.
```

**Why it is the way it is:**

A NewPipe fork with more services and a Compose UI. Same shape as NewPipe:
no account, no Google services, no catalogue of its own — it plays what
upstream serves, so what breaks it is an upstream change, not the APK.

Asset naming: `PipePipe_<version>-<abi>-release.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 5.6.2 | 32.77 MB | <https://github.com/InfinityLoop1308/PipePipe/releases/download/v5.6.2/PipePipe_5.6.2-x86_64-release.apk> |
| `arm64-v8a` | 5.6.2 | 32.25 MB | <https://github.com/InfinityLoop1308/PipePipe/releases/download/v5.6.2/PipePipe_5.6.2-arm64-v8a-release.apk> |
| `armeabi-v7a` | 5.6.2 | 32.0 MB | <https://github.com/InfinityLoop1308/PipePipe/releases/download/v5.6.2/PipePipe_5.6.2-armeabi-v7a-release.apk> |

SHA-256 of the links above:

- `x86_64`: `38FF6B32C461B5831E3E30B656E40A8C8BB853B1801F139011582B12E567E7E2`
- `arm64-v8a`: `FBDD4B82D1DCE74D942CB50A8116FC656CDB0595EBA01E71A3F99473038D2867`
- `armeabi-v7a`: `8683E1688BC21A1A8FD7189B6CFDD11E3713C0614D9355EE25E5111CCC47208C`

| Field | Value |
|---|---|
| Verified version | `5.6.2` |
| Size | 32.77 MB |
| SHA-256 | `38FF6B32C461B5831E3E30B656E40A8C8BB853B1801F139011582B12E567E7E2` |
| Launch activity | `org.schabi.newpipe.MainActivity` |
| Minimum Android | API 24 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- Newest build is on GitHub; F-Droid trails it by a release — a 'no update available' from F-Droid is not current
- Playback blank or empty feed usually means a stale extractor: check for a newer release first
- F-Droid and GitHub builds share a signing key here, unlike NewPipe/Stremio — verified, not assumed
- Four separate APKs; on an Intel emulator install x86_64, not the far more downloaded arm64

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | optional | Choose the default service and reorder the tabs | Settings > Content > Default service. |
| 2 | optional | Import an existing subscription export | Settings > Content > Import database or subscriptions. |
| 3 | optional | Check for a newer release before blaming the app for a blank feed | Compare the installed versionCode against the GitHub release list. |

- **pick-service** — It carries more services than NewPipe; the first tab decides what opens.
- **import-subscriptions** — A fresh install opens on an empty feed that reads as broken.
- **extractor-update** — The extractor tracks YouTube changes; an old build fails silently with empty lists.

```powershell
.\scripts\setup.ps1 -Package InfinityLoop1309.NewPipeEnhanced
```

### TubeHaus — `io.github.biolend83.tubehaus`

Licence: **AGPL-3.0** · Channel: `github` · Platforms: tv, phone

**Resolve the current version:**

```
GET https://api.github.com/repos/biolend83/tubehaus/releases?per_page=6
Releases come in TWO interleaved streams: app-v<version> carries the app
binaries, v<version> carries only Tizen and webOS packages. Take the newest
app-v* release, not the newest tag.
Inside it the Android APK is TubeHaus-<version>.apk. Do NOT take
TubeHaus-release-<version>.apk — that is the self-hosted-server variant,
contributed separately, about half the size.
Asset names embed the version, so /latest/download/ rots.
```

**Why it is the way it is:**

One universal APK with all four ABIs. Because the APK carries arm64, an
emulator can pick the ARM entry and route it through a translator even
though a native x86_64 library is sitting right there. It survived that in
that instance, but a Chromium-based app in the same position does not — see bare.

The project also publishes a self-hosted server (one docker compose); the
apps do not need it and work entirely on-device.

Asset naming: `TubeHaus-<version>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 2.6.0 | 34.75 MB | <https://github.com/biolend83/tubehaus/releases/download/app-v2.6.0/TubeHaus-2.6.0.apk> |

SHA-256 of the links above:

- `universal`: `E6A2A8E88499A84AE01D0E7AF16526A54F429941E1382FA98B1419EA17C69120`

| Field | Value |
|---|---|
| Verified version | `2.6.0` |
| Size | 34.75 MB |
| SHA-256 | `E6A2A8E88499A84AE01D0E7AF16526A54F429941E1382FA98B1419EA17C69120` |
| Launch activity | `app.tubehaus.android.MainActivity` |
| Minimum Android | API 25 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- Two APKs per release: TubeHaus-<ver>.apk is the app, TubeHaus-release-<ver>.apk is the server variant
- Two release streams: app-v* has the APKs, v* has only Tizen/webOS packages
- The subscription-import screen has no skip button — BACK is the only way out
- Not in SHA256SUMS-desktop.txt: that file lists desktop artefacts only, so there is no vendor hash for the APK

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Escape the subscription-import screen | There is no visible skip button — press BACK. The theme picker follows, then Continue. |
| 2 | **you** | Pick interests and press Continue | Tap a few topic chips, then Continuar. |
| 3 | optional | Set the content region and language | The region chip in the top bar (shows US by default). |
| 4 | optional | Leave playback method on Auto | Settings > Playback method. |

- **skip-import** — The first screen only offers "Elegir un archivo"; a user without an export file reads that as a dead end.
- **interests** — The home feed stays on the topic prompt until at least one is chosen.
- **region** — The feed language follows the region, not the interface language.
- **playback-method** — Auto falls through visionOS, Android VR, Kids, SABR and TV; pinning one is only for debugging a refusal.

```powershell
.\scripts\setup.ps1 -Package io.github.biolend83.tubehaus
```

### Musike — `app.musike.android`

Licence: **MIT** · Channel: `github` · Platforms: phone, tv

**Resolve the current version:**

```
GET https://api.github.com/repos/Ernani1234/musike/releases?per_page=5 and
take the newest non-prerelease, then the Android asset:
  Musike-Setup-<version>-Android.apk
The same release also carries Windows, macOS, Linux and iOS builds; only one
asset is the APK. Asset names embed the version.
```

**Why it is the way it is:**

A Capacitor app: the Android build runs the project's own Fastify server code
inside the app and talks to YouTube from the device, so there is no external
server and the stream URL belongs to the device.
No native libraries means it is the safest kind of APK to put on a
translator-based emulator — nothing to mistranslate.

Asset naming: `Musike-Setup-<version>-Android.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.6.0 | 3.58 MB | <https://github.com/Ernani1234/musike/releases/download/v1.6.0/Musike-Setup-1.6.0-Android.apk> |

SHA-256 of the links above:

- `universal`: `3CA2BB77A225400218977C3675416234E489B48CFD6BA74A030BDAE51C03AFC4`

| Field | Value |
|---|---|
| Verified version | `1.6.0` |
| Size | 3.58 MB |
| SHA-256 | `3CA2BB77A225400218977C3675416234E489B48CFD6BA74A030BDAE51C03AFC4` |
| Launch activity | `app.musike.android.MainActivity` |
| Minimum Android | API 24 |
| Published ABIs | none (pure Java) |

**What goes wrong:**

- Downloads as Musike-Setup-<ver>-Android.apk; '-Setup' does not mean desktop-only
- No lib/ directory: 468 entries, all Java and JS — do not look for a per-ABI variant
- Video mode is not implemented on Android (audio only), per upstream's own roadmap
- Updating by installing over the old APK keeps the library; uninstalling loses it

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Run a search to leave the empty home | Tap "Search music" and pick a track. |
| 2 | optional | Check the catalogue language | Settings — the UI language and the content language are separate. |

- **search-first** — The home screen is a search prompt until something has been played; nothing scans a local library.
- **region** — A Spanish interface still returns English results until the catalogue is pointed at a region.

```powershell
.\scripts\setup.ps1 -Package app.musike.android
```

### SimpMusic — `com.maxrave.simpmusic`

Licence: **GPL-3.0** · Channel: `github` · Platforms: phone

**Resolve the current version:**

```
GET https://api.github.com/repos/maxrave-dev/SimpMusic/releases?per_page=5
and take the newest non-prerelease. Each Android release carries TEN APKs:
  SimpMusic-<variant>-<abi>-release.apk
where variant is full | foss, and abi is arm64-v8a | armeabi-v7a | universal | x86_64.
There is also SimpMusic-full-vivo-release.apk — a SEPARATE package (different
app id) for vivo's Origin Island widget; it is not an ABI variant.
Asset names embed the version, so /latest/download/ rots.
```

**Why it is the way it is:**

A YouTube-Music-backed player with SponsorBlock, ReturnYouTubeDislike and
word-by-word lyrics. Compose Multiplatform, so the same project also ships
desktop builds.

The `full` and `foss` split is not cosmetic:

| | full | foss |
|---|---|---|
| crash reports (Sentry) | yes | none |
| Google Cast | yes | no (no Play Services) |
| Last.fm scrobbling | yes | no |
| Discord rich presence | via Discord OAuth | via your own token |

Upstream's advice: if you do not want crash data collected, take foss.

Asset naming: `SimpMusic-<full|foss>-<abi>-release.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 2.7.0 | 30.82 MB | <https://github.com/maxrave-dev/SimpMusic/releases/download/v2.7.0/SimpMusic-full-x86_64-release.apk> |
| `arm64-v8a` | 2.7.0 | 29.42 MB | <https://github.com/maxrave-dev/SimpMusic/releases/download/v2.7.0/SimpMusic-full-arm64-v8a-release.apk> |
| `armeabi-v7a` | 2.7.0 | 29.38 MB | <https://github.com/maxrave-dev/SimpMusic/releases/download/v2.7.0/SimpMusic-full-armeabi-v7a-release.apk> |
| `foss-x86_64` | 2.7.0 | 29.17 MB | <https://github.com/maxrave-dev/SimpMusic/releases/download/v2.7.0/SimpMusic-foss-x86_64-release.apk> |

SHA-256 of the links above:

- `x86_64`: `C67B815C289BA02D18F5DF98E76DFC662AD4658AEA403C5B50F50C85BF4DF0BD`
- `arm64-v8a`: `C6C08B82765EA3AF8D2F9162EAF27933F10C3B58D5CCFEF7566C0081A51ADB44`
- `armeabi-v7a`: `CBB9E84568FEC9D8546CEBCE7DD5D7678EABDDA485F1C1F642E2DD397D2565E7`
- `foss-x86_64`: `5A23CC9173F35966A80884584E87DB807FB07DF5F14C1F2103AACA88A3AAD549`

| Field | Value |
|---|---|
| Verified version | `2.7.0` |
| Size | 30.82 MB |
| SHA-256 | `C67B815C289BA02D18F5DF98E76DFC662AD4658AEA403C5B50F50C85BF4DF0BD` |
| Launch activity | `com.maxrave.simpmusic.AppIconLiquidGlass` |
| Minimum Android | API 26 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- full and foss share the package name — switching means uninstall, and unsynced library is lost
- Ten APK assets per release; SimpMusic-full-vivo-release.apk is a DIFFERENT package for vivo widgets, not an ABI
- The arm64 asset has ~160x the downloads of x86_64; on an Intel emulator take x86_64 (native, verified)
- minSdk 26 — this one does install on Android 8+, unlike Bare
- Playback needs no account, but an empty library is the normal first-run state, not a bug
- The launcher entry is an activity-alias (AppIconLiquidGlass -> MainActivity), and the alias is SELECTABLE because the app offers icon choices; aapt reports no launchable-activity, so resolve it on the device
- PHONE-ONLY launcher category: the alias declares CATEGORY_LAUNCHER with no LEANBACK_LAUNCHER, so an Android TV launcher will not show it (verified from the manifest)

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Let the home feed load, then sign in if the user wants their library | The home screen fills by itself; the account button is top-left. |
| 2 | optional | Decide full vs foss BEFORE the first install | Pick SimpMusic-full-* or SimpMusic-foss-* from the release. |

- **first-run** — No sign-in is required to play, but the library and playlists stay empty until one exists.
- **full-or-foss** — They are the same package name, so changing your mind later needs an uninstall and loses the local library.

```powershell
.\scripts\setup.ps1 -Package com.maxrave.simpmusic
```

## Browsers

### Bare — `org.barebrowser`

Licence: **BSD-3-Clause** · Channel: `github` · Platforms: phone

**Resolve the current version:**

```
GET https://api.github.com/repos/BareBrowser/bare-browser/releases?per_page=5
and take the newest non-prerelease, then the asset for the device ABI:
  Bare-<version>-<abi>.apk          abi is arm64-v8a or armeabi-v7a
  Bare-crashlab-<version>-<abi>.apk  diagnostics build, separate package
There is NO x86 or x86_64 asset. An Intel emulator uses a translator, and
that can crash the app outright — read the notes before choosing an ABI.
Verify against SHA256SUMS.txt in the same release; this project publishes one.
```

**Why it is the way it is:**

De-Googled Chromium with uBlock Origin preinstalled and extension support.
The release description recommends arm64-v8a "for most phones" and that is
correct for phones — but on an Intel emulator it is the build that crashes.

Two ABIs is the whole list. Anything reporting x86/x86_64 in its abilist is
going to translate; expect a ~200 MB download to run 32-bit code.

Asset naming: `Bare-<version>-<abi>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `arm64-v8a` | 2.0.10 | 296.48 MB | <https://github.com/BareBrowser/bare-browser/releases/download/v2.0.10/Bare-2.0.10-arm64-v8a.apk> |
| `armeabi-v7a` | 2.0.10 | 198.8 MB | <https://github.com/BareBrowser/bare-browser/releases/download/v2.0.10/Bare-2.0.10-armeabi-v7a.apk> |

SHA-256 of the links above:

- `arm64-v8a`: `4108FE2788A79933EE21B504C4B3515F8FD7D3302F809384EA4114966F27ED6B`
- `armeabi-v7a`: `C7991209D9270E30CDCC96403A008DD17CD95F35847D63702F292AFE97B53A22`

| Field | Value |
|---|---|
| Verified version | `2.0.10` |
| Size | 198.8 MB |
| SHA-256 | `C7991209D9270E30CDCC96403A008DD17CD95F35847D63702F292AFE97B53A22` |
| Launch activity | `com.google.android.apps.chrome.Main` |
| Minimum Android | API 29 |
| Published ABIs | arm64-v8a, armeabi-v7a |

**What goes wrong:**

- minSdk 29 — will not install on Android 9 (INSTALL_FAILED_OLDER_SDK), the toolkit pin is not the problem
- No x86/x86_64 build exists; Intel emulators translate ARM and the arm64 build SIGSEGVs under Houdini
- on emulators, install the armeabi-v7a build on Intel — arm64 crashes at launch
- A later arm64 auto-update over the 32-bit install will crash it again; uninstall before switching ABI
- CrashLab is a SEPARATE package (org.barebrowser.crashlab) that writes a log to Downloads; useful when diagnosing the translator crash
- It reports itself through SHA256SUMS.txt — verify the APK, unlike most entries here
- "aapt reports NO launchable-activity for this APK
- PHONE-ONLY launcher category: declares CATEGORY_LAUNCHER and nothing else, so an Android TV launcher cannot show it (verified from the manifest) - offer couch-tv/Projectivy or say it opens only over ADB
- aapt reports NO launchable-activity for this APK; the launcher entry is an activity-alias, so resolve it with 'cmd package resolve-activity --brief org.barebrowser' instead of hardcoding .MainActivity

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Tap "Get started" on the welcome card | On the device; "Restore or transfer" is the other button on that screen. |
| 2 | optional | Make Bare the default browser | Settings > Apps > Default apps > Browser app. |
| 3 | optional | Confirm uBlock Origin is enabled | Menu > Extensions — it ships preinstalled and can be disabled or removed. |

- **get-started** — The app sits on the welcome card indefinitely and a headless launch looks fine behind it.
- **default-browser** — Otherwise launcher links open nothing.
- **ublock** — It is the reason to pick this fork; a user who removed it loses the main feature.

```powershell
.\scripts\setup.ps1 -Package org.barebrowser
```

### Cromite — `org.cromite.cromite`

Licence: **GPL-3.0** · Channel: `github` · Platforms: phone, tv

**Resolve the current version:**

```
GET https://api.github.com/repos/uazo/cromite/releases/latest and read
tag_name, or use /releases/latest/download/<abi>_ChromePublic.apk which is
stable because the asset name does not embed the version.
```

**Why it is the way it is:**

Chromium with a built-in adblocker and anti-fingerprinting patches. About
an eighth the download of Brave, so on a storage-constrained device it is the
better pick of the two Chromium forks.

Asset naming: `<abi>_ChromePublic.apk  where abi is arm64, arm or x64`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 153.0.8010.37 | 333.8 MB | <https://github.com/uazo/cromite/releases/latest/download/x64_ChromePublic.apk> |
| `arm64-v8a` | — | 308.81 MB | <https://github.com/uazo/cromite/releases/latest/download/arm64_ChromePublic.apk> |
| `armeabi-v7a` | — | — | <https://github.com/uazo/cromite/releases/latest/download/arm_ChromePublic.apk> |

SHA-256 of the links above:

- `x86_64`: `F63E0C8E97A1796A82D1D2C18AE13115E5A88184E3911B43F903884FE358306A`
- `arm64-v8a`: `9DB12AF1AF021F42B4371E76D0E9FE476A7085BBBBC76BC410A538D028BF6071`
- `armeabi-v7a`: `01CE15AEFE352ED04362F63DEF26E50964DC756E16971C9D9544AE6A513DB231`

| Field | Value |
|---|---|
| Verified version | `153.0.8010.37` |
| Size | 333.8 MB |
| SHA-256 | `F63E0C8E97A1796A82D1D2C18AE13115E5A88184E3911B43F903884FE358306A` |
| Minimum Android | API 29 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86_64 |

**What goes wrong:**

- Asset prefix is x64, not x86_64, but the ABI inside is x86_64
- First run opens its own home screen with DuckDuckGo as default search

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Dismiss the first-run home and confirm the search engine | The app opens its own home with DuckDuckGo selected; close the intro card. |
| 2 | optional | Make Cromite the default browser | Settings > Apps > Default apps > Browser app, or the in-app prompt. |
| 3 | optional | Import or seed bookmarks | Manual, in the browser. |

- **first-run** — Nothing needs configuring, but do not report it "ready" before the user sees it.
- **default-browser** — TV launchers open whatever is default; without this, links open nowhere.
- **bookmarks** — Rarely wanted, but it is the first thing people ask for afterwards.

```powershell
.\scripts\setup.ps1 -Package org.cromite.cromite
```

### Iceraven — `io.github.forkmaintainers.iceraven`

Licence: **MPL-2.0** · Channel: `github` · Platforms: phone, tv

**Resolve the current version:**

```
GET https://api.github.com/repos/fork-maintainers/iceraven-browser/releases/latest
for tag_name, then build .../releases/download/<tag>/iceraven-<tag>-<abi>.apk
```

**Why it is the way it is:**

Firefox fork that keeps full add-on support. The asset name embeds the tag,
so /latest/download/ only works while the tag is current — resolve it.

Asset naming: `iceraven-<tag>-<abi>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 2.53.1 | 133.1 MB | <https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-x86_64.apk> |
| `arm64-v8a` | 2.53.1 | 127.96 MB | <https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-arm64-v8a.apk> |
| `armeabi-v7a` | 2.53.1 | 125.05 MB | <https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-armeabi-v7a.apk> |

SHA-256 of the links above:

- `x86_64`: `9D186B872319494402C7171431047324B3C3E5248255C65FF485AA964B3754E5`
- `arm64-v8a`: `B30AEA0BC56B8BBC052DD3BBC161F9CF63F5773B324F4C19C1B71F770FAACA5A`
- `armeabi-v7a`: `3439ED0E52DD35A94DDC685F3F4BF5EB7A01BAF34404684959B09162DE1F60DF`

| Field | Value |
|---|---|
| Verified version | `2.53.1` |
| Size | 133.1 MB |
| SHA-256 | `9D186B872319494402C7171431047324B3C3E5248255C65FF485AA964B3754E5` |
| Minimum Android | API 26 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86_64 |

**What goes wrong:**

- Asset name embeds the version — a frozen URL rots on the next release
- First launch shows a Welcome card; it does not go straight to browsing

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Tap Continue on the "Welcome to Iceraven" card | On the device - the app does not go straight to browsing. |
| 2 | optional | Install the add-ons the user expects | Menu > Add-ons > Add-ons manager. Full AMO catalogue is available. |
| 3 | optional | Make Iceraven the default browser | Settings > Apps > Default apps > Browser app |

- **welcome-card** — A headless launch reports success while the app is still on this card.
- **addons** — Keeping add-on support is the entire reason to pick Iceraven over Chromium.
- **default-browser** — Otherwise launcher links open nothing.

```powershell
.\scripts\setup.ps1 -Package io.github.forkmaintainers.iceraven
```

### Brave — `com.brave.browser`

Licence: **MPL-2.0** · Channel: `github` · Platforms: phone, tv

**Resolve the current version:**

```
GET https://api.github.com/repos/brave/brave-browser/releases/latest and
filter assets for the BraveMono prefix. The release page is dominated by
desktop artefacts (.dmg, .pkg, .rpm, .deb, Windows symbol zips).
```

**Why it is the way it is:**

Heaviest of the three browsers at ~388 MB. Shields are the differentiator
over Cromite; the size is the cost.

Asset naming: `BraveMono<abi>.apk  where abi is arm, arm64, x86 or x64`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 1.100.59 | 388.4 MB | <https://github.com/brave/brave-browser/releases/latest/download/BraveMonox64.apk> |
| `arm64-v8a` | — | — | <https://github.com/brave/brave-browser/releases/latest/download/BraveMonoarm64.apk> |
| `armeabi-v7a` | — | — | <https://github.com/brave/brave-browser/releases/latest/download/BraveMonoarm.apk> |

SHA-256 of the links above:

- `x86_64`: `E26B7605B90FEDF153DDBB5A72D80FC76817DCC81343AADC8EA26BE38A3F2791`
- `arm64-v8a`: `B807DB3FC36BC6D9C5FDC2B090CFC4DC8AE8E31A058B77134A76AAF6C12B05D1`
- `armeabi-v7a`: `6A9087E40A521E6CA485D8EDEE6672FA5EB2A3A3BE02FFF84F58B62697922CE8`

| Field | Value |
|---|---|
| Verified version | `1.100.59` |
| Size | 388.4 MB |
| SHA-256 | `E26B7605B90FEDF153DDBB5A72D80FC76817DCC81343AADC8EA26BE38A3F2791` |
| Minimum Android | API 29 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- The release page is mostly desktop artefacts — filter for ^BraveMono

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Dismiss the onboarding flow | Walk or skip through the intro screens on the device. |
| 2 | optional | Confirm Shields settings | Settings > Shields. Aggressive blocks some TV logins. |
| 3 | optional | Turn off Rewards and telemetry if the user wants no crypto prompts | Settings > Brave Rewards > off, Settings > Privacy > usage stats off. |

- **first-run** — The intro blocks the address bar until dismissed.
- **shields** — The default is fine for most people; "aggressive" breaks some sign-in pages.
- **rewards-off** — Free is not the same as telemetry-free, and this is the only browser here with it.

```powershell
.\scripts\setup.ps1 -Package com.brave.browser
```

## Emulators

### Lemuroid — `com.swordfish.lemuroid`

Licence: **GPL-3.0** · Channel: `f-droid` · Platforms: tv, phone

**Resolve the current version:**

```
GET https://f-droid.org/api/v1/packages/com.swordfish.lemuroid and use
suggestedVersionCode, then
https://f-droid.org/repo/com.swordfish.lemuroid_<versionCode>.apk
This is the most reliable channel in the toolkit: the versionCode cannot
be mistyped into the wrong release.
```

**Why it is the way it is:**

All-in-one front end with cores bundled (snes9x, mGBA, Gambatte and more),
so there is no separate core download step. Reads loose ROMs and .zip, not
.7z.

Asset naming: `<package>_<versionCode>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.17.0 | 11.42 MB | <https://f-droid.org/repo/com.swordfish.lemuroid_252.apk> |

SHA-256 of the links above:

- `universal`: `F83912A5C276F3616833FCF1B44A8E40C61D5A20F76DB3F4297D6C1F63805C42`

| Field | Value |
|---|---|
| Verified version | `1.17.0` |
| Size | 11.4 MB |
| SHA-256 | not recorded (metadata-only verification) |
| Minimum Android | API 23 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- First launch demands a SAF library folder; the storage root is rejected
- Create a real subdirectory before opening the picker or the button stays grey
- .7z archives are invisible to the library — extract or convert first

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | toolkit | Create the ROM directories before the picker is opened | adb shell "mkdir -p /sdcard/ROMs/snes /sdcard/ROMs/gba /sdcard/ROMs/gbc /sdcard/ROMs/gb" |
| 2 | **you** | Select the /sdcard/ROMs folder in the SAF picker | On the device - first launch opens the picker automatically. |
| 3 | optional | Push a staged subset of ROMs | adb push ".\roms\snes\." "/sdcard/ROMs/snes/" then confirm the file count. |
| 4 | optional | Map a gamepad | In-game > Settings > Input. |

- **rom-dirs** — The SAF picker rejects /sdcard as a library root and greys out "Use this folder".
- **library-folder** — Nothing scans until a real subdirectory is chosen.
- **stage-roms** — Push one system at a time when testing, not a whole library.
- **controllers** — TV remotes work poorly for most systems; this is the common follow-up.

```powershell
.\scripts\setup.ps1 -Package com.swordfish.lemuroid
```

### RetroArch — `com.retroarch`

Licence: **GPL-3.0** · Channel: `vendor` · Platforms: tv, phone

**Resolve the current version:**

```
Take the newest stable from https://buildbot.libretro.com/stable/<ver>/android/
The index is plain HTTP and lists 1.9.x through 1.2x; RetroArch.apk is the
universal build.
```

**Why it is the way it is:**

Cores are bundled. Load Core lists DoubleCherryGB, gpSP, mGBA, VBA Next,
VBA-M, bsnes and snes9x variants immediately — enough for GB, GBC, GBA and
SNES with no download. Individual cores carry their own licences, which
differ from RetroArch's GPL-3.0.

Asset naming: `RetroArch.apk (universal), RetroArch_aarch64.apk, RetroArch_ra32.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.22.2 | 189.14 MB | <https://buildbot.libretro.com/stable/1.22.2/android/RetroArch.apk> |
| `arm64-v8a` | 1.22.2 | — | <https://buildbot.libretro.com/stable/1.22.2/android/RetroArch_aarch64.apk> |

SHA-256 of the links above:

- `universal`: `2ECA60B3A540697CD7676EDEA2FBABDFAF54C3AE958584168231981099D2868A`
- `arm64-v8a`: `7BD5D208DFE93CC8E2EA6C04608948CE1A045980F160A58CA2D0993AA20AD213`

| Field | Value |
|---|---|
| Verified version | `1.22.2` |
| Size | 189.1 MB |
| SHA-256 | not recorded (metadata-only verification) |
| Minimum Android | API 16 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- libretro_directory is app-private and unreadable from the shell user
- /sdcard is mounted noexec, so a pushed .so cannot be dlopen'd
- The Core Downloader is the only supported way to add cores

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | toolkit | Create the ROM directories | adb shell "mkdir -p /sdcard/ROMs/snes /sdcard/ROMs/gba /sdcard/ROMs/gbc /sdcard/ROMs/gb" |
| 2 | **you** | Complete the first-run wizard | On the device - accept the defaults unless the user has a reason not to. |
| 3 | optional | Confirm a core loads for the target system | Load Core > pick a bundled core (snes9x, mGBA, Gambatte are all present). |
| 4 | optional | Point the library at the ROM directory | Import Content > Scan Directory > /sdcard/ROMs |

- **rom-dirs** — Saves the user hunting for a writable path in the file browser.
- **first-run** — The menu is unusable until the wizard finishes.
- **core** — Bundled cores cover GB/GBC/GBA/SNES without the Core Downloader.
- **scan-content** — Without a scan the playlists stay empty even though the files are there.

```powershell
.\scripts\setup.ps1 -Package com.retroarch
```

## Utilities

### TorrServe MatriX — `ru.yourok.torrserve`

Licence: **open-source** · Channel: `github` · Platforms: tv, phone

**Resolve the current version:**

```
GET https://api.github.com/repos/YouROK/TorrServe/releases?per_page=5
The tag names are channel-ish (Silo.2.Client, MatriX.145.Client), and only a
FOSS build is worth pinning. CHECK the versionCode of the asset before
installing: the official MatriX.145.Client APK is versionCode 145, while the
MatriX.141.FOSS build on devices reports versionCode 176, so the "newer"
release is actually a DOWNGRADE and Android 9 refuses it.
```

**Why it is the way it is:**

A torrent HTTP server: gives other players a plain URL for a torrent's stream.
Version numbering is genuinely confusing - the channel in the release name
(Silo/MatriX) and the versionCode do not move together, and the FOSS build is
numbered above the official one. Always read versionCode from the APK.

Asset naming: `TorrServe_<tag>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | MatriX.145.Client | 11.43 MB | <https://github.com/YouROK/TorrServe/releases/download/MatriX.145.Client/TorrServe_MatriX.145.Client.apk> |

SHA-256 of the links above:

- `universal`: `776D8DA843B062251604CB8D5A49F33C869F443F91884E42AF8BCC04E7CC29A5`

| Field | Value |
|---|---|
| Verified version | `MatriX.145.Client` |
| Size | 11.43 MB |
| SHA-256 | `776D8DA843B062251604CB8D5A49F33C869F443F91884E42AF8BCC04E7CC29A5` |
| Minimum Android | API 16 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- MatriX.145.Client is versionCode 145 but the installed MatriX.141.FOSS is 176 - installing the official release is a downgrade
- SHA256SUMS.txt is published for some tags but not MatriX.145.Client
- Needs a cache directory and a torrent backend before it plays anything

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Point it at a cache folder and a torrent client backend | Open the app, set the cache dir, then connect your torrent engine. |

- **configure-cache** — Out of the box it has nowhere to stage data and plays nothing.

```powershell
.\scripts\setup.ps1 -Package ru.yourok.torrserve
```

### Material Files — `me.zhanghai.android.files`

Licence: **Apache-2.0** · Channel: `github` · Platforms: tv, phone

**Resolve the current version:**

```
GET https://api.github.com/repos/zhanghai/MaterialFiles/releases and pick
the first non-prerelease, then take app-release-universal.apk.
```

**Why it is the way it is:**

Open-source file manager. The universal build works on every ABI.

Asset naming: `app-release-universal.apk  or  app-release-fdroid.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.7.5 | 13.1 MB | <https://github.com/zhanghai/MaterialFiles/releases/latest/download/app-release-universal.apk> |

SHA-256 of the links above:

- `universal`: `F2E7F028FBDDF51D7EE90ACE27A1AE4B247511E12514D1DEF6C9E52435FEAC40`

| Field | Value |
|---|---|
| Verified version | `1.7.5` |
| Size | 13.1 MB |
| SHA-256 | `F2E7F028FBDDF51D7EE90ACE27A1AE4B247511E12514D1DEF6C9E52435FEAC40` |
| Minimum Android | API 23 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- The F-Droid and GitHub builds are signed with different keys
- Switching channels causes INSTALL_FAILED_UPDATE_INCOMPATIBLE — pick one and stay

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | toolkit | Grant the storage permission the file manager needs | adb shell "appops set me.zhanghai.android.files MANAGE_EXTERNAL_STORAGE allow" |
| 2 | **you** | Confirm the app lists internal storage | On the device - open it and check that Internal storage shows folders. |

- **storage-permission** — Without it the app opens to an empty root and users read that as broken.
- **confirm-root** — The permission grant is not proof the app can read anything.

```powershell
.\scripts\setup.ps1 -Package me.zhanghai.android.files
```

### F-Droid — `org.fdroid.fdroid`

Licence: **GPL-3.0** · Channel: `f-droid` · Platforms: tv, phone

**Resolve the current version:**

```
GET https://f-droid.org/api/v1/packages/org.fdroid.fdroid and use
suggestedVersionCode. Same pattern works for any F-Droid package.
```

**Why it is the way it is:**

Package store and APK manager. Useful as an on-device way to keep things
updated without a Play Store account.

Asset naming: `<package>_<versionCode>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 2.0.3 | 12.2 MB | <https://f-droid.org/repo/org.fdroid.fdroid_2000053.apk> |

SHA-256 of the links above:

- `universal`: `DAC55A0D17B1EDF7E7286B48CFBD70C7C52FBB32A00AF062C68830A437C47959`

| Field | Value |
|---|---|
| Verified version | `2.0.3` |
| Size | 12.2 MB |
| SHA-256 | `DAC55A0D17B1EDF7E7286B48CFBD70C7C52FBB32A00AF062C68830A437C47959` |
| Minimum Android | API 24 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- Its launcher activity is org.fdroid.IconActivity, not .MainActivity

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | **you** | Let the repository index download once | Open the app and wait for "Latest apps" to populate. |
| 2 | optional | Add extra repositories | Settings > Repositories > Add repository. |
| 3 | optional | Explain that F-Droid cannot update apps it did not install | Say so - apps sideloaded from GitHub show as "not installed by F-Droid". |

- **first-index** — An empty catalogue on first open is normal - it is still syncing.
- **repos** — Only the main F-Droid repo is enabled by default.
- **updates** — Prevents a confusing "update" that would replace a differently-signed build.

```powershell
.\scripts\setup.ps1 -Package org.fdroid.fdroid
```

### LibreTorrent — `org.proninyaroslav.libretorrent`

Licence: **GPL-3.0** · Channel: `github` · Platforms: tv, phone

**Resolve the current version:**

```
GET https://api.github.com/repos/proninyaroslav/libretorrent/releases?per_page=3
and take the newest non-prerelease. Assets are per ABI with the version in
the name:
  LibreTorrent-<version>-<abi>.apk
abi is arm64-v8a, armeabi-v7a, x86, x86_64 or universal.
The repo is a MIRROR of gitlab.com/proninyaroslav/libretorrent; tags are
bare version numbers ("4.1.1"), with no "v" prefix.
```

**Why it is the way it is:**

Full-featured BitTorrent client: sequential download, streaming, RSS,
scheduling and a watch directory. Unlike TorrServe it is a client in its own
right rather than a server that hands URLs to a player, so it is the pick
when the user wants to download rather than to stream into VLC.

Asset naming: `LibreTorrent-<version>-<abi>.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 4.1.1 | 22.55 MB | <https://github.com/proninyaroslav/libretorrent/releases/download/4.1.1/LibreTorrent-4.1.1-x86_64.apk> |
| `arm64-v8a` | 4.1.1 | 22.04 MB | <https://github.com/proninyaroslav/libretorrent/releases/download/4.1.1/LibreTorrent-4.1.1-arm64-v8a.apk> |
| `armeabi-v7a` | 4.1.1 | 19.39 MB | <https://github.com/proninyaroslav/libretorrent/releases/download/4.1.1/LibreTorrent-4.1.1-armeabi-v7a.apk> |

SHA-256 of the links above:

- `x86_64`: `B27114797AAA0204F7D437077569B0799DD5CF174CEFFC453F53ADF12D9820EE`
- `arm64-v8a`: `8EB4DD9BB60132635CE555CC7E3AC3C1B716CC78F918640DACF0E3CC0F0C44FE`
- `armeabi-v7a`: `9C760FD280D9135A1914DB112EE63BF03B4C3BEC38AB38DA23AD5C3522254F21`

| Field | Value |
|---|---|
| Verified version | `4.1.1` |
| Size | 22.55 MB |
| SHA-256 | `B27114797AAA0204F7D437077569B0799DD5CF174CEFFC453F53ADF12D9820EE` |
| Minimum Android | API 24 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- Tags have no 'v' prefix — 4.1.1, not v4.1.1
- GitHub is a mirror of GitLab; do not treat a missing GitHub release as the project being dead
- Android 13+ needs POST_NOTIFICATIONS or progress is invisible
- Installing an arm64 APK on a 32-bit-only box fails with INSTALL_FAILED_NO_MATCHING_ABIS

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | toolkit | Grant storage so downloads and .torrent files can be written | adb shell "pm grant org.proninyaroslav.libretorrent android.permission.POST_NOTIFICATIONS" |
| 2 | **you** | Confirm the download directory | Settings > Storage > Save torrent files to / download files to. |
| 3 | optional | Prove a magnet or .torrent actually starts | Add one and confirm it appears in the torrent list with a peer count. |

- **storage-permission** — On Android 13+ the app cannot show download progress without it, and the failure is silent.
- **download-dir** — On Android 11+ the default may land in app-private storage the user cannot find.
- **first-torrent** — A client that lists nothing is indistinguishable from a broken one.

```powershell
.\scripts\setup.ps1 -Package org.proninyaroslav.libretorrent
```

## Downloaders

### Downloader by AFTVnews — `com.esaba.downloader`

Licence: **proprietary** · Channel: `vendor` · Platforms: tv, phone

**Resolve the current version:**

```
The vendor serves a direct APK on its own domain even though the app page
only advertises Google Play and the Amazon Appstore:
https://www.aftvnews.com/downloader.apk
```

**Why it is the way it is:**

Fetches APKs on-device by URL or short code. Free but closed source.

This entry exists because it proves a rule: an app page advertising only
Play Store does not mean no standalone APK exists. Probe the vendor domain
before telling a user something cannot be installed.

Asset naming: `downloader.apk  (single asset, all ABIs)`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 2.0.4-ForGoogleAndroidDevices | 10.35 MB | <https://www.aftvnews.com/downloader.apk> |

SHA-256 of the links above:

- `universal`: `7FB2B56E6CCBD07FBF8B72A74611B84E516E44F544D9F61F517EB96364B6D206`

| Field | Value |
|---|---|
| Verified version | `2.0.4-ForGoogleAndroidDevices` |
| Size | 10.35 MB |
| SHA-256 | `7FB2B56E6CCBD07FBF8B72A74611B84E516E44F544D9F61F517EB96364B6D206` |
| Minimum Android | API 23 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86, x86_64 |

**What goes wrong:**

- The -ForGoogleAndroidDevices variant is the right one for emulators and phones

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | toolkit | Grant storage so downloads can be written | adb shell "pm grant com.esaba.downloader android.permission.WRITE_EXTERNAL_STORAGE" |
| 2 | optional | Fetch one small file to prove the path works | Enter a URL and confirm the file appears in Downloads. |

- **storage-permission** — The app cannot save a file without it and the failure is silent.
- **test-download** — This app exists to fetch APKs on-device; prove it before relying on it.

```powershell
.\scripts\setup.ps1 -Package com.esaba.downloader
```

## Launchers

### couch-tv — `app.couchtv.launcher`

Licence: **MIT** · Channel: `github` · Platforms: tv

**Resolve the current version:**

```
Take /releases/latest/download/couch-tv-home.apk. The asset name is stable,
so the latest/download shortcut is safe here — unlike most projects.
Fetch SHA256SUMS.txt from the same release and verify it.
```

**Why it is the way it is:**

Open-source TV home screen with scenes, a glass clock and a dock. One of
the very few projects here that publishes a SHA256SUMS.txt — use it.

It builds its dock from CATEGORY_LEANBACK_LAUNCHER, so phone-only apps
(browsers, camera, gallery) are invisible until named in
home.show_packages.

Asset naming: `couch-tv-home.apk  (plus couch-tv-ontv.apk and companions)`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 0.13.19 | 37.11 MB | <https://github.com/Seagey/couch-tv/releases/latest/download/couch-tv-home.apk> |

SHA-256 of the links above:

- `universal`: `A229D594818CE901A4A5A73A6EA4E919506BF720BCB5DFDC5E03C2CBF18A00CE`

| Field | Value |
|---|---|
| Verified version | `0.13.12` |
| Size | 35.6 MB |
| SHA-256 | not recorded (metadata-only verification) |
| Minimum Android | API 23 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86_64 |

**What goes wrong:**

- Dock only lists LEANBACK_LAUNCHER apps until home.show_packages names them
- dock_size caps at 10; extra entries move to More apps
- Config is passed as a base64 JSON extra; a BOM breaks the parse silently

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | optional | Tell the launcher about apps that do not declare LEANBACK_LAUNCHER | Push the config as a base64 JSON extra with home.show_packages listing them. |
| 2 | optional | Choose the dock contents and order | home.show_packages plus dock_size (caps at 10; the rest go to More apps). |
| 3 | **you** | Press Home and confirm the new launcher appears | On the device, with the remote. |

- **show-packages** — Browsers and phone-only apps are invisible on the dock until named.
- **dock** — It changes what the user sees every time the TV turns on - ask first.
- **confirm-home** — A headless launch cannot prove the HOME intent resolves to this app.

```powershell
.\scripts\setup.ps1 -Package app.couchtv.launcher
```

### Projectivy Launcher — `com.spocky.projengmenu`

Licence: **proprietary** · Channel: `github` · Platforms: tv

**Resolve the current version:**

```
GET https://api.github.com/repos/spocky/miproja1/releases/latest — both the
tag and the build code change between releases, so resolve both.
```

**Why it is the way it is:**

Free but closed source. Conventional TV launcher with channels,
wallpapers and mobile-app integration. Richer feature list than the open
alternative, which is the whole trade-off.

Asset naming: `ProjectivyLauncher-<tag>-<buildcode>-xda-release.apk`

**Known-good download links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 4.74 | 10.96 MB | <https://github.com/spocky/miproja1/releases/download/4.74/ProjectivyLauncher-4.74-c101-xda-release.apk> |

SHA-256 of the links above:

- `universal`: `754B13D8ED9CF12D1B42C99C0E79C41A61E4516EC36D0710CE3D8F6283E509FC`

| Field | Value |
|---|---|
| Verified version | `4.74` |
| Size | 11.0 MB |
| SHA-256 | not recorded (metadata-only verification) |
| Minimum Android | API 23 |
| Published ABIs | arm64-v8a, armeabi-v7a, x86_64 |

**What goes wrong:**

- Free is not open source — say so when the user asks for open
- Asks for notification access during onboarding; grant over ADB or it blocks
- Uninstalling while it is the active HOME leaves a black screen

**Setup after install** — `toolkit` steps are `setup.ps1`; `you` steps need the device:

| # | Who | Step | How |
|---|---|---|---|
| 1 | toolkit | Grant notification access during onboarding | adb shell "cmd notification allow_listener com.spocky.projengmenu/com.spocky.projengmenu.services.notification.NotificationListener" |
| 2 | toolkit | Confirm the listener grant actually stuck | adb shell "settings get secure enabled_notification_listeners" |
| 3 | optional | Choose the home layout and channels | In-app settings - channels, wallpaper, mobile-app integration. |
| 4 | **you** | Press Home and confirm the launcher appears | On the device, with the remote. |

- **notification-access** — The onboarding flow blocks on this prompt; without it the launcher stalls.
- **verify-listener** — allow_listener reports success and frequently does not persist.
- **layout** — This is the whole reason to pick Projectivy over couch-tv; ask what they want.
- **confirm-home** — set-home-activity can print Success and change nothing on some builds.

```powershell
.\scripts\setup.ps1 -Package com.spocky.projengmenu
```

## Verification that actually proves something

`install` printing `Success` proves the APK was written to disk. It does not
prove the app runs. Use the verifier, which enforces all five checks and exits
non-zero when one fails:

```powershell
.\scripts\verify.ps1 -Package <pkg> -ExpectText '<a label on the first screen>'
```

## Licence answers, since people ask

| App | SPDX / status | What that means for the user |
|---|---|---|
| VLC | `GPL-2.0` | Fully open; can be forked and rebuilt |
| TorrServe MatriX | `open-source` | See the app entry |
| Kodi | `GPL-2.0` | Fully open; can be forked and rebuilt |
| Nuvio | `source-available` | See the app entry |
| Stremio | `mixed` | Open core with a closed client — free is not open here |
| NewPipe | `GPL-3.0` | Fully open; can be forked and rebuilt |
| PipePipe | `GPL-3.0` | Fully open; can be forked and rebuilt |
| TubeHaus | `AGPL-3.0` | See the app entry |
| Musike | `MIT` | Permissive, most open |
| SimpMusic | `GPL-3.0` | Fully open; can be forked and rebuilt |
| Bare | `BSD-3-Clause` | See the app entry |
| Cromite | `GPL-3.0` | Fully open; can be forked and rebuilt |
| Iceraven | `MPL-2.0` | Open, file-level copyleft |
| Brave | `MPL-2.0` | Open, file-level copyleft |
| Lemuroid | `GPL-3.0` | Fully open; can be forked and rebuilt |
| RetroArch | `GPL-3.0` | Fully open; can be forked and rebuilt |
| Material Files | `Apache-2.0` | Permissive, with a patent grant |
| F-Droid | `GPL-3.0` | Fully open; can be forked and rebuilt |
| LibreTorrent | `GPL-3.0` | Fully open; can be forked and rebuilt |
| Downloader by AFTVnews | `proprietary` | Free to use, source closed |
| couch-tv | `MIT` | Permissive, most open |
| Projectivy Launcher | `proprietary` | Free to use, source closed |

When a user says "I'd prefer open source", separate *the app* from *the
cores/addons it loads* — RetroArch is GPL but some cores are not, and a Kodi
repository's contents have their own terms.
