<!-- GENERATED FILE - DO NOT EDIT.
     Source of truth: registry/apps.yaml
     Regenerate with : .\scripts\gen-docs.ps1
     Verify with     : .\scripts\gen-docs.ps1 -Check -->

# APK Sources — channels and resolution recipes

Where each app actually comes from, and how to resolve the current version
without constructing a URL by hand.

- **Resolve, don't guess.** Read the version from the vendor's API or index.
- **Verify before install.** Confirm package, version and ABI; record the hash.

## Source hierarchy

| Tier | Source | Trust | When to use |
|---|---|---|---|
| 1 | Vendor release channel — own domain, GitHub Releases, F-Droid | Highest | Default |
| 2 | User's own local `.apk` files | High | When the vendor has no public build |
| 3 | Reputable mirror (APKMirror, Uptodown, APKPure) | Low | Only with explicit consent **and** hash verification |
| 4 | Google Play / Amazon Appstore via the device | N/A | Only when a store is present and the user is signed in |

**A store is not always available.** Probe before planning around it:

```powershell
.\scripts\adb.ps1 -Action shell -Command "pm list packages com.android.vending com.amazon.venezia"
.\scripts\adb.ps1 -Action shell -Command "dumpsys account | grep -c com.google"   # 0 = no usable account
```

## Channels

| App | Channel | Endpoint | Resolve by |
|---|---|---|---|
| VLC | `f-droid` | ``f-droid.org/api/v1/packages/<pkg>`` | Plays essentially anything, locally or over the network. The F-Droid build is |
| TorrServe MatriX | `github` | `api.github.com/repos/.../releases` | A torrent HTTP server: gives other players a plain URL for a torrent's stream. |
| Kodi | `vendor` | vendor index page | No x86_64 build exists. An emulator reporting x86_64 as its first ABI |
| Nuvio | `github` | `api.github.com/repos/.../releases` | Supabase-backed: accounts, profiles, addons and settings all live in the |
| Stremio | `vendor` | vendor index page | Two builds share the package name com.stremio.one — a mobile build (2.x) |
| NewPipe | `f-droid` | ``f-droid.org/api/v1/packages/<pkg>`` | A front end for the streaming service: no account, no Google services, and |
| PipePipe | `github` | `api.github.com/repos/.../releases` | A NewPipe fork with more services and a Compose UI. Same shape as NewPipe: |
| TubeHaus | `github` | `api.github.com/repos/.../releases` | One universal APK with all four ABIs. Because the APK carries arm64, an |
| Musike | `github` | `api.github.com/repos/.../releases` | A Capacitor app: the Android build runs the project's own Fastify server code |
| SimpMusic | `github` | `api.github.com/repos/.../releases` | A YouTube-Music-backed player with SponsorBlock, ReturnYouTubeDislike and |
| Bare | `github` | `api.github.com/repos/.../releases` | De-Googled Chromium with uBlock Origin preinstalled and extension support. |
| Cromite | `github` | `api.github.com/repos/.../releases` | Chromium with a built-in adblocker and anti-fingerprinting patches. About |
| Iceraven | `github` | `api.github.com/repos/.../releases` | Firefox fork that keeps full add-on support. The asset name embeds the tag, |
| Brave | `github` | `api.github.com/repos/.../releases` | Heaviest of the three browsers at ~388 MB. Shields are the differentiator |
| Lemuroid | `f-droid` | ``f-droid.org/api/v1/packages/<pkg>`` | All-in-one front end with cores bundled (snes9x, mGBA, Gambatte and more), |
| RetroArch | `vendor` | vendor index page | Cores are bundled. Load Core lists DoubleCherryGB, gpSP, mGBA, VBA Next, |
| Material Files | `github` | `api.github.com/repos/.../releases` | Open-source file manager. The universal build works on every ABI. |
| F-Droid | `f-droid` | ``f-droid.org/api/v1/packages/<pkg>`` | Package store and APK manager. Useful as an on-device way to keep things |
| LibreTorrent | `github` | `api.github.com/repos/.../releases` | Full-featured BitTorrent client: sequential download, streaming, RSS, |
| Downloader by AFTVnews | `vendor` | vendor index page | Fetches APKs on-device by URL or short code. Free but closed source. |
| couch-tv | `github` | `api.github.com/repos/.../releases` | Open-source TV home screen with scenes, a glass clock and a dock. One of |
| Projectivy Launcher | `github` | `api.github.com/repos/.../releases` | Free but closed source. Conventional TV launcher with channels, |

