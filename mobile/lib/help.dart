import 'package:flutter/material.dart';

/// Add an entry here to show another topic in Ajustes → Ayuda.
const helpTopics = [
  (
    icon: Icons.people_outline,
    title: 'El juego crea dos jugadores o el stick no responde',
    body:
        'Suele ser Steam Input, que convierte el mando en teclado o lo duplica.\n\n'
        '1. Cierra el juego.\n'
        '2. En Steam, haz clic derecho en el juego → Propiedades → Mando.\n'
        '3. Elige «Desactivar Steam Input».\n'
        '4. Conecta el teléfono y después abre el juego.\n\n'
        'Hazlo solo en los juegos que fallen: otros necesitan Steam Input para reconocer el mando.',
  ),
  (
    icon: Icons.wifi_off,
    title: 'El PC no responde',
    body:
        '• Comprueba que el receptor esté iniciado en el PC.\n'
        '• Conecta el teléfono y el PC a la misma red. Las redes de invitados suelen bloquear la conexión.\n'
        '• Permite GamePadroid en el firewall del PC para redes privadas.\n'
        '• Si el PC tiene varias redes, elige en el receptor la IP de tu Wi-Fi o Ethernet y vuelve a escanear el QR.',
  ),
  (
    icon: Icons.usb_off,
    title: 'El PC no pudo crear el mando',
    body:
        'Windows: instala el controlador ViGEmBus y reinicia el receptor.\n\n'
        'Linux: ejecuta «bash prepare-linux.sh», incluido junto al AppImage. Después cierra sesión y vuelve a entrar.',
  ),
  (
    icon: Icons.sports_esports_outlined,
    title: 'Conecta, pero el juego no detecta el mando',
    body:
        '• Conecta el teléfono antes de abrir el juego y espera a ver MANDO 1.\n'
        '• En el receptor, deja «Mando virtual» en Automático. «Solo diagnóstico» no crea ningún mando.\n'
        '• Si es un juego de Steam, prueba a cambiar la opción de Steam Input en Propiedades → Mando.',
  ),
  (
    icon: Icons.sync_problem,
    title: 'El mando se desconecta durante la partida',
    body:
        'Al salir de la app o abrir Ajustes, el mando se desconecta. Si pasan unos 10 segundos, el PC lo elimina y el juego puede tomarlo como un jugador nuevo al volver.\n\n'
        'Si saliste de la app, se reconecta sola al regresar. Si abriste Ajustes, pulsa CONECTAR.',
  ),
  (
    icon: Icons.group_add_outlined,
    title: 'Jugar con varios teléfonos',
    body:
        'Escanea el mismo QR en cada teléfono, hasta un máximo de cuatro. El juego debe admitir varios jugadores locales y puede ordenar los mandos de otra forma.\n\n'
        'Si el PC ya tiene cuatro mandos, desconecta uno y espera unos 10 segundos.',
  ),
  (
    icon: Icons.open_with,
    title: 'Mover, agrandar u ocultar botones',
    body:
        'En Ajustes, pulsa EDITAR CONTROLES. Arrastra un control para moverlo y usa la barra de tamaño para agrandarlo: los botones llegan al 400 %.\n\n'
        'Si un control queda tapado, elígelo en la lista «Tamaño». El ojo lo oculta o lo muestra. Pulsa GUARDAR al terminar.',
  ),
  (
    icon: Icons.bookmarks_outlined,
    title: 'Guardar los controles de cada juego',
    body:
        'Coloca los controles en EDITAR CONTROLES y pulsa GUARDAR. Después, en Ajustes → MIS CONFIGURACIONES, pulsa GUARDAR ACTUAL y escribe el nombre del juego.\n\n'
        'Toca una configuración para recuperar sus posiciones, tamaños, formas y sensibilidad. Abrirla cambia los controles que usas ahora: guárdalos antes si quieres conservarlos.\n\n'
        'Si después mueves algo, elige «Reemplazar con los actuales» en el menú ⋮ para actualizarla.',
  ),
  (
    icon: Icons.my_location,
    title: 'Apuntar arrastrando el dedo',
    body:
        'En EDITAR CONTROLES → Sticks y cruceta, activa «Drag to look» para mover la mira desde la mitad derecha de la pantalla. Sustituye al stick derecho y los botones siguen funcionando encima.\n\n'
        'Ahí también puedes ajustar la sensibilidad.',
  ),
];

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ayuda')),
    body: SafeArea(
      child: Center(
        child: SizedBox(
          width: 640,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              for (final topic in helpTopics)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    leading: Icon(topic.icon),
                    title: Text(topic.title),
                    shape: const Border(),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(topic.body, style: const TextStyle(height: 1.35)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
