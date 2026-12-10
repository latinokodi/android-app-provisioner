# Platform Notes — Windows, macOS, Linux

The toolkit ships two script sets. Pick the one for the machine you are running
from; the device being configured is the same in every case.

| Host | Scripts | Shell |
|---|---|---|
| Windows 10/11 | `scripts/*.ps1` | PowerShell 5.1 or 7+ |
| macOS 11+ | `scripts/posix/*.sh` | bash 3.2 (system) or zsh |
| Linux | `scripts/posix/*.sh` | bash 4+ or zsh |

Both sets do the same things with the same flags. The reference documents and
workflows describe the PowerShell form; the POSIX form differs only in syntax.

---

## Windows

```powershell
.\scripts\adb.ps1 -Action setup
.\scripts\device-connect.ps1 -HostAddress 192.168.1.42
```

`adb.ps1 -Action setup` downloads Google's official platform-tools bundle and keeps
only `adb.exe`, `AdbWinApi.dll`, `AdbWinUsbApi.dll` and the licence/version files.

ADB keys live in `%USERPROFILE%\.android`.

### Windows caveats

| Issue | Handling |
|---|---|
| PowerShell blocks unsigned scripts | `Set-ExecutionPolicy -Scope Process Bypass`, per session only |
| Windows Firewall prompts on first connect | allow outbound; ADB is a client, not a listener |
| WSL2 host cannot reach the LAN device | run the scripts from Windows, not from inside WSL |
| `Invoke-WebRequest` progress bar slows downloads | the scripts set `$ProgressPreference='SilentlyContinue'` |

---

## macOS

```bash
./scripts/posix/adb.sh setup
./scripts/posix/device-connect.sh 192.168.1.42
```

Make the scripts executable once after checkout:

```bash
chmod +x scripts/posix/*.sh
```

ADB keys live in `~/.android`.

### macOS caveats

These are the ones that actually cost time:

| Issue | Handling |
|---|---|
| **Local Network privacy** blocks ADB | macOS may report `No route to host` even with the port open. Grant your terminal *System Settings → Privacy & Security → Local Network*, then rerun. If it still fails from a sandboxed terminal, run from Terminal.app directly. |
| Downloaded binaries are quarantined | `xattr -d com.apple.quarantine ./adb/adb*`. `adb.sh setup` does this automatically. |
| macOS needs sibling dylibs | the setup step copies every `*.dylib` from the bundle next to `adb`, not just the binary |
| system bash is 3.2 (2007) | the POSIX scripts avoid associative arrays, `${var,,}`, `mapfile`, and other bash-4 features |
| `nc` is unreliable for reachability | `nc` "No route to host" proves nothing due to Local Network privacy; only a refusal is meaningful. Use `adb connect` instead. |
| Apple Silicon vs Intel | Google ships one universal macOS bundle; no variant choice needed |

### If ADB cannot reach the TV from a sandboxed agent

A coding agent running in a restricted sandbox may be denied local network access
while the same command works in a normal terminal. Ask the user to run:

```bash
./scripts/posix/device-connect.sh <ip>
```

in their own terminal, then have them relay the result. Do not debug the sandbox.

---

## Linux

```bash
./scripts/posix/adb.sh setup
./scripts/posix/device-connect.sh 192.168.1.42
```

ADB keys live in `~/.android`.

### Linux caveats

| Issue | Handling |
|---|---|
| Debian/Ubuntu ship an old `adb` package | prefer the toolkit's own binary in `./adb`, or install the distro package and accept the version |
| **udev rules** needed for USB devices | only relevant for USB, not network ADB. For USB, add a rule under `/etc/udev/rules.d/51-android.rules` and reload with `udevadm control --reload-rules` |
| Wayland + some GPU stacks break emulators | irrelevant for network ADB to a TV |
| `unzip` may be missing | install it (`apt install unzip`, `dnf install unzip`, `pacman -S unzip`) |
| SELinux blocks nothing relevant here | network ADB is a regular outbound TCP connection |
| Running as root changes `~/.android` | keys end up under `/root/.android`, which then differ per user. Run as your normal user. |

### WSL2

WSL2 is a VM with NAT networking. It reaches the LAN fine, but:

- A TV on the same Wi-Fi as the Windows host is reachable from WSL2.
- If your WSL2 is routed through a corporate VPN, LAN discovery may fail.
- For the emulator case, a Windows-hosted emulator is **not** reachable at
  `127.0.0.1` from inside WSL2 — use the Windows host IP or run from Windows.

