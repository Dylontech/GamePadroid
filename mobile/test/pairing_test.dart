import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/pairing.dart';
import 'package:gamepadroid/gamepad.dart';

void main() {
  test('QR extracts endpoint and rejects unrelated or invalid addresses', () {
    final address = PairingAddress.parse(
      'gamepadroid://connect?version=1&host=192.168.1.50&port=9876',
    );
    expect(address.host, '192.168.1.50');
    expect(address.port, 9876);
    for (final value in [
      'https://example.com',
      'gamepadroid://connect?version=2&host=192.168.1.50&port=9876',
      'gamepadroid://connect?version=1&host=127.0.0.1&port=9876',
      'gamepadroid://connect?version=1&host=0.0.0.0&port=9876',
      'gamepadroid://connect?version=1&host=192.168.1.50&port=99999',
    ]) {
      expect(() => PairingAddress.parse(value), throwsFormatException);
    }
  });

  test(
    'Sender waits for PC acknowledgement and exposes assigned player',
    () async {
      final server = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final sender = PadSender();
      addTearDown(() {
        sender.stop();
        server.close();
      });
      server.listen((event) {
        final packet = server.receive();
        if (packet != null) {
          server.send(utf8.encode('GPAD:2'), packet.address, packet.port);
        }
      });
      await sender.start('127.0.0.1', server.port);
      expect(sender.player, 2);
      expect(sender.active, isTrue);
      sender.stop();
      expect(sender.player, isNull);
    },
  );

  test('Full PC rejects connection without leaving sender running', () async {
    final server = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final sender = PadSender();
    addTearDown(() {
      sender.stop();
      server.close();
    });
    server.listen((event) {
      final packet = server.receive();
      if (packet != null) {
        server.send(utf8.encode('GPAD:FULL'), packet.address, packet.port);
      }
    });
    await expectLater(
      sender.start('127.0.0.1', server.port),
      throwsFormatException,
    );
    expect(sender.active, isFalse);
  });
}
