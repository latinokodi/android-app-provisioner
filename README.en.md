# Android App Provisioner Toolkit

<img src="https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white" alt="Android"> <img src="https://img.shields.io/badge/Windows-0078D4?logo=windows&logoColor=white" alt="Windows"> <img src="https://img.shields.io/badge/macOS-000000?logo=apple&logoColor=white" alt="macOS"> <img src="https://img.shields.io/badge/Linux-FCC624?logo=linux&logoColor=black" alt="Linux"> <img src="https://img.shields.io/badge/PowerShell-5391FE?logo=powershell&logoColor=white" alt="PowerShell"> <img src="https://img.shields.io/badge/Bash-4EAA25?logo=gnubash&logoColor=white" alt="Bash"> <img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT">

> **En español:** este proyecto está documentado en castellano en
> [`README.md`](README.md), pensado para quien no quiere leer tecnicismos.

A reusable toolkit for provisioning any Android device with apps — phones,
tablets, Android TV / Google TV boxes and TVs, Fire TV, and emulators — driven by
Socratic intake questions instead of hardcoded answers.

It does not assume a device family. **The intake asks**, because the developer-options
path, the launcher category, the input model and the ABI all differ between a
Firestick, a phone and a TV box — and the wrong assumption is only discovered after
the wrong app is installed. Every family is a normal target, emulators included,
and none is treated as the default.

Scope beyond media: browsers, retro emulators with ROM staging, file managers,
video front ends, music players, launchers and media clients all follow the same
pipeline — identify the target, resolve the right variant, verify its ABI, install,
prove it runs, then configure it.

It contains no third-party content sources, no API keys, and no account
credentials. All secrets are values you supply in `VARIABLES.txt`.

---

## how to use it

**There is nothing for you to install or run.** You point your AI agent at this
repository and ask for what you want. The agent reads the instructions, asks the
questions it needs, and runs the downloads, installs and verification itself.

You answer three things when asked: which device it is, which apps you want, and
whether you prefer stable or beta when there is a choice. The agent does the rest.

**If your agent supports skills or per-repository instructions**, point it at
`https://github.com/latinokodi/android-app-provisioner` and state the task:

```
Install and configure my apps on the Android TV on my network.
```

**If your agent works on project files**, clone the repo and tell it to read
`SKILL.md` first:

```
Clone https://github.com/latinokodi/android-app-provisioner and follow SKILL.md to
set up my Android TV.
```

Either way the agent drives. The commands below are **what the agent runs**, not
something a person types.

### Reference: what the agent checks before it starts

The agent verifies the environment and reports what is missing:

```powershell
.\scripts\adb.ps1 -Action verify
```

```bash
./scripts/posix/adb.sh setup
```

The device being configured is the same on either host; only the script set differs.

**Windows (PowerShell) — agent commands:**

```powershell
.\scripts\adb.ps1 -Action setup         # minimal ADB into ./adb
.\scripts\adb.ps1 -Action setup-tools   # aapt2 into ./tools
.\scripts\device-connect.ps1 -Discover
.\scripts\device-connect.ps1 -HostAddress 192.168.1.42
```

**macOS / Linux (bash):**

```bash
chmod +x scripts/posix/*.sh
./scripts/posix/adb.sh setup
./scripts/posix/device-connect.sh --discover
./scripts/posix/device-connect.sh 192.168.1.42
```

Platform specifics — macOS Local Network privacy, quarantine attributes, bash 3.2
limits, Linux udev, WSL2 routing — are in
[`platform-notes.md`](reference/platform-notes.md).

---

## The pipeline

Six stages. **Every one ends in a question**, because the answer changes what
happens on the device — an install that silently replaces data, or a launcher that
hides every app, is worse than a slower conversation.

| Stage | What it does | The question it asks |
|---|---|---|
| **0. Intake** | Identifies host, device, apps, credential route | Which device, which apps, how to source them |
| **0b. Credentials** | Scaffolds `VARIABLES.txt` | Password here, or sign in on the device instead? |
| **1. Control** | Connects, confirms the real target | Is this the device you expect? |
| **2. Acquire** | Picks the right APK per ABI | Arch-specific build or universal? |
| **3. Install** | Installs and proves each app runs | Replace existing installs? Grant permissions automatically? |
| **4. Configure** | Per-app setup, `auto` and `manual` | Per app: account, folder, dock, defaults |
| **5. Verify** | Three-column report, then handover | — report, do not ask |
| **6. Extras** | Debloat / launcher | Both are destructive; default is no |

