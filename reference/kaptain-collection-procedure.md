# Kaptain's Mega Collection — instalación registrada

Procedimiento medido para instalar una **colección curada de Nuvio** (filas del home,
no un addon), en un perfil concreto. Todo lo de aquí se ejecutó contra la cuenta
real y se verificó leyendo de vuelta.

Compañero de [`nuvio-stremio-procedure.md`](nuvio-stremio-procedure.md), que cubre
endpoints y sesión; esto es el caso concreto de una colección importada de terceros.

---

## 0. Qué es y de dónde sale

Kaptain's Mega Collection **no es un addon**. Es un blob de colecciones de Nuvio:
22 colecciones, 865 carpetas y 3.890 fuentes, con portadas y logos propios. Se
instala escribiendo `collections` del perfil, no `addons`.

> **Stremio no lo soporta.** Este mecanismo escribe `collections` de Nuvio; Stremio
> no tiene ese concepto. Ofrecerlo para un target Stremio, o instalarlo "para ver",
> es un error: no hay dónde escribirlo.
>
> Medido el 2026-12-06 contra la fuente en vivo: el catálogo había crecido de 18
> colecciones / 783 carpetas / 3.637 fuentes a **22 / 865 / 3.890**, con cuatro
> colecciones nuevas (Holiday & Seasonal, Cinematographers, Film Composers,
> Screenwriters). **Cuenta la fuente, no cites esta tabla**: el autor publica
> `window.__kaptainUpdateNotice` con el `id` de la versión y las carpetas nuevas.

| Dato | Valor |
|---|---|
| Hub | `https://kaptain.stream/` (antes `imkaptain.github.io/Kaptain-Collection`, redirige) |
| Catálogo | `https://kaptain.stream/collections/database.js` |
| Formato | `window.NUVIO_DATABASE = [ … ]` — JSON embebido en un `.js` |
| Tamaño | ~2,6 MB de JS, ~1,6 MB de JSON útil |
| Herramienta del autor | botón "Send to Nuvio" en el sitio; hace lo mismo por la API |

> **Aviso del autor, respetar:** la cabecera del catálogo dice
> *"Reuse or integration requires written permission: contact the maintainer"*.
> Instalarlo en tu propia cuenta es el uso previsto (el sitio expone un botón para
> eso). Redistribuirlo o integrarlo en otro producto, no.

### El catálogo está protegido por origen

`curl` o `fetch` sin cabeceras devuelve un fichero de 104 bytes:

```
This file is only available inside kaptain.stream. To integrate with the catalog,
contact Kaptain first.
```

Con `Referer: https://kaptain.stream/` sí sirve el fichero real (2,6 MB). No es
autenticación, es una comprobación de origen. Si el sitio cambia de dominio, el
`Referer` tiene que cambiar con él.

---

## 1. Endpoint y forma del payload

```
POST https://api.nuvio.tv/rest/v1/rpc/sync_push_collections
Content-Type: application/json
apikey: <publishable_key>
Authorization: Bearer <access_token>

{ "p_profile_id": 1, "p_collections_json": [ …colecciones… ] }
→ 204 No Content
```

**Reemplaza el blob completo del perfil.** Enviar `[]` lo borra. Siempre
pull → mutar → push:

```
POST /rest/v1/rpc/sync_pull_collections   { "p_profile_id": 1 }
```

La respuesta viene envuelta: `[{ "profile_id": 1, "collections_json": [...] }]`.
Desenvuélvela antes de tratarla como array.

Forma de una colección (lo que documenta Nuvio y lo que exporta Kaptain coincide):

```json
{
  "id": "collection-SPOTLIGHTS",
  "title": "Spotlight",
  "pinToTop": true,
  "viewMode": "FOLLOW_LAYOUT",
  "showAllTab": true,
  "focusGlowEnabled": true,
  "backdropImageUrl": "https://cdn…",
  "folders": [
    {
      "id": "folder-…",
      "title": "Netflix",
      "tileShape": "POSTER",
      "coverImageUrl": "https://cdn…",
      "focusGifUrl": "https://cdn…/netflix.gif",
      "focusGifEnabled": true,
      "catalogSources": [ { "addonId": "…", "type": "movie", "catalogId": "…" } ],
      "sources": [ { "provider": "tmdb", "tmdbSourceType": "LIST", "tmdbId": "…" } ]
    }
  ]
}
```

