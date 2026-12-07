---
name: cloud-client-config
description: Configure a Supabase-backed Android media client through its public server API — authenticate without triggering rate limits, manage profiles, replace addon manifests safely, set per-platform settings blobs, and reconcile server state with the device when they disagree. Use when a streaming client stores accounts, profiles, addons, library or settings in the cloud and you need to configure it programmatically rather than tapping through the UI.
---

# Cloud Client Configuration

This skill is written against the general shape of Supabase-backed clients. Names
in angle brackets are placeholders; discover the real ones from the vendor's
documentation and the app's own public configuration before you use them.

## This is a default path, not an interview

When the user asks to configure Nuvio or Stremio, the contents are already decided:
addons, ordering, language policy, collections and badges all have recorded,
measured procedures. **Ask one question** — credentials, or fictional accounts —
and then execute. Do not ask which badge set, which addons, or which language.

The only other facts worth asking for are ones that cannot be invented: a debrid
API key, or a TV device-link code (which expires in ~5 minutes).

**Read the vendor's API docs first.** Nuvio publishes a public Server API reference
at **https://nuvio.tv/docs/server-api** covering authentication, profiles, addons,
library, watch progress, watch history, collections, and per-profile settings. If a
vendor publishes specification like that, follow it — this skill covers the
operational hazards that API docs rarely mention.

> **Reading that page programmatically.** It is a Next.js app, so a plain fetch
> returns hydrated markup, not prose. The endpoint list lives inside the
> `self.__next_f.push([1,"…"])` payloads: concatenate them and parse the escaped
> JSON, then match `(GET|POST|PUT|PATCH|DELETE)\s+(/…)`. Measured on 2026-11: **37
> endpoints**, including `POST /auth/v1/signup`, `POST /auth/v1/token` and the
> `sync_*` RPCs. `/docs`, `/docs/api`, `/server-api` and `docs.nuvio.tv` are all 404
> or non-resolving — `/docs/server-api` redirects from `/docs` and is the live one.
>
> The docs page does **not** document the TV device-link flow (`/link` + short code).
> That lives in the web app: `nuvio.tv/link` calls `verify` and then `approve`, and
> the endpoints are in `/_next/static/chunks/app/link/page-*.js`. Do not assume the
> REST reference covers it.

## Discovering the backend

Most such clients ship a runtime config file that names their backend and the
public key intended for clients. For Nuvio the documented shape is:

| Service | Base URL |
|---|---|
| REST API | `https://api.nuvio.tv/rest/v1/` |
| Auth | `https://api.nuvio.tv/auth/v1/` |
| Edge Functions | `https://api.nuvio.tv/functions/v1/` |

The publishable key is documented at
https://nuvio.tv/docs/server-api under "Publishable key". Use the documented key;
do **not** hardcode one into your scripts — it rotates, and shipping it implies
ownership you do not have.

No confirmation is needed to use the vendor's documented host and publishable key:
it is what the client itself uses, and the user asked you to configure that client.
State it once in your summary, not as a blocking question.

## Authentication

### Prefer a session the app already created

The app persists a session after a manual login. Reusing it avoids the password
grant entirely, and the password grant is the one that gets throttled.

Two safe ways to obtain it:

1. **Ask the user to sign in through the app once**, then read the persisted
   session from the app's storage. Requires root and the app stopped.
2. **Ask the user to run the app's own "sign in with link" flow**, which yields a
   device-authorised session without touching a password.

For Nuvio the persisted session is a plain JSON string inside
`/data/data/com.nuvio.tv/shared_prefs/com.nuvio.tv_preferences.xml` under the key
`sb-api-nuvio-tv-session` (HTML-escaped). It contains `access_token`,
`refresh_token` and the `user` object. With root:

```powershell
$xml = (adb shell "su -c 'cat /data/data/com.nuvio.tv/shared_prefs/com.nuvio.tv_preferences.xml'") -join "`n"
$tok = [regex]::Match([System.Net.WebUtility]::HtmlDecode($xml),
                      '"access_token":"([^"]+)"').Groups[1].Value
