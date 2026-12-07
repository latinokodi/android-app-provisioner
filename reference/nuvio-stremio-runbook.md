# Nuvio + Stremio — runbook ejecutable de punta a punta

Este documento es una **secuencia de comandos**, no una explicación. Un agente que
lo siga de arriba abajo deja Nuvio y Stremio funcionando con cuentas nuevas, addons,
colecciones y pósters. Cada paso se comprobó contra un dispositivo real
(2026-12-06, MuMu Player 12 / Android 12, SDK 32).

Compañero de:
[`nuvio-stremio-procedure.md`](nuvio-stremio-procedure.md) (endpoints y forma de los
datos), [`kaptain-collection-procedure.md`](kaptain-collection-procedure.md) (blob de
colecciones), [`aiostreams-aiometadata-procedure.md`](aiostreams-aiometadata-procedure.md)
(config de idioma y presets).

---

## 0. Qué termina instalado y dónde

| Pieza | Nuvio | Stremio | Mecanismo |
|---|---|---|---|
| AIOMetadata | ✅ | ✅ | addon |
| AIOStreams | ✅ | ✅ | addon |
| **BetterPosters** | ✅ | ✅ | addon |
| **Kaptain's Mega Collection** | ✅ | ❌ **no existe** | `collections` |
| Cuenta | sí | sí | signup por API |
| Login del cliente | código de TV | email + contraseña | — |

**Kaptain's es solo Nuvio.** Stremio no tiene concepto de colecciones; no hay dónde
escribirlo. Ofrecerlo para Stremio es un error de diseño, no una preferencia.

---

## 1. Variables y contraseñas

Todo vive en `VARIABLES.txt` en la raíz del toolkit (está en `.gitignore`). **Nunca**
por línea de comandos: acaba en el historial del shell y en la tabla de procesos.

```powershell
$root = "F:\PyApps\1TempIA\android-app-provisioner"
Set-Location $root

function New-Secret([int]$n) {
  $b = New-Object byte[] $n
  [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
  (([Convert]::ToBase64String($b)) -replace '[^A-Za-z0-9]', 'x')
}
function Get-Var([string]$n) {
  ((Get-Content VARIABLES.txt | Where-Object { $_ -match "^$n=" } | Select-Object -First 1) -replace "^$n=", '').Trim()
}
function Add-Var([string]$k, [string]$v) {
  $lines = (Get-Content VARIABLES.txt -ErrorAction SilentlyContinue) | Where-Object { $_ -notmatch "^$k=" }
  ($lines + "$k=$v") | Set-Content VARIABLES.txt -Encoding utf8NoBOM
}
if (-not (Test-Path VARIABLES.txt)) { New-Item -ItemType File VARIABLES.txt | Out-Null }
icacls VARIABLES.txt /inheritance:r /grant:r "$($env:USERNAME):(F)" | Out-Null
```

**Comprueba que escribiste de verdad.** Un `Set-Content` que falla en silencio deja
un fichero de 0 bytes y `Get-Content` posterior devuelve `$null`, no un error:

```powershell
# después de escribir, verifica SIEMPRE:
(Get-Item VARIABLES.txt).Length -gt 0        # false = no escribiste nada
```

---

## 2. Crear la cuenta de Stremio (API, sin confirmación de email)

```powershell
$stEmail = ("provision." + (New-Secret 6).Substring(0, 8)).ToLower() + "@mailinator.com"
$stPass  = (New-Secret 18).Substring(0, 18)

$body = @{ email = $stEmail; password = $stPass; authKey = $null } | ConvertTo-Json -Compress
$r = Invoke-RestMethod 'https://api.strem.io/api/register' -Method Post `
       -ContentType 'application/json' -Body $body -TimeoutSec 60

Add-Var 'STREMIO_EMAIL'    $stEmail
Add-Var 'STREMIO_PASSWORD' $stPass
Add-Var 'STREMIO_AUTHKEY'  $r.result.authKey      # 44 chars
```

Respuesta: `result.authKey` y `result.user._id`. **No hace falta confirmar el email**
y `@mailinator.com` funciona. Cuentas desechables: si el usuario quiere conservar el
setup, que cambie el email y la contraseña después.

Si la cuenta ya existe, `register` falla; entonces `POST /api/login` devuelve el
`authKey`. No reintentes en bucle: `Too many requests` en login es un bloqueo real.

---

## 3. Crear la cuenta de Nuvio (API, sin confirmación de email)

La publishable key está **publicada** en `https://nuvio.tv/docs/server-api` →
*Publishable key*. También se puede extraer del bundle (`nuvio.tv/link` → chunks →
JWT con `role:anon`), pero la doc es la fuente que no rota sin aviso.

