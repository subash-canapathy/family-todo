import 'dart:ui' show CheckedState, Tristate;

import 'package:family_todo/design/controls.dart';
import 'package:family_todo/design/focus_ring.dart';
import 'package:family_todo/design/rows.dart';
import 'package:family_todo/design/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// What every screen has to pass (docs/design/accessibility.md, "Rules for every screen"). Call it
/// once for each state worth checking; [open] brings the screen into that state.
void checkScreen(
  String name,
  Widget Function() screen, {
  Future<void> Function(WidgetTester tester)? open,
}) {
  group(name, () {
    setUpAll(loadAppFonts);
    for (final (window, size, system) in _windows) {
      for (final text in [1.0, 2.0]) {
        final where = '$window, ${(text * 100).round()}% text';
        final variant = TargetPlatformVariant.only(system);
        for (final brightness in Brightness.values) {
          testWidgets('$where, ${brightness.name}', (tester) async {
            await showInApp(
              tester,
              screen(),
              size: size,
              text: text,
              brightness: brightness,
            );
            await open?.call(tester);
            expect(tester.takeException(), isNull);
            expect(_cutOffProblems(), isEmpty);
            // So tall that nothing is scrolled away, and with it out of the checks.
            tester.view.physicalSize = Size(size.width, 10000);
            await tester.pumpAndSettle();
            expect(screenProblems(tester), isEmpty);
          }, variant: variant);
        }
        testWidgets('$where, by keyboard', (tester) async {
          await showInApp(tester, screen(), size: size, text: text);
          await open?.call(tester);
          expect(await keyboardProblems(tester), isEmpty);
        }, variant: variant);
      }
    }
  });
}

const _windows = [
  ('phone', Size(360, 780), TargetPlatform.android),
  ('smallest window', Size(360, 480), TargetPlatform.windows),
  ('half a screen', Size(800, 700), TargetPlatform.windows),
  ('full window', Size(1280, 800), TargetPlatform.macOS),
  ('tablet', Size(1280, 800), TargetPlatform.android),
];

/// Everything on the screen that breaks a rule, in words. Empty when all is well.
List<String> screenProblems(WidgetTester tester) => [
  ..._controlProblems(tester),
  ..._tooltipProblems(),
  ..._textProblems(tester),
  ..._cutOffProblems(),
  ..._sidewaysProblems(),
];

/// Names, roles and sizes of the controls, as a screen reader and a finger find them.
List<String> _controlProblems(WidgetTester tester) {
  final problems = <String>[];
  final nodes = semanticsNodes(tester);
  if (!nodes.any((node) => node.getSemanticsData().flagsCollection.isHeader)) {
    problems.add('the screen has no heading');
  }
  final sidebarRows = [
    for (final row in find.byType(SidebarRow).evaluate()) _place(row),
  ];
  final android = defaultTargetPlatform == TargetPlatform.android;
  for (final node in nodes) {
    final data = node.getSemanticsData();
    final flags = data.flagsCollection;
    final change =
        data.hasAction(SemanticsAction.increase) ||
        data.hasAction(SemanticsAction.decrease);
    final tap =
        data.hasAction(SemanticsAction.tap) ||
        data.hasAction(SemanticsAction.longPress);
    final control =
        tap ||
        change ||
        data.hasAction(SemanticsAction.focus) && !_isRoot(node);
    // The dimmed page behind a dialog is no control of its own.
    // What is not available now still needs a name and a role.
    final disabled = flags.isEnabled == Tristate.isFalse;
    if (!control && !disabled || data.hasAction(SemanticsAction.dismiss)) {
      continue;
    }

    final name = [
      data.label,
      data.hint,
      data.tooltip,
    ].firstWhere((text) => text.trim().isNotEmpty, orElse: () => '');
    final place = _placeOf(node);
    final what = name.isEmpty ? 'a control at $place' : '"$name"';
    if (name.isEmpty) problems.add('$what has no name');
    if (!flags.isButton &&
        !flags.isLink &&
        !flags.isTextField &&
        !flags.isSlider &&
        !flags.isHeader &&
        flags.isChecked == CheckedState.none &&
        flags.isToggled == Tristate.none &&
        data.role == SemanticsRole.none) {
      problems.add('$what has no role');
    }
    // A link inside a text can't be larger than its line.
    if (!tap || flags.isLink) continue;
    final width = android ? 48.0 : 44.0;
    final height =
        !android && sidebarRows.any((row) => row.contains(place.center))
        ? 40.0
        : width;
    if (place.width < width - 0.01 || place.height < height - 0.01) {
      problems.add(
        '$what is too small: ${place.width.round()} x ${place.height.round()}',
      );
    }
  }
  return problems;
}