Configuration is the stage that used to be missing. Every app carries classified
setup steps in the registry, so nothing is left at "installed but broken":

```powershell
.\scripts\setup.ps1 -All                    # what remains, per installed app
.\scripts\setup.ps1 -Package org.xbmc.kodi  # one app
.\scripts\setup.ps1 -All -Only auto -Run    # apply only the toolkit's own steps
```

| Class | Who acts | Example |
|---|---|---|
| `auto` | The toolkit, over adb, and it verifies the effect | grant a permission, create ROM folders |
| `manual` | **The user**, on the device | sign in, pick a library folder, tap Continue |
| `offer` | Ask first | make it the default browser, dock contents |

Never report a `manual` step as done on the user's behalf. That is the difference
between "installed" and "working".

```powershell
.\scripts\apk-verify.ps1 -Path .\cache\apks -ExpectAbi x86_64,x86   # ABI gate
.\scripts\install.ps1   -ApkDir .\cache\apks -DryRun                 # see the plan
.\scripts\install.ps1   -ApkDir .\cache\apks                         # install
.\scripts\verify.ps1    -Package <pkg> -ExpectText '<first screen>'   # prove it runs
.\scripts\setup.ps1     -All                                         # configure it
.\scripts\restore.ps1   -Mode Remove                                 # the way back
```

`verify.ps1` is the important one. It enforces the rule the whole toolkit is built
around — *`install Success` is not success; the app must reach the foreground and
be seen* — by checking five things and exiting non-zero when any fails:

| # | Check | Catches |
|---|---|---|
| 1 | installed, at the expected version | wrong APK, or nothing installed |
| 2 | a real launcher activity resolves | apps with no `MAIN/LAUNCHER` filter |
| 3 | `am start -W` reports `Status: ok` | a broken launch intent |
| 4 | `mCurrentFocus` names this package | `E-FOCUS-ELSEWHERE` |
| 5 | valid PNG via `exec-out` + expected text in `uiautomator dump` | `E-APP-BLANK-SCREEN` |

---

## Contents

Each skill below is loaded independently, on demand. The main `SKILL.md` is the
only file an agent reads up front; everything else is referenced from it with an
explicit "load this when…" trigger.

