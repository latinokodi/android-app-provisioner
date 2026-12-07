---
name: optional-launcher
description: Optionally replace the stock TV/emulator home screen with a custom launcher — couch-tv from https://github.com/Seagey/couch-tv (MIT) or Projectivy Launcher from https://github.com/spocky/miproja1 (free, closed source). Covers checking device compatibility first, installing the Home app, making it the default HOME activity, safely disabling the stock launcher, and always keeping a tested way back. Use only when the user explicitly asks to customise their home screen or launcher, or asks to remove one.
---

# Optional: Custom Launcher

> **Optional, and reversible — but only if you prepare the way back.** Offer this
> separately from provisioning. Never bundle it into a "set up my TV" flow.

Two launchers are documented here, and the removal procedure at the end applies to
both. Pick by what the user actually wants:

| | couch-tv | Projectivy |
|---|---|---|
| Source | https://github.com/Seagey/couch-tv | https://github.com/spocky/miproja1 |
| Licence | **MIT** — fully open | proprietary, free to use |
| Shape | TV home: scenes, glass clock, Keep watching, dock | Conventional TV launcher: channels, wallpaper, mobile-app support |
| Best for | A living-room TV that should feel like a console | De-Googled boxes, or someone who wants the familiar launcher layout |
| Ships checksums | **Yes** — `SHA256SUMS.txt` | No |

If the user said "open source", that sentence alone decides it: Projectivy is free
but its source is closed, so it does not meet the brief.

## Step 0 — Check compatibility before promising anything

Two independent gates, and failing either means the launcher half is impossible on
that device. Say so instead of retrying.

### Gate A — does the TV accept APKs at all?

Some devices answer every sideload attempt with
`INSTALL_FAILED_VERIFICATION_FAILURE` — including `adb install`, `pm install`, a
hand-started installer, and the manufacturer's own APKs. Others refuse any package
that declares `android.intent.category.HOME` unless it carries the manufacturer's
signature.

Test with the real APK, early. If it fails this way, stop:

> "This TV refuses third-party home-screen apps. That is a firmware restriction,
> not something I can work around. The debloat half may still be possible."

### Gate B — is the SDK new enough?

```bash
adb shell getprop ro.build.version.sdk
```

Compare against the Home app's `minSdk`. Below it you get
`INSTALL_FAILED_OLDER_SDK`. Lowering `minSdk` means rebuilding and maintaining your
own fork — and an APK rebuilt outside the project is nothing you can verify. Offer
the debloat half and state that the launcher cannot be installed.

## Step 1 — Ask what they actually want

> "Replacing the home screen changes what you see every time you turn the TV on.
> Before I do it: which apps do you want in the dock, and in what order? Four is a
> good default. And do you want me to turn the stock home screen off afterwards,
> or leave it available and just set the new one as default?"

Leaving the stock launcher enabled is meaningfully safer. Recommend it unless the
user wants the stock ads gone.

Note the couch-tv-specific constraint: it builds its dock from
`CATEGORY_LEANBACK_LAUNCHER`, so phone-only apps (browsers, camera, gallery) are
invisible until you name them in `home.show_packages`. Ask which apps should appear
and collect their package names — see
[`verified-installs.md`](../../reference/verified-installs.md).

## Step 2 — Download, verify, install

### couch-tv — `app.couchtv.launcher`

```powershell
$dir = ".\cache\apks\couch-tv"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
curl.exe -sL --fail "https://github.com/Seagey/couch-tv/releases/latest/download/SHA256SUMS.txt" -o "$dir\SHA256SUMS.txt"
curl.exe -sL --fail --retry 3 "https://github.com/Seagey/couch-tv/releases/latest/download/couch-tv-home.apk" -o "$dir\couch-tv-home.apk"

# the project publishes checksums — use them
$h = (Get-FileHash "$dir\couch-tv-home.apk" -Algorithm SHA256).Hash.ToLower()
$expected = (Get-Content "$dir\SHA256SUMS.txt" | Select-String "couch-tv-home.apk").ToString().Split(" ")[0]
if ($h -ne $expected) { throw "SHA256 mismatch" }
```

Verified: 35.6 MB, `versionName=0.13.12`.

Full asset list per platform:

| Asset | Target |
|---|---|
| `couch-tv-home.apk` | The Android TV / Google TV / Fire TV home screen |
| `couch-tv-ontv.apk` | On-TV companion |
| `couch-tv-ontv-watch.apk` | Watch variant |
| `couch-tv-sync.apk` | Sync helper |
| `couch-tv-samsung.wgt`, `*-samsung-setup.zip` | Samsung Tizen |
| `couch-tv-Setup-windows.zip`, `-mac-intel.zip`, `-mac-apple-silicon.zip` | Desktop setup app |

