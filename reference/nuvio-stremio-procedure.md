# Nuvio + Stremio — endpoints y procedimientos registrados

Registro verbatim de cómo se configuraron ambos clientes en un emulador Android 9
con root: la cuenta de Nuvio, la vinculación por código de TV, la inyección de la
misma lista de addons en los dos clientes, y los endpoints exactos que hacen falta.
Todo lo que sigue se ejecutó y se comprobó contra el dispositivo.

Compañero de [`cloud-client-config`](../skills/cloud-client-config/SKILL.md), que
cubre las reglas generales; esto es el "cómo se hace en estos dos clientes".

---

## 0. Resumen de diferencias clave

Los dos clientes aceptan los mismos manifest URLs, pero los almacenan de forma
completamente distinta:

| | Stremio | Nuvio |
|---|---|---|
| Dónde viven los addons | En **tu cuenta** (API de Stremio) **y** en el perfil del dispositivo | Solo en la **nube** (Supabase), por perfil |
| Formato | `transportUrl` + `manifest` completo | `url` + `name` + `enabled` + `sort_order` |
| Si el manifest está mal | El cliente no deserializa: `missing field 'types'` | Solo ficará la URL; el fallo es al abrir la fila |
| Recarga tras cambio | **No** relee: hay que escribir `core.xml` | Sí, con force-stop |
| Endpoint de escritura | `POST https://api.strem.io/api/addonCollectionSet` | `POST /rest/v1/rpc/sync_push_addons` |

La consecuencia práctica: **Stremio es el caso difícil** porque guarda el manifiesto
entero en el dispositivo y su caché no se invalida sola.

> **Resultado medido en un despliegue limpio (2026-12, MuMu Player 12 / Android 12).**
> Con ADB root disponible (`adb root` → `uid=0`, ver
> [`platform-notes.md`](platform-notes.md) → *Emulators without root*), el camino que
> funcionó fue **el de la nube en los dos clientes**, no la escritura a mano:
>
> | | Stremio | Nuvio |
> |---|---|---|
> | Escritura | `addonCollectionSet` (9 addons, AIOMetadata 1º) | `sync_push_addons` (2 addons, `sort_order` 0 y 1) |
> | Login del cliente | UI `input text` sobre email/contraseña | código de TV `YV2-AZA` aprobado por RPC |
> | Estado en disco | `core.xml` 193 B → 71 KB, 6 addons | `addon_preferences.preferences_pb` 0 → 997 B |
>
> **Stremio poda addons por su cuenta.** Tras el login, de 9 en la cuenta quedaron 6
> en el dispositivo: desaparecieron YouTube, WatchHub y Public Domain Movies. No es un
> fallo — la app sincroniza su propia lista de addons por defecto y descarta los que
> considera vacíos. No lo "corrijas" reinyectando.
>
> **El parser de protobuf de Nuvio no hizo falta.** `sync_push_addons` + abrir la app
> escribió el Proto DataStore por sí solo. Escribirlo a mano habría chocado con el CRC
> final del fichero.

---

## 0.1 Inyectar sin depender de la UI: qué es automatizable

| Paso | Automatizable | Cómo |
|---|---|---|
| Crear cuenta Stremio | sí | `POST api.strem.io/api/register`; sin confirmación de email |
| Crear cuenta Nuvio | sí | `POST /auth/v1/signup` con la publishable key documentada |
| Publicar addons (ambos) | sí | ver §1.1 y §2.4 |
| Login de Stremio en el cliente | sí, frágil | `input tap` por coordenadas + `input text`; verificar por `core.xml` |
| Login de Nuvio en el cliente | **mejor por código** | leer el `user_code` en pantalla y aprobarlo por RPC (§2.3) |
| Confirmar resultado | sí | pull del store + captura; **nunca** fiarse del `200` de la API |

La publishable key de Nuvio está **publicada en la documentación**, no solo en el
bundle: `https://nuvio.tv/docs/server-api` → *Publishable key*. Buscarla en el
bundle (`nuvio.tv/link` → chunks → JWT con `role:anon`) sigue funcionando, pero el
sitio documentado es la fuente que no rota sin aviso.

---

## 1. Stremio

### 1.1 API de cuenta (no oficial, pero estable)

Base: `https://api.strem.io/api/`. Autenticación con `authKey` de la sesión.

