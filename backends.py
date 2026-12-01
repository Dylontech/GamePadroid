"""
backends.py — Mando virtual Xbox 360 por plataforma. Una interfaz, dos backends.

    Linux   -> uinput vía python-evdev (identidad 045e:028e para que Steam/SDL lo traten como Xbox 360)
    Windows -> ViGEmBus vía vgamepad (mando Xbox 360 nativo)
    none    -> no hace nada (útil con --monitor para diagnosticar sin crear mando)

Dependencias:
    Linux:   pip install evdev      (+ acceso a /dev/uinput, ver LinuxUinputBackend)
    Windows: pip install vgamepad   (+ instalar el driver ViGEmBus, pide admin una vez)
"""
from __future__ import annotations

import sys
from abc import ABC, abstractmethod

from protocol import AXIS_MAX, AXIS_MIN, BUTTON_ORDER, Button, GamepadState


class BackendError(RuntimeError):
    """No se pudo crear el mando virtual (falta dependencia, permisos, driver...)."""


class GamepadBackend(ABC):
    name = "base"

    @abstractmethod
    def update(self, state: GamepadState) -> None:
        """Aplica el estado completo del mando al dispositivo virtual."""

    @abstractmethod
    def close(self) -> None:
        """Libera el dispositivo virtual."""


# ---------------------------------------------------------------------------
# Sin dispositivo
# ---------------------------------------------------------------------------
class NullBackend(GamepadBackend):
    name = "none"

    def update(self, state: GamepadState) -> None:
        pass

    def close(self) -> None:
        pass


# ---------------------------------------------------------------------------
# Linux (uinput)
# ---------------------------------------------------------------------------
class LinuxUinputBackend(GamepadBackend):
    """
    Permisos: hace falta escribir en /dev/uinput. Opciones:
      - Regla udev (recomendada), /etc/udev/rules.d/99-uinput.rules:
            KERNEL=="uinput", MODE="0660", GROUP="input", OPTIONS+="static_node=uinput"
        y añadir tu usuario al grupo `input`  (sudo usermod -aG input $USER; reinicia sesión).
      - O ejecutar con sudo (solo para probar).
    Verificación: `evtest` o `jstest-gtk`.
    """

    name = "linux"

    def __init__(self) -> None:
        try:
            from evdev import AbsInfo, UInput
            from evdev import ecodes as e
        except ImportError as exc:
            raise BackendError("Falta python-evdev. Instala con: pip install evdev") from exc

        self._e = e
        # Mapeo botón del protocolo -> código evdev (los D-pad van como hat, aparte)
        self._key_map = {
            Button.A: e.BTN_SOUTH,
            Button.B: e.BTN_EAST,
            Button.X: e.BTN_NORTH,   # en el driver xpad: X = BTN_NORTH (BTN_X)
            Button.Y: e.BTN_WEST,    # en el driver xpad: Y = BTN_WEST (BTN_Y)
            Button.LB: e.BTN_TL,
            Button.RB: e.BTN_TR,
            Button.BACK: e.BTN_SELECT,
            Button.START: e.BTN_START,
            Button.GUIDE: e.BTN_MODE,
            Button.LS: e.BTN_THUMBL,
            Button.RS: e.BTN_THUMBR,
        }
        stick = AbsInfo(value=0, min=AXIS_MIN, max=AXIS_MAX, fuzz=16, flat=128, resolution=0)
        trigger = AbsInfo(value=0, min=0, max=255, fuzz=0, flat=0, resolution=0)
        hat = AbsInfo(value=0, min=-1, max=1, fuzz=0, flat=0, resolution=0)
        capabilities = {
            e.EV_KEY: list(self._key_map.values()),
            e.EV_ABS: [
                (e.ABS_X, stick), (e.ABS_Y, stick),
                (e.ABS_RX, stick), (e.ABS_RY, stick),
                (e.ABS_Z, trigger), (e.ABS_RZ, trigger),
                (e.ABS_HAT0X, hat), (e.ABS_HAT0Y, hat),
            ],
        }
        try:
            self._ui = UInput(
                capabilities,
                name="Microsoft X-Box 360 pad",
                vendor=0x045E,
                product=0x028E,
                version=0x0110,
                bustype=e.BUS_USB,
            )
        except PermissionError as exc:
            raise BackendError(
                "Sin permiso para /dev/uinput. Añade una regla udev y tu usuario al grupo "
                "'input' (ver docstring de LinuxUinputBackend) o prueba con sudo."
            ) from exc
        except OSError as exc:
            raise BackendError(f"No se pudo abrir /dev/uinput ({exc}). ¿Está cargado el módulo uinput? "
                               "(sudo modprobe uinput)") from exc
        self._last = GamepadState()
        self._first = True

    def update(self, state: GamepadState) -> None:
        e, ui, last = self._e, self._ui, self._last
        first = self._first

        # Botones
        for btn, code in self._key_map.items():
            now = bool(state.buttons & btn)
            if first or now != bool(last.buttons & btn):
                ui.write(e.EV_KEY, code, 1 if now else 0)

        # Cruceta -> hat. En Linux el hat Y es -1 = arriba.
        def hat(neg: Button, pos: Button, buttons: int) -> int:
            return (1 if buttons & pos else 0) - (1 if buttons & neg else 0)

        hx, hy = hat(Button.DPAD_LEFT, Button.DPAD_RIGHT, state.buttons), hat(Button.DPAD_UP, Button.DPAD_DOWN, state.buttons)
        lhx, lhy = hat(Button.DPAD_LEFT, Button.DPAD_RIGHT, last.buttons), hat(Button.DPAD_UP, Button.DPAD_DOWN, last.buttons)
        if first or hx != lhx:
            ui.write(e.EV_ABS, e.ABS_HAT0X, hx)
        if first or hy != lhy:
            ui.write(e.EV_ABS, e.ABS_HAT0Y, hy)

        # Ejes. El protocolo usa Y+ = arriba; Linux/xpad usa Y+ = abajo -> se invierte.
        def inv(v: int) -> int:
            return min(AXIS_MAX, -v)

        axes = (
            (e.ABS_X, state.lx, last.lx),
            (e.ABS_Y, inv(state.ly), inv(last.ly)),
            (e.ABS_RX, state.rx, last.rx),
            (e.ABS_RY, inv(state.ry), inv(last.ry)),
            (e.ABS_Z, state.lt, last.lt),
            (e.ABS_RZ, state.rt, last.rt),
        )
        for code, new, old in axes:
            if first or new != old:
                ui.write(e.EV_ABS, code, new)

        ui.syn()
        self._last = GamepadState(**vars(state))
        self._first = False

    def close(self) -> None:
        try:
            self._ui.close()
        except Exception:
            pass


