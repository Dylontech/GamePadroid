#!/usr/bin/env python3
"""Interfaz web local para controlar el receptor de GamePadroid.

Ejecuta `python interfaz.py` y abre http://127.0.0.1:8765 en este PC.
La interfaz web solo escucha en localhost; el receptor UDP escucha en la
dirección de red seleccionada para que el teléfono pueda conectarse.
"""
from __future__ import annotations

import argparse
import ipaddress
import json
import logging
import socket
import threading
import time
import webbrowser
from collections import deque
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

from protocol import DEFAULT_PORT
from receptor import run_receiver

WEB_HOST = "127.0.0.1"
WEB_PORT = 8765
BACKENDS = {"auto", "linux", "windows", "none"}
MAX_REQUEST_SIZE = 4096
LOGGER = logging.getLogger(__name__)

PAGE = r"""<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>GamePadroid · Receptor</title>
  <style>
    :root {
      color-scheme: dark;
      --bg: #101522; --panel: #20293d; --edge: #41516b;
      --mint: #b6f46a; --text: #e6e9db; --muted: #9aa8bd;
      --red: #ff7777; --blue: #9daef9;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0; min-height: 100vh; display: grid; place-items: center;
      padding: 28px; background:
        radial-gradient(ellipse at 50% 0%, #26314a 0, transparent 55%), var(--bg);
      color: var(--text); font: 15px/1.5 system-ui, sans-serif;
    }
    main { width: min(760px, 100%); }
    header { display: flex; align-items: center; gap: 14px; margin: 0 0 24px; }
    .logo {
      display: grid; place-items: center; width: 48px; height: 48px;
      border: 1px solid #536a45; border-radius: 14px;
      color: var(--mint); background: #1b2a25; font-size: 25px;
    }
    h1 { margin: 0; font-size: clamp(23px, 5vw, 32px); letter-spacing: 1px; }
    header p { margin: 2px 0 0; color: var(--muted); }
    .card {
      margin: 14px 0; padding: 22px; border: 1px solid #33415a;
      border-radius: 18px; background: color-mix(in srgb, var(--panel) 94%, transparent);
      box-shadow: 0 14px 40px #080c1480;
    }
    .status { display: flex; align-items: center; gap: 12px; }
    .dot { width: 12px; height: 12px; border-radius: 50%; background: #68758a; }
    .dot.connected { background: var(--mint); box-shadow: 0 0 16px #b6f46a99; }
    .dot.busy { background: var(--blue); }
    .dot.error { background: var(--red); }
    .status strong { font-size: 18px; }
    .status small { display: block; color: var(--muted); }
    .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 14px; }
    label { display: block; margin: 0 0 7px; color: var(--muted); font-size: 13px; }
    input, select {
      width: 100%; padding: 11px 12px; border: 1px solid var(--edge);
      border-radius: 10px; outline: none; background: #151d2d; color: var(--text);
      font: inherit;
    }
    input:focus, select:focus { border-color: var(--mint); }
    .actions { display: flex; gap: 10px; margin-top: 18px; }
    button {
      min-height: 44px; padding: 0 18px; border: 0; border-radius: 10px;
      background: var(--mint); color: #172019; font: 700 14px system-ui, sans-serif;
      cursor: pointer;
    }
    button.stop { background: #38455c; color: var(--text); }
    button:disabled { opacity: .42; cursor: not-allowed; }
    .help, .addresses { color: var(--muted); font-size: 13px; }
    .addresses { margin-top: 14px; }
    .addresses code { color: var(--mint); }
    h2 { margin: 0 0 12px; font-size: 15px; }
    .log {
      min-height: 160px; max-height: 260px; overflow: auto; padding: 13px;
      border: 1px solid #303d53; border-radius: 11px; background: #111824;
      color: #c1ccdc; font: 12px/1.6 ui-monospace, monospace;
      white-space: pre-wrap; overflow-wrap: anywhere;
    }
    .monitor {
      margin: 0; padding: 13px; border: 1px solid #303d53;
      border-radius: 11px; background: #111824; color: var(--mint);
      font: 12px/1.6 ui-monospace, monospace; overflow-wrap: anywhere;
    }
    .empty { color: #77869d; }
    @media (max-width: 520px) {
      body { padding: 16px; }
      .card { padding: 17px; }
      .grid { grid-template-columns: 1fr; gap: 12px; }
    }
  </style>
</head>
<body>
  <main>
    <header>
      <div class="logo">🎮</div>
      <div><h1>GAMEPADROID</h1><p>Receptor para tu PC</p></div>
    </header>
    <section class="card">
      <div class="status">
        <span id="dot" class="dot"></span>
        <div><strong id="status">Detenido</strong><small id="detail">Configura y enciende el receptor.</small></div>
      </div>
    </section>
    <section class="card">
      <div class="grid">
        <div>
          <label for="host">Dirección de escucha</label>
          <input id="host" value="0.0.0.0" spellcheck="false">
        </div>
        <div>
          <label for="port">Puerto UDP</label>
          <input id="port" type="number" min="1" max="65535" value="9876">
        </div>
        <div>
          <label for="backend">Mando virtual</label>
          <select id="backend">
            <option value="auto">Automático</option>
            <option value="linux">Linux (uinput)</option>
            <option value="windows">Windows (ViGEmBus)</option>
            <option value="none">Solo diagnóstico, sin mando</option>
          </select>
        </div>
      </div>
      <div class="actions">
        <button id="start" onclick="startReceiver()">Iniciar receptor</button>
        <button id="stop" class="stop" onclick="stopReceiver()" disabled>Detener</button>
      </div>
      <p class="addresses" id="addresses">Para conectar el teléfono, usa la IP local de este PC y el mismo puerto.</p>
      <p class="help">El teléfono y el PC deben estar en la misma red Wi-Fi. Permite el puerto UDP en el firewall si hace falta.</p>
    </section>
    <section class="card">
      <h2>Lectura del mando</h2>
      <pre id="monitor" class="monitor">Esperando conexión del teléfono…</pre>
    </section>
    <section class="card">
      <h2>Actividad</h2>
      <div id="log" class="log"><span class="empty">Los mensajes del receptor aparecerán aquí.</span></div>
    </section>
  </main>
  <script>
    const $ = (id) => document.getElementById(id);
    let lastLogs = [];
    async function request(path, body) {
      const response = await fetch(path, {
        method: body ? 'POST' : 'GET',
        headers: body ? {'Content-Type': 'application/json'} : {},
        body: body ? JSON.stringify(body) : undefined
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || 'Error de comunicación');
      return data;
    }
    function render(data) {
      const names = {
        stopped: 'Detenido', starting: 'Iniciando…', listening: 'Esperando teléfono',
        connected: 'Teléfono conectado', stopping: 'Deteniendo…', error: 'Error'
      };
      $('status').textContent = names[data.status] || data.status;
      $('detail').textContent = data.backend
        ? `Backend: ${data.backend} · UDP ${data.host}:${data.port}`
        : 'Configura y enciende el receptor.';
      $('dot').className = 'dot ' + (
        data.status === 'connected' ? 'connected' :
        ['starting', 'listening', 'stopping'].includes(data.status) ? 'busy' :
        data.status === 'error' ? 'error' : ''
      );
      const active = ['starting', 'listening', 'connected', 'stopping'].includes(data.status);
      $('start').disabled = active;
      $('stop').disabled = !active;
      $('host').disabled = $('port').disabled = $('backend').disabled = active;
      const ips = data.ips.length
        ? data.ips.map((ip) => `<code>${ip}:${data.port}</code>`).join(' &nbsp;·&nbsp; ')
        : 'No pude detectar la IP local automáticamente; consulta la configuración de red de este PC.';
      $('addresses').innerHTML = `En la app del teléfono, conecta a: ${ips}`;
      $('monitor').textContent = data.monitor || 'Esperando conexión del teléfono…';
      if (JSON.stringify(data.logs) !== JSON.stringify(lastLogs)) {
        const log = $('log');
        const wasAtBottom = log.scrollHeight - log.scrollTop - log.clientHeight < 30;
        log.textContent = data.logs.length ? data.logs.join('\n') : 'Los mensajes del receptor aparecerán aquí.';
        if (!data.logs.length) log.classList.add('empty');
        else log.classList.remove('empty');
        if (wasAtBottom) log.scrollTop = log.scrollHeight;
        lastLogs = data.logs;
      }
    }
    async function refresh() {
      try { render(await request('/api/status')); }
      catch (error) { $('detail').textContent = error.message; }
    }
    async function startReceiver() {
      try {
        await request('/api/start', {
          host: $('host').value.trim(),
          port: Number($('port').value),
          backend: $('backend').value
        });
        await refresh();
      } catch (error) { $('detail').textContent = error.message; }
    }
    async function stopReceiver() {
      try { await request('/api/stop', {}); await refresh(); }
      catch (error) { $('detail').textContent = error.message; }
    }
    refresh();
    setInterval(refresh, 700);
  </script>
</body>
</html>
"""


