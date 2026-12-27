import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/main.dart';
import 'settings_mock.dart';
import 'package:gamepadroid/control_surface.dart';
import 'package:gamepadroid/controller_style.dart';
import 'package:gamepadroid/direction_pad.dart';
import 'package:gamepadroid/gamepad.dart';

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

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> toggle(WidgetTester tester, String option) async {
    await tester.ensureVisible(find.text(option));
    await tester.pumpAndSettle();
    await tap(tester, find.text(option));
  }

  Future<void> edit(WidgetTester tester) async {
    await tap(tester, find.byTooltip('Ajustes'));
    await tap(tester, find.text('EDITAR CONTROLES'));
  }

  testWidgets(
    'Original view loads valid controls despite invalid preferences',
    (tester) async {
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      mockSettings({'introComplete': true, 'originalView': true});
      stored = jsonEncode({
        'usePad': true,
        'leftSensitivity': -1,
        'rightSensitivity': 'invalid',
        'shapes': {'A': 'invalid', 'LT': 'round'},
        'hidden': ['X', 'unknown'],
      });
      await open(tester);
      expect(find.byType(DirectionPad), findsOneWidget);
      expect(find.byKey(const ValueKey('X')), findsNothing);
      expect(
        tester
            .widgetList<AnalogStick>(find.byType(AnalogStick))
            .map((s) => s.sensitivity),
        [0.5, 1],
      );
      await edit(tester);
      await tap(tester, find.byTooltip('Forma del botón'));
      await tap(tester, find.text('Rectangular'));
      await tap(tester, find.text('Sticks y cruceta'));
      await toggle(tester, 'Usar cruceta en lugar de flechas');
      await tap(tester, find.text('CANCELAR').last);
      await tap(tester, find.text('GUARDAR'));
      expect(find.byType(DirectionPad), findsOneWidget);
      expect(jsonDecode(stored!)['shapes'], {'LT': 'square'});
    },
  );

  testWidgets('Independent stick settings and swappable D-pad persist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(740, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    stored = jsonEncode({
      '↑': [250, 70, 0.8],
    });
    await open(tester);
    final arrow = bounds(tester, '↑');
    await edit(tester);
    await tap(tester, find.byKey(const ValueKey('↑')));
    await tap(tester, find.text('Sticks y cruceta'));
    await tester.drag(
      find.byKey(const ValueKey('Sensibilidad Izquierdo')),
      const Offset(300, 0),
    );
    await tester.drag(
      find.byKey(const ValueKey('Sensibilidad Derecho')),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('200%'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    await toggle(tester, 'Usar cruceta en lugar de flechas');
    await tap(tester, find.text('LISTO'));
    expect(find.text('Tamaño Cruceta'), findsOneWidget);
    expect(find.byKey(const ValueKey('↑')), findsNothing);
    await tester.drag(
      find.byKey(const ValueKey('Cruceta')),
      const Offset(30, 20),
    );
    await tester.pumpAndSettle();
    final pad = bounds(tester, 'Cruceta');
    await tap(tester, find.text('GUARDAR'));
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(bounds(tester, 'Cruceta'), pad);
    expect(
      tester
          .widgetList<AnalogStick>(find.byType(AnalogStick))
          .map((s) => s.sensitivity),
      [2, 0.5],
    );
    await edit(tester);
    await tap(tester, find.byKey(const ValueKey('Cruceta')));
    await tap(tester, find.text('Sticks y cruceta'));
    await toggle(tester, 'Usar cruceta en lugar de flechas');
    await tap(tester, find.text('LISTO'));
    expect(bounds(tester, '↑'), rectMoreOrLessEquals(arrow));
    await tap(tester, find.text('CANCELAR'));
    expect(bounds(tester, 'Cruceta'), pad);
    await edit(tester);
    await tap(tester, find.byTooltip('Restablecer controles'));
    await tap(tester, find.text('GUARDAR'));
    expect(find.byType(DirectionPad), findsNothing);
    expect(
      tester
          .widgetList<AnalogStick>(find.byType(AnalogStick))
          .map((s) => s.sensitivity),
      [1, 1],
    );
  });

  testWidgets('Shape and visibility can be saved, cancelled and restored', (
    tester,
  ) async {
    final a = find.byKey(const ValueKey('A'));
    final b = find.byKey(const ValueKey('B'));
    ButtonShape shape(Finder key) => tester
        .widget<TouchKey>(
          find.descendant(of: key, matching: find.byType(TouchKey)),
        )
        .shape;
    await open(tester);
    await edit(tester);
    await tap(tester, a);
    await tap(tester, find.byTooltip('Forma del botón'));
    await tap(tester, find.text('Circular'));
    expect(shape(a), ButtonShape.round);
    expect(
      tester
          .widget<TouchKey>(
            find.descendant(of: a, matching: find.byType(TouchKey)),
          )
          .hitboxRound,
      isTrue,
    );
    expect(shape(b), ButtonShape.automatic);
    await tap(tester, b);
    await tap(tester, find.byTooltip('Ocultar control'));
    await tap(tester, find.text('GUARDAR'));
    expect(b, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(shape(a), ButtonShape.round);
    expect(b, findsNothing);
    await edit(tester);
    await tap(tester, find.byTooltip('Restablecer controles'));
    expect(shape(a), ButtonShape.automatic);
    await tap(tester, find.text('CANCELAR'));
    expect(shape(a), ButtonShape.round);
    expect(b, findsNothing);
    await edit(tester);
    await tap(tester, find.byTooltip('Seleccionar control'));
    await tap(tester, find.widgetWithText(PopupMenuItem<String>, 'B'));
    await tap(tester, find.byTooltip('Mostrar control'));
    await tap(tester, find.text('GUARDAR'));
    expect(b, findsOneWidget);
    expect(jsonDecode(stored!)['hidden'], isNot(contains('B')));
  });

  testWidgets('Circular hitboxes are independent and persist per button', (
    tester,
  ) async {
    final a = find.byKey(const ValueKey('A'));
    TouchKey touchKey() => tester.widget<TouchKey>(
      find.descendant(of: a, matching: find.byType(TouchKey)),
    );
    BoxShape outlineShape() {
      final decoration = tester
          .widget<DecoratedBox>(
            find.descendant(
              of: a,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is DecoratedBox &&
                    widget.position == DecorationPosition.foreground,
              ),
            ),
          )
          .decoration;
      return (decoration as BoxDecoration).shape;
    }

    await open(tester);
    await edit(tester);
    await tap(tester, a);
    await tap(tester, find.byTooltip('Activar área táctil circular'));
    expect(touchKey().shape, ButtonShape.automatic);
    expect(touchKey().hitboxRound, isTrue);
    expect(outlineShape(), BoxShape.circle);

    await tap(tester, find.text('GUARDAR'));
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(touchKey().shape, ButtonShape.automatic);
    expect(touchKey().hitboxRound, isTrue);
    expect(jsonDecode(stored!)['hitboxes']['A'], isTrue);
  });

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

  testWidgets('Buttons grow to 400% and keep their size after reloading', (
    tester,
  ) async {
    await open(tester);
    await edit(tester);
    await tap(tester, find.byKey(const ValueKey('A')));
    await tester.drag(find.byType(Slider), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(bounds(tester, 'A').size, const Size(192, 192));
    await tap(tester, find.text('GUARDAR'));
    expect(jsonDecode(stored!)['A'][2], 4);
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(bounds(tester, 'A').size, const Size(192, 192));
    final label = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('A')),
        matching: find.text('A'),
      ),
    );
    expect(label.style!.fontSize, 72);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Every control fits the canvas at its maximum size', (
    tester,
  ) async {
    const ids = ['LT', 'LB', 'A', 'HOME', 'L3', 'SELECT', 'L', 'R', 'Cruceta'];
    stored = jsonEncode({
      'usePad': true,
      for (final id in ids) id: [0, 0, 99],
    });
    await open(tester);
    for (final id in ids) {
      final rect = bounds(tester, id);
      expect(rect.isFinite, isTrue, reason: id);
      expect(rect.width, lessThanOrEqualTo(820), reason: id);
      expect(rect.height, lessThanOrEqualTo(250), reason: id);
    }
    expect(bounds(tester, 'LT').size, const Size(392, 176));
    expect(bounds(tester, 'SELECT').size, const Size(360, 120));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Enlarged stick and D-pad stay centered under the finger', (
    tester,
  ) async {
    stored = jsonEncode({
      'usePad': true,
      'L': [0, 0, 1.75],
      'Cruceta': [300, 0, 1.65],
    });
    await open(tester);
    final stick = find.byWidgetPredicate(
      (widget) => widget is AnalogStick && widget.label == 'L',
    );
    final pad = find.byType(DirectionPad);
    final moves = <Offset>[];
    final presses = <int>[];
    final stickWidget = tester.widget<AnalogStick>(stick);
    final padWidget = tester.widget<DirectionPad>(pad);
    // Same nesting as the surface, with recorded outputs.
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            SizedBox.square(
              dimension: 245,
              child: scaledControl(
                const Size.square(140),
                AnalogStick(label: stickWidget.label, onChange: moves.add),
              ),
            ),
            SizedBox.square(
              dimension: 244,
              child: scaledControl(
                const Size.square(148),
                DirectionPad(
                  appearance: padWidget.appearance,
                  onChange: presses.add,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.tapAt(tester.getCenter(find.byType(AnalogStick)));
    expect(moves.every((move) => move == Offset.zero), isTrue);
    await tester.tapAt(tester.getCenter(pad));
    expect(presses, isEmpty);
    await tester.tapAt(tester.getCenter(pad) + const Offset(80, 0));
    expect(presses, [DirectionPad.right, 0]);
  });

  testWidgets('Special buttons stay visible after reloading', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('ESPECIAL 1')), findsNothing);
    await edit(tester);
    await tap(tester, find.byKey(const ValueKey('ESPECIAL 1')));
    await tap(tester, find.byTooltip('Mostrar control'));
    await tap(tester, find.text('GUARDAR'));
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.byKey(const ValueKey('ESPECIAL 1')), findsOneWidget);
    expect(find.byKey(const ValueKey('ESPECIAL 2')), findsNothing);
  });

  testWidgets('Hold mode reaches both sticks', (tester) async {
    stored = jsonEncode({
      'toggles': ['L', 'R'],
    });
    await open(tester);
    expect(
      tester
          .widgetList<AnalogStick>(find.byType(AnalogStick))
          .map((stick) => stick.toggle),
      [true, true],
    );
  });

  for (final original in [false, true]) {
    testWidgets('Buttons work over drag to look (original view: $original)', (
      tester,
    ) async {
      mockSettings({'introComplete': true, 'originalView': original});
      stored = jsonEncode({'dragLook': true});
      final sender = PadSender();
      await tester.pumpWidget(testApp(sender: sender));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('PROBAR'));
      await tap(tester, find.text('PROBAR'));
      const buttons = {'A': 0, 'B': 1, 'X': 2, 'Y': 3, 'RB': 5};
      for (final entry in buttons.entries) {
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(ValueKey(entry.key))),
        );
        expect(sender.state.buttons, 1 << entry.value, reason: entry.key);
        await gesture.up();
      }
      final area = tester.getRect(find.byType(DragLook));
      final surface = tester.getRect(
        find
            .descendant(
              of: find.byType(ControlSurface),
              matching: find.byType(FittedBox),
            )
            .first,
      );
      expect(area.bottom, closeTo(surface.bottom, 1));
      final look = await tester.startGesture(
        area.bottomCenter - const Offset(0, 5),
      );
      await look.moveBy(const Offset(0, -40));
      expect(sender.state.ry, greaterThan(0));
      await look.up();
      expect(sender.state.ry, 0);
      expect(tester.takeException(), isNull);
    });
  }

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

  testWidgets('Full screen reaches top and bottom without moving on save', (
    tester,
  ) async {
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
