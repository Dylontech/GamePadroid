"""Independent virtual controllers, keyed by the sender's UDP endpoint."""
from dataclasses import dataclass
from backends import create_backend
from protocol import GamepadState, describe, seq_is_newer

MAX_PLAYERS = 4


@dataclass
class Player:
    slot: int
    backend: object
    last_rx: float
    sequence: int | None = None
    state: GamepadState | None = None
    connected: bool = True


class Players:
    def __init__(self, backend, timeout=1.0, factory=create_backend):
        self.backend = backend
        self.timeout = timeout
        self.factory = factory
        self.players = {}

    def update(self, address, sequence, state, now):
        player = self.players.get(address)
        if player is None:
            # A phone that restarted uses a new port: give it back its slot.
            previous = next((a for a, p in self.players.items()
                             if a[0] == address[0] and not p.connected), None)
            if previous is not None:
                player = self.players[address] = self.players.pop(previous)
        if player is None:
            used = {p.slot for p in self.players.values()}
            slot = next((n for n in range(1, MAX_PLAYERS + 1) if n not in used), None)
            if slot is None:
                return None
            player = Player(slot, self.factory(self.backend), now)
            self.players[address] = player
        if player.sequence is not None and not seq_is_newer(sequence, player.sequence):
            return player.slot
        player.backend.update(state)
        player.sequence, player.last_rx = sequence, now
        player.state, player.connected = state, True
        return player.slot

    def expire(self, now):
        for address, player in list(self.players.items()):
            elapsed = now - player.last_rx
            if elapsed > self.timeout and player.connected:
                player.backend.update(GamepadState())
                player.state, player.sequence = GamepadState(), None
                player.connected = False
            # Keep the same device briefly through temporary Wi-Fi interruptions.
            if elapsed > max(10.0, self.timeout):
                player.backend.close()
                del self.players[address]

    def snapshot(self):
        return [dict(slot=p.slot, ip=address[0], connected=p.connected,
                     monitor=describe(p.state or GamepadState()))
                for address, p in sorted(self.players.items(), key=lambda entry: entry[1].slot)]

    def close(self):
        for player in self.players.values():
            try:
                player.backend.update(GamepadState())
            finally:
                player.backend.close()
        self.players.clear()
