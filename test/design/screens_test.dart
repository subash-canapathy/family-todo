import 'package:family_todo/design/gallery.dart';
import 'package:family_todo/st1/st1_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../st1/support.dart';
import 'screen_checks.dart';

/// Every screen of the app. Add a new one here.
void main() {
  checkScreen('the test app', () => St1Screen(lists: sampleLists()));

  checkScreen(
    'the test app with a finished list',
    () => St1Screen(lists: sampleLists()),
    open: (tester) async {
      await tester.tap(find.bySemanticsLabel(RegExp('^Tasks, 4 ')));
      await tester.pumpAndSettle();
    },
  );

  checkScreen('the page with every control', () => const DesignGallery());

  checkScreen(
    'a dialog',
    () => const DesignGallery(),
    open: (tester) async {
      final button = find.text('Delete list');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Delete New Year dinner?'), findsOneWidget);
    },
  );
}
