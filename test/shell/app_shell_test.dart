import 'dart:ui' show CheckedState, Tristate;

import 'package:family_todo/design/focus_ring.dart';
import 'package:family_todo/design/theme.dart';
import 'package:family_todo/st1/announcer.dart';
import 'package:family_todo/st1/note_editor.dart';
import 'package:family_todo/st1/note_format.dart';
import 'package:family_todo/st1/sample_list.dart';
import 'package:family_todo/shell/app_shell.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../design/screen_checks.dart';
import '../st1/support.dart';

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
        builder: AppTabOrder.around,
        theme: lightTheme,
        darkTheme: darkTheme,
        home: AppShell(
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
    await tester.tap(find.bySemanticsLabel(RegExp('^Birthday cake')));
    await tester.pumpAndSettle();
  }

  Iterable<SemanticsData> data(WidgetTester tester) =>
      semanticsNodes(tester).map((node) => node.getSemanticsData());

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

    final owner = semanticsNodes(tester)
        .firstWhere((node) => node.label == 'Note');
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
}