---

## POSIX script reference

| Script | Purpose |
|---|---|
| `adb.sh setup\|detect\|prop\|shell\|connect` | Minimal ADB install and device queries |
| `device-connect.sh <ip> [port]` | Network connect with state diagnosis |
| `device-connect.sh --discover` | mDNS lookup |
| `device-connect.sh --pair <ip> <port>` | Android 11+ wireless pairing (code from `$PAIR_CODE`) |
| `device-connect.sh --emulator <port>` | Opt-in emulator target |
| `apk-download.sh <url> <out> [sha256]` | Fetch and verify an APK |
| `apk-verify.sh <apk-or-dir>` | Package, version, SDK, ABI, SHA-256 (`EXPECT_ABI` gates it) |
| `install.sh <dir> [glob]` | Recursive batch install with per-app reporting |
| `verify.sh <pkg> [...]` | The five checks: installed, launched, focused, renders |
| `launch-verify.sh <pkg> [...]` | Narrower: resolve launcher, start, check crash buffer |
| `restore.sh [remove\|reinstall]` | Generate a reviewed uninstall / rebuild script |
| `app-prefs.sh <pkg> <list\|read\|write\|backup\|stop>` | Safe preference edits |
| `variables.sh init\|check\|show\|used\|path` | Scaffold and validate `VARIABLES.txt` |

## Environment variables (POSIX)

| Variable | Used by | Meaning |
|---|---|---|
| `SERIAL` | all device scripts | target device, when more than one is attached |
| `INSTALL_DIR` | `adb.sh setup` | where the minimal ADB goes (default `../adb`) |
| `ADB` | none — resolved automatically | — |
| `AAPT` | `apk-verify.sh` | explicit `aapt` path |
| `BACKUP_DIR` | `app-prefs.sh` | backup root (default `../backups`) |
| `VARIABLES_FILE` | `variables.sh` | path override (default `../VARIABLES.txt`) |
| `WAIT_SECONDS` | `verify.sh`, `launch-verify.sh` | settle time before the focus/render checks |
| `EXPECT_TEXT` | `verify.sh` | substring that must appear in the uiautomator dump |
| `EXPECT_VERSION` | `verify.sh` | versionName the package must report |
| `SKIP_SCREENSHOT` | `verify.sh` | set to `1` to skip the screenshot half |
| `SHOT_DIR` | `verify.sh` | screenshot directory |
| `PAIR_CODE` | `device-connect.sh --pair` | non-interactive pairing code |
| `MANIFEST` / `OUT` | `restore.sh` | manifest path / generated script path |
| `NO_GRANT` | `install.sh` | set to `1` to skip `-g` |
| `USER_AGENT` | `apk-download.sh` | override the request UA |

## Cross-platform notes that apply everywhere

- Port 5555 is plaintext. Turn ADB debugging off on the TV when you are done.
- Network ADB does not survive a reboot; reconnect each session.
- `pm clear` destroys the app's local session; the user must sign in again.
- Never write an app's preferences while its process is alive (see
  [`error-catalog.md`](error-catalog.md) → `E-PREFS-LIVE-WRITE`).

### An emulator's `screencap` can return a blank PNG while the app is fine

Measured on **MEmu / Android 9** (SDK 28, 1920×1080): `adb shell screencap -p` writes
a 10 KB **pure white** PNG for any app that composes through hardware (Jetpack
Compose, Gecko, surfaces). `verify.ps1` still reports `renders: yes`, so a screenshot
that is "saved" proves nothing. Two ways to see the truth:

```powershell
# 1) the view tree: real text, no pixels involved
adb shell "uiautomator dump /sdcard/ui.xml; cat /sdcard/ui.xml"
# (returns "null root node" for Gecko-based apps such as Iceraven)

# 2) a real frame: record 2 s and pull one frame out with ffmpeg
adb shell "screenrecord --time-limit 2 --size 960x540 /sdcard/s.mp4"
adb pull /sdcard/s.mp4 .
ffmpeg -y -i s.mp4 -frames:v 1 s.png
```

`screenrecord` goes through SurfaceFlinger and captures the actual composition;
`uiautomator` gives the accessible text. Use both before declaring an app broken or
a screen blank, and do not pass a white PNG off to the user as evidence.

## Emulators without root: what you cannot do