## Per-app recipes

### VLC — `org.videolan.vlc`

Plays essentially anything, locally or over the network. The F-Droid build is
the one to pin; videolan/vlc-android has no APK releases to resolve against.

- Asset naming: `org.videolan.vlc_<versionCode>.apk`
- Published ABIs: x86_64, arm64-v8a, x86, armeabi-v7a
- Verified: `3.7.2` (49.08 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 3.7.2 | 49.08 MB | <https://f-droid.org/repo/org.videolan.vlc_13070208.apk> |

SHA-256 of the links above:

- `universal`: `727693D59C4D678C046386812A103209A25423460C9D22E38E12460F12402AB6`

- Watch out:
  - No official GitHub APK releases - do not look for a videolan/vlc-android release asset

### TorrServe MatriX — `ru.yourok.torrserve`

A torrent HTTP server: gives other players a plain URL for a torrent's stream.
Version numbering is genuinely confusing - the channel in the release name
(Silo/MatriX) and the versionCode do not move together, and the FOSS build is
numbered above the official one. Always read versionCode from the APK.

- Asset naming: `TorrServe_<tag>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `MatriX.145.Client` (11.43 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | MatriX.145.Client | 11.43 MB | <https://github.com/YouROK/TorrServe/releases/download/MatriX.145.Client/TorrServe_MatriX.145.Client.apk> |

SHA-256 of the links above:

- `universal`: `776D8DA843B062251604CB8D5A49F33C869F443F91884E42AF8BCC04E7CC29A5`

- Watch out:
  - MatriX.145.Client is versionCode 145 but the installed MatriX.141.FOSS is 176 - installing the official release is a downgrade
  - SHA256SUMS.txt is published for some tags but not MatriX.145.Client
  - Needs a cache directory and a torrent backend before it plays anything

### Kodi — `org.xbmc.kodi`

No x86_64 build exists. An emulator reporting x86_64 as its first ABI
almost always also lists x86, and the x86 build is the correct one there.
Kodi 22 releases are marked RC in the version string (22.0-RC2) and live in
a different mirror path from the 21.x stable line.

- Asset naming: `kodi-<version>-<codename>-<arch>.apk`
- Published ABIs: x86
- Verified: `21.3` (66.6 MB)

**Pinned links:**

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

- Watch out:
  - org.xbmc.kodi has no x86_64 asset — do not look for one
  - userdata lives in /sdcard/Android/data/org.xbmc.kodi/files/.kodi
  - sources.xml is rewritten from memory on exit — stop Kodi before writing

### Nuvio — `com.nuvio.tv`

Supabase-backed: accounts, profiles, addons and settings all live in the
vendor's cloud and are configured through their Server API. See the
cloud-client-config skill before touching any of it.

Ships a separate mobile build under a different package (1.x, phone-only,
no LEANBACK_LAUNCHER). The two are not interchangeable and the TV build is
the one this entry pins.

- Asset naming: `app-full-<abi>-release.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `1.2.0-beta.5` (76.12 MB)

**Pinned links:**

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

- Watch out:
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

### Stremio — `com.stremio.one`

Two builds share the package name com.stremio.one — a mobile build (2.x)
and an Android TV build (1.x). They cannot coexist: installing one replaces
the other. The version numbers are NOT comparable across builds, so never
"upgrade" a TV build because the mobile number looks higher.

Licence is genuinely mixed: stremio-core is MIT, stremio-web is GPL-2.0,
stremio-shell is GPL-3.0, and the Android client itself is closed.

- Asset naming: `com.stremio.one-<version>-<versionCode>-<abi>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `2.3.2` (94.09 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 2.3.2 | 94.09 MB | <https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-8194306-x86_64.apk> |
| `arm64-v8a` | 2.3.2 | 89.94 MB | <https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-7145730-arm64-v8a.apk> |
| `armeabi-v7a` | 2.3.2 | 86.06 MB | <https://dl.strem.io/android/v2.3.2-android/com.stremio.one-2.3.2-5048578-armeabi-v7a.apk> |

SHA-256 of the links above:

- `x86_64`: `B874A17EBFC34B9FCDFFF008726BE1D6873C5C7405380AE274A556072A54E1DE`
- `arm64-v8a`: `B5AD3FEF7F47A37C30E578252368A8C16F886186BF4157F095DCD32358E6C91D`
- `armeabi-v7a`: `FB79F0D1398C2422819173E85A1B6D6D68543E1FC9CF24A5FFD724BB63903235`

- Watch out:
  - Two builds, one package name — they replace each other
  - No anonymous mode: the app is unusable until an account exists
  - Advertises CATEGORY_LAUNCHER, not LEANBACK — a TV launcher may hide it
  - screencap can return a stale buffer on emulators; use uiautomator dump instead

### NewPipe — `org.schabi.newpipe`

A front end for the streaming service: no account, no Google services, and
no content of its own — it plays what upstream serves.

The F-Droid pin and the GitHub release are the same version signed with
different keys. Pick a channel before the first install; switching later
needs an uninstall and loses the local database.

- Asset naming: `org.schabi.newpipe_<versionCode>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `0.29.3` (16.19 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 0.29.3 | 16.19 MB | <https://f-droid.org/repo/org.schabi.newpipe_1017.apk> |

SHA-256 of the links above:

- `universal`: `576228432FD261AB3D34B30EA9D5A23B3D53022E18C98F5B5E2E18B885988F05`

- Watch out:
  - F-Droid and GitHub builds cannot update each other — INSTALL_FAILED_UPDATE_INCOMPATIBLE
  - The GitHub release ships NewPipe_v<version>.apk and a _apksigner31 variant for Android 11+
  - If playback is blank, check the service in Settings, not the APK

### PipePipe — `InfinityLoop1309.NewPipeEnhanced`

A NewPipe fork with more services and a Compose UI. Same shape as NewPipe:
no account, no Google services, no catalogue of its own — it plays what
upstream serves, so what breaks it is an upstream change, not the APK.

- Asset naming: `PipePipe_<version>-<abi>-release.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `5.6.2` (32.77 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 5.6.2 | 32.77 MB | <https://github.com/InfinityLoop1308/PipePipe/releases/download/v5.6.2/PipePipe_5.6.2-x86_64-release.apk> |
| `arm64-v8a` | 5.6.2 | 32.25 MB | <https://github.com/InfinityLoop1308/PipePipe/releases/download/v5.6.2/PipePipe_5.6.2-arm64-v8a-release.apk> |
| `armeabi-v7a` | 5.6.2 | 32.0 MB | <https://github.com/InfinityLoop1308/PipePipe/releases/download/v5.6.2/PipePipe_5.6.2-armeabi-v7a-release.apk> |

SHA-256 of the links above:

- `x86_64`: `38FF6B32C461B5831E3E30B656E40A8C8BB853B1801F139011582B12E567E7E2`
- `arm64-v8a`: `FBDD4B82D1DCE74D942CB50A8116FC656CDB0595EBA01E71A3F99473038D2867`
- `armeabi-v7a`: `8683E1688BC21A1A8FD7189B6CFDD11E3713C0614D9355EE25E5111CCC47208C`

- Watch out:
  - Newest build is on GitHub; F-Droid trails it by a release — a 'no update available' from F-Droid is not current
  - Playback blank or empty feed usually means a stale extractor: check for a newer release first
  - F-Droid and GitHub builds share a signing key here, unlike NewPipe/Stremio — verified, not assumed
  - Four separate APKs; on an Intel emulator install x86_64, not the far more downloaded arm64

### TubeHaus — `io.github.biolend83.tubehaus`

One universal APK with all four ABIs. Because the APK carries arm64, an
emulator can pick the ARM entry and route it through a translator even
though a native x86_64 library is sitting right there. It survived that in
that instance, but a Chromium-based app in the same position does not — see bare.

The project also publishes a self-hosted server (one docker compose); the
apps do not need it and work entirely on-device.

- Asset naming: `TubeHaus-<version>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `2.6.0` (34.75 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 2.6.0 | 34.75 MB | <https://github.com/biolend83/tubehaus/releases/download/app-v2.6.0/TubeHaus-2.6.0.apk> |

SHA-256 of the links above:

- `universal`: `E6A2A8E88499A84AE01D0E7AF16526A54F429941E1382FA98B1419EA17C69120`

- Watch out:
  - Two APKs per release: TubeHaus-<ver>.apk is the app, TubeHaus-release-<ver>.apk is the server variant
  - Two release streams: app-v* has the APKs, v* has only Tizen/webOS packages
  - The subscription-import screen has no skip button — BACK is the only way out
  - Not in SHA256SUMS-desktop.txt: that file lists desktop artefacts only, so there is no vendor hash for the APK

### Musike — `app.musike.android`

A Capacitor app: the Android build runs the project's own Fastify server code
inside the app and talks to YouTube from the device, so there is no external
server and the stream URL belongs to the device.
No native libraries means it is the safest kind of APK to put on a
translator-based emulator — nothing to mistranslate.

- Asset naming: `Musike-Setup-<version>-Android.apk`
- Published ABIs: none (pure Java)
- Verified: `1.6.0` (3.58 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.6.0 | 3.58 MB | <https://github.com/Ernani1234/musike/releases/download/v1.6.0/Musike-Setup-1.6.0-Android.apk> |

SHA-256 of the links above:

- `universal`: `3CA2BB77A225400218977C3675416234E489B48CFD6BA74A030BDAE51C03AFC4`

- Watch out:
  - Downloads as Musike-Setup-<ver>-Android.apk; '-Setup' does not mean desktop-only
  - No lib/ directory: 468 entries, all Java and JS — do not look for a per-ABI variant
  - Video mode is not implemented on Android (audio only), per upstream's own roadmap
  - Updating by installing over the old APK keeps the library; uninstalling loses it

### SimpMusic — `com.maxrave.simpmusic`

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

- Asset naming: `SimpMusic-<full|foss>-<abi>-release.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `2.7.0` (30.82 MB)

**Pinned links:**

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

- Watch out:
  - full and foss share the package name — switching means uninstall, and unsynced library is lost
  - Ten APK assets per release; SimpMusic-full-vivo-release.apk is a DIFFERENT package for vivo widgets, not an ABI
  - The arm64 asset has ~160x the downloads of x86_64; on an Intel emulator take x86_64 (native, verified)
  - minSdk 26 — this one does install on Android 8+, unlike Bare
  - Playback needs no account, but an empty library is the normal first-run state, not a bug
  - The launcher entry is an activity-alias (AppIconLiquidGlass -> MainActivity), and the alias is SELECTABLE because the app offers icon choices; aapt reports no launchable-activity, so resolve it on the device
  - PHONE-ONLY launcher category: the alias declares CATEGORY_LAUNCHER with no LEANBACK_LAUNCHER, so an Android TV launcher will not show it (verified from the manifest)

### Bare — `org.barebrowser`

De-Googled Chromium with uBlock Origin preinstalled and extension support.
The release description recommends arm64-v8a "for most phones" and that is
correct for phones — but on an Intel emulator it is the build that crashes.

Two ABIs is the whole list. Anything reporting x86/x86_64 in its abilist is
going to translate; expect a ~200 MB download to run 32-bit code.

- Asset naming: `Bare-<version>-<abi>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a
- Verified: `2.0.10` (198.8 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `arm64-v8a` | 2.0.10 | 296.48 MB | <https://github.com/BareBrowser/bare-browser/releases/download/v2.0.10/Bare-2.0.10-arm64-v8a.apk> |
| `armeabi-v7a` | 2.0.10 | 198.8 MB | <https://github.com/BareBrowser/bare-browser/releases/download/v2.0.10/Bare-2.0.10-armeabi-v7a.apk> |

SHA-256 of the links above:

- `arm64-v8a`: `4108FE2788A79933EE21B504C4B3515F8FD7D3302F809384EA4114966F27ED6B`
- `armeabi-v7a`: `C7991209D9270E30CDCC96403A008DD17CD95F35847D63702F292AFE97B53A22`

- Watch out:
  - minSdk 29 — will not install on Android 9 (INSTALL_FAILED_OLDER_SDK), the toolkit pin is not the problem
  - No x86/x86_64 build exists; Intel emulators translate ARM and the arm64 build SIGSEGVs under Houdini
  - on emulators, install the armeabi-v7a build on Intel — arm64 crashes at launch
  - A later arm64 auto-update over the 32-bit install will crash it again; uninstall before switching ABI
  - CrashLab is a SEPARATE package (org.barebrowser.crashlab) that writes a log to Downloads; useful when diagnosing the translator crash
  - It reports itself through SHA256SUMS.txt — verify the APK, unlike most entries here
  - "aapt reports NO launchable-activity for this APK
  - PHONE-ONLY launcher category: declares CATEGORY_LAUNCHER and nothing else, so an Android TV launcher cannot show it (verified from the manifest) - offer couch-tv/Projectivy or say it opens only over ADB
  - aapt reports NO launchable-activity for this APK; the launcher entry is an activity-alias, so resolve it with 'cmd package resolve-activity --brief org.barebrowser' instead of hardcoding .MainActivity

### Cromite — `org.cromite.cromite`

Chromium with a built-in adblocker and anti-fingerprinting patches. About
an eighth the download of Brave, so on a storage-constrained device it is the
better pick of the two Chromium forks.

- Asset naming: `<abi>_ChromePublic.apk  where abi is arm64, arm or x64`
- Published ABIs: arm64-v8a, armeabi-v7a, x86_64
- Verified: `153.0.8010.37` (333.8 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 153.0.8010.37 | 333.8 MB | <https://github.com/uazo/cromite/releases/latest/download/x64_ChromePublic.apk> |
| `arm64-v8a` | — | 308.81 MB | <https://github.com/uazo/cromite/releases/latest/download/arm64_ChromePublic.apk> |
| `armeabi-v7a` | — | — | <https://github.com/uazo/cromite/releases/latest/download/arm_ChromePublic.apk> |

SHA-256 of the links above:

- `x86_64`: `F63E0C8E97A1796A82D1D2C18AE13115E5A88184E3911B43F903884FE358306A`
- `arm64-v8a`: `9DB12AF1AF021F42B4371E76D0E9FE476A7085BBBBC76BC410A538D028BF6071`
- `armeabi-v7a`: `01CE15AEFE352ED04362F63DEF26E50964DC756E16971C9D9544AE6A513DB231`

- Watch out:
  - Asset prefix is x64, not x86_64, but the ABI inside is x86_64
  - First run opens its own home screen with DuckDuckGo as default search

### Iceraven — `io.github.forkmaintainers.iceraven`

Firefox fork that keeps full add-on support. The asset name embeds the tag,
so /latest/download/ only works while the tag is current — resolve it.

- Asset naming: `iceraven-<tag>-<abi>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86_64
- Verified: `2.53.1` (133.1 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 2.53.1 | 133.1 MB | <https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-x86_64.apk> |
| `arm64-v8a` | 2.53.1 | 127.96 MB | <https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-arm64-v8a.apk> |
| `armeabi-v7a` | 2.53.1 | 125.05 MB | <https://github.com/fork-maintainers/iceraven-browser/releases/download/iceraven-2.53.1/iceraven-2.53.1-armeabi-v7a.apk> |

SHA-256 of the links above:

- `x86_64`: `9D186B872319494402C7171431047324B3C3E5248255C65FF485AA964B3754E5`
- `arm64-v8a`: `B30AEA0BC56B8BBC052DD3BBC161F9CF63F5773B324F4C19C1B71F770FAACA5A`
- `armeabi-v7a`: `3439ED0E52DD35A94DDC685F3F4BF5EB7A01BAF34404684959B09162DE1F60DF`

- Watch out:
  - Asset name embeds the version — a frozen URL rots on the next release
  - First launch shows a Welcome card; it does not go straight to browsing

### Brave — `com.brave.browser`

Heaviest of the three browsers at ~388 MB. Shields are the differentiator
over Cromite; the size is the cost.

- Asset naming: `BraveMono<abi>.apk  where abi is arm, arm64, x86 or x64`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `1.100.59` (388.4 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 1.100.59 | 388.4 MB | <https://github.com/brave/brave-browser/releases/latest/download/BraveMonox64.apk> |
| `arm64-v8a` | — | — | <https://github.com/brave/brave-browser/releases/latest/download/BraveMonoarm64.apk> |
| `armeabi-v7a` | — | — | <https://github.com/brave/brave-browser/releases/latest/download/BraveMonoarm.apk> |

SHA-256 of the links above:

- `x86_64`: `E26B7605B90FEDF153DDBB5A72D80FC76817DCC81343AADC8EA26BE38A3F2791`
- `arm64-v8a`: `B807DB3FC36BC6D9C5FDC2B090CFC4DC8AE8E31A058B77134A76AAF6C12B05D1`
- `armeabi-v7a`: `6A9087E40A521E6CA485D8EDEE6672FA5EB2A3A3BE02FFF84F58B62697922CE8`

- Watch out:
  - The release page is mostly desktop artefacts — filter for ^BraveMono

### Lemuroid — `com.swordfish.lemuroid`

All-in-one front end with cores bundled (snes9x, mGBA, Gambatte and more),
so there is no separate core download step. Reads loose ROMs and .zip, not
.7z.

- Asset naming: `<package>_<versionCode>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `1.17.0` (11.4 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.17.0 | 11.42 MB | <https://f-droid.org/repo/com.swordfish.lemuroid_252.apk> |

SHA-256 of the links above:

- `universal`: `F83912A5C276F3616833FCF1B44A8E40C61D5A20F76DB3F4297D6C1F63805C42`

- Watch out:
  - First launch demands a SAF library folder; the storage root is rejected
  - Create a real subdirectory before opening the picker or the button stays grey
  - .7z archives are invisible to the library — extract or convert first

### RetroArch — `com.retroarch`

Cores are bundled. Load Core lists DoubleCherryGB, gpSP, mGBA, VBA Next,
VBA-M, bsnes and snes9x variants immediately — enough for GB, GBC, GBA and
SNES with no download. Individual cores carry their own licences, which
differ from RetroArch's GPL-3.0.

- Asset naming: `RetroArch.apk (universal), RetroArch_aarch64.apk, RetroArch_ra32.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `1.22.2` (189.1 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.22.2 | 189.14 MB | <https://buildbot.libretro.com/stable/1.22.2/android/RetroArch.apk> |
| `arm64-v8a` | 1.22.2 | — | <https://buildbot.libretro.com/stable/1.22.2/android/RetroArch_aarch64.apk> |

SHA-256 of the links above:

- `universal`: `2ECA60B3A540697CD7676EDEA2FBABDFAF54C3AE958584168231981099D2868A`
- `arm64-v8a`: `7BD5D208DFE93CC8E2EA6C04608948CE1A045980F160A58CA2D0993AA20AD213`

- Watch out:
  - libretro_directory is app-private and unreadable from the shell user
  - /sdcard is mounted noexec, so a pushed .so cannot be dlopen'd
  - The Core Downloader is the only supported way to add cores

### Material Files — `me.zhanghai.android.files`

Open-source file manager. The universal build works on every ABI.

- Asset naming: `app-release-universal.apk  or  app-release-fdroid.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `1.7.5` (13.1 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 1.7.5 | 13.1 MB | <https://github.com/zhanghai/MaterialFiles/releases/latest/download/app-release-universal.apk> |

SHA-256 of the links above:

- `universal`: `F2E7F028FBDDF51D7EE90ACE27A1AE4B247511E12514D1DEF6C9E52435FEAC40`

- Watch out:
  - The F-Droid and GitHub builds are signed with different keys
  - Switching channels causes INSTALL_FAILED_UPDATE_INCOMPATIBLE — pick one and stay

### F-Droid — `org.fdroid.fdroid`

Package store and APK manager. Useful as an on-device way to keep things
updated without a Play Store account.

- Asset naming: `<package>_<versionCode>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `2.0.3` (12.2 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 2.0.3 | 12.2 MB | <https://f-droid.org/repo/org.fdroid.fdroid_2000053.apk> |

SHA-256 of the links above:

- `universal`: `DAC55A0D17B1EDF7E7286B48CFBD70C7C52FBB32A00AF062C68830A437C47959`

- Watch out:
  - Its launcher activity is org.fdroid.IconActivity, not .MainActivity

### LibreTorrent — `org.proninyaroslav.libretorrent`

Full-featured BitTorrent client: sequential download, streaming, RSS,
scheduling and a watch directory. Unlike TorrServe it is a client in its own
right rather than a server that hands URLs to a player, so it is the pick
when the user wants to download rather than to stream into VLC.

- Asset naming: `LibreTorrent-<version>-<abi>.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `4.1.1` (22.55 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `x86_64` | 4.1.1 | 22.55 MB | <https://github.com/proninyaroslav/libretorrent/releases/download/4.1.1/LibreTorrent-4.1.1-x86_64.apk> |
| `arm64-v8a` | 4.1.1 | 22.04 MB | <https://github.com/proninyaroslav/libretorrent/releases/download/4.1.1/LibreTorrent-4.1.1-arm64-v8a.apk> |
| `armeabi-v7a` | 4.1.1 | 19.39 MB | <https://github.com/proninyaroslav/libretorrent/releases/download/4.1.1/LibreTorrent-4.1.1-armeabi-v7a.apk> |

SHA-256 of the links above:

- `x86_64`: `B27114797AAA0204F7D437077569B0799DD5CF174CEFFC453F53ADF12D9820EE`
- `arm64-v8a`: `8EB4DD9BB60132635CE555CC7E3AC3C1B716CC78F918640DACF0E3CC0F0C44FE`
- `armeabi-v7a`: `9C760FD280D9135A1914DB112EE63BF03B4C3BEC38AB38DA23AD5C3522254F21`

- Watch out:
  - Tags have no 'v' prefix — 4.1.1, not v4.1.1
  - GitHub is a mirror of GitLab; do not treat a missing GitHub release as the project being dead
  - Android 13+ needs POST_NOTIFICATIONS or progress is invisible
  - Installing an arm64 APK on a 32-bit-only box fails with INSTALL_FAILED_NO_MATCHING_ABIS

### Downloader by AFTVnews — `com.esaba.downloader`

Fetches APKs on-device by URL or short code. Free but closed source.

This entry exists because it proves a rule: an app page advertising only
Play Store does not mean no standalone APK exists. Probe the vendor domain
before telling a user something cannot be installed.

- Asset naming: `downloader.apk  (single asset, all ABIs)`
- Published ABIs: arm64-v8a, armeabi-v7a, x86, x86_64
- Verified: `2.0.4-ForGoogleAndroidDevices` (10.35 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 2.0.4-ForGoogleAndroidDevices | 10.35 MB | <https://www.aftvnews.com/downloader.apk> |

SHA-256 of the links above:

- `universal`: `7FB2B56E6CCBD07FBF8B72A74611B84E516E44F544D9F61F517EB96364B6D206`

- Watch out:
  - The -ForGoogleAndroidDevices variant is the right one for emulators and phones

### couch-tv — `app.couchtv.launcher`

Open-source TV home screen with scenes, a glass clock and a dock. One of
the very few projects here that publishes a SHA256SUMS.txt — use it.

It builds its dock from CATEGORY_LEANBACK_LAUNCHER, so phone-only apps
(browsers, camera, gallery) are invisible until named in
home.show_packages.

- Asset naming: `couch-tv-home.apk  (plus couch-tv-ontv.apk and companions)`
- Published ABIs: arm64-v8a, armeabi-v7a, x86_64
- Verified: `0.13.12` (35.6 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 0.13.19 | 37.11 MB | <https://github.com/Seagey/couch-tv/releases/latest/download/couch-tv-home.apk> |

SHA-256 of the links above:

- `universal`: `A229D594818CE901A4A5A73A6EA4E919506BF720BCB5DFDC5E03C2CBF18A00CE`

- Watch out:
  - Dock only lists LEANBACK_LAUNCHER apps until home.show_packages names them
  - dock_size caps at 10; extra entries move to More apps
  - Config is passed as a base64 JSON extra; a BOM breaks the parse silently

### Projectivy Launcher — `com.spocky.projengmenu`

Free but closed source. Conventional TV launcher with channels,
wallpapers and mobile-app integration. Richer feature list than the open
alternative, which is the whole trade-off.

- Asset naming: `ProjectivyLauncher-<tag>-<buildcode>-xda-release.apk`
- Published ABIs: arm64-v8a, armeabi-v7a, x86_64
- Verified: `4.74` (11.0 MB)

**Pinned links:**

| ABI | Version | Size | Link |
|---|---|---|---|
| `universal` | 4.74 | 10.96 MB | <https://github.com/spocky/miproja1/releases/download/4.74/ProjectivyLauncher-4.74-c101-xda-release.apk> |

SHA-256 of the links above:

- `universal`: `754B13D8ED9CF12D1B42C99C0E79C41A61E4516EC36D0710CE3D8F6283E509FC`

- Watch out:
  - Free is not open source — say so when the user asks for open
  - Asks for notification access during onboarding; grant over ADB or it blocks
  - Uninstalling while it is the active HOME leaves a black screen

## Using a mirror (Tier 3) safely

Only with consent, and only with verification:

```powershell
# 1. Fetch and hash in one step (the script records the hash it saw)
.\scripts\apk-download.ps1 -Url <mirror-url> -OutFile .\cache\apks\app.apk

# 2. Confirm identity and ABI before installing
.\scripts\apk-verify.ps1 -Path .\cache\apks\app.apk

# 3. Cross-check the hash against a second, independent source
```

Red flags that mean stop: no published hash, an XAPK/APKS bundle when you asked
for an APK, a version newer than the vendor's own release, or a package name that
differs from the vendor's by one character.