```

That token is good for 7 days (`expires_in: 604800`) and lets you operate the
account without spending a single password-grant attempt.

### The TV device-link flow (Nuvio)

A TV client shows a 6-character code (`F7R-M59`) that expires in about five
minutes. The server API docs do **not** describe this flow; it lives in the web app
at `nuvio.tv/link`, whose chunks call two RPCs:

| Step | Call | Body |
|---|---|---|
| Verify | `POST /rest/v1/rpc/get_device_login_session` | `{ "p_user_code": "F7R-M59" }` |
| Approve | `POST /rest/v1/rpc/approve_device_login_session` | `{ "p_user_code": "F7R-M59" }` |

Both require a signed-in session. With only the publishable key the server answers
`{"code":"42501","message":"permission denied for function get_device_login_session"}`
— by design, since authorising a device is an account action. The code is consumed
on approval; a repeat call returns `Invalid or expired device code`.

Creating the account first is trivial and needs no email confirmation:
`POST /auth/v1/signup` returns `access_token` with `confirmed_at` already set, so an
`@example.com` address works immediately.

### Refresh over password

If you hold a refresh token:

```
POST /auth/v1/token?grant_type=refresh_token
{ "refresh_token": "<token>" }
```

Refresh is normally **not** subject to the login throttle, returns a fresh access
token, and is the right move when a password grant returns `429`.

### When you hit `429`

Signature: `Too many requests` on `grant_type=password`.

Do not retry in a loop — each attempt extends the window. Options, in order:

1. Have the user sign in through the UI once; reuse the session.
2. Use `grant_type=refresh_token`.
3. Wait. Minutes, not seconds.

Verify any token you hold:

```
GET /auth/v1/user     → 200 with the expected id
```

## Profiles

Profiles are indexed 1..N and **every other resource is scoped by that index**.
Addons, library, history, settings and collections all belong to a profile.

Two operations matter:

| Operation | Behaviour | Hazard |
|---|---|---|
| Replace profile list | full replace across slots `1..N` | profiles you omit are **deleted** |
| Delete profile data | removes all data for one index | irreversible |

**Profile deletion is the one destructive step that still needs a confirmation.**
Configure everything else without asking, but never delete a profile silently —
that removes its addons, library, history and collections irreversibly. Read the
real indices, state them, and confirm:

> "Your account has profiles at indices <A>, <B> and <C>. Index <A> is named
> '<name-a>', index <B> is '<name-b>'. I'm about to keep only index <A>. The
> addons, library, history and collections belonging to the other indices will be
> deleted permanently. Confirm?"

Creating or configuring the profile the user asked for is not a destructive act and
needs no confirmation.

Note the trap: a full-replace profile push may not remove a profile at an index
outside the declared range. After a replace, **list profiles again** and delete any
survivors explicitly.

## Addons - the full-replace trap

The addon sync endpoint replaces the whole list. A partial push deletes the rest.

For the two-addon stream/metadata stack this skill is usually paired with, the
configuration, language-ordering and manifest-verification rules live in
[`aiostreams-aiometadata`](../aiostreams-aiometadata/SKILL.md). Read that before
choosing *what* to install; the mechanics of installing it are here.

The concrete endpoints and payload shapes for both Nuvio and Stremio — including the
TV device-link flow, which is not in the vendor docs — are in
[`nuvio-stremio-procedure.md`](../../reference/nuvio-stremio-procedure.md).

Two shapes, worth knowing before you write a line:

**Nuvio** (`POST /rest/v1/rpc/sync_push_addons`) takes a flat, normalised list:

```json
{ "p_profile_id": 1,
  "p_addons": [ { "url": "...", "name": "...", "enabled": true, "sort_order": 0 } ] }
```

It keys deduplication on `md5(url)` per user and profile, and answers
`204 No Content`.

**Stremio** (`POST https://api.strem.io/api/addonCollectionSet`) takes the whole
manifest object per addon:

```json
{ "authKey": "...",
  "addons": [ { "transportName": "http", "transportUrl": "...",
                "manifest": { "id": "...", "types": [...], "resources": [...],
                              "catalogs": [...], ... } } ] }
```

Pushing a trimmed manifest (`{id, name, version}`) makes the Android client fail to
deserialise with `AddonsPulledFromApi: Serialization error: … missing field 'types'`.
A manifest with too many catalogs fails the write with
`{"code":20004,"message":"Max descriptor size reached"}` — measured with 109
catalogs / 54 KB; trimming to 26 brought it to 9 KB and it passed.

Always:

```
1. GET the current list for the profile
2. merge your additions with what is there
3. POST the complete merged list
```

Then verify by count and by name, not by HTTP status alone:

```
expected count == returned count
every expected name present
every intended entry enabled
```

> **Getting the count right.** On Nuvio, `Invoke-RestMethod` over
> `/rest/v1/addons?select=*` returns an object that prints as `System.Object[]`
> and whose `.Count` is `1`, no matter how many rows there are. Read the response
> with `Invoke-WebRequest` and `ConvertFrom-Json` on `.Content`, or you will
> believe a successful push failed — or worse, report a count you never verified.

### The client caches addon manifests

Both clients cache on disk, and neither re-fetches on launch by itself:

| Client | Cache | What forces a re-read |
|---|---|---|
| Nuvio | `shared_prefs/addon_manifest_cache.xml` | force-stop + relaunch (measured: 163 KB → 9.6 KB, stale entries purged) |
| Stremio | `shared_prefs/core.xml`, whole profile | **nothing short of editing the profile** — see below |