| Operación | Endpoint | Body |
|---|---|---|
| Login | `POST /api/login` | `{ "email", "password" }` → `result.authKey` |
| Leer addons | `POST /api/addonCollectionGet` | `{ "authKey", "updateStat": false }` |
| Escribir addons | `POST /api/addonCollectionSet` | `{ "authKey", "addons": [...] }` |

Cada entrada de `addons` es:

```json
{
  "transportName": "http",
  "transportUrl": "https://host/stremio/<uuid>/<token>/manifest.json",
  "manifest": { "id": "...", "name": "...", "version": "...", "types": [...],
                "resources": [...], "catalogs": [...] }
}
```

**El `manifest` debe ser el del addon, no un resumen.** Empujar
`{id, name, version}` es lo que produce el error del cliente:

```
AddonsPulledFromApi: Serialization error: result.addons[0].manifest:
missing field `types` at line 1 column 230
```

Descarga cada manifest antes de empujarlo. Eso además evita que la UI muestre
nombre y versión vacíos.

### 1.2 `Max descriptor size reached`

`POST addonCollectionSet` tiene un límite de tamaño por descriptor. Un addon con
muchos catálogos lo rompe:

```json
{"code":20004,"message":"Max descriptor size reached"}
```

Medido: AIOMetadata declara **109 catálogos**, 54.768 caracteres de manifiesto.
Recortar `catalogs` a 26 reduce el manifiesto a 9.292 caracteres (−83%) y pasa.

Recortar `catalogs` en el manifiesto **que se sube a la cuenta** es seguro: los
catálogos no mostrados siguen existiendo en el addon; solo dejas de anunciarlos.
Hazlo igual en el `core.xml` del dispositivo para que los dos lados coincidan.

### 1.3 El cliente no recarga: escribir el perfil

Stremio persiste el perfil entero, incluidos los addons, en
`/data/data/com.stremio.one/shared_prefs/core.xml`, dentro de un `<string name="profile">`
con JSON escapado. `am force-stop` + relanzar **no** basta.

Procedimiento, con root y la app parada:

```
1. am force-stop com.stremio.one
2. pidof com.stremio.one debe estar vacío          (si no: ABORTAR)
3. pull core.xml                                   (backup)
4. HTML-decode → localizar <string name="profile"> → JSON.parse
5. mutar el array `addons`
6. JSON.stringify compacto → HTML-encode → sustituir el contenido del <string>
7. re-parsear el XML y comprobar el número de addons
8. push → cp → chown u0_a<uid>:u0_a<uid> → chmod 660
9. am start, volver a pull y comprobar que no ha revertido
```

Detalles que no se pueden saltar:

- **Nunca escribir con la app viva.** Android vuelca su copia en memoria al salir.
- El `uid` sale de `dumpsys package com.stremio.one | grep userId=`; medido
  `userId=10097` → `u0_a97`.
- El JSON va **HTML-encoded** dentro del XML (`"` → `&quot;`).
- Escribe compacto: el JSON original eran 11 KB; con indentación el XML pasaba de
  21 KB a 129 KB sin ninguna ventaja.

### 1.4 Borrar addons también en la cuenta

Si solo editas el dispositivo, la cuenta los devuelve al sincronizar. Para quitar
YouTube / WatchHub / Public Domain Movies hubo que hacer las dos cosas:

```powershell
# cuenta: filtrar por manifest.id y volver a empujar la lista
$keep = @($all | Where-Object { $drop -notcontains $_.manifest.id })
# dispositivo: mismo filtro sobre el array de core.xml
```

Verificación en tres niveles, porque los dos primeros pueden pasar mientras el
cliente sigue sin usar la lista: recuento en `core.xml` tras arrancar → pestaña
Complementos en la UI → un título real que muestre el proveedor nuevo.

---

## 2. Nuvio

### 2.0 BetterPosters — pósters, y por qué no es una colección

**No es un addon de catálogo ni una colección: es un addon que cambia el arte.**
Se instala como cualquier addon (`sync_push_addons` en Nuvio, `addonCollectionSet`
en Stremio) y no toca ni los streams ni los subtítulos.

| Dato | Valor medido (2026-12) |
|---|---|
| Manifest público | `https://btttr.cc/manifest.json` |
| id / nombre | `community.betterposters` / `BetterPosters` |
| versión | `1.0.0` |
| tipos | `movie`, `series` |
| recursos | `catalog`, `meta` |
| catálogos (manifest desnudo) | **6 declarados, 4 filas** |
| catálogos (token con `upstreams`) | medido: **35 declarados, 33 filas** |
| tamaño del manifest | 1 KB desnudo / 4,5 KB con upstream |

