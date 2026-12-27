import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/gamepad.dart';

void main() {
  test('Matches Python protocol golden bytes and wraps sequence', () {
    final state = PadState()
      ..buttons = 0x4011
      ..lt = 17
      ..rt = 255
      ..lx = -32768
      ..ly = 32767
      ..rx = -1234
      ..ry = 5678;
    expect(state.encode(65537), [
      88,
      1,
      1,
      0,
      17,
      64,
      17,
      255,
      0,
      128,
      255,
      127,
      46,
      251,
      46,
      22,
    ]);
  });
  test('UDP sends state and neutral on stop', () async {
    final receiver = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final packets = <List<int>>[];
    final ports = <int>[];
    receiver.listen((event) {
      if (event == RawSocketEvent.read) {
        Datagram? packet;
        while ((packet = receiver.receive()) != null) {
          packets.add(packet!.data);
          ports.add(packet.port);
          receiver.send(utf8.encode('GPAD:1'), packet.address, packet.port);
        }
      }
    });
    final sender = PadSender();
    try {
      await sender.start('127.0.0.1', receiver.port);
      sender.state.buttons = 1;
      sender.send();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final firstPort = ports.last;
      sender.stop();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(packets.any((p) => p[4] == 1), isTrue);
      expect(packets.last.sublist(4), List.filled(12, 0));
      expect(sender.active, isFalse);
      await sender.start('127.0.0.1', receiver.port);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(ports.last, firstPort);
      sender.stop();
      final cancelled = expectLater(
        sender.start('127.0.0.1', receiver.port),
        throwsStateError,
      );
      sender.stop();
      await cancelled;
      expect(sender.active, isFalse);
    } finally {
      sender.stop();
      receiver.close();
    }
  });
}
