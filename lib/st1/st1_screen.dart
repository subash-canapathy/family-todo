import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../probe/probe_page.dart';
import 'announcer.dart';
import 'focus_ring.dart';
import 'note_editor.dart';
import 'print_list.dart';
import 'sample_list.dart';

typedef PrintList = Future<bool> Function(SampleList list);

Future<bool> printWithSystem(SampleList list) async {
  final fonts = await loadPrintFonts();
  return Printing.layoutPdf(
    name: list.name,
    onLayout: (format) => listAsPdf(list, fonts, format: format),
  );
}

/// The ST1 test app: one made-up list, to find out whether Flutter is good enough for formatted
/// notes, printing and screen readers. Nothing is saved, and it isn't the app's design.
class St1Screen extends StatefulWidget {
  const St1Screen({
    required this.lists,
    this.printList = printWithSystem,
    super.key,
  });

  final List<SampleList> lists;
  final PrintList printList;

  @override
  State<St1Screen> createState() => _St1ScreenState();
}

class _St1ScreenState extends State<St1Screen> {
  final _announcer = Announcer();
  final _parts = [
    for (final part in ['Lists', 'Tasks', 'Task details'])
      FocusNode(debugLabel: part, canRequestFocus: false, skipTraversal: true),
  ];
  // The first list whose tasks have both steps and a note, to have everything on screen at once.
  late SampleList _list = widget.lists.firstWhere(
    (list) =>
        list.tasks.any((task) => task.steps.isNotEmpty && task.note != null),
    orElse: () => widget.lists.first,
  );
  late SampleTask? _open = _firstToShow(_list);

  static SampleTask? _firstToShow(SampleList list) =>
      list.tasks.where((task) => task.note != null).firstOrNull ??
      list.tasks.firstOrNull;

  @override
  void dispose() {
    _announcer.dispose();
    for (final part in _parts) {
      part.dispose();
    }
    super.dispose();
  }

  void _movePart(int by) {
    final now = _parts.indexWhere((part) => part.hasFocus);
    final next = now < 0
        ? (by > 0 ? 0 : _parts.length - 1)
        : (now + by) % _parts.length;
    final first = _parts[next].traversalDescendants.firstOrNull;
    // Unlike requestFocus alone, this also scrolls to it.
    if (first != null) {
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(first);
    }
  }

  Future<void> _print() async {
    String message;
    try {
      message = await widget.printList(_list)
          ? 'Sent to the print window'
          : 'Printing cancelled';
    } on Exception catch (error) {
      message = "Couldn't print: $error";
    }
    if (mounted) _announcer.say(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final parts = [
      _Part(name: 'Lists', node: _parts[0], children: _lists()),
      _Part(
        name: _list.name,
        node: _parts[1],
        headingLevel: 1,
        children: _tasks(),
      ),
      _Part(name: 'Task details', node: _parts[2], children: _details()),
    ];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f6): () => _movePart(1),
        const SingleActivator(LogicalKeyboardKey.f6, shift: true): () =>
            _movePart(-1),
      },
      // Keys only arrive while something inside has the focus, also right after the start.
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        includeSemantics: false,
        child: Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, size) {
                final textScale =
                    MediaQuery.textScalerOf(context).scale(16) / 16;
                if (size.maxWidth < 900 * textScale) {
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: parts,
                    ),
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, part) in parts.indexed)
                      Expanded(
                        flex: const [2, 4, 4][i],
                        child: SingleChildScrollView(child: part),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _lists() => [
    const Text('Test app with a made-up list. Nothing is saved.'),
    for (final list in widget.lists)
      _RowButton(
        spoken:
            '${list.name}, ${list.tasks.where((task) => !task.done).length} open tasks',
        title: list.name,
        selected: list == _list,
        onPressed: () => setState(() {
          _list = list;
          _open = _firstToShow(list);
        }),
      ),
    FocusRing(
      child: TextButton(
        onPressed: () => Navigator.pushNamed(context, ProbePage.route),
        child: const Text('System checks'),
      ),
    ),
  ];

  List<Widget> _tasks() => [
    FocusRing(
      child: FilledButton(
        onPressed: _print,
        child: const Text('Print or save as PDF'),
      ),
    ),
    AnnouncerText(_announcer),
    for (final task in _list.tasks)
      if (!task.done) _row(task),
    const _Heading('Completed', level: 2),
    for (final task in _list.tasks)
      if (task.done) _row(task),
  ];

  Widget _row(SampleTask task) => _TaskRow(
    key: ObjectKey(task),
    task: task,
    spoken: task.spoken(_list.today),
    detail: [
      if (task.due case final due?) dueText(due, _list.today),
      if (task.steps.isNotEmpty)
        '${task.steps.where((step) => step.done).length} of ${task.steps.length} steps',
      if (task.note != null) 'note',
    ].join(' · '),
    selected: task == _open,
    onOpen: () => setState(() => _open = task),
    onDone: (done) => setState(() => task.done = done),
    onImportant: () => setState(() => task.important = !task.important),
  );

  List<Widget> _details() {
    final open = _open;
    if (open == null) return const [Text('No task is open')];
    return [
      _Heading(open.title, level: 3),
      for (final step in open.steps)
        FocusRing(
          child: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: step.done,
            onChanged: (done) => setState(() => step.done = done!),
            title: Text(step.title),
          ),
        ),
      NoteEditor(
        key: ObjectKey(open),
        note: open.note,
        announcer: _announcer,
        onChanged: (note) {
          final hadNote = open.note != null;
          open.note = note;
          if (hadNote != (note != null)) setState(() {});
        },
      ),
      const SizedBox(height: 16),
      // Flutter's own field: what goes wrong here too isn't the note editor's fault.
      TextFormField(
        key: ObjectKey((open, 'plain')),
        initialValue: 'Plain field to compare',
        decoration: const InputDecoration(
          labelText: 'Plain text',
          border: OutlineInputBorder(),
        ),
      ),
    ];
  }
}

