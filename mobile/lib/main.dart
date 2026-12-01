import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'gamepad.dart';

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
  const ControllerPage({super.key});
  @override
  State<ControllerPage> createState() => _ControllerPageState();
}

class _ControllerPageState extends State<ControllerPage>
    with WidgetsBindingObserver {
  final sender = PadSender();
  final host = TextEditingController();
  final port = TextEditingController(text: '9876');
  bool editing = true, busy = false;
  String? error;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
      sender.stop();
      setState(() {
        generation++;
      });
    }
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
      setState(() {
        editing = false;
        generation++;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is FormatException
              ? e.message.toString()
              : 'No se pudo abrir la conexión: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Widget button(
    String label,
    int bit, {
    Color color = paper,
    double width = 56,
    double height = 48,
  }) => TouchKey(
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

  Widget trigger(String label, bool left) => TouchKey(
    label: label,
    width: 98,
    height: 44,
    color: const Color(0xff9daef9),
    onChange: (down) {
      if (left) {
        sender.state.lt = down ? 255 : 0;
      } else {
        sender.state.rt = down ? 255 : 0;
      }
      sender.send();
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: SafeArea(
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: PixelBackdrop())),
          Center(
            child: FittedBox(
              child: SizedBox(
                width: 900,
                height: 410,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.videogame_asset,
                            color: mint,
                            size: 30,
                          ),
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
                            sender.active ? 'ENVIANDO' : 'MODO PRUEBA',
                            style: TextStyle(
                              color: sender.active ? mint : paper,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 12),
                          IconButton(
                            tooltip: 'Configurar conexión',
                            onPressed: () {
                              sender.stop();
                              setState(() {
                                editing = true;
                                generation++;
                              });
                            },
                            icon: const Icon(Icons.settings, size: 22),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: panel,
                            border: Border.all(color: edge, width: 3),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black,
                                offset: Offset(0, 7),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          child: Column(
                            key: ValueKey(generation),
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      trigger('LT', true),
                                      const SizedBox(width: 12),
                                      button('LB', 4, width: 98, height: 44),
                                    ],
                                  ),
                                  const Text(
                                    '01  /  PLAYER',
                                    style: TextStyle(
                                      color: mint,
                                      fontSize: 12,
                                      letterSpacing: 2,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      button('RB', 5, width: 98, height: 44),
                                      const SizedBox(width: 12),
                                      trigger('RT', false),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Expanded(
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    AnalogStick(
                                      label: 'L',
                                      onChange: (offset) {
                                        sender.state.lx = (offset.dx * 32767)
                                            .round();
                                        sender.state.ly = (-offset.dy * 32767)
                                            .round();
                                        sender.send();
                                      },
                                    ),
                                    SizedBox(
                                      width: 150,
                                      height: 150,
                                      child: Stack(
                                        children: [
                                          Positioned(
                                            left: 50,
                                            top: 0,
                                            child: button('↑', 11, width: 48),
                                          ),
                                          Positioned(
                                            left: 0,
                                            top: 50,
                                            child: button('←', 13, width: 48),
                                          ),
                                          Positioned(
                                            left: 100,
                                            top: 50,
                                            child: button('→', 14, width: 48),
                                          ),
                                          Positioned(
                                            left: 50,
                                            top: 100,
                                            child: button('↓', 12, width: 48),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const SizedBox(
                                          width: 80,
                                          height: 48,
                                          child: CustomPaint(
                                            painter: PixelAlien(),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        button(
                                          'HOME',
                                          8,
                                          width: 68,
                                          height: 32,
                                          color: mint,
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            button(
                                              'L3',
                                              9,
                                              width: 42,
                                              height: 32,
                                            ),
                                            const SizedBox(width: 8),
                                            button(
                                              'R3',
                                              10,
                                              width: 42,
                                              height: 32,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    AnalogStick(
                                      label: 'R',
                                      onChange: (offset) {
                                        sender.state.rx = (offset.dx * 32767)
                                            .round();
                                        sender.state.ry = (-offset.dy * 32767)
                                            .round();
                                        sender.send();
                                      },
                                    ),
                                    SizedBox(
                                      width: 150,
                                      height: 150,
                                      child: Stack(
                                        children: [
                                          Positioned(
                                            left: 50,
                                            top: 0,
                                            child: button(
                                              'Y',
                                              3,
                                              width: 48,
                                              color: const Color(0xffffd36d),
                                            ),
                                          ),
                                          Positioned(
                                            left: 0,
                                            top: 50,
                                            child: button(
                                              'X',
                                              2,
                                              width: 48,
                                              color: const Color(0xff79baff),
                                            ),
                                          ),
                                          Positioned(
                                            left: 100,
                                            top: 50,
                                            child: button(
                                              'B',
                                              1,
                                              width: 48,
                                              color: const Color(0xffff868a),
                                            ),
                                          ),
                                          Positioned(
                                            left: 50,
                                            top: 100,
                                            child: button(
                                              'A',
                                              0,
                                              width: 48,
                                              color: mint,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  button('SELECT', 6, width: 90, height: 30),
                                  const SizedBox(width: 24),
                                  button('START', 7, width: 90, height: 30),
                                ],
                              ),
                            ],
                          ),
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
                            'INSERT CONNECTION_',
                            style: TextStyle(
                              color: mint,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Android + PC en la misma red Wi-Fi.\nInicia el receptor y escribe la IP del PC.',
                            style: TextStyle(fontSize: 12, height: 1.6),
                          ),
                          const SizedBox(height: 16),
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
                            'El envío UDP no confirma recepción. Comprueba los controles en el monitor del PC.',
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
                                child: Text(busy ? 'ABRIENDO…' : 'CONECTAR →'),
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

class TouchKey extends StatefulWidget {
  const TouchKey({
    super.key,
    required this.label,
    required this.onChange,
    this.color = paper,
    this.width = 56,
    this.height = 48,
  });
  final String label;
  final ValueChanged<bool> onChange;
  final Color color;
  final double width, height;
  @override
  State<TouchKey> createState() => _TouchKeyState();
}

class _TouchKeyState extends State<TouchKey> {
  final pointers = <int>{};
  void update(int pointer, bool down) {
    final wasPressed = pointers.isNotEmpty;
    if (down) {
      pointers.add(pointer);
    } else {
      pointers.remove(pointer);
    }
    if (wasPressed != pointers.isNotEmpty) {
      widget.onChange(pointers.isNotEmpty);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pressed = pointers.isNotEmpty;
    return Semantics(
      label: widget.label,
      button: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => update(e.pointer, true),
        onPointerUp: (e) => update(e.pointer, false),
        onPointerCancel: (e) => update(e.pointer, false),
        child: Container(
          width: widget.width,
          height: widget.height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: pressed ? widget.color : ink,
            border: Border.all(color: widget.color, width: 2),
            boxShadow: pressed
                ? []
                : const [BoxShadow(color: Colors.black, offset: Offset(3, 3))],
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: pressed ? ink : widget.color,
              fontSize: widget.height < 40 ? 11 : 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class AnalogStick extends StatefulWidget {
  const AnalogStick({super.key, required this.label, required this.onChange});
  final String label;
  final ValueChanged<Offset> onChange;
  @override
  State<AnalogStick> createState() => _AnalogStickState();
}

class _AnalogStickState extends State<AnalogStick> {
  int? pointer;
  Offset position = Offset.zero;
  void move(Offset local) {
    var value = (local - const Offset(70, 70)) / 44;
    if (value.distance > 1) value = value / value.distance;
    setState(() {
      position = value;
    });
    widget.onChange(value.distance < 0.12 ? Offset.zero : value);
  }

  void release(int id) {
    if (pointer != id) return;
    pointer = null;
    setState(() {
      position = Offset.zero;
    });
    widget.onChange(Offset.zero);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Stick ${widget.label}',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (pointer == null) {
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
                color: ink,
                border: Border.all(color: edge, width: 3),
                borderRadius: BorderRadius.circular(24),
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
                  color: pointer == null ? edge : mint,
                  border: Border.all(color: paper, width: 3),
                  boxShadow: const [
                    BoxShadow(color: Colors.black, offset: Offset(4, 5)),
                  ],
                ),
                child: Text(
                  widget.label,
                  style: TextStyle(
                    color: pointer == null ? paper : ink,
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
