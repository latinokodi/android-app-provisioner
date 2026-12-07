# Android App Provisioner

<img src="https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white" alt="Android"> <img src="https://img.shields.io/badge/Windows-0078D4?logo=windows&logoColor=white" alt="Windows"> <img src="https://img.shields.io/badge/macOS-000000?logo=apple&logoColor=white" alt="macOS"> <img src="https://img.shields.io/badge/Linux-FCC624?logo=linux&logoColor=black" alt="Linux"> <img src="https://img.shields.io/badge/PowerShell-5391FE?logo=powershell&logoColor=white" alt="PowerShell"> <img src="https://img.shields.io/badge/Bash-4EAA25?logo=gnubash&logoColor=white" alt="Bash"> <img src="https://img.shields.io/badge/Licencia-MIT-blue" alt="MIT">

> **English:** a full technical README is available at [`README.en.md`](README.en.md).

Instala y deja listas tus aplicaciones en **cualquier dispositivo Android**: teléfonos,
tabletas, televisores y cajas de Android TV, Fire TV, y también emuladores.

No es un instalador a ciegas. Pregunta qué aparato tienes y qué quieres instalar,
elige la versión correcta del archivo para ese aparato, y comprueba que la aplicación
**de verdad abre y se ve**. Si algo no puede funcionar, te lo dice antes de que
descargues nada.

---

## Qué problema resuelve

Instalar aplicaciones fuera de la tienda oficial suele fallar por tres motivos, y los
tres son invisibles hasta que ya perdiste el tiempo:

| Lo que pasa | Por qué | Qué hace este proyecto |
|---|---|---|
| La instalación se rechaza | Descargaste la versión equivocada para el procesador de tu aparato | Elige la versión correcta según tu dispositivo, antes de descargar |
| Se instala pero no aparece en el televisor | Está pensada solo para teléfonos | Avisa de antemano y te ofrece cómo abrirla igualmente |
| Se abre, se cierra, y no sabes por qué | El aparato es más viejo de lo que la app necesita | Revisa la versión de Android antes de bajar el archivo |

El proyecto está pensado para que la conversación sea corta y honesta, no para
aparentar que todo salió bien.

---

## Aplicaciones incluidas

Todas con su nombre real, su identificador y su licencia. Nada de categorías vagas.

**Reproductores y televisión**

<img src="https://img.shields.io/badge/Kodi-17B2E7?logo=kodi&logoColor=white" alt="Kodi"> <img src="https://img.shields.io/badge/VLC-FF8800?logo=vlc&logoColor=white" alt="VLC"> <img src="https://img.shields.io/badge/Nuvio-5B8DEF" alt="Nuvio"> <img src="https://img.shields.io/badge/Stremio-7B5EA7" alt="Stremio">

**Video sin cuenta**

<img src="https://img.shields.io/badge/NewPipe-FF0000?logo=youtube&logoColor=white" alt="NewPipe"> <img src="https://img.shields.io/badge/PipePipe-B3261E" alt="PipePipe"> <img src="https://img.shields.io/badge/TubeHaus-0F9D58" alt="TubeHaus">

**Música**

<img src="https://img.shields.io/badge/SimpMusic-1DB954" alt="SimpMusic"> <img src="https://img.shields.io/badge/Musike-C3EC52" alt="Musike">

**Navegadores**

<img src="https://img.shields.io/badge/Bare-4A90D9" alt="Bare"> <img src="https://img.shields.io/badge/Cromite-2C3E50?logo=chromium&logoColor=white" alt="Cromite"> <img src="https://img.shields.io/badge/Iceraven-FF7139?logo=firefox&logoColor=white" alt="Iceraven"> <img src="https://img.shields.io/badge/Brave-FB542B?logo=brave&logoColor=white" alt="Brave">

**Utilidades y descargas**

<img src="https://img.shields.io/badge/F--Droid-1976D2?logo=fdroid&logoColor=white" alt="F-Droid"> <img src="https://img.shields.io/badge/Material_Files-607D8B" alt="Material Files"> <img src="https://img.shields.io/badge/TorrServe-37474F" alt="TorrServe"> <img src="https://img.shields.io/badge/LibreTorrent-455A64" alt="LibreTorrent"> <img src="https://img.shields.io/badge/Downloader-E64A19" alt="Downloader">

**Juegos retro y pantalla de inicio**

<img src="https://img.shields.io/badge/Lemuroid-8E44AD" alt="Lemuroid"> <img src="https://img.shields.io/badge/RetroArch-16A085" alt="RetroArch"> <img src="https://img.shields.io/badge/couch--tv-34495E" alt="couch-tv"> <img src="https://img.shields.io/badge/Projectivy-5D4037" alt="Projectivy">

