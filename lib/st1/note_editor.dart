import 'package:flutter/foundation.dart';
// The editor still takes one type from here.
// ignore: deprecated_member_use
import 'package:flutter/material.dart'
    as flutter_material
    show TextSelectionThemeData;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import '../design/controls.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../texts.dart';
import 'announcer.dart';
import 'note_format.dart';
import 'note_semantics.dart';

/// The four kinds of formatting a note can have (ADR 0012), with their keys.
enum NoteFormat {
  bold(Texts.bold, AppIcons.bold, LogicalKeyboardKey.keyB),
  italic(Texts.italic, AppIcons.italic, LogicalKeyboardKey.keyI),
  underline(Texts.underline, AppIcons.underline, LogicalKeyboardKey.keyU),
  numberedList(
    Texts.numberedList,
    AppIcons.listOrdered,
    LogicalKeyboardKey.keyO,
    shift: true,
  );

  const NoteFormat(this.label, this.icon, this.key, {this.shift = false});

  final String label;
  final IconData icon;
  final LogicalKeyboardKey key;
  final bool shift;

  Attribute<Object?> get _attribute => switch (this) {
    bold => Attribute.bold,
    italic => Attribute.italic,
    underline => Attribute.underline,
    numberedList => Attribute.ol,
  };

  String get keys {
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    return [
      mac ? Texts.cmdKey : Texts.ctrlKey,
      if (shift) Texts.shiftKey,
      key.keyLabel,
    ].join('+');
  }
}

class NoteEditor extends StatefulWidget {
  const NoteEditor({
    required this.note,
    required this.onChanged,
    required this.announcer,
    required this.onEscape,
    required this.onSidebarKey,
    super.key,
  });

  final List<NoteOp>? note;
  final ValueChanged<List<NoteOp>?> onChanged;
  final Announcer announcer;
  final VoidCallback onEscape;
  final VoidCallback onSidebarKey;

  @override
  State<NoteEditor> createState() => NoteEditorState();
}

class NoteEditorState extends State<NoteEditor> {
  late final controller = QuillController(
    document: switch (widget.note) {
      final note? => Document.fromJson(note),
      null => Document(),
    },
    selection: const TextSelection.collapsed(offset: 0),
  );
  final _focus = FocusNode(debugLabel: 'Note');
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    controller.addListener(_changed);
    _focus.addListener(_changed);
  }

  @override
  void dispose() {
    controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    widget.onChanged(cleanNote(controller.document.toDelta().toJson()));
  }

  bool isOn(NoteFormat format) {
    final attribute = format._attribute;
    return controller.getSelectionStyle().attributes[attribute.key]?.value ==
        attribute.value;
  }

  void toggle(NoteFormat format) {
    final on = !isOn(format);
    controller.formatSelection(
      on ? format._attribute : Attribute.clone(format._attribute, null),
    );
    widget.announcer.say(context, Texts.formatNow(format.label, on: on));
  }

  KeyEventResult? _onKey(KeyEvent event, Object? _) {
    // The editor would type a tab, and the keyboard could never leave the note.
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    // The editor would keep this one for its own menu.
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) widget.onEscape();
      return KeyEventResult.handled;
    }
    final keyboard = HardwareKeyboard.instance;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final command = mac ? keyboard.isMetaPressed : keyboard.isControlPressed;
    if (!command || keyboard.isAltPressed) return null;
    // The editor would make a heading.
    if (event.logicalKey == LogicalKeyboardKey.digit1 &&
        !keyboard.isShiftPressed) {
      if (event is KeyDownEvent) widget.onSidebarKey();
      return KeyEventResult.handled;
    }
    for (final format in NoteFormat.values) {
      if (event.logicalKey == format.key &&
          keyboard.isShiftPressed == format.shift) {
        if (event is KeyDownEvent) toggle(format);
        return KeyEventResult.handled;
      }
    }
    return _editorOnlyKeys.contains((event.logicalKey, keyboard.isShiftPressed))
        ? KeyEventResult.handled
        : null;
  }

  /// The editor's own keys for formatting that notes don't have.
  static final _editorOnlyKeys = {
    (LogicalKeyboardKey.keyS, true), // strikethrough
    (LogicalKeyboardKey.keyB, true), // quote
    (LogicalKeyboardKey.keyL, true), // bullets
    (LogicalKeyboardKey.keyC, true), // checklist
    (LogicalKeyboardKey.backquote, false), // code
    (LogicalKeyboardKey.tilde, true), // code block
    (LogicalKeyboardKey.keyM, false), // indent
    (LogicalKeyboardKey.keyM, true),
    (LogicalKeyboardKey.keyK, false), // link: comes with story 3.2
    (LogicalKeyboardKey.keyG, false), // picture
    (LogicalKeyboardKey.keyF, false), // the editor's own search window
    for (final digit in [
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
    ])
      (digit, false), // headings
  };

  void _replaceAll(String text) => controller.replaceText(
    0,
    controller.document.length - 1,
    text,
    TextSelection.collapsed(offset: text.length),
  );

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    final lines = DefaultTextBlockStyle(
      AppText.body.copyWith(color: c.text),
      HorizontalSpacing.zero,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    );
    final text = controller.document.toPlainText();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: Texts.formatting,
          child: Wrap(
            children: [
              for (final format in NoteFormat.values)
                _FormatButton(
                  format: format,
                  on: isOn(format),
                  onPressed: () => toggle(format),
                ),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(
              color: _focus.hasFocus ? c.primary : c.controlEdge,
              width: _focus.hasFocus ? 3 : 1.5,
            ),
            borderRadius: BorderRadius.circular(Corner.card),
          ),
          child: NoteSemantics(
            label: Texts.note,
            // The document always ends with a line end that nobody typed.
            text: text.substring(0, text.length - 1),
            selection: controller.selection,
            focused: _focus.hasFocus,
            onFocus: _focus.requestFocus,
            onSelection: (selection) =>
                controller.updateSelection(selection, ChangeSource.local),
            onReplaceAll: _replaceAll,
            child: QuillEditor(
              controller: controller,
              focusNode: _focus,
              scrollController: _scroll,
              config: QuillEditorConfig(
                minHeight: 160,
                padding: const EdgeInsets.all(12),
                // The editor looks for these in flutter/material's theme, which isn't ours.
                textSelectionThemeData: flutter_material.TextSelectionThemeData(
                  cursorColor: c.primary,
                  selectionColor: c.primary.withValues(alpha: 0.3),
                  selectionHandleColor: c.primary,
                ),
                customStyles: DefaultStyles(paragraph: lines),
                unknownEmbedBuilder: _NoPictures(),
                // Marked experimental, but the only way to change the editor's keys.
                // ignore: experimental_member_use
                onKeyPressed: _onKey,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FormatButton extends StatelessWidget {
  const _FormatButton({
    required this.format,
    required this.on,
    required this.onPressed,
  });

  final NoteFormat format;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AppToggle(
    label: format.label,
    tooltip: Texts.withKeys(format.label, format.keys),
    icon: format.icon,
    on: on,
    onPressed: onPressed,
  );
}

/// Notes have no pictures (ADR 0012). A pasted one shows as this text and isn't saved.
class _NoPictures extends EmbedBuilder {
  @override
  String get key => 'unknown'; // not shown

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const Text(Texts.pictureNotSaved);
}
