---
name: intake
description: The opening conversation of an Android provisioning run — the five questions that must be answered before anything is touched (host platform, device family, which concrete apps, how to obtain APKs, where credentials live), the full app catalogue with packages and licences, and the rules about naming real apps instead of categories. Load this from Phase 0 of the main skill, or when the user is describing a setup but has not yet answered these questions.
---

# Intake — the five questions

Ask these in order. Do not batch more than four at a time. Stop and wait for
answers. **Nothing is touched until all five are answered.**

An intake that skips a question does not save time; it moves the cost to the
point where the wrong app is already installed.

---

## Q0. Which host are you running on?

This is about **your own execution environment**, not the user's habits: where the
agent runs the scripts from. The supported hosts are **Windows** and **macOS**, both
on the **same network** as the device. Linux works and the bash scripts are there for
it, but it is not the tested path and should be treated as best-effort.

Every command in the main skill is shown in PowerShell form. On macOS the equivalent
bash script lives at `scripts/posix/` and takes positional arguments instead of named
ones. **Check before you run anything.**

| If you are on | Use | Example |
|---|---|---|
| Windows | `scripts\*.ps1` | `.\scripts\adb.ps1 -Action setup` |
| macOS / Linux | `scripts/posix/*.sh` | `./scripts/posix/adb.sh setup` |

Detect it rather than asking:

```powershell
$PSVersionTable.Platform    # 'Unix' on macOS/Linux, absent or 'Win32NT' on Windows
```

```bash
uname -s                    # Darwin | Linux
```

Load [`platform-notes.md`](../../reference/platform-notes.md) for the flag table,
the macOS Local Network privacy trap, and the WSL2 routing rules. If the toolkit
is being driven from a sandboxed agent that cannot reach the LAN, that file also
covers the "run it in your own terminal and relay the output" path.

---

## Q1. Which device are you setting up?

Every family below is a normal target. Ask which one, do not assume.

- **A. Amazon Fire TV / Firestick / Fire TV Cube / Fire TV Edition**
- **B. Android TV or Google TV** — Chromecast, Nvidia Shield, Sony, TCL, Hisense,
  Philips, Walmart onn.
- **C. A generic Android TV box** — Amlogic/Rockchip, often unbranded
- **D. An Android phone or tablet**
- **E. An Android-based smart TV** (built-in Android TV OS)
- **F. An emulator on this computer** — a legitimate target, offered like the rest

Each family has a different developer-options path, and you cannot infer it from
the device name. Load [`device-preparation`](../device-preparation/SKILL.md)
before answering any Q1 follow-up.

What actually changes between families, and what does not: the *pipeline* is the
same everywhere — resolve, verify ABI, install, prove it runs, configure. What
differs is the preparation path, the launcher filter (`LEANBACK_LAUNCHER` on TV
against `LAUNCHER` on phones, which decides whether an app is even visible), the
input model (D-pad against touch, which decides whether an onboarding screen can be
completed), and the ABI. Do not let a TV-shaped assumption leak into a phone run or
the reverse: a phone-only app is invisible on a TV launcher, and a TV-only layout
is unusable on a phone.

---

## Q2. What kind of apps do you want?

> **Skip the catalogue for Nuvio and Stremio.** If the request is "configure
> Nuvio" or "configure Stremio", the addon list, the ordering and the language
> policy are already decided — run the recorded procedures instead of offering
> this catalogue. The only question to ask is credentials vs fictional accounts.

### Always offer the artwork and collection packs for Nuvio and Stremio

These are two **different mechanisms** and they are not interchangeable. Offer
**both, every time** the run includes Nuvio or Stremio — they are not optional
polish, they are what makes the client look and navigate like a finished product.
Say in one line what each does, and let the user decline.

| Pack | Client | Mechanism | What it changes |
|---|---|---|---|
| **Kaptain's Mega Collection** | **Nuvio only** | `sync_push_collections` (rows of the home screen) | 22 collections, 865 folders, 3890 sources |
| **BetterPosters** | **Nuvio and Stremio** | an addon (manifest URL) | poster artwork, quality/rating tags |

> **Kaptain's does not work on Stremio.** It writes Nuvio's `collections` blob —
> Stremio has no equivalent concept. Never offer it for a Stremio-only run, and
> never install it there "to see". Offer it only when the target is Nuvio.

**BetterPosters is public and has a stable manifest.** It is not a vendor secret
and needs no account, so install it without asking for credentials:

```
https://btttr.cc/manifest.json
```

Measured (2026-12): `community.betterposters` v1.0.0, `types: movie,series`,
resources `catalog,meta`. The bare manifest declares **6 catalogs**, but only
**4 become rows** — see below.

### How many rows BetterPosters actually adds — read `extraRequired`

