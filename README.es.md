# Android App Provisioner

<img src="https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white" alt="Android"> <img src="https://img.shields.io/badge/Windows-0078D4?logo=windows&logoColor=white" alt="Windows"> <img src="https://img.shields.io/badge/Linux-FCC624?logo=linux&logoColor=black" alt="Linux"> <img src="https://img.shields.io/badge/PowerShell-5391FE?logo=powershell&logoColor=white" alt="PowerShell"> <img src="https://img.shields.io/badge/Bash-4EAA25?logo=gnubash&logoColor=white" alt="Bash"> <img src="https://img.shields.io/badge/Licencia-MIT-blue" alt="MIT">

> **English:** a full technical README is available at [`README.md`](README.md).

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

Se le pide a tu asistente de IA que use esta habilidad, y él conduce la conversación.
Tú solo contestas: qué aparato es, qué quieres instalar, y si prefieres una versión
estable o de prueba cuando haya que elegir.

El asistente hace lo demás: comprueba que el aparato responde, descarga, verifica que
el archivo es el correcto, instala, y **confirma que la aplicación abre**.

<img src="https://img.shields.io/badge/1-Preguntar-2ea44f" alt="Paso 1"> <img src="https://img.shields.io/badge/2-Descargar_lo_correcto-2ea44f" alt="Paso 2"> <img src="https://img.shields.io/badge/3-Instalar-2ea44f" alt="Paso 3"> <img src="https://img.shields.io/badge/4-Comprobar_que_abre-2ea44f" alt="Paso 4"> <img src="https://img.shields.io/badge/5-Configurar-2ea44f" alt="Paso 5">

Si quieres hacerlo tú a mano, cada paso tiene su comando documentado en
[`SKILL.md`](SKILL.md), pero no es lo normal.

---

## Lo que necesitas

| | |
|---|---|
| Un ordenador con Windows, Linux o Mac | Es desde donde se hace todo |
| El aparato Android en la misma red | O conectado por cable |
| La depuración por USB activada | Se activa en los ajustes del aparato; el asistente te guía |
| Nada más | No hace falta cuenta de Google ni tienda de aplicaciones |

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

---

## Estado del proyecto

| | |
|---|---|
| Aplicaciones registradas | 22 |
| Comprobaciones automáticas | 32, sin necesidad de ningún aparato |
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
