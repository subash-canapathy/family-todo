import 'dart:ui' show CheckedState, Tristate;

import 'package:family_todo/design/focus_ring.dart';
import 'package:family_todo/design/theme.dart';
import 'package:family_todo/st1/announcer.dart';
import 'package:family_todo/st1/note_editor.dart';
import 'package:family_todo/st1/note_format.dart';
import 'package:family_todo/st1/sample_list.dart';
import 'package:family_todo/st1/st1_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  late SampleList list;
  late List<SampleList> printed;

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(1200, 900),
    double text = 1,
    PrintList? printList,
  }) async {
    final lists = sampleLists();
    list = lists.singleWhere((list) => list.name == 'Groceries');
    printed = [];
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        darkTheme: darkTheme,
        home: St1Screen(
          lists: lists,
          printList:
              printList ??
              (list) async {
                printed.add(list);
                return true;
              },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<SemanticsNode> allNodes(WidgetTester tester) {
    final result = <SemanticsNode>[];
    bool visit(SemanticsNode node) {
      if (!node.isMergedIntoParent) result.add(node);
      node.visitChildren(visit);
      return true;
    }

    visit(
      tester
          .binding
          .renderViews
          .single
          .owner!
          .semanticsOwner!
          .rootSemanticsNode!,
    );
    return result;
  }

  Iterable<SemanticsData> data(WidgetTester tester) =>
      allNodes(tester).map((node) => node.getSemanticsData());

  NoteEditorState editor(WidgetTester tester) =>
      tester.state(find.byType(NoteEditor));

  SemanticsData note(WidgetTester tester) =>
      data(tester).singleWhere((node) => node.label == 'Note');

  List<String> announced(WidgetTester tester) => [
    for (final said in tester.takeAnnouncements()) said.message,
  ];

  Future<void> chord(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool shift = false,
  }) async {
    final command = defaultTargetPlatform == TargetPlatform.macOS
        ? LogicalKeyboardKey.meta
        : LogicalKeyboardKey.control;
    await tester.sendKeyDownEvent(command);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyUpEvent(command);
    await tester.pumpAndSettle();
  }

  bool focusIn(Finder finder) {
    final context = FocusManager.instance.primaryFocus!.context!;
    final target = finder.evaluate().single;
    var inside = context == target;
    context.visitAncestorElements((element) {
      inside = inside || element == target;
      return !inside;
    });
    return inside;
  }

  /// On the screen, and with a ring or a field's own border around it.
  void expectFocusIsVisible(WidgetTester tester) {
    final context = FocusManager.instance.primaryFocus!.context!;
    final box = context.findRenderObject()! as RenderBox;
    final screen = Offset.zero & tester.view.physicalSize;
    expect(screen.overlaps(box.localToGlobal(Offset.zero) & box.size), isTrue);
    var ringed = false;
    for (final ring in find.byKey(focusRingKey).evaluate()) {
      final around = ring.renderObject! as RenderBox;
      ringed =
          ringed ||
          (box.localToGlobal(Offset.zero) & box.size).overlaps(
            around.localToGlobal(Offset.zero) & around.size,
          );
    }
    // Fields draw their own.
    context.visitAncestorElements((element) {
      ringed =
          ringed ||
          switch (element.widget) {
            DecoratedBox(
              decoration: BoxDecoration(border: Border(:final top)),
            ) =>
              top.width == 3,
            InputDecorator(:final isFocused) => isFocused,
            _ => false,
          };
      return !ringed && element.widget is! St1Screen;
    });
    expect(
      ringed,
      isTrue,
      reason:
          'no ring around ${[for (final node in data(tester))
            if (node.flagsCollection.isFocused == Tristate.isTrue) node.label]}',
    );
  }

  testWidgets('three named regions in order, each with a heading', (
    tester,
  ) async {
    await show(tester);
    expect(
      [
        for (final node in data(tester))
          if (node.role == SemanticsRole.region) node.label,
      ],
      ['Lists', 'Groceries', 'Task details'],
    );
    expect(
      [
        for (final node in data(tester))
          if (node.flagsCollection.isHeader) (node.label, node.headingLevel),
      ],
      [
        ('Lists', 2),
        ('Groceries', 1),
        ('Completed', 2),
        ('Task details', 2),
        ("Birthday cake for Priya's mum", 3),
      ],
    );
  });

  testWidgets('a row says all about the task, and its controls say theirs', (
    tester,
  ) async {
    const title = "Birthday cake for Priya's mum";
    await show(tester);
    SemanticsData named(String label) =>
        data(tester).singleWhere((node) => node.label == label);

    final row = named(
      '$title, not completed, important, due Sat, Jan 9, 0 of 2 steps done, has a note',
    );
    expect(row.flagsCollection.isButton, isTrue);
    expect(row.flagsCollection.isSelected, Tristate.isTrue);
    expect(
      named('Completed: $title').flagsCollection.isChecked,
      CheckedState.isFalse,
    );
    expect(
      named('Important: $title').flagsCollection.isToggled,
      Tristate.isTrue,
    );

    await tester.tap(find.bySemanticsLabel('Important: $title'));
    await tester.tap(find.bySemanticsLabel('Completed: $title'));
    await tester.pumpAndSettle();
    expect(
      named('Completed: $title').flagsCollection.isChecked,
      CheckedState.isTrue,
    );
    expect(
      named('Important: $title').flagsCollection.isToggled,
      Tristate.isFalse,
    );
    named('$title, completed, due Sat, Jan 9, 0 of 2 steps done, has a note');
  });

  testWidgets('another list can be opened', (tester) async {
    await show(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^New Year dinner, ')));
    await tester.pumpAndSettle();
    expect(find.text('Write the guest list'), findsWidgets);
    expect(find.text('Oat milk'), findsNothing);
  });

  testWidgets('the note is one text field with its text and cursor', (
    tester,
  ) async {
    await show(tester);
    expect(note(tester).label, 'Note');
    expect(note(tester).value, 'No nuts: allergies. #party');
    expect(note(tester).flagsCollection.isFocused, Tristate.isFalse);

    final owner = allNodes(tester).firstWhere((node) => node.label == 'Note');
    void act(SemanticsAction action, [Object? argument]) =>
        tester.binding.performSemanticsAction(
          SemanticsActionEvent(
            type: action,
            nodeId: owner.id,
            viewId: tester.view.viewId,
            arguments: argument,
          ),
        );
    act(SemanticsAction.focus);
    await tester.pumpAndSettle();
    expect(note(tester).flagsCollection.isFocused, Tristate.isTrue);

    act(SemanticsAction.setSelection, {'base': 3, 'extent': 7});
    await tester.pumpAndSettle();
    expect(
      note(tester).textSelection,
      const TextSelection(baseOffset: 3, extentOffset: 7),
    );
    act(SemanticsAction.moveCursorForwardByWord, false);
    await tester.pumpAndSettle();
    expect(
      note(tester).textSelection,
      const TextSelection.collapsed(offset: 8),
    );
    act(SemanticsAction.moveCursorBackwardByCharacter, false);
    await tester.pumpAndSettle();
    expect(
      note(tester).textSelection,
      const TextSelection.collapsed(offset: 7),
    );

    act(SemanticsAction.setText, 'New text');
    await tester.pumpAndSettle();
    expect(note(tester).value, 'New text');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('typing goes into the note', (tester) async {
    await show(tester);
    editor(tester).controller.updateSelection(
      const TextSelection.collapsed(offset: 0),
      ChangeSource.local,
    );
    await tester.tapAt(
      tester.getTopLeft(find.byType(NoteEditor)) + const Offset(20, 70),
    );
    await tester.pumpAndSettle();
    final typed = '${note(tester).value} Thanks';
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '$typed\n',
        selection: TextSelection.collapsed(offset: typed.length),
      ),
    );
    await tester.pumpAndSettle();
    expect(note(tester).value, typed);
    expect(note(tester).textSelection!.extentOffset, typed.length);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'each format works the same by keyboard and by button, and is said',
    (tester) async {
      for (final format in NoteFormat.values) {
        final results = <String, List<NoteOp>?>{};
        for (final way in ['keys', 'button']) {
          await tester.pumpWidget(const SizedBox());
          await show(tester);
          final before = list.tasks
              .firstWhere((task) => task.note != null)
              .note;
          final controller = editor(tester).controller;
          Future<void> use() async {
            if (way == 'button') {
              await tester.tap(find.bySemanticsLabel(format.label));
              await tester.pumpAndSettle();
            } else {
              await chord(tester, format.key, shift: format.shift);
            }
          }

          Tristate state() =>
              data(tester)
                  .singleWhere((node) => node.label == format.label)
                  .flagsCollection
                  .isToggled;

          tester
              .widget<Focus>(
                find
                    .byWidgetPredicate(
                      (widget) =>
                          widget is Focus &&
                          widget.focusNode?.debugLabel == 'Note',
                    )
                    .first,
              )
              .focusNode!
              .requestFocus();
          await tester.pumpAndSettle();
          controller.updateSelection(
            const TextSelection(baseOffset: 3, extentOffset: 7),
            ChangeSource.local,
          );
          await tester.pumpAndSettle();
          expect(state(), Tristate.isFalse);
          announced(tester);

          await use();
          expect(state(), Tristate.isTrue, reason: '${format.label} by $way');
          expect(announced(tester), ['${format.label} on']);
          expect(find.text('${format.label} on'), findsOneWidget);
          results[way] = list.tasks
              .firstWhere((task) => task.note != null)
              .note;

          await use();
          expect(state(), Tristate.isFalse);
          expect(announced(tester), ['${format.label} off']);
          expect(
            list.tasks.firstWhere((task) => task.note != null).note,
            before,
          );
          await tester.pump(const Duration(seconds: 1));
        }
        expect(results['keys'], isNotNull);
        expect(results['keys'], results['button']);
        expect(
          results['keys'].toString(),
          contains(
            format == NoteFormat.numberedList
                ? 'list: ordered'
                : '${format.name}: true',
          ),
        );
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.macOS,
    }),
  );

  testWidgets('the buttons follow the cursor', (tester) async {
    await show(tester);
    final controller = editor(tester).controller;
    List<String> on() => [
      for (final node in data(tester))
        if (NoteFormat.values.any((format) => format.label == node.label) &&
            node.flagsCollection.isToggled == Tristate.isTrue)
          node.label,
    ];
    Future<void> select(int from, int to) async {
      controller.updateSelection(
        TextSelection(baseOffset: from, extentOffset: to),
        ChangeSource.local,
      );
      await tester.pumpAndSettle();
    }

    await select(3, 7);
    editor(tester).toggle(NoteFormat.bold);
    await select(12, 12);
    expect(on(), isEmpty);
    await select(5, 5);
    expect(on(), ['Bold']);
  });

  testWidgets('F6 scrolls to where it goes on a phone, also from the note', (
    tester,
  ) async {
    await show(tester, size: const Size(360, 780));
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.f6);
      await tester.pumpAndSettle();
      expectFocusIsVisible(tester);
    }
    for (
      var i = 0;
      note(tester).flagsCollection.isFocused != Tristate.isTrue;
      i++
    ) {
      expect(i, lessThan(20));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await tester.pumpAndSettle();
    expect(note(tester).flagsCollection.isFocused, Tristate.isFalse);
    expectFocusIsVisible(tester);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('keys for formatting that notes lack do nothing', (tester) async {
    await show(tester);
    await tester.tap(find.byType(NoteEditor));
    await tester.pumpAndSettle();
    final controller = editor(tester).controller;
    controller.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 7),
      ChangeSource.local,
    );
    final before = controller.document.toDelta().toJson();
    for (final (key, shift) in [
      (LogicalKeyboardKey.keyS, true),
      (LogicalKeyboardKey.keyB, true),
      (LogicalKeyboardKey.keyL, true),
      (LogicalKeyboardKey.keyC, true),
      (LogicalKeyboardKey.keyM, false),
      (LogicalKeyboardKey.keyK, false),
      (LogicalKeyboardKey.keyF, false),
      (LogicalKeyboardKey.digit1, false),
    ]) {
      await chord(tester, key, shift: shift);
      expect(controller.document.toDelta().toJson(), before, reason: '$key');
      expect(find.byType(Dialog), findsNothing);
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Tab reaches every control, the note is no trap, and F6 moves '
      'between the parts', (tester) async {
    await show(tester);
    final all = {
      for (final node in data(tester))
        if (node.hasAction(SemanticsAction.focus)) node.label,
    };
    expect(all, isNot(contains('')), reason: 'a control without a name');
    expect(all, containsAll(['Print or save as PDF', 'Note', 'Bold']));

    Future<Set<String>> walk({required bool back}) async {
      final seen = <String>{};
      for (var i = 0; i < 60; i++) {
        if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
        await tester.pumpAndSettle();
        for (final node in data(tester)) {
          if (node.flagsCollection.isFocused == Tristate.isTrue) {
            seen.add(node.label);
          }
        }
        expectFocusIsVisible(tester);
      }
      return seen;
    }

    final before = note(tester).value;
    expect(await walk(back: false), all);
    expect(await walk(back: true), all);
    expect(note(tester).value, before, reason: 'Tab must not type a tab');

    Finder part(String name) => find.byWidgetPredicate(
      (widget) => widget is Focus && widget.focusNode?.debugLabel == name,
    );
    Future<String> f6({bool back = false}) async {
      if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.f6);
      if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      return [
        'Lists',
        'Tasks',
        'Task details',
      ].singleWhere((name) => focusIn(part(name)));
    }

    await tester.pumpWidget(const SizedBox());
    await show(tester); // F6 has to work before anything was focused
    expect(
      [for (var i = 0; i < 4; i++) await f6()],
      ['Lists', 'Tasks', 'Task details', 'Lists'],
    );
    expect(await f6(back: true), 'Task details');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('printing gets the list, and every outcome is said', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('Print or save as PDF'));
    await tester.pumpAndSettle();
    expect(printed, [list]);
    expect(announced(tester), ['Sent to the print window']);

    await tester.pumpWidget(const SizedBox());
    await show(tester, printList: (_) async => false);
    await tester.tap(find.text('Print or save as PDF'));
    await tester.pumpAndSettle();
    expect(announced(tester), ['Printing cancelled']);

    await tester.pumpWidget(const SizedBox());
    await show(tester, printList: (_) async => throw Exception('no printer'));
    await tester.tap(find.text('Print or save as PDF'));
    await tester.pumpAndSettle();
    expect(announced(tester), ["Couldn't print: Exception: no printer"]);
  });

  testWidgets('without announcements the message is a live region', (
    tester,
  ) async {
    final announcer = Announcer();
    addTearDown(announcer.dispose);
    late BuildContext inside;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(), // supportsAnnounce is false, as on Android
          child: Builder(
            builder: (context) {
              inside = context;
              return AnnouncerText(announcer);
            },
          ),
        ),
      ),
    );
    announcer.say(inside, 'Bold on');
    await tester.pump();
    expect(announced(tester), isEmpty);
    expect(
      data(tester)
          .singleWhere((node) => node.label == 'Bold on')
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
  });

  for (final (name, size, text) in [
    ('360 px', const Size(360, 780), 1.0),
    ('360 px and 200% text', const Size(360, 780), 2.0),
    ('a wide window and 200% text', const Size(1200, 900), 2.0),
  ]) {
    testWidgets(
      '$name: nothing overflows, controls are named and large enough',
      (tester) async {
        await show(tester, size: size, text: text);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      },
    );
  }
}
