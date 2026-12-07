---
name: kodi-provisioning
description: Add sources, install addons and dependencies, and configure Kodi on Android without breaking the user's setup — including locating the data directory, safe editing of sources.xml, reading repository addon manifests, and avoiding destructive setup wizards. Use when provisioning Kodi, adding a repository, installing video addons, or troubleshooting a Kodi config that was written but had no effect.
---

# Kodi Provisioning

## Understand the object model first

A Kodi "source" is **not** an addon. A repository zip is **not** one addon either —
it is a catalog descriptor that lists several addons and their dependencies.

Users routinely expect "add this URL" to give them a working player. It does not.
Get ahead of that:

> "That URL is a repository. Installing it gives you a catalog you can browse in
> Kodi, but nothing playable yet. The repository contains: a metadata helper, a
> resolver library, and two video addons. Do you want just the source, the source
> plus the video addons, or the full set including the repo's setup wizard?"

## Locate the data directory

Do not hardcode. Find it:

```powershell
.\scripts\adb.ps1 -Action shell -Command "ls -d /sdcard/Android/data/org.xbmc.kodi/files/.kodi"
```

Typical layout:

```
.kodi/
├── addons/            installed addons, one directory each
├── userdata/
│   ├── sources.xml    File manager sources
│   ├── guisettings.xml skin and UI state
│   └── addon_data/    per-addon settings
├── temp/              repo zips land here
└── media/
```

If the tree does not exist, start Kodi once and let it create it.

## Rule: stop Kodi before writing config

Kodi rewrites `userdata/sources.xml` from memory on exit. Editing while it runs is
lost — same failure class as any Android app's SharedPreferences.

```powershell
.\scripts\adb.ps1 -Action shell -Command "am force-stop org.xbmc.kodi"
```

Then write, fix ownership to the Kodi uid, then start once.

## Adding a source

`userdata/sources.xml` structure — the `<files>` block is what File manager shows:

```xml
<sources>
    <programs><default pathversion="1"></default></programs>
    <video><default pathversion="1"></default></video>
    <music><default pathversion="1"></default></music>
    <pictures><default pathversion="1"></default></pictures>
    <files>
        <default pathversion="1"></default>
        <source>
            <name>My Source</name>
            <path pathversion="1">https://example.com/repo/</path>
            <allowsharing>true</allowsharing>
        </source>
    </files>
    <games><default pathversion="1"></default></games>
</sources>
```

Push it, fix ownership, restart.

## Reading what a repository actually contains

A repository zip holds one directory named after its addon id, containing at
minimum `addon.xml`. That file declares where the real catalog lives:

```xml
<extension point="xbmc.addon.repository" name="...">
    <dir minversion="18.9.0">
        <info compressed="false">https://.../addons.xml</info>
        <checksum>https://.../addons.xml.md5</checksum>
        <datadir zip="true">https://.../addons/</datadir>
    </dir>
</extension>
```

Fetch that `addons.xml` and enumerate what is on offer **before** telling the user
what they will get:

```powershell
$xml = [xml](Invoke-WebRequest $infoUrl -UseBasicParsing).Content
$xml.addons.addon | Select-Object id, name, version
```

Then resolve dependencies — each `<import addon="..."/>` is a prerequisite:

| Pattern | Meaning |
|---|---|
| `xbmc.python` | Kodi's own Python runtime; always present |
| `script.module.*` | dependency module, installed from the same repo |
| `plugin.video.*` | video addon; may pull a resolver chain |

Tell the user the dependency chain explicitly. "This addon needs five modules, two
of which pull three more" is information they need before agreeing.

## Two ways to install

### A. Let the user install from inside Kodi

Add the source, then tell them: *Add-ons → Install from repository → select the
repo → Video add-ons*. Kodi resolves dependencies itself.

This is the safest path and the one to recommend by default.

### B. Install into `.kodi/addons/` directly

Faster and automatable, but you own the dependency resolution. Each addon needs its
directory unpacked with `addon.xml` at the top level, and correct ownership.

Only do this if the user wants it, and only after listing what you will install.

## Wizards: ask, always

Many third-party repos ship a "wizard" addon that, on first run:

- replaces `guisettings.xml` (skin, UI, navigation)
- uninstalls addons it did not install
- rewrites Kodi's source list

Never run one without an explicit, specific consent:

> "The repository also ships a setup wizard. Running it would replace your skin,
> change the UI, and remove addons that did not come from this repo. I recommend
> skipping it — I can install the two video addons directly instead. Do you want
> the wizard or not?"

If they say yes, snapshot `guisettings.xml` first so the change is reversible.

## Verification

Do not trust "the file is on the device". Verify inside Kodi:

| Check | How |
|---|---|
| Source registered | File manager shows the source name |
| Addon installed | `ls .kodi/addons` shows the addon dir with `addon.xml` |
| Addon enabled | Kodi → Add-ons → shows as enabled, not greyed |
| Skin unchanged | `guisettings.xml` mtime matches your intent |
| Plays | try one item (the only real test) |

## Common failures

| Symptom | Cause | Fix |
|---|---|---|
| Source does not appear | Kodi was running when you wrote `sources.xml` | stop, write, start |
| Addon listed but greyed out | a dependency is missing | install the `script.module.*` chain |
| Addon fails on play | resolver dependency not installed | install the declared imports |
| Skin changed unexpectedly | a wizard ran | restore the `guisettings.xml` snapshot |
| Permission denied writing | wrong ownership on `.kodi` | `chown` to Kodi's uid |

## Guardrails

- Never run a wizard without specific consent
- Never edit config while Kodi is running
- Always snapshot `guisettings.xml` before anything potentially destructive
- Report the dependency chain before installing anything that has one
- A repository URL is not a feature; describe what it actually delivers
