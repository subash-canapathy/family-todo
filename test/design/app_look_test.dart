import 'package:family_todo/design/rows.dart';
import 'package:family_todo/design/tokens.dart';
import 'package:family_todo/main.dart';
import 'package:family_todo/st1/sample_list.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../st1/support.dart';
import 'support.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> start(WidgetTester tester, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(FamilyToDoApp(lists: sampleLists()));
    await tester.pumpAndSettle();
  }

  AppColours colours(WidgetTester tester) =>
      AppColours.of(tester.element(find.byType(ListHeader)));

  testWidgets(
    'DS-3: the app follows the system while open, and keeps its place',
    (tester) async {
      await start(tester, const Size(1280, 800));
      await tester.tap(find.bySemanticsLabel(RegExp('^New Year dinner, ')));
      await tester.pumpAndSettle();
      expect(colours(tester), AppColours.light);
      expectReadable(tester);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(colours(tester), AppColours.dark);
      expectReadable(tester);
      expect(
        tester.widget<ListHeader>(find.byType(ListHeader)).title,
        'New Year dinner',
      );
    },
  );

  testWidgets('DS-9: panes, colours and counts', (tester) async {
    await start(tester, const Size(1280, 800));
    final header = tester.getRect(find.byType(ListHeader));
    expect(header.left, closeTo(PaneWidth.lists, 1));
    expect(1280 - header.right, closeTo(PaneWidth.details, 1));
    expect(
      tester.widget<ListHeader>(find.byType(ListHeader)).colour,
      ListColour.leaf,
    );

    SidebarRow groceries() => tester
        .widgetList<SidebarRow>(find.byType(SidebarRow))
        .singleWhere((row) => row.title == 'Groceries');
    expect((groceries().count, groceries().selected), (4, true));
    expect(groceries().emoji, '🛒');
    await tester.tap(find.bySemanticsLabel('Completed: Oat milk'));
    await tester.pumpAndSettle();
    expect(groceries().count, 3);
    expect(
      tester.getTopLeft(find.text('Oat milk')).dy,
      greaterThan(tester.getTopLeft(find.text('Completed')).dy),
    );
  });

  testWidgets('DS-6: the page with every control opens and closes', (
    tester,
  ) async {
    await start(tester, const Size(1280, 800));
    await tester.tap(find.text('Design system'));
    await tester.pumpAndSettle();
    expect(find.text('Icons: Lucide'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Icons: Lucide'), findsNothing);
  });

  test('dates in the detail line', () {
    final today = DateTime(2027, 3, 14); // The clocks change this day.
    String label(int day) => dueLabel(DateTime(2027, 3, day), today);
    expect(
      [label(12), label(13), label(14), label(15), label(16)],
      [
        'Overdue, Mar 12',
        'Overdue, yesterday',
        'Today',
        'Tomorrow',
        'Tue, Mar 16',
      ],
    );
  });
}