| Path | Purpose | Load when |
|---|---|---|
| [`SKILL.md`](SKILL.md) | **Main entry point.** Guided, question-driven flow. | Always — this is the start |
| [`intake`](skills/intake/SKILL.md) | The five opening questions and the app catalogue | Phase 0 |
| [`device-preparation`](skills/device-preparation/SKILL.md) | Enable ADB on Fire TV, Google TV, Android TV, boxes, phones | The device is not yet reachable |
| [`adb-device-control`](skills/adb-device-control/SKILL.md) | Minimal ADB, connect, confirm the target, emulator tells | ADB is missing or the target is unconfirmed |
| [`apk-acquisition`](skills/apk-acquisition/SKILL.md) | Find, verify and install APKs with the right ABI | Deciding what to download |
| [`verified-installs`](reference/verified-installs.md) | **Generated:** per-app resolution recipe, licence, gotchas | Resolving where an APK comes from |
| [`apk-sources`](reference/apk-sources.md) | **Generated:** channels, endpoints, mirror safety | Resolving a source |
| [`app-index`](reference/app-index.md) | **Generated:** every app in one table | A quick lookup |
| [`cloud-client-config`](skills/cloud-client-config/SKILL.md) | Configure a Supabase-backed client via its API | Accounts, profiles, addons, settings |
| [`nuvio-stremio-procedure`](reference/nuvio-stremio-procedure.md) | **Recorded run:** endpoints, TV device-link flow, addon payload shapes for both clients | Reproducing or debugging a client setup |
| [`kaptain-collection-procedure`](reference/kaptain-collection-procedure.md) | **Recorded run:** installing a Nuvio collection, `pinToTop`, ADVANCED mode | Installing a curated home-screen pack |
| [`nuvio-badges-procedure`](reference/nuvio-badges-procedure.md) | **Recorded run:** stream badges, the `{type,value}` blob shape, a LAT pattern that works | Adding labels to stream results |
| [`aiostreams-aiometadata`](skills/aiostreams-aiometadata/SKILL.md) | AIOStreams + AIOMetadata as a pair, Latino-first | Building a stream/catalog stack |
| [`aiostreams-aiometadata-procedure`](reference/aiostreams-aiometadata-procedure.md) | **Recorded run:** every field, enum and error signature, plus the client-cache fix | Reproducing or debugging the stack |
| [`kodi-provisioning`](skills/kodi-provisioning/SKILL.md) | Kodi sources, addons, dependencies, wizard safety | The user wants Kodi |
| [`variables-file-management`](skills/variables-file-management/SKILL.md) | Create and maintain `VARIABLES.txt` | Before any credential is needed |
| [`optional-debloat`](skills/optional-debloat/SKILL.md) | Reduce ads/bloat (CleanYourTV methodology) | *Optional*, and only if asked |
| [`optional-launcher`](skills/optional-launcher/SKILL.md) | Custom home screen, plus safe removal | *Optional*, and only if asked |
| [`agents/`](agents/) | Orchestrator and device-diagnostician roles | The task spans phases, or diagnosis stalls |
| [`workflows/`](workflows/) | First-time setup, wipe-and-rebuild, recovery | Following a known path end to end |
| [`registry/apps.yaml`](reference/registry/apps.yaml) | **Source of truth** for every app | Adding or correcting an app |
| `scripts/` | PowerShell helpers (Windows) | Running on Windows |
| `scripts/lib/` | Shared loader for adb resolution and credentials | Writing a new script |
| `scripts/posix/` | bash helpers (macOS, Linux) | Running on macOS or Linux |
| [`reference/`](reference/) | Error catalog, connections, platform notes, verification | Something failed, or before reporting done |
| `tests/` | Device-free test harness | Changing a script |
| `templates/` | `VARIABLES.example.txt` | Scaffolding `VARIABLES.txt` |

## Scripts

Both sets expose the same operations — `lint.ps1` fails if they drift apart.
[`platform-notes.md`](reference/platform-notes.md) has the full flag table.

| PowerShell | POSIX equivalent | What it does |
|---|---|---|
| `adb.ps1` | `adb.sh` | Install minimal ADB; `setup-tools` fetches aapt2; `verify` checks the env |
| `device-connect.ps1` | `device-connect.sh` | Network connect, mDNS, wireless pairing, opt-in emulator |
| `apk-download.ps1` | `apk-download.sh` | Fetch with hash recording and vendor-checksum trust |
| `apk-verify.ps1` | `apk-verify.sh` | Package, version, SDK, ABI, SHA-256; `-ExpectAbi` gate; `-Json` |
| `install.ps1` | `install.sh` | Recursive batch install, `-DryRun`, stall fallback, run record |
| `verify.ps1` | `verify.sh` | **The five checks**, screenshots, non-zero exit on failure |
| `setup.ps1` | `setup.sh` | Per-app post-install setup: plan, run `auto` steps, verify each |
| `restore.ps1` | `restore.sh` | Generate a reviewed uninstall / rebuild script |
| `app-prefs.ps1` | `app-prefs.sh` | Stop-then-write preference edits with backup |
| `variables.ps1` | `variables.sh` | Scaffold, validate, mask, and audit `VARIABLES.txt` |
| `config-session.ps1` | — | Resolve what a given workflow needs from `VARIABLES.txt` |
| `resolve-app.ps1` | `resolve-app.sh` | Pinned URL per ABI, vendor fallback when a pin is dead |
| `check-urls.ps1` | `check-urls.sh` | Audit every pin: reachable? hash still matches? |
| `gen-docs.ps1` | — | Render the reference docs from the registry; `-Check` for CI |
| `lint.ps1` | — | Docs, scripts, registry and catalog must agree |
| `lib/registry.ps1` | (parser in `resolve-app.sh`) | One YAML-subset reader for `apps.yaml` |
| `lib/http.ps1` | — | Concurrent URL liveness checks (batched, not per-URL) |
| `lib/variables.ps1` | (functions in `variables.sh`) | Read secrets in-process, never via a command line |
| `lib/adb-path.ps1` | — | One adb lookup, honouring `$env:ADB` |

