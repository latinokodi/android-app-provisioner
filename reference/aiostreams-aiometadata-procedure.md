# AIOStreams + AIOMetadata — procedimiento registrado

Registro verbatim de un despliegue real completado y verificado: AIOStreams
(streams + TorBox) y AIOMetadata (catálogos en es-MX) para un usuario
**latino-estricto**, inyectados en un cliente Stremio de Android.

Lo que sigue no es teoría: cada campo, cada enum y cada firma de error de este
documento se obtuvo ejecutando el procedimiento contra instancias públicas
reales. Donde el `SKILL.md` decía algo distinto, **este documento gana** y el
SKILL.md lleva la corrección anotada.

---

## 0. Resultado que produce

| Componente | Instancia usada | Identificador |
|---|---|---|
| AIOStreams | `aiostreams.viren070.me` | UUID + `encryptedPassword` de `/api/v1/user` |
| AIOMetadata | `aiometadata.elfhosted.com` | `userUUID` de `/api/config/save` |
| Cliente | Stremio Android (`com.stremio.one`) | perfil en `shared_prefs/core.xml` |

Orden de addons en el cliente: **AIOMetadata primero**, AIOStreams después. El
primero aporta póster y sinopsis; el segundo aporta los streams.

---

## 1. Preflight — decidir la instancia antes de escribir nada

### 1.1 ¿La instancia bloquea tipos de stream?

```powershell
$r = Invoke-RestMethod "https://<host>/api/v1/status" -TimeoutSec 25
$r.data.settings.forced      | ConvertTo-Json -Depth 6
$r.data.settings.metadata    | ConvertTo-Json -Depth 3
```

`forced.disabledStreamTypes` no aparece como clave propia en todas las versiones;
lo que sí aparece es `forced.proxy` y `forced.disabledServices`. Si
`DISABLED_STREAM_TYPES` está configurado, se ve en `forced`. Medido en 2.38.1:

| Instancia | `disabledStreamTypes` | TMDB integrada | TVDB integrada |
|---|---|---|---|
| `aiostreams.elfhosted.com` | *(vacío — pero ver nota)* | sí | sí |
| `aiostreams.viren070.me` | vacío | sí (`apiKey`) | sí |
| `aiostreams.stremio.ru` | vacío | **no** | **no** |

> La documentación de ElfHosted sigue diciendo que su instancia pública fuerza
> P2P/HTTP/Live off, pero `/api/v1/status` en 2.38.1 devuelve `forced` sin
> `disabledStreamTypes`. **No confíes en la doc: lee `/api/v1/status` de la
> instancia concreta.** Si el usuario depende de debrid, la elección es
> indiferente; si depende de P2P, verifícalo aquí o se queda sin streams.

### 1.2 ¿La instancia tiene addons deshabilitados por el operador?

`GET /api/v1/status` devuelve la lista de presets con un bloque `DISABLED` por
addon. Un preset deshabilitado hace fallar el `POST`/`PUT` completo:

```
Addon Torrentio TB is disabled: Our server is blocked from accessing Torrentio;
no workarounds will be implemented. Use other addons or another instance
```

Ese fue el caso real de `viren070.me`: **Torrentio no se puede usar**. Presets
que sí respondieron con `SUPPORTED_STREAM_TYPES` incluyendo `debrid`:
`comet`, `mediafusion`, `peerflix`, `knaben`, `eztv`, `therarbg`, `jackett`,
`jackettio`, `prowlarr`.

### 1.3 ¿El debrid está sano?

Validar **antes** de publicar; el fallo de credenciales es silencioso en play:

```powershell
$k = <DEBRID_API_KEY desde VARIABLES.txt>
$u = Invoke-RestMethod 'https://api.torbox.app/v1/api/user/me' `
       -Headers @{ Authorization = "Bearer $k" } -TimeoutSec 40
