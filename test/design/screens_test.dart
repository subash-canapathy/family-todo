import 'package:family_todo/design/gallery.dart';
import 'package:family_todo/design/tokens.dart';
import 'package:family_todo/shell/app_shell.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../st1/support.dart';
import 'screen_checks.dart';

/// Every screen of the app. Add a new one here.
void main() {
  AppShell shell() => AppShell(lists: sampleLists());

  bool onePage(WidgetTester tester) =>
      AppLayout.of(tester.element(find.byType(AppShell))) == AppLayout.onePage;

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  checkScreen('a list', shell);

  checkScreen(
    'a list with an overdue task, chosen in Lists',
    shell,
    open: (tester) async {
      if (onePage(tester)) {
        await tap(tester, find.bySemanticsLabel('Back to lists'));
      }
      await tap(tester, find.bySemanticsLabel(RegExp('^Tasks, 4 ')));
    },
  );

  checkScreen(
    'a list with the details of a task',
    shell,
    open: (tester) async {
      await tap(tester, find.bySemanticsLabel(RegExp('^Birthday cake')));
      expect(find.bySemanticsLabel('Pick it up'), findsOneWidget);
    },
  );

  checkScreen(
    'Lists on a phone, or without the sidebar',
    shell,
    open: (tester) async {
      if (onePage(tester)) {
        return tap(tester, find.bySemanticsLabel('Back to lists'));
      }
      final command = defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.meta
          : LogicalKeyboardKey.control;
      await tester.sendKeyDownEvent(command);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(command);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Show lists'), findsOneWidget);
    },
  );

  checkScreen('the page with every control', () => const DesignGallery());

  checkScreen(
    'a dialog',
    () => const DesignGallery(),
    open: (tester) async {
      await tap(tester, find.text('Delete list'));
      expect(find.text('Delete New Year dinner?'), findsOneWidget);
    },
  );
}
