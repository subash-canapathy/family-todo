import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'controls.dart';
import 'focus_ring.dart';
import 'theme.dart';
import 'tokens.dart';

/// One item of a task's detail line. Items that aren't set are left out.
class RowDetail {
  const RowDetail(this.text, {this.icon, this.overdue = false})
    : category = null;

  const RowDetail.category(this.text, ListColour this.category)
    : icon = null,
      overdue = false;

  final String text;
  final IconData? icon;
  final bool overdue;
  final ListColour? category;
}

/// A task in a list. Without callbacks it is the row of a read-only list.
class TaskRow extends StatefulWidget {
  const TaskRow({
    required this.title,
    required this.spoken,
    this.details = const [],
    this.done = false,
    this.important = false,
    this.selected = false,
    this.assignee,
    this.onOpen,
    this.onDone,
    this.onImportant,
    this.focusNode,
    super.key,
  });

  final String title;

  /// The row as one sentence, for screen readers.
  final String spoken;
  final List<RowDetail> details;
  final bool done;
  final bool important;
  final bool selected;
  final PersonCircle? assignee;
  final VoidCallback? onOpen;
  final ValueChanged<bool>? onDone;
  final VoidCallback? onImportant;

  /// Of the part that opens the task. While it has the focus, the ring is around the whole row.
  final FocusNode? focusNode;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    final row = widget;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RingBox(
        on: _focused,
        child: Material(
          color: row.selected
              ? c.selected
              : _hovered
              ? c.ground
              : c.surface,
          child: Padding(
            padding: const EdgeInsets.only(left: 6, right: Space.s),
            child: Row(
              children: [
                AppCheckbox(
                  label: Texts.completedTask(row.title),
                  value: row.done,
                  onChanged: row.onDone,
                ),
                Expanded(child: _open(context, c)),
                if (row.assignee case final assignee?)
                  Padding(
                    padding: const EdgeInsets.only(left: Space.s),
                    child: assignee,
                  ),
                AppToggle.star(
                  label: Texts.importantTask(row.title),
                  on: row.important,
                  onPressed: row.onImportant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _open(BuildContext context, AppColours c) => MergeSemantics(
    child: Semantics(
      button: true,
      enabled: widget.onOpen != null,
      selected: widget.selected,
      label: widget.spoken,
      child: InkWell(
        focusNode: widget.focusNode,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onTap: widget.onOpen,
        hoverColor: Colors.transparent,
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.title,
                  style:
                      (isPhoneWidth(context)
                              ? AppText.taskTitlePhone
                              : AppText.body)
                          .copyWith(
                            color: widget.done ? c.textQuiet : c.text,
                            decoration: widget.done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                ),
                if (widget.details.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: Space.m,
                    children: [
                      for (final detail in widget.details)
                        _Detail(detail: detail),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Detail extends StatelessWidget {
  const _Detail({required this.detail});

  final RowDetail detail;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    final colour = detail.overdue ? c.overdue : c.textQuiet;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (detail.icon case final icon?)
          Icon(icon, size: AppIconSize.detail, color: colour),
        if (detail.category case final category?)
          _Square(colour: category.mark(context), size: 10),
        const SizedBox(width: Space.xs),
        Flexible(
          child: Text(
            detail.text,
            style: AppText.detail.copyWith(color: colour),
          ),
        ),
      ],
    );
  }
}

class _Square extends StatelessWidget {
  const _Square({required this.colour, required this.size});

  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: colour,
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
  );
}

/// The rows of one group in one card, with lines between them.
class RowCard extends StatelessWidget {
  const RowCard({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Corner.card),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(Corner.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(),
            child,
          ],
        ],
      ),
    );
  }
}

/// A list, or one of the app's own views, in the sidebar.
class SidebarRow extends StatelessWidget {
  const SidebarRow({
    required this.title,
    required this.spoken,
    required this.onPressed,
    this.colour = ListColour.spruce,
    this.emoji,
    this.icon,
    this.trailing,
    this.count,
    this.selected = false,
    this.focusNode,
    super.key,
  });

  final String title;

  /// The row as one sentence, for screen readers.
  final String spoken;
  final FocusNode? focusNode;
  final VoidCallback onPressed;
  final ListColour colour;

  /// Takes the place of the coloured square (docs/design/lists.md).
  final String? emoji;

  /// For the app's own views, which have no colour.
  final IconData? icon;

  /// The people icon of a shared list.
  final IconData? trailing;
  final int? count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    final corners = BorderRadius.circular(Corner.button);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        label: spoken,
        child: Tooltip(
          message: title, // names that are cut short
          excludeFromSemantics: true,
          child: FocusRing(
            child: Material(
              color: selected ? c.selected : Colors.transparent,
              borderRadius: corners,
              child: InkWell(
                focusNode: focusNode,
                onTap: onPressed,
                borderRadius: corners,
                hoverColor: c.selected.withValues(alpha: 0.5),
                child: ExcludeSemantics(
                  child: Container(
                    constraints: BoxConstraints(
                      minHeight: sidebarRowHeight(context),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: Space.m),
                    child: Row(
                      children: [
                        SizedBox(
                          width: AppIconSize.normal,
                          child: Center(
                            child: switch ((emoji, icon)) {
                              (final emoji?, _) => Text(
                                emoji,
                                textScaler: TextScaler.noScaling,
                                style: AppText.label.copyWith(height: 1),
                              ),
                              (_, final icon?) => Icon(icon),
                              _ => _Square(
                                colour: colour.mark(context),
                                size: 14,
                              ),
                            },
                          ),
                        ),
                        const SizedBox(width: Space.m),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.label.copyWith(color: c.text),
                          ),
                        ),
                        if (trailing != null)
                          Padding(
                            padding: const EdgeInsets.only(left: Space.s),
                            child: Icon(trailing, size: 16, color: c.textQuiet),
                          ),
                        if (count != null)
                          Padding(
                            padding: const EdgeInsets.only(left: Space.m),
                            child: Text(
                              '$count',
                              style: AppText.detail.copyWith(
                                color: c.textQuiet,
                              ),
                            ),
                          ),
                      ],
                    ),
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

/// The solid field of a list's colour with its name.
class ListHeader extends StatelessWidget {
  const ListHeader({
    required this.title,
    required this.colour,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.people = const [],
    this.titleNode,
    super.key,
  });

  final String title;
  final ListColour colour;
  final String? subtitle;

  /// The way back, on pages that have one.
  final Widget? leading;

  /// [AppButton.onHeader], or [AppIconButton] in white.
  final List<Widget> actions;
  final List<PersonCircle> people;

  /// Gives the title the focus when its page opens.
  final FocusNode? titleNode;

  @override
  Widget build(BuildContext context) {
    final phone = isPhoneWidth(context);
    final side = phone ? Space.xl : Space.xxl;
    return ColoredBox(
      color: colour.field,
      child: Padding(
        padding: EdgeInsets.fromLTRB(side, Space.s, side, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: targetSize(context)),
              child: Row(
                children: [
                  ?leading,
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      children: actions,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.m),
            AppHeading(
              title,
              level: 1,
              node: titleNode,
              ring: onListColour,
              style: (phone ? AppText.listTitlePhone : AppText.listTitle)
                  .copyWith(color: onListColour),
            ),
            if (subtitle != null || people.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        subtitle ?? '',
                        style: AppText.label.copyWith(
                          color: onListColour,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                    for (final person in people)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.xs),
                        child: person,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
