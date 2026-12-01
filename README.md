# GamePadroid para PC

El receptor se distribuye como **AppImage para Linux x86_64** y **EXE portable
para Windows x64**, con Python y las dependencias incluidos. Al abrirlo aparece
una consola y se abre la interfaz en el navegador en http://127.0.0.1:8765.
Mantén la consola abierta mientras juegas; usa Ctrl+C en ella para salir.
Cerrar la pestaña del navegador no cierra el receptor.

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

Conecta el móvil y el PC a la misma red y usa en el teléfono la IP indicada por
la interfaz. La opción «Solo diagnóstico» funciona sin controlador virtual.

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
HTTP y el arranque del receptor en modo diagnóstico; no requiere hardware.