```powershell
$nvKey   = 'sb_publishable_1Clq8rlTVACkdcZuqr6_AD__xUUC_EN'   # pública, no secreta
$nvEmail = ("nuvio." + (New-Secret 8).ToLower()) + "@mailinator.com"
$nvPass  = New-Secret 20

$body = @{ email = $nvEmail; password = $nvPass } | ConvertTo-Json -Compress
$r = Invoke-RestMethod 'https://api.nuvio.tv/auth/v1/signup' -Method Post `
       -ContentType 'application/json' -Headers @{ apikey = $nvKey } `
       -Body $body -TimeoutSec 60

Add-Var 'NUVIO_EMAIL'       $nvEmail
Add-Var 'NUVIO_PASSWORD'    $nvPass
Add-Var 'NUVIO_USERID'      $r.user.id
Add-Var 'NUVIO_APIKEY'      $nvKey
Add-Var 'NUVIO_ACCESSTOKEN' $r.access_token          # ~939 chars, dura 7 días
```

Contraseña **mínimo 6 caracteres** o `422 weak_password`.

---

## 4. Crear las dos configuraciones de contenido

### 4.1 AIOMetadata (no necesita claves: la instancia trae TMDB integrada)

```powershell
$metaPw = (New-Secret 18).Substring(0, 18)
Add-Var 'AIOMETA_PASSWORD' $metaPw

$cfg  = @{ language = 'es-MX'; tmdb = @{ forceLatinCastNames = $true }; apiKeys = @{} }
$body = @{ config = $cfg; password = $metaPw } | ConvertTo-Json -Depth 8 -Compress
$r = Invoke-RestMethod 'https://aiometadata.elfhosted.com/api/config/save' -Method Post `
       -ContentType 'application/json' -Body $body -TimeoutSec 60

Add-Var 'AIOMETA_UUID'     $r.userUUID
Add-Var 'AIOMETA_MANIFEST' $r.installUrl
```

Verifica **antes de seguir**: el manifest debe declarar ~109 catálogos y la sinopsis
de `tt0133093` debe venir en español.

```powershell
$m = Invoke-RestMethod $r.installUrl
"catalogs: $(@($m.catalogs).Count)"          # 109 esperado
(Invoke-RestMethod "https://aiometadata.elfhosted.com/stremio/$($r.userUUID)/meta/movie/tt0133093.json").meta.description
```

### 4.2 AIOStreams (necesita las claves debrid)

```powershell
# las claves del usuario, en VARIABLES.txt, nunca en pantalla
$tb = Get-Var 'API_TORBOX'          # (o el nombre que use el usuario)
$rd = Get-Var 'API_REAL-DEBRID'

# valida ANTES de configurar: el fallo de credenciales es silencioso en play
(Invoke-RestMethod 'https://api.torbox.app/v1/api/user/me' -Headers @{ Authorization = "Bearer $tb" }).data.cooldown_until
(Invoke-RestMethod 'https://api.real-debrid.com/rest/1.0/user' -Headers @{ Authorization = "Bearer $rd" }).premium
```

Construye la config **con** `formatter` y `presets` (omitirlos da `USER_INVALID_CONFIG`)
y los 6 presets buenos. Detalle completo, incluido el patrón latino y el orden de
ranking: [`aiostreams-aiometadata-procedure.md`](aiostreams-aiometadata-procedure.md).

```powershell
$aioPw = (New-Secret 18).Substring(0, 18)
$body  = [ordered]@{ config = $config; password = $aioPw } | ConvertTo-Json -Depth 12 -Compress
$r = Invoke-RestMethod 'https://aiostreams.viren070.me/api/v1/user' -Method Post `
       -ContentType 'application/json' -Body $body -TimeoutSec 90

Add-Var 'AIO_UUID'     $r.data.uuid
Add-Var 'AIO_PASSWORD' $aioPw
```

**El `encryptedPassword` NO se transcribe a mano.** Re léelo de la API; copiarlo del
transcript produce `Invalid password` en el manifest (ver
`E-AIO-ENCPW-TRANSCRIBED`):

```powershell
$pair = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("$($r.data.uuid):$aioPw"))
$enc  = (Invoke-RestMethod "https://aiostreams.viren070.me/api/v1/user?raw=true" `
           -Headers @{ Authorization = "Basic $pair" }).data.encryptedPassword
Add-Var 'AIO_ENCPW'   $enc
Add-Var 'AIO_MANIFEST' "https://aiostreams.viren070.me/stremio/$($r.data.uuid)/$enc/manifest.json"
```

---

## 5. Instalar los addons — Stremio

```powershell
$sKey = Get-Var 'STREMIO_AUTHKEY'