La lista completa, con versiones y enlaces verificados, está en
[`reference/app-index.md`](reference/app-index.md).

---

## Cómo se usa

**No hay nada que instalar ni que ejecutar tú.** El uso consiste en apuntar tu agente
de IA a este repositorio y pedirle lo que quieres. El agente lee las instrucciones,
hace las preguntas necesarias y ejecuta él mismo las descargas, las instalaciones y
las comprobaciones.

Tú solo contestas tres cosas cuando te las pregunte: qué aparato es, qué aplicaciones
quieres, y si prefieres una versión estable o de prueba cuando haya que elegir. El
resto lo hace el agente.

<img src="https://img.shields.io/badge/1-Preguntar-2ea44f" alt="Paso 1"> <img src="https://img.shields.io/badge/2-Descargar_lo_correcto-2ea44f" alt="Paso 2"> <img src="https://img.shields.io/badge/3-Instalar-2ea44f" alt="Paso 3"> <img src="https://img.shields.io/badge/4-Comprobar_que_abre-2ea44f" alt="Paso 4"> <img src="https://img.shields.io/badge/5-Configurar-2ea44f" alt="Paso 5">

### Cómo se le dice al agente

**Si tu agente admite habilidades o instrucciones por repositorio**, apúntalo a
`https://github.com/latinokodi/android-app-provisioner` y pídele la tarea directamente:

```
Instala y configura mis aplicaciones en el televisor Android que tengo en la red.
```

**Si tu agente trabaja sobre archivos del proyecto**, clona el repositorio y dile que
lea `SKILL.md` antes de empezar:

```
Clona https://github.com/latinokodi/android-app-provisioner y sigue SKILL.md para
dejar listo mi Android TV.
```

En ambos casos el agente se encarga de todo. Los comandos que aparecen en `SKILL.md`
son las instrucciones que el agente ejecuta, **no algo que tengas que escribir tú**.

### Qué hace el agente por su cuenta

| | |
|---|---|
| Comprueba que el aparato responde y es el correcto | Antes de tocar nada |
| Elige la versión del archivo adecuada para tu procesador | Sin que tengas que saber cuál es |
| Descarga y verifica la huella digital | Si no coincide, no instala |
| Instala y confirma que la aplicación **abre y se ve** | No se fía de que diga "instalado" |
| Configura lo que haga falta | Y te dice qué queda en tus manos |

Cuando algo requiere que tú actúes en el aparato — iniciar sesión, elegir una carpeta,
pulsar un botón — el agente te lo dice explícitamente y espera. Nunca da por hecho algo
que no ha podido comprobar.

---

## Lo que necesitas

El agente trabaja desde tu propio ordenador, y este proyecto cubre los tres casos:

| | |
|---|---|
| **Windows** | Con PowerShell, que ya viene instalado |
| **macOS** | Con la terminal, que también viene instalada |
| **Linux** | Con la terminal. Para regenerar la documentación hace falta PowerShell 7 (`pwsh`), que se instala aparte; **instalar y verificar apps no lo necesita** |
| El aparato Android en la **misma red** | Es la condición que no se puede saltar |
| La depuración por USB activada | Se activa en los ajustes del aparato; el agente te guía paso a paso |
| Nada más | No hace falta cuenta de Google ni tienda de aplicaciones |

El aparato y el ordenador tienen que verse en la red local. Si están en redes
distintas — por ejemplo, el televisor en una red de invitados — la conexión no
funcionará, y el agente te lo dirá antes de intentar nada.

### Qué está probado en cada sistema

| Tarea | Windows | macOS | Linux |
|---|---|---|---|
| Conectar, descargar, instalar | Probado | Misma lógica, sin probar en hardware | Misma lógica, sin probar en hardware |
| Verificar que la app abre | Probado | Misma lógica, sin probar en hardware | Misma lógica, sin probar en hardware |
| Configurar la app | Probado | Misma lógica, sin probar en hardware | Misma lógica, sin probar en hardware |
| Regenerar la documentación | Probado | Requiere `pwsh` | Requiere `pwsh` |

Los scripts son los mismos en los tres sistemas; lo que cambia es el intérprete. El
proyecto se desarrolló y se probó sobre todo en Windows, y en macOS y Linux los
comandos existen pero no se han ejercitado contra un aparato real. Si algo falla ahí,
será un detalle del script, no del procedimiento.

---

## Cómo se evita el desastre

Tres reglas que el proyecto aplica siempre, y que explican por qué tarda un poco más:

**Nada se instala sin comprobar.** Cada archivo se identifica por su huella digital
(SHA-256). Si no coincide con la registrada, no se instala.

**Una aplicación instalada no es una aplicación que funciona.** Después de instalar,
se abre de verdad y se revisa que llegue a la pantalla y muestre texto. Hay cinco
comprobaciones y todas tienen que pasar.

