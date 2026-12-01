"""
protocol.py — Protocolo UDP compartido entre la app Flutter (emisor) y el receptor del PC.

Mando emulado: Xbox 360 (XInput). Paquete de 16 bytes, little-endian:

    offset  tamaño  campo
    0       u8      magic   (0x58, 'X')  -> descarta tráfico ajeno
    1       u8      version (actual: 1)  -> compatibilidad app <-> receptor
    2       u16     seq                  -> número de secuencia (con wrap)
    4       u16     buttons              -> máscara de bits (ver Button)
    6       u8      lt                   -> gatillo izquierdo 0..255
    7       u8      rt                   -> gatillo derecho 0..255
    8       i16     lx                   -> stick izquierdo X (-32768..32767, + = derecha)
    10      i16     ly                   -> stick izquierdo Y (+ = ARRIBA, convención XInput)
    12      i16     rx                   -> stick derecho X
    14      i16     ry                   -> stick derecho Y (+ = ARRIBA)

Convención de ejes: el protocolo usa SIEMPRE la de XInput (Y positivo = arriba).
Cada backend se encarga de adaptarla a su sistema (Linux invierte Y).
"""
from __future__ import annotations

import struct
from dataclasses import dataclass
from enum import IntFlag

MAGIC = 0x58
VERSION = 1
DEFAULT_PORT = 9876

_FMT = "<BBHHBBhhhh"
PACKET_SIZE = struct.calcsize(_FMT)  # 16

AXIS_MIN, AXIS_MAX = -32768, 32767


class Button(IntFlag):
    A = 1 << 0
    B = 1 << 1
    X = 1 << 2
    Y = 1 << 3
    LB = 1 << 4
    RB = 1 << 5
    BACK = 1 << 6
    START = 1 << 7
    GUIDE = 1 << 8
    LS = 1 << 9    # clic stick izquierdo
    RS = 1 << 10   # clic stick derecho
    DPAD_UP = 1 << 11
    DPAD_DOWN = 1 << 12
    DPAD_LEFT = 1 << 13
    DPAD_RIGHT = 1 << 14


# Orden fijo para iterar (monitor, emisor de prueba, backends)
BUTTON_ORDER = [
    Button.A, Button.B, Button.X, Button.Y, Button.LB, Button.RB,
    Button.BACK, Button.START, Button.GUIDE, Button.LS, Button.RS,
    Button.DPAD_UP, Button.DPAD_DOWN, Button.DPAD_LEFT, Button.DPAD_RIGHT,
]
_VALID_MASK = sum(int(b) for b in BUTTON_ORDER)


class ProtocolError(ValueError):
    """Paquete inválido o de versión incompatible."""


def _clamp(value: int, lo: int, hi: int) -> int:
    return max(lo, min(hi, int(value)))


@dataclass
class GamepadState:
    buttons: int = 0
    lt: int = 0
    rt: int = 0
    lx: int = 0
    ly: int = 0
    rx: int = 0
    ry: int = 0

    def is_neutral(self) -> bool:
        return self == GamepadState()


def pack(state: GamepadState, seq: int) -> bytes:
    """Serializa un estado (los valores fuera de rango se recortan)."""
    return struct.pack(
        _FMT,
        MAGIC,
        VERSION,
        seq & 0xFFFF,
        int(state.buttons) & _VALID_MASK,
        _clamp(state.lt, 0, 255),
        _clamp(state.rt, 0, 255),
        _clamp(state.lx, AXIS_MIN, AXIS_MAX),
        _clamp(state.ly, AXIS_MIN, AXIS_MAX),
        _clamp(state.rx, AXIS_MIN, AXIS_MAX),
        _clamp(state.ry, AXIS_MIN, AXIS_MAX),
    )


def unpack(data: bytes) -> tuple[int, GamepadState]:
    """Devuelve (seq, estado). Lanza ProtocolError si el paquete no es válido."""
    if len(data) != PACKET_SIZE:
        raise ProtocolError(f"tamaño inesperado: {len(data)} bytes (se esperaban {PACKET_SIZE})")
    magic, version, seq, buttons, lt, rt, lx, ly, rx, ry = struct.unpack(_FMT, data)
    if magic != MAGIC:
        raise ProtocolError("magic incorrecto")
    if version != VERSION:
        raise ProtocolError(f"versión de protocolo {version} no soportada (actual: {VERSION})")
    return seq, GamepadState(buttons & _VALID_MASK, lt, rt, lx, ly, rx, ry)


def seq_is_newer(new: int, last: int) -> bool:
    """True si `new` es posterior a `last` (aritmética circular de 16 bits).
    Sirve para descartar paquetes UDP duplicados o llegados fuera de orden."""
    diff = (new - last) & 0xFFFF
    return 0 < diff < 0x8000


def describe(state: GamepadState) -> str:
    """Texto legible del estado, para el modo monitor."""
    pressed = [b.name for b in BUTTON_ORDER if state.buttons & b]
    return (
        f"LS({state.lx:6d},{state.ly:6d}) RS({state.rx:6d},{state.ry:6d}) "
        f"LT={state.lt:3d} RT={state.rt:3d} "
        f"[{' '.join(pressed) if pressed else '-'}]"
    )
