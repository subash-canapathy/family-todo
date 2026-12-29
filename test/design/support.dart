import 'dart:io';
import 'dart:math';

import 'package:family_todo/design/focus_ring.dart';
import 'package:family_todo/design/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Tests draw every letter as a box unless the real fonts are loaded.
Future<void> loadAppFonts() async {
  ByteData file(String name) =>
      ByteData.sublistView(File('assets/fonts/$name.ttf').readAsBytesSync());
  final text = FontLoader(appFont);
  for (final style in ['Regular', 'Italic', 'SemiBold', 'Bold', 'BoldItalic']) {
    text.addFont(Future.value(file('AtkinsonHyperlegibleNext-$style')));
  }
  await text.load();
  final icons = FontLoader('FamilyToDoIcons')
    ..addFont(Future.value(file('FamilyToDoIcons')));
  await icons.load();
}

Future<void> showInApp(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(1280, 800),
  double text = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher
    ..textScaleFactorTestValue = text
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(
      // The themes are made once, with the system of the first test.
      theme: lightTheme.copyWith(platform: defaultTargetPlatform),
      darkTheme: darkTheme.copyWith(platform: defaultTargetPlatform),
      builder: AppTabOrder.around,
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

double contrast(Color a, Color b) {
  final light = [a.computeLuminance(), b.computeLuminance()];
  return (light.reduce(max) + 0.05) / (light.reduce(min) + 0.05);
}
