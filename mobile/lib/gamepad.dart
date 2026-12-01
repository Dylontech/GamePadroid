import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    _socket!.listen((_) {}, onError: (Object error) => _failed(error));
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => send());
    send();
  }

  void _failed(Object error) {
    _timer?.cancel();
    _socket?.close();
    _socket = null;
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
    _timer?.cancel();
    neutral();
    _socket?.close();
    _socket = null;
  }
}
