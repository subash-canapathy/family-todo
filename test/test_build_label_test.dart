import 'package:family_todo/main.dart';
import 'package:family_todo/test_build_label.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'st1/support.dart';

void main() {
  final label = find.text('Sample data only');

  testWidgets(
    'the app says so on its first page, on others and with a dialog',
    (tester) async {
      await tester.pumpWidget(FamilyToDoApp(lists: sampleLists()));
      expect(label.hitTestable(), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (context) => const Scaffold(body: Text('Another page')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Another page'), findsOneWidget);
      expect(label.hitTestable(), findsOneWidget);

      showDialog<void>(
        context: navigator.context,
        builder: (context) => const AlertDialog(title: Text('A dialog')),
      );
      await tester.pumpAndSettle();
      expect(find.text('A dialog'), findsOneWidget);
      expect(label.hitTestable(), findsOneWidget);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'readable on a small phone with 200% text, ${brightness.name}',
      (tester) async {
        final semantics = tester.ensureSemantics();
        tester.view
          ..physicalSize = const Size(360, 740)
          ..devicePixelRatio = 1
          ..padding = const FakeViewPadding(top: 30);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        late EdgeInsets inside;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: TestBuildLabel.around,
            home: Builder(
              builder: (context) {
                inside = MediaQuery.paddingOf(context);
                return const Scaffold(body: Text('A page'));
              },
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final place = tester.getRect(label);
        expect(place.top, greaterThanOrEqualTo(30), reason: 'below the camera');
        expect(place.left, greaterThanOrEqualTo(0));
        expect(place.right, lessThanOrEqualTo(360));
        expect(
          tester.getTopLeft(find.text('A page')).dy,
          greaterThan(place.bottom),
        );
        expect(
          SystemChrome.latestStyle?.statusBarIconBrightness,
          brightness == Brightness.light ? Brightness.dark : Brightness.light,
          reason: 'the clock and battery can be read on the label',
        );
        expect(
          inside.top,
          0,
          reason: 'the label already leaves room at the top',
        );
        expect(find.semantics.byLabel('Sample data only'), findsOne);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantics.dispose();
      },
    );
  }
}
