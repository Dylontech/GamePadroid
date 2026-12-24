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

  testWidgets('Touch key aim stick returns to zero on release', (
    tester,
  ) async {
    final aims = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TouchKey(
            label: 'RT',
            onDragLook: aims.add,
            onChange: (_) {},
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(TouchKey));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(60, -60));
    await gesture.up();
    expect(aims.first.dx, greaterThan(0));
    expect(aims.first.dy, greaterThan(0));
    expect(aims.last, Offset.zero);
  });

  testWidgets('Drag look receives pointer movement across its area', (
    tester,
  ) async {
    final moves = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 410,
            height: 250,
            child: DragLook(
              onChange: moves.add,
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(DragLook)),
    );
    await gesture.moveBy(const Offset(60, -30));
    await gesture.up();
    expect(moves, isNotEmpty);
    expect(moves.last, Offset.zero);
  });

  testWidgets('RT aim stick grows 20 percent and moves visually', (
    tester,
  ) async {
    final aims = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TouchKey(
            label: 'RT',
            width: 98,
            height: 44,
            aimStick: true,
            onDragLook: aims.add,
            onChange: (_) {},
          ),
        ),
      ),
    );
    final containerFinder = find.descendant(
      of: find.byType(TouchKey),
      matching: find.byType(Container),
    ).first;
    expect(tester.getSize(containerFinder).width, 98);
    expect(tester.getSize(containerFinder).height, 44);
    final center = tester.getCenter(find.byType(TouchKey));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(tester.getSize(containerFinder).width, 117.6);
    expect(tester.getSize(containerFinder).height, 52.8);
    expect(aims.last.dx, greaterThan(0));
    await gesture.up();
    await tester.pump();
    expect(tester.getSize(containerFinder).width, 98);
    expect(tester.getSize(containerFinder).height, 44);
    expect(aims.last, Offset.zero);
  });

  testWidgets('Circular touch key uses real circle shape', (
    tester,
  ) async {
    final events = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TouchKey(
            label: 'RT',
            width: 98,
            height: 44,
            shape: ButtonShape.round,
            hitboxRound: true,
            onChange: events.add,
          ),
        ),
      ),
    );
    final container = find.descendant(
      of: find.byType(TouchKey),
      matching: find.byType(Container),
    ).first;
    final decoration = tester.widget<Container>(container).decoration
        as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(tester.getSize(container).width,
        tester.getSize(container).height);

    final outside = await tester.startGesture(
      tester.getTopLeft(container) + const Offset(1, 1),
    );
    await outside.up();
    expect(events, isEmpty);

    final inside = await tester.startGesture(tester.getCenter(container));
    await inside.up();
    expect(events, [true, false]);
  });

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