**Declarado no es visible.** Un catálogo con `extraRequired` no puede pintarse como
fila del home: el cliente no tiene valor que pasarle y solo aparece al buscar. Los
dos `bp-search` son buscador, no fila. Por eso el manifest desnudo da **4 filas**, no
6 — y por eso un usuario que cuenta catálogos piensa que falta algo.

**Un token sin `upstreams` no aporta catálogo.** BetterPosters decora pósters; no
tiene fuente propia. Su config es
`{"version":1,"upstreams":["<manifest de un addon de catálogo>"]}`. Con upstream
hereda esas filas y les cambia el arte; sin upstream solo puede ofrecer
Trakt trending/popular y un buscador. Comprobarlo antes de instalar:

```powershell
$m = Invoke-RestMethod $manifestUrl -Headers @{ 'User-Agent' = 'Mozilla/5.0' }
$declared   = @($m.catalogs).Count
$searchOnly = @($m.catalogs | Where-Object { @($_.extra | Where-Object { $_.isRequired }).Count -gt 0 }).Count
"declarado: $declared   filas: $($declared - $searchOnly)"
```

Es público y no necesita cuenta: **instalarlo no requiere preguntar por credenciales**.
El configurador (`https://btttr.cc/configure`) genera además un manifest **por
usuario** con la forma `btttr.cc/<base64url>/manifest.json` (~1,8 KB de token) que
lleva los tags, la fuente de rating y el catálogo envuelto. Ese token **es la
configuración del usuario**: no va al repo, se trata como credencial.

**Orden en la lista:** después de AIOMetadata y AIOStreams, antes de los subtítulos.
En Stremio medido: `AIOMetadata, AIOStreams, Cinemeta, BetterPosters, OpenSubtitles…`.

**Trampa al probar la URL a mano:** no reconstruyas el token "parecido". Un token
truncado devuelve `404 Cannot GET /<token>`, y un `200` del host raíz (`btttr.cc/`)
no demuestra nada. Prueba **la URL completa, sin retipear**, y comprueba que el
`id` sea `community.betterposters` antes de instalarla.

### 2.0 bis. Kaptain's Mega Collection — filas del home, solo Nuvio

**Stremio no tiene concepto de colecciones.** Este blob escribe `collections` del
perfil de Nuvio; no existe equivalente en Stremio, así que **nunca** se ofrece para
un target Stremio. En Nuvio sí, siempre, junto a BetterPosters.

Inventario real de la fuente (leído en vivo): **22 colecciones, 865 carpetas, 3890
fuentes**, ~1,7 MB de JSON útil. Las mayores: Film Collections 255, Actors 159,
Legendary Directors 84, Networks 80, International Cinema 65.

`sync_push_collections` **reemplaza el blob completo**; `[]` lo borra. Pull → mutar →
push, sin excepción. En el dispositivo queda como
`files/datastore/collections.preferences_pb` (medido: **1,22 MB**), y la app lo
escribe sola al arrancar — no hay que codificar protobuf.

---

## 2.1 Documentación y backend

Documentación oficial: **https://nuvio.tv/docs/server-api**

Es una app Next.js: un `fetch` normal devuelve markup hidratado, no prosa. Los
endpoints están en los payloads `self.__next_f.push([1,"…"])`. Concatenarlos,
parsear el JSON escapado y buscar `(GET|POST|PUT|PATCH|DELETE)\s+(/…)` da **37
endpoints**. `/docs` redirige a `/docs/server-api`; `/docs/api`, `/server-api` y
`docs.nuvio.tv` son 404 o no resuelven.

| Servicio | Base |
|---|---|
| REST | `https://api.nuvio.tv/rest/v1/` |
| Auth | `https://api.nuvio.tv/auth/v1/` |
| Edge Functions | `https://api.nuvio.tv/functions/v1/` |

Headers en toda llamada: `apikey: <publishable_key>` y
`Authorization: Bearer <access_token>`.

La publishable key no está en la doc como constante: se extrae del bundle web
(`nuvio.tv/link` → chunks `/_next/static/...js`) buscando un JWT cuyo payload tenga
`"role":"anon"`. Es una clave de cliente, no un secreto, pero **no la hardcodees**:
rota.