# descargar manifiestos REALES antes de empujarlos (un resumen da
# "missing field `types`"); AIOMetadata supera el limite de descriptor:
$meta = Invoke-RestMethod (Get-Var 'AIOMETA_MANIFEST') -TimeoutSec 60
$meta.catalogs = @($meta.catalogs | Select-Object -First 26)     # 54 KB -> 25 KB
$aio  = Invoke-RestMethod (Get-Var 'AIO_MANIFEST')  -TimeoutSec 60
$bp   = Invoke-RestMethod 'https://btttr.cc/manifest.json' -TimeoutSec 60

$cur = Invoke-RestMethod 'https://api.strem.io/api/addonCollectionGet' -Method Post `
         -ContentType 'application/json' `
         -Body (@{ authKey = $sKey; updateStat = $false } | ConvertTo-Json) -TimeoutSec 60
$cur.result.addons | ConvertTo-Json -Depth 12 | Set-Content cache\stremio-addons-backup.json

$new = @(
  [ordered]@{ transportName='http'; transportUrl=(Get-Var 'AIOMETA_MANIFEST'); manifest=$meta }
  [ordered]@{ transportName='http'; transportUrl=(Get-Var 'AIO_MANIFEST');    manifest=$aio  }
  [ordered]@{ transportName='http'; transportUrl='https://btttr.cc/manifest.json'; manifest=$bp }
)
$keepIds = $new | ForEach-Object { $_.manifest.id }
$final   = @($new) + @($cur.result.addons | Where-Object { $keepIds -notcontains $_.manifest.id })

Invoke-RestMethod 'https://api.strem.io/api/addonCollectionSet' -Method Post `
  -ContentType 'application/json' -Body (@{ authKey=$sKey; addons=$final } | ConvertTo-Json -Depth 20 -Compress)
```

**Orden obligatorio:** AIOMetadata → AIOStreams → BetterPosters → subtítulos.

---

## 6. Instalar los addons — Nuvio

```powershell
$nvKey = Get-Var 'NUVIO_APIKEY'
$tok   = Get-Var 'NUVIO_ACCESSTOKEN'
$H     = @{ apikey = $nvKey; Authorization = "Bearer $tok"; 'Content-Type' = 'application/json' }

# sync_push_addons REEMPLAZA la lista completa: pull -> merge -> push
$body = @{
  p_profile_id = 1
  p_addons = @(
    @{ url = (Get-Var 'AIOMETA_MANIFEST');       name = 'AIOMetadata';   enabled = $true; sort_order = 0 }
    @{ url = (Get-Var 'AIO_MANIFEST');           name = 'AIOStreams';    enabled = $true; sort_order = 1 }
    @{ url = 'https://btttr.cc/manifest.json';   name = 'BetterPosters'; enabled = $true; sort_order = 2 }
  )
} | ConvertTo-Json -Depth 6 -Compress

Invoke-WebRequest 'https://api.nuvio.tv/rest/v1/rpc/sync_push_addons' -Method Post `
  -Headers $H -Body $body -TimeoutSec 90 | Select-Object StatusCode      # 204
```

El `Content-Type` es obligatorio: sin él la RPC lee el JSON como texto y responde
`PGRST202 Could not find the function …` (ver `E-NUVIO-RPC-NOT-FOUND`).

---

## 7. Colecciones de Kaptain — **solo Nuvio**

```powershell
# la fuente está protegida por origen: sin Referer devuelve un fichero de 104 bytes
curl.exe -sSL --retry 2 -H "Referer: https://kaptain.stream/" `
  -o .tmp\kaptain.js "https://kaptain.stream/collections/database.js"

$raw   = Get-Content .tmp\kaptain.js -Raw
$i     = $raw.IndexOf('window.NUVIO_DATABASE = [')
$start = $raw.IndexOf('[', $i)
$arr   = $raw.Substring($start, $raw.LastIndexOf(']') - $start + 1) | ConvertFrom-Json

$body = @{ p_profile_id = 1; p_collections_json = @($arr) } | ConvertTo-Json -Depth 30 -Compress
Invoke-WebRequest 'https://api.nuvio.tv/rest/v1/rpc/sync_push_collections' -Method Post `
  -Headers $H -Body $body -TimeoutSec 180 | Select-Object StatusCode    # 204
