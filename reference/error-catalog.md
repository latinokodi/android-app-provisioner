# Error Catalog

Every entry below records a **symptom**, the **exact log signature** it produces, the
**root cause**, the **remedy**, and **how to verify the fix**. If you hit a symptom
not listed here, do not guess — capture the log line first and add it.

Format: `SYMPTOM → SIGNATURE → CAUSE → REMEDY → VERIFY`

---

## Device detection

### E-DEVICE-404 — no device appears

**Symptom:** `adb devices` prints only `List of devices attached`.

**Signature:**
```
List of devices attached

```

**Cause:** On real hardware (Fire TV, Android TV, Google TV, TV boxes, smart TVs),
in likelihood order:
1. **ADB debugging is off** — often silently disabled by a firmware update.
2. The device is asleep, or on a different subnet / guest network.
3. The router isolates wireless clients (AP isolation).
4. A host firewall blocks outbound TCP 5555.

Emulator causes (`127.0.0.1:<port>`, wrong vendor port) apply **only** if the user
said they are on an emulator.

**Remedy:**
1. Have the user re-check the ADB toggle on the device — path varies by family,
   see [`device-preparation`](../skills/device-preparation/SKILL.md).
2. Confirm the IP from the device's own network screen, not from memory.
3. `.\scripts\device-connect.ps1 -HostAddress <ip>`
4. If unreachable, verify same subnet and that AP isolation is off.

**Verify:** `adb devices -l` shows `<serial>  device  product:... model:...`.
A state of `unauthorized` means the RSA prompt is still pending on the TV.
A state of `offline` means the server is stale: `adb kill-server` then re-detect.

---

### E-DEVICE-REFUSED — connection refused on a real TV

**Signature:** `cannot connect to 192.168.x.x:5555: No connection could be made
because the target machine actively refused it.`

**Cause:** The host is reachable but nothing is listening. Almost always the
**ADB Debugging toggle is off**, which FireOS and some TV firmware reset after an
update. Less often: the device bound ADB to a different port.

**Remedy:** Re-enable ADB debugging on the device. If it was already on, reboot the
device and re-enable it again (the toggle sometimes persists but the daemon does
not start).

**Verify:** `adb connect` reports `connected to <ip>:5555`, then state `device`.

---

### E-DEVICE-UNAUTHORIZED — state is `unauthorized`

**Signature:** `192.168.1.42:5555    unauthorized`

**Cause:** The device has not accepted this computer's RSA key. On a TV this is a
dialog **on the television**, and if nobody is in front of it, the prompt times out.

**Remedy:** Ask the user to look at the TV now. Accept *"Allow USB debugging?"* and
tick **"Always allow from this computer"**. Without the tick, the prompt returns on
every reconnect. If no prompt appears, revoke authorisations in developer options
and reconnect.

**Verify:** state flips to `device`, and stays `device` after a reconnect.

---

### E-DEVICE-WRONG-TARGET — connected, but to the wrong device

**Signature:** device reports `x86_64` when the user described a Firestick or an
Android TV box.

**Cause:** Real TV hardware is ARM. An `x86_64` device is an emulator, a PC, or a
container — not the TV.

**Remedy:** Stop. Confirm the model string with the user before installing
anything. `.\scripts\adb.ps1 -Action prop -Prop ro.product.model`

**Verify:** the model matches the device the user physically has.

---

## Emulator and spoofed-identity traps

### E-EMU-NO-ROOT-ASSUMED - "no `su`" read as "no root"

**Signature:** everything under `/data/data/<pkg>/` answers `Permission denied`,
`which su` returns nothing, `ro.debuggable` is `0`. You conclude the device is
locked down and fall back to the slow manual path.

**Cause:** conflating three different things — a `su` *binary*, the shell *uid*, and
whether **adbd** can be restarted as root. Emulators ship a debuggable adbd, so
`adb root` promotes the daemon to `uid=0` without any `su` binary existing on the
system partition. Measured on MuMu Player 12 with `ro.secure=1`: `adb root` →
`uid=0(root)`, `context=u:r:su:s0`, and `/data/data/` fully readable.

**Remedy:** check `adb root` before believing any "not root" conclusion:

```powershell
adb -s <serial> root
adb -s <serial> wait-for-device      # adbd restarts; the serial goes offline briefly
adb -s <serial> shell id             # uid=0(root) means you have root
```
Other emulator aliases (the same VM on other ports) also go offline for a few
seconds and need `wait-for-device` again.

**Verify:** `adb shell id` reports `uid=0`, and `pull` of a file under
`/data/data/com.stremio.one/shared_prefs/` succeeds.

**Do not over-correct afterwards:** having root does not make hand-writing app
storage the right approach. See `platform-notes.md` → *Injection is not always the
right tool*; for cloud-synced clients (Nuvio Proto DataStore with a CRC tail,
Stremio profile re-synced from the account) the app's own sync path is correct and
the on-disk file is the evidence, not the method.

### E-EMU-SPOOFED-MODEL - the device is not what it claims

**Signature:** `ro.product.model` returns a plausible handset or TV model
(`SM-F946B`, `SM-F946B` with `ro.hardware=Samsung`), but the device answers on
`127.0.0.1` and behaves like an emulator.

**Cause:** Emulators spoof the whole build fingerprint so apps believe they are on real
hardware. on emulators, `ro.product.model`, `ro.product.brand`, `ro.product.manufacturer`
and `ro.hardware` are all copied from the chosen profile. The fingerprint
(`Samsung/q5q/q5q:12/V417IR/669:user/release-keys`) keeps the emulator's real device
name, `q5q`, in the middle.

**Remedy:** Identify by properties the guest cannot fake:

```powershell
# ABI first: x86_64 on an Intel host is an emulator, never a phone
adb shell getprop ro.product.cpu.abilist

# hypervisor fingerprint
adb shell getprop ro.build.hv.platform      # "vbox" = VirtualBox = emulator lineage

# strongest tell on Windows: which host process owns the port
Get-NetTCPConnection -LocalPort 5555 -State Listen |
  Select-Object OwningProcess | ForEach-Object { Get-Process -Id $_.OwningProcess }
# the emulatorVMMHeadless.exe / HD-Player.exe / NemuPlayer.exe
```

**Verify:** the ABI list and the owning process agree on what the target is, before
you report the model to the user.

---

### E-EMU-DUPLICATE-SERIALS — the same instance answers on several ports

**Signature:** `adb devices -l` lists `emulator-5554`, `127.0.0.1:7555` and
`127.0.0.1:16384`, all with the same `model:` and different `transport_id`.

**Cause:** Emulators forward their ADB port on several interfaces. emulators in particular
answers on `5555`, `7555` and a per-instance `16384`. Connecting to more than one
creates duplicates of a single device.

