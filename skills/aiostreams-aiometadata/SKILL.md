---
name: aiostreams-aiometadata
description: Configure AIOStreams (stream aggregation, debrid, filtering, sorting) and AIOMetadata (catalogs, artwork, metadata) as a pair for Latin-Spanish ("latino") content, from an empty state to a verified install. Covers choosing an instance that allows the stream types you need, driving both addons through their HTTP APIs instead of the web UI, the schema enums that reject invented values, size filters that silently remove every 4K result, addon pinning that defeats language sorting, and injecting the resulting manifest URLs into a cloud-synced Android client. Use when setting up a Stremio-compatible stack, unifying multiple stream addons behind one list, adding a debrid service, getting catalogs and posters in Spanish, or when streams return empty or non-Latino results despite a correct-looking configuration.
---

# AIOStreams + AIOMetadata for Latino content

Two addons, deliberately split by job:

| Addon | Owns | Never does |
|---|---|---|
| **AIOMetadata** | Catalogs, posters, logos, synopsis, ratings, search, anime | Streams |
| **AIOStreams** | Sources, debrid, filtering, sorting, formatting, dedupe | Catalogs |

Installing one without the other gives a half-working stack: AIOStreams alone shows
Cinemeta's plain rows; AIOMetadata alone has beautiful rows that play nothing.

Both expose **HTTP APIs**. Prefer them over browser automation: they are
deterministic, give structured validation errors, and are scriptable. A browser
adds a DOM that changes; the API does not.

---

## Phase 0 - Intake

Ask before configuring anything.

### Q1. Which instance?

This is the decision that breaks setups most often, and the public instances
documented at `https://aiostreams.org/getting-started/public-instances` differ in a
way that is not obvious from their names: some **forcibly disable stream types**.

- The **ElfHosted public** instance forces P2P, HTTP and Live **off**
  (`DISABLED_STREAM_TYPES`) and runs with its media server disabled.