def local_ipv4_addresses() -> list[str]:
    addresses: list[str] = []
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as route_socket:
            route_socket.connect(("192.0.2.1", 9))
            primary = route_socket.getsockname()[0]
        if not ipaddress.ip_address(primary).is_loopback:
            addresses.append(primary)
    except OSError:
        pass

    try:
        for result in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            address = result[4][0]
            if not ipaddress.ip_address(address).is_loopback and address not in addresses:
                addresses.append(address)
    except OSError:
        pass
    return addresses


class ReceiverController:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._thread: threading.Thread | None = None
        self._stop_event: threading.Event | None = None
        self._status = "stopped"
        self._host = "0.0.0.0"
        self._port = DEFAULT_PORT
        self._backend: str | None = None
        self._logs: deque[str] = deque(maxlen=200)
        self._monitor: str | None = None

    def snapshot(self) -> dict[str, Any]:
        with self._lock:
            return {
                "status": self._status,
                "host": self._host,
                "port": self._port,
                "backend": self._backend,
                "logs": list(self._logs),
                "monitor": self._monitor,
                "ips": local_ipv4_addresses(),
            }

    def start(self, host: str, port: int, backend: str) -> bool:
        with self._lock:
            if self._thread is not None and self._thread.is_alive():
                return False
            self._host, self._port, self._backend = host, port, backend
            self._status = "starting"
            self._logs.clear()
            self._monitor = None
            self._stop_event = threading.Event()
            args = argparse.Namespace(
                host=host,
                port=port,
                backend=backend,
                monitor=True,
                timeout=1.0,
                verbose=False,
            )
            self._thread = threading.Thread(
                target=self._run,
                args=(args, self._stop_event),
                name="gamepadroid-receiver",
                daemon=True,
            )
            self._thread.start()
            return True

    def stop(self) -> None:
        with self._lock:
            if self._thread is not None and self._thread.is_alive():
                self._status = "stopping"
                if self._stop_event is not None:
                    self._stop_event.set()

    def _append_log(self, message: str) -> None:
        with self._lock:
            self._logs.append(f"[{time.strftime('%H:%M:%S')}] {message}")

    def _set_status(self, status: str) -> None:
        with self._lock:
            self._status = status

    def _run(self, args: argparse.Namespace, stop_event: threading.Event) -> None:
        try:
            result = run_receiver(
                args,
                stop_event=stop_event,
                on_log=self._append_log,
                on_monitor=self._set_monitor,
                on_status=self._set_status,
            )
        except Exception as exc:
            self._append_log(f"ERROR: {exc}")
            self._set_status("error")
        else:
            if result != 0:
                self._set_status("error")
            else:
                with self._lock:
                    if self._status != "error":
                        self._status = "stopped"

    def _set_monitor(self, message: str) -> None:
        with self._lock:
            self._monitor = message