**Remedy:** Keep one connection per instance. Check `transport_id` before assuming
you have two targets, disconnect the extras, and pin the survivor:

```powershell
adb disconnect 127.0.0.1:7555
adb disconnect 127.0.0.1:16384
adb devices
# then use -s in every later command
adb -s emulator-5554 shell ...
```

**Verify:** one row per physical instance, and every scripted command carries `-s`.

---

## APK acquisition and install

### E-INSTALL-ABI — wrong architecture

**Signature:**
```
Failure [INSTALL_FAILED_NO_MATCHING_ABIS: Failed to extract native libraries,
res=-113]
```

**Cause:** The APK bundles native code only for ABIs the device does not have.
The classic TV case: an `arm64-v8a`-only build onto a 2nd-gen Fire TV Stick, which
is `armeabi-v7a` only. The classic emulator case: an ARM-only APK onto x86_64.

**Remedy:** Re-download the variant matching the device. Confirm first:
```powershell
.\scripts\adb.ps1 -Action prop -Prop ro.product.cpu.abilist
.\scripts\apk-verify.ps1 -Path .\cache\apks\app.apk    # check the ABIs column
```
Prefer the device's first ABI entry. Fall back to a `universal` build only if the
publisher ships one.

You can also let the verifier make the call for you — it fails before you install:

```powershell
.\scripts\apk-verify.ps1 -Path .\cache\apks -ExpectAbi x86_64,x86
```

**Verify:** `install.ps1` reports `Success`, and `verify.ps1` reports `PASS`.

---

### E-INSTALL-SDK — the APK needs a newer Android

**Signature:** `Failure [INSTALL_FAILED_OLDER_SDK: ... requires newer sdk version
#<N> ...]`

**Cause:** The APK's `minSdkVersion` is above the device's SDK level. This is a
hard floor: no flag, no repackaging, and no "compatibility mode" gets around it.
Common on a TV box still on Android 9 being offered a build that requires 11.

**Remedy:** Either install an older release of the app that still supports the
device, or accept that this app cannot run there. Do **not** rebuild the APK with a
lowered `minSdk` — an APK you rebuilt yourself is one you cannot verify, and any
signature-bearing feature will break.

Confirm the pair before promising anything:

```powershell
.\scripts\adb.ps1 -Action prop -Prop ro.build.version.sdk
.\scripts\apk-verify.ps1 -Path .\cache\apks\app.apk    # MinSdk column
```

**Verify:** `apk-verify.ps1`'s `MinSdk` is less than or equal to the device SDK.

---

### E-INSTALL-VERIFY — the firmware refuses sideloads

**Signature:** `Failure [INSTALL_FAILED_VERIFICATION_FAILURE]`

**Cause:** Package verification is enforcing a policy the APK does not satisfy.
Three distinct situations produce the same string:

1. The device has a **verifier** (`com.google.android.packageinstaller` /
   vendor equivalent) that rejects the package. `adb install` is subject to it.
2. The firmware blocks **all** third-party installs, which some TVs do when the
   package declares a sensitive category — notably `android.intent.category.HOME`
   when it lacks the manufacturer's signature.
3. An MDM or device-owner policy on a managed device.

**Remedy:** Distinguish the cases before trying anything destructive.

```powershell
# Is a verifier installed and active?
adb shell "settings get global package_verifier_enable"   # 1 = on
adb shell "pm list packages | grep -i verifier"
```

- Case 1: temporarily disabling the verifier is a **root** operation on most
  builds. If there is no root, this is not fixable from ADB — say so.
- Case 2: this is a firmware restriction, not a configuration problem. The
  launcher half of the job is impossible on that device; the debloat half may
  still work.
- Case 3: escalate to whoever manages the device.

**Verify:** if the install now succeeds, it must still pass `verify.ps1`. An
install that succeeds but cannot launch is not a fix.

**Do not** retry the same `adb install` repeatedly, and do not switch to a
third-party mirror hoping a differently-signed copy behaves.

---

### E-INSTALL-STALL — `adb install` hangs (Android 14)

**Signature:** the command produces `Performing Streamed Install` and then never
returns. No failure text, no exit, indefinitely.

**Cause:** Android 14 added a confirmation path where the package installer waits
for an on-screen prompt. Over ADB there is nobody to tap it, so the streamed
install sits open. It looks like a slow transfer and is not one.

**Remedy:** Bypass the streaming path entirely — push, then install over the shell:

```powershell
adb push app.apk /data/local/tmp/app.apk
adb shell "pm install -r -g /data/local/tmp/app.apk"
adb shell "rm -f /data/local/tmp/app.apk"
```

`install.ps1` does this automatically: it applies `-InstallTimeout` (default 180
seconds) and falls back to the `pm install` path when the process has not exited.
The `Method` column in its output tells you which path was used.

**Verify:** install returns `Success` **and** `verify.ps1` reports `PASS`.

---

### E-INSTALL-STORAGE — the device is full

**Signature:** `Failure [INSTALL_FAILED_INSUFFICIENT_STORAGE]`

**Cause:** Not enough free space on `/data`. Large browsers (Brave is ~388 MB,
Cromite ~334 MB) are the usual culprits on a box with a small partition.

**Remedy:** Check before installing rather than after:

```powershell
adb shell "df -h /data"
```

Free space by uninstalling something the user does not need, or install the
smaller equivalent (Cromite instead of Brave — same engine class, a third of the
download). Do not clear another app's data without asking.

**Verify:** `df -h /data` shows headroom after the install, and `verify.ps1`
passes.

---

### E-INSTALL-DOWN — version downgrade

**Signature:** `Failure [INSTALL_FAILED_VERSION_DOWNGRADE]`

**Cause:** A newer build of the same package is already installed. A beta channel
install is a common trap: the user asks for "the latest version from GitHub", the
latest *release* is a stable tag, and the device already has a **prerelease with a
higher versionCode**. GitHub's "latest" is not the same as "highest versionCode".

Measured: Nuvio `1.1.1` (stable, versionCode **1081**) against an installed
`1.2.0-beta.4` (prerelease, versionCode **1083**). The stable release is lower.

**What does not work on Android 9:**

| Attempt | Result |
|---|---|
| `adb install -r` | `INSTALL_FAILED_VERSION_DOWNGRADE` |
| `adb install -d -r` | same — `-d` relaxes debugging checks, not the version guard |
| `pm install -r -g -d --downgrade` | `IllegalArgumentException: Unknown option --downgrade` — the flag landed in Android 10 |

**Remedy, in order:**

1. **Prefer a newer or equal versionCode.** Ask the user which they want when the
   stable release is older than the installed beta — "latest stable" and "latest
   build" are different requests.
