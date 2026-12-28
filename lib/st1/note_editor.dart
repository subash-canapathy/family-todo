import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import 'announcer.dart';
import 'focus_ring.dart';
import 'note_format.dart';
import 'note_semantics.dart';

/// The four kinds of formatting a note can have (ADR 0012), with their keys.
enum NoteFormat {
  bold('Bold', Icons.format_bold, LogicalKeyboardKey.keyB),
  italic('Italic', Icons.format_italic, LogicalKeyboardKey.keyI),
  underline('Underline', Icons.format_underlined, LogicalKeyboardKey.keyU),
  numberedList(
    'Numbered list',
    Icons.format_list_numbered,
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
    return [mac ? 'Cmd' : 'Ctrl', if (shift) 'Shift', key.keyLabel].join('+');
  }
}

class NoteEditor extends StatefulWidget {
  const NoteEditor({
    required this.note,
    required this.onChanged,
    required this.announcer,
    super.key,
  });

  final List<NoteOp>? note;
  final ValueChanged<List<NoteOp>?> onChanged;
  final Announcer announcer;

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
    widget.announcer.say(context, '${format.label} ${on ? 'on' : 'off'}');
  }

  KeyEventResult? _onKey(KeyEvent event, Object? _) {
    // The editor would type a tab, and the keyboard could never leave the note.
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final command = mac ? keyboard.isMetaPressed : keyboard.isControlPressed;
    if (!command || keyboard.isAltPressed) return null;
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
      LogicalKeyboardKey.digit1,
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
    final colours = Theme.of(context).colorScheme;
    final text = controller.document.toPlainText();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Formatting',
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
            border: Border.all(
              color: _focus.hasFocus ? colours.primary : colours.outline,
              width: _focus.hasFocus ? 3 : 1,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
          ),
          child: NoteSemantics(
            label: 'Note',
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

/// Said as an on/off switch: Flutter doesn't pass a button's pressed state on to Windows and macOS.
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
  Widget build(BuildContext context) => SwitchButton(
    label: format.label,
    tooltip: '${format.label} (${format.keys})',
    icon: format.icon,
    on: on,
    onPressed: onPressed,
  );
}

class SwitchButton extends StatelessWidget {
  const SwitchButton({
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.on,
    required this.onPressed,
    super.key,
  });

  final String label;
  final String tooltip;
  final IconData icon;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        label: label,
        toggled: on,
        child: Tooltip(
          message: tooltip,
          excludeFromSemantics: true,
          child: FocusRing(
            child: InkWell(
              onTap: onPressed,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: on ? colours.primaryContainer : null,
                  border: on
                      ? Border.all(color: colours.primary, width: 2)
                      : null,
                ),
                child: ExcludeSemantics(child: Icon(icon)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Notes have no pictures (ADR 0012). A pasted one shows as this text and isn't saved.
class _NoPictures extends EmbedBuilder {
  @override
  String get key => 'unknown';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const Text('[picture, not saved]');
}
