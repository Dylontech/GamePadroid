import 'package:flutter/material.dart';
import 'package:gamepadroid/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepadroid/gamepad.dart';
import 'package:gamepadroid/guide.dart';

void mockSettings(
  Map<String, Object> settings, {
  void Function()? openWebsite,
}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(settingsStorage, (call) async {
    if (call.method == 'load') return settings;
    if (call.method == 'openWebsite') {
      openWebsite?.call();
    } else {
      settings[call.method] = call.arguments as Object;
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(settingsStorage, null));
}

// The test renderer cannot load the Android sparkle shader.
Widget testApp({PadSender? sender}) => MaterialApp(
  theme: ThemeData.dark().copyWith(splashFactory: NoSplash.splashFactory),
  home: ControllerPage(sender: sender),
);