- Community instances (e.g. Yeb's) leave P2P on.

If the user has no debrid service and the instance disables P2P, they get **zero
streams** and will read it as "the addon is broken". Ask which they have before
picking:

> "Do you have a debrid service (Real-Debrid, TorBox, Premiumize, Easynews), or
> will you rely on P2P torrents? If you're on P2P, the ElfHosted public instance
> won't work - it disables that stream type at the server level."

Self-host when the user needs the Usenet engine, a release blocklist, or Sonarr /
Radarr integration - those are documented as own-instance features.

#### Read the instance's preset list before choosing it

`GET /api/v1/status` → `data.settings.presets[]` publishes `ID` **and** a `DISABLED`
block per preset. Instances differ on which presets they allow, and a disabled preset
fails the whole `POST /api/v1/user` with a human-readable rejection:

```
USER_INVALID_CONFIG  Addon Torrentio TB is disabled: Private instances only
```

Measured 2026-12:

| Instance | Version | `torrentio` | Regex filters |
|---|---|---|---|
| `aiostreams.elfhosted.com` | 2.39.0 | disabled (private instances only) | denied to untrusted users |
| `aiostreams.fortheweak.cloud` | 2.38.1 | **enabled** | denied to untrusted users |

Consequence measured on the same title and the same config: ElfHosted returned 6
Latino releases out of 1493; `fortheweak.cloud` returned **35 of 1790**. Pick the
instance that actually serves the presets the user needs, and check the response
before building the config — do not assume a public instance is neutral.

### Q2. Which language, and is it required or preferred?

Not the same thing, and the difference decides the whole design. See
[Language: required vs preferred](#language-required-vs-preferred).

### Q3. Debrid or P2P

Debrid changes size limits, caching expectations and which stream types to prefer.
Ask for the service *and* whether the account is in good standing - a debrid
account in **cooldown** will report valid credentials while refusing to fetch
anything uncached.

---

### The filename markers that actually identify Latino

**The markers are independent, not a combined format.** A release may carry
`dual-lat`, or `cinecalidad`, or `latino`, or a bare `-Lat` suffix — one, the other,
or several. A pattern that requires two of them together (or assumes the full
`dual-lat-cinecalidad` form) silently drops most of the catalogue.

| Marker | Example filename | Notes |
|---|---|---|
| `Latino` | `Matrix.Dvdrip.Audio.Latino.avi` | the explicit word |
| `dual-lat` / `Dual-Lat` / `DUAL.LAT` / `dual_lat` | `Matrix.1999-1080p-dual-lat.mkv` | dual audio with a Latin track |
| `cinecalidad` | `Movie.2024.1080p.WEB-DL-cinecalidad.mx.mkv` | site tag; often appears **without** `dual-lat` |
| `-Lat` / `.Lat` suffix | `Origen.2010.DVDRip-Lat.mp4` | bare abbreviation |

Union of all four, validated against 29 real filenames with 0 false positives and
9/9 on single-marker cases:

```
([Ll][Aa][Tt][Ii][Nn][Oo]|[Dd][Uu][Aa][Ll][ ._-]?[Ll][Aa][Tt]|[Cc][Ii][Nn][Ee][Cc][Aa][Ll][Ii][Dd][Aa][Dd]|[-_. ][Ll][Aa][Tt]` `(?![A-Za-z]))
```

Three things to get right:

1. **No `(?i)` flags** — the engine is JavaScript (see `E-AIO-PCRE-REGEX`). Every
   letter needs the `[Ll]` class treatment.
2. **`[ ._-]?` is optional on purpose** — covers `dual-lat`, `dual.lat`, `dual_lat`,
   `duallat`, `DUAL LAT`.
3. **The `(?!` `[A-Za-z])` guard** on the bare suffix stops `Latvia` and `LATAM` from
   matching. `LATAM` usually means region, not Spanish audio.

To add a new marker, **append another alternative**; never restructure the existing
ones.

Castellano, to be pushed down, is `[Cc][Aa][Ss][Tt][Ee][Ll][Ll][Aa][Nn][Oo]`. A file can
carry both markers (`ENG LATINO CASTELLANO …`), which is why the two patterns are
separate with opposite signs.

### The sources decide what is even available

A correct regex cannot rank a release that was never fetched. Measured on
`Street Fighter (2026)`, same title and config, only the presets changing:

| Presets configured | Rows | Latino releases found |
|---|---|---|
| Comet + MediaFusion | 106 | 0 |
| + Peerflix + Knaben | 211 | 1 |
| + TorrentsDB + TorrentGalaxy | **375** | **3** |

**TorrentsDB is the highest-value addition for Latin content.** Its default
`providers` include the regional indexers where Latino releases live — `torrentcsv`,
`rutor`, `torrent9`, `ilcorsaronero`, `yts`, `1337x`, `knaben`, `thepiratebay`,
`rargb`. TorrentGalaxy is where most `dual-lat-cinecalidad` releases originate.

`useMultipleInstances: true` matters too: with it off, each addon queries a single
instance and returns a narrow slice.

### Marking a file as cached: `excludeUncached` does not work on P2P

`excludeUncached: true` leaves P2P results untouched, because `filterer.ts` tests
`stream.service?.cached === false` and `stream.service` is `undefined` when the result
did not come from a debrid. Measured: 1810 uncached rows survived it.

The expression that works:

```json
"excludedStreamExpressions": [
  { "expression": "negate(cached(streams), streams)", "enabled": true }
]
```

Do not use `cached(streams) == streams ? …`: `==` does not compare array contents in
SEL and the expression excludes everything.

## Language: required vs preferred

`requiredLanguages` **filters**. `preferredLanguages` **ranks**. They are not
interchangeable.

The filter's documented behaviour is the trap:

> Streams in other languages are left out, **apart from ones tagged Original, Dual
> Audio, Multi, Dubbed or Unknown**, unless Strict Language Filtering is also on.

So `requiredLanguages: ["Latino"]` **removes every `Multi`, `Dual Audio` and
`Original` release** - which is where most good Latino material lives. A `[Multi]`
release usually carries a Spanish-Latino audio track.

Supported values include `Latino` (which normalises to `es-MX`, not `es-ES`),
`Spanish`, `Original`, `Dual Audio`, `Multi`, `Dubbed`, `Unknown`. Confirm the
current list from the instance's filter UI rather than assuming.

### Recommended shape for a Latino-first user

**`Spanish` is `es-ES` — it is Castellano, not Latino.** A user who says
"latino, not castellano" means it literally, and the obvious list below violates
it:

```
# WRONG for a "latino, not castellano" user: "Spanish" ranks es-ES
requiredLanguages:  []
preferredLanguages: ["Latino", "Spanish", "Multi", "Dual Audio"]
```

Measured shape that respects it:

```
requiredLanguages:  []                                       # filter nothing
preferredLanguages: ["Latino"]
rankedRegexPatterns: [
  { pattern: "([Ll][Aa][Tt][Ii][Nn][Oo]|[Dd][Uu][Aa][Ll][ ._-]?[Ll][Aa][Tt]|[Cc][Ii][Nn][Ee][Cc][Aa][Ll][Ii][Dd][Aa][Dd]|[-_. ][Ll][Aa][Tt]` `(?![A-Za-z]))",
    name: "Latino",     score:  1000 },
  { pattern: "[Cc][Aa][Ss][Tt][Ee][Ll][Ll][Aa][Nn][Oo]", name: "Castellano", score: -1000 }
]
```

That first pattern is not decoration: `dual-lat`, `cinecalidad` and bare `-Lat`
suffixes are where most Latino releases actually live, and a naive `[Ll]atino` misses
them. See [The filename markers that actually identify Latino](#the-filename-markers-that-actually-identify-latino).

`Multi` / `Dual Audio` / `Original` are where most good Latino material lives, but
also where Castellano lives — so do not list them as *preferred*. Keep them
included by leaving `requiredLanguages` empty, and let the pattern scores sort
them.

Language preference is then enforced by **sorting**, not by exclusion:

```
sortCriteria.global = [
  { key: "regexScore", direction: "desc" },   # filename text is the reliable signal
  { key: "language",   direction: "desc" },
  { key: "resolution", direction: "desc" }
]
```

`direction: "desc"` is what means "preferred languages first". The ascending
description of this criterion is literally *"streams that are not in your preferred
language list are preferred"* - get this backwards and you rank the opposite.

**Why `regexScore` leads, measured on tt0133093:** with `language` first, generic
`Multi`/`Spa` 2160p releases tie with real Latino ones and win the tie on
resolution — the top 3 were all non-Latino. With `regexScore` first, the top 2 are
explicit Latino releases and the first Castellano lands at position 41. Language
inference from a title alone is too coarse; the filename regex is not.

The regex engine is **JavaScript**, not PCRE: `(?i)` is rejected outright with
`Invalid regular expression: … Invalid group`. Use character classes.

**Anime is the exception.** Latino anime exists but is scarce. Leading with
`language` fills the list with mediocre results that merely claim the tag:

```
sortCriteria.anime = [ { key: "resolution", direction: "desc" },
                       { key: "seeders",    direction: "desc" } ]
```

Switch to the strict shape only if the user explicitly accepts fewer results in
exchange for guaranteed audio: `requiredLanguages: ["Latino"]` **plus** Strict
Language Filtering.

---

## The schema rejects invented values

Both addons validate on write. AIOStreams returns `USER_INVALID_CONFIG` naming every
offending path, e.g.:

```
preferredAudioTags.0: Invalid option: expected one of "Atmos"|"DD+"|"DD"|...
preferredStreamTypes.0: Invalid option: expected one of "p2p"|"live"|...|"debrid"|...
proxy.id: Invalid option: expected one of "builtin"|"stremthru"|"mediaflow"
```

Read the actual enums from the instance or the source rather than guessing. The
values that most often get invented:

| Field | Plausible-but-wrong | Valid |
|---|---|---|
| `preferredAudioTags` | `Latino`, `Español`, `DDP`, `EAC3`, `AC3` | `Atmos`, `DD+`, `DD`, `DTS:X`, `DTS-HD MA`, `DTS-HD`, `DTS-ES`, `DTS`, `TrueHD`, `PCM`, `OPUS`, `FLAC`, `AAC`, `Unknown` |
| `preferredEncodes` | `x265`, `x264` | `AV1`, `HEVC`, `AVC`, `VC-1`, `XviD`, `DivX`, `MPEG-4`, `Unknown` |
| `preferredStreamTypes` | `cached` | `p2p`, `live`, `stremio-usenet`, `archive`, `usenet`, `debrid`, `http`, `external`, `youtube`, `error`, `statistic`, `info` |
| `proxy.id` | `none` | `builtin`, `stremthru`, `mediaflow` |

**Language is not an audio tag.** There is no `Latino` in `preferredAudioTags`; put
it in `preferredLanguages`.

**To disable a proxy, do not rename its id.** `PROXY_SERVICES` has no "none"
member. Set `enabled: false` and leave the id alone.

---

## Two failures that produce an empty or wrong list

Both look like "the addon is broken". Both are configuration.

### 1. A size filter that removes every 4K result

Common in shared templates: a 20 GB global ceiling. In the removal report this
appears as a single line, easy to miss:

```
Removal Reasons
  Size (302)   302x > 20 GB
```

4K remuxes routinely exceed 60 GB. Raise the ceiling before concluding that nothing
plays. A usable per-resolution shape:

```json
"size": {
  "global": { "movies": [0, 60000000000], "series": [0, 20000000000] },
  "resolution": {
    "2160p": { "movies": [0, 80000000000], "series": [0, 40000000000] },
    "1080p": { "movies": [0, 30000000000], "series": [0, 15000000000] },
    "720p":  { "movies": [0,  8000000000], "series": [0,  5000000000] }
  }
}
```

Values are bytes. Keep `excludedQualities` to genuinely unwanted sources
(`CAM`, `TS`, `TC`, `SCR`) and let ranking handle the rest - do not `require`
BluRay/WEB-DL, because much Latino material is `HDRip`, `DVDRip` and `HDTV`.

### 2. Pin position defeats sorting

Custom addons carry a `pinPosition` (`top` / `bottom`). A pinned addon's results are
placed at that end of the list, **bypassing every sort criterion**. Symptom: a
correct `language` ranking exists but Latin streams land at positions 9, 14, 98.

Omit the property to let sorting own the order. Note that `null` is rejected
outright -

```
Option pinPosition must be a string, got object
```

- so **remove the key**, do not set it to null.

---

## Diagnosing with the statistics stream

Do not guess why a list is empty. Temporarily enable the diagnostic streams, query,
then turn them off again:

```
hideErrorsForResources = ["catalog","meta"]        # show stream errors
statistics = { enabled: true, position: "top",
               statsToShow: ["addon","filter","timing"],
               showFilterStatsOnNoStreams: true }
```

The response then carries one row per addon (`Scrape Summary`) plus a
`Removal Reasons` row naming each filter and how many streams it dropped:

| Observed | Meaning |
|---|---|
| `1x http`, `215x p2p` under *Disabled Stream Types* | the **instance** blocks them, not your config |
| `Size (302)  302x > 20 GB` | size ceiling too low |
| `Excluded Uncached (254)` | debrid-only-cached policy, or account in cooldown |
| `Excluded Visual Tag (12)  12x 3D` | expected if 3D is excluded |
| `Failed to fetch manifest for <addon>` | addon dead or unreachable |

Turn statistics off before handing over; they are for diagnosis, not for viewing.

---

## Dead addons in an old template

Templates rot. Two categories, both fatal to `POST /api/v1/user` because creating a
config **validates every addon's manifest synchronously**:

- **Retired addons.** The server answers with a human-readable rejection, e.g.
  *"AIO Subtitle has been removed: Addon is no longer hosted."* Remove it; there is
  no configuration that revives it.
- **Dead domains.** `fetch failed` / DNS `NXDOMAIN`. Confirm with a DNS lookup
  rather than assuming a transient network error, then remove.

Check every `manifestUrl` before adopting a template:

```powershell
# expect HTTP 200 and a JSON body with an "id"
Invoke-WebRequest $manifestUrl -TimeoutSec 20 -SkipHttpErrorCheck
```

A custom addon needs no account, so it can be added by manifest URL alone. But
**most community stream addons carry no debrid**: they return P2P-only results.
Against an instance that disables P2P they contribute nothing, and against a
debrid setup they must be paired with your service in the aggregator to be useful.

---

## Driving AIOMetadata

### Creating a configuration

```
POST /api/config/save     { "config": {...}, "password": "..." }
  -> { "userUUID": "...", "installUrl": "..." }
```

The manifest is then `/stremio/<userUUID>/manifest.json`.

Validation is narrow: `config` and `password` required, plus a **catalog cap**,
tag-name length, and one required key rule worth knowing:

> `tmdb` is required **unless the instance supplies its own**
> (`BUILT_IN_TMDB_API_KEY`).

So a config with empty `apiKeys.tmdb` validates on an instance with a built-in key
and fails on one without. Same for artwork:

> Selecting `fanart` as an art provider makes `apiKeys.fanart` **required**, with
> no built-in fallback.

If the user will not supply a Fanart key, point `logo` at `tmdb`/`tvdb` instead.
Server-computed fields (`sessionId`, `configHash`, `configVersion`) are generated on
save - do not send them.

### Catalogs and a sane home

A mature config can hold hundreds of catalog entries, effectively all enabled,
which produces an unmanageable home screen. Curate by intent and keep the rest
**hidden, not deleted**:

- `showInHome: false` - reversible in a click, no data lost
- `enabled: false` - counts as disabled and is what the catalog cap measures

A defensible Latin-first set, in order:

| Block | Contents |
|---|---|
| Identity | Recommended-for-you rows (movies, series) |
| Trends | Trending movies/series, top of month, in cinemas, new releases, IMDb Top 250 |
| Platforms | Per-service Top 10 rows for the services the user actually has |
| Anime | Top-rated, popular animation, anime movies |
| Spanish-language cinema | Spanish/Argentinian/Mexican films and series, regional horror |

Two gotchas:

- **FlixPatrol rows are region-scoped** via `metadata.countrySlug` (`world`,
  `mexico`, `argentina`, `spain`, ...). A "Top 10" built for `world` is not the same
  list the user sees on their local service.
- **Streaming-provider catalogs are not uniform.** One config's `streaming` array
  may hold only 9 entries and omit major providers entirely; Top-10 rows are the
  more reliable way to cover a platform.

### Language of the metadata itself

`config.language` is the metadata language (`es-MX` for Latino, not `en-US`), and
`tmdb.forceLatinCastNames` localises cast names. Both are separate from AIOStreams'
stream-language filter - setting one does nothing for the other.

---

## Driving AIOStreams

### Creating a configuration

```
POST /api/v1/user        { "config": {...}, "password": "..." }
  -> { "data": { "uuid": "...", "encryptedPassword": "..." } }
```

Auth elsewhere is HTTP Basic `base64(uuid:password)`. The **password must be at
least 6 characters**. Creation validates by fetching each addon manifest, so a dead
addon fails the whole write.

Two fields are **mandatory** and their absence is the first thing a hand-built
config gets wrong:

```
USER_INVALID_CONFIG
formatter: Invalid input: expected object, received undefined
presets:   Invalid input: expected array, received undefined
```

`formatter` is `{ id }` with `id` one of `gdrive`, `prism`, `tamtaro`,
`lightgdrive`, `minimalisticgdrive`, `torrentio`, `torbox`, `custom`. `presets` is
where the addons live; `[]` saves successfully and yields **zero streams**, which
looks like a healthy config until you play something.

A preset's `type` is the `ID` published by `GET /api/v1/status` under
`data.settings.presets[].ID` — not its display name:

```json
{ "type": "comet", "instanceId": "comet", "enabled": true,
  "options": { "name": "Comet", "timeout": 7500, "services": ["torbox"],
               "includeP2P": false, "useMultipleInstances": false } }
```

`PUT` responses echo newly-set fields as `null` even when the write succeeded
(e.g. `languageInference: null`). **Confirm every change with a following
`GET ?raw=true`**, never with the `PUT` body.

#### The filter fields are top-level `UserData`, not a `filters` object

The schema's `FILTER_FIELDS` are keys **of `UserData` itself**. Wrapping them in a
`"filters": { ... }` object is accepted with `200`/`204` and then **silently
dropped** — `GET ?raw=true` comes back without them, and the stream list looks
correct but ranks nothing:

```json
{ "requiredLanguages": [], "preferredLanguages": ["Latino"],
  "rankedRegexPatterns": [ { "pattern": "...", "name": "Latino", "score": 1000 } ] }
```

Sent inside `filters`, `preferredLanguages` was `None` on read-back and the first
Latino landed at position 167. Sent at top level with `sortCriteria.global[0] =
{ key: "language", direction: "desc" }`, it landed at **position 1**.

#### Regex filters are gated on public instances

`rankedRegexPatterns` is refused unless the instance grants it:

```
USER_INVALID_CONFIG  You do not have permission to use regex filters, please remove them from your config
```

Ask the instance, not the docs. Without regex, rank by `language`:
`sortCriteria.global = [streamExpressionScore, language, cached, resolution]` with
`preferredLanguages: ["Latino"]` — measured to put an `Español Latino` remux first.

The manifest is `/stremio/<uuid>/<encryptedPassword>/manifest.json`. Treat it as a
secret: it grants access to the configuration.

### Editing an existing configuration

```
GET  /api/v1/user?raw=true        # raw, without parent merge
PUT  /api/v1/user                 # full replacement, no partial updates
DELETE /api/v1/user
```

`PUT` replaces the whole object - pull, mutate, push. **Do not regenerate a config
from its original template to "apply a small change"**: you lose every hand
correction (enums, size ceilings, added addons). Keep the working file as the
source of truth and patch it.

### Services (debrid)

A service entry is `{ id, enabled, credentials }`. For most debrid providers the
credential key is **`apiKey`**:

```json
{ "id": "torbox", "enabled": true, "credentials": { "apiKey": "<key>" } }
```

Validate credentials against the provider **before** publishing - a rejected key
fails silently at play time:

```
GET https://api.torbox.app/v1/api/user/me
Authorization: Bearer <key>
```

Read the response for account state the API will not warn you about:

| Field | Why it matters |
|---|---|
| `premium_expires_at` | expired plan = no debrid |
| `is_subscribed` | may be `false` on a prepaid plan that is still valid |
| `cooldown_until` | **temporary block on uncached fetches** despite valid creds |
| `total_bytes_downloaded`, `torrents_downloaded` | sanity-check it is the right account |

While an account is in cooldown, either restrict to cached results
(`excludeUncachedFromServices: ["torbox"]`) or expect uncached plays to fail.

### Credential handling

Never place an API key on a command line: it lands in shell history and in process
listings. Read secrets masked, store them outside the repo, and never echo them:

```powershell
$key = Read-Host 'API key' -MaskInput
if ($LASTEXITCODE -or -not $key) { throw 'no key' }
# persist with an ACL limited to the current user
$key | Set-Content -Path $secretPath -NoNewline -Encoding ASCII
$acl = Get-Acl $secretPath
$acl.SetAccessRuleProtection($true, $false)
$acl.Access | ForEach-Object { $acl.RemoveAccessRule($_) | Out-Null }
$acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
  [System.Security.Principal.WindowsIdentity]::GetCurrent().Name, 'FullControl', 'Allow')))
Set-Acl -Path $secretPath -AclObject $acl
```

A leading dot does **not** hide a file on Windows - it is convention only. Say so
when documenting a path, or the user will search for a hidden file that never
existed.

### Verification before hand-over

HTTP 200 on the manifest proves nothing about streams. Query a real id and assert
on content:

```powershell
# movie: tt0133093 ; series episode: tt0944947:1:1
Invoke-WebRequest "$manifestUrlBase/stream/movie/tt0133093.json"
```

Then check that **the first results are in the target language**, not merely that
results exist. Counting is not enough: a list can be full of streams and wrong at
the top, which is exactly the symptom of a defeated sort or a pinned addon.

Report the **position of the first Latino**, not the count. On `tt33764258` the same
instance gave 35 Latinos with the first at 43 (counted as "it works" and wrong), and
then 35 with the first at 1 after moving the filter fields and the sort key. A count
alone hides the failure.

---

## Handing off to an Android client

The manifest URLs are portable. Which client you configure determines the traps:

- **Stremio-based clients** (including Android TV front-ends) read addons from the
  Stremio account. Install there and let the client sync; there is often no addon
  store in the TV client itself.
- **Cloud-synced clients** (Supabase-backed) keep addons server-side per profile.
  See [`cloud-client-config`](../cloud-client-config/SKILL.md) for the auth, profile
  scoping and reconciliation rules. Two points are specific to this stack:
  - Addon order matters. Put **AIOMetadata first**, so its artwork and synopsis win,
    then AIOStreams.
  - These clients **cache manifests on disk** and do not re-fetch on launch. After a
    server-side change, force-stop the app so it re-reads; otherwise the device keeps
    showing the old list and you will think the write failed.

### When the client refuses to re-read: inject into the profile

Force-stopping is not always enough. Stremio Android persists the whole profile —
including its addon array — in `shared_prefs/core.xml` and reuses it on boot, so a
correct server write can leave the device showing the old list indefinitely.

Confirm the direction before fixing anything: read the addon array **from the
device**, not the server. If the device is missing the addons the server has, it is
a cache problem and the write is not what to fix.

The working procedure needs root (`adb shell su -c id` → `uid=0`) and is:

```
1. am force-stop <pkg>
2. pidof <pkg> must be empty        (if not: ABORT, Android will overwrite you)
3. pull core.xml                    (backup)
4. HTML-decode, parse <string name="profile">, JSON.parse
5. prepend { transportUrl, transportName, manifest }
6. JSON.stringify compactly, HTML-encode, replace the <string> content
7. re-parse the XML and assert the addon count is what you expect
8. push → cp → chown u0_a<uid>:u0_a<uid> → chmod 660
9. am start, pull again, assert the app did not revert
```

Non-negotiable details: the owner uid comes from
`dumpsys package <pkg> | grep userId=`; the JSON must be HTML-encoded inside the
XML (`"` → `&quot;`); write it compact (11 KB of pretty JSON became 129 KB of XML
for nothing). Verify at three levels — disk after boot, the addons tab in the UI,
and a real title showing the new provider — because passing the first two is
possible while the client still does not use them.

Full worked transcript: [`aiostreams-aiometadata-procedure.md`](../../reference/aiostreams-aiometadata-procedure.md).

---

## Troubleshooting

Work from the symptom. Each entry names the **evidence to collect first**, because
every one of these looks like "the addon is broken" from the outside.

### Symptom: no streams at all

```
1. Query the manifest      -> 200?  if not, the config does not exist / URL is wrong
2. Query /stream/movie/tt0133093.json
3. Enable statistics temporarily and read the removal rows
```

| Removal row says | Meaning | Fix |
|---|---|---|
| `Disabled Stream Types (N)  Nx p2p` | instance forbids the type | enable debrid, or change instance |
| `Size (N)  Nx > 20 GB` | ceiling too low | raise `size` |
| `Excluded Uncached (N)` | cached-only policy, or cooldown | lift policy / wait out cooldown |
| `Nothing found` from every addon | addons return P2P only | same as row 1 |
| `Failed to fetch manifest` | dead addon | remove it and re-save |

Do not retune filters before reading the removal rows. The drop usually happens
*after* filtering, in which case no filter change can recover it.

### Symptom: streams exist but the wrong language is on top

Confirm in this order, because each step invalidates the next:

```
1. requiredLanguages is empty            (a strict list removes Multi/Dual/Original)
2. preferredLanguages lists the target   (e.g. "Latino" before "Spanish")
3. sortCriteria[0].key == "language"
4. sortCriteria[0].direction == "desc"   (asc MEANS THE OPPOSITE)
5. no addon has pinPosition set
```

Measured expectation for a well-configured Latino profile on a popular film: the
**first ~20 results are all Latino**, even though they may be only a small
percentage of the total. If the first result is not, one of the five above is wrong -
step 5 is the one people forget.

### Symptom: the config cannot be saved

| Error | Cause |
|---|---|
| `USER_INVALID_CONFIG ... expected one of` | invented enum value |
| `Failed to fetch manifest for X` | dead addon in the list |
| `has been removed` | retired addon |
| `Missing required API keys: fanart` | art provider needs a key |
| `password` rejected | under 6 characters |
| `parentConfig` error | a referenced parent config is gone |

Saving validates by fetching every addon manifest, so a single dead entry blocks the
whole write. Check manifests **before** saving, not after.

### Symptom: the change did not reach the device

The server and the client disagree. Lock order:

```
1. Read the addon list from the server  -> is the change actually there?
2. If yes, the client is caching. Force-stop it and relaunch.
3. Re-read FROM THE DEVICE, not the server.
```

Cloud-synced clients cache manifests on disk and may log
`Loaded N cached manifests from disk` without contacting the server. A device that
keeps showing the old list after a successful server write is a **cache** problem,
not a write problem - and the write is not the thing to fix.

### Symptom: it worked, then reverted

Something overwrote the configuration. Two known causes:

- **Two configurations, one assumed.** Verify the account/UUID you edited is the one
  the device uses. Symptoms: the server shows your change, the device shows different
  content, and the addons you "added" are absent. Confirm with a read on the *same*
  identity the device uses before concluding anything.
- **A template was re-applied.** Regenerating a config from its original template
  discards hand corrections (enums, size ceilings, added addons). Patch the working
  config; never rebuild it to apply a small change.

### Symptom: one addon is silent while others work

An addon can be installed, enabled and reachable and still contribute zero streams:

- its sources are P2P-only and the instance disables P2P;
- it carries no debrid and the aggregator has no service to pair it with;
- its manifest answers but returns an empty list for that id.

Isolate it by querying its `manifestUrl` **directly**, outside the aggregator. If the
addon returns nothing on its own, no aggregator setting will fix it.

### Symptom: a custom addon's own filters conflict with the aggregator

Custom stream addons often expose their own language filter, which may be **strict**.
A strict filter inside the addon removes results before the aggregator can rank them,
so aggregator-side `preferredLanguages` cannot recover them.

Measured: a strict `required: ["la"]` in the addon's own config returned 0 results for
one popular film and 2 for another, where the same addon with the filter relaxed
returned 127 and 40. Relax the addon's filter to *preferred* and let the aggregator
rank; keep strictness in at most one layer.

**Rule:** language policy belongs in exactly one place. Two strict layers compose into
an empty list.

---

## Completion criteria

- [ ] Instance chosen with the stream types the user actually has (P2P vs debrid),
      read from `/api/v1/status` rather than from documentation
- [ ] `formatter` and `presets` present; `presets` is not empty
- [ ] `requiredLanguages` empty, and **`Latino` is the only preferred language** when
      the user rejected Castellano (`Spanish` is `es-ES`)
- [ ] Castellano down-ranked by `rankedRegexPatterns`, with the regex written without
      PCRE-only flags
- [ ] `regexScore` is the **first** global sort criterion, with `language` second
- [ ] Anime sort deliberately omits `language`
- [ ] No invented enum values - every field validated by the server
- [ ] Size ceilings high enough that 4K survives; verified in the removal report
- [ ] No `pinPosition` on addons whose order should follow the sort
- [ ] Every `manifestUrl` fetched successfully; retired/dead addons removed, and any
      preset the instance marks `DISABLED` is not used
- [ ] Debrid credentials validated against the provider, including cooldown state
- [ ] First results of a known title are in the target language
- [ ] AIOMetadata `config.language` is `es-MX` and its catalog was read back in Spanish
- [ ] Addon order places metadata before streams
- [ ] Client force-stopped and the new list read back from the device - and if it
      still shows the old list, the profile was updated directly with the app dead
- [ ] Secrets never echoed, never on a command line, ACL-restricted
- [ ] `cache/` sanitised after the run; only `VARIABLES.txt` keeps credentials
- [ ] Statistics/error streams turned off before hand-over

## Guardrails

- Do not treat `Spanish` as Latino. It is `es-ES`; a "latino, not castellano" user
  will reject streams the sort put on top.
- Do not build a config without `formatter` and `presets`; the API rejects it, and an
  empty `presets` saves but yields zero streams.
- Do not confirm a write from a `PUT` response body; read it back with `GET ?raw=true`.
- Do not put a language in `preferredAudioTags`; there is no such value.
- Do not "disable" a proxy by inventing an id.
- Do not set `pinPosition: null`; remove the key.
- Do not rebuild a tuned config from its template to make one change.
- Do not report success from a manifest 200, a stream count, or an API `success`.
  Assert on the top results.
- Do not claim an addon works because it is installed: an addon with no debrid on a
  P2P-disabled instance contributes exactly zero streams.
- Do not retune filters before reading the removal rows; the drop is often after
  filtering.
- Do not keep language policy strict in two layers (addon *and* aggregator) - they
  compose into an empty list.
- Do not assume the account you edited is the one the device uses. Read the identity
  from the device, not from memory.
- Do not write a client's preference file while its process is alive, and do not
  forget `chown`/`chmod` afterwards - the app silently loses read access.
- Do not leave the `cache/` artefacts behind: a manifest URL embeds the password.

