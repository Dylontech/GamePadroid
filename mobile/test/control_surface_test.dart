import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/main.dart';
import 'settings_mock.dart';
import 'package:gamepadroid/control_surface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('gamepadroid/layout');
  String? stored;
  setUp(() {
    mockSettings({'introComplete': true});
    stored = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'load') return stored;
          stored = call.arguments as String;
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('PROBAR'));
    await tester.tap(find.text('PROBAR'));
    await tester.pumpAndSettle();
  }

  Rect bounds(WidgetTester tester, String id) => tester
      .widget<Positioned>(
        find.descendant(
          of: find.byType(ControlSurface),
          matching: find.byKey(ValueKey(id)),
        ),
      )
      .letRect;

  testWidgets('Move, resize, save and reload a control', (tester) async {
    await open(tester);
    final original = bounds(tester, 'A');
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EDITAR CONTROLES'));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('A')), const Offset(-65, -25));
    await tester.pumpAndSettle();
    expect(bounds(tester, 'A').left, lessThan(original.left));
    expect(find.text('Tamaño A'), findsOneWidget);
    final slider = find.byType(Slider);
    await tester.tapAt(tester.getTopRight(slider) + const Offset(-12, 15));
    await tester.pumpAndSettle();
    final changed = bounds(tester, 'A');
    expect(changed.width, greaterThan(original.width));
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();
    expect(jsonDecode(stored!)['A'][2], greaterThan(1));
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    final restored = bounds(tester, 'A');
    expect(restored.left, closeTo(changed.left, 0.001));
    expect(restored.top, closeTo(changed.top, 0.001));
    expect(restored.width, closeTo(changed.width, 0.001));
    expect(restored.height, closeTo(changed.height, 0.001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel restores layout and dragging stays within the canvas', (
    tester,
  ) async {
    await open(tester);
    final original = bounds(tester, 'LT');
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EDITAR CONTROLES'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('LT')),
      const Offset(-500, -500),
    );
    await tester.pumpAndSettle();
    expect(bounds(tester, 'LT').topLeft, Offset.zero);
    await tester.drag(find.byKey(const ValueKey('LT')), const Offset(100, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCELAR'));
    await tester.pumpAndSettle();
    expect(bounds(tester, 'LT'), original);
    expect(stored, isNull);
  });

  testWidgets(
    'Controls reach both edges on a wide phone and editing lives in settings',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await open(tester);
      expect(find.text('EDITAR CONTROLES'), findsNothing);
      await tester.tap(find.byTooltip('Ajustes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('EDITAR CONTROLES'));
      await tester.pumpAndSettle();
      final left = find.byKey(const ValueKey('LT'));
      final right = find.byKey(const ValueKey('RT'));
      await tester.drag(left, const Offset(-1500, 30));
      await tester.pumpAndSettle();
      await tester.drag(right, const Offset(1500, 30));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(left).dx, closeTo(0, 1));
      expect(tester.getTopRight(right).dx, closeTo(1200, 1));
      await tester.tap(find.text('GUARDAR'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(left).dx, closeTo(0, 1));
      expect(tester.getTopRight(right).dx, closeTo(1200, 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Full screen reaches top and bottom without moving on save', (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(tester);
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EDITAR CONTROLES'));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('A'));
    final tools = find.byTooltip('Mover herramientas');
    await tester.tap(tools);
    await tester.pumpAndSettle();
    expect(tester.getCenter(tools).dy, greaterThan(180));
    await tester.drag(button, const Offset(-320, -500));
    await tester.pumpAndSettle();
    final top = tester.getRect(button);
    expect(top.top, closeTo(0, 0.1));
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();
    expect(tester.getRect(button), top);
    expect(tester.getRect(find.byTooltip('Ajustes')).overlaps(top), isFalse);
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EDITAR CONTROLES'));
    await tester.pumpAndSettle();
    await tester.tap(tools);
    await tester.pumpAndSettle();
    await tester.drag(button, const Offset(330, 600));
    await tester.pumpAndSettle();
    expect(tester.getBottomRight(button).dy, closeTo(360, 0.1));
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(tester.getBottomRight(button).dy, closeTo(360, 0.1));
  });

  testWidgets('Invalid saved data falls back to defaults', (tester) async {
    stored = '{broken';
    await open(tester);
    expect(bounds(tester, 'A').width, 48);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reset can be saved and editing does not press game controls', (
    tester,
  ) async {
    stored = jsonEncode({
      'A': [500, 100, 1.5],
    });
    await open(tester);
    expect(bounds(tester, 'A').width, 72);
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EDITAR CONTROLES'));
    await tester.pumpAndSettle();
    final key = find.byKey(const ValueKey('A'));
    final gesture = await tester.startGesture(tester.getCenter(key));
    await tester.pump();
    final touchKey = find.descendant(of: key, matching: find.byType(TouchKey));
    final container = tester.widget<Container>(
      find.descendant(of: touchKey, matching: find.byType(Container)).first,
    );
    expect((container.decoration! as BoxDecoration).color, ink);
    await gesture.up();
    await tester.tap(find.byTooltip('Restablecer controles'));
    await tester.pumpAndSettle();
    expect(bounds(tester, 'A').width, 48);
    await tester.tap(find.text('GUARDAR'));
    await tester.pumpAndSettle();
    expect(jsonDecode(stored!)['A'], [720.0, 160.0, 1.0]);
  });
}

extension on Positioned {
  Rect get letRect => Rect.fromLTWH(left!, top!, width!, height!);
}
