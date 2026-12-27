import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/control_layout.dart';
import 'package:gamepadroid/profiles.dart';
import 'settings_mock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? layout, profiles;
  var failing = false;

  setUp(() {
    mockSettings({'introComplete': true});
    layout = profiles = null;
    failing = false;
    messenger.setMockMethodCallHandler(layoutStorage, (call) async {
      if (call.method == 'load') return layout;
      layout = call.arguments as String;
      return null;
    });
    messenger.setMockMethodCallHandler(profileStorage, (call) async {
      if (failing) throw PlatformException(code: 'FAILED');
      if (call.method == 'load') return profiles;
      profiles = call.arguments as String;
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(layoutStorage, null);
    messenger.setMockMethodCallHandler(profileStorage, null);
  });

  void resize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String text) =>
      tap(tester, find.text(text));

  Future<void> saveAs(WidgetTester tester, String name) async {
    await press(tester, 'GUARDAR ACTUAL');
    await tester.enterText(find.byType(TextField), name);
    await press(tester, 'GUARDAR');
  }

  Future<void> choose(WidgetTester tester, String name, String action) async {
    await tap(tester, find.byTooltip('Opciones de $name'));
    await press(tester, action);
  }

  Rect button(WidgetTester tester) =>
      tester.getRect(find.byKey(const ValueKey('A')));

  Future<void> moveButton(WidgetTester tester, Offset offset) async {
    await press(tester, 'EDITAR CONTROLES');
    await tester.drag(find.byKey(const ValueKey('A')), offset);
    await tester.pumpAndSettle();
    await press(tester, 'GUARDAR');
    await tap(tester, find.byTooltip('Ajustes'));
  }

  for (final original in [false, true]) {
    testWidgets('Profiles restore exact positions (original view: $original)', (
      tester,
    ) async {
      resize(tester, const Size(800, 360));
      mockSettings({'introComplete': true, 'originalView': original});
      await launch(tester);
      await moveButton(tester, const Offset(-61.3, -23.7));
      final shooter = button(tester);
      final exact = layout;
      await press(tester, 'MIS CONFIGURACIONES');
      await saveAs(tester, 'Shooter');
      expect(find.text('En uso'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Twice, because opening the same profile again must also work.
      for (var i = 0; i < 2; i++) {
        await moveButton(tester, const Offset(40, 30));
        expect(button(tester), isNot(shooter));
        await press(tester, 'MIS CONFIGURACIONES');
        expect(find.text('En uso'), findsNothing);
        await press(tester, 'Shooter');
        expect(find.text('AJUSTES'), findsOneWidget);
        expect(button(tester), shooter);
        expect(layout, exact);
      }
      await launch(tester);
      expect(button(tester), shooter);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Default controls can be saved before any edit', (tester) async {
    await launch(tester);
    final initial = button(tester);
    await press(tester, 'MIS CONFIGURACIONES');
    await saveAs(tester, 'Normal');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await moveButton(tester, const Offset(-60, -20));
    await press(tester, 'MIS CONFIGURACIONES');
    await press(tester, 'Normal');
    expect(button(tester), initial);
    expect(find.byKey(const ValueKey('ESPECIAL 1')), findsNothing);
  });

  testWidgets('Names are validated; replace, rename and delete persist', (
    tester,
  ) async {
    profiles = jsonEncode({'Carreras': '{}', 'Otro': '{}'});
    layout = jsonEncode({
      'A': [500, 100, 1.5],
    });
    await launch(tester);
    await press(tester, 'MIS CONFIGURACIONES');
    await saveAs(tester, '  ');
    expect(find.text('Escribe un nombre.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' carreras ');
    await press(tester, 'GUARDAR');
    expect(find.textContaining('Ya existe'), findsOneWidget);
    await press(tester, 'CANCELAR');

    await choose(tester, 'Carreras', 'Reemplazar con los actuales');
    await press(tester, 'CANCELAR');
    expect(jsonDecode(profiles!)['Carreras'], '{}');
    await choose(tester, 'Carreras', 'Reemplazar con los actuales');
    await press(tester, 'REEMPLAZAR');
    expect(jsonDecode(profiles!)['Carreras'], layout);

    await choose(tester, 'Carreras', 'Cambiar nombre');
    await tester.enterText(find.byType(TextField), 'Rally');
    await press(tester, 'GUARDAR');
    expect(jsonDecode(profiles!), {'Rally': layout, 'Otro': '{}'});

    await choose(tester, 'Rally', 'Eliminar');
    await press(tester, 'ELIMINAR');
    expect(jsonDecode(profiles!), {'Otro': '{}'});
  });

  testWidgets('Storage failures and damaged profiles keep the controls', (
    tester,
  ) async {
    profiles = jsonEncode({'Rota': '{broken'});
    await launch(tester);
    failing = true;
    await press(tester, 'MIS CONFIGURACIONES');
    await tap(tester, find.text('GUARDAR ACTUAL'));
    expect(find.byType(TextField), findsNothing);
    failing = false;
    await press(tester, 'REINTENTAR');
    await press(tester, 'Rota');
    expect(find.textContaining('está dañada'), findsOneWidget);
    expect(layout, isNull);
    failing = true;
    await saveAs(tester, 'Nueva');
    expect(find.textContaining('No se pudo guardar'), findsOneWidget);
    expect(find.text('Nueva'), findsNothing);
  });

  testWidgets('Main settings are visible at once on a landscape phone', (
    tester,
  ) async {
    resize(tester, const Size(740, 340));
    await launch(tester);
    for (final label in [
      'ESCANEAR QR',
      'CONECTAR →',
      'EDITAR CONTROLES',
      'MIS CONFIGURACIONES',
    ]) {
      expect(tester.getRect(find.text(label)).bottom, lessThan(340));
    }
    for (final size in const [Size(568, 320), Size(1200, 500)]) {
      resize(tester, size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
