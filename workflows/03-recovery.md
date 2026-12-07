# Workflow 03 — Recover a Broken Configuration

**Goal:** diagnose why a configuration that "worked" is no longer working, without
making it worse.

**When to use:** app shows defaults, settings revert, addons disappeared, app is
signed out, or the user says "it was fine yesterday".

---

## Principle: read before you write

Every recovery attempt that starts with a write has a decent chance of destroying
the evidence. Read state first, in this order.

---

## Step 1 — Establish what "broken" means

Ask precisely. The answer selects the branch.

> "Which of these is happening?"
>
> - **A. The app shows its defaults** — my settings are gone
> - **B. My addons are missing or empty**
> - **C. I'm signed out**
> - **D. It says it's configured but nothing plays**
> - **E. The app won't start at all**

---

## Branch A — settings reverted

### Diagnose

1. Is the value present on the **server**?
2. Is it present on the **device**?

| Server | Device | Diagnosis |
|---|---|---|
| yes | no | app never pulled, or pulled then re-pushed defaults |
| no | yes | app has not synced up yet |
| no | no | the write never landed |
| yes | yes | not a sync problem — look at how the app reads it |

### Likely cause: the boot-time overwrite

If the app started with an empty local cache, it pushes its own defaults upward.

Evidence: the blob's `updated_at` is recent and you did not cause it.

### Remedy

```
1. Force-stop the app
2. Confirm it is stopped
3. Write the values
4. Start the app once
5. Re-read from the device
6. Do not write again
```

### If the app refuses to re-pull

Some clients record that a startup sync already happened and skip future pulls.
Delete that bookkeeping entry so the next boot does a full pull. Look for a file
whose name suggests sync state (for one implementation it was
`startup_sync_state.preferences_pb`).

Ask before deleting: *"This file only tracks whether a sync has run. Removing it
makes the app re-pull from the server on next start. Safe to delete — OK?"*

---

## Branch B — addons missing

### Diagnose

Count addons on server and on device.

| Server | Device | Diagnosis |
|---|---|---|
| 0 | 0 | a full-replace push with an incomplete list deleted them |
| >0 | 0 | device has not synced, or fetched manifests failed |
| 0 | >0 | device is stale; will overwrite server on next sync |
| >0 | >0 | not an addon-list problem; likely a failing manifest |

### Likely cause 1: full-replace deletion

Somebody pushed a partial list. Check backups.

### Likely cause 2: an unreachable manifest

A single manifest timing out can make the whole addon list fail to load in some
clients. Test each manifest URL directly:

```powershell
foreach ($u in @($manifest1, $manifest2)) {
    try {
        $r = Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 30
        "$($r.StatusCode)  $u"
    } catch { "FAIL  $u  $($_.Exception.Message)" }
}
```

A `522` or a timeout means the source's own server is down. That is **not** a
configuration fault, and removing the entry silently is the wrong fix. Tell the
user:

> "One of your addons points at a server that is currently down (HTTP 522). Your
> config is fine; that addon will start working when their server returns. Do you
> want to keep it, or remove it for now?"

---

## Branch C — signed out

### Diagnose

Check whether a session still exists locally and whether the token is still valid.

### Likely causes, in order

1. **Token expired** — normal, should auto-refresh. If it did not, the refresh
   token is invalid.
2. **Session file corrupt or missing** — often after the app data was cleared.
3. **Session was rejected at parse time** — see `E-AUTH-SESSION-SCHEMA` if you
   injected one.

### Remedy

Do not attempt a password login in a loop; providers throttle it (`429`). Instead:

1. Ask the user to sign in once through the app UI.
2. Or use their refresh token out of band to mint a fresh access token.

If the user wants you to reuse the session they created, note that this needs root
or a rooted workflow to read the app's storage. On a stock TV, you cannot — ask
them to sign in, and stop.

---

## Branch D — configured but nothing plays

Separate the layers:

| Layer | Test | If it fails |
|---|---|---|
| Addon reachable | fetch manifest URL | their server is down, not your config |
| Stream resolvers present | count stream-type addons | add a resolver |
| Debrid authorized | check the provider's own account page | re-authorize the key |
| Player works | play a local file | device codec limitation |
| Language tracks | inspect the stream's tracks | wrong preferred language |

Ask for one specific failing title, then investigate that one rather than the
whole config.

Common TV-specific cause: the stream is HEVC/10-bit and the device cannot decode
it. A Fire TV Stick 2nd-gen will fail where a 4K Max will not.

---

## Branch E — app won't start

```powershell
.\scripts\device-connect.ps1 -HostAddress <ip>
.\scripts\verify.ps1 -Package <pkg>
```

Read the crash buffer top-down — the first exception names the cause.

Options, escalating:

1. Force-stop and relaunch
2. Clear app cache (not data)
3. Reinstall the same version over itself
4. Clear app data (destroys local session — warn first)
5. Reinstall a different version

---

## Step 2 — Document what you changed

Before each fix, note:

- What you believed was wrong
- What you changed
- The evidence afterwards

If three fixes fail, stop. Three failed hypotheses means the mental model is wrong,
not that the fourth guess will work. Re-read the state from scratch.

---

## Step 3 — Prevent recurrence

| Recurrence | Prevention |
|---|---|
| Settings revert after every boot | confirm the exact boot order in workflow 02 step 7 |
| Addons vanish | never push a partial list; always pull-merge-push |
| Signed out repeatedly | check whether the refresh token is being persisted |
| App crashes after update | pin the known-good version |

---

## Never do these during recovery

- Do not re-push everything "just in case" — it destroys evidence
- Do not delete backups to "start fresh"
- Do not clear app data before exporting what you can
- Do not retry a rate-limited login in a loop
