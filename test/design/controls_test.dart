import 'package:family_todo/design/controls.dart';
import 'package:family_todo/design/focus_ring.dart';
import 'package:family_todo/design/gallery.dart';
import 'package:family_todo/design/icons.dart';
import 'package:family_todo/design/rows.dart';
import 'package:family_todo/design/theme.dart';
import 'package:family_todo/design/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<Color> ringAfterTab(WidgetTester tester, Widget control) async {
    await showInApp(tester, Scaffold(body: Center(child: control)));
    expect(find.byKey(focusRingKey), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final ring = find.byKey(focusRingKey);
    expect(
      tester
          .getRect(find.byWidget(control))
          .expandToInclude(tester.getRect(ring)),
      tester.getRect(find.byWidget(control)),
      reason: 'the ring stays inside',
    );
    final border =
        (tester.widget<DecoratedBox>(ring).decoration as BoxDecoration).border!
            as Border;
    expect(border.top.width, 3);
    return border.top.color;
  }

  testWidgets('DS-7: the ring has the colour that shows on each control', (
    tester,
  ) async {
    const c = AppColours.light;
    for (final (control, colour) in [
      (AppButton.filled('Share list', onPressed: () {}), c.onPrimary),
      (AppButton.outlined('Cancel', onPressed: () {}), c.primary),
      (AppButton.destructive('Delete list', onPressed: () {}), c.primary),
      (AppButton.onHeader('Sort', onPressed: () {}), onListColour),
      (
        AppIconButton(
          icon: AppIcons.arrowLeft,
          label: 'Back',
          colour: onListColour,
          onPressed: () {},
        ),
        onListColour,
      ),
      (AppCheckbox(label: 'A', value: true, onChanged: (_) {}), c.onPrimary),
      (AppCheckbox(label: 'A', value: false, onChanged: (_) {}), c.primary),
      (AppToggle.star(label: 'A', on: true, onPressed: () {}), c.primary),
    ]) {
      expect(await ringAfterTab(tester, control), colour, reason: '$control');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('DS-7: a click shows no ring, the next key does', (tester) async {
    await showInApp(
      tester,
      Scaffold(
        body: AppCheckbox(label: 'A', value: false, onChanged: (_) {}),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byKey(focusRingKey), findsOneWidget);
    await tester.tap(find.byType(AppCheckbox));
    await tester.pumpAndSettle();
    expect(find.byKey(focusRingKey), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
    expect(find.byKey(focusRingKey), findsOneWidget);
  });

  testWidgets('DS-5: the star is filled only when important', (tester) async {
    for (final on in [true, false]) {
      await showInApp(
        tester,
        Scaffold(
          body: AppToggle.star(label: 'A', on: on, onPressed: () {}),
        ),
      );
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, on ? AppIcons.starFilled : AppIcons.star);
      expect(
        icon.color,
        on ? AppColours.light.star : AppColours.light.controlEdge,
      );
    }
  });

  testWidgets(
    'DS-8: target sizes',
    (tester) async {
      await showInApp(tester, const DesignGallery());
      final android =
          Theme.of(tester.element(find.byType(ListHeader))).platform ==
          TargetPlatform.android;
      final least = android ? 48.0 : 44.0;
      for (final type in [AppButton, AppIconButton, AppToggle, AppCheckbox]) {
        for (final element in find.byType(type).evaluate()) {
          final size = element.size!;
          expect(size.height, greaterThanOrEqualTo(least), reason: '$type');
          expect(size.width, greaterThanOrEqualTo(least), reason: '$type');
        }
      }
      for (final element in find.byType(SidebarRow).evaluate()) {
        expect(element.size!.height, android ? 48 : 40);
      }
      for (final element in find.byType(TaskRow).evaluate()) {
        expect(element.size!.height, greaterThanOrEqualTo(56));
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    }),
  );

  testWidgets('DS-6: the controls work', (tester) async {
    await showInApp(
      tester,
      const DesignGallery(),
      size: const Size(1280, 1800),
    );
    await tester.tap(find.bySemanticsLabel('Completed: Try this one'));
    await tester.tap(find.bySemanticsLabel('Important: Try this one'));
    await tester.pumpAndSettle();
    final row = tester.widget<TaskRow>(find.byType(TaskRow).first);
    expect((row.done, row.important), (true, true));

    await tester.tap(find.bySemanticsLabel('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to My Day'));
    await tester.pumpAndSettle();
    expect(find.text('Add to My Day'), findsNothing);

    await tester.tap(find.text('Delete list'));
    await tester.pumpAndSettle();
    expect(find.text('Delete New Year dinner?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('You chose Delete list'), findsNothing);
    await tester.tap(find.text('Delete list').last);
    await tester.pumpAndSettle();
    expect(find.text('You chose Delete list'), findsOneWidget);

    await tester.tap(find.text('Share list'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Cancelled'), findsOneWidget);
  });

  testWidgets('DS-6: a read-only row has nothing to press but its title', (
    tester,
  ) async {
    await showInApp(
      tester,
      Scaffold(
        body: TaskRow(title: 'A', spoken: 'A, not completed', onOpen: () {}),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Completed: A')),
      isSemantics(isEnabled: false, hasTapAction: false),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Important: A')),
      isSemantics(isEnabled: false, hasTapAction: false),
    );
  });

  for (final brightness in Brightness.values) {
    for (final (size, text) in [
      (const Size(1280, 1800), 1.0),
      (const Size(360, 6000), 1.0),
      (const Size(360, 12000), 2.0),
    ]) {
      testWidgets(
        'DS-2, DS-10: the controls at ${size.width.round()} px, ${brightness.name}, text x$text',
        (tester) async {
          await showInApp(
            tester,
            const DesignGallery(),
            size: size,
            text: text,
            brightness: brightness,
          );
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          expectReadable(tester);
        },
      );
    }
  }

  test('no text style forgets the app font', () {
    for (final theme in [lightTheme, darkTheme]) {
      for (final style in [
        theme.textTheme.bodyMedium,
        theme.textTheme.titleLarge,
        theme.textTheme.labelLarge,
        theme.dialogTheme.titleTextStyle,
        theme.tooltipTheme.textStyle,
      ]) {
        expect(style!.fontFamily, appFont);
      }
    }
  });
}