2. **On Android 10+**, `adb install -d` does permit a downgrade when the signature
   matches.
3. **On Android 9 with root**, uninstall + install + restore the data:

```powershell
adb shell "am force-stop <pkg>"
adb shell "su -c 'cd /data/data && tar czf /data/local/tmp/pkg.tgz <pkg>'"
adb pull /data/local/tmp/pkg.tgz .\cache\pkg-data-backup.tgz
adb uninstall <pkg>
adb install -g .\cache\app.apk
# the Android uid changes on reinstall: restore ownership or the app reads nothing
adb shell "su -c 'rm -rf /data/local/tmp/r && mkdir -p /data/local/tmp/r && tar xzf /data/local/tmp/pkg.tgz -C /data/local/tmp/r'"
adb shell "su -c 'cp -rf /data/local/tmp/r/<pkg>/. /data/data/<pkg>/ && chown -R u0_a<newuid>:u0_a<newuid> /data/data/<pkg> && restorecon -R /data/data/<pkg>'"
```

The `chown` is not optional. Measured: the uid went from `u0_a96` to `u0_a99` across
the reinstall; without reassigning, the restored session file exists but is
unreadable and the app silently starts signed out. Read the new uid from
`dumpsys package <pkg> | grep userId=`.

**Verify:** three levels — `dumpsys package` shows the intended `versionName`; the
app opens **signed in** with its data intact; and it renders real content (a
screenshot is enough here, `uiautomator dump` often returns `null root node` while
a player is drawing).

---

### E-INSTALL-EXIST — signature mismatch

**Signature:** `Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: Package ... signatures do not match]`

**Cause:** An existing install was signed by a different key (for example, an
F-Droid build versus a GitHub build of the same app).

**Remedy:** Uninstall the existing copy, then install. Warn the user this wipes
app data.

---

## App launch

### E-SCREENCAP-CORRUPT — the PNG arrives unreadable

**Signature:** the file exists and has a size, but every image viewer and every agent
image reader reports it as corrupt or unsupported.

**Cause:** `adb shell screencap -p > file.png` on Windows passes the PNG bytes through
the shell, which translates `LF` into `CRLF` and destroys the binary stream.

**Remedy:** Use `exec-out`, which bypasses the shell and streams the raw bytes:

```powershell
adb exec-out screencap -p > shot.png
```

Never use `adb shell screencap -p > shot.png` on Windows.

**Verify:** the reader opens the image and the content matches `mCurrentFocus`.

---

### E-FOCUS-ELSEWHERE — `monkey` reports injected, but another app is on top

**Signature:** `Events injected: 1`, yet `mCurrentFocus` names the launcher, a
different app, or a previous game rather than the one just launched.

**Cause:** Two common paths. A tap landed on the launcher because the target app had
already been backgrounded, or a `BACK` keyevent dismissed the target and the
previously resumed app took the foreground. `monkey` reporting success only means it
fired the intent.

**Remedy:** Always read the foreground before and after:

```powershell
adb shell "dumpsys window | grep -m1 mCurrentFocus"
adb shell "monkey -p <pkg> -c android.intent.category.LAUNCHER 1"
Start-Sleep -Seconds 8
adb shell "dumpsys window | grep -m1 mCurrentFocus"
adb exec-out screencap -p > shot.png
```

Force-stop competing apps first if the device has several installed:

```powershell
adb shell "am force-stop <other.pkg>; am force-stop <another.pkg>"
```

**Verify:** `mCurrentFocus` contains the intended package, and the screenshot shows it.

> `Failed to write while dumping service window: Broken pipe` is normal output when
> `dumpsys` is truncated by `grep -m1`. It is not a failure.

---

### E-APP-NO-LAUNCHER — activity not found

**Signature:**
```
Error type 3
Error: Activity class {com.example.app/com.example.app.MainActivity} does not exist.
```

**Cause:** The app does not declare a standard `MAIN`/`LAUNCHER` intent filter, so
guessing `<pkg>/.MainActivity` fails. Observed with F-Droid (`org.fdroid.IconActivity`)
and file managers (`...filelist.FileListActivity`).

**Remedy:** Never hardcode. Resolve it:
```powershell
.\adb.ps1 -Action shell -Command "cmd package resolve-activity --brief -c android.intent.category.LAUNCHER com.example.app"
```
Then start the resolved component. `verify.ps1` does this automatically.

**Verify:** `Status: ok`.

---

### E-APP-INVISIBLE-ON-TV — installed, runs, but never appears on the TV launcher

**Signature:** `pm list packages` shows the package, `resolve-activity` with
`LAUNCHER` resolves, but the app is absent from the TV home screen and from
`cmd package query-activities -a android.intent.action.MAIN -c android.intent.category.LEANBACK_LAUNCHER`.

**Cause:** An Android TV launcher builds its grid from
`CATEGORY_LEANBACK_LAUNCHER`. An app that declares only `CATEGORY_LAUNCHER` is a
phone app: perfectly functional, and invisible on a TV. This is not a failed
install, and no amount of reinstalling changes it.

Measured examples: **Bare** and **SimpMusic** declare only `LAUNCHER`. **NewPipe**,
**PipePipe**, **TubeHaus**, **Musike**, **Kodi**, **F-Droid**, **Nuvio** and both
launchers declare both.

**Diagnose before installing, not after:**
```powershell
# from the APK, no device needed
aapt dump xmltree <app>.apk AndroidManifest.xml | Select-String 'LEANBACK_LAUNCHER'

# on a device that already has it
.\adb.ps1 -Action shell -Command "cmd package resolve-activity --brief -c android.intent.category.LEANBACK_LAUNCHER <pkg>"
```
An empty result on the second command is the confirmation.

**Remedy:** Do not fight the launcher filter. Three honest options, in order:

1. **Use a launcher that can surface any installed app** — `couch-tv` with
   `home.show_packages`, or Projectivy. They build their own grid and are not bound
   to `LEANBACK_LAUNCHER`.
2. **Sideload a TV-aware build** when the project publishes one (Nuvio ships a
   separate TV APK; the mobile one is phone-only).
3. **Say it plainly**: the app works on the TV but must be started from a launcher
   that lists all apps, or over ADB. Do not imply the install failed.

**Verify:** the app is either visible on the TV home screen, or the user has been
told exactly why it is not and how they will open it.

---

### E-APP-CRASH — starts then dies

**Signature:** non-empty output from `adb logcat -d -b crash`, containing the package.

**Cause:** Any of many. Read the top of the crash buffer, not the bottom — the
first frames name the throwing class.

**Remedy:** Capture `logcat -d -b crash` and identify the first
`java.lang.*Exception` line. Common root causes on emulators are missing native
libraries for the ABI and GPU rendering issues.

