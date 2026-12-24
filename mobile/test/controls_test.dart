import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/controller_style.dart';
import 'package:gamepadroid/direction_pad.dart';
import 'package:gamepadroid/main.dart';

void main() {
  testWidgets('D-pad slides across directions and releases on cancel and up', (
    tester,
  ) async {
    final events = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: DirectionPad(
            appearance: ControllerStyle.arcade,
            onChange: events.add,
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(DirectionPad));
    final finger = await tester.startGesture(center + const Offset(0, -50));
    await finger.moveTo(center + const Offset(32, -32));
    await finger.moveTo(center + const Offset(50, 0));
    await finger.moveTo(center);
    await finger.moveTo(center + const Offset(-40, 40));
    await finger.cancel();
    await tester.tapAt(center + const Offset(0, 50));
    expect(events, [
      1 << 11,
      (1 << 11) | (1 << 14),
      1 << 14,
      0,
      (1 << 12) | (1 << 13),
      0,
      1 << 12,
      0,
    ]);
  });

  testWidgets('Circular hitbox rejects corners without changing button shape', (
    tester,
  ) async {
    final events = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TouchKey(
            label: 'A',
            shape: ButtonShape.automatic,
            hitboxRound: true,
            onChange: events.add,
          ),
        ),
      ),
    );

    final key = find.byType(TouchKey);
    expect(tester.widget<TouchKey>(key).shape, ButtonShape.automatic);
    await tester.tapAt(tester.getTopLeft(key) + const Offset(2, 2));
    expect(events, isEmpty);
    await tester.tap(key);
    expect(events, [true, false]);
  });

  testWidgets('Stick sensitivity keeps the dead zone and full radial range', (
    tester,
  ) async {
    for (final sensitivity in [0.5, 1.0, 2.0]) {
      final events = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: AnalogStick(
              label: 'L',
              sensitivity: sensitivity,
              onChange: events.add,
            ),
          ),
        ),
      );
      final center = tester.getCenter(find.byType(AnalogStick));
      final finger = await tester.startGesture(center + const Offset(4, 0));
      expect(events.last, Offset.zero);
      await finger.moveTo(center + const Offset(22, 0));
      expect(
        events.last.dx,
        closeTo({0.5: 0.25, 1.0: 0.5, 2.0: 0.7071}[sensitivity]!, 0.001),
      );
      await finger.moveTo(center + const Offset(50, -50));
      expect(events.last.distance, closeTo(1, 0.001));
      expect(events.last.dx, -events.last.dy);
      await finger.up();
      expect(events.last, Offset.zero);
    }
  });
}