A catalog with a required `extra` **cannot be rendered as a home row**: the client
has no value to pass it, so it only appears when the user types a search. This is
the difference between "declared" and "visible", and it is the first thing to check
when a user says *"I installed BetterPosters and only see 4 rows"*.

| Manifest | Declared | `extraRequired` | **Rows** |
|---|---|---|---|
| `https://btttr.cc/manifest.json` (bare) | 6 | 2 (`bp-search`) | **4** — Trending Movies/Series, Popular Movies/Series |
| A configured token with **no** `upstreams` | 6 | 2 | **4** — same; it only carries the *style* |
| A configured token **with** `upstreams` | 35 | 2 (`bp-search`) | **33** — the wrapped catalog's rows, re-decorated |

The rule: **a token without `upstreams` decorates nothing, because BetterPosters
has no catalogue of its own.** It is a poster decorator, not a source. Its config
is `{"version":1,"upstreams":["<manifest of a catalog addon>"]}`. With an upstream
it inherits that catalog's rows; without one it can only offer Trakt trending /
popular plus a search box.

Measured on a real configured token (2026-12): 35 declared catalogs, 33 rows —
`tmdb-latest`, `tmdb-today` (Top 25 Movies/Series/Anime), `tmdb-coming`,
`trakt-trending`, `trakt-popular`, `tmdb-top`, and 17 `mdblist-pub:*` lists.

**Check before installing, and tell the user which they are getting:**

```powershell
$m = Invoke-RestMethod $manifestUrl -Headers @{ 'User-Agent' = 'Mozilla/5.0' }
$declared = @($m.catalogs).Count
$searchOnly = @($m.catalogs | Where-Object { @($_.extra | Where-Object { $_.isRequired }).Count -gt 0 }).Count
"declared: $declared   rows: $($declared - $searchOnly)"
```

The URL above is the current public build. A user may also bring a **configured**
manifest from `https://btttr.cc/configure` — a long `btttr.cc/<base64url>/manifest.json`
token that carries chosen tags, rating source and a wrapped catalog. Both forms are
valid; a configured one is per-user and **must not** be written into the skill or a
repo, because the token is the user's configuration. Treat it like a credential.

There is also a community proxy that wraps a catalog to re-decorate its posters
(`nuvio-better-posters...workers.dev`). It is optional and third-party: offer it
only if the user wants BetterPosters artwork *on a specific catalog* rather than
the BetterPosters rows on their own.

For the exact calls, ordering and the traps, see
[`reference/nuvio-stremio-runbook.md`](../../reference/nuvio-stremio-runbook.md) — the
executable end-to-end sequence, including both account signups —
[`reference/nuvio-stremio-procedure.md`](../../reference/nuvio-stremio-procedure.md)
(BetterPosters ordering) and
[`reference/kaptain-collection-procedure.md`](../../reference/kaptain-collection-procedure.md)
(the collection blob).


Offer by **category**, then name the concrete app inside it, with its package and
licence. **Never show a bare category.** "A browser" or "an emulator" is
ambiguous, and the gap is only discovered after the wrong app is installed.

Default to naming **every** option in a category the user picked, with the one
thing that distinguishes each, and let them choose. Do not narrow to one for them
unless they asked for a recommendation — and then say which and why, in one line.
Never install a second app from the same category just because it also fits.

**Filter by the device family from Q1 before offering.** Each app in the registry
carries `platforms:` (`tv`, `phone`, or both), and:
[`reference/verified-installs.md`](../../reference/verified-installs.md) →
*Identity at a glance* renders it. Two consequences:

- On **Android TV / Google TV / Fire TV / a TV box**, only offer apps whose
  `platforms` include `tv`. A phone-only app is not merely awkward there — it
  declares no `LEANBACK_LAUNCHER`, so the TV launcher cannot see it and the user
  concludes nothing was installed.
- On a **phone or tablet**, offer any app; TV-oriented ones (`couch-tv`,
  `Projectivy`) are still a legitimate choice if the user wants a living-room
  layout on a tablet.

Leaf-level proof beats the label when the two disagree. Read the manifest, do not
trust the category name:

```powershell
.\scripts\adb.ps1 -Action shell -Command "cmd package resolve-activity --brief <pkg> -c android.intent.category.LEANBACK_LAUNCHER"
```

If that resolves, the app will appear on a TV launcher whatever `platforms` says,
and `platforms` should be corrected in the registry — that is how this table stays
honest instead of becoming folklore.

**A phone-only app on a TV is not a refusal.** Install it, and say plainly how it
will be opened: from a launcher that lists every installed app (`couch-tv` with
`home.show_packages`, or Projectivy), or over ADB. Measured examples are **Bare**
and **SimpMusic**: both run perfectly on a TV and neither declares
`LEANBACK_LAUNCHER`. Do not skip them, and do not imply the install failed.

