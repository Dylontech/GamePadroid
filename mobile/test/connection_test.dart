import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/gamepad.dart';
import 'settings_mock.dart';

class FakeSender extends PadSender {
  final starts = <String>[];
  Completer<void>? pending;
  bool connected = false;

  @override
  bool get active => connected;

  @override
  Future<void> start(String host, int port) async {
    starts.add('$host:$port');
    connected = true;
    await pending?.future;
    player = 1;
  }

  @override
  void send() {}

  @override
  void stop() {
    connected = false;
    player = null;
  }
}

void main() {
  void background(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void foreground(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('Last address is remembered and connection resumes', (
    tester,
  ) async {
    final settings = <String, Object>{'introComplete': true};
    mockSettings(settings);
    final sender = FakeSender();
    await tester.pumpWidget(testApp(sender: sender));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '192.168.1.50');
    await tapText(tester, 'CONECTAR →');
    expect(settings['lastAddress'], '192.168.1.50:9876');
    expect(find.text('MANDO 1'), findsOneWidget);

    background(tester);
    expect(sender.active, isFalse);
    foreground(tester);
    await tester.pumpAndSettle();
    expect(sender.starts.length, 2);
    expect(find.text('MANDO 1'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final next = FakeSender();
    await tester.pumpWidget(testApp(sender: next));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '192.168.1.50',
    );
    expect(next.starts, isEmpty);
    background(tester);
    foreground(tester);
    await tester.pumpAndSettle();
    expect(next.starts, isEmpty);
  });

  testWidgets('An interrupted attempt cannot report over the new one', (
    tester,
  ) async {
    mockSettings({'introComplete': true, 'lastAddress': '10.0.0.2:9000'});
    final sender = FakeSender();
    await tester.pumpWidget(testApp(sender: sender));
    await tester.pumpAndSettle();
    final first = sender.pending = Completer<void>();
    await tapText(tester, 'CONECTAR →');
    background(tester);
    sender.pending = null;
    foreground(tester);
    await tester.pumpAndSettle();
    first.completeError(const FormatException('viejo'));
    await tester.pumpAndSettle();
    expect(sender.starts, ['10.0.0.2:9000', '10.0.0.2:9000']);
    expect(find.text('viejo'), findsNothing);
    expect(find.text('MANDO 1'), findsOneWidget);
  });

  testWidgets('A failed reconnection shows the error in settings', (
    tester,
  ) async {
    mockSettings({'introComplete': true, 'lastAddress': '10.0.0.2:9000'});
    final sender = FakeSender();
    await tester.pumpWidget(testApp(sender: sender));
    await tester.pumpAndSettle();
    await tapText(tester, 'CONECTAR →');
    background(tester);
    final retry = sender.pending = Completer<void>();
    foreground(tester);
    await tester.pump();
    expect(find.text('CONECTANDO…'), findsOneWidget);
    retry.completeError(const FormatException('El PC no responde.'));
    await tester.pumpAndSettle();
    expect(find.text('AJUSTES'), findsOneWidget);
    expect(find.text('El PC no responde.'), findsOneWidget);
  });
}
