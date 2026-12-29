import 'dart:ui' show Tristate;

import 'package:family_todo/design/focus_ring.dart';
import 'package:family_todo/design/rows.dart';
import 'package:family_todo/design/tokens.dart';
import 'package:family_todo/shell/app_shell.dart';
import 'package:family_todo/shell/part.dart';
import 'package:family_todo/st1/note_editor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../design/screen_checks.dart';
import '../design/support.dart';
import '../st1/support.dart';

const _wide = Size(1280, 800);
const _middle = Size(900, 800);
const _phone = Size(360, 780);
const _cake = "Birthday cake for Priya's mum";

/// docs/evals/app-layout.md
void main() {
  Future<void> show(WidgetTester tester, Size size, {double text = 1}) =>
      showInApp(
        tester,
        AppShell(lists: sampleLists()),
        size: size,
        text: text,
      );

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  Finder row(String title) => find.bySemanticsLabel(RegExp('^$title, '));

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    LogicalKeyboardKey? hold,
  }) async {
    if (hold != null) await tester.sendKeyDownEvent(hold);
    await tester.sendKeyEvent(key);
    if (hold != null) await tester.sendKeyUpEvent(hold);
    await tester.pumpAndSettle();
  }

  List<String> parts(WidgetTester tester) => [
    for (final node in semanticsNodes(tester))
      if (node.getSemanticsData() case final data
          when data.role == SemanticsRole.region)
        data.label,
  ];

  String focused(WidgetTester tester) =>
      semanticsNodes(tester)
          .map((node) => node.getSemanticsData())
          .where((data) => data.flagsCollection.isFocused == Tristate.isTrue)
          .map((data) => data.label.split(',').first)
          .join(' + ');

  Future<void> tabTo(WidgetTester tester, String name) async {
    for (var i = 0; focused(tester) != name; i++) {
      expect(i, lessThan(30), reason: 'Tab never comes to $name');
      await press(tester, LogicalKeyboardKey.tab);
    }
  }

  /// Whether Back was left to the system, which closes the app.
  Future<bool> systemBack(WidgetTester tester) async {
    var left = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        left = left || call.method == 'SystemNavigator.pop';
        return null;
      },
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    return left;
  }

  group('AL-1: what is on screen', () {
    for (final (width, text, expected) in [
      (1100.0, 1.0, ['Lists', 'Groceries', 'Task details']),
      (1099.0, 1.0, ['Lists', 'Groceries', 'Task details']),
      (720.0, 1.0, ['Lists', 'Groceries', 'Task details']),
      (719.0, 1.0, ['Task details']),
      (360.0, 1.0, ['Task details']),
      (1439.0, 2.0, ['Task details']),
    ]) {
      testWidgets('$width px, text x$text', (tester) async {
        await show(tester, Size(width, 1000), text: text);
        final before = tester.getSize(find.byType(ListHeader)).width;
        await tap(tester, row(_cake));
        expect(parts(tester), expected);
        if (expected.length == 1) return;

        final tasks = tester.getRect(find.byType(ListHeader));
        final details = tester.getRect(find.byType(NoteEditor));
        if (width >= 1100) {
          expect(tasks.right, width - PaneWidth.details - 1);
          expect(details.left, greaterThan(tasks.right));
        } else {
          expect(tasks.width, before, reason: 'Details lie over Tasks');
          expect(tasks.right, width);
          expect(details.left, greaterThan(width - PaneWidth.details));
          expect(details.right, lessThan(width));
        }
      });
    }

    testWidgets('one page at a time on a phone', (tester) async {
      await show(tester, _phone);
      expect(parts(tester), ['Groceries']);
      await tap(tester, find.bySemanticsLabel('Back to lists'));
      expect(parts(tester), ['Lists']);
      await tap(tester, row('House'));
      expect(parts(tester), ['House']);
    });
  });

  testWidgets('AL-2: resizing keeps the place, the task and the text', (
    tester,
  ) async {
    await show(tester, const Size(1280, 400));
    await tap(tester, row('House'));
    final list = tester
        .state<ScrollableState>(
          find
              .ancestor(of: find.text('Pay the rent'), matching: _scrollable)
              .first,
        )
        .position;
    await tester.ensureVisible(find.text('Get the boiler serviced'));
    await tester.pumpAndSettle();
    list.jumpTo(list.pixels - 5);
    await tester.pumpAndSettle();
    final place = list.pixels;
    await tap(tester, find.text('Get the boiler serviced'));

    NoteEditorState editor() => tester.state(find.byType(NoteEditor));
    final first = editor();
    first.controller.replaceText(0, 0, 'Typed. ', null);
    first.controller.updateSelection(
      const TextSelection.collapsed(offset: 3),
      ChangeSource.local,
    );
    final note = first.controller.document.toPlainText();
    await tester.pumpAndSettle();

    for (final width in [900.0, 360.0, 800.0, 1280.0]) {
      await resize(tester, Size(width, 400));
      expect(parts(tester).last, 'Task details', reason: '$width px');
      expect(editor(), same(first), reason: 'the same editor at $width px');
      expect(editor().controller.document.toPlainText(), note);
      expect(editor().controller.selection.baseOffset, 3);
    }
    expect(list.pixels, place);
    expect(place, greaterThan(20));
    expect(tester.widget<ListHeader>(find.byType(ListHeader)).title, 'House');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('AL-2: the chosen width comes back', (tester) async {
    await show(tester, const Size(1600, 800));
    await tap(tester, row(_cake));
    double width() => 1600 - tester.getRect(find.byType(ListHeader)).right - 1;
    tester.semantics.increase(find.semantics.byLabel('Width of task details'));
    await tester.pumpAndSettle();
    expect(width(), PaneWidth.details + 20);
    await resize(tester, _phone);
    await resize(tester, const Size(1600, 800));
    expect(width(), PaneWidth.details + 20);
    await press(tester, LogicalKeyboardKey.escape);
    await tap(tester, row('Lemons'));
    expect(width(), PaneWidth.details + 20);
  });

  group('AL-2: resizing never leaves the focus out of sight', () {
    for (final size in [_middle, _phone]) {
      testWidgets('from a task, to ${size.width} px', (tester) async {
        await show(tester, _wide);
        await tap(tester, row(_cake));
        await tabTo(tester, 'Completed: $_cake');
        await press(tester, LogicalKeyboardKey.arrowUp);
        expect(focused(tester), 'Lemons');
        await resize(tester, size);
        expect(parts(tester).last, 'Task details', reason: 'still open');
        expect(focused(tester), _cake);
        expect(focusIsVisible(tester), isTrue);
        await press(tester, LogicalKeyboardKey.space);
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.bySemanticsLabel('Completed: Lemons'), findsOneWidget);
        final lemons = tester
            .widgetList<TaskRow>(find.byType(TaskRow))
            .singleWhere((row) => row.title == 'Lemons');
        expect(lemons.done, isFalse, reason: 'Space did not reach it');
      });
    }

    testWidgets('from Lists', (tester) async {
      await show(tester, _wide);
      await press(tester, LogicalKeyboardKey.f6);
      expect(focused(tester), 'Groceries');
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focused(tester), 'New Year dinner');
      await resize(tester, _phone);
      expect(parts(tester), ['Groceries']);
      expect(focused(tester), 'Groceries');
      expect(focusIsVisible(tester), isTrue);
    });

    testWidgets('from the Lists page, with the sidebar hidden', (tester) async {
      await show(tester, _wide);
      await tabTo(tester, 'Groceries');
      await press(
        tester,
        LogicalKeyboardKey.digit1,
        hold: LogicalKeyboardKey.control,
      );
      await resize(tester, _phone);
      await press(
        tester,
        LogicalKeyboardKey.arrowLeft,
        hold: LogicalKeyboardKey.alt,
      );
      expect(parts(tester), ['Lists']);
      await resize(tester, _wide);
      expect(parts(tester), ['Groceries']);
      expect(focused(tester), 'Groceries');
      expect(focusIsVisible(tester), isTrue);
    });
  });

  group('AL-3: Back', () {
    testWidgets('one level at a time on a phone, then out', (tester) async {
      await show(tester, _phone);
      await tap(tester, row(_cake));
      expect(await systemBack(tester), isFalse);
      expect(parts(tester), ['Groceries']);
      expect(focused(tester), _cake);
      expect(await systemBack(tester), isFalse);
      expect(parts(tester), ['Lists']);
      expect(focused(tester), 'Groceries');
      expect(await systemBack(tester), isTrue);
    });

    testWidgets('closes the details in wider windows, then out', (
      tester,
    ) async {
      for (final size in [_middle, _wide]) {
        await tester.pumpWidget(const SizedBox());
        await show(tester, size);
        await tap(tester, row(_cake));
        expect(await systemBack(tester), isFalse);
        expect(parts(tester), ['Lists', 'Groceries']);
        expect(await systemBack(tester), isTrue);
      }
    });

    testWidgets('by the buttons on a phone', (tester) async {
      await show(tester, _phone);
      await tap(tester, row(_cake));
      await tap(tester, find.bySemanticsLabel('Back to Groceries'));
      expect(parts(tester), ['Groceries']);
      await tap(tester, find.bySemanticsLabel('Back to lists'));
      expect(parts(tester), ['Lists']);
    });

    testWidgets(
      'by keys, only with one page',
      (tester) async {
        final mac = defaultTargetPlatform == TargetPlatform.macOS;
        Future<void> back() => press(
          tester,
          mac ? LogicalKeyboardKey.bracketLeft : LogicalKeyboardKey.arrowLeft,
          hold: mac ? LogicalKeyboardKey.meta : LogicalKeyboardKey.alt,
        );
        await show(tester, _phone);
        await tap(tester, row(_cake));
        await back();
        expect(parts(tester), ['Groceries']);
        await back();
        expect(parts(tester), ['Lists']);
        await back();
        expect(parts(tester), ['Lists']);

        await tester.pumpWidget(const SizedBox());
        await show(tester, _wide);
        await tap(tester, row(_cake));
        await back();
        expect(parts(tester), hasLength(3));
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }),
    );
  });

  group('AL-4: the focus', () {
    for (final size in [_wide, _middle, _phone]) {
      testWidgets('goes into the details and back at ${size.width} px', (
        tester,
      ) async {
        await show(tester, size);
        await tabTo(tester, 'Completed: Oat milk');
        await press(tester, LogicalKeyboardKey.tab);
        await press(tester, LogicalKeyboardKey.arrowDown);
        await press(tester, LogicalKeyboardKey.enter);
        expect(parts(tester), contains('Task details'));
        expect(focused(tester), 'Sourdough bread');
        final heading = semanticsNodes(tester)
            .map((node) => node.getSemanticsData())
            .singleWhere(
              (data) => data.flagsCollection.isFocused == Tristate.isTrue,
            );
        expect(heading.flagsCollection.isHeader, isTrue);
        expect(focusIsVisible(tester), isTrue);

        await press(tester, LogicalKeyboardKey.escape);
        expect(parts(tester), isNot(contains('Task details')));
        expect(focused(tester), 'Sourdough bread');
        expect(focusIsVisible(tester), isTrue);
      });
    }

    testWidgets('Esc also works while typing in the note', (tester) async {
      await show(tester, _wide);
      await tap(tester, row(_cake));
      await tabTo(tester, 'Note');
      await press(tester, LogicalKeyboardKey.escape);
      expect(parts(tester), ['Lists', 'Groceries']);
      expect(focused(tester), _cake);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the button closes the details', (tester) async {
      await show(tester, _middle);
      await tap(tester, row(_cake));
      await tap(tester, find.bySemanticsLabel('Close task details'));
      expect(parts(tester), ['Lists', 'Groceries']);
      expect(focused(tester), _cake);
    });

    testWidgets('goes to the heading of a page on a phone', (tester) async {
      await show(tester, _phone);
      await tap(tester, find.bySemanticsLabel('Back to lists'));
      await tap(tester, row('House'));
      expect(focused(tester), 'House');
      // In a wider window it stays in Lists.
      await resize(tester, _wide);
      await press(tester, LogicalKeyboardKey.f6);
      await press(tester, LogicalKeyboardKey.arrowUp);
      await press(tester, LogicalKeyboardKey.enter);
      expect(parts(tester), ['Lists', 'New Year dinner']);
      expect(focused(tester), 'New Year dinner');
    });

    testWidgets('details step aside when it goes under them', (tester) async {
      await show(tester, _middle);
      await tap(tester, row(_cake));
      // Not for a click beside them.
      await tap(tester, find.bySemanticsLabel('Completed: Oat milk'));
      expect(parts(tester), hasLength(3));
      await press(tester, LogicalKeyboardKey.f6);
      expect(parts(tester), hasLength(3));
      await press(tester, LogicalKeyboardKey.f6);
      expect(parts(tester), ['Lists', 'Groceries']);
      expect(focusIsVisible(tester), isTrue);
    });
  });

  group('AL-5: rows by keyboard', () {
    testWidgets('one row in the Tab order, Up and Down between rows', (
      tester,
    ) async {
      await show(tester, _wide);
      await press(tester, LogicalKeyboardKey.tab);
      expect(focused(tester), 'Groceries');
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focused(tester), 'New Year dinner');
      expect(parts(tester).last, 'Groceries', reason: 'only Enter opens it');
      await tabTo(tester, 'Print or save as PDF');

      final seen = <String>[];
      for (var i = 0; i < 4; i++) {
        await press(tester, LogicalKeyboardKey.tab);
        seen.add(focused(tester));
      }
      expect(seen, [
        'Completed: Oat milk',
        'Oat milk',
        'Important: Oat milk',
        'New Year dinner',
      ]);

      await tabTo(tester, 'Oat milk');
      seen.clear();
      for (var i = 0; i < 5; i++) {
        await press(tester, LogicalKeyboardKey.arrowDown);
        seen.add(focused(tester));
      }
      // Eggs are completed, and the last.
      expect(seen, ['Sourdough bread', 'Lemons', _cake, 'Eggs', 'Eggs']);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focused(tester), _cake);
      await press(tester, LogicalKeyboardKey.tab);
      expect(focused(tester), 'Important: $_cake');
    });

    testWidgets('Space completes, and the focus goes to the next row', (
      tester,
    ) async {
      await show(tester, _wide);
      bool done(String title) => tester
          .widgetList<TaskRow>(find.byType(TaskRow))
          .singleWhere((row) => row.title == title)
          .done;
      await tabTo(tester, 'Oat milk');
      await press(tester, LogicalKeyboardKey.space);
      expect((done('Oat milk'), focused(tester)), (true, 'Sourdough bread'));
      // Also from its checkbox.
      await tabTo(tester, 'Completed: Sourdough bread');
      await press(tester, LogicalKeyboardKey.space);
      expect((done('Sourdough bread'), focused(tester)), (true, 'Lemons'));
      // After the last, the one before it.
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.space);
      expect((done(_cake), focused(tester)), (true, 'Lemons'));
      // With no other, it stays on the task.
      await press(tester, LogicalKeyboardKey.space);
      expect((done('Lemons'), focused(tester)), (true, 'Lemons'));
      expect(focusIsVisible(tester), isTrue);
      // And back.
      await press(tester, LogicalKeyboardKey.space);
      expect(done('Lemons'), isFalse);
      expect(parts(tester), hasLength(2), reason: 'Space opens nothing');
    });

    testWidgets('a click on a checkbox leaves the focus alone', (tester) async {
      await show(tester, _wide);
      await tabTo(tester, 'Groceries');
      await tap(tester, find.bySemanticsLabel('Completed: Oat milk'));
      expect(focused(tester), 'Groceries');

      // Also after a row that had it went away with its list.
      await tabTo(tester, 'Sourdough bread');
      await tap(tester, row('House'));
      await tap(tester, row('Groceries'));
      final before = focused(tester);
      await tap(tester, find.bySemanticsLabel('Completed: Lemons'));
      expect(focused(tester), before);
    });

    testWidgets('the ring goes around the whole row', (tester) async {
      await show(tester, _wide);
      await tabTo(tester, 'Oat milk');
      expect(
        tester.getRect(find.byKey(focusRingKey)),
        tester.getRect(find.byType(TaskRow).first),
      );
    });
  });

  testWidgets(
    'AL-6: the sidebar hides and comes back',
    (tester) async {
      Future<void> toggle() => press(
        tester,
        LogicalKeyboardKey.digit1,
        hold: defaultTargetPlatform == TargetPlatform.macOS
            ? LogicalKeyboardKey.meta
            : LogicalKeyboardKey.control,
      );
      await show(tester, _wide);
      await tabTo(tester, 'Groceries');
      await toggle();
      expect(parts(tester), ['Groceries']);
      expect(tester.getRect(find.byType(ListHeader)).left, 0);
      expect(focused(tester), 'Groceries', reason: "now the list's heading");
      await tap(tester, find.bySemanticsLabel('Show lists'));
      expect(parts(tester), ['Lists', 'Groceries']);
      expect(focused(tester), 'Groceries');
      expect(find.bySemanticsLabel('Show lists'), findsNothing);
      await toggle();
      await toggle();
      expect(parts(tester), ['Lists', 'Groceries']);

      // One page has nothing to hide.
      await resize(tester, _phone);
      await toggle();
      expect(parts(tester), ['Groceries']);
      await resize(tester, _wide);
      expect(parts(tester), ['Lists', 'Groceries']);

      // The note has its own keys, but not this one.
      await tap(tester, row(_cake));
      await tabTo(tester, 'Note');
      await toggle();
      expect(parts(tester), ['Groceries', 'Task details']);
      expect(focused(tester), 'Note');
      final note = tester.state<NoteEditorState>(find.byType(NoteEditor));
      expect(
        '${note.controller.document.toDelta()}',
        isNot(contains('header')),
      );
      await tester.pump(const Duration(seconds: 1));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.macOS,
    }),
  );

  group('AL-7: F6', () {
    String part() {
      var name = '';
      FocusManager.instance.primaryFocus!.context!.visitAncestorElements((
        element,
      ) {
        final widget = element.widget;
        if (widget is Semantics &&
            widget.properties.role == SemanticsRole.region) {
          name = widget.properties.label!;
        }
        return name.isEmpty;
      });
      return name;
    }

    testWidgets('goes round the parts on screen', (tester) async {
      await show(tester, _wide);
      final seen = <String>[];
      Future<void> f6({bool back = false}) async {
        await press(
          tester,
          LogicalKeyboardKey.f6,
          hold: back ? LogicalKeyboardKey.shift : null,
        );
        expect(focusIsVisible(tester), isTrue);
        seen.add(part());
      }

      for (var i = 0; i < 3; i++) {
        await f6();
      }
      expect(seen, ['Lists', 'Groceries', 'Lists']);

      await tap(tester, row(_cake));
      seen.clear();
      for (var i = 0; i < 3; i++) {
        await f6();
      }
      await f6(back: true);
      expect(seen, ['Lists', 'Groceries', 'Task details', 'Groceries']);

      await press(
        tester,
        LogicalKeyboardKey.digit1,
        hold: LogicalKeyboardKey.control,
      );
      seen.clear();
      await f6();
      await f6();
      expect(seen, ['Task details', 'Groceries']);

      await resize(tester, _phone);
      seen.clear();
      await f6();
      await f6();
      expect(seen, ['Task details', 'Task details']);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  });

  testWidgets(
    'AL-8: the header stays while the tasks scroll, if there is room',
    (tester) async {
      for (final (height, text, stays) in [
        (600.0, 1.0, true),
        (480.0, 1.0, false),
        (780.0, 2.0, false),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await show(tester, Size(360, height), text: text);
        await tester.drag(find.byType(TaskRow).first, const Offset(0, -200));
        await tester.pumpAndSettle();
        final top = find.byType(ListHeader).evaluate().isEmpty
            ? -1
            : tester.getRect(find.byType(ListHeader)).top;
        expect(top, stays ? 0 : lessThan(0), reason: '$height px, x$text');
      }
    },
  );

  for (final size in [_phone, const Size(720, 800)]) {
    testWidgets('AL-9: nothing covers a message at ${size.width} px', (
      tester,
    ) async {
      await show(tester, size);
      await tap(tester, row(_cake));
      await tap(tester, find.bySemanticsLabel('Bold'));
      expect(find.text('Bold on').hitTestable(), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Bold on'),
          matching: find.byWidgetPredicate(
            (widget) => widget is Part && widget.name == 'Task details',
          ),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
    });
  }
}

final _scrollable = find.byType(Scrollable);