$u.data.premium_expires_at
$u.data.cooldown_until
```

Campos que cambian la promesa al usuario:

| Campo | Lectura real del despliegue | Consecuencia |
|---|---|---|
| `premium_expires_at` | `08/31/2027` | plan vigente |
| `is_subscribed` | `False` | **puede ser false en planes prepago válidos** — no es un error por sí solo |
| `cooldown_until` | `12/01/2026 01:31` | **bloqueo temporal de fetches no cacheados**, con credenciales válidas |

Con `cooldown_until` en el futuro, la única configuración honesta es solo
cacheados (`excludeUncachedFromServices: ["torbox"]`) hasta que expire.

---

## 2. Crear la configuración de AIOStreams

`POST /api/v1/user` → `{ config, password }`. La contraseña **mínimo 6
caracteres**. Devuelve `uuid` + `encryptedPassword`; ese par forma el manifest.

### 2.1 Campos obligatorios (medido, no deducido)

Un `config` mínimo **falla** si omite estos dos:

```
USER_INVALID_CONFIG
formatter: Invalid input: expected object, received undefined
presets:   Invalid input: expected array, received undefined
```

| Campo | Tipo | Valor válido en el despliegue |
|---|---|---|
| `formatter` | objeto `{ id }` | `prism` (ids: `gdrive`, `prism`, `tamtaro`, `lightgdrive`, `minimalisticgdrive`, `torrentio`, `torbox`, `custom`) |
| `presets` | array | los addons; `[]` es válido pero da **cero streams** |
| `services` | array | `[{ id:'torbox', enabled:true, credentials:{ apiKey } }]` |
| `sortCriteria` | objeto | `{ global: [...] }` — `global` es obligatorio |

Un `config` con `presets: []` **se guarda correctamente** y el manifest responde
`200` con `resources` vacíos. Ese es el estado “parece bien y no da nada”.

### 2.2 Presets: la forma exacta

```json
{
  "type": "comet",
  "instanceId": "comet",
  "enabled": true,
  "options": { "name": "Comet", "timeout": 7500, "services": ["torbox"],
               "includeP2P": false, "useMultipleInstances": false }
}
```

- `type` debe ser el **`ID` del preset** que publica `/api/v1/status`
  (`data.settings.presets[].ID`), no el nombre.
- `instanceId` único y sin puntos.
- Los `options` se validan contra `OPTIONS` del preset; `name` y `timeout` son
  obligatorios en la mayoría.

### 2.3 Idioma: latino, no castellano

`LANGUAGES` reales (extraídas de `packages/core/src/utils/language-list.ts`):

```
English, Japanese, Chinese, Russian, Arabic, Portuguese, Portuguese (Brazil),
Spanish, French, German, Italian, Korean, Hindi, Bengali, Punjabi, Marathi,
Gujarati, Tamil, Telugu, Kannada, Malayalam, Thai, Vietnamese, Indonesian,
Turkish, Hebrew, Persian, Ukrainian, Greek, Lithuanian, Latvian, Estonian,
Polish, Czech, Slovak, Hungarian, Romanian, Bulgarian, Serbian, Croatian,
Slovenian, Dutch, Danish, Finnish, Swedish, Norwegian, Malay, Latino,
Dual Audio, Dubbed, Multi, Original, Unknown
```

**La trampa central para un usuario latino:** `Spanish` es **`es-ES`
(castellano)**; `Latino` normaliza a `es-MX`. Y `Multi`/`Dual Audio`/`Original`
son los comodines donde vive casi todo el material latino bueno — pero también
donde vive el castellano.

#### Configuración que NO cumple “latino, no castellano”

```yaml
# MAL: mete castellano por el ranking
preferredLanguages: ["Latino", "Spanish", "Multi", "Dual Audio"]
```

#### Configuración que sí cumple, medida

```json
{
  "requiredLanguages": [],
  "preferredLanguages": ["Latino"],
  "rankedRegexPatterns": [
    { "pattern": "([Ll][Aa][Tt][Ii][Nn][Oo]|[Dd][Uu][Aa][Ll][ ._-]?[Ll][Aa][Tt]|[Cc][Ii][Nn][Ee][Cc][Aa][Ll][Ii][Dd][Aa][Dd]|[-_. ][Ll][Aa][Tt]` `(?![A-Za-z]))",
      "name": "Latino",     "score": 1000 },
    { "pattern": "[Cc][Aa][Ss][Tt][Ee][Ll][Ll][Aa][Nn][Oo]", "name": "Castellano", "score": -1000 }
  ],
  "sortCriteria": {
    "global": [
      { "key": "streamExpressionScore", "direction": "desc" },
      { "key": "cached",                "direction": "desc" },
      { "key": "regexScore",            "direction": "desc" },
      { "key": "resolution",            "direction": "desc" }
    ],
    "anime": [
      { "key": "resolution", "direction": "desc" },
      { "key": "seeders",    "direction": "desc" }
    ]
  }
}
```

#### Variante "latino primero, castellano e inglés aceptados" — medida

Cuando el usuario quiere latino de prioridad pero **no** quiere perder castellano ni
inglés, el patrón de castellano **no se penaliza**: se puntúa positivo y bajo. El
inglés no necesita patrón; no lleva ninguno y queda por debajo por ausencia de score.

```json
{
  "requiredLanguages": [],
  "preferredLanguages": ["Latino"],
  "rankedRegexPatterns": [
    { "pattern": "<patrón Latino de arriba>",     "name": "Latino",     "score": 1000 },
    { "pattern": "([Cc][Aa][Ss][Tt][Ee][Ll][Ll][Aa][Nn][Oo]|[-_. ][Ee][Ss][Pp]` `(?![A-Za-z]))",
      "name": "Castellano", "score": 200 }
  ],
  "sortCriteria": {
    "global": [
      { "key": "streamExpressionScore", "direction": "desc" },
      { "key": "regexScore",            "direction": "desc" },
      { "key": "cached",                "direction": "desc" },
      { "key": "resolution",            "direction": "desc" }
    ]
  },
  "rankedStreamExpressions": [
    { "expression": "type(regexMatched(streams, 'Latino'), 'debrid')", "score": 1000 },
    { "expression": "type(regexMatched(streams, 'Latino'), 'p2p')",    "score": 500  },
    { "expression": "service(streams, 'premiumize','alldebrid','debridlink','pikpak','offcloud','easydebrid','debrider','putio','torrin')", "score": -5000 }
  ]
}
```

`-5000` sobre los debrids que el usuario **no** tiene es lo que deja sitio al inglés
sin que desplace al latino: los streams de un servicio ajeno no se pueden reproducir,
así que se hunden en vez de competir por el top. El `-1000` del castellano **solo**
aplica en la variante de latino estricto; usarlo aquí contradice el requisito.

**Medición real de esta variante** (viren070.me 2.38.1, 6 presets, TorBox + Real-Debrid),
sobre títulos del catálogo 2026 de AIOMetadata:

| Título | Total | Latinos | 1.er latino | 1.er inglés solo |
|---|---|---|---|---|
| La Odisea (tt33764258) | 5363 | 128 | **1** | 98 |
| Spider-Man: Un nuevo día (tt22084616) | 4970 | 84 | **1** | 26 |
| Street Fighter (tt27419420) | 2205 | 39 | **1** | 62 |
| Clayface (tt34890576) | 1063 | 11 | **1** | 14 |
| Misión bolsa mágica (tt16995302) | 954 | 4 | **1** | — |
| Los juegos del hambre 2026 (tt32558705) | 197 | 4 | **1** | 7 |

Seis de seis con latino en la posición 1. El top de La Odisea, verbatim:

```
1. The Odyssey (2026) 2160p 4K Blu-ray Remux IMAX BDRemux DV HDR HEVC DTS-HD.MA.5.1 Español Latino [KukiG].mkv
2. La.Odisea.2026.REMUX.4k-Dual-Lat.mkv
3. The.odyssey.2026.2160p.x265.hdr.5.1-dual-lat-cinecalidad.my.mkv
4. La.Odisea.2026.REMUX.1080p-Dual-Lat.mkv
5. La Odisea (2026) [Full 1080p] {UNVS+} WEB-DL [Latino-Inglés] vip.hdlatino.us.mkv
```

**Por qué `regexScore` va primero.** El idioma de un stream se infiere del
título. Los releases `Multi`/`Spa` sin marca explícita acaban en un bucket de
idioma intermedio; con `language` primero empatan con el latino real y
`resolution` los pone arriba. Medido en `tt0133093`:

| Orden | Top 3 |
|---|---|
| `language, resolution` | *Multi/Spa 2160p*, *Multi/Spa 2160p*, `The Matrix 4K` |
| `regexScore, language, resolution` | **Latino**, **Latino**, *Multi/Spa 2160p* |

`language` **solo** es demasiado grueso; el texto del archivo es la señal fiable.

Errores de idioma ya observados que no son errores:

- `lat !== 'spa'`: la skill lo usa como atajo, pero `Spa` en el nombre de un
  release multiidioma **no** significa castellano — suele llevar latino también.
- `Preferred 2` excluye “Multi” y “Dual Audio”, que es donde más latino hay.

### 2.3 bis. Los marcadores latinos son INDEPENDIENTES

Este es el error de modelado que cuesta caro: `dual-lat` y `cinecalidad` **no** van
juntos. Son etiquetas distintas, y un release puede llevar una, la otra, ambas, o una
tercera forma de `latino`. Un patrón que exija las dos —o que asuma el formato
`dual-lat-cinecalidad` completo— se pierde buena parte del catálogo.

Cuatro marcadores independientes, cada uno suficiente por sí solo:

| Marcador | Ejemplos | Qué es |
|---|---|---|
| `Latino` | `Matrix.Dvdrip.Audio.Latino.avi`, `[Latino - Ingles]` | la palabra explícita |
| `dual-lat` / `Dual-Lat` / `DUAL.LAT` / `dual_lat` | `Matrix.1999-1080p-dual-lat.mkv` | dual audio con pista latina |
| `cinecalidad` | `Movie.2024.1080p.WEB-DL-cinecalidad.mx.mkv` | tag de un sitio de releases latinos |
| sufijo `-Lat` / `.Lat` | `Origen.2010.DVDRip-Lat.mp4` | abreviatura suelta |

Casos reales que demuestran que son independientes:

```
Movie.2024.1080p.WEB-DL-cinecalidad.mx.mkv   -> solo cinecalidad, sin dual-lat
Film.2023.2160p.cinecalidad.my.mp4            -> solo cinecalidad, sin dual-lat
Peli.2020.1080p.DUAL.LAT.mp4                  -> solo dual-lat, sin cinecalidad
Otra.2021.1080p.dual_lat.mkv                  -> solo dual-lat, sin cinecalidad
```

Unión de las cuatro alternativas, validada contra 29 nombres reales con 0 falsos
positivos (9/9 en los casos de marcador único):

```
([Ll][Aa][Tt][Ii][Nn][Oo]|[Dd][Uu][Aa][Ll][ ._-]?[Ll][Aa][Tt]|[Cc][Ii][Nn][Ee][Cc][Aa][Ll][Ii][Dd][Aa][Dd]|[-_. ][Ll][Aa][Tt]` `(?![A-Za-z]))
```

Notas de construcción:

- **Sin `(?i)`** — motor JavaScript. Cada letra lleva su clase `[Ll]`.
- **`[ ._-]?` es opcional a propósito**: cubre `dual-lat`, `dual.lat`, `dual_lat`,
  `duallat` y `DUAL LAT`.
- **El guard `(?!` `[A-Za-z])`** en el sufijo suelto evita que `Latvia` y `LATAM` casen.
  `LATAM` en un nombre suele indicar región, **no** audio español.
- **Añadir un marcador nuevo es añadir una alternativa** (`|`), nunca reformatear las
  existentes. Si aparece otro tag de sitio, entra como quinta rama.

Lo que **no** debe casar, verificado: `...Ita.Por.Spa.Cze...`, `...MULTi.2160p...`,
`...DUAL.5.1-...` (DUAL sin LAT), `Latvia.Story`, `LATAM.Release`, `Latin.Audio`.

### 2.3 bis-bis. Los cinco marcadores confirmados por el operador

Un operador real de releases latinos confirmó los sufijos que usa el ecosistema, y se
verificó uno por uno contra el patrón de arriba con el **motor JavaScript de
AIOStreams** (`new RegExp`), no con una aproximación:

| Marcador | Ejemplo real | Capturado por |
|---|---|---|
| `lat` | `Origen.2010.DVDRip-Lat.mp4` | sufijo suelto `[-_. ][Ll][Aa][Tt]` `(?![A-Za-z])` |
| `latino` | `Matrix.Dvdrip.Audio.Latino.avi` | palabra `Latino` |
| `dual-lat` | `Matrix.1999-1080p-dual-lat.mkv` | rama `dual-lat` |
| `cinecalidad` | `Movie.2024.1080p.WEB-DL-cinecalidad.mx.mkv` | rama `cinecalidad` |
| `primerlatino` | `La.Odisea.2026.1080p-PrimerLatino.mkv` | **colateral**: casa por `Latino`, no necesita rama propia |

Además `duial-lat` (el typo con `i`, frecuente en releases) también casa, por la
tolerancia `[ ._-]?` de la rama `dual-lat`. **No hace falta añadir ninguna rama nueva
para estos cinco.** Añadir `primerlatino` como rama sería redundante y rompería la
regla de "añadir un marcador nuevo es añadir una alternativa, nunca reformatear".

Corolario: el patrón de cuatro ramas ya es **cerrado** para el vocabulario conocido
de releases latinos. Un marcador nuevo (`primerlatino`, un tag de sitio nuevo) entra
como quinta rama **solo si no casa ya por una existente** — comprobarlo antes con el
motor real.

### 2.3 bis-ter. Auditar con substring engaña — usar el motor real y trampas

El error de proceso que costó una auditoría entera: filtrar filenames con `-like
"*lat*"` para encontrar lo que el regex "no captura". Produjo 6 falsos faltantes, y
**los 6 eran basura**:

| Filename | Por qué NO es latino |
|---|---|
| `The.Odyssey.2026...5.1-LatTeam` | `LatTeam` es un release group, no audio latino |
| `TheOdyssey_Trailer-3_Flat_2K_51_prores.mp4` | "F**lat**" contiene `lat` |
| `Hunger Games La ballata.ITA.HD.2023...` | "bal**lat**a" contiene `lat` |
| `Spider-Man...H.264-LatTeam.mkv` | mismo caso `LatTeam` |

Regla: auditar un patrón **con el mismo motor que lo ejecuta** y con una lista de
trampas conocidas (`LatTeam`, `Flat`, `ballata`, `Latvia`, `LATAM`, `Latin.Audio`,
`DUAL.5.1` sin LAT). Un substring match no es evidencia de nada.

La otra trampa, específica de PowerShell: escribir la clase `[._- ]` **tal cual** en
un `-match` de PowerShell falla con `[x-y] range in reverse order`, porque allí
`_`(0x5F) a `-`(0x2D) es un rango invertido. En JavaScript (el motor real de
AIOStreams) `-` al **final** de la clase es literal y funciona. Un script de
auditoría en PowerShell que copie el patrón de la config sin reordenar la clase
reporta "ningún latino" para todo el catálogo — fue exactamente el falso negativo
que marcó `Clayface` con 0 latinos cuando tenía `Clayface Lat-Cast-Ing` en la
posición 1.

### 2.3 ter. Las fuentes deciden qué existe

Un regex perfecto no puede ordenar un release que nunca se descargó. Medido sobre
`Street Fighter (2026)`, mismo título y misma config, cambiando solo los presets:

| Presets | Filas | Releases latinos |
|---|---|---|
| Comet + MediaFusion | 106 | **0** |
| + Peerflix + Knaben | 211 | 1 |
| + TorrentsDB + TorrentGalaxy | **375** | **3** |

Con TorrentsDB y TorrentGalaxy apareció por fin el release buscado:

```
Street.Fighter.La.Ultima.Batalla.2026.WEB-DL.1080p-Dual-Lat.mkv
```

**TorrentsDB es la adición de mayor valor para latino.** Sus `providers` por defecto
incluyen los indexers regionales: `torrentcsv`, `rutor`, `torrent9`, `ilcorsaronero`,
`yts`, `1337x`, `knaben`, `thepiratebay`, `rargb`. TorrentGalaxy es el origen de la
mayoría de `dual-lat-cinecalidad`.

`useMultipleInstances: true` también cuenta: con `false`, cada addon consulta una sola
instancia y devuelve una porción estrecha.

```json
[
  { "type": "comet",          "options": { "services": ["torbox"], "includeP2P": true, "useMultipleInstances": true } },
  { "type": "mediafusion",    "options": { "services": ["torbox"], "includeP2P": true, "useCachedResultsOnly": false, "useMultipleInstances": true } },
  { "type": "torrents-db",    "options": { "services": ["torbox"], "includeP2P": true, "useMultipleInstances": true } },
  { "type": "torrent-galaxy", "options": { "services": ["torbox"], "useMultipleInstances": true } },
  { "type": "peerflix",       "options": { "services": ["torbox"], "useMultipleInstances": true, "showTorrentLinks": false } },
  { "type": "knaben",         "options": { "services": ["torbox"] } }
]
```

Los campos **obligatorios no son uniformes**: leer `OPTIONS` con `required: true` de
cada preset antes de guardar. Peerflix exige `useMultipleInstances` **y**
`showTorrentLinks`; Knaben no acepta `useMultipleInstances` porque no es opción suya.
Un obligatorio ausente falla el `PUT` completo nombrándolo.

> **Corrección medida en 2.38.1 (viren070.me), agosto 2026 — Knaben SÍ acepta
> `Use Multiple Instances`.** El schema de `/api/v1/status` lista la opción como
> `optional` para `knaben` (junto a `Services`, `Media Types`, `.torrent Lookups`),
> así que enviarla es válido; lo que no se puede es **requerirla** como si fuera
> obligatoria. El párrafo anterior describe el estado antiguo. Regla general: el
> schema de `/api/v1/status` de la instancia concreta gana sobre esta tabla, y gana
> también sobre el `SKILL.md`. Verificar `OPTIONS[].required` antes de escribir.

Obligatorios reales medidos por preset (viren070.me, 2.38.1):

| Preset | `required: true` |
|---|---|
| comet | `Name`, `Timeout (ms)` |
| mediafusion | `Name`, `Timeout (ms)` |
| torrents-db | `Name`, `Timeout (ms)`, `Use Multiple Instances` |
| torrent-galaxy | `Name`, `Timeout (ms)` |
| peerflix | `Name`, `Timeout (ms)`, `Use Multiple Instances`, `Show P2P Streams for Uncached torrents` |
| knaben | `Name`, `Timeout (ms)` |

### 2.3 quater. "Solo cacheados" no es `excludeUncached`

`excludeUncached: true` **no elimina** los resultados de addons P2P. El código de
`filterer.ts` es explícito:

```ts
if (this.userData.excludeUncached && stream.service?.cached === false) { ... }
```

`stream.service` es `undefined` en un resultado que no viene de un debrid, así que
`undefined === false` es false y el stream **sobrevive**. Medido: con
`excludeUncached: true` y 1810 resultados sin caché, seguían saliendo los 1810.

Lo que sí funciona:

```json
"excludedStreamExpressions": [
  { "expression": "negate(cached(streams), streams)", "enabled": true }
]
```

`negate(cached(streams), streams)` = "todo lo que no está confirmado como cacheado".
Medido: 340 → 106 filas, con la fila de diagnóstico
`Excluded Filter Condition (240)  240x negate(cached(streams), streams)`.

Intentos que fallaron, para no repetirlos:

| Intento | Resultado |
|---|---|
| `excludeUncached: true` | no toca los P2P |
| `excludeUncachedFromStreamTypes: ["p2p",…]` | sin efecto: solo actúa con `service.cached === false` |
| `uncached(streams)` como exclusión | vacío: "desconocido" no es "no cacheado" |
| `cached(streams) == streams ? false : true` | excluyó **todo**: `==` no compara arrays en SEL |

La última es la trampa: el síntoma fue una lista de 3 filas, todas de diagnóstico
(`Excluded Filter Condition (934)`).

### 2.3 quinquies. `streamExpressionScore` debe ir primero

El orden pedido —latino+debrid, luego latino+P2P, luego el resto— necesita
`streamExpressionScore` como **primer** criterio:

```json
"rankedStreamExpressions": [
  { "expression": "type(regexMatched(streams, 'Latino'), 'debrid')", "score": 1000 },
  { "expression": "type(regexMatched(streams, 'Latino'), 'p2p')",    "score": 500 },
  { "expression": "service(streams, 'realdebrid','alldebrid','premiumize','debridlink','pikpak','offcloud','easydebrid','debrider','putio','torrin')", "score": -5000 }
]
```

Medido en Matrix: `112222222222…` — 5 T1, 22 T2, primer T3 en la posición 28. El
tercer ranked expr hunde los debrids que el usuario **no tiene**, que de otro modo
aparecen y no se pueden reproducir (`DebridAccount|realdebrid`).

### 2.3 sexies. La etiqueta `P2P` de Comet no significa "sin debrid"

El formatter de Comet pinta `⚠️ P2P` en **todo** resultado que proviene de un torrent,
aunque lo sirva el debrid del usuario. Un mismo stream puede mostrar:

```
🚀 4.1 GB  🏆 DebridAccount|torbox
⚠️ P2P  🌀 Comet
```

Eso es T1, no un fallo de orden. Es la confusión más fácil al mirar la lista.

### 2.4 Regex: el motor es JavaScript, no PCRE

Un patrón con flags inline se rechaza:

```
Invalid regex: (?i)\b(latino|...)\b: Invalid regular expression:
/(?i)\b.../: Invalid group
```

**Remedio:** clases de caracteres (`[Ll][Aa]...`), o `(l|L)(a|A)...`. Sin
`(?i)`, sin `(?<name>)` de PCRE.

### 2.5 Rate limit del servidor

```
{"code":"RATE_LIMIT_EXCEEDED","message":"Too many requests from this IP, please try again later."}
```

`POST`+`PUT`+`GET` seguidos lo disparan. **No reintentar en bucle**: esperar
≥60 s y reintentar una sola vez. Un bucle alarga la ventana.

---

## 3. Verificar AIOStreams antes de tocar el cliente

```powershell
$pair = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("$uuid`:$pw"))
$u = (Invoke-WebRequest "$base/api/v1/user?raw=true" `
        -Headers @{ Authorization = "Basic $pair" }).Content | ConvertFrom-Json
$u.data.userData.preferredLanguages
$u.data.userData.rankedRegexPatterns
$u.data.userData.sortCriteria.global
$u.data.userData.presets.Count
```

`GET ?raw=true` sin el merge del padre es lo que hay que leer: el merge puede
mostrar valores que no están guardados en tu config.

> **Nota sobre respuestas:** `PUT` devuelve `userData` con los campos nuevos en
> `null` (p. ej. `languageInference: null`) aunque se hayan guardado. No es un
> fallo: **confirma siempre con un `GET` posterior**, no con el cuerpo del `PUT`.

### Prueba de streams (imprescindible)

```powershell
$m = "$base/stremio/$uuid/$encryptedPassword"
Invoke-WebRequest "$m/stream/movie/tt0133093.json"     # película
Invoke-WebRequest "$m/stream/series/tt0944947:1:1.json" # episodio
```

Contar no basta. Hay que mirar **qué hay arriba**:

```powershell
$j = (Invoke-WebRequest "$m/stream/movie/tt0133093.json").Content | ConvertFrom-Json
@($j.streams) | Select-Object -First 10 |
  ForEach-Object { $_.behaviorHints.filename }
```

Resultado medido con la config correcta:

| Título | Total | Top 2 | Primer castellano |
|---|---|---|---|
| `tt0133093` (Matrix) | 484 | `[Latino]`, `Latino` | posición 41 |
| `tt1375666` (Inception) | 382 | `[Latino]`, multi | — |
| `tt0944947:1:1` (GoT) | 389 | 4 primeros latinos | — |

Un 3.º puesto con `Multi/Spa 2160p` es el comportamiento esperado: es
técnicamente superior y **puede** llevar latino. Lo que no debe pasar es que
castellano explícito quede por delante de latino explícito.

---

## 4. Crear AIOMetadata

`POST /api/config/save` → `{ config, password }` → `{ userUUID, installUrl }`.

Manifest: `https://<host>/stremio/<userUUID>/manifest.json`.

### 4.1 Claves

- `apiKeys.tmdb` es obligatorio **salvo** que la instancia tenga
  `BUILT_IN_TMDB_API_KEY`. Se consulta en `GET /api/config` →
  `hasBuiltInTmdb` / `hasBuiltInTvdb` (booleans; la clave nunca se expone).
- Medido: `aiometadata.elfhosted.com` → `hasBuiltInTmdb: true`;
  `aiometadatafortheweak.nhyira.dev` → `false`.
- La clave TMDB de este despliegue es **v3 (`api_key`)**, no bearer: falla como
  `Authorization: Bearer` y funciona como `?api_key=`. Verificar así:

```powershell
Invoke-RestMethod "https://api.themoviedb.org/3/configuration?api_key=$k"
```

- Elegir `fanart` como proveedor de arte hace `apiKeys.fanart` **obligatoria**
  sin fallback.

### 4.2 Config en español de México

```json
{
  "language": "es-MX",
  "apiKeys": { "tmdb": "<TMDB_API_KEY>" },
  "tmdb": { "forceLatinCastNames": true }
}
```

`config.language` es el idioma de **metadatos**; no tiene nada que ver con el
filtro de idioma de AIOStreams. Son dos ajustes independientes y hay que poner
los dos.

### 4.3 Verificar

```powershell
$b = "https://<host>/stremio/<userUUID>"
(Invoke-WebRequest "$b/catalog/movie/tmdb.top.json").Content
(Invoke-WebRequest "$b/meta/movie/tt0133093.json").Content
```

Comprobación real: el catálogo devolvió títulos en español
(`Hechizo: Bienvenidos a Hexe`, `El camino del pequeño guerrero`) y la sinopsis
de `tt0133093` vino en español. `manifest.json` declaró **109 catálogos** y
`resources: catalog, meta`.

---

## 5. Inyectar en el cliente

### 5.1 Vía cuenta Stremio (servidor)

```powershell
$key = (Invoke-RestMethod 'https://api.strem.io/api/login' -Method Post `
        -ContentType 'application/json' `
        -Body (@{ email=$e; password=$p } | ConvertTo-Json)).result.authKey

$cur = Invoke-RestMethod 'https://api.strem.io/api/addonCollectionGet' -Method Post `
        -ContentType 'application/json' `
        -Body (@{ authKey=$key; updateStat=$false } | ConvertTo-Json)

# AIOMetadata PRIMERO, luego AIOStreams, luego lo que ya hubiera
$addons = @($nuevoMeta, $nuevoStreams) + @($cur.result.addons)

Invoke-RestMethod 'https://api.strem.io/api/addonCollectionSet' -Method Post `
  -ContentType 'application/json' `
  -Body (@{ authKey=$key; addons=@($addons) } | ConvertTo-Json -Depth 10)
```

Cada entrada es `{ transportName:'http', transportUrl:<manifestUrl>, manifest:<manifest descargado> }`.
Descargar el manifest primero evita que el cliente muestre nombre y versión vacíos.

### 5.2 El cliente NO recarga (el fallo real de este despliegue)

Síntoma exacto: el servidor devuelve 9 addons y la pestaña **Complementos** del
dispositivo lista 7, sin los nuevos. `am force-stop` + relanzar **no** basta:
Stremio persiste el perfil en `shared_prefs/core.xml` y lo reusa.

Confirmar leyendo el dispositivo, no el servidor:

```powershell
adb shell "su -c 'cat /data/data/com.stremio.one/shared_prefs/core.xml'" > core.xml
# el bloque <string name="profile"> contiene JSON con "addons":[...]
```

Si ese JSON no contiene los addons nuevos → es caché del cliente.

### 5.3 Inyección directa en el perfil (lo que funcionó)

Requiere **root** (comprobado: `adb shell su -c id` → `uid=0`).

```
1. am force-stop com.stremio.one
2. pidof com.stremio.one  == vacío          (si no, ABORTAR)
3. pull core.xml  →  backup
4. decodificar HTML, parsear <string name="profile">, JSON.parse
5. prepend los dos addons { transportUrl, transportName, manifest }
6. JSON.stringify compacto → HTML-encode → sustituir el contenido del <string>
7. validar que el XML parsea y que el array tiene los N esperados
8. push a /data/local/tmp, cp al destino,
   chown u0_a<uid>:u0_a<uid>, chmod 660
9. am start; volver a pull y confirmar que la app NO revirtió
```

Reglas que no se pueden saltar:

- **Nunca escribir con la app viva.** Android cachea `SharedPreferences` en
  memoria y vuelca su copia al salir.
- **Ownership**: `uid` sale de `dumpsys package com.stremio.one | grep userId=`
  (aquí `userId=10097` → `u0_a97`). Sin el `chown`, la app no lee el fichero.
- **`chmod 660`**.
- El JSON debe ir **HTML-encoded** dentro del XML (`"` → `&quot;`).
- Escribir compacto: el original era 11 KB de JSON; con indentación el XML pasa
  de 21 KB a 129 KB y no aporta nada.

Verificación final, en tres niveles:

| Nivel | Comprobación | Resultado real |
|---|---|---|
| Disco | `core.xml` tras arrancar tiene 9 | 9 ✅ (no revirtió) |
| UI | pestaña Complementos lista los dos | `AIOMetadata v4.2.3`, `AIOStreams v2.38.1` ✅ |
| Uso | ficha de Matrix muestra proveedor AIOStreams | pestaña `AIOStreams` presente ✅ |

---

## 6. Sanear tras el despliegue

Los pasos anteriores generan ficheros con secretos en `cache/`. `cache/` está
en `.gitignore`, así que no llegan al repo, pero se borran igual:

```powershell
cd <toolkit>
Remove-Item .\cache\aio-config.json, .\cache\aio-password.txt, `
            .\cache\aiometa-password.txt, .\cache\aio-envpw.txt, `
            .\cache\aio-uuid.txt, .\cache\aiometa-uuid.txt, `
            .\cache\aio-manifest-url.txt, .\cache\aiometa-url.txt, `
            .\cache\core-*.xml, .\cache\stremio-core*.xml, `
            .\cache\profile-new.json, .\cache\backup-addons.txt, `
            .\cache\manifest-aiometa.json, .\cache\manifest-aiostreams.json `
            -Force -ErrorAction SilentlyContinue
```

Qué se queda y por qué:

| Fichero | Contenido | Se queda | Motivo |
|---|---|---|---|
| `cache/*.apk` | binarios | sí | re-instalables, sin secretos |
| `cache/stremio-addons-backup.json` | lista de addons previa | sí | rollback, sin secretos |
| `VARIABLES.txt` | cuentas, claves, manifest URLs | sí | es el almacén previsto; ACL de un solo usuario |
| `core*.xml` | `authKey` de Stremio | **no** | sesión viva |
| `*-password.txt`, `aio-envpw.txt` | contraseñas de config | **no** | secretos |
| `*manifest-url.txt`, `*-url.txt` | URL con password cifrada | **no** | el manifest **es** la credencial |

Recordatorio: en Windows un punto delante **no** oculta nada. `core.xml` y
`VARIABLES.txt` necesitan ACL, no un nombre con punto.

---

## 7. Firmas de error de este procedimiento

| Firma | Causa | Remedio |
|---|---|---|
| `formatter: Invalid input: expected object, received undefined` | falta `formatter` | añadir `{ "id": "prism" }` |
| `presets: Invalid input: expected array, received undefined` | falta `presets` | añadir `[]` o los addons |
| `Addon <X> is disabled: Our server is blocked…` | preset deshabilitado por el operador | elegir otro preset u otra instancia |
| `Invalid regex: … Invalid group` | flags PCRE `(?i)` en motor JS | clases de caracteres |
| `RATE_LIMIT_EXCEEDED` | escrituras seguidas | esperar ≥60 s, un reintento |
| `USER_INVALID_CONFIG … expected one of` | enum inventado | leer el enum de la instancia |
| `Failed to fetch manifest for <X>` | addon muerto | quitar y re-guardar |
| servidor tiene los addons, el cliente no | caché del cliente | §5.2 / §5.3 |

---

## 8. Checklist de cierre

- [ ] Instancia leída con `/api/v1/status`, no asumida
- [ ] Debrid validado, incluidos `cooldown_until` y `premium_expires_at`
- [ ] `formatter` y `presets` presentes; `presets` no vacío
- [ ] `requiredLanguages: []` y `preferredLanguages: ["Latino"]`
- [ ] `regexScore` **antes** de `language` en el sort global
- [ ] Castellano penalizado con `rankedRegexPatterns`
- [ ] Sort de anime sin `language`
- [ ] Top real verificado por título, no solo el conteo
- [ ] AIOMetadata con `language: es-MX` y catálogo probado en español
- [ ] AIOMetadata **antes** que AIOStreams
- [ ] Cliente releído **desde el dispositivo**, tras arrancar
- [ ] Caché saneado; secretos solo en `VARIABLES.txt`

