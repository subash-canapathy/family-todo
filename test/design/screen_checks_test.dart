import 'package:family_todo/design/controls.dart';
import 'package:family_todo/design/icons.dart';
import 'package:family_todo/design/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screen_checks.dart';
import 'support.dart';

/// Each check has to notice the mistake it is for: a broken screen, and only that problem.
void main() {
  setUpAll(loadAppFonts);

  Widget page(List<Widget> children, {bool heading = true}) => Scaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: heading, child: const Text('Groceries')),
        ...children,
      ],
    ),
  );
  Widget button({
    String label = 'Add',
    bool role = true,
    double size = 48,
    Widget? child,
  }) => Semantics(
    container: true,
    button: role,
    label: label,
    child: InkWell(
      onTap: () {},
      child: SizedBox.square(dimension: size, child: child),
    ),
  );

  final Map<String, (Widget, Matcher)> broken = {
    'nothing wrong': (
      page([
        button(),
        AppButton.filled('Share', onPressed: () {}),
        AppIconButton(icon: AppIcons.plus, label: 'Add', onPressed: () {}),
        const TextField(decoration: InputDecoration(labelText: 'Name')),
      ]),
      isEmpty,
    ),
    'no heading': (
      page(heading: false, []),
      equals(['the screen has no heading']),
    ),
    'no text': (
      Semantics(header: true, child: const Scaffold()),
      contains('there is no text to check'),
    ),
    'a control without a name': (
      page([button(label: '')]),
      equals([endsWith('has no name')]),
    ),
    'a control without a role': (
      page([button(role: false)]),
      equals(['"Add" has no role']),
    ),
    'a small target': (
      page([button(size: 40)]),
      equals(['"Add" is too small: 40 x 40']),
    ),
    'an icon button without a tooltip': (
      page([button(child: const Icon(AppIcons.plus))]),
      equals([allOf(startsWith('an icon button'), endsWith('no tooltip'))]),
    ),
    'pale text': (
      page([const Text('Milk', style: TextStyle(color: Color(0xFFAAAAAA)))]),
      equals([startsWith('"Milk" is hard to read')]),
    ),
    'see-through text': (
      page([
        Text(
          'Milk',
          style: TextStyle(color: AppColours.light.text.withValues(alpha: 0.4)),
        ),
      ]),
      equals([startsWith('"Milk" is hard to read')]),
    ),
    'dark text on something dark': (
      page([
        for (final paint in <Widget Function(Widget)>[
          (text) => ColoredBox(color: const Color(0xCC000000), child: text),
          (text) => DecoratedBox(
            decoration: const ShapeDecoration(
              color: Colors.black,
              shape: StadiumBorder(),
            ),
            child: text,
          ),
          (text) => Ink(color: Colors.black, child: text),
        ])
          paint(const Text('Milk')),
      ]),
      equals(List.filled(3, startsWith('"Milk" is hard to read'))),
    ),
    'text on a gradient': (
      page([
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [Colors.white, Colors.black]),
          ),
          child: Text('Milk'),
        ),
      ]),
      equals([endsWith('a ground that these checks do not know')]),
    ),
    'a control without a name that is not available': (
      page([const AppIconButton(icon: AppIcons.plus, label: '')]),
      equals([endsWith('has no name')]),
    ),
    'faded text': (
      page([const Opacity(opacity: 0.4, child: Text('Milk'))]),
      equals([startsWith('"Milk" is hard to read')]),
    ),
    'a pale icon': (
      page([const Icon(AppIcons.plus, color: Color(0xFFCCCCCC))]),
      equals([allOf(startsWith('an icon'), contains('hard to read'))]),
    ),
    'pale words inside a text': (
      page([
        const Text.rich(
          TextSpan(
            text: 'Milk ',
            children: [
              TextSpan(
                text: 'today',
                style: TextStyle(color: Color(0xFFAAAAAA)),
              ),
            ],
          ),
        ),
      ]),
      equals([startsWith('"Milk today" is hard to read')]),
    ),
    'another font': (
      page([const Text('Milk', style: TextStyle(fontFamily: 'Roboto'))]),
      equals(['"Milk" is in the font Roboto']),
    ),
    'an icon from another set': (
      page([const Icon(Icons.add)]),
      contains(endsWith('is in the font MaterialIcons')),
    ),
    'text that ends early': (
      page([
        const SizedBox(
          width: 80,
          child: Text(
            'Birthday cake for the party',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ]),
      equals(['"Birthday cake for the party" is cut off']),
    ),
    'text in a box that is too low': (
      page([
        const SizedBox(
          width: 80,
          height: 30,
          child: Text('Birthday cake for the party'),
        ),
      ]),
      equals(['"Birthday cake for the party" is cut off']),
    ),
    'text on one line that is too long': (
      page([
        const SizedBox(
          width: 80,
          child: Text('Birthday cake for the party', softWrap: false),
        ),
      ]),
      equals(['"Birthday cake for the party" is cut off']),
    ),
    'a part that scrolls sideways': (
      page([
        const SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: 3000, height: 10),
        ),
      ]),
      equals([endsWith('scrolls sideways')]),
    ),
  };

  for (final MapEntry(key: name, value: (screen, problems)) in broken.entries) {
    testWidgets(name, (tester) async {
      await showInApp(tester, screen);
      expect(screenProblems(tester), problems);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }

  testWidgets('text that ignores the text size', (tester) async {
    await showInApp(
      tester,
      page([const Text('Milk', textScaler: TextScaler.noScaling)]),
      text: 2,
    );
    expect(screenProblems(tester), ['"Milk" ignores the text size']);
  });

  testWidgets('text that shrinks to fit', (tester) async {
    await showInApp(
      tester,
      page([
        const SizedBox(width: 80, child: FittedBox(child: Text('Oat milk'))),
      ]),
    );
    expect(screenProblems(tester), ['"Oat milk" ignores the text size']);
  });

  for (final (system, problems) in [
    (TargetPlatform.android, ['"Add" is too small: 44 x 44']),
    (TargetPlatform.macOS, isEmpty),
  ]) {
    testWidgets('44 px on ${system.name}', (tester) async {
      await showInApp(tester, page([button(size: 44)]));
      expect(screenProblems(tester), problems);
    }, variant: TargetPlatformVariant.only(system));
  }

  testWidgets('text squeezed by the height of the window', (tester) async {
    await showInApp(
      tester,
      Scaffold(
        body: Column(
          children: [
            Expanded(child: Text('Birthday cake ' * 100)),
            const SizedBox(height: 700),
          ],
        ),
      ),
      size: const Size(360, 780),
    );
    expect(screenProblems(tester), contains(endsWith('is cut off')));
  });

  group('by keyboard:', () {
    Future<List<String>> problems(WidgetTester tester, Widget screen) async {
      await tester.pumpWidget(const SizedBox()); // forgets the focus
      await showInApp(tester, screen);
      return keyboardProblems(tester);
    }

    Widget save() => AppButton.filled('Save', onPressed: () {});

    testWidgets('nothing wrong', (tester) async {
      final fine = page([save(), const TextField()]);
      expect(await problems(tester, fine), isEmpty);
    });

    testWidgets('a control that Tab skips', (tester) async {
      final skipped = Focus(
        skipTraversal: true,
        includeSemantics: false,
        descendantsAreTraversable: false,
        child: AppButton.quiet('Hidden', onPressed: () {}),
      );
      expect(await problems(tester, page([save(), skipped])), [
        'the keyboard does not reach "Hidden"',
      ]);
    });

    testWidgets('a control that only a pointer can use', (tester) async {
      final pointer = Semantics(
        container: true,
        button: true,
        label: 'Swipe',
        child: GestureDetector(
          onTap: () {},
          child: const SizedBox.square(dimension: 48),
        ),
      );
      expect(await problems(tester, page([save(), pointer])), [
        'the keyboard does not reach "Swipe"',
      ]);
    });

    testWidgets('a control that screen readers miss', (tester) async {
      final hidden = ExcludeSemantics(
        child: AppIconButton(
          icon: AppIcons.plus,
          label: 'Add',
          onPressed: () {},
        ),
      );
      expect(await problems(tester, page([save(), hidden])), [
        'the focus is on something a screen reader does not know',
      ]);
    });

    testWidgets('a long list, whole and with a row that Tab skips', (
      tester,
    ) async {
      Widget list({int? skipped}) => Scaffold(
        body: ListView.builder(
          itemCount: 60,
          itemBuilder: (context, row) => ExcludeFocus(
            excluding: row == skipped,
            child: AppButton.quiet('Row $row', onPressed: () {}),
          ),
        ),
      );
      expect(await problems(tester, list()), isEmpty);
      expect(await problems(tester, list(skipped: 50)), [
        'the keyboard does not reach "Row 50"',
      ]);
    });

    testWidgets('a field that keeps Tab for itself', (tester) async {
      final trap = Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: (_, event) => event.logicalKey == LogicalKeyboardKey.tab
            ? KeyEventResult.handled
            : KeyEventResult.ignored,
        child: const TextField(decoration: InputDecoration(labelText: 'Trap')),
      );
      expect(await problems(tester, page([save(), trap])), [
        'Shift+Tab is stuck on (Trap)',
        'Tab is stuck on (Trap)',
      ]);
    });

    testWidgets('a focus without a ring', (tester) async {
      expect(await problems(tester, page([save(), button()])), [
        'the focus is not seen on (Add)',
      ]);
    });

    testWidgets('a focus under something else', (tester) async {
      final covered = Stack(
        children: [
          page([save()]),
          const Positioned.fill(child: ColoredBox(color: Colors.white)),
        ],
      );
      expect(await problems(tester, covered), [
        'the focus is not seen on (Save)',
      ]);
    });
  });
}
