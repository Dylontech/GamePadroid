# GamePadroid para PC

El receptor se distribuye como **AppImage para Linux x86_64** y **EXE portable
para Windows x64**, con Python, Qt y las dependencias incluidos. Al abrirlo
aparece una ventana de escritorio propia, sin navegador ni servidor HTTP.
Al abrirla, la aplicación inicia el receptor automáticamente, selecciona la
primera IP de red disponible y muestra el QR. Solo hay que escanearlo desde
Android. Desde esa ventana también puedes detener o reiniciar el receptor y
ver los cuatro mandos y sus controles. Cerrar la ventana detiene el receptor y
libera los mandos virtuales. Windows abre la aplicación sin consola.

La interfaz web anterior sigue disponible opcionalmente ejecutando
`python interfaz.py`; los paquetes de escritorio utilizan `desktop.py`.

## Obtener los paquetes

En GitHub Actions ejecuta **Desktop packages** y descarga el artefacto de tu
sistema al finalizar. También se ejecuta al subir cambios del receptor o una
etiqueta `v*`. Los archivos resultantes son:

- `GamePadroid-Linux-x86_64.AppImage`
- `GamePadroid-Windows-x64.exe`

En Linux da permiso de ejecución al archivo (`chmod +x GamePadroid-Linux-x86_64.AppImage`).
Si falta FUSE, ejecútalo con `--appimage-extract-and-run`.
La compilación automática usa Ubuntu 22.04; requiere glibc 2.35 o posterior.
Un AppImage compilado localmente puede requerir una glibc más reciente, según
el sistema donde se construya; para distribuir usa el de GitHub Actions.

## Preparación del mando virtual

- **Windows:** instala [ViGEmBus](https://github.com/nefarius/ViGEmBus/releases)
  una vez, con permisos de administrador. El EXE incluye vgamepad y su DLL,
  pero no instala el controlador. Permite el puerto UDP 9876 en el firewall
  de tu red privada. El ejecutable no está firmado.
- **Linux:** carga `uinput` con `sudo modprobe uinput` y configura permisos
  para `/dev/uinput`. Por ejemplo, crea `/etc/udev/rules.d/99-uinput.rules`
  con `KERNEL=="uinput", MODE="0660", GROUP="input", OPTIONS+="static_node=uinput"`,
  añade tu usuario al grupo `input` (`sudo usermod -aG input "$USER"`) y reinicia.
  Ese grupo da acceso a dispositivos de entrada; no ejecutes la app como root.

Conecta el móvil y el PC a la misma red y escanea el QR que aparece al abrir la
aplicación. La opción «Solo diagnóstico» funciona sin controlador virtual.

## QR y varios jugadores

Actualiza tanto el receptor de PC como la app Android. Inicia el receptor en
`0.0.0.0`, selecciona automáticamente la primera IP de tu Wi-Fi/Ethernet y
muestra el QR. Pulsa **ESCANEAR QR** en cada teléfono. El mismo QR sirve para
todos; si el PC tiene varias redes, puedes elegir otra IP en la ventana.
El código contiene la dirección y el puerto del receptor; no necesita Internet.
Si cambias de red o puerto, vuelve a escanear el QR actualizado.

Cada conexión UDP crea un mando virtual independiente (máximo cuatro).
Android muestra el número asignado solo después de recibir respuesta del PC;
la conexión manual también recibe esta confirmación. Los números identifican
las conexiones en GamePadroid; el juego puede ordenar los mandos de otra forma.
El juego debe admitir multijugador local y varios mandos.

Si un teléfono deja de enviar durante un segundo, su mando queda en neutro.
El dispositivo se conserva diez segundos para cortes breves de Wi-Fi y luego
se elimina, liberando una plaza. Android avisa si el PC deja de responder.
Las redes de invitados con aislamiento y los firewalls pueden bloquear UDP:
permite el puerto del receptor en la red privada. El QR facilita introducir la
dirección; no constituye autenticación. Usa una red de confianza.

## Compilar localmente

Compila cada formato en su propio sistema operativo, con Python 3.12 y un
entorno virtual. PyInstaller no genera el EXE de Windows desde Linux.

```sh
python -m venv .venv
# Linux: source .venv/bin/activate
# Windows PowerShell: .venv\Scripts\Activate.ps1
python -m pip install -r requirements-build.txt
```

En Linux instala [appimagetool](https://github.com/AppImage/appimagetool/releases/tag/continuous)
para x86_64, dale permiso de ejecución y define `APPIMAGETOOL` con su ruta
absoluta, o colócalo en el PATH con el nombre `appimagetool`.

```sh
python scripts/build-desktop.py
python scripts/smoke-desktop.py
```

Los paquetes quedan en `dist/`. La prueba abre el paquete y verifica la interfaz
nativa, el QR, cuatro conexiones UDP y el cierre en modo diagnóstico; no
requiere hardware. En Linux esta prueba usa Qt en modo `offscreen`.
