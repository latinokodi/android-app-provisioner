# Verification Checklist

Run this before telling anyone "done". It exists because a setup can look complete
from one side and be broken from the other.

## Principle

> **The device is the truth.** Server state and API responses are evidence, not
> conclusions.

---

## 1. Device layer

| Check | Command | Pass condition |
|---|---|---|
| Device visible | `.\adb.ps1 -Action detect` | state is `device`, not `unauthorized`/`offline` |
| Architecture known | `.\adb.ps1 -Action prop -Prop ro.product.cpu.abilist` | non-empty list |
| SDK level known | `.\adb.ps1 -Action prop -Prop ro.build.version.sdk` | numeric |
| Storage writable | `.\adb.ps1 -Action shell -Command "touch /sdcard/.probe && rm /sdcard/.probe"` | no error |

## 2. Install layer

| Check | Command | Pass condition |
|---|---|---|
| Packages present | `.\adb.ps1 -Action shell -Command "pm list packages -3"` | every intended package listed |
| Versions correct | `.\adb.ps1 -Action shell -Command "dumpsys package <pkg> \| grep versionName"` | matches the APK you meant |
| No stale duplicates | `pm list packages \| grep <vendor-prefix>` | no leftovers you forgot |

`-3` limits the listing to third-party packages, hiding the hundreds of system
apps that make the output unreadable.

## 3. Launch layer

| Check | Command | Pass condition |
|---|---|---|
| Installed, launched, focused, renders | `.\verify.ps1 -Package <pkg> -ExpectText <label>` | `verdict: PASS` |
| **Visible in the target's launcher** | `.\adb.ps1 -Action shell -Command "cmd package resolve-activity --brief -c android.intent.category.LEANBACK_LAUNCHER <pkg>"` | resolves on a TV; `LAUNCHER` resolves on a phone |

The visibility row is not optional on a TV. An app that launches over ADB but
declares only `CATEGORY_LAUNCHER` shows nowhere on an Android TV home screen, and
the user reads that as a failed install. Measured phone-only apps include **Bare**
and **SimpMusic**; see `E-APP-INVISIBLE-ON-TV`.

Do **not** rely on `screencap` for the render check: on some devices and emulators
it returns a blank bitmap while the app is drawing fine. `verify.ps1` uses
`uiautomator dump` for the same reason.

## 4. Configuration layer — cloud-synced clients

| Check | Where | Pass condition |
|---|---|---|
| Addons present | server API **and** device prefs | identical count on both |
| Addons enabled | both | all intended `enabled: true` |
| Profile name | device DataStore | your chosen name, not a leftover default |
| No inherited profiles | profile list API | exactly the ones you created |
| Language preferences | device store | primary and secondary correct **per platform** |
| Settings blob shape | API | every `features` value is an object |
| No decode errors | `logcat -d \| grep -i "not a JsonObject"` | empty |

**Critical:** `mobile` and `tv` are separate rows. Verify both. A value can be
perfect on one and absent on the other.

## 5. Configuration layer — Kodi

| Check | Command | Pass condition |
|---|---|---|
| Data dir exists | `ls -d .../.kodi` | present |
| Source registered | read `userdata/sources.xml` | your source listed |
| Addons installed | `ls .../.kodi/addons` | expected addon dirs with `addon.xml` |
| Ownership correct | `ls -l` | owned by Kodi's uid, not root/shell |
| Skin untouched | `guisettings.xml` mtime | unchanged if you did not intend to change it |

## 6. Data hygiene

| Check | Why |
|---|---|
| Inherited profiles deleted | an old profile's addons silently reappear otherwise |
| Old collections/library wiped | content lists carry over and confuse the user |
| Orphaned history cleared | watch-progress rows from another profile leak in |
| Backups taken | every destructive step must be reversible |

## 7. Report template

Present results as three columns so discrepancies are visible. Use generic
placeholders — never the operator's real values:

```
Requested                  Server state     Device state
-------------------------  ---------------  ---------------
<N> addons                 <N> present      <N> present
Audio primary = <lang-a>   <lang-a>         <lang-a>
Profile "<name>"           present          present
Ratings key set            set              set
```

Any row where the columns disagree is **not** done. Investigate with
[`error-catalog.md`](error-catalog.md) before reporting.

## 8. Handover notes to always include

- Which values are cloud-synced versus device-local
- Anything the user must do manually (rate-limited logins, TV re-linking)
- The exact backup location
- What you deliberately left untouched and why
