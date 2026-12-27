import 'dart:math' as math;
import 'dart:convert';
import 'package:flutter/material.dart';

import 'control_layout.dart';
import 'controller_style.dart';
import 'stick_settings.dart';

/// Scales drawing and touch coordinates together, for controls whose geometry
/// is defined in fixed units.
Widget scaledControl(Size size, Widget child) => FittedBox(
  child: SizedBox.fromSize(size: size, child: child),
);

/// A fixed coordinate space keeps saved layouts consistent across screen sizes.
class ControlSurface extends StatefulWidget {
  const ControlSurface({
    super.key,
    required this.controls,
    required this.onEdit,
    required this.onSettings,
    required this.status,
    required this.originalView,
    this.generation = 0,
    this.editRequest = 0,
    this.openedLayout,
  });
  final List<ControlItem> controls;
  final VoidCallback onEdit, onSettings;
  final String status;
  final bool originalView;
  final int generation;
  final int editRequest;

  /// Replaces the current layout whenever a new instance arrives.
  final Map<String, dynamic>? openedLayout;

  @override
  State<ControlSurface> createState() => _ControlSurfaceState();
}

class _ControlSurfaceState extends State<ControlSurface> {
  ControlLayout layout = ControlLayout();
  late ControlLayout saved;
  bool toolsBelow = false, dragging = false;
  bool editing = false, loading = true, saving = false;
  String? selected;
  int epoch = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  void beginEditing() {
    widget.onEdit();
    saved = layout;
    layout = ControlLayout.copy(saved);
    final included = widget.controls
        .where((control) => layout.includes(control))
        .toList();
    selected = included.isEmpty ? null : included.first.id;
    toolsBelow = false;
    editing = true;
    epoch++;
  }

  @override
  void didUpdateWidget(covariant ControlSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final opened = widget.openedLayout;
    if (opened != null && !identical(opened, oldWidget.openedLayout)) {
      layout = ControlLayout.fromJson(opened, widget.controls);
      epoch++;
    }
    if (widget.editRequest != oldWidget.editRequest && !loading) beginEditing();
  }

  Future<void> load() async {
    try {
      final raw = await layoutStorage.invokeMethod<String>('load');
      if (raw != null) {
        layout = ControlLayout.fromJson(jsonDecode(raw), widget.controls);
      }
    } catch (_) {
      // Missing or invalid preferences leave the default controls usable.
    }
    if (mounted) {
      setState(() {
        loading = false;
        if (widget.editRequest > 0) beginEditing();
      });
    }
  }

