"""Test the packaged native window, QR and four UDP controllers."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
if sys.platform == 'win32':
    command = [str(root / 'dist/GamePadroid-Windows-x64.exe')]
else:
    setup_script = root / 'dist/prepare-linux.sh'
    if not setup_script.is_file() or not os.access(setup_script, os.X_OK):
        raise RuntimeError('No se genero el script ejecutable prepare-linux.sh')
    command = [
        str(root / 'dist/GamePadroid-Linux-x86_64.AppImage'), '--appimage-extract-and-run'
    ]
with tempfile.TemporaryDirectory(prefix='gamepadroid-smoke-') as directory:
    report = Path(directory) / 'result.json'
    env = dict(os.environ)
    if sys.platform != 'win32':
        env['QT_QPA_PLATFORM'] = 'offscreen'
    subprocess.run(command + ['--smoke-report', str(report)], env=env, check=True, timeout=60)
    result = json.loads(report.read_text(encoding='utf-8'))
    if not result['ok']:
        raise RuntimeError(result['error'])
print('OK: ventana nativa, QR, cuatro mandos y cierre sin navegador')
