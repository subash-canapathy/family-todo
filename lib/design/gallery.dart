import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'icons.dart';
import 'rows.dart';
import 'theme.dart';
import 'tokens.dart';

/// Every colour, text style and control on one page, to compare with design/light/system.png. Goes
/// away with lib/st1, when the real screens use them all.
class DesignGallery extends StatefulWidget {
  const DesignGallery({super.key});

  @override
  State<DesignGallery> createState() => _DesignGalleryState();
}

class _DesignGalleryState extends State<DesignGallery> {
  bool _done = false;
  bool _important = false;
  bool _step = true;
  bool _bold = true;
  String _answer = '';

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListHeader(
              title: 'Design system',
              subtitle: 'Every control, in the colours your system asks for',
              colour: ListColour.plum,
              people: const [_maya, _daniel, _priya],
              leading: AppIconButton(
                icon: AppIcons.arrowLeft,
                label: 'Back',
                colour: onListColour,
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.l),
              child: LayoutBuilder(
                builder: (context, size) {
                  final first = _column([_colours(context), _type(), _icons()]);
                  final second = _column([
                    _rows(),
                    _buttons(context),
                    _fields(),
                    _notices(),
                    _sidebar(),
                  ]);
                  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                  if (size.maxWidth < 900 * scale) {
                    return _column([first, second]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: first),
                      const SizedBox(width: Space.xxl),
                      Expanded(child: second),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  Widget _colours(BuildContext context) {
    final c = AppColours.of(context);
    return _Section('Colours', [
      Wrap(
        spacing: Space.m,
        runSpacing: Space.m,
        children: [
          for (final (name, colour) in [
            ('Ground', c.ground),
            ('Surface', c.surface),
            ('Text', c.text),
            ('Quiet text', c.textQuiet),
            ('Control edge', c.controlEdge),
            ('Primary', c.primary),
            ('Selected', c.selected),
            ('Star', c.star),
            ('Overdue', c.overdue),
            ('Notice', c.notice),
          ])
            SizedBox(
              width: 100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: colour,
                      border: Border.all(color: c.line),
                      borderRadius: BorderRadius.circular(Corner.button),
                    ),
                  ),
                  Text(name, style: AppText.detail),
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: Space.l),
      Wrap(
        spacing: Space.s,
        runSpacing: Space.s,
        children: [
          for (final colour in ListColour.values)
            Container(
              padding: const EdgeInsets.all(Space.m),
              decoration: BoxDecoration(
                color: colour.field,
                borderRadius: BorderRadius.circular(Corner.button),
              ),
              child: Text(
                colour.label,
                style: AppText.label.copyWith(color: onListColour),
              ),
            ),
        ],
      ),
    ]);
  }

  Widget _type() => const _Section('Type: Atkinson Hyperlegible Next', [
    Text('List title', style: AppText.listTitle),
    Text('Task title in details', style: AppText.paneTitle),
    Text('Task and body text', style: AppText.body),
    Text('Sidebar and buttons', style: AppText.label),
    Text('Task details line', style: AppText.detail),
    Text('Sync status, smallest', style: AppText.smallest),
    Text('Easy to tell apart: I l 1, O 0', style: AppText.body),
  ]);

  Widget _icons() => _Section('Icons: Lucide', [
    Wrap(
      spacing: Space.l,
      runSpacing: Space.l,
      children: [
        for (final icon in const [
          AppIcons.sun,
          AppIcons.star,
          AppIcons.calendarDays,
          AppIcons.user,
          AppIcons.inbox,
          AppIcons.listChecks,
          AppIcons.bell,
          AppIcons.repeat,
          AppIcons.tag,
          AppIcons.stickyNote,
          AppIcons.users,
          AppIcons.userPlus,
          AppIcons.search,
          AppIcons.settings,
          AppIcons.lightbulb,
          AppIcons.cloudCheck,
          AppIcons.cloudUpload,
          AppIcons.cloudOff,
          AppIcons.trash2,
          AppIcons.printer,
        ])
          Icon(icon),
      ],
    ),
  ]);

  Widget _rows() => _Section('Task rows', [
    RowCard(
      children: [
        TaskRow(
          title: 'Try this one',
          spoken: 'Try this one, ${_done ? 'completed' : 'not completed'}',
          details: const [
            RowDetail('Wed, Dec 30', icon: AppIcons.calendarDays),
            RowDetail('1 of 3', icon: AppIcons.listChecks),
            RowDetail.category('Errands', ListColour.ocean),
          ],
          done: _done,
          important: _important,
          assignee: const PersonCircle(
            name: 'Priya',
            initials: 'P',
            colour: ListColour.plum,
          ),
          onOpen: () {},
          onDone: (done) => setState(() => _done = done),
          onImportant: () => setState(() => _important = !_important),
        ),
        TaskRow(
          title: 'Selected',
          spoken: 'Selected, not completed, important',
          selected: true,
          important: true,
          onOpen: () {},
          onDone: (_) {},
          onImportant: () {},
        ),
        TaskRow(
          title: 'Overdue',
          spoken: 'Overdue, not completed, overdue, yesterday',
          details: const [
            RowDetail(
              'Overdue, yesterday',
              icon: AppIcons.calendarDays,
              overdue: true,
            ),
          ],
          onOpen: () {},
          onDone: (_) {},
          onImportant: () {},
        ),
        TaskRow(
          title: 'Not synced yet',
          spoken: 'Not synced yet, not completed, waiting to sync',
          details: const [
            RowDetail('Waiting to sync', icon: AppIcons.cloudUpload),
          ],
          onOpen: () {},
          onDone: (_) {},
          onImportant: () {},
        ),
        TaskRow(
          title: 'Completed',
          spoken: 'Completed, completed',
          done: true,
          onOpen: () {},
          onDone: (_) {},
          onImportant: () {},
        ),
        TaskRow(
          title: 'In a read-only list',
          spoken: 'In a read-only list, not completed',
          onOpen: () {},
        ),
      ],
    ),
    AppCheckbox.step(
      title: 'A step of a task',
      value: _step,
      onChanged: (done) => setState(() => _step = done),
    ),
  ]);

  Widget _buttons(BuildContext context) => _Section('Buttons and menus', [
    Wrap(
      spacing: Space.m,
      runSpacing: Space.m,
      children: [
        AppButton.filled(
          'Share list',
          onPressed: () => _ask(
            const AppDialog(
              title: 'Share New Year dinner?',
              text: 'Daniel will be able to see and change this list.',
              action: 'Share list',
            ),
          ),
        ),
        AppButton.outlined('Cancel', onPressed: () {}),
        AppButton.destructive(
          'Delete list',
          onPressed: () => _ask(
            const AppDialog(
              title: 'Delete New Year dinner?',
              text: 'You can bring it back for 30 days.',
              action: 'Delete list',
              destructive: true,
            ),
          ),
        ),
        AppButton.quiet('New list', icon: AppIcons.plus, onPressed: () {}),
        const AppButton.filled('Not available'),
        AppToggle(
          label: 'Bold',
          tooltip: 'Bold',
          icon: AppIcons.bold,
          on: _bold,
          onPressed: () => setState(() => _bold = !_bold),
        ),
        MenuAnchor(
          menuChildren: [
            MenuItemButton(
              leadingIcon: const Icon(AppIcons.sun),
              onPressed: () {},
              child: const Text('Add to My Day'),
            ),
            MenuItemButton(
              leadingIcon: const Icon(AppIcons.trash2),
              onPressed: () {},
              child: const Text('Delete task'),
            ),
          ],
          builder: (context, menu, _) => AppIconButton(
            icon: AppIcons.ellipsis,
            label: 'More actions',
            onPressed: menu.isOpen ? menu.close : menu.open,
          ),
        ),
      ],
    ),
    Semantics(liveRegion: true, child: Text(_answer, style: AppText.detail)),
  ]);

  Future<void> _ask(AppDialog dialog) async {
    final yes = await dialog.show(context);
    if (mounted) {
      setState(
        () => _answer = yes ? 'You chose ${dialog.action}' : 'Cancelled',
      );
    }
  }

  Widget _fields() => const _Section('Fields', [
    TextField(
      decoration: InputDecoration(
        labelText: 'List name',
        hintText: 'Groceries',
      ),
    ),
    SizedBox(height: Space.m),
    TextField(
      decoration: InputDecoration(
        labelText: 'Email address',
        errorText: 'Write the whole address, like maya@example.com',
      ),
    ),
  ]);

  Widget _notices() => _Section('Notices', [
    const AppNotice(
      "You're offline. Your changes are safe on this device and will sync when you're back.",
      icon: AppIcons.cloudOff,
    ),
    const SizedBox(height: Space.m),
    AppNotice(
      '2 reminders went off while the app was closed.',
      icon: AppIcons.bell,
      action: AppButton.outlined('Show', onPressed: () {}),
    ),
  ]);

  Widget _sidebar() => _Section('Sidebar', [
    SidebarRow(
      title: 'My Day',
      spoken: 'My Day, 4 open tasks',
      icon: AppIcons.sun,
      count: 4,
      onPressed: () {},
    ),
    SidebarRow(
      title: 'New Year dinner',
      spoken: 'New Year dinner, shared list, 5 open tasks',
      colour: ListColour.plum,
      trailing: AppIcons.users,
      count: 5,
      selected: true,
      onPressed: () {},
    ),
    SidebarRow(
      title: 'Groceries',
      spoken: 'Groceries, 8 open tasks',
      emoji: '🛒',
      count: 8,
      onPressed: () {},
    ),
  ]);
}

const _maya = PersonCircle(
  name: 'Maya',
  initials: 'M',
  colour: ListColour.ocean,
  onHeader: true,
);
const _daniel = PersonCircle(
  name: 'Daniel',
  initials: 'D',
  colour: ListColour.brick,
  onHeader: true,
);
const _priya = PersonCircle(
  name: 'Priya',
  initials: 'P',
  colour: ListColour.plum,
  onHeader: true,
);

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.xxl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          headingLevel: 2,
          child: Text(title, style: AppText.paneTitle),
        ),
        const SizedBox(height: Space.m),
        ...children,
      ],
    ),
  );
}
