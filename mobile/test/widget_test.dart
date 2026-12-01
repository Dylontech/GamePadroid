import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/main.dart';

void main() {
  testWidgets('Connection form validates and local controls release', (
    tester,
  ) async {
    await tester.pumpWidget(const GamePadroid());
    await tester.tap(find.text('CONECTAR →'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Escribe una IPv4'), findsOneWidget);
    await tester.tap(find.text('PROBAR'));
    await tester.pumpAndSettle();
    expect(find.text('MODO PRUEBA'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Multitouch keeps held key active until last release', (
    tester,
  ) async {
    final events = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TouchKey(label: 'A', onChange: events.add),
        ),
      ),
    );
    final center = tester.getCenter(find.text('A'));
    final first = await tester.startGesture(center, pointer: 1);
    final second = await tester.startGesture(center, pointer: 2);
    await first.up();
    expect(events, [true]);
    await second.cancel();
    expect(events, [true, false]);
  });
}