### 2.2 Crear cuenta

```
POST /auth/v1/signup
{ "email": "...", "password": "..." }
→ 200 { access_token, user: { id, confirmed_at, ... } }
```

**No requiere confirmación de email.** `confirmed_at` viene relleno en la misma
respuesta, así que una dirección `@example.com` sirve al instante. El token dura
7 días (`expires_in: 604800`).

Si se hace login repetido, Supabase responde `Too many requests` en
`grant_type=password`. No reintentar en bucle: esperar, o mejor usar el token de
una sesión existente.

### 2.3 Vincular el TV por código — **no está en la doc**

El flujo del código de 6 caracteres (`F7R-M59`) vive solo en el cliente web. Las
funciones están en
`https://nuvio.tv/_next/static/chunks/app/link/page-*.js`, y llaman a dos RPC:

| Paso | Llamada | Body | Respuesta |
|---|---|---|---|
| Verificar | `POST /rest/v1/rpc/get_device_login_session` | `{ "p_user_code": "F7R-M59" }` | `[{ success, device_name, device_type, expires_at }]` |
| Aprobar | `POST /rest/v1/rpc/approve_device_login_session` | `{ "p_user_code": "F7R-M59" }` | `[{ success, device_name, device_type }]` |

**Ambas exigen sesión autenticada.** Con solo la publishable key:

```
{"code":"42501","message":"permission denied for function get_device_login_session"}
```

Es el diseño correcto: nadie puede autorizar un dispositivo sin una cuenta. El
código se consume al aprobarlo; una segunda llamada devuelve
`Invalid or expired device code`.

El código lo genera la app y caduca en ~5 minutos (`Expires in 04:35` medido).

### 2.4 Addons: el contrato exacto

`sync_push_addons` **reemplaza por completo** la lista del perfil: cualquier addon
omitido se borra. Siempre pull → merge → push.

| Operación | Llamada |
|---|---|
| Listar | `GET /rest/v1/addons?select=*&profile_id=eq.1&order=sort_order` |
| Reemplazar | `POST /rest/v1/rpc/sync_push_addons` |

Body del push:

```json
{
  "p_profile_id": 1,
  "p_addons": [
    { "url": "https://.../manifest.json", "name": "AIOMetadata", "enabled": true, "sort_order": 0 }
  ]
}
```

Campos por addon: `url` (obligatorio), `name`, `enabled` (default true),
`sort_order` (default 0). Deduplicación por `md5(url)` por usuario y perfil; un push
solo actualiza la fila si cambia `name`, `enabled` o `sort_order`. Respuesta
`204 No Content`.

**Trampa de lectura con PowerShell:** `Invoke-RestMethod` sobre esa consulta
devuelve un objeto que se imprime como `System.Object[]` y hace que `.Count` diga
`1`. Usa `Invoke-WebRequest` y `ConvertFrom-Json` sobre `.Content`, o el recuento
será falso y creerás que el push no funcionó.

### 2.5 El token de la app, sin pedir la contraseña

La app guarda la sesión en
`/data/data/com.nuvio.tv/shared_prefs/com.nuvio.tv_preferences.xml`, clave
`sb-api-nuvio-tv-session`, con JSON escapado (incluye `access_token`,
`refresh_token` y `user`). Con root:

```powershell
$xml = (adb shell "su -c 'cat /data/data/com.nuvio.tv/shared_prefs/com.nuvio.tv_preferences.xml'") -join "`n"
$tok = [regex]::Match([System.Net.WebUtility]::HtmlDecode($xml), '"access_token":"([^"]+)"').Groups[1].Value
```

Sirve para operar la cuenta mientras la sesión viva, sin gastar intentos de login.
Es el camino que la skill prefiere: reusar sesión antes que password grant.

### 2.6 Recarga de addons en el cliente

Nuvio cachea los manifiestos en
`/data/data/com.nuvio.tv/shared_prefs/addon_manifest_cache.xml` (medido: 163 KB con
6 addons). Tras un push, `am force-stop` + relanzar **sí** hace que relea: el
fichero bajó a 9,6 KB y solo conservó Cinemeta — es decir, purgó lo viejo y volvió
a pedir lo nuevo.

Si quieres comprobar que el cliente ve la lista nueva sin depender del fichero,
abre Ajustes → Account: muestra `Signed in <email>` y el perfil activo.

---

## 3. La misma lista en los dos clientes

Un manifest URL es portable; lo que no lo es, es el formato de almacenamiento.

```powershell
# 1. fuente de verdad: lo que tiene Stremio en el dispositivo
adb pull /data/data/com.stremio.one/shared_prefs/core.xml
# decodificar <string name="profile"> → JSON.parse → $prof.addons