**Verify:** `verify.ps1` reports `verdict: PASS` (it checks the crash buffer along the way).

---

### E-APP-BLANK-SCREEN — renders nothing but is alive

**Symptom:** `screencap` returns an all-white or all-black PNG, yet the process is
running.

**Cause:** Usually a capture-path problem rather than an app problem. Seen on
emulators with GPU acceleration, and on some TVs where the surface is composited by
hardware the capture path cannot read.

**Remedy:** Do not trust `screencap` alone. Use the accessibility tree instead:
```powershell
.\scripts\adb.ps1 -Action shell -Command "uiautomator dump /sdcard/ui.xml"
.\scripts\adb.ps1 -Action shell -Command "cat /sdcard/ui.xml"
```
This reveals the real on-screen text and is also what you need for automation.

On a TV, the faster and more reliable check is to ask the user: *"Do you see the
app on screen right now?"* They have the remote; use them.

**Verify:** the dumped XML contains the expected labels.

---

## Cloud-synced client: settings

### E-SETTINGS-NOT-JSONOBJECT — blob rejected

**Signature:**
```
E ProfileSettingsSyncService: Failed to pull profile settings blob
E ProfileSettingsSyncService: java.lang.IllegalArgumentException: Element class dd.f is not a JsonObject
E StartupSyncService: Failed to pull profile settings blob, keeping local settings
```

**Cause:** The settings blob is a map of feature → **object**. Writing an empty
array `[]` (or a bare string) for any feature breaks the deserialiser. Python's
`{}` vs `[]` distinction matters: `[]` serialises to a JSON array.

**Remedy:** Every value under `features` must be a JSON object. Audit before push:
```python
bad = [(k, type(v).__name__) for k, v in blob["features"].items() if not isinstance(v, dict)]
assert not bad, bad
```

**Verify:** no `not a JsonObject` in logcat, and the device's DataStore file grows
beyond its default size.

---

### E-SETTINGS-REVERTED — server has the value, device does not

**Symptom:** The settings API returns your values, but the app's local DataStore
file still holds defaults.

**Cause:** Two independent mechanisms:
1. The app wrote its empty local defaults **upward** during boot, overwriting the
   server. Look for a fresh `updated_at` on the blob you did not cause.
2. The app caches per-feature preference files and only rewrites them through its
   own UI path. Writing the file directly while the process is alive is lost on
   exit (see E-PREFS-LIVE-WRITE).

**Remedy:**
- Push while the app is **force-stopped**, then start it **once** and re-read.
- Do not push a second time after the app has booted; it now owns the blob.
- If the app refuses to re-pull, delete its sync bookkeeping file (for one
  implementation this was `startup_sync_state.preferences_pb`) so the next boot
  performs a full pull.

**Verify:** read the device-side store, not just the API. Values must appear there.

---

### E-PREFS-LIVE-WRITE — your edit vanishes

**Symptom:** You push a preferences XML, verify it landed, start the app, and the
file reverts to its previous contents.

**Cause:** Android keeps `SharedPreferences` in memory per process. When the
process exits it flushes its cached copy, discarding your external edit.

**Remedy:** Force-stop, confirm `pidof <pkg>` is empty, **then** write. Use
`app-prefs.ps1 -Action write`, which enforces this. Restart the app once so it
loads your value.

**Verify:** re-read the file after a full stop/start cycle.

---

### E-PREFS-WRONG-OWNER — app loses readability

**Symptom:** After a manual write the app starts with defaults, or logs a
permission error.

**Cause:** Pushing a file into `/data/data/<pkg>/shared_prefs` lands it owned by
the shell/root user. The app runs as `u0_aNN` and cannot read it.

**Remedy:**
```bash
chown u0_aNN:u0_aNN <file>   # NN from: dumpsys package <pkg> | grep userId=
chmod 660 <file>
```
`app-prefs.ps1` derives the uid and applies both automatically.

---

## Cloud-synced client: accounts

### E-AUTH-429 — login rate limited

**Signature:** HTTP `429` with body `Too many requests` from
`POST /auth/v1/token?grant_type=password`.

**Cause:** Repeated password grants trip the provider's throttle. Retrying
immediately makes it worse; the window can be minutes.

**Remedy:** Do not hammer it. Options, in order:
1. Ask the user to sign in through the app UI once — the app persists a session
   the operator can then reuse.
2. Use `grant_type=refresh_token` with an existing refresh token. This is usually
   **not** throttled and returns a fresh access token.
3. Wait out the window.

**Verify:** `GET /auth/v1/user` returns `200` with the expected `id`.

---

### E-AUTH-SESSION-SCHEMA — injected session ignored

**Signature:**
```
E Supabase-Auth: at io.github.jan.supabase.auth.user.UserInfo$$serializer.deserialize
E Supabase-Auth: at io.github.jan.supabase.auth.SettingsSessionManager.loadSession
```
followed by the app showing a signed-out screen.

**Cause:** The session blob must match the SDK's **full** user schema. A token
response from the refresh endpoint omits ~12 optional fields
(`action_link`, `banned_until`, `factors`, `invited_at`, `is_sso_user`,
`new_email`, `new_phone`, `*_sent_at`, `deleted_at`). Deserialisation throws and
the app discards the session.

**Remedy:** Do not hand-assemble the session. Capture a session the app itself
wrote once, use it as the template, and swap only `access_token`, `refresh_token`,
`expires_in`, `expiresAt`. Keep the template's full `user` object.

**Verify:** the app opens straight to its home screen; no `loadSession` exception.

---

## AIOStreams and AIOMetadata

Configuration traps that look like "the addon is broken". See
[`aiostreams-aiometadata`](../skills/aiostreams-aiometadata/SKILL.md) for the full
setup, [`aiostreams-aiometadata-procedure.md`](aiostreams-aiometadata-procedure.md)
for a verified end-to-end run, and use the statistics stream below to tell these
apart instead of guessing.

### E-AIO-INSTANCE-P2P — every addon succeeds, zero streams remain

**Signature:** Scrape rows report success with high counts, then one removal row
swallows all of them:

```
[Comet p2p] Scrape Summary      Streams: 71
[TorrentsDB p2p] Scrape Summary Streams: 760
Removal Reasons
  The following stream types have been disabled by the instance owner.
  Disabled Stream Types (933)   932x p2p   1x http
```

**Cause:** The **instance**, not the configuration, forbids the stream type
(`DISABLED_STREAM_TYPES`). Addons that only return P2P contribute nothing. Some
public instances force P2P, HTTP and Live off; they are not interchangeable.

**Remedy:** Either enable a debrid service so the same addons return debrid streams,
or move the configuration to an instance that permits P2P. Changing filters will not
help - the drop happens after filtering.

