import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/help.dart';
import 'settings_mock.dart';

void main() {
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String text) async {
    final target = find.text(text);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('Only finishing the guide skips it on subsequent launches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(740, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = <String, bool>{};
    var opened = false;
    mockSettings(settings, openWebsite: () => opened = true);
    await launch(tester);
    expect(find.textContaining('Windows o Linux'), findsOneWidget);
    await press(tester, 'www.dylontech.com');
    expect(opened, isTrue);
    await press(tester, 'CONTINUAR');
    expect(find.text('Términos y condiciones'), findsOneWidget);
    expect(settings, isEmpty);
    await launch(tester);
    await press(tester, 'CONTINUAR');
    await press(tester, 'ATRÁS');
    await press(tester, 'CONTINUAR');
    await press(tester, 'ACEPTAR Y ENTRAR');
    expect(find.text('AJUSTES'), findsOneWidget);
    expect(settings['introComplete'], isTrue);
    await launch(tester);
    expect(find.text('AJUSTES'), findsOneWidget);
    for (final label in ['Bienvenida', 'Términos y condiciones']) {
      await press(tester, label);
      expect(find.text('ACEPTAR Y ENTRAR'), findsNothing);
      await press(tester, 'VOLVER A AJUSTES');
      expect(find.text('AJUSTES'), findsOneWidget);
    }
    expect(settings, {'introComplete': true});
  });

  testWidgets('Help opens from settings and every topic expands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    mockSettings({'introComplete': true});
    await launch(tester);
    await press(tester, 'Ayuda');
    for (final topic in helpTopics) {
      await tester.scrollUntilVisible(
        find.text(topic.title),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(topic.body), findsNothing);
      await press(tester, topic.title);
      expect(find.text(topic.body), findsOneWidget);
      await press(tester, topic.title);
    }
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('AJUSTES'), findsOneWidget);
  });

  testWidgets('Original view is optional, persistent and reversible', (
    tester,
  ) async {
    final settings = {'introComplete': true};
    mockSettings(settings);
    await launch(tester);
    expect(find.text('POCKET ARCADE'), findsNothing);
    await press(tester, 'Vista original');
    expect(settings['originalView'], isTrue);
    await launch(tester);
    await press(tester, 'PROBAR');
    expect(find.text('POCKET ARCADE'), findsOneWidget);
    expect(find.textContaining('WIFI / UDP'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await press(tester, 'Vista original');
    expect(settings['originalView'], isFalse);
    await press(tester, 'PROBAR');
    expect(find.text('POCKET ARCADE'), findsNothing);
    expect(find.textContaining('WIFI / UDP'), findsNothing);
  });
}