Stremio persists its entire profile, addon array included, and reuse it verbatim.
A correct server-side write will leave the device showing the old list forever.
The fix is to write `core.xml` with the app dead, then re-read it after boot; the
full procedure (HTML-encode, `chown u0_a<uid>`, verify in three levels) is in
[`nuvio-stremio-procedure.md`](../../reference/nuvio-stremio-procedure.md).

If the user explicitly wants a clean slate, that is fine — but say the word
"delete" in the confirmation so it is unambiguous:

> "This will delete all 7 existing addons and install your 5. Proceed?"

That confirmation applies to **replacing an existing list the user did not ask you
to change**. Building the standard stack on a fresh account, or on one whose addon
list you were asked to configure, is the task itself — do not stop to ask.

## Settings blobs

### Two shapes you must respect

1. **Blobs are per-platform.** `<platform>` is usually distinct per client type
   (`mobile`, `tv`, …). They are separate rows with separate values. Configure
   each one the user will actually use.
2. **Every feature value must be a JSON object.** Not an array, not a bare string.

Violating (2) produces exactly this and the app silently keeps local defaults:

```
E ProfileSettingsSyncService: Failed to pull profile settings blob
E ProfileSettingsSyncService: java.lang.IllegalArgumentException: Element class dd.f is not a JsonObject
E StartupSyncService: Failed to pull profile settings blob, keeping local settings
```

The cause is almost always a language difference between your tooling and the
serialiser: Python `{}` is an object, `[]` is an array. If you build a minimal
skeleton for a "list-like" feature and write `[]`, you have broken the blob.

Audit before every push:

```python
bad = [(k, type(v).__name__) for k, v in blob["features"].items()
       if not isinstance(v, dict)]
assert not bad, bad
```

### Prefer round-trip over authoring

The safest way to change one value is to pull the blob, mutate the one key, and
push it back. Authoring a fresh skeleton loses fields the app expects and risks
the shape bug above.

```python
blob = pull(platform)
blob["features"]["player_settings"]["preferred_audio_language"] = \
    {"type": "string", "value": "es-419"}
assert all(isinstance(v, dict) for v in blob["features"].values())
push(platform, blob)
```

### Order of operations (this sequence matters)

```
1. Force-stop the app
2. Confirm the process is gone
3. Push the blob
4. Start the app once
5. Read the value back FROM THE DEVICE
6. Do not push again
```

Step 6 is not paranoia. Once the app boots, it owns the blob. If its local cache
was empty, it will push its defaults upward and overwrite you — you will see your
value vanish from the server while you are looking away.

## Reconciling when server and device disagree

**The device is the truth.** Work through this in order:

| Symptom | Likely cause | Action |
|---|---|---|
| Server has value, device does not | app pushed its empty defaults upward on boot | push with app stopped, start once, re-read |
| Device has value, server does not | app did not sync yet | leave it; the app will sync, or force a sync via its UI |
| Neither has it | push failed silently | check the response body, not just the status code |
| Server value reverts after you write | live-process write lost on exit | see the prefs rule below |

### The live-process rule

Android keeps `SharedPreferences` in memory per process. If you write an
app's preference file while the process is alive, the app flushes its cached copy
over your edit when it exits. This is why a "successful" write can evaporate.

Always: force-stop → confirm `pidof` is empty → write → start once.

And fix ownership, or the app cannot read what you wrote:

```bash
uid=$(dumpsys package <pkg> | grep -m1 userId= | grep -o '[0-9]\+')
chown u0_a$uid:u0_a$uid <file>
chmod 660 <file>
```

`scripts/app-prefs.ps1` enforces all of this.

## Destructive operations

Before any wipe:

1. **Export first.** Dump addons, collections, library, history to timestamped
   JSON. Cheap insurance.
2. **Confirm in words.** "Delete all addons" is unambiguous; "clean up" is not.
3. **Count after.** Verify the rows are actually gone.
4. **Tell the user where the backup is.**

Clearing app data locally (`pm clear`) also destroys the local session. Warn that
the user will have to sign in again.

## Settings that are device-local, not cloud-synced

A key can exist on the server and still be absent on the device if the client
stores that feature locally. When you verify, read the device store. A value that
is correct in the API response and missing on device is a **failed** configuration,
not a successful one.

## Completion criteria

- [ ] Authentication verified against the user endpoint
- [ ] Profiles match the user's intent, with no survivors at other indices
- [ ] Addon count and names verified on server **and** device
- [ ] Both platforms' blobs valid and populated
- [ ] Every `features` value is a JSON object
- [ ] No `not a JsonObject` in logcat
- [ ] Backups of every destructive change
- [ ] Credentials read from `VARIABLES.txt`, never echoed
