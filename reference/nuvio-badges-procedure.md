# Nuvio stream badges — instalación registrada

Cómo se instala un set de **stream badges** (etiquetas gráficas en la lista de
resultados) en un perfil de Nuvio, incluido un badge **LAT** que reconoce los
marcadores latinos reales. Todo medido contra la cuenta y el dispositivo.

Compañero de [`kaptain-collection-procedure.md`](kaptain-collection-procedure.md)
(colecciones) y [`nuvio-stremio-procedure.md`](nuvio-stremio-procedure.md) (addons).

---

## 0. Qué es un stream badge

Nuvio lee el **título que devuelve el addon** para cada resultado y lo pasa por una
lista de patrones regex. Cuando uno coincide, pinta una etiqueta con imagen y color
junto a ese stream. No hay badges fijos en la app: todo viene de un JSON externo.

| Dato | Valor |
|---|---|
| Documentación oficial | `https://nuvio.wiki/settings/badges` |
| Dónde se configura | Mobile: Settings → Streams → *Fusion badge URLs*. TV: Settings → Layout → Streams |
| Sets simultáneos | **3** como máximo |
| Formato del JSON | `{ "filters": [ … ] }` |

El JSON del set se importa por URL, y el cliente **descarga y guarda los filtros**
en el dispositivo. La URL debe ser `raw.githubusercontent.com` (o un gist `raw`):
la página normal de GitHub devuelve HTML.

## 0.1 Forma de un filtro

```json
{
  "id": "f5",
  "groupId": "gl",
  "name": "LAT",
  "pattern": "(?i)(?<!…)(latino|cinecalidad|dual[-_. ]?lat)(?!…)(?=[\\s\\)…]|$)",
  "imageURL": "https://…/lat.png",
  "isEnabled": true,
  "tagColor": "#00000000",
  "tagStyle": "filled and bordered",
  "textColor": "#FFFFFF",
  "borderColor": "#FF006847"
}
```

Campos tal como los serializa el cliente (`StreamBadgeFilter` en
`core/streams/StreamBadgeRules.kt`): `id`, `groupId`, `name`, `pattern`,
`imageURL`, `isEnabled`, `tagColor`, `tagStyle`, `textColor`, `borderColor`.

`groupId` es lo que da exclusividad: **solo se muestra un badge por grupo** y gana el
primero del array. Por eso el orden de `filters` **es** la prioridad. Los grupos se
declaran aparte, con `id`, `name`, `color`, `isExpanded`.

---

## 1. Sets de la comunidad

Los del wiki, con la URL raw lista para usar:

| Set | URL |
|---|---|
| **NardBadges** (106 badges, el más completo) | `https://raw.githubusercontent.com/vowl313/NardBadges/refs/heads/main/NardBadges.json` |
| NardBadges Slim | `…/NardBadges_Slim.json` |
| Elite Badges | `https://raw.githubusercontent.com/leonevz/Elite-Badges/main/badges.json` |
| Minimalist (blanco) | `https://raw.githubusercontent.com/sweatycab/nuvio-minimalist-badges/main/badges-white.json` |
| Minimalist (mixto) | `…/badges-mixed.json` |
| BetterFormatter (32 variantes) | `https://raw.githubusercontent.com/9mousaa/BetterFormatter/main/presets/colored-bgb-combo-nodv.json` |

Editor visual: **Badger** (`nintle.github.io/Badger/`).

Grupos de NardBadges medidos: `gr` resolución (3), `grl` (4), `gv` visual (12),
`gvc` (3), `ga` audio (13), `gc` canales (4), `gs` fuente (9), `gst` (5),
`gq` calidad (9), `gms` varios (17), `gl` idiomas (27).

---

## 2. El badge LAT: qué cubre NardBadges y qué no

NardBadges **sí trae** un badge `LAT` (id `f5`, grupo `gl`), pero su patrón no
reconoce `cinecalidad` ni `dual-lat` sin separador, que son la mayoría de los
releases latinos reales.

Patrón original (abreviado):

```
(?i)(?<![^\s\[(_\-.,])(latino|latam|lat|es[-_.]?(?:mx|la|419))(?![ .\-_]?sub(title)?s?)(?=[\s\)\]_.\-,]|$)
```

