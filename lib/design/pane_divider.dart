import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'focus_ring.dart';
import 'tokens.dart';

/// A main part with a pane on its right, and a line between them that can be moved: by dragging it,
/// or with the left and right arrow keys. A double-click brings back the first width.
class ResizablePanes extends StatefulWidget {
  const ResizablePanes({
    required this.main,
    required this.pane,
    required this.paneName,
    this.firstWidth = PaneWidth.details,
    super.key,
  });

  final Widget main;
  final Widget pane;

  /// What a screen reader calls the pane.
  final String paneName;
  final double firstWidth;

  @override
  State<ResizablePanes> createState() => _ResizablePanesState();
}

class _ResizablePanesState extends State<ResizablePanes> {
  static const _step = 20.0;

  /// How far the line can be grabbed on each side: 24 px together, and only over empty margins.
  static const _grab = 12.0;

  // As wide as the person wants it. A small window can show less, without forgetting it.
  late double _wanted = widget.firstWidth;
  double _dragFrom = 0;
  double _dragWidth = 0;
  bool _dragging = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final leftForMain = MediaQuery.textScalerOf(context)
          .scale(PaneWidth.leastTasks);
      final most = max(PaneWidth.leastDetails, size.maxWidth - leftForMain - 1);
      double fit(double width) =>
          width.clamp(PaneWidth.leastDetails, most).toDouble();
      final width = fit(_wanted);
      void resize(double to) => setState(() => _wanted = fit(to));

      return Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                // Keeps the scroll bar out from under the line's grab area.
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    padding:
                        MediaQuery.paddingOf(context) +
                        const EdgeInsets.only(right: _grab),
                  ),
                  child: widget.main,
                ),
              ),
              const VerticalDivider(),
              SizedBox(width: width, child: widget.pane),
            ],
          ),
          Positioned(
            top: 0,
            bottom: 0,
            right: width + 0.5 - _grab,
            width: _grab * 2,
            child: _line(context, width, fit, resize),
          ),
        ],
      );
    },
  );

  Widget _line(
    BuildContext context,
    double width,
    double Function(double) fit,
    ValueChanged<double> resize,
  ) {
    String said(double width) => Texts.pixels(width.round());
    return MergeSemantics(
      child: Semantics(
        slider: true,
        label: Texts.widthOf(widget.paneName),
        value: said(width),
        increasedValue: said(fit(width + _step)),
        decreasedValue: said(fit(width - _step)),
        onIncrease: () => resize(width + _step),
        onDecrease: () => resize(width - _step),
        child: Focus(
          onFocusChange: (focused) => setState(() => _focused = focused),
          onKeyEvent: (_, event) {
            final by = switch (event.logicalKey) {
              LogicalKeyboardKey.arrowLeft => _step,
              LogicalKeyboardKey.arrowRight => -_step,
              _ => null,
            };
            if (by == null) return KeyEventResult.ignored;
            if (event is! KeyUpEvent) resize(width + by);
            return KeyEventResult.handled;
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeColumn,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              dragStartBehavior: DragStartBehavior.down,
              onDoubleTap: () => resize(widget.firstWidth),
              onHorizontalDragStart: (drag) => setState(() {
                _dragging = true;
                _dragFrom = drag.globalPosition.dx;
                _dragWidth = width;
              }),
              // From where the drag began, so the line stays with the pointer after a limit.
              onHorizontalDragUpdate: (drag) =>
                  resize(_dragWidth + _dragFrom - drag.globalPosition.dx),
              onHorizontalDragEnd: (_) => setState(() => _dragging = false),
              onHorizontalDragCancel: () => setState(() => _dragging = false),
              child: Center(
                child: RingBox(
                  on: _focused,
                  corner: 3,
                  child: Container(
                    width: 7,
                    alignment: Alignment.center,
                    child: _hovered || _dragging
                        ? Container(
                            width: 3,
                            color: AppColours.of(context).primary,
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
