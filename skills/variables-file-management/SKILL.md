---
name: variables-file-management
description: Create, validate, secure, and maintain the central VARIABLES.txt configuration file that holds a user's accounts, API keys, and manifest URLs. Use when setting up the toolkit for the first time, when adding a new app or key, when a script reports a missing or invalid variable, or when the user asks where to put their credentials.
---

# VARIABLES.txt Management

`VARIABLES.txt` is the single place where a user's secrets and content sources
live. Everything else in this toolkit reads from it. Getting this file right up
front prevents a whole class of confusing downstream failures.

## Why a single file

Without one, you end up with keys spread across shell history, source code,
chat logs, and ad-hoc scripts. With one, you get:

- **One place to rotate** a leaked key
- **One place to audit** what an automation run touched
- **One file to gitignore** and to delete before sharing a machine
- **Reproducibility**: a rebuild reads the exact same inputs

## Format

Plain `KEY=value`, one per line. Nothing else.

```
# Lines starting with # are comments.
# Blank lines are ignored.
# Do not quote values. Do not add spaces around =.

ACCOUNT_EMAIL=user@example.com
ACCOUNT_PASSWORD=change-me

TMDB_API_KEY=<your-tmdb-key>
MDBLIST_API_KEY=<your-mdblist-key>

MANIFEST_PRIMARY=https://example.com/primary/manifest.json
MANIFEST_SECONDARY=https://example.com/secondary/manifest.json
```

### Parsing rules the toolkit relies on

| Rule | Reason |
|---|---|
| Split on the **first** `=` only | Manifest URLs contain `=` in query strings and base64 payloads |
| Strip surrounding whitespace from key and value | Copy-paste artefacts |
| Ignore `#` lines and blanks | Allows comments |
| Tolerate a UTF-8 BOM | Windows editors add one silently; a BOM on the first key breaks naive parsers |
| Never interpolate | A value containing `$` must stay literal |

That last one matters more than it looks: URLs frequently carry base64 with `+`,
`/`, and `=`, and a value can contain `$`. Treat every value as an opaque string.

## Creating the file — guided

Ask the user these before writing anything:

### Q1. Which apps are you configuring?

This determines which variables are **required** versus optional.

- **Kodi only** → no cloud variables needed
- **A cloud-synced client** → account + optional keys
- **Both** → everything

### Q2. Do you want to store the account password?

Offer the choice plainly:

- **A. Yes, store it** — convenient, but the file is now a credential store
- **B. No, sign in manually** — put only keys and URLs here; you log in through
  the app once and the toolkit reuses the session
- **C. Use a refresh token instead** — shortest-lived secret, least exposure

Recommend **B or C**. A password in a text file is the worst of the three.

### Q3. Where will this file live?

- **A. Next to the toolkit** — simple, but easy to commit by accident
- **B. Outside any git repo** — safest
- **C. In the OS credential store** — most secure, least portable

If the user picks A, immediately create the `.gitignore` entry. Do not leave it
for later.

## Scaffolding the file

```powershell
.\scripts\variables.ps1 -Action init
```

This creates `VARIABLES.txt` from the template with commented placeholders, sets
restrictive file permissions, and appends the ignore rule if a git repo is
detected.

## Validating

```powershell
.\scripts\variables.ps1 -Action check
```

The validator reports, per variable:

| Result | Meaning |
|---|---|
| `OK` | present, non-empty, correctly formatted |
| `MISSING` | required for the selected app set but absent |
| `EMPTY` | key present, value blank |
| `PLACEHOLDER` | still contains `<...>` or `change-me` |
| `SUSPICIOUS` | looks like a different type than expected (e.g. a URL where a key belongs) |

Never print secret values. The validator shows `KEY=***` plus a character count
and a short fingerprint, which is enough to tell two keys apart without exposing
either.

Run it before every provisioning run.

## Managing over time

### Adding a variable

Append it, then re-run `-Action check`. Do not reorder existing lines; a diff full
of noise hides the one real change.

### Rotating a key

1. Generate the new key at the provider.
2. Replace the line **in place**.
3. Re-run `-Action check`.
4. Re-push whatever consumed it (for a cloud client, that means re-syncing
   settings; for a local app, restart it once).
5. Revoke the old key at the provider.

Rotating a leaked key without revoking the old one is a false sense of security.

### Removing a source

Delete the line and re-run the client's sync. **A full-replace endpoint deletes
anything you omit** — verify the source count afterwards matches intent.

### Checking what is actually in use

```powershell
.\scripts\variables.ps1 -Action used
```

Cross-references the variables against what the scripts reference, so you can spot
dead entries and keys nothing consumes.

## Security hygiene

| Practice | Why |
|---|---|
| `chmod 600` / restrictive ACL | Other local users cannot read it |
| Never echo values | Terminal scrollback and CI logs persist |
| Never commit | Add to `.gitignore` before the first commit |
| Back up encrypted | A plaintext backup is a second copy of the same risk |
| Delete when done | A provisioning box should not retain credentials |

### If the file leaks

1. **Revoke first**, rotate second. Assume the value is already used.
2. Rotate every credential in the file, not just the suspected one — you cannot
   know which line was read.
3. Check provider dashboards for unexpected usage.
4. Sweep the machine: shell history, editor swap files, `backups/`, clipboard
   managers.

## Deliberately absent from the template

The template ships with these **empty**, never pre-filled:

- Content source / repository URLs
- Any API key
- Account e-mail or password
- Vendor publishable keys

Vendor keys are discoverable at runtime from the vendor's own public
configuration. Hardcoding one here would rot on their next deploy and would imply
we ship it, which we do not.

## Common mistakes

| Mistake | Symptom | Fix |
|---|---|---|
| Quoting values | `MANIFEST="https://..."` leaves literal quotes | remove quotes |
| Spaces around `=` | value starts with a space; URL 404s | no spaces |
| BOM on first line | first key silently missing | save as UTF-8 without BOM |
| Splitting on all `=` | base64 payload truncated; manifest 404 | split on first `=` only |
| CRLF in values | copy from a Windows doc adds `\r` | the parser trims; verify anyway |
| Two `=` in a URL and naive parsing | truncated value | covered by first-`=` rule |

## Checklist before a provisioning run

- [ ] `VARIABLES.txt` exists and is not inside a git index
- [ ] `-Action check` shows no `MISSING` or `PLACEHOLDER`
- [ ] File permissions are restrictive
- [ ] A backup plan exists for any destructive step
- [ ] The user knows which values will be transmitted where