/// A button that is only an icon has to show its name on hover.
List<String> _tooltipProblems() {
  final problems = <String>[];
  for (final icon in find.byType(Icon).evaluate()) {
    Element? button;
    var tooltip = false;
    var checkbox = false;
    icon.visitAncestorElements((ancestor) {
      final widget = ancestor.widget;
      if (widget is InkResponse || widget is GestureDetector) {
        button ??= ancestor;
      }
      tooltip = tooltip || widget is Tooltip;
      checkbox = checkbox || widget is AppCheckbox;
      return true;
    });
    if (button == null || tooltip || checkbox) continue;
    final words = find.descendant(
      of: find.byElementPredicate((element) => element == button),
      matching: find.byWidgetPredicate(
        (widget) => widget is Text && (widget.data ?? '').isNotEmpty,
      ),
    );
    if (words.evaluate().isEmpty) {
      problems.add('an icon button at ${_place(icon)} has no tooltip');
    }
  }
  return problems;
}

/// Contrast, font, size and completeness of every text and icon.
///
/// Flutter's own contrast check skips rows that are said in other words than they show, and
/// measures the soft edges of letters.
List<String> _textProblems(WidgetTester tester) {
  final problems = <String>[];
  final wanted = tester.platformDispatcher.textScaleFactor;
  var texts = 0;

  void check(Element element, InlineSpan span, TextScaler? scaler) {
    final words = span.toPlainText().trim();
    final opacity = _opacity(element);
    // A field's example stays there, unseen, while the field has a label.
    if (words.isEmpty || opacity == 0) return;
    final behind = _behind(element);
    var icon = false;
    for (final style in _styles(span)) {
      icon = style.fontFamily == _iconFont;
      final what = icon ? 'an icon at ${_place(element)}' : '"$words"';
      if (!icon && style.fontFamily != appFont) {
        problems.add('$what is in the font ${style.fontFamily}');
      }
      final colour = style.color;
      if (behind == null || colour == null) {
        problems.add(
          '$what has no colour, or a ground that these checks do not know',
        );
        continue;
      }
      final seen = contrast(
        Color.alphaBlend(colour.withValues(alpha: colour.a * opacity), behind),
        behind,
      );
      if (seen < (icon ? 3 : 4.5)) {
        problems.add(
          '$what is hard to read: contrast ${seen.toStringAsFixed(1)}',
        );
      }
    }
    if (icon) return;
    texts++;
    // Initials in a circle and an emoji beside its list keep their size; both are said in words.
    if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(words) &&
        !_isInside<PersonCircle>(element) &&
        (scaler?.scale(10) != 10 * wanted || _isInside<FittedBox>(element))) {
      problems.add('"$words" ignores the text size');
    }
  }

  for (final element in find.byType(RichText).evaluate()) {
    final widget = element.widget as RichText;
    check(element, widget.text, widget.textScaler);
  }
  for (final element in find.byType(EditableText).evaluate()) {
    final widget = element.widget as EditableText;
    check(
      element,
      TextSpan(text: widget.controller.text, style: widget.style),
      widget.textScaler ?? MediaQuery.textScalerOf(element),
    );
  }
  if (texts == 0) problems.add('there is no text to check');
  return problems;
}

List<String> _cutOffProblems() {
  final problems = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final text = element.widget as RichText;
    final drawn = element.renderObject! as RenderParagraph;
    final cut =
        drawn.didExceedMaxLines ||
        drawn.size.height + 0.5 <
            drawn.getMinIntrinsicHeight(drawn.size.width) ||
        !text.softWrap &&
            drawn.size.width + 0.5 <
                drawn.getMaxIntrinsicWidth(double.infinity);
    // Only list names in the sidebar may end early: their tooltip has the whole name.
    if (cut && !_isInside<SidebarRow>(element)) {
      problems.add('"${text.text.toPlainText()}" is cut off');
    }
  }
  return problems;
}