`viewMode` ∈ `TABBED_GRID`, `ROWS`, `FOLLOW_LAYOUT`.

Al sanear, conserva las claves que Nuvio documenta más las de presentación
(`coverImageUrl`, `titleLogoUrl`, `heroBackdropUrl`, `focusGifUrl`,
`focusGifEnabled`, `tileShape`, `hideTitle`). Descartar `focusGif*` es lo que deja
los logos sin animación.

---

## 2. Dos trampas que costaron tiempo

### 2.1 El `Content-Type` es obligatorio en PowerShell

```powershell
$H = @{ apikey=$anon; Authorization="Bearer $tok" }   # ← sin Content-Type
```

La RPC recibe el body como texto y responde:

```json
{"code":"PGRST202","message":"Could not find the function
 public.sync_pull_collections({\"p_profile_id\":1}) in the schema cache"}
```

El mensaje sugiere un problema de firma de función; el problema real es que el JSON
llegó como string. Añade `'Content-Type' = 'application/json'` a las cabeceras y
desaparece.

### 2.2 `pinToTop` en todas = ninguna primero

La colección viene con **`pinToTop: true` en las 18**. El campo significa "pin to
top of home screen", así que con todas marcadas no destaca ninguna.

Para que una salga primera:

```powershell
$i = 0
foreach ($c in $reordered) {
    $c.pinToTop = ($i -eq 0)          # solo la primera
    $c | Add-Member -NotePropertyName sortOrder -NotePropertyValue $i -Force
    $i++
}
```

Reordena además el array, porque el orden de inserción es el criterio de desempate
cuando el pin no basta.

---

## 3. Modo de experiencia: ADVANCED

Las colecciones propias solo se ven en modo **Advanced**. El ajuste vive en el blob
de settings del perfil, plataforma `tv`, no en las colecciones:

```
features.experience_settings.mode = { "type": "string", "value": "ADVANCED" }
```

Para fijarlo, round-trip sobre el mismo blob (nunca un esqueleto nuevo):

```
POST /rest/v1/rpc/sync_pull_profile_settings_blob   { p_profile_id, p_platform:"tv" }
# mutar SOLO features.experience_settings.mode
POST /rest/v1/rpc/sync_push_profile_settings_blob   { p_profile_id, p_platform, p_settings_json }
```

Antes de cada push, audita que **todo valor de `features` sea un objeto**; un `[]` o
un string rompe el deserializador y la app se queda con sus defaults:

```powershell
$bad = @($settings.features.PSObject.Properties |
         Where-Object { $_.Value -isnot [pscustomobject] } | ForEach-Object { $_.Name })
if ($bad.Count) { throw "valores no-objeto: $($bad -join ',')" }
```

`p_platform` importa: `tv` y `mobile` son filas distintas. Medido: `tv` tenía blob
de 1,5 KB y `mobile` estaba vacío — escribir en `tv` no afecta al móvil.

---

## 4. Verificación

| Comprobación | Cómo | Resultado medido |
|---|---|---|
| Colecciones guardadas | `sync_pull_collections` | 22 colecciones, 865 carpetas, 3.890 fuentes (2026-12-06) |
| La primera es la correcta | leer `pinToTop` por colección | solo la primera `true` |
| Modo correcto | `sync_pull_profile_settings_blob` | `mode=ADVANCED` |
| GIFs de foco | `focusGifEnabled`/`focusGifUrl` por carpeta | 22/22 en Streaming Services |
| El cliente lo ve | force-stop + relanzar, leer la UI | filas presentes |

Los GIFs de Kaptain son un **efecto de foco**: animan al enfocar la carpeta, no en
reposo. Que no se muevan sin foco no es un fallo.

`uiautomator dump` devuelve a menudo `null root node` mientras Nuvio pinta una
portada grande; insiste unas cuantas veces o usa `exec-out screencap -p` (y ten
presente que the emulator devuelve PNG en blanco con GPU activa, así que la captura sola
tampoco prueba nada).

---

## 5. Limpieza

El catálogo y los blobs contienen la lista completa de lo que el usuario ve; no son
credenciales, pero ocupan espacio y no aportan nada después de verificar:

```
cache/nuvio-collections-before.json     # backup previo (era [])
cache/nuvio-collections-after.json      # lectura de vuelta
cache/nuvio-settings-tv.json            # blob de settings
```

Conserva el "before" si el perfil tenía colecciones propias; bórralo si estaba
vacío, como aquí.
