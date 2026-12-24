import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'controller_style.dart';

class DirectionPad extends StatefulWidget {
  const DirectionPad({
    super.key,
    required this.appearance,
    required this.onChange,
  });

  static const up = 1 << 11, down = 1 << 12, left = 1 << 13, right = 1 << 14;
  static const mask = up | down | left | right;
  final ControllerStyle appearance;
  final ValueChanged<int> onChange;

  @override
  State<DirectionPad> createState() => _DirectionPadState();
}

class _DirectionPadState extends State<DirectionPad> {
  int? pointer;
  int pressed = 0;

  void update(int value) {
    if (pressed == value) return;
    setState(() => pressed = value);
    widget.onChange(value);
  }

  void move(Offset local) {
    final delta = local - const Offset(74, 74);
    if (delta.distance < 15) return update(0);
    // Eight equal sectors, clockwise from the right arm.
    const directions = [
      DirectionPad.right,
      DirectionPad.right | DirectionPad.down,
      DirectionPad.down,
      DirectionPad.down | DirectionPad.left,
      DirectionPad.left,
      DirectionPad.left | DirectionPad.up,
      DirectionPad.up,
      DirectionPad.up | DirectionPad.right,
    ];
    update(directions[(delta.direction * 4 / math.pi).round() % 8]);
  }

  void release(int id) {
    if (pointer != id) return;
    pointer = null;
    update(0);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cruceta',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (pointer != null) return;
        pointer = event.pointer;
        move(event.localPosition);
      },
      onPointerMove: (event) {
        if (pointer == event.pointer) move(event.localPosition);
      },
      onPointerUp: (event) => release(event.pointer),
      onPointerCancel: (event) => release(event.pointer),
      child: CustomPaint(
        size: const Size.square(148),
        painter: _PadPainter(widget.appearance, pressed),
      ),
    ),
  );
}

class _PadPainter extends CustomPainter {
  const _PadPainter(this.style, this.pressed);
  final ControllerStyle style;
  final int pressed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final cross = Path()
      ..moveTo(-24, -72)
      ..lineTo(24, -72)
      ..lineTo(24, -24)
      ..lineTo(72, -24)
      ..lineTo(72, 24)
      ..lineTo(24, 24)
      ..lineTo(24, 72)
      ..lineTo(-24, 72)
      ..lineTo(-24, 24)
      ..lineTo(-72, 24)
      ..lineTo(-72, -24)
      ..lineTo(-24, -24)
      ..close();
    final arrow = Path()
      ..moveTo(0, -58)
      ..lineTo(10, -44)
      ..lineTo(-10, -44)
      ..close();
    final paint = Paint()..color = style.button;
    canvas.drawPath(cross, paint);
    for (final bit in const [
      DirectionPad.up,
      DirectionPad.right,
      DirectionPad.down,
      DirectionPad.left,
    ]) {
      final active = (pressed & bit) != 0;
      if (active) {
        canvas.drawRect(
          const Rect.fromLTRB(-24, -72, 24, -24),
          paint..color = style.accent,
        );
      }
      canvas.drawPath(
        arrow,
        paint..color = active ? style.button : style.foreground,
      );
      canvas.rotate(math.pi / 2);
    }
    canvas.drawCircle(Offset.zero, 7, paint..color = style.surface);
    canvas.drawPath(
      cross,
      paint
        ..color = style.foreground
        ..style = PaintingStyle.stroke
        ..strokeWidth = style == ControllerStyle.minimal ? 1 : 2,
    );
  }

  @override
  bool shouldRepaint(_PadPainter oldDelegate) =>
      oldDelegate.pressed != pressed || oldDelegate.style != style;
}
