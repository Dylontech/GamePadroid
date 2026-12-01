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
from urllib.parse import urlparse, parse_qs
from io import BytesIO
import qrcode
import qrcode.image.svg
from collections import deque
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

from protocol import DEFAULT_PORT
from controller import ReceiverController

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
      <h2>Conectar teléfonos por QR</h2>
      <p class="help">Inicia el receptor y escanea este código en cada teléfono. Hasta 4 mandos independientes en la misma red Wi-Fi.</p>
      <label for="qr-host">Dirección del PC (elige la de tu Wi-Fi o Ethernet)</label>
      <select id="qr-host" onchange="updateQR()"></select>
      <p id="qr-help" class="help">Inicia el receptor en 0.0.0.0 para conectar teléfonos.</p>
      <img id="qr" alt="QR para conectar a GamePadroid" width="240" height="240" hidden style="background:white;max-width:100%;image-rendering:pixelated">
      <h2>Mandos conectados</h2>
      <div id="players" class="help">Ninguno conectado.</div>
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
    let receiverStatus = null;
    let qrKey = '';
    function updateQR() {
      const data = receiverStatus;
      const host = $('qr-host').value;
      const ready = data && ['listening', 'connected'].includes(data.status) && host;
      $('qr').hidden = !ready;
      $('qr-help').textContent = ready
        ? 'En Android pulsa ESCANEAR QR. Cada teléfono recibirá su número de mando.'
        : 'Inicia el receptor en 0.0.0.0 para conectar teléfonos.';
      const key = ready ? `${host}:${data.port}` : '';
      if (key !== qrKey) {
        qrKey = key;
        if (ready) $('qr').src = `/api/qr?host=${encodeURIComponent(host)}`;
      }
    }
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
      receiverStatus = data;
      const hosts = (data.host === '0.0.0.0' ? data.ips : [data.host])
        .filter(ip => ip !== '0.0.0.0' && !ip.startsWith('127.'));
      const select = $('qr-host');
      if (JSON.stringify([...select.options].map(o => o.value)) !== JSON.stringify(hosts)) {
        const old = select.value;
        select.replaceChildren(...hosts.map(ip => new Option(ip, ip)));
        if (hosts.includes(old)) select.value = old;
      }
      updateQR();
      $('players').textContent = data.players.length ? data.players.map(p =>
        `Mando ${p.slot} · ${p.ip} · ${p.connected ? 'Conectado' : 'Sin señal (en neutro)'}`
      ).join(' | ') : 'Ninguno conectado.';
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
        if urlparse(self.path).path == "/api/qr":
            status = CONTROLLER.snapshot()
            host = parse_qs(urlparse(self.path).query).get("host", [""])[0]
            allowed = status["ips"] if status["host"] == "0.0.0.0" else [status["host"]]
            if host not in allowed or status["status"] not in ("listening", "connected"):
                self._send_json(HTTPStatus.BAD_REQUEST, {"error": "Inicia el receptor y selecciona una IP local."})
                return
            address = ipaddress.ip_address(host)
            if address.is_loopback or address.is_unspecified:
                self._send_json(HTTPStatus.BAD_REQUEST, {"error": "Usa una IP accesible desde el teléfono."})
                return
            payload = f"gamepadroid://connect?version=1&host={host}&port={status['port']}"
            qr = qrcode.make(payload, image_factory=qrcode.image.svg.SvgPathImage, border=4)
            output = BytesIO()
            qr.save(output)
            self._send(HTTPStatus.OK, output.getvalue(), "image/svg+xml")
        elif self.path == "/":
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
    global WEB_PORT
    parser = argparse.ArgumentParser(description="Interfaz local de GamePadroid")
    parser.add_argument("--web-port", type=int, default=WEB_PORT)
    WEB_PORT = parser.parse_args().web_port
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