List<String> _sidewaysProblems() {
  final problems = <String>[];
  for (final element in find.byType(Scrollable).evaluate()) {
    final position =
        ((element as StatefulElement).state as ScrollableState).position;
    // A long word in a field of one line may.
    if (position.axis == Axis.horizontal &&
        position.maxScrollExtent > 0 &&
        !_isInside<EditableText>(element)) {
      problems.add('the part at ${_place(element)} scrolls sideways');
    }
  }
  return problems;
}

/// Every control can be reached with Tab, Shift+Tab, Up and Down, Tab never gets stuck, and the
/// focus can always be seen. For a screen that was just opened.
Future<List<String>> keyboardProblems(WidgetTester tester) async {
  final problems = <String>{};
  // By number, because a field is read out differently while it has the focus.
  Map<int, String> controls(bool Function(SemanticsData data) test) => {
    for (final node in semanticsNodes(tester))
      if (!_isRoot(node) && test(node.getSemanticsData()))
        node.id: node.getSemanticsData().label,
  };
  Map<int, String> inSight() => controls(
    (data) =>
        !data.hasAction(SemanticsAction.dismiss) &&
        (data.hasAction(SemanticsAction.tap) ||
            // A heading gets the focus when its page opens, and Tab passes it by.
            data.hasAction(SemanticsAction.focus) &&
                !data.flagsCollection.isHeader),
  );
  Map<int, String> focused() =>
      controls((data) => data.flagsCollection.isFocused == Tristate.isTrue);
  FocusNode focus() => FocusManager.instance.primaryFocus!;

  Future<void> press(LogicalKeyboardKey key, {required bool shift}) async {
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
  }

  final all = inSight();
  final reached = <int, String>{};
  final seen = <FocusNode>{};
  final todo = <FocusNode>[];
  final stuck = <String>[];
  void arrived() {
    if (!seen.add(focus())) return;
    todo.add(focus());
    final now = focused();
    if (now.isEmpty) {
      problems.add('the focus is on something a screen reader does not know');
    } else if (!focusIsVisible(tester)) {
      problems.add('the focus is not seen on ${now.values}');
    }
    reached.addAll(now);
    // A long list makes its rows while it scrolls.
    all.addAll(inSight());
  }

  // Once around with Tab, as people do. Going back from the first control can close what it is in.
  for (var before = -1; before < seen.length;) {
    before = seen.length;
    await press(LogicalKeyboardKey.tab, shift: false);
    arrived();
  }
  while (todo.isNotEmpty) {
    // The newest first, before a long list scrolls it away.
    final from = todo.removeLast();
    for (final (key, shift) in [
      (LogicalKeyboardKey.tab, true),
      (LogicalKeyboardKey.arrowUp, false),
      (LogicalKeyboardKey.arrowDown, false),
      (LogicalKeyboardKey.tab, false),
    ]) {
      if (from.context == null) break; // scrolled away
      if (focus() != from) {
        from.requestFocus();
        await tester.pumpAndSettle();
        if (focus() != from) break; // was in something that has closed
      }
      final name = focused().values;
      await press(key, shift: shift);
      if (key == LogicalKeyboardKey.tab && focus() == from) {
        stuck.add('${shift ? 'Shift+Tab' : 'Tab'} is stuck on $name');
      }
      arrived();
    }
  }
  // With one control there is nowhere else to go.
  if (seen.length > 1) problems.addAll(stuck);
  final still = inSight();
  for (final MapEntry(key: id, value: name) in all.entries) {
    // What was scrolled away and came back has another number, but the same name.
    if (reached.containsKey(id) ||
        !still.containsKey(id) && reached.containsValue(name)) {
      continue;
    }
    problems.add('the keyboard does not reach "$name"');
  }
  // The note tells the screen reader about a change a moment later.
  await tester.pump(const Duration(seconds: 1));
  return problems.toList();
}

