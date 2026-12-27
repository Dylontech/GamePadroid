import 'package:flutter/material.dart';
import 'control_layout.dart';

Future<bool> editSticks(BuildContext context, ControlLayout layout) async {
  var left = layout.leftSensitivity;
  var right = layout.rightSensitivity;
  var rt = layout.rtSensitivity;
  var dragLookSensitivity = layout.dragLookSensitivity;
  var pad = layout.usePad;
  var dragLook = layout.dragLook;
  var rtAimStick = layout.rtAimStick;
  final apply = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        Widget sensitivity(
          String name,
          double value,
          ValueChanged<double> change,
        ) => Row(
          children: [
            SizedBox(width: 100, child: Text(name)),
            Expanded(
              child: Slider(
                key: ValueKey('Sensibilidad $name'),
                min: 0.5,
                max: 2,
                divisions: 30,
                value: value,
                onChanged: (value) => update(() => change(value)),
              ),
            ),
            SizedBox(
              width: 52,
              child: Text(
                '${(value * 100).round()}%',
                textAlign: TextAlign.end,
              ),
            ),
          ],
        );

        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sensibilidad de los sticks',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        sensitivity('Izquierdo', left, (value) => left = value),
                        sensitivity('Derecho', right, (value) => right = value),
                        sensitivity('RT', rt, (value) => rt = value),
                        if (dragLook)
                          sensitivity(
                            'Drag to look',
                            dragLookSensitivity,
                            (value) => dragLookSensitivity = value,
                          ),
                        const Divider(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('RT funciona como stick'),
                          subtitle: const Text(
                            'Mantén RT y arrastra para apuntar.',
                          ),
                          value: rtAimStick,
                          onChanged: (value) =>
                              update(() => rtAimStick = value),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Usar cruceta en lugar de flechas'),
                          value: pad,
                          onChanged: (value) => update(() => pad = value),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Drag to look'),
                          subtitle: const Text(
                            'Usa toda la mitad derecha para mover la mira.',
                          ),
                          value: dragLook,
                          onChanged: (value) => update(() => dragLook = value),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('CANCELAR'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('LISTO'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (apply != true) return false;
  layout.leftSensitivity = left;
  layout.rightSensitivity = right;
  layout.rtSensitivity = rt;
  layout.dragLookSensitivity = dragLookSensitivity;
  layout.rtAimStick = rtAimStick;
  layout.usePad = pad;
  layout.dragLook = dragLook;
  return true;
}
