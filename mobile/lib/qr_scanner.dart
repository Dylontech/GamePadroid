import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'pairing.dart';

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});
  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  bool finished = false;
  String? error;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Escanea el QR del PC')),
    body: Stack(
      children: [
        MobileScanner(
          onDetect: (capture) {
            if (finished) return;
            for (final barcode in capture.barcodes) {
              final value = barcode.rawValue;
              if (value == null) continue;
              try {
                final address = PairingAddress.parse(value);
                finished = true;
                Navigator.of(context).pop(address);
                return;
              } on FormatException catch (e) {
                setState(() => error = e.message);
              }
            }
          },
          errorBuilder: (context, error) => const Center(
            child: Text(
              'No se pudo abrir la cámara. Permite el acceso en los ajustes de Android\n'
              'o vuelve atrás y escribe la IP del PC.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 12,
          child: ColoredBox(
            color: Colors.black87,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                error ?? 'Teléfono y PC deben estar en la misma red Wi-Fi.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
