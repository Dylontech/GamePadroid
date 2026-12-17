"""Build on the target OS: Linux x86_64 AppImage or Windows x64 EXE."""
from pathlib import Path
import os
import platform
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def main():
    if sys.platform not in ("linux", "win32"):
        raise SystemExit("Compila en Linux o Windows, según el formato deseado.")
    if platform.machine().lower() not in ("x86_64", "amd64"):
        raise SystemExit("Estos paquetes requieren un equipo x86_64/x64.")
    windows = sys.platform == "win32"
    command = [
        sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean",
        "--name", "GamePadroid", "--windowed",
        "--add-data", str(ROOT / "packaging/gamepadroid.png") + os.pathsep + "packaging",
        "--distpath", str(ROOT / "build/frozen"),
        "--workpath", str(ROOT / "build/pyinstaller"),
        "--specpath", str(ROOT / "build"),
        "--onefile" if windows else "--onedir",
        "--collect-all", "vgamepad" if windows else "evdev",
        str(ROOT / "desktop.py"),
    ]
    subprocess.run(command, cwd=ROOT, check=True)
    output = ROOT / "dist"
    output.mkdir(exist_ok=True)
    if windows:
        shutil.copy2(ROOT / "build/frozen/GamePadroid.exe", output / "GamePadroid-Windows-x64.exe")
        return
    tool = os.environ.get("APPIMAGETOOL") or shutil.which("appimagetool")
    if not tool:
        raise SystemExit("Instala appimagetool o define APPIMAGETOOL con su ruta absoluta.")
    appdir = ROOT / "build/GamePadroid.AppDir"
    if appdir.exists():
        shutil.rmtree(appdir)
    shutil.copytree(ROOT / "build/frozen/GamePadroid", appdir / "usr/bin")
    setup_script = ROOT / "scripts/prepare-linux.sh"
    shutil.copy2(setup_script, appdir / setup_script.name)
    (appdir / setup_script.name).chmod(0o755)
    shutil.copy2(setup_script, output / setup_script.name)
    (output / setup_script.name).chmod(0o755)
    for name in ("gamepadroid.desktop", "gamepadroid.png"):
        shutil.copy2(ROOT / "packaging" / name, appdir / name)
    (appdir / ".DirIcon").symlink_to("gamepadroid.png")
    launcher = appdir / "AppRun"
    launcher.write_text('#!/bin/sh\nAPPDIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"\nexec "$APPDIR/usr/bin/GamePadroid" "$@"\n')
    launcher.chmod(0o755)
    staged = ROOT / "build/GamePadroid-new.AppImage"
    runtime = os.environ.get("APPIMAGE_RUNTIME")
    subprocess.run(
        [tool, "--appimage-extract-and-run", *(["--runtime-file", runtime] if runtime else []), str(appdir), str(staged)],
        env={**os.environ, "ARCH": "x86_64"}, check=True,
    )
    staged.replace(output / "GamePadroid-Linux-x86_64.AppImage")


if __name__ == "__main__":
    main()