**Verify:** Re-query and confirm the removal row is gone and results are non-zero.

---

### E-AIO-PRESET-DISABLED — creation rejected because the instance forbids a preset

**Signature:**
```
USER_INVALID_CONFIG  Addon Torrentio TB is disabled: Private instances only
```

**Cause:** the preset exists in `GET /api/v1/status` but carries a `DISABLED` block on
that instance. `aiostreams.elfhosted.com` blocks `torrentio`;
`aiostreams.fortheweak.cloud` 2.38.1 allows it.

**Remedy:** read `data.settings.presets[].DISABLED` before building the config, then
drop the disabled preset or move to an instance that serves it. Measured on
`tt33764258`: 6 Latino releases on the restricted instance vs 35 on the permissive one.

**Verify:** creation returns `uuid` + `encryptedPassword`, and a real title returns
non-zero streams.

---

### E-AIO-4K-SIZE — 4K results vanish, lower resolutions survive

**Signature:**
```
Removal Reasons
  Size (302)   302x > 20 GB
```

**Cause:** A global size ceiling inherited from a shared template. 4K remuxes
routinely exceed 60 GB, so a 20 GB cap removes essentially every 4K stream while
1080p passes - which reads as "4K is broken".

**Remedy:** Raise `size.global` and set per-resolution ceilings; see the size shape in
the skill. Leave `excludedQualities` to `CAM`/`TS`/`TC`/`SCR` rather than requiring
BluRay/WEB-DL, which would drop `HDRip`/`DVDRip`/`HDTV` - much of the Latino catalog.

**Verify:** The `Size` removal row shrinks or disappears and 2160p entries appear.

---

### E-AIO-PIN-DEFEATS-SORT — language ranking ignored

**Signature:** No error. Streams exist and are correct, but Latin results sit at
arbitrary positions (9, 14, 98) while the sort shows `language` first.

**Cause:** The addon has `pinPosition: "top"` (or `bottom`). A pinned addon's
results are placed at that end, bypassing every sort criterion.

**Remedy:** Remove the `pinPosition` key. Do **not** set it to `null` - the server
rejects that:
```
Option pinPosition must be a string, got object
```

**Verify:** Query a known title and confirm the first N results are in the target
language, not merely that results exist.

---

### E-AIO-INVALID-ENUM - config rejected with a list of options

**Signature:** `POST /api/v1/user` fails with
```
USER_INVALID_CONFIG
preferredAudioTags.0: Invalid option: expected one of "Atmos"|"DD+"|"DD"|...
preferredStreamTypes.0: Invalid option: expected one of "p2p"|"live"|...|"debrid"|...
proxy.id: Invalid option: expected one of "builtin"|"stremthru"|"mediaflow"
```

**Cause:** Invented values. Typical offenders: `Latino` as an audio tag (it belongs
in `preferredLanguages`), `x265`/`x264` as encoders (the enum uses `HEVC`/`AVC`),
`cached` as a stream type (the enum has `debrid`), and `none` as a proxy id (no such
member).

Note that `Latino` **is** a valid member of `LANGUAGES` (alongside `Dual Audio`,
`Dubbed`, `Multi`, `Original`, `Unknown`) — it is only invalid as an *audio tag*.

**Remedy:** Read the enum from the instance or the source and use the exact strings.
To disable a proxy set `enabled: false` and leave `id` untouched.

**Verify:** The write returns success and a subsequent `GET` returns the same values.

---

### E-AIO-FILTERS-KEY — filters saved with 204 but never applied

**Signature:** no error at all. The write returns `200`/`204`, then `GET ?raw=true`
shows `preferredLanguages`, `requiredLanguages` and `rankedRegexPatterns` **absent**.

**Cause:** those are top-level `UserData` fields (`FILTER_FIELDS`), not members of a
`filters` object. `{"filters": { ... }}` is accepted and silently stripped.

**Remedy:** put `requiredLanguages`, `preferredLanguages` and `rankedRegexPatterns`
at the config root, next to `sortCriteria`.

**Verify:** read back and confirm the fields exist; then measure the **position** of
the first target-language result (167 vs 1 in the measured case).

---

### E-AIO-REGEX-DENIED — regex patterns refused by the instance

**Signature:**
```
USER_INVALID_CONFIG  You do not have permission to use regex filters, please remove them from your config
```

**Cause:** public instances gate `rankedRegexPatterns` to trusted users.

**Remedy:** drop the patterns and rank by language instead:
`sortCriteria.global = [streamExpressionScore, language, cached, resolution]` with
`preferredLanguages: ["Latino"]`.

**Verify:** the first result is a Latino release (measured: an `Español Latino` 2160p
remux at position 1).

---

### E-AIO-PCRE-REGEX - a ranked pattern is rejected as an invalid group

**Signature:**
```
Invalid regex: (?i)\b(latino|...)\b: Invalid regular expression:
/(?i)\b(latino|...)\b/: Invalid group
```

**Cause:** The regex engine is **JavaScript**, so PCRE-only constructs — inline flags
`(?i)`, named groups `(?<name>…)`, lookbehind in older runtimes — do not compile.

**Remedy:** Express case-insensitivity with character classes:
`[Ll][Aa][Tt][Ii][Nn][Oo]` (or `(l|L)(a|A)…`). Same for any other flag you wanted.

**Verify:** The `PUT` returns success, and re-reading `rankedRegexPatterns` shows the
pattern stored.

---

### E-AIO-RATE-LIMITED - writes stop being accepted

**Signature:**
```
{"code":"RATE_LIMIT_EXCEEDED","message":"Too many requests from this IP, please try again later."}
```

**Cause:** Several `POST`/`PUT`/`GET` in quick succession. Each retry extends the
window; the `GET` that would confirm your write is refused too, which makes it look
as if the write failed.

**Remedy:** Wait at least 60 seconds and retry **once**. Do not poll in a loop. If you
need several edits, batch them into a single `PUT` (it is a full replacement anyway).

**Verify:** The retry returns `204`/`200`, and a `GET ?raw=true` returns the values.

---

### E-AIO-DEAD-ADDON — creation fails on one addon

**Signature:** Either a named rejection or a fetch failure:
```
AIO Subtitle has been removed: Addon is no longer hosted.
Failed to fetch manifest for <name>: fetch failed
```

**Cause:** Config creation **validates every addon manifest synchronously**. A
retired addon or a dead domain fails the entire write. Domains expire silently - a
template from months ago can carry addons whose DNS no longer resolves.

**Remedy:** Fetch each `manifestUrl` before adopting a template, and remove the ones
that do not answer. Retired addons cannot be revived by configuration. Re-save once
the failing entry is gone.

**Verify:** `POST` succeeds; re-fetch the manifest and count addons.

---

### E-AIO-META-FANART — config rejected for a missing art key