### Projectivy Launcher — `com.spocky.projengmenu`

```powershell
# resolve the tag and the asset name — both embed the version and a build code
$r  = Invoke-RestMethod "https://api.github.com/repos/spocky/miproja1/releases/latest" -TimeoutSec 30
$r.tag_name
$a  = $r.assets | Where-Object { $_.name -like '*.apk' } | Select-Object -First 1
curl.exe -L --fail --retry 3 -o ".\cache\apks\projectivy-$($r.tag_name).apk" $a.browser_download_url
```

Verified: 11.0 MB, `versionName=4.74`, asset
`ProjectivyLauncher-4.74-c101-xda-release.apk`, ABIs include `x86_64`.

Do **not** hardcode `/releases/download/4.74/ProjectivyLauncher-4.74-c101-xda-release.apk`.
Both the tag and the build code (`c101`) change between releases, so the resolved
form above is the only durable one.

### Install either one

```powershell
.\scripts\install.ps1 -ApkDir .\cache\apks -Filter 'couch-tv-home*.apk'
# or
.\scripts\install.ps1 -ApkDir .\cache\apks -Filter 'projectivy*.apk'
```

If `adb install` **hangs on Android 14**, it is waiting for an on-screen
confirmation that never appears. Workaround: push the APK and install over the
shell instead:

```bash
adb push app.apk /data/local/tmp/app.apk
adb shell pm install -r /data/local/tmp/app.apk
```

Projectivy asks for **notification access** during onboarding. Grant it over ADB so
the flow is not blocked waiting for someone to tap:

```bash
adb shell "cmd notification allow_listener com.spocky.projengmenu/com.spocky.projengmenu.services.notification.NotificationListener"
```

That command reports success unreliably on some builds — verify against the secure
setting, and fall back to writing it directly:

```bash
adb shell "settings get secure enabled_notification_listeners"
```

## Step 3 — Make it Home

First, see what claims HOME — there is often more than the stock launcher:

```bash
adb shell cmd package query-activities -a android.intent.action.MAIN -c android.intent.category.HOME
```

Then set the default:

```bash
adb shell cmd package set-home-activity <package>/<activity>
```

> **Critical caveat:** on some Google TV builds `set-home-activity` prints
> `Success` and changes nothing, because the setup wizard
> (`com.google.android.tungsten.setupwraith`) keeps the key. On Android versions
> before 7, `cmd package` does not exist at all.

Verify with evidence, never with the command's own output:

```bash
adb shell dumpsys activity activities | grep -E 'mFocusedApp|mResumedActivity'
```

Press Home on the remote and confirm with the user that the new launcher appears.

## Step 4 — Disabling the stock launcher (the risky part)

Do this **only** if:

1. The new launcher is verified working as Home after a reboot, **and**
2. The user asked for the stock one to go away, **and**
3. You have checked what else claims HOME

### Google TV specifics

- The setup wizard can take over even after the stock launcher is disabled.
- **Before disabling setupwraith**, check whether a Wi-Fi network is saved to it:

  ```bash
  adb shell dumpsys wifi | grep -o 'cname=[^ ]*'
  ```

  A network saved during first-time setup belongs to that wizard, and Android
  **deletes the network the moment it is disabled** — which takes the TV off Wi-Fi
  and kills your ADB connection. If that is the case, have the user forget and
  re-join the network in Settings first.

### Vendor boards

On CVTE-based sets (any `com.cvte.*` package), leave the stock launcher
(`com.cvte.tv.launcher.*`) enabled unless model-specific documentation says
otherwise. Set the new launcher as Home, **reboot once, and confirm Home and ADB
both come back** before doing anything else. Do not enable a remote-key helper in
the same pass.

### Key remapping costs

The stock launcher often also handles the remote's dedicated app buttons
(Netflix, YouTube), Input, and Settings. After disabling it, ask the user to press
each button and note which do nothing. Remapping them may cost key-repeat (a
held volume button becomes one step per press on some firmware). State the
trade-off rather than enabling helpers quietly.

## Step 5 — Verify

```bash
adb shell input keyevent KEYCODE_HOME
adb shell screencap -p /sdcard/s.png
adb pull /sdcard/s.png
```

Empty or stale screenshots are common on Live TV and HDMI inputs. Fall back to
`dumpsys activity activities`.

Ask the user directly — they have the remote:

> "Press Home. Does your new home screen appear, with your apps in the dock?"

## Step 6 — Always provide the way back

The single most important deliverable:

```bash
# re-enable the stock launcher
adb shell pm enable <stock-launcher-package>
# clear the preferred home
adb shell cmd package set-home-activity <stock-launcher-package>/<activity>
```

Test it before you leave. A user with no working Home button and no way back needs a
factory reset, which loses everything.

## Step 7 — Removing a launcher the user did not like

This is the mirror image of Step 3, and **the order is not optional**. A launcher is
the HOME activity; uninstalling it while it is still the active HOME leaves Android
with nothing to draw, which presents as a black screen and is genuinely hard to
recover from a remote. Restore the original home **first**, confirm it took, and only
then uninstall.

```powershell
$adb = ".\adb\adb.exe"
$pkg = "com.spocky.projengmenu"   # or app.couchtv.launcher

# 1. what claims HOME right now, and what did before
& $adb shell "cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME"

# 2. point HOME back at the original launcher — the one that is NOT the one being removed
& $adb shell "cmd package set-home-activity <original.package>/<original.Activity>"

# 3. confirm it actually took. Do not skip this.
& $adb shell "cmd shortcut get-default-launcher"

# 4. drop the notification listener the launcher registered
& $adb shell "cmd notification disallow_listener $pkg/$pkg.services.notification.NotificationListener"
& $adb shell "settings get secure enabled_notification_listeners"

# 5. only now uninstall
& $adb uninstall $pkg
```

**Step 4 will probably not be enough on its own.** `allow_listener` and
`disallow_listener` report success and frequently do not stick. Check the secure
setting, and if the package is still listed, delete the key outright:

```powershell
& $adb shell "settings get secure enabled_notification_listeners"
# still lists the removed package? clear it:
& $adb shell "settings delete secure enabled_notification_listeners"
```

Only do the `delete` when the removed launcher's listener is the **only** entry, or
write the remaining ones back explicitly. Deleting the key wholesale also revokes
access for any other app that legitimately held it.

### Verify all five steps landed

```powershell
& $adb shell "pm list packages | grep <removed-pkg>"                  # must print nothing
& $adb shell "cmd shortcut get-default-launcher"                      # must name the original
& $adb shell "settings get secure enabled_notification_listeners"     # must be empty or not list it
& $adb shell "cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME"
# exactly one HOME activity remains
```

Then prove the device still has a working home — send the HOME intent and read what
answers:

```powershell
& $adb shell "am start -a android.intent.action.MAIN -c android.intent.category.HOME"
& $adb shell "dumpsys window | grep -m1 mCurrentFocus"
& $adb exec-out screencap -p > after-removal.png
```

`mCurrentFocus` must name the original launcher, and the screenshot must show it. If
it does not, reinstall the removed launcher from the APK you kept, then retry the
restore — a working HOME is more important than a clean uninstall.

> `Failed to write while dumping service window: Broken pipe` in `dumpsys` output is
> normal when the stream is truncated by `grep -m1`. It is not a fault.

## Failure modes from the project's own docs

| Symptom | Cause | Handling |
|---|---|---|
| Home opens the old launcher anyway | setupwraith holds the key | verify with `dumpsys`, address the wizard |
| TV loops after restart | stock launcher and wizard both disabled | re-enable via ADB if reachable; otherwise factory reset |
| Home is black | stock launcher re-enabled by firmware at boot, no recovery activity | re-enable the stock launcher first, then reassess |
| Grid is empty | missing `<queries>` for `LEANBACK_LAUNCHER` on Android 11+ | needs a source change, not a config fix |
| Grid is empty on couch-tv, but apps are installed | the apps declare `CATEGORY_LAUNCHER`, not `LEANBACK_LAUNCHER` | add them to `home.show_packages` |
| Picture stays after leaving HDMI | translucent theme | opaque theme required |
| Every app button dead | stock launcher handled them | remap, accept the repeat trade-off |
| Black screen right after uninstalling a launcher | it was still the active HOME | restore the original home first — see Step 7 |
| Removed launcher still receives notifications | `disallow_listener` did not stick | check the secure setting, delete the key — see Step 7 |

## Upstream

**couch-tv (MIT)** — https://github.com/Seagey/couch-tv
Full compatibility matrix, per-TV setup paths and troubleshooting. Its
`docs/START-HERE.md`, `docs/SETUP.md`, `docs/CONFIG.md` and
`docs/TROUBLESHOOTING.md` are more current than this summary. `docs/CONFIG.md` is the
authority for `home.*` keys, including `show_packages` and `dock_size`.

**Projectivy Launcher** — https://github.com/spocky/miproja1
Releases and the issue tracker both live there. Its README documents the feature set
and links the Play Store listing; the GitHub releases carry the sideloadable APK.

When the user's device is unusual, consult the upstream repo rather than improvising.