/// On the screen, not covered, and with a ring or a field's own border around it.
bool focusIsVisible(WidgetTester tester) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  final box = focused.findRenderObject()! as RenderBox;
  final place = box.localToGlobal(Offset.zero) & box.size;
  final shown = place.intersect(Offset.zero & tester.view.physicalSize);
  if (shown.isEmpty) return false;
  final hit = tester.hitTestOnBinding(shown.center);
  if (!hit.path.any((entry) => entry.target == box)) return false;

  for (final ring in find.byKey(focusRingKey).evaluate()) {
    if (_place(ring).overlaps(place)) return true;
  }
  // Fields draw their own.
  var bordered = false;
  focused.visitAncestorElements((ancestor) {
    bordered = switch (ancestor.widget) {
      DecoratedBox(decoration: BoxDecoration(border: Border(:final top))) =>
        top.width == 3,
      InputDecorator(:final isFocused) => isFocused,
      _ => false,
    };
    return !bordered;
  });
  return bordered;
}

/// In the order a screen reader goes through them.
List<SemanticsNode> semanticsNodes(WidgetTester tester) {
  final result = <SemanticsNode>[];
  void visit(SemanticsNode node) {
    if (!node.isMergedIntoParent) result.add(node);
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(visit);
  }

  final owner = tester.binding.renderViews.single.owner!.semanticsOwner!;
  visit(owner.rootSemanticsNode!);
  return result;
}

const _iconFont = 'FamilyToDoIcons';

bool _isRoot(SemanticsNode node) => node.parent == null;

Rect _place(Element element) {
  final box = element.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

Rect _placeOf(SemanticsNode node) {
  var rect = node.rect;
  for (SemanticsNode? at = node; at != null; at = at.parent) {
    if (at.transform case final transform?) {
      rect = MatrixUtils.transformRect(transform, rect);
    }
  }
  return rect;
}

bool _isInside<T extends Widget>(Element element) =>
    element.findAncestorWidgetOfExactType<T>() != null;

/// The style of each piece of text, with what it takes over from the pieces around it.
Iterable<TextStyle> _styles(InlineSpan span, [TextStyle? around]) sync* {
  if (span is! TextSpan) return;
  final style = around?.merge(span.style) ?? span.style ?? const TextStyle();
  if ((span.text ?? '').trim().isNotEmpty) yield style;
  for (final child in span.children ?? const <InlineSpan>[]) {
    yield* _styles(child, style);
  }
}

double _opacity(Element element) {
  var opacity = 1.0;
  element.visitAncestorElements((ancestor) {
    opacity *= switch (ancestor.widget) {
      Opacity(:final opacity) => opacity,
      FadeTransition(:final opacity) => opacity.value,
      _ => 1,
    };
    return true;
  });
  return opacity;
}

/// The colour painted behind [element]: see-through ones on top of the nearest full one. None when a
/// picture or a gradient is in between, which needs a check of its own.
Color? _behind(Element element) {
  final layers = <Color>[];
  var known = true;
  Color? ofDecoration(Decoration? decoration) {
    final (colour, gradient, image) = switch (decoration) {
      BoxDecoration(:final color, :final gradient, :final image) => (
        color,
        gradient,
        image,
      ),
      ShapeDecoration(:final color, :final gradient, :final image) => (
        color,
        gradient,
        image,
      ),
      _ => (null, null, null),
    };
    known = known && gradient == null && image == null;
    return colour;
  }

  element.visitAncestorElements((ancestor) {
    final colour = switch (ancestor.widget) {
      Material(:final color, :final type) =>
        type == MaterialType.transparency ? null : color,
      ColoredBox(:final color) => color,
      Ink(:final decoration) => ofDecoration(decoration),
      DecoratedBox(
        :final decoration,
        position: DecorationPosition.background,
      ) =>
        ofDecoration(decoration),
      _ => null,
    };
    if (colour != null) layers.add(colour);
    return known && colour?.a != 1;
  });
  if (!known || layers.isEmpty || layers.last.a != 1) return null;
  return layers.reversed.reduce(
    (below, above) => Color.alphaBlend(above, below),
  );
}