# 2. excluir lo local del dispositivo
$keep = $prof.addons | Where-Object { $_.manifest.id -ne 'org.stremio.local' }

# 3. Stremio: empujar a la cuenta con el manifest completo
# 4. Nuvio: mapear a su forma, conservando cualquier extra que ya tuviera
$payload = foreach ($a in $keep) {
  @{ url = $a.transportUrl; name = $a.manifest.name; enabled = $true; sort_order = $i++ }
}
```

`org.stremio.local` (`http://127.0.0.1:11470/local-addon/manifest.json`) **no** se
copia: apunta al servidor interno del propio cliente y en Nuvio no resuelve.

Resultado medido: 6 addons en los dos, más el que Nuvio traía de fábrica
(`Nuvio Catalog Addon OpenSubtitles v3`), que se conserva porque el merge es por
URL y no lo pisaba nada.

---

## 4. Actualizar la app de Nuvio

`GET https://api.github.com/repos/NuvioMedia/NuvioTV/releases?per_page=5`

| Tag | Canal | versionCode | Tamaño x86_64 |
|---|---|---|---|
| `1.2.0-beta.4` | prerelease | **1083** | 75,2 MB |
| `1.1.1` | stable | **1081** | 54,5 MB |

**`releases/tag/1.1.1` es "the latest release" para GitHub, pero NO es el más
nuevo.** La beta tiene versionCode mayor. Instalar 1.1.1 encima de la beta es un
downgrade:

```
INSTALL_FAILED_VERSION_DOWNGRADE
```

Nada de esto lo evita en Android 9: `adb install -r`, `adb install -d -r` ni
`pm install --downgrade` (el flag llegó en Android 10; aquí da
`Unknown option --downgrade`).

Y aunque se consiga, **la app se autoactualiza sola en ~1 minuto**: en la prueba, la
instalación manual quedó a las `21:58:01` y la beta volvió a las `21:59:17`. Solo
tiene sentido forzar la estable si antes se desactiva el actualizador.

Procedimiento con root cuando de verdad hace falta bajar de versión (detallado en
`E-INSTALL-DOWN`): backup de `/data/data/<pkg>` → uninstall → install → restaurar →
**`chown` al uid nuevo** (cambió de `u0_a96` a `u0_a99`; sin reasignar, la sesión
restaurada existe pero es ilegible y la app arranca deslogueada).

---

## 5. Verificación de cierre

| Comprobación | Cómo | Esperado |
|---|---|---|
| Addons en la cuenta Stremio | `addonCollectionGet` | recuento y nombres |
| Addons en el dispositivo Stremio | `core.xml` tras arrancar | mismo recuento, sin revertir |
| Addons en Nuvio | `GET /rest/v1/addons?profile_id=eq.1` | mismo recuento |
| Nuvio ve la lista nueva | `addon_manifest_cache.xml` o Account | cache purgado / `Signed in` |
| El stack funciona | abrir un título y ver streams | resultados reales, latinos arriba |

Un `200`, un `204` o un recuento contado con el parser equivocado no son pruebas.
Lo que vale es leer de vuelta desde el cliente.

---

## 6. Errores con firma propia

| Firma | Causa | Remedio |
|---|---|---|
| `missing field 'types'` | manifest resumido empujado a Stremio | empujar el manifest completo |
| `Max descriptor size reached` | manifiesto con demasiados catálogos | recortar `catalogs` de los dos lados |
| `permission denied for function get_device_login_session` | llamada sin sesión | crear cuenta primero |
| `Invalid or expired device code` | código ya usado o caducado | generar uno nuevo en la app |
| `Too many requests` en `/auth/v1/token` | logins seguidos | esperar, o reusar el token de la app |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | estable sobre beta | ver §4 |
| `.Count = 1` con `System.Object[]` | `Invoke-RestMethod` sobre `/rest/v1/addons` | usar `Invoke-WebRequest` + `ConvertFrom-Json` |
