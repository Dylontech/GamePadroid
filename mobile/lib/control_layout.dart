import 'package:flutter/material.dart';
import 'controller_style.dart';

class ControlItem {
  const ControlItem(this.id, this.bounds, this.build);
  final String id;
  final Rect bounds;
  final Widget Function(ControlLayout) build;

  bool get isArrow => const {'↑', '←', '→', '↓'}.contains(id);
  bool get isPad => id == 'Cruceta';
  bool get isButton => !isPad && id != 'L' && id != 'R';
}

class ControlLayout {
  final positions = <String, Rect>{};
  final shapes = <String, ButtonShape>{};
  final hidden = <String>{};
  bool usePad = false;
  double leftSensitivity = 1, rightSensitivity = 1;

  ControlLayout();

  ControlLayout.copy(ControlLayout other) {
    positions.addAll(other.positions);
    shapes.addAll(other.shapes);
    hidden.addAll(other.hidden);
    usePad = other.usePad;
    leftSensitivity = other.leftSensitivity;
    rightSensitivity = other.rightSensitivity;
  }

  bool includes(ControlItem item) => usePad ? !item.isArrow : !item.isPad;
  Rect bounds(ControlItem item) => positions[item.id] ?? item.bounds;
  ButtonShape shapeFor(String id) => shapes[id] ?? ButtonShape.automatic;

  void place(ControlItem item, Rect rect) {
    positions[item.id] = Rect.fromLTWH(
      rect.left.clamp(0, 820 - rect.width).toDouble(),
      rect.top.clamp(0, 250 - rect.height).toDouble(),
      rect.width,
      rect.height,
    );
  }

  ControlLayout.fromJson(
    Map<String, dynamic> data,
    List<ControlItem> controls,
  ) {
    double sensitivity(dynamic value) =>
        value is num && value.isFinite ? value.toDouble().clamp(0.5, 2.0) : 1;
    leftSensitivity = sensitivity(data['leftSensitivity']);
    rightSensitivity = sensitivity(data['rightSensitivity']);
    usePad = data['usePad'] == true;
    final hiddenIds = data['hidden'];
    final savedShapes = data['shapes'];
    for (final item in controls) {
      if (hiddenIds is List && hiddenIds.contains(item.id)) hidden.add(item.id);
      if (item.isButton && savedShapes is Map) {
        for (final shape in ButtonShape.values) {
          if (shape.name == savedShapes[item.id]) shapes[item.id] = shape;
        }
      }
      // Keep reading the original [x, y, scale] entries independently.
      final values = data[item.id];
      if (values is! List ||
          values.length != 3 ||
          values.any((v) => v is! num || !v.isFinite)) {
        continue;
      }
      final scale = (values[2] as num).toDouble().clamp(0.6, 1.6);
      place(
        item,
        Rect.fromLTWH(
          (values[0] as num).toDouble(),
          (values[1] as num).toDouble(),
          item.bounds.width * scale,
          item.bounds.height * scale,
        ),
      );
    }
  }

  Map<String, dynamic> toJson(List<ControlItem> controls) => {
    for (final item in controls)
      item.id: [
        bounds(item).left,
        bounds(item).top,
        bounds(item).width / item.bounds.width,
      ],
    'hidden': hidden.toList(),
    'shapes': shapes.map((id, shape) => MapEntry(id, shape.name)),
    'usePad': usePad,
    'leftSensitivity': leftSensitivity,
    'rightSensitivity': rightSensitivity,
  };
}