/// One of the three named regions, each with a heading (accessibility.md).
class _Part extends StatelessWidget {
  const _Part({
    required this.name,
    required this.node,
    required this.children,
    this.headingLevel = 2,
  });

  final String name;
  final FocusNode node;
  final int headingLevel;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    role: SemanticsRole.region,
    label: name,
    child: Focus(
      focusNode: node,
      child: FocusTraversalGroup(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Heading(name, level: headingLevel),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Android takes a heading from its level, Windows and macOS only from `header`.
class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.level});

  final String text;
  final int level;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      header: true,
      headingLevel: level,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          text,
          style: level == 1 ? styles.headlineMedium : styles.titleLarge,
        ),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.task,
    required this.spoken,
    required this.detail,
    required this.selected,
    required this.onOpen,
    required this.onDone,
    required this.onImportant,
    super.key,
  });

  final SampleTask task;
  final String spoken;
  final String detail;
  final bool selected;
  final VoidCallback onOpen;
  final ValueChanged<bool> onDone;
  final VoidCallback onImportant;

  @override
  Widget build(BuildContext context) => Material(
    child: Row(
      children: [
        Semantics(
          label: 'Completed: ${task.title}',
          child: FocusRing(
            child: Checkbox(
              value: task.done,
              onChanged: (done) => onDone(done!),
            ),
          ),
        ),
        Expanded(
          child: _RowButton(
            spoken: spoken,
            title: task.title,
            detail: detail,
            selected: selected,
            onPressed: onOpen,
          ),
        ),
        SwitchButton(
          label: 'Important: ${task.title}',
          tooltip: 'Important',
          icon: task.important ? Icons.star : Icons.star_border,
          on: task.important,
          onPressed: onImportant,
        ),
      ],
    ),
  );
}

/// A row that is said as one sentence.
class _RowButton extends StatelessWidget {
  const _RowButton({
    required this.spoken,
    required this.title,
    required this.selected,
    required this.onPressed,
    this.detail = '',
  });

  final String spoken;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        label: spoken,
        child: Material(
          color: selected ? theme.colorScheme.secondaryContainer : null,
          child: FocusRing(
            child: InkWell(
              onTap: onPressed,
              child: ExcludeSemantics(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title),
                      if (detail.isNotEmpty)
                        Text(detail, style: theme.textTheme.bodySmall),
                    ],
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
