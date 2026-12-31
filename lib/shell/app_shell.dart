import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../design/controls.dart';
import '../design/focus_ring.dart';
import '../design/gallery.dart';
import '../design/icons.dart';
import '../design/pane_divider.dart';
import '../design/row_focus.dart';
import '../design/rows.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../probe/probe_page.dart';
import '../st1/announcer.dart';
import '../st1/note_editor.dart';
import '../st1/print_list.dart';
import '../st1/sample_list.dart';
import '../texts.dart';
import 'part.dart';

typedef PrintList = Future<bool> Function(SampleList list);

Future<bool> printWithSystem(SampleList list) async {
  final fonts = await loadPrintFonts();
  return Printing.layoutPdf(
    name: list.name,
    onLayout: (format) => listAsPdf(list, fonts, format: format),
  );
}

/// The app's layout: Lists, Tasks and Details, side by side or one at a time
/// (docs/design/navigation.md). The lists are made up and nothing is saved until task 3.1b.
class AppShell extends StatefulWidget {
  const AppShell({
    required this.lists,
    this.printList = printWithSystem,
    super.key,
  });

  final List<SampleList> lists;
  final PrintList printList;

  @override
  State<AppShell> createState() => _AppShellState();
}

/// Keeps what a part shows, its place and typed text included, while the layout around it changes.
class _PartState {
  _PartState(String name) : node = _partNode(name);

  static FocusNode _partNode(String name) =>
      FocusNode(debugLabel: name, canRequestFocus: false, skipTraversal: true);

  final key = GlobalKey();
  final FocusNode node;
  final title = FocusNode(debugLabel: 'title', skipTraversal: true);
  final scroll = ScrollController();

  void dispose() {
    node.dispose();
    title.dispose();
    scroll.dispose();
  }
}

class _AppShellState extends State<AppShell> {
  final _announcer = Announcer();
  final _lists = _PartState('Lists'); // not shown
  final _tasks = _PartState('Tasks'); // not shown
  final _details = _PartState('Task details'); // not shown
  final _listRows = RowFocus<SampleList>();
  final _taskRows = RowFocus<SampleTask>();
  final _detailsWidth = ValueNotifier(PaneWidth.details);

  // My Day, once it exists (3.x). Until then the first list with something of everything.
  late SampleList _list = widget.lists.firstWhere(
    (list) =>
        list.tasks.any((task) => task.steps.isNotEmpty && task.note != null),
    orElse: () => widget.lists.first,
  );
  SampleTask? _open;

  /// Whether the one page is Lists.
  bool _onLists = false;
  bool _sidebar = true;

  AppLayout _layout = AppLayout.threePanes;

