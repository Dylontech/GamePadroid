import 'package:flutter/material.dart';

enum ButtonGlyph {
  letter('Letra', null),
  crosshair('Mirilla', Icons.my_location),
  crouch('Agacharse', Icons.airline_seat_legroom_reduced),
  slide('Deslizamiento', Icons.swipe_down),
  jump('Saltar', Icons.arrow_upward),
  run('Correr', Icons.directions_run),
  reload('Recargar', Icons.refresh),
  interact('Interactuar', Icons.touch_app),
  target('Apuntar', Icons.gps_fixed);

  const ButtonGlyph(this.label, this.icon);
  final String label;
  final IconData? icon;
}

enum ButtonShape {
  automatic('Del tema', Icons.category_outlined, null),
  square('Cuadrada', Icons.crop_square, 0),
  rounded('Redondeada', Icons.rounded_corner, 10),
  round('Circular', Icons.circle_outlined, 50);

  const ButtonShape(this.title, this.icon, this.radius);
  final String title;
  final IconData icon;
  final double? radius;

  String labelFor(Size size) {
    if (this == square) return 'Rectangular';
    return title;
  }
}

enum ControllerStyle {
  arcade(
    'Arcade',
    Color(0xff20293d),
    Color(0xff101522),
    Color(0xffe6e9db),
    Color(0xffb6f46a),
  ),
  xbox(
    'Xbox',
    Color(0xff202321),
    Color(0xff111412),
    Color(0xffeeeeee),
    Color(0xff80d44b),
  ),
  minimal(
    'Minimalista',
    Color(0xff151515),
    Color(0xff151515),
    Color(0xffeeeeee),
    Color(0xffffffff),
  ),
  apple(
    'Apple',
    Color(0xffe8e9ed),
    Color(0xfffafafa),
    Color(0xff30343b),
    Color(0xff007aff),
  ),
  play(
    'PlayStation',
    Color(0xffe1e5ed),
    Color(0xff222631),
    Color(0xfff3f5fa),
    Color(0xff367dff),
  );

  const ControllerStyle(
    this.title,
    this.surface,
    this.button,
    this.foreground,
    this.accent,
  );
  final String title;
  final Color surface, button, foreground, accent;

  String label(String original) => this == play
      ? const {
              'A': '×',
              'B': '○',
              'X': '□',
              'Y': '△',
              'LB': 'L1',
              'RB': 'R1',
              'LT': 'L2',
              'RT': 'R2',
            }[original] ??
            original
      : original;

  Color keyColor(String label, Color fallback) {
    if (this == arcade) return fallback;
    if (this == minimal || this == apple) return foreground;
    if (this == play) {
      return const {
            'A': Color(0xff89baff),
            'B': Color(0xffff8c96),
            'X': Color(0xffeda6dc),
            'Y': Color(0xff72e2bd),
          }[label] ??
          foreground;
    }
    return const {
          'A': Color(0xff80d44b),
          'B': Color(0xffff7777),
          'X': Color(0xff70b7ff),
          'Y': Color(0xffffd568),
        }[label] ??
        foreground;
  }

  double radius(String label) {
    if (this == arcade) return 0;
    if (this == apple) return 16;
    if (this == minimal) return 8;
    return const ['A', 'B', 'X', 'Y'].contains(label) ? 48 : 12;
  }
}
