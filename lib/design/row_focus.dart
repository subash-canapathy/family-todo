import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'focus_ring.dart';

/// The keyboard focus in a list of rows (docs/design/navigation.md, "Keyboard"): Up and Down move
/// between rows, and Tab only stops at one of them, the last that had the focus.
class RowFocus<T extends Object> extends ChangeNotifier {
  final _nodes = <T, FocusNode>{};
  List<T> _order = const [];
  T? _start;
  T? _last;
  T? _focused;

  /// The rows from top to bottom, and where Tab stops first. Called while building them.
  void arrange(List<T> order, {T? start}) {
    _order = order;
    // A row that went away with the focus doesn't say that it lost it.
    if (!order.contains(_focused)) _focused = null;
    _start = start;
  }

  /// For the main part of [row]: the one that arrows go to and Enter opens.
  FocusNode node(T row) => _nodes.putIfAbsent(row, () => _RowNode());

  T? get _stop => _order.contains(_last)
      ? _last
      : _order.contains(_start)
      ? _start
      : _order.firstOrNull;

  /// Whether [row], or a control in it, has the focus.
  bool isIn(T row) => _focused == row;

  /// Makes [row] the one where Tab stops.
  void stopAt(T row) {
    _last = row;
    notifyListeners();
  }

  void focus(T row) => focusAndShow(node(row));

  void _entered(T row, {required bool focused}) {
    if (focused) {
      _focused = row;
      stopAt(row);
    } else if (_focused == row) {
      _focused = null;
    }
  }

  KeyEventResult _onKey(T row, KeyEvent event, VoidCallback? onSpace) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space &&
        onSpace != null &&
        node(row).hasPrimaryFocus) {
      if (event is KeyDownEvent) onSpace();
      return KeyEventResult.handled;
    }
    final by = switch (key) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => null,
    };
    if (by == null) return KeyEventResult.ignored;
    final to = _order.indexOf(row) + by;
    if (event is! KeyUpEvent && to >= 0 && to < _order.length) {
      focus(_order[to]);
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }
}

/// Whether Tab stops here is up to [ArrowRow]. Flutter's Focus would write down what that said at
/// first, and Tab would never come to the row again.
class _RowNode extends FocusNode {
  @override
  set skipTraversal(bool value) {}
}

/// Goes around one row of [rows]. The row gives [RowFocus.node] to its main part.
class ArrowRow<T extends Object> extends StatelessWidget {
  const ArrowRow({
    required this.rows,
    required this.row,
    required this.child,
    this.onSpace,
    super.key,
  });

  final RowFocus<T> rows;
  final T row;

  /// What Space does on the main part; the same as Enter when not given.
  final VoidCallback? onSpace;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: rows,
    child: child,
    builder: (context, child) => Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      descendantsAreTraversable: rows._stop == row,
      onFocusChange: (focused) => rows._entered(row, focused: focused),
      onKeyEvent: (_, event) => rows._onKey(row, event, onSpace),
      child: child!,
    ),
  );
}
