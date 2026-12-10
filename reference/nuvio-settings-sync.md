# Ajustes de Nuvio — qué aplica el blob y qué no

Medido contra un perfil real (`mobile` + `tv`) en Android 9, cliente **Nuvio Mobile
1.0.1** (`com.nuvio.app`). Complementa [`nuvio-badges-procedure.md`](nuvio-badges-procedure.md)
y [`kaptain-collection-procedure.md`](kaptain-collection-procedure.md).

El objetivo era configurar el cliente entero desde la base de datos, sin tocar la UI.
El resultado se divide en dos listas: lo que el cliente **lee** del blob y aplica, y
lo que **guarda pero ignora**.

---

## 1. Forma del blob

`POST /rest/v1/rpc/sync_push_profile_settings_blob` acepta:

```json
{ "p_profile_id": 1, "p_platform": "mobile",
  "p_settings_json": { "features": { "<dominio>": { "<clave>": { "type": "...", "value": ... } } } } }
```

Dos formas conviven, y confundirlas es el fallo silencioso:

| Forma | Dominios | Valor |
|---|---|---|
| Mapa de preferencias DataStore | `theme_settings`, `player_settings`, `debrid_settings`, `stream_badge_settings`, `notifications_settings`, `tmdb_settings`, `mdblist_settings` | `{ "clave_1": { "type": "boolean", "value": true } }` |
| Cadena JSON opaca | `meta_screen_settings_payload`, `poster_card_style_settings_payload`, `card_depth_style_settings_payload`, `continue_watching_settings_payload`, `collection_mobile_settings_payload`, `trakt_settings_payload` | `"<json serializado>"` |

La clave de perfil lleva sufijo `_<profile_id>` (`selected_theme_1`); algunos ajustes
globales del dispositivo van sin sufijo (`update_channel`).

## 2. Lo que el cliente aplica desde el blob

| Dominio | Resultado |
|---|---|
| `stream_badge_settings` | **sí** — `stream_badge_rules`, `stream_badge_placement`, `show_file_size_badges`, `show_addon_logo`, `show_badges_in_player` |
| `experience_settings` | **sí** — `mode = ADVANCED` habilita colecciones propias |
| `player_settings` → `forceresume_1` | **sí** (única clave de ese dominio que se aplicó) |

Verificación en dispositivo, no en servidor:

```
/data/data/com.nuvio.app/shared_prefs/nuvio_stream_badge_settings.xml   # ~242 KB con el set
/data/data/com.nuvio.app/shared_prefs/nuvio_player_settings.xml         # forceresume_1=true
```

## 3. Lo que el cliente ignora (aunque el 204 diga que sí)

Se empujaron valores válidos, el `sync_pull_profile_settings_blob` los devuelve
intactos, la app se reinicia con `am force-stop`… y el DataStore local sigue vacío o
con el valor por defecto:

| Ajuste | Blob | Dispositivo |
|---|---|---|
| `theme_settings`: `amoled_enabled`, `selected_theme=DARK` | presente | `nuvio_theme_settings.xml` → `<map />` |
| `player_settings`: `auto_skip_movie_credits_1`, `animeskip_enabled_1`, `preferred_audio_language_1=es-MX` | presente | solo `forceresume_1` |
| `debrid_settings`: `debrid_enabled_1=true`, `debrid_torbox_api_key_1`, `debrid_preferred_resolver_provider_id_1=torbox` | presente | `debrid_enabled_1=false`, clave vacía |
| `meta_screen_settings_payload`: `PRODUCTION` y `COMMENTS` a `false` | `204` | las 10 secciones siguen `true` |
| `notifications_settings`: `episode_release_alerts_enabled=true` | presente | sin escribir |

Escribir los `shared_prefs` a mano con `root` **tampoco** funciona: el cliente los
sobrescribe al arrancar. En `nuvio_theme_settings.xml` quedó `<map />` y en el de
debrid el token se vació.

**Conclusión:** tema, debrid, reproductor (salvo `forceresume`), pantalla de detalles,
notificaciones y estilo de póster solo persisten si se cambian **en la app**. El blob
es de ida, no de vuelta, para esos dominios.

## 4. Nota de almacenamiento en móvil

El cliente TV documentado usa `files/datastore/*.preferences_pb`. El **móvil** usa
`shared_prefs/` con un fichero por dominio (`nuvio_<dominio>.xml`) y sufijo `_1` en
las claves. Mismo contenido conceptual, distinto almacén.

## 5. RPC de ajustes por dominio

Probados con sesión válida: solo existe `sync_push_home_catalog_settings` (responde
`PGRST203`, sobrecarga ambigua). `sync_push_player_settings`, `sync_push_theme_settings`,
`sync_push_debrid_settings`, `sync_push_tmdb_settings`, `sync_push_updater_settings`,
`sync_push_meta_screen_settings`, `sync_push_episode_notifications`,
`sync_push_continue_watching_settings`, `sync_push_library_settings`,
`sync_push_poster_card_style` y `sync_push_card_depth_style` devuelven `PGRST202`
(no existen). Es decir: no hay endpoint por dominio; todo va por el blob del perfil.

## 6. Ajustes que sí viven fuera del blob

| Ajuste | Almacén |
|---|---|
| `update_channel` (`stable`/`beta`) | `nuvio_updater.xml`, clave sin sufijo |
| Orden/visibilidad de catálogos del home | `nuvio_home_catalog_settings.xml` (`catalog_settings_payload_1`) |
| Badges | `nuvio_stream_badge_settings.xml` |