**Signature:**
```
{ "error": "Missing required API keys: fanart", "missingKeys": ["fanart"] }
```

**Cause:** An art provider is set to `fanart`. Selecting it makes `apiKeys.fanart`
**required**, with no instance-level fallback, whereas `tmdb` is only required when
the instance has no built-in key.

**Remedy:** Either supply a Fanart key or point `logo` at `tmdb`/`tvdb`.

**Verify:** Save returns `200` and the install URL responds.

---

### E-AIO-DEBRID-COOLDOWN — credentials valid, uncached streams fail

**Signature:** Provider validation returns `200` but playback of non-cached results
fails, and the removal report shows `Excluded Uncached` when the cached-only policy
is on.

**Cause:** The account is in cooldown. The API reports valid credentials together
with `cooldown_until`, which nothing in the playback path surfaces.

**Remedy:** Restrict to cached while the block lasts
(`excludeUncachedFromServices: ["torbox"]`) and lift it afterwards. Read
`premium_expires_at` too - an expired plan behaves the same way.

**Verify:** Re-query a popular title and confirm cached results are returned.

---

### E-AIO-MISSING-REQUIRED - creation rejected before any addon is fetched

**Signature:**
```
USER_INVALID_CONFIG
formatter: Invalid input: expected object, received undefined
presets:   Invalid input: expected array, received undefined
```

**Cause:** A hand-built config. `formatter` and `presets` are mandatory members of
`UserDataSchema`, so a config that only sets filters and services never parses.
`presets: []` passes validation and is worse: it saves cleanly, the manifest answers
`200`, and every title returns **zero streams** because no addon contributes any.

**Remedy:** Send `formatter: { "id": "<one of gdrive|prism|tamtaro|lightgdrive|minimalisticgdrive|torrentio|torbox|custom>" }`
and at least one preset. A preset's `type` is the `ID` from
`GET /api/v1/status` → `data.settings.presets[].ID`, not its display name.

**Verify:** Re-read with `GET /api/v1/user?raw=true` and confirm `presets` is
non-empty, then query a real title and count streams.

---

### E-AIO-CLIENT-CACHE - server has the addons, the device does not

**Signature:** `GET /api/v1/user` returns the new addon list, while the client's own
profile store still holds the old one. On Stremio Android:

```xml
<string name="profile">{"auth":{...},"addons":[{...Cinemeta...}]}</string>
```

The array is complete and old — no trace of the addons the server reports.

**Cause:** The client persists the profile to disk and, unlike a plain Android app,
does not re-fetch the addon collection on launch. `am force-stop` plus a relaunch is
**not** sufficient; the stale array is reused as-is.

**Remedy:** Write the profile directly, with the app dead:

```
force-stop → pidof must be empty → pull core.xml (backup)
→ HTML-decode → parse <string name="profile"> → JSON.parse
→ prepend { transportUrl, transportName, manifest } → compact JSON
→ HTML-encode → replace the <string> content → re-parse to assert the count
→ push, cp, chown u0_a<uid>:u0_a<uid>, chmod 660
→ am start, pull again, assert no revert
```

Never write while the process is alive: Android flushes its in-memory
`SharedPreferences` over your edit on exit.

**Verify:** Three levels, because the first two can pass while the client still
ignores the list — addon count in `core.xml` after boot, the addons tab in the UI,
and a real title showing the new provider.

---

### E-NUVIO-RPC-NOT-FOUND - the RPC body arrived as a string

**Signature:**
```json
{"code":"PGRST202","message":"Could not find the function
 public.sync_pull_collections({\"p_profile_id\":1}) in the schema cache",
 "hint":"Perhaps you meant to call the function public.sync_pull_collections(p_profile_id)"}
```

**Cause:** The request went out without `Content-Type: application/json`, so PostgREST
received the body as text and could not match it to the function's argument list. The
message points at the function signature, which is the wrong place to look.

**Remedy:** Add `'Content-Type' = 'application/json'` to the headers on every
`/rest/v1/rpc/*` call. In PowerShell that is an explicit hashtable entry; passing a
JSON string as `-Body` alone is not enough.

**Verify:** The RPC answers `200` (read) or `204` (write) instead of `PGRST202`.

---

### E-NUVIO-PIN-ALL - every collection is pinned, so none is first

**Signature:** No error. The home screen shows collections in an order the user did
not intend, and the collection they wanted first is buried.

**Cause:** `pinToTop` is a per-collection boolean meaning "pin to top of home
screen", and a curated pack can ship **every** collection with it set to `true`.
When all are pinned, the pin carries no information and insertion order wins.

**Remedy:** Set `pinToTop: true` on exactly one collection and `false` on the rest,
and reorder the array so that one is index 0. Adding an incremental `sortOrder`
field per collection makes the intent explicit.

**Verify:** Read the blob back and confirm exactly one `pinToTop: true`, at index 0.

---

### E-NUVIO-SETTINGS-NOT-OBJECT - a feature value that is not an object

**Signature:** the profile settings blob is written but the app keeps its defaults,
and logcat shows `Element class … is not a JsonObject`.

**Cause:** Every value under `features` must be a JSON **object**
(`{"type": "...", "value": ...}`). Writing `[]` or a bare string for one feature
breaks the deserialiser for the whole blob, and the client silently falls back.

**Remedy:** Round-trip the existing blob (pull → mutate one key → push) rather than
authoring a skeleton, and audit before every push:

```powershell
$bad = @($settings.features.PSObject.Properties |
         Where-Object { $_.Value -isnot [pscustomobject] } | ForEach-Object { $_.Name })
if ($bad.Count) { throw "non-object values: $($bad -join ',')" }
```

**Verify:** `sync_pull_profile_settings_blob` returns the value you wrote, and the
client reflects it after a restart.

---

### E-NUVIO-SETTINGS-SHAPE - a settings feature saved in the wrong shape

**Signature:** The write returns `204`, `sync_pull_profile_settings_blob` returns the
value you sent, and the client still behaves as if nothing was set. On the device the
DataStore file stays at **0 bytes**:

```
-rw------- u0_a99 u0_a99 0 2026-11-29 21:58 stream_badge_settings.preferences_pb
```

**Cause:** Every feature inside `features` is a **map of DataStore key → `{type,value}`**,
not the nested object the vendor's own web client posts. Writing the nested form
(`"stream_badge_settings": { "rules": { … } }`) stores fine and is ignored on import:

```kotlin
// ProfileSettingsSyncService.importSettingsBlob
featureJson.forEach { (keyName, encodedValue) ->
    applyEncodedPreference(mutablePrefs, keyName, encodedValue)   // needs {type, value}
}
```

`applyEncodedPreference` reads `obj["type"]` and returns early when the JSON is
anything else, so a nested object is silently skipped — for every key.