  Future<void> save() async {
    setState(() => saving = true);
    try {
      final data = layout.toJson(widget.controls);
      await layoutStorage.invokeMethod<void>('save', jsonEncode(data));
      if (mounted) {
        setState(() {
          editing = false;
          epoch++;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar. Inténtalo de nuevo.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget tools() {
    final items = widget.controls.where(layout.includes).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    if (selected == null || !items.any((item) => item.id == selected)) {
      selected = items.first.id;
    }
    final item = items.firstWhere((item) => item.id == selected);
    final hidden = layout.hidden.contains(item.id);
    final scale = layout.bounds(item).width / item.bounds.width;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<String>(
          tooltip: 'Seleccionar control',
          enabled: !saving,
          onSelected: (id) => setState(() => selected = id),
          itemBuilder: (context) => [
            for (final control in items)
              PopupMenuItem(
                value: control.id,
                child: Row(
                  children: [
                    Expanded(child: Text(control.id)),
                    if (layout.hidden.contains(control.id))
                      const Icon(Icons.visibility_off_outlined),
                  ],
                ),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                Text('Tamaño ${item.id}', style: const TextStyle(fontSize: 12)),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
        SizedBox(
          width: 145,
          child: Slider(
            min: ControlItem.minScale,
            max: item.maxScale,
            divisions: ((item.maxScale - ControlItem.minScale) * 20).round(),
            value: scale.clamp(ControlItem.minScale, item.maxScale),
            label: '${(scale * 100).round()}%',
            onChanged: saving
                ? null
                : (scale) {
                    setState(() {
                      final rect = layout.bounds(item);
                      layout.place(
                        item,
                        Rect.fromCenter(
                          center: rect.center,
                          width: item.bounds.width * scale,
                          height: item.bounds.height * scale,
                        ),
                      );
                    });
                  },
          ),
        ),
        if (item.isButton)
          PopupMenuButton<ButtonShape>(
            tooltip: 'Forma del botón',
            enabled: !saving,
            icon: Icon(layout.shapeFor(item.id).icon),
            initialValue: layout.shapeFor(item.id),
            onSelected: (shape) =>
                setState(() => layout.shapes[item.id] = shape),
            itemBuilder: (context) => [
              for (final shape in ButtonShape.values)
                PopupMenuItem(
                  value: shape,
                  child: Row(
                    children: [
                      Icon(shape.icon),
                      const SizedBox(width: 12),
                      Flexible(child: Text(shape.labelFor(item.bounds.size))),
                    ],
                  ),
                ),
            ],
          ),
        if (item.isButton)
          IconButton(
            tooltip: layout.roundHitboxFor(item.id)
                ? 'Desactivar área táctil circular'
                : 'Activar área táctil circular',
            onPressed: saving
                ? null
                : () => setState(
                    () => layout.hitboxes[item.id] = !layout.roundHitboxFor(
                      item.id,
                    ),
                  ),
            icon: Icon(
              layout.roundHitboxFor(item.id)
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
          ),
        PopupMenuButton<ButtonGlyph>(
          tooltip: 'Icono del botón',
          enabled: !saving,
          icon: Icon(layout.glyphFor(item.id).icon ?? Icons.text_fields),
          initialValue: layout.glyphFor(item.id),
          onSelected: (glyph) => setState(() => layout.glyphs[item.id] = glyph),
          itemBuilder: (context) => [
            for (final glyph in ButtonGlyph.values)
              PopupMenuItem(
                value: glyph,
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: glyph.icon == null
                          ? const Icon(Icons.text_fields)
                          : Icon(glyph.icon),
                    ),
                    const SizedBox(width: 12),
                    Text(glyph.label),
                  ],
                ),
              ),
          ],
        ),
        if (item.isButton || item.id == 'L' || item.id == 'R')
          IconButton(
            tooltip: layout.isToggle(item.id)
                ? 'Desactivar mantener'
                : 'Activar mantener',
            onPressed: saving
                ? null
                : () => setState(() {
                    if (!layout.toggles.add(item.id)) {
                      layout.toggles.remove(item.id);
                    }
                  }),
            icon: Icon(
              layout.isToggle(item.id) ? Icons.lock : Icons.touch_app_outlined,
            ),
          ),
        if (item.isSpecial)
          PopupMenuButton<String>(
            tooltip: 'Acción combinada',
            icon: const Icon(Icons.playlist_add_check),
            onSelected: (output) => setState(() {
              final current = layout.actionFor(item.id);
              if (output == 'MIRA') {
                layout.specials[item.id] = current.copyWith(
                  dragLook: !current.dragLook,
                );
                return;
              }
              final buttons = [...current.buttons];
              if (!buttons.remove(output)) buttons.add(output);
              layout.specials[item.id] = current.copyWith(buttons: buttons);
            }),
            itemBuilder: (context) {
              final action = layout.actionFor(item.id);
              const outputs = [
                'A',
                'B',
                'X',
                'Y',
                'LB',
                'RB',
                'L3',
                'R3',
                '↑',
                '↓',
                '←',
                '→',
                'MIRA',
              ];
              return [
                for (final output in outputs)
                  CheckedPopupMenuItem(
                    value: output,
                    checked: output == 'MIRA'
                        ? action.dragLook
                        : action.buttons.contains(output),
                    child: Text(output == 'MIRA' ? 'Stick de mira' : output),
                  ),
              ];
            },
          ),
        IconButton(
          tooltip: hidden ? 'Mostrar control' : 'Ocultar control',
          icon: Icon(
            hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
          onPressed: saving
              ? null
              : () => setState(() {
                  if (hidden) {
                    layout.hidden.remove(item.id);
                  } else {
                    layout.hidden.add(item.id);
                  }
                }),
        ),
        TextButton.icon(
          icon: const Icon(Icons.tune),
          label: const Text('Sticks y cruceta'),
          onPressed: saving
              ? null
              : () async {
                  final changed = await editSticks(context, layout);
                  if (!mounted || !changed) return;
                  setState(() {
                    if (!layout.includes(item)) {
                      selected = layout.usePad ? 'Cruceta' : '↑';
                    }
                  });
                },
        ),
        if (!widget.originalView)
          IconButton(
            tooltip: 'Mover herramientas',
            onPressed: () => setState(() => toolsBelow = !toolsBelow),
            icon: Icon(
              toolsBelow
                  ? Icons.vertical_align_top
                  : Icons.vertical_align_bottom,
            ),
          ),
        IconButton(
          tooltip: 'Restablecer controles',
          onPressed: saving
              ? null
              : () => setState(() {
                  layout = ControlLayout();
                  if (item.isPad) selected = '↑';
                }),
          icon: const Icon(Icons.restore),
        ),
        TextButton(
          onPressed: saving
              ? null
              : () => setState(() {
                  layout = saved;
                  editing = false;
                  epoch++;
                }),
          child: const Text('CANCELAR'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'GUARDANDO…' : 'GUARDAR'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.originalView) {
      return Column(
        children: [
          SizedBox(
            height: 40,
            child: editing
                ? FittedBox(fit: BoxFit.scaleDown, child: tools())
                : null,
          ),
          Expanded(child: canvas()),
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        canvas(),
        if (editing && !dragging)
          Align(
            alignment: toolsBelow
                ? Alignment.bottomCenter
                : Alignment.topCenter,
            child: FractionallySizedBox(
              widthFactor: 0.80,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  elevation: 6,
                  child: tools(),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // Keep the shortcut away from playable buttons, even after customization.
  Widget settingsShortcut(Size size, List<Rect> occupied) {
    for (final width in [156.0, 48.0]) {
      for (double y = 0; y <= size.height - 48; y += 24) {
        for (double dx = 0; dx <= (size.width - width) / 2; dx += 24) {
          for (final x in [size.width / 2 + dx, size.width / 2 - dx]) {
            final rect = Rect.fromLTWH(x - width / 2, y, width, 48);
            if (occupied.any(rect.overlaps)) continue;
            return Positioned.fromRect(
              rect: rect,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(24),
                child: Row(
                  children: [
                    if (width > 48)
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.status,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Ajustes',
                      onPressed: widget.onSettings,
                      icon: const Icon(Icons.settings),
                    ),
                  ],
                ),
              ),
            );
          }
        }
      }
    }
    return Align(
      alignment: Alignment.topCenter,
      child: IconButton(
        tooltip: 'Ajustes',
        onPressed: widget.onSettings,
        icon: const Icon(Icons.settings),
      ),
    );
  }

  Widget canvas() => LayoutBuilder(
    builder: (context, constraints) {
      final ratio = constraints.maxWidth / constraints.maxHeight;
      final size = Size(
        math.max(820.0, ratio * 250),
        widget.originalView ? 250 : math.max(250.0, 820 / ratio),
      );
      // Position as a fraction of the available travel on both axes.
      // The stored layout stays in the original 820 x 250 coordinate space.
      // A control that fills an axis has no travel there.
      double axis(double available, double free) =>
          free > 0 ? available / free : 1;
      Offset travel(Rect rect) => Offset(
        axis(size.width - rect.width, 820 - rect.width),
        axis(size.height - rect.height, 250 - rect.height),
      );
      Rect displayed(ControlItem control) {
        final rect = layout.bounds(control);
        final factor = travel(rect);
        return rect.topLeft.scale(factor.dx, factor.dy) & rect.size;
      }

      final look = widget.controls.firstWhere((control) => control.isDragLook);
      // Unlike the buttons, this area stretches with the canvas.
      Rect lookArea() {
        final rect = layout.bounds(look);
        final x = size.width / 820, y = size.height / 250;
        return Rect.fromLTRB(
          rect.left * x,
          rect.top * y,
          rect.right * x,
          rect.bottom * y,
        );
      }

      final controls = widget.controls.where(
        (control) =>
            layout.includes(control) &&
            (editing || !layout.hidden.contains(control.id)),
      );
      return FittedBox(
        child: SizedBox.fromSize(
          size: size,
          child: Stack(
            children: [
              // Below the buttons, so they stay playable inside its area.
              if (layout.dragLook)
                Positioned.fromRect(
                  key: const ValueKey('MIRA'),
                  rect: lookArea(),
                  child: IgnorePointer(
                    ignoring: editing || loading,
                    child: look.build(layout),
                  ),
                ),
              for (final control in controls.where(
                (control) => control.id != 'MIRA',
              ))
                Positioned.fromRect(
                  key: ValueKey(control.id),
                  rect: displayed(control),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: !editing || saving
                        ? null
                        : () => setState(() => selected = control.id),
                    onPanStart: !editing || saving
                        ? null
                        : (_) => setState(() {
                            selected = control.id;
                            dragging = true;
                          }),
                    onPanUpdate: !editing || saving
                        ? null
                        : (details) => setState(() {
                            final rect = layout.bounds(control);
                            final factor = travel(rect);
                            layout.place(
                              control,
                              rect.shift(
                                details.delta.scale(
                                  1 / factor.dx,
                                  1 / factor.dy,
                                ),
                              ),
                            );
                          }),
                    onPanEnd: !editing
                        ? null
                        : (_) => setState(() {
                            dragging = false;
                            toolsBelow =
                                displayed(control).center.dy < size.height / 2;
                          }),
                    onPanCancel: !editing
                        ? null
                        : () => setState(() => dragging = false),
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        shape: layout.roundHitboxFor(control.id)
                            ? BoxShape.circle
                            : BoxShape.rectangle,
                        border: editing && selected == control.id
                            ? Border.all(color: Colors.white, width: 3)
                            : null,
                      ),
                      child: IgnorePointer(
                        ignoring: editing || loading,
                        child: KeyedSubtree(
                          key: ValueKey('${widget.generation}-$epoch'),
                          child: Opacity(
                            opacity: layout.hidden.contains(control.id)
                                ? 0.32
                                : 1,
                            // Buttons adapt to their own size, which keeps the
                            // drag-to-aim distance independent of it.
                            child: control.isButton
                                ? control.build(layout)
                                : scaledControl(
                                    control.bounds.size,
                                    control.build(layout),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              if (!editing && !widget.originalView)
                settingsShortcut(
                  size,
                  controls
                      .where((control) => !control.isDragLook)
                      .map(displayed)
                      .toList(),
                ),
            ],
          ),
        ),
      );
    },
  );
}
