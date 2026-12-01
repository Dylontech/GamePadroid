"""Shared receiver lifecycle for the desktop and optional web interfaces."""
from __future__ import annotations
import argparse
import ipaddress
import socket
import threading
import time
from collections import deque
from typing import Any
from protocol import DEFAULT_PORT
from receptor import run_receiver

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
        self._players: list = []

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
                "players": self._players,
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
                on_players=self._set_players,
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

    def _set_players(self, players: list) -> None:
        with self._lock:
            self._players = players