**Nada destructivo ocurre sin avisar.** Borrar un perfil, reiniciar el aparato o
cambiar la pantalla de inicio son decisiones tuyas, y cada una tiene su propia
pregunta y su propio camino de vuelta.

---

## Si algo sale mal

Cada error conocido tiene su ficha, con el mensaje exacto que produce y la solución
probada. Están en [`reference/error-catalog.md`](reference/error-catalog.md), y el
sistema los reconoce en lugar de adivinar.

---

## Para quien quiera entender el interior

El proyecto se organiza en tres piezas:

**Un registro de aplicaciones** en
[`reference/registry/apps.yaml`](reference/registry/apps.yaml). Es la única fuente de
verdad: nombre, identificador, licencia, enlaces por tipo de procesador, huella
digital, versión mínima de Android y categoría de lanzador. Si algo no está ahí, no
existe para el proyecto.

**Scripts** en `scripts/`, con versión para PowerShell y para Linux/Mac. Hacen desde
la conexión hasta la verificación de que la app se ve.

**Documentación generada** a partir del registro. No se edita a mano; si el registro
cambia, los documentos se regeneran solos y hay una comprobación que falla si no
coinciden.

### Las piezas, una por una

Cada pieza se lee solo cuando hace falta, no todas de golpe:

| Dónde | Para qué | Cuándo se usa |
|---|---|---|
| [SKILL.md](SKILL.md) | El recorrido principal, con sus preguntas | Siempre; es el punto de partida |
| [intake](skills/intake/SKILL.md) | Las preguntas iniciales y el catálogo de apps | Al empezar |
| [device-preparation](skills/device-preparation/SKILL.md) | Activar la depuración en cada tipo de aparato | El aparato aún no responde |
| [adb-device-control](skills/adb-device-control/SKILL.md) | Conectar y confirmar que es el aparato correcto | Falta la conexión |
| [apk-acquisition](skills/apk-acquisition/SKILL.md) | Descargar y verificar el archivo correcto | Antes de instalar |
| [verified-installs](reference/verified-installs.md) | Ficha de cada app, generada del registro | Para saber de dónde sale cada app |
| [apk-sources](reference/apk-sources.md) | De dónde se descarga cada cosa | Para resolver un origen dudoso |
| [app-index](reference/app-index.md) | Todas las apps en una tabla | Consulta rápida |
| [cloud-client-config](skills/cloud-client-config/SKILL.md) | Configurar cuentas, perfiles y addons | Ajustes que viven en la nube |
| [nuvio-stremio-procedure](reference/nuvio-stremio-procedure.md) | Cómo se configuraron Nuvio y Stremio | Repetir o depurar esa configuración |
| [kaptain-collection-procedure](reference/kaptain-collection-procedure.md) | Instalar una colección curada | Poner orden en la pantalla de inicio |
| [nuvio-badges-procedure](reference/nuvio-badges-procedure.md) | Etiquetas en los resultados | Poner distintivos a las fuentes |
| [aiostreams-aiometadata](skills/aiostreams-aiometadata/SKILL.md) | El par de servicios de fuentes y catálogo | Montar el sistema de reproducción |
| [aiostreams-aiometadata-procedure](reference/aiostreams-aiometadata-procedure.md) | Detalle de campos y errores de ese par | Depurar el sistema |
| [kodi-provisioning](skills/kodi-provisioning/SKILL.md) | Fuentes, addons y dependencias de Kodi | Si quieres Kodi |
| [variables-file-management](skills/variables-file-management/SKILL.md) | Crear y mantener tus credenciales | Antes de necesitar una clave |
| [optional-debloat](skills/optional-debloat/SKILL.md) | Reducir anuncios y peso | Opcional, solo si lo pides |
| [optional-launcher](skills/optional-launcher/SKILL.md) | Cambiar la pantalla de inicio, y volver atrás | Opcional, solo si lo pides |

---

## Estado del proyecto

| | |
|---|---|
| Aplicaciones registradas | 22 |
| Comprobaciones automáticas | 34, sin necesidad de ningún aparato |
| Enlaces verificados con huella digital | la totalidad |
| Licencia | MIT |

Las comprobaciones se ejecutan solas en cada cambio. Si una aplicación nueva rompe el
registro, se detecta antes de publicarlo.

---

## Licencia

El código y los textos de este proyecto son de uso libre bajo licencia MIT, en el
archivo [`LICENSE`](LICENSE).

Las aplicaciones que instala **no** son parte de este proyecto y tienen sus propias
licencias, que están anotadas una por una junto a cada aplicación. Este proyecto no
incluye ningún contenido de terceros, ni claves, ni cuentas: si algo así hace falta,
lo pones tú en tu propio archivo `VARIABLES.txt`, que nunca se publica.
