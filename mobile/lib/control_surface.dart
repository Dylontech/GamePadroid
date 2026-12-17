import 'dart:math' as math;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ControlItem {
  const ControlItem(this.id, this.bounds, this.child);
  final String id;
  final Rect bounds;
  final Widget child;
}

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
  });
  final List<ControlItem> controls;
  final VoidCallback onEdit, onSettings;
  final String status;
  final bool originalView;
  final int generation;
  final int editRequest;

  @override
  State<ControlSurface> createState() => _ControlSurfaceState();
}

class _ControlSurfaceState extends State<ControlSurface> {
  static const storage = MethodChannel('gamepadroid/layout');
  Map<String, Rect> layout = {}, saved = {};
  bool toolsBelow = false, dragging = false;
  bool editing = false, loading = true, saving = false;
  String? selected;
  int epoch = 0;

  Rect bounds(ControlItem item) => layout[item.id] ?? item.bounds;

  Rect constrain(Rect rect) {
    return Rect.fromLTWH(
      rect.left.clamp(0, 820 - rect.width).toDouble(),
      rect.top.clamp(0, 250 - rect.height).toDouble(),
      rect.width,
      rect.height,
    );
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  void beginEditing() {
    widget.onEdit();
    saved = Map.of(layout);
    selected = widget.controls.first.id;
    toolsBelow = false;
    editing = true;
    epoch++;
  }

  @override
  void didUpdateWidget(covariant ControlSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editRequest != oldWidget.editRequest && !loading) beginEditing();
  }

  Future<void> load() async {
    try {
      final raw = await storage.invokeMethod<String>('load');
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        for (final item in widget.controls) {
          final values = data[item.id];
          if (values is! List ||
              values.length != 3 ||
              values.any((v) => v is! num || !v.isFinite)) {
            continue;
          }
          final scale = (values[2] as num).toDouble().clamp(0.6, 1.6);
          layout[item.id] = constrain(
            Rect.fromLTWH(
              (values[0] as num).toDouble(),
              (values[1] as num).toDouble(),
              item.bounds.width * scale,
              item.bounds.height * scale,
            ),
          );
        }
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
      final data = {
        for (final item in widget.controls)
          item.id: [
            bounds(item).left,
            bounds(item).top,
            bounds(item).width / item.bounds.width,
          ],
      };
      await storage.invokeMethod<void>('save', jsonEncode(data));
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
    final item = selected == null
        ? null
        : widget.controls.firstWhere((item) => item.id == selected);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 115,
          child: Text(
            'Tamaño ${item?.id ?? ""}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        SizedBox(
          width: 145,
          child: Slider(
            min: 0.6,
            max: 1.6,
            divisions: 20,
            value: item == null
                ? 1
                : (bounds(item).width / item.bounds.width).clamp(0.6, 1.6),
            label: item == null
                ? ''
                : '${(bounds(item).width / item.bounds.width * 100).round()}%',
            onChanged: item == null || saving
                ? null
                : (scale) {
                    setState(() {
                      final rect = bounds(item);
                      layout[item.id] = constrain(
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
        if (widget.originalView) const Spacer(),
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
          onPressed: saving ? null : () => setState(() => layout = {}),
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
          SizedBox(height: 40, child: editing ? tools() : null),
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
              widthFactor: 0.72,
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
      Offset travel(Rect rect) => Offset(
        (size.width - rect.width) / (820 - rect.width),
        (size.height - rect.height) / (250 - rect.height),
      );
      Rect displayed(ControlItem control) {
        final rect = bounds(control);
        final factor = travel(rect);
        return rect.topLeft.scale(factor.dx, factor.dy) & rect.size;
      }

      return FittedBox(
        child: SizedBox.fromSize(
          size: size,
          child: Stack(
            children: [
              for (final control in widget.controls)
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
                            final rect = bounds(control);
                            final factor = travel(rect);
                            layout[control.id] = constrain(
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
                      decoration: BoxDecoration(
                        border: editing && selected == control.id
                            ? Border.all(color: Colors.white, width: 3)
                            : null,
                      ),
                      child: IgnorePointer(
                        ignoring: editing || loading,
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: SizedBox(
                            width: control.bounds.width,
                            height: control.bounds.height,
                            child: KeyedSubtree(
                              key: ValueKey('${widget.generation}-$epoch'),
                              child: control.child,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              if (!editing && !widget.originalView)
                settingsShortcut(size, widget.controls.map(displayed).toList()),
            ],
          ),
        ),
      );
    },
  );
}