**Two hard limits are not negotiable, and are worth checking before a download:**
the app's `minSdk` against the device's SDK level, and the ABI. Everything in the
registry records both. An app with `minSdk 29` cannot install on Android 9 — that
is `INSTALL_FAILED_OLDER_SDK`, not a broken APK. **Bare, Cromite and Brave all
need Android 10.**

The tables below are a summary. [`reference/app-index.md`](../../reference/app-index.md)
is generated from the registry and is always current; if they disagree, the
generated one wins.

### Media clients

| App | Package | Licence | What it is |
|---|---|---|---|
| **Kodi** | `org.xbmc.kodi` | GPL-2.0 | Media centre; needs its own repo/addons |
| **Nuvio** | `com.nuvio.tv` | source-available | Supabase-synced streaming client — accounts, profiles, addons |
| **Stremio** | `com.stremio.one` | mixed | Addon-catalogue client; separate mobile and TV builds |
| **NewPipe** | `org.schabi.newpipe` | GPL-3.0 | Front end for a video service; no account, no Google services, no catalogue of its own. **Dual launcher: appears on TV too** |
| **PipePipe** | `InfinityLoop1309.NewPipeEnhanced` | GPL-3.0 | NewPipe fork: more services, Compose UI, four per-ABI APKs |
| **TubeHaus** | `io.github.biolend83.tubehaus` | AGPL-3.0 | Private client with its own YouTube engine; D-pad and TV layouts |
| **Musike** | `app.musike.android` | MIT | Music player over a video service's catalogue; on-device, no server |
| **SimpMusic** | `com.maxrave.simpmusic` | GPL-3.0 | Music player with SponsorBlock, RYD and word-by-word lyrics; full vs foss builds. **Phone-only launcher** — install on TV, but it opens from couch-tv/Projectivy or ADB, not the TV home |
| **VLC** | `org.videolan.vlc` | GPL-2.0 | Player for anything local or on the network; the reliable default player |

> **Video front ends vs. addon clients.** NewPipe, PipePipe and TubeHaus talk to
> the service directly — there is no account and no addon list, and what breaks
> them is a change upstream. Nuvio and Stremio are catalogue clients whose
> content comes from addons. Ask which model the user wants before naming one.

### Browsers — all Chromium or Gecko forks; the choice is engine and weight

| App | Package | Licence | What it is |
|---|---|---|---|
| **Cromite** | `org.cromite.cromite` | GPL-3.0 | Chromium with built-in adblock; ~334 MB |
| **Iceraven** | `io.github.forkmaintainers.iceraven` | MPL-2.0 | Firefox fork that keeps add-ons; ~133 MB |
| **Brave** | `com.brave.browser` | MPL-2.0 | Chromium with Shields; ~388 MB, heaviest |
| **Bare** | `org.barebrowser` | BSD-3-Clause | De-Googled Chromium with uBlock Origin and extensions; ~199–297 MB, **no x86 build, Android 10+** |

### Retro emulators — ask which *systems* before which *app*; the answer decides it

| App | Package | Licence | What it is |
|---|---|---|---|
| **Lemuroid** | `com.swordfish.lemuroid` | GPL-3.0 | All-in-one front end, cores bundled, easiest |
| **RetroArch** | `com.retroarch` | GPL-3.0 | Power-user front end; bundled cores + downloader |

### Utilities

| App | Package | Licence | What it is |
|---|---|---|---|
| **Material Files** | `me.zhanghai.android.files` | Apache-2.0 | Open-source file manager |
| **F-Droid** | `org.fdroid.fdroid` | GPL-3.0 | Package store / APK manager |
| **TorrServe MatriX** | `ru.yourok.torrserve` | open-source | Torrent-to-HTTP server; hands a player a plain URL (pair it with VLC) |
| **LibreTorrent** | `org.proninyaroslav.libretorrent` | GPL-3.0 | Full BitTorrent client: sequential download, streaming, RSS, scheduling |
| **Downloader by AFTVnews** | `com.esaba.downloader` | proprietary | Fetches APKs on-device by URL or short code |

### Home screen / launcher — always optional and reversible

| App | Package | Licence | What it is |
|---|---|---|---|
| **couch-tv** | `app.couchtv.launcher` | MIT | TV-shaped home, scenes and clock; most open |
| **Projectivy** | `com.spocky.projengmenu` | proprietary | Feature-rich TV launcher, free but closed |

**Something else** — let the user name it, then resolve that app's official
source.

### Real names, packages and launch activities

Use these exact strings; the near-misses are what produce a launch that reports
success while nothing is on screen. `reference/verified-installs.md` →
*Identity at a glance* is generated from the registry and always current.

