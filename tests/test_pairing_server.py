import argparse
import socket
import threading
import unittest
from unittest.mock import patch
from urllib.request import urlopen
from urllib.error import HTTPError
from http.server import ThreadingHTTPServer

import interfaz
import receptor
from multiplayer import Players
from protocol import GamepadState, pack
from test_multiplayer import FakeBackend


class ServerTests(unittest.TestCase):
    def test_udp_four_independent_players_and_full_reply(self):
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(('127.0.0.1', 0))
            port = probe.getsockname()[1]
        ready, stop = threading.Event(), threading.Event()
        devices = []
        def factory(name):
            device = FakeBackend()
            devices.append(device)
            return device
        args = argparse.Namespace(backend='none', host='127.0.0.1', port=port,
                                  timeout=1, monitor=False, verbose=False)
        with patch.object(receptor, 'Players', lambda name, timeout: Players(name, timeout, factory)):
            worker = threading.Thread(target=receptor.run_receiver, args=(args,), kwargs={
                'stop_event': stop, 'on_status': lambda status: ready.set() if status == 'listening' else None,
                'on_log': lambda message: None})
            worker.start()
            clients = []
            try:
                self.assertTrue(ready.wait(2))
                for i in range(5):
                    client = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                    client.settimeout(2)
                    clients.append(client)
                    client.sendto(pack(GamepadState(buttons=1 << i), 1), ('127.0.0.1', port))
                    expected = f'GPAD:{i+1}'.encode() if i < 4 else b'GPAD:FULL'
                    self.assertEqual(client.recv(64), expected)
                self.assertEqual([d.updates[-1].buttons for d in devices], [1, 2, 4, 8])
            finally:
                stop.set()
                worker.join(3)
                for client in clients:
                    client.close()
            self.assertFalse(worker.is_alive())
            self.assertTrue(all(d.closed for d in devices))

    def test_receiver_survives_windows_connection_reset(self):
        resets = []

        class ResettingSocket(socket.socket):
            def recvfrom(self, *args):
                if not resets:
                    resets.append(True)
                    raise ConnectionResetError(10054, 'reset')
                return super().recvfrom(*args)

        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(('127.0.0.1', 0))
            port = probe.getsockname()[1]
        ready, stop = threading.Event(), threading.Event()
        args = argparse.Namespace(backend='none', host='127.0.0.1', port=port,
                                  timeout=1, monitor=False, verbose=False)
        client = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        client.settimeout(2)
        with patch.object(receptor.socket, 'socket', ResettingSocket):
            worker = threading.Thread(target=receptor.run_receiver, args=(args,), kwargs={
                'stop_event': stop, 'on_status': lambda status: ready.set() if status == 'listening' else None,
                'on_log': lambda message: None}, daemon=True)
            worker.start()
            try:
                self.assertTrue(ready.wait(2))
                client.sendto(b'x' * 5000, ('127.0.0.1', port))
                client.sendto(pack(GamepadState(), 1), ('127.0.0.1', port))
                self.assertEqual(client.recv(64), b'GPAD:1')
                self.assertTrue(resets)
            finally:
                stop.set()
                worker.join(3)
                client.close()

    def test_qr_matches_selected_local_ip_and_active_port(self):
        snapshot = dict(ips=['192.168.1.50'], host='0.0.0.0', port=9988, status='listening')
        server = ThreadingHTTPServer(('127.0.0.1', 0), interfaz.RequestHandler)
        thread = threading.Thread(target=server.serve_forever)
        thread.start()
        try:
            with patch.object(interfaz.CONTROLLER, 'snapshot', return_value=snapshot), \
                 patch.object(interfaz.qrcode, 'make', wraps=interfaz.qrcode.make) as make:
                base = f'http://127.0.0.1:{server.server_port}'
                with urlopen(base + '/api/qr?host=192.168.1.50') as response:
                    self.assertIn(b'<svg', response.read())
                self.assertEqual(make.call_args.args[0], 'gamepadroid://connect?version=1&host=192.168.1.50&port=9988')
                with self.assertRaises(HTTPError) as error:
                    urlopen(base + '/api/qr?host=8.8.8.8')
                error.exception.close()
                snapshot['status'] = 'stopped'
                with self.assertRaises(HTTPError) as error:
                    urlopen(base + '/api/qr?host=192.168.1.50')
                error.exception.close()
        finally:
            server.shutdown()
            server.server_close()
            thread.join(2)


if __name__ == '__main__':
    unittest.main()