  /// Whether Details lie over Tasks, or take their place.
  bool get _tasksCovered => _open != null && _layout != AppLayout.threePanes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layout = AppLayout.of(context);
    if (layout == _layout) return;
    _layout = layout;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keepFocusInSight();
    });
  }

  /// After the window changed: a part that is gone or covered can't keep the keyboard focus, or
  /// keys would change what nobody sees.
  void _keepFocusInSight() {
    final onePage = _layout == AppLayout.onePage;
    final listsGone = _lists.node.hasFocus && !(onePage ? _onLists : _sidebar);
    final tasksGone =
        _tasks.node.hasFocus && (_tasksCovered || onePage && _onLists);
    if (!listsGone && !tasksGone) return;
    if (onePage && _onLists) {
      _listRows.focus(_list);
    } else {
      focusAndShow(_tasksCovered ? _details.title : _tasks.title);
    }
  }

  @override
  void dispose() {
    _announcer.dispose();
    _lists.dispose();
    _tasks.dispose();
    _details.dispose();
    _listRows.dispose();
    _taskRows.dispose();
    _detailsWidth.dispose();
    super.dispose();
  }

  /// Changes what is on screen, then moves the focus to where it belongs there.
  void _go(VoidCallback change, [VoidCallback? focus]) {
    setState(change);
    if (focus == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus();
    });
  }

  void _openTask(SampleTask task) => _go(() => _open = task, () {
    _details.scroll.jumpTo(0);
    focusAndShow(_details.title);
  });

  void _closeDetails() {
    if (_open case final task?) {
      _go(() => _open = null, () => _taskRows.focus(task));
    }
  }

  void _openList(SampleList list) {
    _listRows.stopAt(list);
    final onePage = _layout == AppLayout.onePage;
    _go(
      () {
        _list = list;
        _open = null;
        _onLists = false;
      },
      () {
        _tasks.scroll.jumpTo(0);
        if (onePage) focusAndShow(_tasks.title);
      },
    );
  }

  /// One level up. Not from the last level, where Back leaves the app.
  bool get _canGoBack =>
      _open != null || _layout == AppLayout.onePage && !_onLists;

  void _back() {
    if (_open != null) return _closeDetails();
    if (_canGoBack) {
      _go(() => _onLists = true, () => _listRows.focus(_list));
    }
  }

  void _toggleSidebar() {
    if (_layout == AppLayout.onePage) return;
    final leaves = _sidebar && _lists.node.hasFocus;
    _go(
      () => _sidebar = !_sidebar,
      leaves ? () => focusAndShow(_tasks.title) : null,
    );
  }

  void _showSidebar() =>
      _go(() => _sidebar = true, () => _listRows.focus(_list));

  /// Between the parts that are on screen.
  void _movePart(int by) {
    final onePage = _layout == AppLayout.onePage;
    final parts = [
      if (onePage ? _onLists : _sidebar) _lists,
      if (!onePage || !_onLists && _open == null) _tasks,
      if (_open != null) _details,
    ];
    final now = parts.indexWhere((part) => part.node.hasFocus);
    final next = now < 0
        ? (by > 0 ? 0 : parts.length - 1)
        : (now + by) % parts.length;
    final first = parts[next].node.traversalDescendants.firstOrNull;
    if (first != null) focusAndShow(first);
  }

  /// Details would cover the focus in Tasks.
  void _tasksFocused(bool focused) {
    if (focused && _open != null && _layout == AppLayout.twoPanes) {
      setState(() => _open = null);
    }
  }

  void _complete(SampleTask task, {required bool done}) {
    SampleTask? next;
    if (_taskRows.isIn(task)) {
      final card = [
        for (final other in _list.tasks)
          if (other.done == task.done) other,
      ];
      final place = card.indexOf(task);
      next = place + 1 < card.length
          ? card[place + 1]
          : place > 0
          ? card[place - 1]
          : task;
    }
    _go(
      () => task.done = done,
      next == null ? null : () => _taskRows.focus(next!),
    );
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
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f6): () => _movePart(1),
          const SingleActivator(LogicalKeyboardKey.f6, shift: true): () =>
              _movePart(-1),
          SingleActivator(LogicalKeyboardKey.digit1, control: !mac, meta: mac):
              _toggleSidebar,
          mac
              ? const SingleActivator(
                  LogicalKeyboardKey.bracketLeft,
                  meta: true,
                )
              : const SingleActivator(
                  LogicalKeyboardKey.arrowLeft,
                  alt: true,
                ): () {
            if (_layout == AppLayout.onePage) _back();
          },
          const SingleActivator(LogicalKeyboardKey.escape): _closeDetails,
        },
        // Keys only arrive while something inside has the focus, also right after the start.
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          includeSemantics: false,
          child: Scaffold(
            body: SafeArea(
              child: _layout == AppLayout.onePage ? _onePage() : _panes(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _onePage() => Stack(
    fit: StackFit.expand,
    children: [
      _Hidden(when: !_onLists, child: _listsPart()),
      _Hidden(when: _onLists || _open != null, child: _tasksPart()),
      if (_open case final task?) _detailsPart(task),
    ],
  );

  Widget _panes() {
    final tasks = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: _tasksFocused,
      child: _tasksPart(),
    );
    final details = switch (_open) {
      final task? => _detailsPart(task),
      null => null,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hidden(
          when: !_sidebar,
          child: SizedBox(width: PaneWidth.lists, child: _listsPart()),
        ),
        if (_sidebar) const VerticalDivider(),
        Expanded(
          child: details == null
              ? tasks
              : _layout == AppLayout.threePanes
              ? ResizablePanes(
                  paneName: Texts.taskDetailsPane,
                  width: _detailsWidth,
                  main: tasks,
                  pane: details,
                )
              : Stack(
                  children: [
                    Positioned.fill(child: tasks),
                    Positioned.fill(child: _SlideOver(child: details)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _listsPart() => Part(
    key: _lists.key,
    name: Texts.lists,
    node: _lists.node,
    scroll: _lists.scroll,
    side: Space.m,
    children: _listsContent(),
  );

  Widget _tasksPart() => Part(
    key: _tasks.key,
    name: _list.name,
    node: _tasks.node,
    scroll: _tasks.scroll,
    side: isPhoneWidth(context) ? Space.m : Space.xxl,
    header: ListHeader(
      title: _list.name,
      titleNode: _tasks.title,
      colour: _list.colour,
      leading: switch (_layout) {
        AppLayout.onePage => AppIconButton(
          icon: AppIcons.arrowLeft,
          label: Texts.backToLists,
          colour: onListColour,
          onPressed: _back,
        ),
        _ when !_sidebar => AppIconButton(
          icon: AppIcons.panelLeft,
          label: Texts.showLists,
          colour: onListColour,
          onPressed: _showSidebar,
        ),
        _ => null,
      },
      actions: [
        AppButton.onHeader(
          Texts.print,
          icon: AppIcons.printer,
          onPressed: _print,
        ),
      ],
    ),
    children: _tasksContent(),
  );

  Widget _detailsPart(SampleTask task) => ColoredBox(
    key: _details.key,
    color: AppColours.of(context).surface,
    child: Part(
      name: Texts.taskDetails,
      node: _details.node,
      scroll: _details.scroll,
      side: Space.m,
      children: _detailsContent(task),
    ),
  );

  List<Widget> _listsContent() {
    _listRows.arrange(widget.lists, start: _list);
    int open(SampleList list) => list.tasks.where((task) => !task.done).length;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.m, Space.s, 0, Space.s),
        child: AppHeading(
          Texts.lists,
          level: 2,
          style: AppText.label.copyWith(
            color: AppColours.of(context).textQuiet,
          ),
        ),
      ),
      for (final list in widget.lists)
        ArrowRow(
          rows: _listRows,
          row: list,
          child: SidebarRow(
            focusNode: _listRows.node(list),
            spoken: Texts.spokenList(list.name, open(list)),
            title: list.name,
            colour: list.colour,
            emoji: list.emoji,
            count: open(list),
            selected: list == _list,
            onPressed: () => _openList(list),
          ),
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
            MaterialPageRoute<void>(
              builder: (context) => const DesignGallery(),
            ),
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
  }

  List<Widget> _tasksContent() {
    final open = [
      for (final task in _list.tasks)
        if (!task.done) task,
    ];
    final done = [
      for (final task in _list.tasks)
        if (task.done) task,
    ];
    _taskRows.arrange([...open, ...done], start: _open);
    final c = AppColours.of(context);
    return [
      if (!_tasksCovered) AnnouncerText(_announcer),
      if (open.isNotEmpty) RowCard(children: [...open.map(_row)]),
      if (done.isNotEmpty) ...[
        const SizedBox(height: Space.m),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s),
          child: Row(
            children: [
              AppHeading(
                Texts.completed,
                level: 2,
                style: AppText.label.copyWith(color: c.text),
              ),
              const SizedBox(width: Space.s),
              Text(
                '${done.length}',
                semanticsLabel: Texts.spokenCompleted(done.length),
                style: AppText.label.copyWith(
                  color: c.textQuiet,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        RowCard(children: [...done.map(_row)]),
      ],
    ];
  }

  Widget _row(SampleTask task) => ArrowRow(
    // Keeps the keyboard focus when the row moves to the other card.
    key: GlobalObjectKey(task),
    rows: _taskRows,
    row: task,
    onSpace: () => _complete(task, done: !task.done),
    child: TaskRow(
      focusNode: _taskRows.node(task),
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
      onOpen: () => _openTask(task),
      onDone: (done) => _complete(task, done: done),
      onImportant: () => setState(() => task.important = !task.important),
    ),
  );

  List<Widget> _detailsContent(SampleTask task) {
    final onePage = _layout == AppLayout.onePage;
    final title = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s),
      child: AppHeading(
        task.title,
        level: 3,
        node: _details.title,
        style: AppText.paneTitle.copyWith(color: AppColours.of(context).text),
      ),
    );
    return [
      if (onePage) ...[
        Row(
          children: [
            AppIconButton(
              icon: AppIcons.arrowLeft,
              label: Texts.backTo(_list.name),
              colour: _list.colour.mark(context),
              onPressed: _back,
            ),
            const SizedBox(width: Space.s),
            Expanded(
              // The button already says it.
              child: ExcludeSemantics(
                child: Text(
                  _list.name,
                  style: AppText.label.copyWith(
                    color: _list.colour.mark(context),
                  ),
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: Space.m),
          child: title,
        ),
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(width: Space.m),
            Expanded(child: title),
            AppIconButton(
              icon: AppIcons.x,
              label: Texts.closeDetails,
              onPressed: _closeDetails,
            ),
          ],
        ),
      if (_tasksCovered) AnnouncerText(_announcer),
      for (final step in task.steps)
        AppCheckbox.step(
          title: step.title,
          value: step.done,
          onChanged: (done) => setState(() => step.done = done),
        ),
      const SizedBox(height: Space.s),
      NoteEditor(
        key: ObjectKey(task),
        note: task.note,
        announcer: _announcer,
        onEscape: _closeDetails,
        onSidebarKey: _toggleSidebar,
        onChanged: (note) {
          final hadNote = task.note != null;
          task.note = note;
          if (hadNote != (note != null)) setState(() {});
        },
      ),
    ];
  }
}

/// Not on screen, out of reach for keys and screen readers, but as it was when it comes back.
class _Hidden extends StatelessWidget {
  const _Hidden({required this.when, required this.child});

  final bool when;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: when,
    child: ExcludeFocus(
      excluding: when,
      child: TickerMode(enabled: !when, child: child),
    ),
  );
}

/// Details over the right side of Tasks.
class _SlideOver extends StatelessWidget {
  const _SlideOver({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Align(
      alignment: Alignment.centerRight,
      child: TweenAnimationBuilder(
        tween: Tween(begin: const Offset(1, 0), end: Offset.zero),
        duration: motion(context),
        builder: (context, offset, child) =>
            FractionalTranslation(translation: offset, child: child),
        child: SizedBox(
          width: PaneWidth.details + 1,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const VerticalDivider(),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    ),
  );
}
