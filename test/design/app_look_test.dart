import 'dart:ui' show PointerDeviceKind, Tristate;

import 'package:family_todo/design/focus_ring.dart';
import 'package:family_todo/design/rows.dart';
import 'package:family_todo/design/tokens.dart';
import 'package:family_todo/main.dart';
import 'package:family_todo/st1/sample_list.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
      find.descendant(
        of: find.byType(RowCard).last,
        matching: find.text('Oat milk'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^New Year dinner, ')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ListHeader>(find.byType(ListHeader)).colour,
      ListColour.plum,
    );
  });

  group('DS-15: the line beside the details', () {
    Finder line() => find.bySemanticsLabel('Width of task details');
    double details(WidgetTester tester) =>
        tester.view.physicalSize.width -
        tester.getRect(find.byType(ListHeader)).right -
        1;

    testWidgets('can be dragged, within limits', (tester) async {
      await start(tester, const Size(1280, 800));
      expect(details(tester), PaneWidth.details);
      final mouse = await tester.startGesture(
        tester.getCenter(line()),
        kind: PointerDeviceKind.mouse,
      );
      Future<void> moveBy(double by) async {
        await mouse.moveBy(Offset(by, 0));
        await tester.pumpAndSettle();
      }

      await moveBy(-50);
      await moveBy(-50);
      expect(details(tester), closeTo(PaneWidth.details + 100, 1));
      await moveBy(-900);
      expect(
        tester.getSize(find.byType(ListHeader)).width,
        PaneWidth.leastTasks,
      );
      // The line waits for the pointer to come back.
      await moveBy(900);
      expect(details(tester), closeTo(PaneWidth.details + 100, 1));
      await moveBy(900);
      expect(details(tester), PaneWidth.leastDetails);
      await mouse.up();

      await tester.tap(line());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(line());
      await tester.pumpAndSettle();
      expect(details(tester), PaneWidth.details);
    });

    testWidgets('works by keys and screen reader, and remembers', (
      tester,
    ) async {
      await start(tester, const Size(1600, 800));
      SemanticsData said() => tester.getSemantics(line()).getSemanticsData();
      for (
        var i = 0;
        said().flagsCollection.isFocused != Tristate.isTrue;
        i++
      ) {
        expect(i, lessThan(60));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(find.byKey(focusRingKey), findsOneWidget);
      expect(said().value, '348 pixels');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(details(tester), PaneWidth.details + 20);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(details(tester), PaneWidth.details);

      for (var i = 0; i < 20; i++) {
        tester.semantics.increase(
          find.semantics.byLabel('Width of task details'),
        );
        await tester.pumpAndSettle();
      }
      expect(details(tester), PaneWidth.details + 400);
      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(ListHeader)).width,
        PaneWidth.leastTasks,
      );
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(1600, 800);
      await tester.pumpAndSettle();
      expect(details(tester), PaneWidth.details + 400);
    });
  });

  testWidgets('a task keeps the keyboard focus when it is ticked', (
    tester,
  ) async {
    await start(tester, const Size(1280, 800));
    final box = find.bySemanticsLabel('Completed: Oat milk');
    bool focused() =>
        tester.getSemantics(box).getSemanticsData().flagsCollection.isFocused ==
        Tristate.isTrue;
    for (var i = 0; !focused(); i++) {
      expect(i, lessThan(30));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    for (final done in [true, false]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      final row = tester
          .widgetList<TaskRow>(find.byType(TaskRow))
          .singleWhere((row) => row.title == 'Oat milk');
      expect(row.done, done);
      expect(focused(), isTrue);
    }
  });

  testWidgets('a finished task is not overdue', (tester) async {
    await start(tester, const Size(1280, 800));
    await tester.tap(find.bySemanticsLabel(RegExp('^Tasks, 4 ')));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Overdue, yesterday'), findsNothing);
    expect(
      find.bySemanticsLabel('Return library books, completed, due Tue, Jan 5'),
      findsOneWidget,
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