Patrón ampliado — **el que funciona**, con dos alternativas añadidas:

```
(?i)(?<![^\s\[(_\-.,])(latino|latam|lat|es[-_.]?(?:mx|la|419)|cinecalidad|dual[-_. ]?lat)(?![ .\-_]?sub(title)?s?)(?=[\s\)\]_.\-,]|$)
```

Medido contra nombres reales: **4 casos nuevos, 0 falsos positivos**.

| Nombre | Nard | Ampliado |
|---|---|---|
| `Movie.2024.1080p.WEB-DL-cinecalidad.mx.mkv` | ✗ | **✓** |
| `Film.2023.2160p.cinecalidad.my.mp4` | ✗ | **✓** |
| `DualLat.2022.1080p.mkv` | ✗ | **✓** |
| `Matrix.1999-1080p-dual-lat.mkv` | ✓ | ✓ |
| `Peli.2020.1080p.DUAL.LAT.mp4` | ✓ | ✓ |
| `Origen.2010.DVDRip-Lat.mp4` | ✓ | ✓ |
| `The.Matrix.1999.MULTi.2160p.mkv` | ✗ | ✗ |
| `The.Matrix.1999.Castellano.mkv` | ✗ (es `ESP`) | ✗ |

Notas:

- El motor aquí **sí acepta `(?i)`** — es el cliente, no el backend de AIOStreams.
  No confundir con `E-AIO-PCRE-REGEX`, donde `(?i)` se rechaza.
- `dual[-_. ]?lat` cubre `dual-lat`, `dual.lat`, `dual_lat`, y `DualLat` (con `?`).
- `[\s\)\]_.\-,]|$` al final exige límite de palabra, así `Latvia` no casa.
- LAT y ESP son **grupos distintos** en NardBadges (`gl`), pero ojo: `SPA` (`f6`) es
  un comodín en el mismo grupo. Si un fichero lleva `latino` y `spa`, gana el primero
  del array — `LAT` va antes que `SPA`, así que gana LAT.

El JSON ampliado que produjo este despliegue se publica como gist público propio y se
importa por su URL `raw`:

```
https://gist.githubusercontent.com/<your-user>/<gist-id>/raw/<file>.json
```

Sustituye `<your-user>`, `<gist-id>` y `<file>` por los del gist que crees con
`gh gist create --public`. No uses la URL de la página del gist: Nuvio necesita la
variante `raw`, o el import falla sin decir por qué.

---

## 3. El formato del blob — la trampa principal

El ajuste vive en `features.stream_badge_settings` del blob de settings del perfil.
**No** usa la forma del JSON del set. Usa la forma de **preferencias de DataStore**:
clave → `{ type, value }`.

Correcto (lo que el cliente aplica):

```json
"stream_badge_settings": {
  "stream_badge_rules":     { "type": "string",  "value": "<JSON del import, serializado>" },
  "show_file_size_badges":  { "type": "boolean", "value": true },
  "show_addon_logo":        { "type": "boolean", "value": true },
  "stream_badge_placement": { "type": "string",  "value": "BOTTOM" },
  "show_badges_in_player":  { "type": "boolean", "value": false },
  "player_badge_source":    { "type": "string",  "value": "" }
}
```

Incorrecto (forma anidada, se guarda sin error y el cliente la ignora):

```json
"stream_badge_settings": { "rules": { "imports": [ … ] } }
```

Esa forma se sube con `204`, `sync_pull_profile_settings_blob` la devuelve igual…
y el cliente **no escribe nada**: el DataStore sigue en 0 bytes y no aparece ningún
badge. Es un fallo silencioso de principio a fin.

### Las claves reales

Salen de `StreamBadgeSettingsDataStore.kt` (`stringPreferencesKey` /
`booleanPreferencesKey`), no de la documentación:

| Clave | Tipo | Nota |
|---|---|---|
| `stream_badge_rules` | string | JSON de `StreamBadgeRules` (con `imports`) |
| `show_file_size_badges` | boolean | |
| `show_addon_logo` | boolean | |
| `stream_badge_placement` | string | `TOP` \| `BOTTOM` |
| `show_badges_in_player` | boolean | |
| `player_badge_source` | string | |

