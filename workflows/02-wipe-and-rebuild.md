# Workflow 02 — Wipe and Rebuild a Cloud Client's Configuration

**Goal:** replace an existing cloud-client configuration with a known-good one,
without leaving inherited data behind and without losing anything the user wants.

**When to use:** the user says "start clean", "remove the old profiles", "my old
addons keep coming back", or a previous configuration left residue.

---

## The core problem

These clients have **full-replace** sync endpoints. Two consequences:

1. Omitting an item from a push **deletes** it.
2. Inherited data from an earlier profile survives unless explicitly removed:
   addons, collections, library, watch history, and settings all persist per
   profile index.

A "clean" setup therefore requires deliberate deletion, not just overwriting.

---

## Step 1 — Inventory before destroying anything

Read everything first. This is your rollback plan.

| Item | Where | Why you need it |
|---|---|---|
| Profiles | profile-list endpoint | know every index that exists |
| Addons per profile | addons endpoint | know what you are about to delete |
| Collections | collections endpoint | can be megabytes of nested folders |
| Watch progress | history endpoint | personal data; confirm before deleting |
| Settings blobs | per platform | both `mobile`-class and `tv`-class rows |
| Media servers | if configured | may be user infrastructure |

Write each to a timestamped JSON file.

```powershell
# conceptually:
#   export <resource> -> backups/<timestamp>/<resource>.json
```

Then tell the user exactly what you found, using the counts **you actually read** —
not a template's numbers:

> "I found <N> profiles, <X> addons on profile <A> and <Y> on profile <B>, <Z>
> collection folders, and <W> watch-history entries. Backups are in
> `backups/<timestamp>/`. Everything except the profiles themselves can be
> restored. Proceed?"

**Checkpoint:** the user has seen the numbers and the backup location.

---

## Step 2 — Confirm scope explicitly

Ask, do not assume:

> "Which profile should survive? And do you want watch history kept or deleted?"

Three common answers, each with different handling:

| Answer | Action |
|---|---|
| "Only profile 1, keep history" | delete other profiles; leave history rows |
| "Only profile 1, delete everything" | delete other profiles *and* all content rows |
| "Fresh account, one profile" | as above, plus rename profile 1 |

---

## Step 3 — Delete content rows

Delete in this order so nothing is re-created by a surviving reference:

1. Addons
2. Plugins (if the client has them)
3. Collections
4. Library
5. Watch history / watched items
6. Settings blobs (reset, not delete — see step 5)

Verify row counts are zero after each delete. A `204` with rows still present means
the filter was wrong.

---

## Step 4 — Delete surplus profiles

A profile-list replace may leave an index outside the declared range alive. After
the replace:

1. List profiles again.
2. For every index you did not intend to keep, call the explicit delete-profile
   endpoint.
3. List a third time to confirm.

Do not skip the third listing. This is exactly where a "deleted" profile reappeared
in practice.

---

## Step 5 — Rebuild settings blobs

Two rules, both learned by breaking them:

**Rule A — every feature value must be a JSON object.** An array yields:

```
E ProfileSettingsSyncService: IllegalArgumentException: Element class ... is not a JsonObject
E StartupSyncService: Failed to pull profile settings blob, keeping local settings
```

**Rule B — build per platform.** `mobile`-class and `tv`-class blobs are separate
rows. A value correct in one is absent in the other until you write both.

Recommended approach: **round-trip**. Pull the (now empty) blob, set the values you
want, verify shape, push.

```python
bad = [(k, type(v).__name__) for k, v in blob["features"].items()
       if not isinstance(v, dict)]
assert not bad, bad
```

**Checkpoint:** push returns success **and** a re-pull shows your values.

---

## Step 6 — Re-add the sources from `VARIABLES.txt`

Read the manifest URLs from `VARIABLES.txt` — never retype them, never hardcode
them.

Push the complete list at once, in the order the user wants them to appear. Order
matters: stream resolvers are usually queried top to bottom.

**Checkpoint:** count and names match the file.

---

## Step 7 — Deal with the client's local cache

This is the step that makes the difference between "configured" and "actually
configured".

The app caches per-feature preference files locally. If its cache is empty at boot,
it may push its empty defaults **upward**, wiping your work.

Sequence:

1. Force-stop the app.
2. Confirm the process is gone.
3. Start the app once.
4. Read values **from the device**.
5. If values are missing locally, write them with the app stopped, then start once
   more.

```powershell
.\scripts\app-prefs.ps1 -Package <pkg> -Action stop
.\scripts\app-prefs.ps1 -Package <pkg> -Action list
.\scripts\app-prefs.ps1 -Package <pkg> -Action read -Name player_settings
```

**On a TV device without root**, you cannot read another app's prefs. In that case
the only reliable verification is the user looking at the settings screen. Ask:

> "Open Settings → Playback. Do the audio and subtitle languages show Spanish
> (Latin America) first and Spain second?"

---

## Step 8 — Verify

Use [`verification.md`](../reference/verification.md). Present the three-column report:

```
Requested            Server state     Device state
-------------------- ---------------- ----------------
4 addons             4 present        4 present
Profile "X"          present          present
Audio primary        es-419           es-419
```

Any disagreement is a failure. The device is the truth.

---

## Step 9 — Hand over

State clearly:

- What persists and what does not
- Anything device-local that will need re-entering after a reinstall
- Where the backups are
- That the old credentials should be rotated if the wipe was due to a leak

---

## Rollback

If the user dislikes the result:

1. Restore addons by pushing the exported list.
2. Restore history/collections by re-pushing the exported rows, if the client
   exposes an import path. Many do not — say so honestly rather than promising a
   restore that cannot happen.
3. Profiles cannot be un-deleted; they must be recreated by index and name.

Be explicit about which parts are and are not reversible **before** starting.
