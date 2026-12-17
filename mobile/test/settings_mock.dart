import 'package:flutter/material.dart';
import 'package:gamepadroid/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/guide.dart';

void mockSettings(Map<String, bool> settings, {void Function()? openWebsite}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(settingsStorage, (call) async {
    if (call.method == 'load') return settings;
    if (call.method == 'openWebsite') {
      openWebsite?.call();
    } else {
      settings[call.method] = call.arguments as bool;
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(settingsStorage, null));
}

// The test renderer cannot load the Android sparkle shader.
Widget testApp() => MaterialApp(
  theme: ThemeData.dark().copyWith(splashFactory: NoSplash.splashFactory),
  home: const ControllerPage(),
);
