import unittest
from multiplayer import Players
from protocol import GamepadState


class FakeBackend:
    def __init__(self):
        self.updates = []
        self.closed = False

    def update(self, state):
        self.updates.append(state)

    def close(self):
        self.closed = True


class MultiplayerTests(unittest.TestCase):
    def setUp(self):
        self.devices = []
        def factory(name):
            device = FakeBackend()
            self.devices.append(device)
            return device
        self.pool = Players('none', factory=factory)

    def test_separate_devices_even_for_same_ip(self):
        for i in range(4):
            self.assertEqual(self.pool.update(('127.0.0.1', 5000+i), 1, GamepadState(buttons=1 << i), 0), i+1)
        self.assertIsNone(self.pool.update(('127.0.0.1', 6000), 1, GamepadState(), 0))
        self.assertEqual([d.updates[-1].buttons for d in self.devices], [1, 2, 4, 8])

    def test_duplicate_ordering_is_independent_and_wraps(self):
        a, b = ('ip', 1), ('ip', 2)
        self.pool.update(a, 65535, GamepadState(buttons=1), 0)
        self.pool.update(b, 1, GamepadState(buttons=2), 0)
        self.pool.update(a, 0, GamepadState(buttons=4), .1)
        self.pool.update(a, 65535, GamepadState(buttons=8), .2)
        self.assertEqual(self.devices[0].updates[-1].buttons, 4)
        self.assertEqual(self.devices[1].updates[-1].buttons, 2)

    def test_timeout_neutral_reconnect_and_reclaim(self):
        a, b = ('ip', 1), ('ip', 2)
        self.pool.update(a, 12, GamepadState(buttons=1), 0)
        self.pool.update(b, 1, GamepadState(buttons=2), 1)
        self.pool.expire(1.5)
        self.assertTrue(self.devices[0].updates[-1].is_neutral())
        self.assertEqual(self.devices[1].updates[-1].buttons, 2)
        self.assertEqual(self.pool.update(a, 0, GamepadState(buttons=8), 2), 1)
        self.pool.expire(13)
        self.assertTrue(all(d.closed for d in self.devices))
        self.assertEqual(self.pool.update(('new', 1), 1, GamepadState(), 14), 1)

    def test_restarted_phone_recovers_its_slot_from_a_new_port(self):
        self.pool.update(('phone', 1), 500, GamepadState(), 0)
        self.pool.update(('other', 1), 1, GamepadState(), 1.4)
        self.pool.expire(1.5)
        self.assertEqual(self.pool.update(('phone', 2), 0, GamepadState(buttons=1), 2), 1)
        self.assertEqual(len(self.devices), 2)
        self.assertEqual(self.devices[0].updates[-1].buttons, 1)
        self.assertEqual(len(self.pool.snapshot()), 2)

    def test_close_releases_every_controller(self):
        for i in range(4):
            self.pool.update(('ip', i), 1, GamepadState(buttons=1), 0)
        self.pool.close()
        self.assertEqual(self.pool.snapshot(), [])
        self.assertTrue(all(d.closed and d.updates[-1].is_neutral() for d in self.devices))


if __name__ == '__main__':
    unittest.main()
