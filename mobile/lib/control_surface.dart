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
    this.generation = 0,
    this.editRequest = 0,
  });
  final List<ControlItem> controls;
  final VoidCallback onEdit;
  final int generation;
  final int editRequest;

  @override
  State<ControlSurface> createState() => _ControlSurfaceState();
}

class _ControlSurfaceState extends State<ControlSurface> {
  static const storage = MethodChannel('gamepadroid/layout');
  Map<String, Rect> layout = {}, saved = {};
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

  @override
  Widget build(BuildContext context) {
    final item = selected == null
        ? null
        : widget.controls.firstWhere((item) => item.id == selected);
    return Column(
      children: [
        SizedBox(
          height: 40,
          child: Row(
            children: [
              if (editing) ...[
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
                        : (bounds(item).width / item.bounds.width).clamp(
                            0.6,
                            1.6,
                          ),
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
                const Spacer(),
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
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final canvasWidth = math.max(
                820.0,
                constraints.maxWidth * 250 / constraints.maxHeight,
              );
              Rect displayed(ControlItem control) {
                final rect = bounds(control);
                return Rect.fromLTWH(
                  rect.left / (820 - rect.width) * (canvasWidth - rect.width),
                  rect.top,
                  rect.width,
                  rect.height,
                );
              }

              return SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: FittedBox(
                  child: SizedBox(
                    width: canvasWidth,
                    height: 250,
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
                                  : (_) =>
                                        setState(() => selected = control.id),
                              onPanUpdate: !editing || saving
                                  ? null
                                  : (details) => setState(() {
                                      layout[control.id] = constrain(
                                        bounds(control).shift(
                                          Offset(
                                            details.delta.dx *
                                                (820 - bounds(control).width) /
                                                (canvasWidth -
                                                    bounds(control).width),
                                            details.delta.dy,
                                          ),
                                        ),
                                      );
                                    }),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: editing && selected == control.id
                                      ? Border.all(
                                          color: Colors.white,
                                          width: 3,
                                        )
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
                                        key: ValueKey(
                                          '${widget.generation}-$epoch',
                                        ),
                                        child: control.child,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