**Remedy:** Write the flat form, using the real DataStore keys. For badges:

```json
"stream_badge_settings": {
  "stream_badge_rules":     { "type": "string",  "value": "<serialised JSON>" },
  "stream_badge_placement": { "type": "string",  "value": "BOTTOM" }
}
```

**Verify:** the DataStore file is no longer 0 bytes and contains the values, plus
`D ProfileSettingsSyncService: Applied remote profile settings blob for profile 1`
in logcat. A `204` and a matching pull-back prove nothing.

---

### E-NUVIO-BADGE-STORE-MOBILE — the badge file is not where the TV procedure says

**Signature:** the documented path is missing, so the install looks failed:
`ls /data/data/com.nuvio.app/files/datastore/` → `No such file or directory`.

**Cause:** package and store differ. TV (`com.nuvio.tv`) uses
`files/datastore/stream_badge_settings.preferences_pb`; mobile (`com.nuvio.app`) uses
`shared_prefs/nuvio_stream_badge_settings.xml` with `_1`-suffixed keys.

**Remedy:** check the installed package and find the real store:
`grep -rl "gist.githubusercontent" /data/data/<pkg>`.

**Verify:** the file is >200 KB and contains `stream_badge_rules`, `LAT` and
`cinecalidad`.

---

### E-NUVIO-BADGE-URL - badges imported from a page URL

**Signature:** The URL imports without error, or the field clears itself, and no
badges appear on any stream.

**Cause:** Two separate mistakes with the same symptom. A `github.com/…/blob/…`
URL returns HTML, not JSON. And Nuvio imports **at most 3** badge URLs; a fourth is
dropped.

**Remedy:** Use the `raw.githubusercontent.com` URL (or a gist `raw` URL). Keep at
most three sets.

**Verify:** The badge JSON parses, and a stream whose title contains a keyword from
`filters[].pattern` shows the corresponding label.

---

### E-NUVIO-BLOB-IGNORED — the blob has the value, the device does not

**Signature:** `sync_push_profile_settings_blob` → `204`; `sync_pull_profile_settings_blob`
returns the value; after `am force-stop` + relaunch the device store is still empty
(`nuvio_theme_settings.xml` → `<map />`, `debrid_enabled_1=false`).

**Cause:** the client applies a **whitelist** from the blob. Measured as applied:
`stream_badge_settings`, `experience_settings`, `player_settings.forceresume_1`.
Ignored: `theme_settings`, `debrid_settings`, the rest of `player_settings`,
`meta_screen_settings_payload`, `notifications_settings`. Writing those `shared_prefs`
by hand with root is also overwritten on launch.

**Remedy:** for the ignored domains the setting must be changed **in the app**; report
it as a manual step instead of marking it configured. There is no per-domain RPC
either: `sync_push_theme_settings`, `sync_push_debrid_settings`,
`sync_push_player_settings` and their peers answer `PGRST202`.

**Verify:** read the device DataStore after a relaunch, never the server.

---

### E-AIO-STATS-LEFT-ON - diagnostic rows shown to the user

**Signature:** The stream list opens with `Scrape Summary`, `Removal Reasons`,
`Pipeline Timing` and `Filter Breakdown` entries.

**Cause:** `statistics.enabled` and `hideErrorsForResources` were set during
diagnosis and never reverted.

**Remedy:** `statistics.enabled: false` and restore
`hideErrorsForResources: ["catalog","meta","subtitles"]`.

**Verify:** A stream query returns only real streams.

### E-AIO-ENCPW-TRANSCRIBED - `Invalid password` on a config you just created

**Signature:** The manifest URL answers with a single fake stream:
```json
{ "streams": [ { "name": "[?] AIOStreams",
                 "description": "Invalid password",
                 "streamData": { "type": "error" } } ] }
```
while `GET /api/v1/user?raw=true` with the same UUID and password succeeds.

**Cause:** the `encryptedPassword` was copied by hand from the `POST` response
(possibly truncated or misread) and pasted into the manifest URL. The password
itself is fine — proof is that Basic auth with `uuid:password` still returns
`userData`. `encryptedPassword` is exactly 122 base64url characters; a stored value
of the same **length** can still differ in content, so a length check is not
verification.

