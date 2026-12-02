# GamePadroid Android

Mando virtual por Wi-Fi para el receptor GamePadroid de PC.

## Conectar por QR

En el PC inicia el receptor actualizado y muestra el QR de la dirección Wi-Fi
o Ethernet. En Android pulsa **ESCANEAR QR**, permite el acceso a la cámara y
apunta al código. La app conecta y muestra **MANDO 1**, **MANDO 2**, etc. cuando
el PC confirma la conexión. Hasta cuatro teléfonos pueden escanear el mismo QR
y jugar con mandos independientes. Ambos dispositivos deben estar en la misma
red; el juego debe admitir varios jugadores locales.

Si no tienes cámara o no quieres conceder permiso, escribe la IP y el puerto
manualmente. Para escanear se usa `mobile_scanner` con lector incluido en el APK.
No se suben imágenes ni se necesita un servicio externo para leer el QR.

## Personalizar controles

En **Ajustes → Apariencia del control** puedes elegir **Xbox**, **Minimalista**,
**Apple**, **PlayStation** o el estilo **Arcade** original. El cambio se aplica
al momento y se guarda en Android. PlayStation muestra ×, ○, □, △ y L1/L2/R1/R2;
las funciones y la distribución personalizada de los controles se conservan.

1. Conecta al PC o pulsa **PROBAR** para usar el modo de prueba.
2. Abre **Ajustes** (engranaje) y pulsa **EDITAR CONTROLES**.
3. Toca y arrastra un botón o stick para moverlo. Usa **Tamaño** para ajustar
   el control seleccionado entre el 60 % y el 160 % de su tamaño original.
4. Pulsa **GUARDAR** para conservar la distribución al cerrar la aplicación.

**CANCELAR** descarta los cambios de esa edición. El icono de restaurar recupera
la distribución original; pulsa **GUARDAR** para conservarla.
Durante la edición se envía el mando en neutro y los gestos no activan botones.
Los controles permanecen dentro del área del mando y se escalan con la pantalla.
Puedes llevarlos hasta ambos extremos laterales de la pantalla, respetando
el espacio seguro reservado por Android para la cámara y los bordes del sistema.
El guardado es local en Android; desinstalar la app o borrar sus datos elimina
la distribución guardada.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