CONTROLLER = ReceiverController()


class RequestHandler(BaseHTTPRequestHandler):
    server_version = "GamePadroidUI/1.0"

    def log_message(self, format: str, *args: Any) -> None:
        LOGGER.debug(format, *args)

    def _send(self, status: HTTPStatus, body: bytes, content_type: str) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def _send_json(self, status: HTTPStatus, data: dict[str, Any]) -> None:
        body = json.dumps(data).encode("utf-8")
        self._send(status, body, "application/json; charset=utf-8")

    def do_GET(self) -> None:
        if self.path == "/":
            self._send(HTTPStatus.OK, PAGE.encode("utf-8"), "text/html; charset=utf-8")
        elif self.path == "/api/status":
            self._send_json(HTTPStatus.OK, CONTROLLER.snapshot())
        else:
            self._send_json(HTTPStatus.NOT_FOUND, {"error": "Ruta no encontrada."})

    def do_POST(self) -> None:
        origin = self.headers.get("Origin")
        if origin is not None and origin not in (
            f"http://{WEB_HOST}:{WEB_PORT}",
            f"http://localhost:{WEB_PORT}",
        ):
            self._send_json(HTTPStatus.FORBIDDEN, {"error": "Origen no permitido."})
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
            if length < 1 or length > MAX_REQUEST_SIZE:
                raise ValueError("Tamaño de solicitud inválido.")
            payload = json.loads(self.rfile.read(length))
            if not isinstance(payload, dict):
                raise ValueError("Se esperaba un objeto JSON.")
        except (ValueError, json.JSONDecodeError, UnicodeDecodeError) as exc:
            self._send_json(HTTPStatus.BAD_REQUEST, {"error": str(exc)})
            return

        if self.path == "/api/start":
            host = payload.get("host", "0.0.0.0")
            port = payload.get("port", DEFAULT_PORT)
            backend = payload.get("backend", "auto")
            try:
                if not isinstance(host, str):
                    raise ValueError("La dirección de escucha debe ser una IPv4.")
                if host != "0.0.0.0":
                    ipaddress.IPv4Address(host)
                if isinstance(port, bool) or not isinstance(port, int) or not 1 <= port <= 65535:
                    raise ValueError("El puerto debe estar entre 1 y 65535.")
                if not isinstance(backend, str) or backend not in BACKENDS:
                    raise ValueError("Backend no válido.")
            except (ipaddress.AddressValueError, ValueError) as exc:
                self._send_json(HTTPStatus.BAD_REQUEST, {"error": str(exc)})
                return

            if not CONTROLLER.start(host, port, backend):
                self._send_json(HTTPStatus.CONFLICT, {"error": "El receptor ya está activo."})
                return
            self._send_json(HTTPStatus.ACCEPTED, {"ok": True})
        elif self.path == "/api/stop":
            CONTROLLER.stop()
            self._send_json(HTTPStatus.OK, {"ok": True})
        else:
            self._send_json(HTTPStatus.NOT_FOUND, {"error": "Ruta no encontrada."})


def main() -> int:
    server = ThreadingHTTPServer((WEB_HOST, WEB_PORT), RequestHandler)
    server.daemon_threads = True
    url = f"http://{WEB_HOST}:{WEB_PORT}"
    print(f"Interfaz GamePadroid: {url} (Ctrl+C para salir)", flush=True)
    webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nCerrando interfaz...", flush=True)
    finally:
        CONTROLLER.stop()
        server.server_close()
        if CONTROLLER._thread is not None:
            CONTROLLER._thread.join(timeout=2)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