### El contenido de `stream_badge_rules`

```json
{
  "imports": [
    {
      "sourceUrl": "https://gist.githubusercontent.com/…/raw/badges.json",
      "filters": [ { "id": "f5", "groupId": "gl", … } ],
      "groups":  [ { "id": "gl", "name": "gl", "color": "", "isExpanded": true } ],
      "isActive": true
    }
  ]
}
```

`StreamBadgeRules.normalized()` descarta cualquier import con `sourceUrl` vacío o
`filters` vacío, colapsa duplicados por URL y deja **un solo** `isActive`. Si el
import se cae ahí, el DataStore se vacía sin mensaje.

---

## 4. Procedimiento

```
1. descargar el JSON del set (raw) y, si hace falta, parchear patrones
2. publicar en un gist público si se ha modificado  (gh gist create --public)
3. pull del blob de settings del perfil   (tv y mobile son filas distintas)
4. construir features.stream_badge_settings con la forma {type,value}
5. auditar que todo valor de features sea objeto
6. push   → 204
7. force-stop + arrancar el cliente
8. comprobar el DataStore en el dispositivo, no el servidor
```

Paso 8 es el único que prueba algo. La comprobación:

> **En Nuvio Mobile el almacén es distinto.** El cliente TV (`com.nuvio.tv`) usa
> `files/datastore/stream_badge_settings.preferences_pb`; el móvil
> (`com.nuvio.app`) escribe `shared_prefs/nuvio_stream_badge_settings.xml`, con las
> claves terminadas en `_1`. Medido: fichero de 242 KB con `stream_badge_rules`,
> `stream_badge_placement`, `show_file_size_badges`, `show_addon_logo` y
> `show_badges_in_player`. Comprueba la ruta del paquete que tengas instalado antes
> de concluir que no se aplicó:

```powershell
# móvil
adb shell "su -c 'ls -l /data/data/com.nuvio.app/shared_prefs/nuvio_stream_badge_settings.xml'"
# TV
adb shell "su -c 'ls -l /data/data/com.nuvio.tv/files/datastore/stream_badge_settings.preferences_pb'"
```

0 bytes = no aplicado (formato mal). ~200 KB con los patrones = aplicado.

Para confirmar contenido sin depender del tamaño:

```powershell
adb pull '/data/data/com.nuvio.tv/files/datastore/stream_badge_settings.preferences_pb' .\cache\badges.pb
$txt = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes('.\cache\badges.pb'))
$txt -match 'stream_badge_rules'; $txt -match 'cinecalidad'; $txt -match 'LAT'
```

El log del cliente también lo confirma por el otro lado:

```
D ProfileSettingsSyncService: Applied remote profile settings blob for profile 1
```

---

## 5. Errores con firma propia

| Síntoma | Causa | Remedio |
|---|---|---|
| `204` pero 0 bytes en el DataStore | forma anidada en vez de `{type,value}` | reescribir con las claves de DataStore |
| El import desaparece del blob | `sourceUrl` o `filters` vacíos | rellenar ambos; `normalized()` lo descarta |
| Badges no aparecen tras importar por la UI | URL de la página de GitHub, no `raw` | usar `raw.githubusercontent.com` o gist `raw` |
| Solo aparece uno de varios sets | límite de 3 imports | quitar uno |
| Prioridad equivocada dentro de un grupo | orden del array `filters` | el primero gana; reordena |
| El push falla con `PGRST202` | falta `Content-Type: application/json` | añadirlo (ver `E-NUVIO-RPC-NOT-FOUND`) |

---

## 6. Verificación de cierre

| Comprobación | Esperado |
|---|---|
| `features.stream_badge_settings` en el servidor | 6 claves, todas `{type,value}` |
| `stream_badge_rules.value` parsea | 1 import, 106 filters, 11 groups |
| DataStore en el dispositivo | >0 bytes y contiene los patrones |
| Log del cliente | `Applied remote profile settings blob` |
| En pantalla | etiquetas bajo cada resultado; un `[Latino]` muestra LAT |
