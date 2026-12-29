import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../design/controls.dart';
import '../design/focus_ring.dart';
import '../design/gallery.dart';
import '../design/icons.dart';
import '../design/pane_divider.dart';
import '../design/rows.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../probe/probe_page.dart';
import '../texts.dart';
import 'announcer.dart';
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
/// notes, printing and screen readers. Nothing is saved. It wears the app's design (story 1.3); the
/// real screens come with epic E3.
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
    for (final part in ['Lists', 'Tasks', 'Task details']) // not shown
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
          ? Texts.printSent
          : Texts.printCancelled;
    } on Exception catch (error) {
      message = Texts.printFailed(error);
    }
    if (mounted) _announcer.say(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final colours = AppColours.of(context);
    final lists = _Part(name: Texts.lists, node: _parts[0], children: _lists());
    final tasks = _Part(
      name: _list.name,
      node: _parts[1],
      header: ListHeader(
        title: _list.name,
        colour: _list.colour,
        actions: [
          AppButton.onHeader(
            Texts.print,
            icon: AppIcons.printer,
            onPressed: _print,
          ),
        ],
      ),
      side: isPhoneWidth(context) ? Space.m : Space.xxl,
      children: _tasks(),
    );
    final details = _Part(
      name: Texts.taskDetails,
      node: _parts[2],
      children: _details(),
    );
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
                final width = layoutWidth(context, size.maxWidth);
                final surfaced = ColoredBox(
                  color: colours.surface,
                  child: details,
                );
                // One page at a time, and details that slide in, come with the shell (3.1a).
                if (width < PaneWidth.twoPanes) {
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [lists, tasks, surfaced],
                    ),
                  );
                }
                final middle = SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tasks,
                      if (width < PaneWidth.threePanes) surfaced,
                    ],
                  ),
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: PaneWidth.lists,
                      child: SingleChildScrollView(child: lists),
                    ),
                    const VerticalDivider(),
                    Expanded(
                      child: width < PaneWidth.threePanes
                          ? middle
                          : ResizablePanes(
                              paneName: Texts.taskDetailsPane,
                              main: middle,
                              pane: ColoredBox(
                                color: colours.surface,
                                child: SingleChildScrollView(child: details),
                              ),
                            ),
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
    for (final list in widget.lists)
      SidebarRow(
        spoken: Texts.spokenList(
          list.name,
          list.tasks.where((task) => !task.done).length,
        ),
        title: list.name,
        colour: list.colour,
        emoji: list.emoji,
        count: list.tasks.where((task) => !task.done).length,
        selected: list == _list,
        onPressed: () => setState(() {
          _list = list;
          _open = _firstToShow(list);
        }),
      ),
    const Padding(
      padding: EdgeInsets.all(Space.m),
      child: Text(Texts.testApp, style: AppText.smallest),
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: AppButton.quiet(
        Texts.designSystem,
        icon: AppIcons.palette,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (context) => const DesignGallery()),
        ),
      ),
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: AppButton.quiet(
        Texts.systemChecks,
        onPressed: () => Navigator.pushNamed(context, ProbePage.route),
      ),
    ),
  ];

  List<Widget> _tasks() {
    final open = [
      for (final task in _list.tasks)
        if (!task.done) _row(task),
    ];
    final done = [
      for (final task in _list.tasks)
        if (task.done) _row(task),
    ];
    return [
      AnnouncerText(_announcer),
      if (open.isNotEmpty) RowCard(children: open),
      if (done.isNotEmpty) ...[
        const SizedBox(height: Space.m),
        Row(
          children: [
            const _Heading(Texts.completed, level: 2),
            const SizedBox(width: Space.s),
            Text(
              '${done.length}',
              semanticsLabel: Texts.spokenCompleted(done.length),
              style: AppText.label.copyWith(
                color: AppColours.of(context).textQuiet,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        RowCard(children: done),
      ],
    ];
  }

  Widget _row(SampleTask task) => TaskRow(
    // Keeps the keyboard focus when the row moves to the other card.
    key: GlobalObjectKey(task),
    title: task.title,
    spoken: task.spoken(_list.today),
    details: [
      if (task.due case final due?)
        RowDetail(
          dueLabel(due, _list.today, done: task.done),
          icon: AppIcons.calendarDays,
          overdue: due.isBefore(_list.today) && !task.done,
        ),
      if (task.steps.isNotEmpty)
        RowDetail(
          Texts.stepsDone(
            task.steps.where((step) => step.done).length,
            task.steps.length,
          ),
          icon: AppIcons.listChecks,
        ),
      if (task.note != null)
        const RowDetail(Texts.note, icon: AppIcons.stickyNote),
    ],
    done: task.done,
    important: task.important,
    selected: task == _open,
    onOpen: () => setState(() => _open = task),
    onDone: (done) => setState(() => task.done = done),
    onImportant: () => setState(() => task.important = !task.important),
  );

  List<Widget> _details() {
    final open = _open;
    if (open == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(Space.m),
          child: Text(Texts.noTaskOpen),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.only(left: Space.m),
        child: _Heading(open.title, level: 3),
      ),
      for (final step in open.steps)
        AppCheckbox.step(
          title: step.title,
          value: step.done,
          onChanged: (done) => setState(() => step.done = done),
        ),
      const SizedBox(height: Space.s),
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
      const SizedBox(height: Space.l),
      // Flutter's own field: what goes wrong here too isn't the note editor's fault.
      TextFormField(
        key: ObjectKey((open, 'plain')), // not shown
        initialValue: Texts.plainFieldStart,
        decoration: const InputDecoration(labelText: Texts.plainField),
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
    this.header,
    this.side = Space.m,
  });

  final String name;
  final FocusNode node;

  /// Takes the place of the plain heading.
  final Widget? header;
  final double side;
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
        policy: AppTabOrder(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: side,
                vertical: Space.m,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (header == null)
                    Padding(
                      padding: const EdgeInsets.only(left: Space.m),
                      child: _Heading(name, level: 2, quiet: true),
                    ),
                  ...children,
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Android takes a heading from its level, Windows and macOS only from `header`.
class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.level, this.quiet = false});

  final String text;
  final int level;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    return Semantics(
      container: true,
      header: true,
      headingLevel: level,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s),
        child: Text(
          text,
          style: (level == 3 ? AppText.paneTitle : AppText.label).copyWith(
            color: quiet ? c.textQuiet : c.text,
          ),
        ),
      ),
    );
  }
}
