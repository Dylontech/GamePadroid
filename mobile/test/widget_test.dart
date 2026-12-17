import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gamepadroid/controller_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/main.dart';
import 'settings_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => mockSettings({'introComplete': true}));
  testWidgets('Appearance selection persists and restores PlayStation labels', (
    tester,
  ) async {
    const channel = MethodChannel('gamepadroid/appearance');
    final app = testApp();
    String? stored;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'save') stored = call.arguments as String;
      return call.method == 'load' ? stored : null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<ControllerStyle>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PlayStation').last);
    await tester.pumpAndSettle();
    expect(stored, 'play');
    expect(find.text('△'), findsOneWidget);
    expect(find.text('L2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.text('△'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final style in ControllerStyle.values) {
    testWidgets('Button releases in ${style.title} appearance', (tester) async {
      final events = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: TouchKey(
              label: 'A',
              appearance: style,
              onChange: events.add,
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(TouchKey)),
      );
      await gesture.cancel();
      expect(events, [true, false]);
    });
  }

  testWidgets('Connection form validates and local controls release', (
    tester,
  ) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('CONECTAR →'));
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