# ---------------------------------------------------------------------------
# Windows (ViGEmBus)
# ---------------------------------------------------------------------------
class WindowsViGEmBackend(GamepadBackend):
    """Requiere el driver ViGEmBus instalado (https://github.com/nefarius/ViGEmBus) y `pip install vgamepad`.
    Verificación: joy.cpl (Configurar controladores de juego USB)."""

    name = "windows"

    def __init__(self) -> None:
        try:
            import vgamepad as vg
        except ImportError as exc:
            raise BackendError("Falta vgamepad. Instala con: pip install vgamepad "
                               "(y el driver ViGEmBus).") from exc
        X = vg.XUSB_BUTTON
        self._button_map = {
            Button.A: X.XUSB_GAMEPAD_A,
            Button.B: X.XUSB_GAMEPAD_B,
            Button.X: X.XUSB_GAMEPAD_X,
            Button.Y: X.XUSB_GAMEPAD_Y,
            Button.LB: X.XUSB_GAMEPAD_LEFT_SHOULDER,
            Button.RB: X.XUSB_GAMEPAD_RIGHT_SHOULDER,
            Button.BACK: X.XUSB_GAMEPAD_BACK,
            Button.START: X.XUSB_GAMEPAD_START,
            Button.GUIDE: X.XUSB_GAMEPAD_GUIDE,
            Button.LS: X.XUSB_GAMEPAD_LEFT_THUMB,
            Button.RS: X.XUSB_GAMEPAD_RIGHT_THUMB,
            Button.DPAD_UP: X.XUSB_GAMEPAD_DPAD_UP,
            Button.DPAD_DOWN: X.XUSB_GAMEPAD_DPAD_DOWN,
            Button.DPAD_LEFT: X.XUSB_GAMEPAD_DPAD_LEFT,
            Button.DPAD_RIGHT: X.XUSB_GAMEPAD_DPAD_RIGHT,
        }
        try:
            self._pad = vg.VX360Gamepad()
        except Exception as exc:  # vgamepad lanza excepciones propias si falta el bus
            raise BackendError(f"No se pudo crear el mando ViGEm ({exc}). ¿Está instalado ViGEmBus?") from exc

    def update(self, state: GamepadState) -> None:
        report = self._pad.report
        mask = 0
        for btn in BUTTON_ORDER:
            if state.buttons & btn:
                mask |= int(self._button_map[btn])
        report.wButtons = mask
        report.bLeftTrigger = state.lt
        report.bRightTrigger = state.rt
        report.sThumbLX = state.lx
        report.sThumbLY = state.ly   # XInput ya usa Y+ = arriba, igual que el protocolo
        report.sThumbRX = state.rx
        report.sThumbRY = state.ry
        self._pad.update()

    def close(self) -> None:
        try:
            self._pad.reset()
            self._pad.update()
        except Exception:
            pass


# ---------------------------------------------------------------------------
# Fábrica
# ---------------------------------------------------------------------------
def create_backend(name: str = "auto") -> GamepadBackend:
    if name == "auto":
        name = "windows" if sys.platform.startswith("win") else "linux"
    if name == "linux":
        return LinuxUinputBackend()
    if name == "windows":
        return WindowsViGEmBackend()
    if name == "none":
        return NullBackend()
    raise BackendError(f"backend desconocido: {name!r} (usa auto, linux, windows o none)")