```

**Reemplaza el blob completo**; `[]` lo borra. Cuenta la fuente, no cites cifras
viejas: medido 2026-12-06 → **22 colecciones, 865 carpetas, 3.890 fuentes**.

---

## 8. Entrar en los clientes del dispositivo

### 8.1 Stremio — email y contraseña por UI

```powershell
$adb = ".\adb\adb.exe"; $s = "127.0.0.1:16384"
& $adb -s $s shell "am force-stop com.stremio.one"
& $adb -s $s shell "monkey -p com.stremio.one -c android.intent.category.LAUNCHER 1"
# "Log in" -> email -> password -> "Login"; coordenadas medidas a 900x1600:
& $adb -s $s shell "input tap 800 736"     # Log in
& $adb -s $s shell "input tap 800 203";  & $adb -s $s shell "input text '$(Get-Var STREMIO_EMAIL)'"
& $adb -s $s shell "input tap 800 346";  & $adb -s $s shell "input text '$(Get-Var STREMIO_PASSWORD)'"
& $adb -s $s shell "input keyevent KEYCODE_BACK"
& $adb -s $s shell "input tap 800 593"     # Login
```

Verifica **leyendo el perfil**, no la pantalla:

```powershell
& $adb -s $s pull /data/data/com.stremio.one/shared_prefs/core.xml .tmp\core.xml
$p = ([System.Net.WebUtility]::HtmlDecode((Select-String -Path .tmp\core.xml -Pattern 'name="profile">(.*?)</string>').Matches[0].Groups[1].Value)) | ConvertFrom-Json
@($p.addons).Count        # esperado: uno por addon, con AIOMetadata primero
```

`core.xml` pasa de ~193 B (sin perfil) a ~71 KB con el perfil. Si sigue en 193 B, el
login no ocurrió: no sigas.

> **Stremio poda addons por su cuenta.** De 9 en la cuenta pueden quedar 6 en el
> dispositivo (desaparecen YouTube, WatchHub, Public Domain Movies). No es un fallo
> y no se reinyecta.

### 8.2 Nuvio — código de TV aprobado por RPC (no por UI)

Abre la app; muestra un código de 6 caracteres (`YV2-AZA`) válido ~5 minutos.

```powershell
$code = 'YV2-AZA'      # el que muestre la pantalla AHORA
Invoke-RestMethod 'https://api.nuvio.tv/rest/v1/rpc/get_device_login_session' -Method Post `
  -Headers $H -Body (@{ p_user_code = $code } | ConvertTo-Json -Compress)
Invoke-RestMethod 'https://api.nuvio.tv/rest/v1/rpc/approve_device_login_session' -Method Post `
  -Headers $H -Body (@{ p_user_code = $code } | ConvertTo-Json -Compress)
```

Ambas exigen sesión autenticada; con solo la publishable key dan `42501 permission
denied`. El código se consume al aprobarlo.

---

## 9. Verificación obligatoria (tres niveles, ninguno opcional)

Un `204` de la API **no** es prueba de que el cliente lo use.

```powershell
# 1. disco
& $adb -s $s pull /data/data/com.nuvio.tv/files/datastore/collections.preferences_pb .tmp\c.pb
(Get-Item .tmp\c.pb).Length              # ~1.2 MB con Kaptain; 0 = no escribio
& $adb -s $s pull /data/data/com.nuvio.tv/files/datastore/addon_preferences.preferences_pb .tmp\a.pb
(Get-Item .tmp\a.pb).Length              # ~1 KB con 3 addons; 0 = store sin inicializar

# 2. UI: captura y mirar la imagen, no solo el header del PNG
& $adb -s $s exec-out screencap -p > .tmp\nuvio.png

# 3. uso: un titulo real debe listar streams del proveedor nuevo
$man = Get-Var 'AIO_MANIFEST'
@((Invoke-RestMethod "$man/stream/movie/tt33764258.json" -TimeoutSec 150).streams).Count
```

Criterios de aceptación medidos (2026-12-06):

| Comprobación | Valor esperado |
|---|---|
| Streams para `tt33764258` (La Odisea) | ~5.300, latino en la posición **1** |
| Addons en `core.xml` (Stremio) | 7, con AIOMetadata primero |
| `addon_preferences.preferences_pb` (Nuvio) | ~997 B, 3 addons, `enabled: true` |
| `collections.preferences_pb` (Nuvio) | ~1,22 MB |

---

## 10. Errores que este runbook ya evita

| Síntoma | Causa | Dónde |
|---|---|---|
| `Invalid password` en el manifest | `encryptedPassword` transcrito a mano | `E-AIO-ENCPW-TRANSCRIBED` |
| `PGRST202 Could not find the function` | falta `Content-Type` | `E-NUVIO-RPC-NOT-FOUND` |
| `Max descriptor size reached` | AIOMetadata con 109 catálogos | recortar a 26 |
| `missing field 'types'` en Stremio | se empujó un resumen del manifest | descargar el manifest real |
| **BetterPosters muestra 4 filas y no 6** | 2 catálogos son `bp-search` con `extraRequired`; **no es un fallo** | contarlos: declarado ≠ visible |
| **BetterPosters no añade catálogo alguno** | el token no lleva `upstreams`: solo decora | configurar en `btttr.cc/configure` envolviendo un catálogo |
| `42501 permission denied` en el código TV | falta la sesión del usuario | aprobar con su token |
| Lo instalaste y el cliente no lo ve | solo se miró el `204` | §9, los tres niveles |
| `VARIABLES.txt` de 0 bytes | `Set-Content` que falló en silencio | comprobar `.Length` |