**Remedy:** re-read it from the API and rebuild the URL, never from a transcript:
```powershell
$pair = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("$uuid`:$pw"))
$enc  = (Invoke-RestMethod "$base/api/v1/user?raw=true" `
           -Headers @{ Authorization = "Basic $pair" }).data.encryptedPassword
$man  = "$base/stremio/$uuid/$enc"
```

**Verify:** `"$man/stream/movie/tt0133093.json"` returns thousands of streams and no
`type: "error"` entry.

### E-AUDIT-SUFFIX-FALSE-POSITIVE - a language audit reports missing Latin that is present

**Signature:** An audit script reports "0 latino" or a short list of "missed"
filenames for titles that the app clearly ranks with Latin first.

Two independent causes, both silent:

1. **Substring matching instead of the real regex.** `-like "*lat*"` matches
   `LatTeam` (a release group), `Flat`, and `ballata`. Searching for what a pattern
   misses must use the **same regex and the same engine** that will run it.
2. **Transliterating the character class.** The Latin pattern ends its class with
   `[._- ]`. In JavaScript (AIOStreams' engine) a trailing `-` is literal. In
   PowerShell `-match` the same class is a reversed range and throws
   `[x-y] range in reverse order`, so every filename fails to match and the audit
   reports zero latinos. Write the class as `[._ -]` in PowerShell, or keep the
   audit in JavaScript.

**Remedy:** run the audit in Node/JavaScript with `new RegExp(<exact config
pattern>)`, and assert against a trap list that must **not** match: `LatTeam`,
`Flat`, `ballata`, `Latvia`, `LATAM.Release`, `Latin.Audio`, `DUAL.5.1` (without
LAT).

**Verify:** the trap list all returns `false`, the marker list all returns `true`,
and the per-title "first Latin position" is a small number (measured: position 1 on
6 of 6 2026 titles), not "not found".

---

## Kodi

### E-KODI-PATH — cannot find the Kodi data dir

**Cause:** Kodi's userdata lives under app-specific external storage:
`/sdcard/Android/data/org.xbmc.kodi/files/.kodi`.

On Android 11+ scoped storage, plain `adb shell` may be **denied** access to
another app's external files directory even though it is nominally readable. This
affects most modern Google TV and Android TV builds.

**Remedy:** Locate it, do not assume:
```powershell
.\scripts\adb.ps1 -Action shell -Command "ls -d /sdcard/Android/data/org.xbmc.kodi/files/.kodi"
```
If the path is denied or absent:

1. Start Kodi once so it creates the tree.
2. If access is blocked by scoped storage, use Kodi's own **File manager** to add
   the source through the UI, or
3. Use Kodi's **Settings → Services → Control** plus a JSON-RPC call if you enabled
   it, or
4. Install the repo zip by pushing to `/sdcard/` and installing from Kodi's UI
   (Install from zip) — this needs no direct access to `.kodi`.

For most TV users, option 4 is the pragmatic path: push the zip to `/sdcard/`, then
have them install it from Kodi's own interface.

---

### E-KODI-SOURCES-LOCKED — sources.xml ignored

**Cause:** Kodi rewrites `userdata/sources.xml` on exit from its in-memory state.
Editing it while Kodi runs is lost (same class of bug as E-PREFS-LIVE-WRITE).

**Remedy:** Force-stop Kodi first, write the file, fix ownership to the Kodi uid,
then start Kodi.

**Verify:** In Kodi, File manager shows your source.

---

### E-KODI-WIZARD-DESTRUCTIVE — a repo wizard wrecked the setup

**Cause:** Many third-party repositories ship a "wizard" addon that, on first run,
replaces `guisettings.xml`, changes the skin, and uninstalls addons.

**Remedy:** Never run a wizard without explicit user consent. Prefer installing the
specific video addons and their declared dependencies directly from the
repository's `addons.xml`.

**Verify:** `guisettings.xml` mtime unchanged; the addon list grew only.

---

## Emulators

### E-EMU-SCREENCAP-WHITE — screenshot is pure white, the app is fine

**Signature:** `screencap -p` writes a ~10 KB PNG that is entirely white, while
`verify.ps1` still reports `renders: yes`.

**Cause:** emulator `screencap` misses hardware-composed layers (Jetpack Compose,
Gecko, video surfaces). Measured on MEmu / Android 9 at 1920×1080.

**Remedy:** use `uiautomator dump` for real text (returns `null root node` on Gecko
apps), or record and extract a frame:
`screenrecord --time-limit 2 --size 960x540` then `ffmpeg -frames:v 1`.

**Verify:** the extracted frame shows the app's UI, or the view tree contains its text.

---

### E-EMU-SAF-FOLDER — Lemuroid rejects the storage root

**Signature:** the folder picker shows *Can't use this folder — to protect your
privacy, choose another folder*, with **Use this folder** greyed out.

**Cause:** SAF refuses the storage root (`/sdcard`) as an app-specific working
directory. Lemuroid stores its scan database there, and Android will not grant that
scope to a subdirectory-less root.

**Remedy:** Create a real subdirectory on the device **before** opening the picker,
then select that subdirectory:

```powershell
adb shell "mkdir -p /sdcard/ROMs/snes /sdcard/ROMs/gba /sdcard/ROMs/gbc /sdcard/ROMs/gb"
```

The picker then offers `ROMs` and **Use this folder** becomes active.

**Verify:** the app scans and lists your ROMs with system and publisher identified.

---

### E-EMU-CORE-UNWRITABLE — a core pushed to `/sdcard` never loads

**Signature:** the `.so` file is present at the documented path, and the core still
fails to load. `logcat` shows a `dlopen` failure, or nothing at all.

**Cause:** Two independent blockers.
1. RetroArch's own `libretro_directory` is `/data/user/0/com.retroarch/cores/` —
   app-private, unreadable from the `shell` user. You cannot push into it.
2. Android mounts `/sdcard` **`noexec`**. Even after redirecting the directory to
   `/sdcard`, `dlopen` fails because the filesystem forbids executing from it.

**Remedy:** Use the app's own Core Downloader, or rely on the bundled cores. RetroArch
ships DoubleCherryGB, gpSP, mGBA, VBA Next, VBA-M, bsnes and snes9x variants in
`Load Core` with no download at all — which covers GB, GBC, GBA and SNES.

Confirm where it expects cores:

```powershell
adb shell "grep libretro_directory /sdcard/Android/data/com.retroarch/files/retroarch.cfg"
```

**Verify:** `Load Core` lists the core, and the title bar shows
`<version> - <core name>` instead of `<version> - No Core`.

---

### E-EMU-ROM-ARCHIVE — the ROM is in a format the emulator cannot open

**Signature:** a `.7z` file is present in the ROM folder but never appears in the
emulator's library.

**Cause:** Lemuroid reads loose ROMs and `.zip`, not `.7z`. RetroBat and similar
collections frequently store a large share of their library as `.7z`.

**Remedy:** Either extract the archives first, or stage only the natively readable
formats. Check what a collection actually contains before pushing gigabytes:

```powershell
Get-ChildItem "R:\RetroBat\roms\snes" -File | Group-Object Extension | Sort-Object Count -Descending
```

**Verify:** the file count in the app's library matches the count of readable files
you pushed.

---

## Launchers

### E-LAUNCH-NO-HOME — black screen after uninstalling a launcher

**Signature:** after `adb uninstall <launcher>`, `mCurrentFocus` is empty or the
device draws nothing; HOME does not respond.

**Cause:** The removed package was still the active **HOME** activity, so Android has
no launcher to draw. Installing a launcher registers it as a HOME candidate, and
`set-home-activity` made it the default; uninstalling it does not fall back
automatically on every build.

**Remedy:** Restore the original home **before** uninstalling — see
[`optional-launcher`](../skills/optional-launcher/SKILL.md) Step 7. If you are already
in this state, reinstall the removed launcher from the APK you kept, restore the
original, then uninstall again.

```powershell
adb install -r <launcher-you-removed>.apk
adb shell "cmd package set-home-activity <original.package>/<original.Activity>"
adb shell "cmd shortcut get-default-launcher"
```

**Verify:** `mCurrentFocus` names a launcher and the screenshot shows a home screen.

---

### E-LAUNCH-LISTENER-STUCK — the removed launcher still has notification access

**Signature:** `settings get secure enabled_notification_listeners` still lists a
package that `pm list packages` no longer reports, or that you already uninstalled.

**Cause:** `cmd notification disallow_listener` reports success and frequently does
not persist the change. The secure setting is the real source of truth.

**Remedy:** Read the setting, then remove the entry. If the removed launcher's
listener is the only value, clear the key:

```powershell
adb shell "settings get secure enabled_notification_listeners"
adb shell "settings delete secure enabled_notification_listeners"
```

If other apps legitimately hold access, rewrite the key with only their entries
rather than deleting it.

**Verify:** the setting no longer names the removed package.

---

## Verification discipline

Two rules that prevented false "done" reports:

1. **Server state is not device state.** Always read the device.
2. **An `am start` that returns `Status: ok` is necessary, not sufficient.** Check
   the crash buffer too.

If both agree, report success. If they disagree, the device is the truth.
