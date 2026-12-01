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

from backends import BackendError, create_backend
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
) -> int:
    def emit(message: str) -> None:
        if on_log is None:
            log(message)
        else:
            on_log(f"[{time.strftime('%H:%M:%S')}] {message}")

    def set_status(status: str) -> None:
        if on_status is not None:
            on_status(status)

    try:
        backend = create_backend(args.backend)
    except BackendError as exc:
        emit(f"ERROR: {exc}")
        set_status("error")
        return 1

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sock.bind((args.host, args.port))
    except OSError as exc:
        emit(f"ERROR: no se pudo abrir UDP {args.host}:{args.port} ({exc})")
        backend.close()
        set_status("error")
        return 1
    sock.settimeout(0.1)

    emit(f"Backend: {backend.name} | escuchando UDP {args.host}:{args.port} (Ctrl+C para salir)")
    set_status("listening")

    peer = None            # IP del emisor activo (evita que dos móviles se pisen)
    last_seq = None
    last_rx = time.monotonic()
    neutral = True
    last_print = 0.0
    packets = dropped = 0

    try:
        while stop_event is None or not stop_event.is_set():
            try:
                data, addr = sock.recvfrom(64)
            except socket.timeout:
                data = None

            now = time.monotonic()

            if data is not None:
                try:
                    seq, state = unpack(data)
                except ProtocolError as exc:
                    dropped += 1
                    if args.verbose:
                        emit(f"descartado de {addr[0]}: {exc}")
                else:
                    if peer is not None and addr[0] != peer:
                        pass  # otro emisor mientras hay uno activo: se ignora
                    elif last_seq is not None and peer == addr[0] and not seq_is_newer(seq, last_seq):
                        dropped += 1  # duplicado / fuera de orden
                    else:
                        if peer is None:
                            emit(f"Emisor conectado: {addr[0]}")
                            set_status("connected")
                        peer, last_seq, last_rx = addr[0], seq, now
                        backend.update(state)
                        neutral = state.is_neutral()
                        packets += 1
                        if args.monitor and now - last_print >= 1 / MONITOR_HZ:
                            last_print = now
                            line = describe(state)
                            if on_log is None:
                                sys.stdout.write("\r" + line.ljust(100))
                                sys.stdout.flush()
                            elif on_monitor is not None:
                                on_monitor(line)
                            else:
                                on_log(line)

            # Watchdog: si el emisor desaparece, soltar todo (evita botones "pegados")
            if peer is not None and now - last_rx > args.timeout:
                if not neutral:
                    backend.update(GamepadState())
                    neutral = True
                if args.monitor:
                    if on_log is None:
                        sys.stdout.write("\n")
                emit(f"Emisor {peer} sin señal ({packets} paquetes, {dropped} descartados). Mando en neutro.")
                set_status("listening")
                peer, last_seq = None, None
    except KeyboardInterrupt:
        print()
        emit("Saliendo...")
    finally:
        backend.close()
        sock.close()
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