Measured on **MuMu Player 12** (Android 12 / SDK 32, spoofed `SM-F946B`, x86_64 with
`arm64-v8a` in the abilist).

**Emulator port aliases are one device, not three.** MuMu exposes the same VM on
`127.0.0.1:5555`, `:7555` and `:16384`. `adb devices -l` lists each, and all three
sockets are owned by `MuMuVMMHeadless.exe`. Confirm ownership from the host before
treating them as distinct targets:
```powershell
foreach ($p in 5555,7555,16384) {
  Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue |
    ForEach-Object { "$p <- " + (Get-Process -Id $_.OwningProcess).ProcessName }
}
```
Pick one serial and use it everywhere.

**`adb_enabled` can read `0` while ADB demonstrably works, and does not survive a
VM restart.** It returned `0` on a device `adb install` was actively installing to.
Set both:
```powershell
adb shell settings put global adb_enabled 1
adb shell settings put global development_settings_enabled 1
```

**`su` missing does not mean no root: try `adb root` first.** `adb shell su` does
not exist here, and before `adb root` the shell user is `uid=2000(shell)` and
`/data/data/<pkg>/shared_prefs/` answers `Permission denied`. That is **not** proof
the device is locked down. On MuMu Player 12 the very next command changes
everything:

```powershell
adb -s <serial> root          # silent on success; restarts adbd as root
adb -s <serial> wait-for-device
adb -s <serial> shell id      # uid=0(root) ... context=u:r:su:s0
```

Measured (`ro.debuggable=0`, `ro.secure=1`, no `su` binary in `/system/*/su`,
no Magisk at `/data/adb`), and root still worked — emulators flip adbd to root
regardless of the build props because they ship a debuggable adbd. **Order of
checks, cheapest first:** `adb root` → `id` → only then conclude anything about
root. Do not infer "no root" from a missing `su` binary.

Caveat: `adb root` restarts adbd, so every open serial goes offline for a few
seconds and any other connected emulator alias has to `wait-for-device` again.

With root, the §5.3 profile-injection path **does** apply, and
`pull`/`push`/`chown`/`chmod` on `/data/data/` work normally.

**Injection is not always the right tool — prefer the app's own sync.** Root gives
you the ability to write app storage, not the obligation. For any client that
keeps its state in the cloud with a per-profile contract (Nuvio: Supabase
`sync_push_addons`; Stremio: `addonCollectionSet`), writing the local store by
hand is the *worse* option:

| Store | Format | Why hand-editing loses |
|---|---|---|
| Stremio `shared_prefs/core.xml` | XML, JSON-escaped `<string name="profile">` | writable by hand, but the account re-syncs and overwrites it |
| Nuvio `files/datastore/addon_preferences.preferences_pb` | **Proto DataStore**, CRC-tail | a hand-written protobuf fails the checksum and the app resets the file |

Measured on Nuvio: pushing to the cloud and letting the app start wrote
`addon_preferences.preferences_pb` from 0 bytes to 997, with
`installed_addon_urls_ordered`, `installed_addon_enabled_states` and
`addon_user_set_names` all correct — no protobuf encoding was needed. The
device-side write is the *evidence*, not the *method*.

**No root consequences, only if `adb root` genuinely fails.** Then:

1. Publish the addons to the user's Stremio account with `addonCollectionSet`, then
   have them sign in again in the client. `pm clear` also works but destroys the
   local session.
2. Hand over both manifest URLs for manual installation via *Addons → Install from
   URL*.
3. Do **not** claim the profile was written. A non-root device cannot be verified at
   §5.3's "disk" level.

**Binaries pushed to `/data/local/tmp` do not survive a VM restart** and can be
reclaimed at any time. That is the correct home for a sidecar daemon such as
`TorrServer` (no root, no APK), but the start must be repeated after every boot:
```powershell
adb push TorrServer /data/local/tmp/TorrServer
adb shell "chmod 755 /data/local/tmp/TorrServer"
adb shell "nohup /data/local/tmp/TorrServer --port 8090 --path /data/local/tmp/tsdata > /data/local/tmp/ts.log 2>&1 &"
# verify, do not assume:
adb shell "netstat -tlnp | grep 8090"                                              # LISTEN
adb shell "curl -s -m 4 -o /dev/null -w '%{http_code}' http://127.0.0.1:8090/"     # 200
```
A sustained sidecar belongs in an APK or a `termux`-style service, not here. Say so
rather than implying the daemon is permanent.