## Run state

Everything a run produces that is worth keeping goes under `state/`, which is
git-ignored:

| Path | Contents |
|---|---|
| `state/runs/<timestamp>.json` | What each install attempt did, per APK |
| `state/install-manifest.json` | Cumulative: what is on the device, version, hash, source |
| `state/screenshots/` | The evidence `verify.ps1` captured |
| `state/restore-*.ps1` | Generated ways back |

Downloaded APKs live in `cache/apks/`, also git-ignored and re-creatable.

## Design principles

1. **Ask, don't assume.** Every branch that could differ between users is a
   question, not a default — starting with "is this a Firestick or an emulator?".
2. **Identify the target by evidence, not by its self-report.** Emulators spoof
   `ro.product.model` convincingly. Trust the ABI list and the host process.
3. **Verify on the device, not just the server.** A backend write that the client
   silently reverts is not a success.
4. **`install Success` is not success.** The app must reach the foreground, be read
   from `mCurrentFocus`, and be seen in a screenshot. `verify.ps1` enforces it.
5. **Never write to a live process.** Android caches preferences in memory and
   flushes stale values over your changes on exit.
6. **Full-replace endpoints are landmines.** Always pull → merge → push.
7. **Fail loudly with evidence.** Every documented error came with an exact log
   signature, and the catalog and the scripts are linted against each other.
8. **Destructive extras are opt-in.** Debloating and launcher replacement are
   offered separately, after everything works, with the trade-offs stated.
9. **A launcher needs a tested way back before it goes in.** Uninstalling the
   active HOME leaves a black screen; restore the original first.
10. **One source of truth per fact.** App metadata lives in the registry and the
    reference docs are generated from it, because duplicated facts drift.

## Working on the toolkit

```powershell
.\tests\run-tests.ps1      # device-free: a fake adb replays catalogued signatures
.\scripts\lint.ps1         # docs, links, catalog ids, schema, parity, line endings
.\scripts\gen-docs.ps1     # after editing reference/registry/apps.yaml
.\scripts\check-urls.ps1   # audit every pinned download link
```

The tests substitute a fake `adb` through `$env:ADB`, so they run on a machine
with no phone, no emulator and no device attached.

Two conventions worth knowing before editing:

- **`scripts/lib/`** holds anything two scripts both need — the registry parser,
  the concurrent HTTP checker, credential reading, adb resolution. It is not
  duplicated into scripts that use it; that duplication is what let a bug survive
  in one copy.
- **`.sh` files must stay LF.** `.gitattributes` enforces it on checkout and
  `lint.ps1` fails on CRLF, because editing one on Windows otherwise breaks bash
  at the first function declaration.

## The two optional extras

Both are deliberately kept out of the main flow. The safe default is "no".

**Reduce ads and bloat** — [`optional-debloat`](skills/optional-debloat). Disables
preinstalled packages without uninstalling them. Reversible, but on some TVs a
wrong package causes a boot loop. Does not apply to Samsung, LG, Roku, or most
Fire OS builds. Based on the methodology at https://github.com/Gathin23/cleanyourtv.

**Custom home screen** — [`optional-launcher`](skills/optional-launcher). Two options:

- **couch-tv** — https://github.com/Seagey/couch-tv, **MIT licence**, fully open. A
  TV-shaped home with scenes, a glass clock and a dock. Its dock only lists apps
  that declare `CATEGORY_LEANBACK_LAUNCHER`, so phone-only apps (browsers, camera)
  need `home.show_packages` to appear.
- **Projectivy** — https://github.com/spocky/miproja1, free but **closed source**. A
  conventional TV launcher with channels, wallpapers and mobile-app integration.

Both change what you see every time the device turns on, and disabling the stock
launcher is the part that can leave you without a Home button. Removal has a
strict order — see Step 7 of the launcher skill.
