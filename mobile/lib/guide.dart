import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const settingsStorage = MethodChannel('gamepadroid/settings');

enum GuideSection { welcome, terms }

class GuidePage extends StatelessWidget {
  const GuidePage({
    super.key,
    required this.section,
    this.onContinue,
    this.onBack,
    this.saving = false,
  });

  final GuideSection section;
  final VoidCallback? onContinue;
  final VoidCallback? onBack;
  final bool saving;

  Future<void> openWebsite(BuildContext context) async {
    try {
      await settingsStorage.invokeMethod<void>('openWebsite');
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo abrir el navegador. Visita www.dylontech.com en tu PC.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final welcome = section == GuideSection.welcome;
    final review = onContinue == null;
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) onBack?.call();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              key: ValueKey(section),
              padding: const EdgeInsets.all(16),
              child: Container(
                width: 640,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border.all(color: colors.primary, width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          welcome
                              ? Icons.videogame_asset
                              : Icons.article_outlined,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'GAMEPADROID',
                          style: TextStyle(
                            color: colors.primary,
                            letterSpacing: 2,
                          ),
                        ),
                        const Spacer(),
                        if (!review) Text(welcome ? '1 / 2' : '2 / 2'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      welcome
                          ? '¡Bienvenido a GamePadroid!'
                          : 'Términos y condiciones',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (welcome) ...[
                      const Text(
                        'Usa tu teléfono como mando. En tu PC, descarga el receptor de GamePadroid para Windows o Linux en:',
                      ),
                      TextButton.icon(
                        onPressed: () => openWebsite(context),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('www.dylontech.com'),
                      ),
                      const Text(
                        'Abre el receptor y conecta ambos dispositivos a la misma red. En Ajustes, escanea el QR del PC o escribe su IP y puerto. También puedes probar los controles sin conectarte.',
                      ),
                    ] else
                      const Text(
                        'Usa GamePadroid solo con equipos que sean tuyos o que tengas permiso para controlar.\n\n'
                        'El mando envía las pulsaciones y movimientos al receptor por la red local sin cifrado. Usa una red de confianza y no expongas el receptor a Internet.\n\n'
                        'La cámara solo se usa para leer el QR en el dispositivo. Puedes conectarte manualmente sin dar ese permiso. La app guarda tus preferencias y la distribución en el teléfono.',
                        style: TextStyle(height: 1.35),
                      ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        spacing: 12,
                        children: [
                          if (onBack != null)
                            TextButton(
                              onPressed: saving ? null : onBack,
                              child: const Text('ATRÁS'),
                            ),
                          FilledButton(
                            onPressed: saving
                                ? null
                                : review
                                ? () => Navigator.pop(context)
                                : onContinue,
                            child: Text(
                              review
                                  ? 'VOLVER A AJUSTES'
                                  : welcome
                                  ? 'CONTINUAR'
                                  : 'ACEPTAR Y ENTRAR',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
