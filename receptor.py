#!/usr/bin/env python3
"""
receptor.py — Receptor UDP del mando virtual (Windows y Linux) + emisor de prueba.

Uso:
    python receptor.py                       # escucha en 0.0.0.0:9876 con el backend de tu sistema
    python receptor.py --monitor             # además muestra botones/ejes recibidos en consola
    python receptor.py --backend none --monitor   # solo diagnóstico, sin crear mando virtual
    python receptor.py send-test             # emisor de prueba -> 127.0.0.1:9876 (en otra terminal)
    python receptor.py send-test --host 192.168.1.50 --duration 10

Fase 1a (Linux): terminal 1 `python receptor.py --monitor`, terminal 2 `python receptor.py send-test`,
y comprueba con `evtest` o `jstest-gtk` que aparece "Microsoft X-Box 360 pad".
"""
from __future__ import annotations

import argparse
import math
import socket
import sys
import threading
import time
from collections.abc import Callable

from backends import BackendError
from multiplayer import Players
from protocol import (
    BUTTON_ORDER, DEFAULT_PORT, AXIS_MAX, GamepadState, ProtocolError,
    describe, pack, seq_is_newer, unpack,
)

MONITOR_HZ = 20


def log(msg: str) -> None:
    print(f"[{time.strftime('%H:%M:%S')}] {msg}", flush=True)


# ---------------------------------------------------------------------------
# Receptor
# ---------------------------------------------------------------------------
def run_receiver(
    args: argparse.Namespace,
    *,
    stop_event: threading.Event | None = None,
    on_log: Callable[[str], None] | None = None,
    on_monitor: Callable[[str], None] | None = None,
    on_status: Callable[[str], None] | None = None,
    on_players: Callable[[list], None] | None = None,
) -> int:
    def emit(message: str) -> None:
        if on_log is None:
            log(message)
        else:
            on_log(f"[{time.strftime('%H:%M:%S')}] {message}")

    def set_status(status: str) -> None:
        if on_status is not None:
            on_status(status)

    players = Players(args.backend, args.timeout)
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sock.bind((args.host, args.port))
    except OSError as exc:
        sock.close()
        emit(f"ERROR: no se pudo abrir UDP {args.host}:{args.port} ({exc})")
        set_status("error")
        return 1
    sock.settimeout(0.1)
    emit(f"Escuchando UDP {args.host}:{args.port} | hasta 4 mandos independientes")
    set_status("listening")
    last_report = 0.0
    previous_status = "listening"
    rejected_until = {}
    try:
        while stop_event is None or not stop_event.is_set():
            now = time.monotonic()
            players.expire(now)
            try:
                # Windows raises an error when a datagram exceeds the buffer.
                data, address = sock.recvfrom(65535)
            except (socket.timeout, ConnectionResetError):
                # Windows reports replies to a phone that already closed its
                # port as a reset on the next read; the socket stays usable.
                data = None
            if data is not None:
                try:
                    sequence, state = unpack(data)
                except ProtocolError:
                    continue
                if now >= rejected_until.get(address, 0):
                    try:
                        is_new = address not in players.players
                        slot = players.update(address, sequence, state, now)
                        reply = f"GPAD:{slot}" if slot else "GPAD:FULL"
                        if is_new and slot:
                            emit(f"Mando {slot} conectado: {address[0]}:{address[1]}")
                    except (BackendError, OSError) as exc:
                        emit(f"ERROR creando/actualizando mando: {exc}")
                        reply = "GPAD:ERROR"
                    if reply in ("GPAD:FULL", "GPAD:ERROR"):
                        rejected_until[address] = now + 2
                    try:
                        sock.sendto(reply.encode("ascii"), address)
                    except OSError:
                        pass
            snapshot = players.snapshot()
            status = "connected" if any(p["connected"] for p in snapshot) else "listening"
            if status != previous_status:
                set_status(status)
                previous_status = status
            if now - last_report >= 1 / MONITOR_HZ:
                last_report = now
                rejected_until = {a: t for a, t in rejected_until.items() if t > now}
                if on_players:
                    on_players(snapshot)
                if args.monitor:
                    line = "\n".join(f"Mando {p['slot']}: {p['monitor']}" for p in snapshot)
                    if on_monitor:
                        on_monitor(line)
                    elif line and on_log is None:
                        print(line)
    except KeyboardInterrupt:
        emit("Saliendo...")
    finally:
        try:
            players.close()
        finally:
            sock.close()
            if on_players:
                on_players([])
            set_status("stopped")
    return 0


# ---------------------------------------------------------------------------
# Emisor de prueba
# ---------------------------------------------------------------------------
def run_sender(args: argparse.Namespace) -> int:
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    target = (args.host, args.port)
    log(f"Emisor de prueba -> {args.host}:{args.port} (Ctrl+C para parar)")
    seq = 0
    t0 = time.monotonic()
    try:
        while True:
            t = time.monotonic() - t0
            if args.duration and t > args.duration:
                break
            angle = t * math.pi  # una vuelta cada 2 s
            state = GamepadState(
                buttons=int(BUTTON_ORDER[int(t) % len(BUTTON_ORDER)]),  # un botón distinto por segundo
                lt=int((math.sin(t * 2) + 1) / 2 * 255),
                rt=int((math.cos(t * 2) + 1) / 2 * 255),
                lx=int(math.cos(angle) * AXIS_MAX),
                ly=int(math.sin(angle) * AXIS_MAX),
                rx=int(math.cos(-angle) * AXIS_MAX),
                ry=int(math.sin(-angle) * AXIS_MAX),
            )
            sock.sendto(pack(state, seq), target)
            seq = (seq + 1) & 0xFFFF
            time.sleep(1 / 60)
    except KeyboardInterrupt:
        pass
    finally:
        sock.sendto(pack(GamepadState(), seq), target)  # dejar el mando en neutro
        sock.close()
    log("Fin del envío.")
    return 0


# ---------------------------------------------------------------------------
def main() -> int:
    parser = argparse.ArgumentParser(description="Receptor de mando virtual Xbox 360 por UDP")
    sub = parser.add_subparsers(dest="cmd")

    def common(p: argparse.ArgumentParser, host_default: str) -> None:
        p.add_argument("--host", default=host_default)
        p.add_argument("--port", type=int, default=DEFAULT_PORT)

    common(parser, "0.0.0.0")
    parser.add_argument("--backend", default="auto", choices=["auto", "linux", "windows", "none"])
    parser.add_argument("--monitor", action="store_true", help="mostrar botones/ejes recibidos")
    parser.add_argument("--timeout", type=float, default=1.0, help="segundos sin paquetes antes de soltar todo")
    parser.add_argument("--verbose", action="store_true", help="mostrar paquetes descartados")

    send = sub.add_parser("send-test", help="emisor de prueba")
    common(send, "127.0.0.1")
    send.add_argument("--duration", type=float, default=0, help="segundos (0 = hasta Ctrl+C)")

    args = parser.parse_args()
    return run_sender(args) if args.cmd == "send-test" else run_receiver(args)


if __name__ == "__main__":
    sys.exit(main())
