import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'controller_style.dart';

/// Holds the layout in use.
const layoutStorage = MethodChannel('gamepadroid/layout');

class SpecialAction {
  const SpecialAction({this.buttons = const [], this.dragLook = false});
  final List<String> buttons;
  final bool dragLook;

  SpecialAction copyWith({List<String>? buttons, bool? dragLook}) =>
      SpecialAction(
        buttons: buttons ?? this.buttons,
        dragLook: dragLook ?? this.dragLook,
      );

  Map<String, dynamic> toJson() => {'buttons': buttons, 'dragLook': dragLook};

  static SpecialAction fromJson(dynamic value) {
    if (value is! Map) return const SpecialAction();
    return SpecialAction(
      buttons: value['buttons'] is List
          ? [
              for (final id in value['buttons'])
                if (id is String) id,
            ]
          : const [],
      dragLook: value['dragLook'] == true,
    );
  }
}

class ControlItem {
  const ControlItem(this.id, this.bounds, this.build);
  final String id;
  final Rect bounds;
  final Widget Function(ControlLayout) build;

  static const minScale = 0.6;

  /// Up to 400%, limited to what fits the 820 x 250 canvas in steps of 5%.
  double get maxScale {
    final fit = math.min(820 / bounds.width, 250 / bounds.height);
    return (math.min(4.0, fit) * 20).floor() / 20;
  }

  bool get isArrow => const {'↑', '←', '→', '↓'}.contains(id);
  bool get isPad => id == 'Cruceta';
  bool get isDragLook => id == 'MIRA';
  bool get isSpecial => id.startsWith('ESPECIAL ');
  bool get isButton => !isPad && !isDragLook && id != 'L' && id != 'R';
}

class ControlLayout {
  static const specialIds = {
    'ESPECIAL 1',
    'ESPECIAL 2',
    'ESPECIAL 3',
    'ESPECIAL 4',
  };
  final positions = <String, Rect>{};
  final shapes = <String, ButtonShape>{};
  final hidden = <String>{};
  final glyphs = <String, ButtonGlyph>{};
  final toggles = <String>{};
  final specials = <String, SpecialAction>{};
  bool usePad = false;
  bool dragLook = false;
  double leftSensitivity = 1, rightSensitivity = 1, rtSensitivity = 1;
  double dragLookSensitivity = 1;
  bool rtAimStick = false;
  final hitboxes = <String, bool>{};

  ControlLayout() {
    hidden.addAll(specialIds);
  }

  ControlLayout.copy(ControlLayout other) {
    positions.addAll(other.positions);
    shapes.addAll(other.shapes);
    hidden.addAll(other.hidden);
    glyphs.addAll(other.glyphs);
    toggles.addAll(other.toggles);
    specials.addAll(other.specials);
    usePad = other.usePad;
    dragLook = other.dragLook;
    leftSensitivity = other.leftSensitivity;
    rightSensitivity = other.rightSensitivity;
    rtSensitivity = other.rtSensitivity;
    rtAimStick = other.rtAimStick;
    hitboxes.addAll(other.hitboxes);
    dragLookSensitivity = other.dragLookSensitivity;
  }

  bool includes(ControlItem item) {
    if (item.isArrow) return !usePad;
    if (item.isPad) return usePad;
    if (item.isDragLook) return dragLook;
    if (item.id == 'R') return !dragLook;
    return true;
  }

  Rect bounds(ControlItem item) => positions[item.id] ?? item.bounds;
  ButtonShape shapeFor(String id) => shapes[id] ?? ButtonShape.automatic;
  bool roundHitboxFor(String id) =>
      hitboxes[id] ?? shapeFor(id) == ButtonShape.round;
  ButtonGlyph glyphFor(String id) => glyphs[id] ?? ButtonGlyph.letter;
  bool isToggle(String id) => toggles.contains(id);
  SpecialAction actionFor(String id) => specials[id] ?? const SpecialAction();

  void place(ControlItem item, Rect rect) {
    positions[item.id] = Rect.fromLTWH(
      rect.left.clamp(0, math.max(0, 820 - rect.width)).toDouble(),
      rect.top.clamp(0, math.max(0, 250 - rect.height)).toDouble(),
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
    rtSensitivity = sensitivity(data['rtSensitivity']);
    dragLookSensitivity = sensitivity(data['dragLookSensitivity']);
    rtAimStick = data['rtAimStick'] == true;
    final savedHitboxes = data['hitboxes'];
    if (savedHitboxes is Map) {
      for (final entry in savedHitboxes.entries) {
        if (entry.key is String && entry.value is bool) {
          hitboxes[entry.key as String] = entry.value as bool;
        }
      }
    }
    usePad = data['usePad'] == true;
    dragLook = data['dragLook'] == true;
    final hiddenIds = data['hidden'];
    final savedShapes = data['shapes'];
    final savedGlyphs = data['glyphs'];
    final savedToggles = data['toggles'];
    final savedSpecials = data['specials'];
    // Layouts saved before special buttons existed do not list them as hidden.
    if (hiddenIds is! List || savedSpecials == null) hidden.addAll(specialIds);
    for (final item in controls) {
      if (hiddenIds is List && hiddenIds.contains(item.id)) hidden.add(item.id);
      if (item.isButton && savedShapes is Map) {
        for (final shape in ButtonShape.values) {
          if (shape.name == savedShapes[item.id]) shapes[item.id] = shape;
        }
      }
      if (item.isButton && savedGlyphs is Map) {
        for (final glyph in ButtonGlyph.values) {
          if (glyph.name == savedGlyphs[item.id]) glyphs[item.id] = glyph;
        }
      }
      if (savedToggles is List && savedToggles.contains(item.id)) {
        toggles.add(item.id);
      }
      if (item.isSpecial && savedSpecials is Map) {
        specials[item.id] = SpecialAction.fromJson(savedSpecials[item.id]);
      }
      // Keep reading the original [x, y, scale] entries independently.
      final values = data[item.id];
      if (values is! List ||
          values.length != 3 ||
          values.any((v) => v is! num || !v.isFinite)) {
        continue;
      }
      final scale = (values[2] as num).toDouble().clamp(
        ControlItem.minScale,
        item.maxScale,
      );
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
    'glyphs': glyphs.map((id, glyph) => MapEntry(id, glyph.name)),
    'toggles': toggles.toList(),
    'specials': specials.map((id, action) => MapEntry(id, action.toJson())),
    'usePad': usePad,
    'dragLook': dragLook,
    'leftSensitivity': leftSensitivity,
    'rightSensitivity': rightSensitivity,
    'rtSensitivity': rtSensitivity,
    'dragLookSensitivity': dragLookSensitivity,
    'rtAimStick': rtAimStick,
    'hitboxes': hitboxes,
  };
}
