# GamePadroid Android

Mando virtual por Wi-Fi para el receptor GamePadroid de PC.

## Primera apertura

La bienvenida incluye un enlace a [DylonTech](https://www.dylontech.com/)
para obtener el receptor de Windows o Linux. Pulsa **CONTINUAR** para leer los
términos y **ACEPTAR Y ENTRAR** para ir a Ajustes. La app recuerda este paso
en el teléfono. Puedes volver a consultar **Bienvenida** y **Términos y
condiciones** desde Ajustes sin repetir la aceptación.

## Conectar por QR

En el PC inicia el receptor actualizado y muestra el QR de la dirección Wi-Fi
o Ethernet. En Android pulsa **ESCANEAR QR**, permite el acceso a la cámara y
apunta al código. La app conecta y muestra **MANDO 1**, **MANDO 2**, etc. cuando
el PC confirma la conexión. Hasta cuatro teléfonos pueden escanear el mismo QR
y jugar con mandos independientes. Ambos dispositivos deben estar en la misma
red; el juego debe admitir varios jugadores locales.

La app recuerda la última IP y el último puerto que funcionaron. Si sales de la
app mientras estás conectado, al volver se reconecta sola.

Si no tienes cámara o no quieres conceder permiso, escribe la IP y el puerto
manualmente. Para escanear se usa `mobile_scanner` con lector incluido en el APK.
No se suben imágenes ni se necesita un servicio externo para leer el QR.

## Preparar una versión Release

Release requiere una clave propia y no usa la clave de depuración. Genera el
keystore fuera del repositorio con `keytool`, por ejemplo:

```sh
mkdir -p "$HOME/.keys"
keytool -genkey -v -keystore "$HOME/.keys/gamepadroid-upload.jks" \
  -keyalg RSA -keysize 2048 -validity 10000 -alias gamepadroid
```

Guarda en `android/key.properties` las propiedades `storeFile` (ruta absoluta
al keystore), `storePassword`, `keyAlias` y `keyPassword`. No compartas ni
commitees ese archivo o el keystore: están excluidos por `.gitignore`; limita
el acceso a ambos y conserva una copia de seguridad segura de la clave. Los
builds `--release` fallarán con un error claro si faltan las credenciales o el
keystore, en vez de producir una versión firmada con la clave debug.

La app conecta por UDP directamente a la dirección y el puerto del QR. No
descubre dispositivos por multidifusión, así que no requiere
`CHANGE_WIFI_MULTICAST_STATE` ni `MulticastLock`.

## Personalizar controles

En **Ajustes → Apariencia del control** puedes elegir **Xbox**, **Minimalista**,
**Apple**, **PlayStation** o el estilo **Arcade** original. El cambio se aplica
al momento y se guarda en Android. PlayStation muestra ×, ○, □, △ y L1/L2/R1/R2;
las funciones y la distribución personalizada de los controles se conservan.

1. Conecta al PC o pulsa **PROBAR** para usar el modo de prueba.
2. Abre **Ajustes** (engranaje) y pulsa **EDITAR CONTROLES**.
3. Toca y arrastra un botón o stick para moverlo. Usa **Tamaño** para ajustar
   el control seleccionado entre el 60 % y el 400 % de su tamaño original
   (los sticks hasta el 175 % y la cruceta hasta el 165 %, lo que cabe en pantalla).
4. En **Sticks y cruceta**, ajusta la sensibilidad izquierda y derecha por
   separado (50 % a 200 %). El 100 % conserva la respuesta original. Una
   sensibilidad menor da más precisión cerca del centro sin perder el alcance
   máximo. Activa **Usar cruceta en lugar de flechas** para deslizar el dedo
   entre ocho direcciones, incluidas las diagonales. Pulsa **LISTO**. La
   cruceta se mueve y cambia de tamaño como una sola pieza; al volver a las
   flechas se recuperan sus posiciones.
5. Selecciona un botón y toca el icono de formas para elegir esquinas rectas,
   redondeadas, círculo (cápsula en botones alargados) o **Del tema**.
6. El icono del ojo oculta o muestra el control seleccionado. Los ocultos
   aparecen atenuados solo al editar. Si alguno queda debajo de otro, abre
   el menú **Tamaño** para seleccionarlo por nombre.
7. Pulsa **GUARDAR** para conservar los cambios al cerrar la aplicación.

**CANCELAR** descarta los cambios de esa edición. El icono de restaurar recupera
la distribución, las formas, la visibilidad, las flechas y la sensibilidad
originales; pulsa **GUARDAR** para conservarlas.
Durante la edición se envía el mando en neutro y los gestos no activan botones.
Por defecto puedes mover los controles hasta los cuatro bordes del área segura
de Android. La barra de edición se oculta al arrastrar. Si tapa un control,
pulsa la flecha para pasarla al otro extremo. Al jugar, el engranaje de
**Ajustes** busca un espacio libre entre los controles.

Activa **Ajustes → Vista original** para recuperar las barras superior e
inferior. Desactívala para volver a pantalla completa. Ambas vistas comparten
la distribución de los controles y la app recuerda la vista elegida.

### Una configuración para cada juego

1. Coloca los controles en **EDITAR CONTROLES** y pulsa **GUARDAR**.
2. Abre **Ajustes → MIS CONFIGURACIONES**, pulsa **GUARDAR ACTUAL** y escribe un
   nombre, por ejemplo el del juego.
3. Toca una configuración de la lista para recuperarla. Se restauran posiciones,
   tamaños, formas, iconos, visibilidad, acciones especiales y sensibilidad.

Abrir una configuración sustituye los controles en uso; guárdalos antes si
quieres conservarlos. Los cambios posteriores no alteran la configuración
guardada: usa **⋮ → Reemplazar con los actuales** para actualizarla. En ese menú
también puedes cambiarle el nombre o eliminarla. La apariencia (Xbox,
PlayStation…) es común a todas.

El guardado es local en Android; desinstalar la app o borrar sus datos elimina
la distribución y las configuraciones guardadas.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
