"""Check the packaged HTTP UI and receiver without requiring a virtual driver."""
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from urllib.request import Request, urlopen

root = Path(__file__).resolve().parents[1]
command = [str(root / "dist/GamePadroid-Windows-x64.exe")] if sys.platform == "win32" else [
    str(root / "dist/GamePadroid-Linux-x86_64.AppImage"), "--appimage-extract-and-run"
]


def request(path, body=None):
    data = None if body is None else json.dumps(body).encode()
    with urlopen(Request("http://127.0.0.1:8765" + path, data=data,
                         headers={"Content-Type": "application/json"}), timeout=2) as response:
        return response.read()


process = subprocess.Popen(command, env={**os.environ, "BROWSER": "/bin/true"})
try:
    for attempt in range(60):
        if process.poll() is not None:
            raise RuntimeError("El ejecutable terminó antes de abrir la interfaz")
        try:
            assert b"GAMEPADROID" in request("/")
            break
        except OSError:
            time.sleep(0.5)
    else:
        raise RuntimeError("La interfaz no arrancó")
    request("/api/start", {"host": "127.0.0.1", "port": 19876, "backend": "none"})
    for attempt in range(20):
        if json.loads(request("/api/status"))["status"] == "listening":
            break
        time.sleep(0.1)
    else:
        raise RuntimeError("El receptor no arrancó")
    request("/api/stop", {})
    print("OK: interfaz y receptor empaquetados")
finally:
    process.terminate()
    process.wait(timeout=10)