| App | Package | Launch activity |
|---|---|---|
| Bare | `org.barebrowser` | `com.google.android.apps.chrome.Main` |
| TubeHaus | `io.github.biolend83.tubehaus` | `app.tubehaus.android.MainActivity` |
| PipePipe | `InfinityLoop1309.NewPipeEnhanced` | `org.schabi.newpipe.MainActivity` |
| SimpMusic | `com.maxrave.simpmusic` | `com.maxrave.simpmusic.AppIconLiquidGlass` |
| Musike | `app.musike.android` | `app.musike.android.MainActivity` |

Two of those are traps worth stating plainly:

- **Bare** declares no plain `MAIN/LAUNCHER` activity, so `aapt` reports none and
  `.MainActivity` does not exist. Its launcher entry is an `activity-alias`, and
  `com.google.android.apps.chrome.Main` is what actually resolves. On a device,
  never hardcode it: `cmd package resolve-activity --brief org.barebrowser`.
- **PipePipe** keeps NewPipe's activity name (`org.schabi.newpipe.MainActivity`)
  despite its own package. The namespace in the activity is not the app's id.
- **SimpMusic** resolves to `AppIconLiquidGlass`, an `activity-alias` that targets
  `MainActivity` — the app ships several icon aliases and Android picks one, so
  the target is not what the launcher reports. Do not "correct" it to MainActivity.

### Rules for this question

- **Name the app, not the category.** If two apps fit a category, show both and
  let the user pick — never choose for them by default.
- **Do not substitute a similar app.** If the user names Downloader, install
  Downloader. Swapping in a different app that fills the same niche is the exact
  failure this table exists to prevent.
- **Show the package** so the user can confirm identity, and so a wrong download
  is caught at the label stage instead of the install stage.
- **State distribution limits up front, but check the vendor's domain first.** An
  app page may advertise only Google Play and the Amazon Appstore while the
  vendor still serves a direct APK elsewhere on its own domain. Downloader by
  AFTVnews is exactly this case: it documents Play Store and Amazon only, but
  `https://www.aftvnews.com/downloader.apk` returns a valid first-party APK.
  Probe before telling the user an app cannot be installed.
- **A store may not exist at all.** Fire TV builds often have the Amazon Appstore
  instead of Play Store, generic boxes ship with none, and a fresh emulator has
  Play Store installed but not signed in. Probe with
  `pm list packages com.android.vending` before planning around a store.
- **Free is not open.** Say which options are genuinely open source and which are
  merely free when the user asks. Projectivy is the standing example.
- Never name a specific piracy repo.

---

## Q3. How should I get the APKs?

- **A. Official vendor release channels** — safest; you fetch from upstream
- **B. The user provides local APK files** — most controlled
- **C. A third-party mirror** — last resort; requires the user's explicit
  go-ahead and hash verification

Never silently fall back to C. See [`apk-acquisition`](../apk-acquisition/SKILL.md)
for the source hierarchy and the mirror-safety rules.

---

## Q4. Do you already have accounts and API keys?

> **Skip for Nuvio and Stremio except one thing.** Do not walk through the key
> catalogue. Ask only: "¿me pasas los datos de login, o creo cuentas con datos
> ficticios?" A debrid key is the single exception worth asking for, because it
> cannot be invented — and the stack still works without it.

- **A. Yes, I'll provide them** — they go into `VARIABLES.txt`, never inline
- **B. No, set up without them** — skip all credential-dependent steps
- **C. Not sure what I need** — explain each key's purpose before asking again

The keys that exist are listed in `templates/VARIABLES.example.txt`. Nothing is
required: every value is optional and a blank one means "skip the dependent
step".

---

## Q5. Where should your credentials live?

- **A. `VARIABLES.txt` next to the toolkit** — convenient; add it to `.gitignore`
  as part of the same step
- **B. Outside any git repository** — safest of the file options
- **C. Sign in manually instead** — store nothing; the user logs in once per app
  and you reuse the resulting session

Recommend **B** or **C**. If the user picks A, treat the `.gitignore` entry as
part of the same action, not a follow-up.

### The rule that follows from this answer

Whatever they choose, a credential **never appears on a command line**. It lives
in the file or in the environment, and scripts read it in-process:

```powershell
. .\scripts\lib\variables.ps1
$key = Get-VariableValue -Name TMDB_API_KEY
```

```bash
. ./scripts/posix/variables.sh --source
key="$(get_variable TMDB_API_KEY)"
```

`device-connect.ps1 -PairCode` still exists for compatibility, but prefer
`$env:PAIR_CODE` or the `PAIR_CODE` entry in `VARIABLES.txt` — a value on the
command line lands in shell history and in the process table.

---

## Exit condition

All five answered, and:

- the host platform is known, so the right script set is in use
- the device family is known, so `device-preparation` can give the right path
- every app is named by package, not by category
- the acquisition route is chosen
- the credential decision is recorded, and `.gitignore` covers the file if it
  lives in the toolkit

Proceed to Phase 0b in the main skill.
