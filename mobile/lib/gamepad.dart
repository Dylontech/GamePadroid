import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

class PadState {
  int buttons = 0, lt = 0, rt = 0, lx = 0, ly = 0, rx = 0, ry = 0;

  Uint8List encode(int sequence) {
    final data = ByteData(16)
      ..setUint8(0, 0x58)
      ..setUint8(1, 1)
      ..setUint16(2, sequence & 0xffff, Endian.little)
      ..setUint16(4, buttons & 0x7fff, Endian.little)
      ..setUint8(6, lt.clamp(0, 255))
      ..setUint8(7, rt.clamp(0, 255));
    final axes = [lx, ly, rx, ry];
    for (var i = 0; i < axes.length; i++) {
      data.setInt16(8 + i * 2, axes[i].clamp(-32768, 32767), Endian.little);
    }
    return data.buffer.asUint8List();
  }

  void reset() {
    buttons = lt = rt = lx = ly = rx = ry = 0;
  }
}

class PadSender {
  final state = PadState();
  RawDatagramSocket? _socket;
  Timer? _timer;
  InternetAddress? _host;
  int _port = 9876, _sequence = 0;
  int _localPort = 0, _run = 0;
  int? player;
  DateTime? _lastReply;
  void Function(String)? onError;
  bool get active => _socket != null;

  Future<void> start(String host, int port) async {
    stop();
    final address = InternetAddress.tryParse(host);
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        port < 1 ||
        port > 65535) {
      throw const FormatException(
        'Escribe una IPv4 y un puerto entre 1 y 65535.',
      );
    }
    _host = address;
    _port = port;
    final run = _run;
    final socket = await _bind();
    if (run != _run) {
      socket.close();
      throw StateError('Conexión cancelada.');
    }
    _localPort = socket.port;
    _socket = socket;
    final confirmed = Completer<void>();
    socket.listen(
      (event) {
        if (event != RawSocketEvent.read || _socket != socket) return;
        Datagram? packet;
        while ((packet = socket.receive()) != null) {
          if (packet!.address.address != address.address ||
              packet.port != port) {
            continue;
          }
          final reply = utf8.decode(packet.data, allowMalformed: true);
          final slot = reply.startsWith('GPAD:')
              ? int.tryParse(reply.substring(5))
              : null;
          if (slot != null && slot >= 1 && slot <= 4) {
            player = slot;
            _lastReply = DateTime.now();
            if (!confirmed.isCompleted) confirmed.complete();
          } else if (!confirmed.isCompleted &&
              (reply == 'GPAD:FULL' || reply == 'GPAD:ERROR')) {
            confirmed.completeError(
              FormatException(
                reply == 'GPAD:FULL'
                    ? 'El PC ya tiene cuatro mandos. Espera a que se libere uno.'
                    : 'El PC no pudo crear el mando. Revisa el controlador y los permisos en el PC.',
              ),
            );
          }
        }
      },
      onError: (Object error) {
        if (!confirmed.isCompleted) confirmed.completeError(error);
        if (_socket == socket) _failed(error);
      },
    );
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (_lastReply != null &&
          DateTime.now().difference(_lastReply!) > const Duration(seconds: 4)) {
        _failed('El PC dejó de responder. Vuelve a conectar.');
      } else {
        send();
      }
    });
    send();
    try {
      await confirmed.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          throw const FormatException(
            'El PC no responde. Inicia el receptor, comprueba la red y permite el puerto UDP en el firewall.',
          );
        },
      );
    } catch (_) {
      if (_socket == socket) stop();
      rethrow;
    }
  }

  /// Reuses the local port so the PC recognizes the same controller.
  Future<RawDatagramSocket> _bind() async {
    try {
      return await RawDatagramSocket.bind(InternetAddress.anyIPv4, _localPort);
    } on SocketException {
      return RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    }
  }

  void _failed(Object error) {
    _timer?.cancel();
    _socket?.close();
    _socket = null;
    player = null;
    _lastReply = null;
    state.reset();
    onError?.call('No se pudo enviar: $error');
  }

  void send() {
    if (!active) return;
    try {
      _socket!.send(state.encode(_sequence++), _host!, _port);
    } on SocketException catch (error) {
      _failed(error);
    }
  }

  void neutral() {
    state.reset();
    send();
  }

  void stop() {
    _run++;
    _timer?.cancel();
    neutral();
    _socket?.close();
    _socket = null;
    player = null;
    _lastReply = null;
  }
}
