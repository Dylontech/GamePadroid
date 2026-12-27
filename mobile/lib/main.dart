import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'gamepad.dart';
import 'guide.dart';
import 'help.dart';
import 'controller_style.dart';
import 'control_layout.dart';
import 'control_surface.dart';
import 'direction_pad.dart';
import 'pairing.dart';
import 'qr_scanner.dart';

const ink = Color(0xff101522);
const panel = Color(0xff20293d);
const edge = Color(0xff41516b);
const mint = Color(0xffb6f46a);
const paper = Color(0xffe6e9db);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const GamePadroid());
}

class GamePadroid extends StatelessWidget {
  const GamePadroid({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'GamePadroid',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(primary: mint, surface: panel),
      textTheme: ThemeData.dark().textTheme.apply(
        fontFamily: 'monospace',
        bodyColor: paper,
        displayColor: paper,
      ),
    ),
    home: const ControllerPage(),
  );
}

class ControllerPage extends StatefulWidget {
  const ControllerPage({super.key, this.sender});

  /// Replaces the UDP sender in tests.
  final PadSender? sender;
  @override
  State<ControllerPage> createState() => _ControllerPageState();
}

class _ControllerPageState extends State<ControllerPage>
    with WidgetsBindingObserver {
  late final sender = widget.sender ?? PadSender();
  final host = TextEditingController();
  final port = TextEditingController(text: '9876');
  bool editing = true, busy = false;
  bool reconnect = false;
  int attempt = 0;
  String? error;
  int generation = 0;
  int editRequest = 0;
  static const appearanceStorage = MethodChannel('gamepadroid/appearance');
  ControllerStyle appearance = ControllerStyle.arcade;
  bool appearanceLoading = true, appearanceSaving = false;

  Future<void> loadAppearance() async {
    try {
      final name = await appearanceStorage.invokeMethod<String>('load');
      if (mounted) {
        setState(
          () => appearance = ControllerStyle.values.firstWhere(
            (style) => style.name == name,
            orElse: () => ControllerStyle.arcade,
          ),
        );
      }
    } catch (_) {
      // Preferences may be unavailable; keep the default.
    } finally {
      if (mounted) setState(() => appearanceLoading = false);
    }
  }

  Future<void> changeAppearance(ControllerStyle value) async {
    sender.neutral();
    setState(() {
      appearance = value;
      appearanceSaving = true;
      generation++;
    });
    try {
      await appearanceStorage.invokeMethod<void>('save', value.name);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Apariencia aplicada, pero no se pudo guardar.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => appearanceSaving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    loadAppearance();
    loadSettings();
    sender.onError = (message) {
      if (mounted) {
        setState(() {
          error = message;
          editing = true;
          generation++;
        });
      }
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      reconnect = reconnect || sender.active || busy;
      setState(() {
        cancelConnection();
        generation++;
      });
    } else if (reconnect) {
      reconnect = false;
      connect();
    }
  }

  void cancelConnection() {
    attempt++;
    busy = false;
    sender.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sender.onError = null;
    sender.stop();
    host.dispose();
    port.dispose();
    super.dispose();
  }

  Future<void> connect() async {
    final current = ++attempt;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sender.start(host.text.trim(), int.tryParse(port.text) ?? 0);
      if (!mounted) {
        sender.stop();
        return;
      }
      if (current != attempt) return;
      setState(() {
        editing = false;
        generation++;
      });
      rememberAddress();
    } catch (e) {
      if (mounted && current == attempt) {
        setState(() {
          editing = true;
          error = e is FormatException
              ? e.message.toString()
              : 'No se pudo abrir la conexión: $e';
        });
      }
    } finally {
      if (mounted && current == attempt) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> rememberAddress() async {
    try {
      await settingsStorage.invokeMethod<void>(
        'lastAddress',
        '${host.text.trim()}:${port.text}',
      );
    } catch (_) {
      // Only a convenience: the connection already works.
    }
  }

  String get status => sender.active && !busy
      ? 'MANDO ${sender.player ?? "…"}'
      : busy
      ? 'CONECTANDO…'
      : 'MODO PRUEBA';

  Future<void> scanQr() async {
    sender.stop();
    final address = await Navigator.of(context).push<PairingAddress>(
      MaterialPageRoute(builder: (_) => const QrScannerPage()),
    );
    if (!mounted || address == null) return;
    host.text = address.host;
    port.text = address.port.toString();
    await connect();
  }

  Widget Function(ControlLayout) button(
    String label,
    int bit, {
    Color color = paper,
    double width = 56,
    double height = 48,
  }) =>
      (layout) => TouchKey(
        shape: layout.shapeFor(label),
        glyph: layout.glyphFor(label),
        toggle: layout.isToggle(label),
        hitboxRound: layout.roundHitboxFor(label),
        appearance: appearance,
        label: label,
        color: color,
        width: width,
        height: height,
        onChange: (down) {
          if (down) {
            sender.state.buttons |= 1 << bit;
          } else {
            sender.state.buttons &= ~(1 << bit);
          }
          sender.send();
        },
      );

  Widget Function(ControlLayout) trigger(String label, bool left) =>
      (layout) => TouchKey(
        shape: layout.shapeFor(label),
        glyph: layout.glyphFor(label),
        toggle: layout.isToggle(label),
        hitboxRound: layout.roundHitboxFor(label),
        appearance: appearance,
        label: label,
        width: 98,
        height: 44,
        color: const Color(0xff9daef9),
        aimStick: !left && layout.rtAimStick,
        onDragLook: left || !layout.rtAimStick
            ? null
            : (offset) {
                var sensitivity = layout.rtSensitivity;
                var distance = offset.distance;
                var x = offset.dx;
                var y = offset.dy;
                if (sensitivity != 1 && distance > 0.12) {
                  final factor = math.pow(distance, 1 / sensitivity) / distance;
                  x *= factor;
                  y *= factor;
                }
                sender.state.rx = (x * 32767).round();
                sender.state.ry = (y * 32767).round();
                sender.send();
              },
        onChange: (down) {
          if (left) {
            sender.state.lt = down ? 255 : 0;
          } else {
            sender.state.rt = down ? 255 : 0;
          }
          sender.send();
        },
      );

  bool loadingSettings = true, savingSettings = false;
  bool originalView = false;
  GuideSection? intro;

  Future<void> loadSettings() async {
    Map<String, dynamic>? values;
    try {
      values = await settingsStorage.invokeMapMethod<String, dynamic>('load');
    } catch (_) {
      // Without preferences the first-run screens still work.
    }
    if (!mounted) return;
    setState(() {
      originalView = values?['originalView'] ?? false;
      final address = values?['lastAddress'];
      if (address is String && host.text.isEmpty) {
        final parts = address.split(':');
        if (parts.length == 2) {
          host.text = parts[0];
          port.text = parts[1];
        }
      }
      if (values?['introComplete'] != true) intro = GuideSection.welcome;
      loadingSettings = false;
    });
  }

  Future<void> saveSetting(
    String method,
    bool value, {
    required VoidCallback apply,
  }) async {
    setState(() => savingSettings = true);
    try {
      await settingsStorage.invokeMethod<void>(method, value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo guardar la preferencia para el próximo inicio.',
            ),
          ),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      savingSettings = false;
      apply();
    });
  }

  void showGuide(GuideSection section) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => GuidePage(section: section)),
    );
  }

  void openSettings() {
    setState(() {
      cancelConnection();
      editing = true;
      generation++;
    });
  }

  Widget originalFrame(Widget surface) => LayoutBuilder(
    builder: (context, constraints) => SizedBox(
      width: constraints.maxWidth,
      height: constraints.maxHeight,
      child: FittedBox(
        child: SizedBox(
          width: math.max(
            900,
            constraints.maxWidth * 410 / constraints.maxHeight,
          ),
          height: 410,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.videogame_asset, color: mint, size: 30),
                    const SizedBox(width: 12),
                    const Text(
                      'GAMEPADROID',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 23,
                        letterSpacing: 3,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text(
                      'POCKET ARCADE',
                      style: TextStyle(
                        color: edge,
                        fontSize: 11,
                        letterSpacing: 2,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 8,
                      height: 8,
                      color: sender.active ? mint : edge,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      status,
                      style: TextStyle(
                        color: sender.active ? mint : paper,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip: 'Ajustes',
                      onPressed: openSettings,
                      icon: const Icon(Icons.settings, size: 22),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: appearance.surface,
                      borderRadius: BorderRadius.circular(
                        appearance == ControllerStyle.arcade ? 0 : 28,
                      ),

                      boxShadow: const [
                        BoxShadow(color: Colors.black, offset: Offset(0, 7)),
                      ],
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 0,
                      vertical: 12,
                    ),
                    child: surface,
                  ),
                ),
                const SizedBox(height: 15),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      sender.active
                          ? '${host.text} : ${port.text}'
                          : 'PRUEBA LOS CONTROLES • CONECTA TU PC EN AJUSTES',
                      style: const TextStyle(color: paper, fontSize: 10),
                    ),
                    const Text(
                      'WIFI / UDP  •  60 HZ',
                      style: TextStyle(color: edge, fontSize: 10),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (loadingSettings) return const Scaffold();
    if (intro != null) {
      return GuidePage(
        section: intro!,
        saving: savingSettings,
        onBack: intro == GuideSection.terms
            ? () => setState(() => intro = GuideSection.welcome)
            : null,
        onContinue: intro == GuideSection.welcome
            ? () => setState(() => intro = GuideSection.terms)
            : () =>
                  saveSetting('introComplete', true, apply: () => intro = null),
      );
    }
    final surface = ControlSurface(
      originalView: originalView,
      onSettings: openSettings,
      status: status,
      editRequest: editRequest,
      generation: generation,
      onEdit: sender.neutral,
      controls: [
        ControlItem(
          'MIRA',
          const Rect.fromLTWH(410, 0, 410, 250),
          (layout) => DragLook(
            sensitivity: layout.dragLookSensitivity,
            onChange: (delta) {
              sender.state.rx = (delta.dx * 32767).round();
              sender.state.ry = (delta.dy * 32767).round();
              sender.send();
            },
          ),
        ),
        ControlItem(
          'LT',
          const Rect.fromLTWH(0, 0, 98, 44),
          trigger('LT', true),
        ),
        ControlItem(
          'RT',
          const Rect.fromLTWH(722, 0, 98, 44),
          trigger('RT', false),
        ),
        ControlItem(
          'LB',
          const Rect.fromLTWH(110, 0, 98, 44),
          button('LB', 4, width: 98, height: 44, color: paper),
        ),
        ControlItem(
          'RB',
          const Rect.fromLTWH(612, 0, 98, 44),
          button('RB', 5, width: 98, height: 44, color: paper),
        ),
        ControlItem(
          '↑',
          const Rect.fromLTWH(220, 60, 48, 48),
          button('↑', 11, width: 48, height: 48, color: paper),
        ),
        ControlItem(
          '←',
          const Rect.fromLTWH(170, 110, 48, 48),
          button('←', 13, width: 48, height: 48, color: paper),
        ),
        ControlItem(
          '→',
          const Rect.fromLTWH(270, 110, 48, 48),
          button('→', 14, width: 48, height: 48, color: paper),
        ),
        ControlItem(
          '↓',
          const Rect.fromLTWH(220, 160, 48, 48),
          button('↓', 12, width: 48, height: 48, color: paper),
        ),
        ControlItem(
          'Cruceta',
          const Rect.fromLTWH(170, 60, 148, 148),
          (_) => DirectionPad(
            appearance: appearance,
            onChange: (mask) {
              sender.state.buttons =
                  (sender.state.buttons & ~DirectionPad.mask) | mask;
              sender.send();
            },
          ),
        ),
        ControlItem(
          'Y',
          const Rect.fromLTWH(720, 60, 48, 48),
          button('Y', 3, width: 48, height: 48, color: const Color(0xffffd36d)),
        ),
        ControlItem(
          'X',
          const Rect.fromLTWH(670, 110, 48, 48),
          button('X', 2, width: 48, height: 48, color: const Color(0xff79baff)),
        ),
        ControlItem(
          'B',
          const Rect.fromLTWH(770, 110, 48, 48),
          button('B', 1, width: 48, height: 48, color: const Color(0xffff868a)),
        ),
        ControlItem(
          'A',
          const Rect.fromLTWH(720, 160, 48, 48),
          button('A', 0, width: 48, height: 48, color: mint),
        ),
        ControlItem(
          'HOME',
          const Rect.fromLTWH(376, 90, 68, 32),
          button('HOME', 8, width: 68, height: 32, color: mint),
        ),
        ControlItem(
          'L3',
          const Rect.fromLTWH(364, 140, 42, 32),
          button('L3', 9, width: 42, height: 32, color: paper),
        ),
        ControlItem(
          'R3',
          const Rect.fromLTWH(414, 140, 42, 32),
          button('R3', 10, width: 42, height: 32, color: paper),
        ),
        ControlItem(
          'SELECT',
          const Rect.fromLTWH(308, 220, 90, 30),
          button('SELECT', 6, width: 90, height: 30, color: paper),
        ),
        ControlItem(
          'START',
          const Rect.fromLTWH(422, 220, 90, 30),
          button('START', 7, width: 90, height: 30, color: paper),
        ),
        ControlItem(
          'L',
          const Rect.fromLTWH(0, 60, 140, 140),
          (layout) => AnalogStick(
            sensitivity: layout.leftSensitivity,
            toggle: layout.isToggle('L'),
            appearance: appearance,
            label: 'L',
            onChange: (offset) {
              sender.state.lx = (offset.dx * 32767).round();
              sender.state.ly = (-offset.dy * 32767).round();
              sender.send();
            },
          ),
        ),
        ControlItem(
          'R',
          const Rect.fromLTWH(510, 60, 140, 140),
          (layout) => AnalogStick(
            sensitivity: layout.rightSensitivity,
            toggle: layout.isToggle('R'),
            appearance: appearance,
            label: 'R',
            onChange: (offset) {
              sender.state.rx = (offset.dx * 32767).round();
              sender.state.ry = (-offset.dy * 32767).round();
              sender.send();
            },
          ),
        ),
        for (var i = 1; i <= 4; i++)
          ControlItem(
            'ESPECIAL $i',
            Rect.fromLTWH(330 + (i - 1) * 52, 180, 48, 48),
            (layout) {
              final action = layout.actionFor('ESPECIAL $i');
              return TouchKey(
                shape: layout.shapeFor('ESPECIAL $i'),
                glyph: layout.glyphFor('ESPECIAL $i'),
                toggle: layout.isToggle('ESPECIAL $i'),
                hitboxRound: layout.roundHitboxFor('ESPECIAL $i'),
                appearance: appearance,
                label: 'ESPECIAL $i',
                color: mint,
                onDragLook: action.dragLook
                    ? (delta) {
                        sender.state.rx = (delta.dx * 32767).round();
                        sender.state.ry = (delta.dy * 32767).round();
                        sender.send();
                      }
                    : null,
                onChange: (down) {
                  for (final output in action.buttons) {
                    final bit = const {
                      'A': 0,
                      'B': 1,
                      'X': 2,
                      'Y': 3,
                      'LB': 4,
                      'RB': 5,
                      'SELECT': 6,
                      'START': 7,
                      'HOME': 8,
                      'L3': 9,
                      'R3': 10,
                      '↑': 11,
                      '↓': 12,
                      '←': 13,
                      '→': 14,
                    }[output];
                    if (bit == null) continue;
                    if (down) {
                      sender.state.buttons |= 1 << bit;
                    } else {
                      sender.state.buttons &= ~(1 << bit);
                    }
                  }
                  sender.send();
                },
              );
            },
          ),
      ],
    );
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: PixelBackdrop())),

            if (originalView)
              originalFrame(surface)
            else
              Positioned.fill(
                child: ColoredBox(color: appearance.surface, child: surface),
              ),
            if (editing)
              Positioned.fill(
                child: ColoredBox(
                  color: const Color(0xe6101522),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        12,
                        24,
                        MediaQuery.viewInsetsOf(context).bottom + 12,
                      ),
                      child: Container(
                        width: 460,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: panel,
                          border: Border.all(color: mint, width: 3),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'AJUSTES',
                              style: TextStyle(
                                color: mint,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<ControllerStyle>(
                              key: ValueKey(appearance),
                              initialValue: appearance,
                              decoration: const InputDecoration(
                                labelText: 'Apariencia del control',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                for (final style in ControllerStyle.values)
                                  DropdownMenuItem(
                                    value: style,
                                    child: Text(style.title),
                                  ),
                              ],
                              onChanged:
                                  busy || appearanceLoading || appearanceSaving
                                  ? null
                                  : (value) {
                                      if (value != null) {
                                        changeAppearance(value);
                                      }
                                    },
                            ),
                            TextButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => setState(() {
                                      editing = false;
                                      editRequest++;
                                    }),
                              icon: const Icon(Icons.open_with),
                              label: const Text('EDITAR CONTROLES'),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Android + PC en la misma red Wi-Fi.\nInicia el receptor y escanea su QR o escribe la IP.',
                              style: TextStyle(fontSize: 12, height: 1.6),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: busy ? null : scanQr,
                              icon: const Icon(Icons.qr_code_scanner),
                              label: const Text('ESCANEAR QR'),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: host,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration: const InputDecoration(
                                      labelText: 'IP del PC',
                                      hintText: '192.168.1.50',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                SizedBox(
                                  width: 96,
                                  child: TextField(
                                    controller: port,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Puerto',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  error!,
                                  style: const TextStyle(
                                    color: Color(0xffff868a),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            const Text(
                              'El PC confirmará tu número de mando. Cada teléfono controla un mando independiente (máximo 4).',
                              style: TextStyle(
                                color: Color(0xffa2adc1),
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => setState(() {
                                          editing = false;
                                        }),
                                  child: const Text('PROBAR'),
                                ),
                                const Spacer(),
                                FilledButton(
                                  onPressed: busy ? null : connect,
                                  child: Text(
                                    busy ? 'ABRIENDO…' : 'CONECTAR →',
                                  ),
                                ),
                              ],
                            ),
                            const Divider(),
                            Material(
                              color: panel,
                              child: SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Vista original'),
                                subtitle: const Text(
                                  'Mostrar las barras superior e inferior',
                                ),
                                value: originalView,
                                onChanged: busy || savingSettings
                                    ? null
                                    : (value) => saveSetting(
                                        'originalView',
                                        value,
                                        apply: () {
                                          originalView = value;
                                          editRequest = 0;
                                        },
                                      ),
                              ),
                            ),
                            Wrap(
                              children: [
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => Navigator.of(context).push<void>(
                                          MaterialPageRoute(
                                            builder: (_) => const HelpPage(),
                                          ),
                                        ),
                                  child: const Text('Ayuda'),
                                ),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => showGuide(GuideSection.welcome),
                                  child: const Text('Bienvenida'),
                                ),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => showGuide(GuideSection.terms),
                                  child: const Text('Términos y condiciones'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ShapedHitTestBox extends SingleChildRenderObjectWidget {
  const ShapedHitTestBox({
    super.key,
    required super.child,
    required this.round,
  });

  final bool round;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderShapedHitTestBox(round);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderShapedHitTestBox renderObject,
  ) {
    renderObject.round = round;
  }
}

class RenderShapedHitTestBox extends RenderProxyBox {
  RenderShapedHitTestBox(this.round);

  bool round;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (round) {
      final radius = size.shortestSide / 2;
      if ((position - size.center(Offset.zero)).distanceSquared >
          radius * radius) {
        return false;
      }
    }
    return super.hitTest(result, position: position);
  }
}

class TouchKey extends StatefulWidget {
  const TouchKey({
    super.key,
    required this.label,
    required this.onChange,
    this.color = paper,
    this.shape = ButtonShape.automatic,
    this.glyph = ButtonGlyph.letter,
    this.toggle = false,
    this.onDragLook,
    this.aimStick = false,
    this.hitboxRound = false,
    this.appearance = ControllerStyle.arcade,
    this.width = 56,
    this.height = 48,
  });
  final String label;
  final ValueChanged<bool> onChange;
  final Color color;
  final ButtonShape shape;
  final ButtonGlyph glyph;
  final bool toggle;
  final ValueChanged<Offset>? onDragLook;
  final bool aimStick;
  final bool hitboxRound;
  final ControllerStyle appearance;
  final double width, height;
  @override
  State<TouchKey> createState() => _TouchKeyState();
}

class _TouchKeyState extends State<TouchKey> {
  final pointers = <int>{};
  final aimStarts = <int, Offset>{};
  Offset aimPosition = Offset.zero;
  bool latched = false;
  void update(int pointer, bool down) {
    final wasPressed = pointers.isNotEmpty;
    if (down) {
      pointers.add(pointer);
    } else {
      pointers.remove(pointer);
    }
    if (widget.toggle) {
      if (down && pointers.length == 1) {
        latched = !latched;
        widget.onChange(latched);
      }
    } else if (wasPressed != pointers.isNotEmpty) {
      widget.onChange(pointers.isNotEmpty);
    }
    if (wasPressed != pointers.isNotEmpty || widget.toggle) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pressed = widget.toggle ? latched : pointers.isNotEmpty;
    final style = widget.appearance;
    final color = style.keyColor(widget.label, widget.color);
    return Semantics(
      label: style.label(widget.label),
      button: true,
      child: ShapedHitTestBox(
        round: widget.hitboxRound,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            aimStarts[e.pointer] = e.localPosition;
            update(e.pointer, true);
          },
          onPointerMove: (e) {
            if (widget.onDragLook == null) return;
            final start = aimStarts[e.pointer];
            if (start == null) return;
            final delta = (e.localPosition - start) / 120;
            final distance = delta.distance;
            final limited = distance > 1 ? delta / distance : delta;
            if (widget.aimStick) {
              setState(() => aimPosition = limited);
            }
            widget.onDragLook!(Offset(limited.dx, -limited.dy));
          },
          onPointerUp: (e) {
            aimStarts.remove(e.pointer);
            if (widget.aimStick) {
              setState(() => aimPosition = Offset.zero);
            }
            if (widget.onDragLook != null) {
              widget.onDragLook!(Offset.zero);
            }
            update(e.pointer, false);
          },
          onPointerCancel: (e) {
            aimStarts.remove(e.pointer);
            if (widget.aimStick) {
              setState(() => aimPosition = Offset.zero);
            }
            if (widget.onDragLook != null) {
              widget.onDragLook!(Offset.zero);
            }
            update(e.pointer, false);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = constraints.hasTightHeight
                  ? constraints.maxHeight / widget.height
                  : 1.0;
              return Transform.translate(
                offset: widget.aimStick ? aimPosition * 18 : Offset.zero,
                child: Container(
                  width: widget.hitboxRound
                      ? math.min(widget.width, widget.height) *
                            (widget.aimStick && pressed ? 1.20 : 1)
                      : (widget.aimStick && pressed
                            ? widget.width * 1.20
                            : widget.width),
                  height: widget.hitboxRound
                      ? math.min(widget.width, widget.height) *
                            (widget.aimStick && pressed ? 1.20 : 1)
                      : (widget.aimStick && pressed
                            ? widget.height * 1.20
                            : widget.height),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: pressed ? color : style.button,
                    shape: widget.shape == ButtonShape.round
                        ? BoxShape.circle
                        : BoxShape.rectangle,
                    borderRadius: widget.shape == ButtonShape.round
                        ? null
                        : BorderRadius.circular(
                            (widget.shape.radius ??
                                    style.radius(widget.label)) *
                                scale,
                          ),
                    border: Border.all(
                      color: color,
                      width: style == ControllerStyle.minimal ? 1 : 2,
                    ),
                    boxShadow: pressed || style == ControllerStyle.minimal
                        ? []
                        : const [
                            BoxShadow(
                              color: Colors.black,
                              offset: Offset(3, 3),
                            ),
                          ],
                  ),
                  child: widget.glyph.icon == null
                      ? Text(
                          style.label(widget.label),
                          style: TextStyle(
                            fontFamily: style == ControllerStyle.arcade
                                ? 'monospace'
                                : 'sans-serif',
                            color: pressed ? style.button : color,
                            fontSize: (widget.height < 40 ? 11 : 18) * scale,
                            fontWeight: FontWeight.w900,
                          ),
                        )
                      : Icon(
                          widget.glyph.icon,
                          color: pressed ? style.button : color,
                          size: (widget.height < 40 ? 14 : 22) * scale,
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class DragLook extends StatefulWidget {
  const DragLook({super.key, required this.onChange, this.sensitivity = 1});
  final ValueChanged<Offset> onChange;
  final double sensitivity;

  @override
  State<DragLook> createState() => _DragLookState();
}

class _DragLookState extends State<DragLook> {
  int? pointer;
  Offset? start;

  void release(int id) {
    if (pointer != id) return;
    pointer = null;
    start = null;
    widget.onChange(Offset.zero);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Drag to look',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (pointer == null) {
          pointer = event.pointer;
          start = event.localPosition;
        }
      },
      onPointerMove: (event) {
        if (pointer != event.pointer || start == null) return;
        var delta = (event.localPosition - start!) / 120;
        final distance = delta.distance;
        if (distance > 1) delta /= distance;
        var output = delta;
        if (widget.sensitivity != 1 && output.distance > 0.12) {
          final factor =
              math.pow(output.distance, 1 / widget.sensitivity) /
              output.distance;
          output *= factor;
        }
        widget.onChange(Offset(output.dx, -output.dy));
      },
      onPointerUp: (event) => release(event.pointer),
      onPointerCancel: (event) => release(event.pointer),
      child: const SizedBox.expand(),
    ),
  );
}

class AnalogStick extends StatefulWidget {
  const AnalogStick({
    super.key,
    required this.label,
    required this.onChange,
    this.sensitivity = 1,
    this.appearance = ControllerStyle.arcade,
    this.toggle = false,
  });
  final ControllerStyle appearance;
  final String label;
  final ValueChanged<Offset> onChange;
  final double sensitivity;
  final bool toggle;
  @override
  State<AnalogStick> createState() => _AnalogStickState();
}

class _AnalogStickState extends State<AnalogStick> {
  int? pointer;
  Offset position = Offset.zero;
  void move(Offset local) {
    var value = (local - const Offset(70, 70)) / 44;
    final distance = value.distance;
    // Shape the radial response without changing the dead zone or full travel.
    if (distance < 0.12) {
      value = Offset.zero;
    } else if (distance > 1) {
      value = value / distance;
    } else if (widget.sensitivity != 1) {
      value = value * (math.pow(distance, 1 / widget.sensitivity) / distance);
    }
    setState(() {
      position = value;
    });
    widget.onChange(value);
  }

  void release(int id) {
    if (pointer != id) return;
    pointer = null;
    if (!widget.toggle) {
      setState(() => position = Offset.zero);
      widget.onChange(Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Stick ${widget.label}',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (pointer == null) {
          if (widget.toggle && position != Offset.zero) {
            setState(() => position = Offset.zero);
            widget.onChange(Offset.zero);
          }
          pointer = e.pointer;
          move(e.localPosition);
        }
      },
      onPointerMove: (e) {
        if (pointer == e.pointer) move(e.localPosition);
      },
      onPointerUp: (e) => release(e.pointer),
      onPointerCancel: (e) => release(e.pointer),
      child: SizedBox(
        width: 140,
        height: 140,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 124,
              height: 124,
              decoration: BoxDecoration(
                color: widget.appearance.button,
                border: Border.all(
                  color: widget.appearance.accent,
                  width: widget.appearance == ControllerStyle.minimal ? 1 : 3,
                ),
                borderRadius: BorderRadius.circular(
                  widget.appearance == ControllerStyle.arcade ? 24 : 70,
                ),
              ),
            ),
            Container(width: 100, height: 2, color: panel),
            Container(width: 2, height: 100, color: panel),
            Transform.translate(
              offset: position * 36,
              child: Container(
                width: 58,
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pointer == null
                      ? widget.appearance.button
                      : widget.appearance.accent,
                  borderRadius: BorderRadius.circular(
                    widget.appearance == ControllerStyle.arcade ? 0 : 30,
                  ),
                  border: Border.all(
                    color: widget.appearance.foreground,
                    width: 2,
                  ),
                  boxShadow: widget.appearance == ControllerStyle.minimal
                      ? []
                      : const [
                          BoxShadow(color: Colors.black, offset: Offset(4, 5)),
                        ],
                ),
                child: Text(
                  widget.label,
                  style: TextStyle(
                    color: pointer == null
                        ? widget.appearance.foreground
                        : widget.appearance.button,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PixelBackdrop extends CustomPainter {
  const PixelBackdrop();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xff1c2434);
    for (double x = 8; x < size.width; x += 24) {
      for (double y = 8; y < size.height; y += 24) {
        canvas.drawRect(Rect.fromLTWH(x, y, 2, 2), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant PixelBackdrop oldDelegate) => false;
}

class PixelAlien extends CustomPainter {
  const PixelAlien();
  @override
  void paint(Canvas canvas, Size size) {
    const sprite = [
      '00100000100',
      '00010001000',
      '00111111100',
      '01101110110',
      '11111111111',
      '10111111101',
      '10100000101',
      '00011011000',
    ];
    final scale = math.min(size.width / 11, size.height / 8).floorToDouble();
    final paint = Paint()..color = mint;
    for (var y = 0; y < sprite.length; y++) {
      for (var x = 0; x < 11; x++) {
        if (sprite[y][x] == '1') {
          canvas.drawRect(
            Rect.fromLTWH(
              (size.width - scale * 11) / 2 + x * scale,
              y * scale,
              scale,
              scale,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant PixelAlien oldDelegate) => false;
}
