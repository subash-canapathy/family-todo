import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Whether the focus should show: always, except right after a click or a touch.
class _ShowFocus extends ValueNotifier<bool> {
  _ShowFocus._() : super(true);

  static final instance = _ShowFocus._();

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      HardwareKeyboard.instance.addHandler(_onKey);
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      HardwareKeyboard.instance.removeHandler(_onKey);
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
      value = true;
    }
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) value = true;
    return false;
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) value = false;
  }
}

/// Draws the 3 px ring of docs/design/design-system.md inside its child's edge while something in
/// the child has the keyboard focus.
class FocusRing extends StatefulWidget {
  const FocusRing({
    required this.child,
    this.colour,
    this.corner = Corner.button,
    this.inset = 0,
    super.key,
  });

  final Widget child;

  /// `primary` when not given.
  final Color? colour;
  final double corner;

  /// How far inside the edge, for rings that would vanish against what is around the child.
  final double inset;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onFocusChange: (focused) => setState(() => _focused = focused),
    child: RingBox(
      on: _focused,
      colour: widget.colour,
      corner: widget.corner,
      inset: widget.inset,
      child: widget.child,
    ),
  );
}

/// The ring itself, for controls that know by themselves whether they have the focus.
class RingBox extends StatelessWidget {
  const RingBox({
    required this.on,
    required this.child,
    this.colour,
    this.corner = Corner.button,
    this.inset = 0,
    super.key,
  });

  final bool on;
  final Color? colour;
  final double corner;
  final double inset;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _ShowFocus.instance,
    child: child,
    builder: (context, show, child) => Stack(
      fit: StackFit.passthrough,
      children: [
        child!,
        if (on && show)
          Positioned.fill(
            left: inset,
            top: inset,
            right: inset,
            bottom: inset,
            child: IgnorePointer(
              child: DecoratedBox(
                key: focusRingKey,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: colour ?? AppColours.of(context).primary,
                    width: 3,
                  ),
                  borderRadius: BorderRadius.circular(corner - inset),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Finds the ring in tests.
const focusRingKey = ValueKey('focus ring');

/// Tab in reading order. Flutter's own leaves the focus out of sight when Tab goes from the last
/// control of a scrolled page back to the first.
class AppTabOrder extends ReadingOrderTraversalPolicy {
  AppTabOrder() : super(requestFocusCallback: _focusAndShow);

  /// For [MaterialApp.builder], which is around all pages and dialogs.
  static Widget around(BuildContext context, Widget? child) =>
      FocusTraversalGroup(policy: AppTabOrder(), child: child!);

  static void _focusAndShow(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) => focusAndShow(node);
}

/// Moves the focus to [node] and scrolls to it.
void focusAndShow(FocusNode node) {
  node.requestFocus();
  for (final edge in [
    ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ScrollPositionAlignmentPolicy.keepVisibleAtStart,
  ]) {
    Scrollable.ensureVisible(node.context!, alignmentPolicy: edge);
  }
}

/// A heading. With [node] it can be given the focus when its page or pane opens; Tab passes it by.
class AppHeading extends StatelessWidget {
  const AppHeading(
    this.text, {
    required this.level,
    required this.style,
    this.node,
    this.ring,
    super.key,
  });

  final String text;

  /// Android takes a heading from its level, Windows and macOS only from `header`.
  final int level;
  final TextStyle style;
  final FocusNode? node;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final words = Text(text, style: style);
    return Semantics(
      container: true,
      header: true,
      headingLevel: level,
      child: node == null
          ? words
          : FocusRing(
              colour: ring,
              child: Focus(focusNode: node, skipTraversal: true, child: words),
            ),
    );
  }
}
