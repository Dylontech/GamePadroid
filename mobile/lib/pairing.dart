import 'dart:io';

class PairingAddress {
  const PairingAddress(this.host, this.port);
  final String host;
  final int port;

  factory PairingAddress.parse(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'gamepadroid' ||
        uri.host != 'connect' ||
        uri.queryParameters['version'] != '1') {
      throw const FormatException('Este QR no es de GamePadroid.');
    }
    final host = uri.queryParameters['host'] ?? '';
    final address = InternetAddress.tryParse(host);
    final port = int.tryParse(uri.queryParameters['port'] ?? '');
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        address.isLoopback ||
        address.isMulticast ||
        address.address == '0.0.0.0' ||
        address.address == '255.255.255.255' ||
        port == null ||
        port < 1 ||
        port > 65535) {
      throw const FormatException(
        'El QR contiene una dirección o puerto inválidos.',
      );
    }
    return PairingAddress(host, port);
  }
}
