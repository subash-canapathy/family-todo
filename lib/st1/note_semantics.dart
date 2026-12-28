import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Presents the note editor to screen readers as one text field with its text and cursor.
///
/// flutter_quill draws every line as separate text and never says that it can be edited or where the
/// cursor is. This gives the system what Flutter's own text field gives it.
class NoteSemantics extends SingleChildRenderObjectWidget {
  const NoteSemantics({
    required this.label,
    required this.text,
    required this.selection,
    required this.focused,
    required this.onFocus,
    required this.onSelection,
    required this.onReplaceAll,
    required super.child,
    super.key,
  });

  final String label;
  final String text;
  final TextSelection selection;
  final bool focused;
  final VoidCallback onFocus;
  final ValueChanged<TextSelection> onSelection;
  final ValueChanged<String> onReplaceAll;

  @override
  RenderNoteSemantics createRenderObject(BuildContext context) =>
      RenderNoteSemantics(this);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderNoteSemantics renderObject,
  ) => renderObject.note = this;
}

class RenderNoteSemantics extends RenderProxyBox {
  RenderNoteSemantics(this._note);

  NoteSemantics _note;
  set note(NoteSemantics value) {
    _note = value;
    markNeedsSemanticsUpdate();
  }

  /// The separate lines would be read a second time.
  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..isTextField = true
      ..isMultiline = true
      ..isFocused = _note.focused
      ..label = _note.label
      ..value = _note.text
      ..textDirection = TextDirection.ltr
      ..onTap = _note.onFocus
      ..onFocus = _note.onFocus
      ..onSetText = _note.onReplaceAll;
    final selection = _note.selection;
    if (!_note.focused || !selection.isValid) return;
    config
      ..textSelection = selection
      ..onSetSelection = _note.onSelection;
    if (selection.extentOffset < _note.text.length) {
      config
        ..onMoveCursorForwardByCharacter = _moveBy(CharacterBoundary.new, true)
        ..onMoveCursorForwardByWord = _moveBy(_WordBoundary.new, true);
    }
    if (selection.extentOffset > 0) {
      config
        ..onMoveCursorBackwardByCharacter = _moveBy(
          CharacterBoundary.new,
          false,
        )
        ..onMoveCursorBackwardByWord = _moveBy(_WordBoundary.new, false);
    }
  }

  MoveCursorHandler _moveBy(
    TextBoundary Function(String text) boundary,
    bool forward,
  ) => (extend) {
    final from = _note.selection.extentOffset;
    final to = forward
        ? boundary(_note.text).getTrailingTextBoundaryAt(from)
        : boundary(_note.text).getLeadingTextBoundaryAt(from - 1);
    if (to == null) return;
    _note.onSelection(
      extend
          ? _note.selection.copyWith(extentOffset: to)
          : TextSelection.collapsed(offset: to),
    );
  };
}

/// Ends of words, where a word is anything between spaces.
class _WordBoundary extends TextBoundary {
  const _WordBoundary(this.text);

  final String text;

  bool _isSpace(int index) => text[index].trim().isEmpty;

  @override
  int? getLeadingTextBoundaryAt(int position) {
    if (position < 0) return null;
    var at = position;
    while (at > 0 && _isSpace(at)) {
      at--;
    }
    while (at > 0 && !_isSpace(at - 1)) {
      at--;
    }
    return at;
  }

  @override
  int? getTrailingTextBoundaryAt(int position) {
    if (position >= text.length) return null;
    var at = position;
    while (at < text.length && _isSpace(at)) {
      at++;
    }
    while (at < text.length && !_isSpace(at)) {
      at++;
    }
    return at;
  }
}
