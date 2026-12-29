import 'package:family_todo/main.dart';
import 'package:family_todo/probe/probe.dart';
import 'package:family_todo/probe/probe_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../st1/support.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> open(WidgetTester tester) =>
      tester.pumpWidget(MaterialApp(home: ProbePage(probe: Probe())));

  Future<void> press(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  testWidgets('the test app has a button to the system checks', (tester) async {
    await tester.pumpWidget(FamilyToDoApp(lists: sampleLists()));
    await tester.ensureVisible(find.text('System checks'));
    await tester.pumpAndSettle();
    await press(tester, 'System checks');
    expect(find.byType(ProbePage), findsOneWidget);
  });

  testWidgets('the saved secret is the one read back', (tester) async {
    await open(tester);
    await press(tester, 'Read the secret');
    expect(find.text('read from safe store: nothing there'), findsOneWidget);
    await press(tester, 'Save a made-up secret');
    await press(tester, 'Read the secret');
    expect(find.textContaining('made-up-'), findsNWidgets(2));
  });

  testWidgets('without notifications it stops before the window is closed', (
    tester,
  ) async {
    await open(tester); // the app has no settings for notifications on Linux
    await press(tester, 'Notify in 20 seconds');
    expect(find.textContaining('could not start'), findsOneWidget);
    expect(find.textContaining('close the window now'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a Mac tries both keychains', (tester) async {
    await open(tester);
    await press(tester, 'Save a made-up secret');
    expect(find.textContaining('saved in login keychain'), findsOneWidget);
    expect(find.textContaining('saved in data protection'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets("Android's answer or refusal is shown", (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      Probe.channel,
      (call) async => switch (call.method) {
        'setAlarm' => 'answer after ${call.arguments} s',
        _ => throw PlatformException(code: 'error', message: 'refused'),
      },
    );
    await open(tester);
    await press(tester, 'Set an alarm in 60 seconds');
    expect(find.text('answer after 60 s'), findsOneWidget);
    await press(tester, 'Add the widget');
    expect(find.text('addWidget failed: refused'), findsOneWidget);
    expect(find.text('Notify in 20 seconds'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
