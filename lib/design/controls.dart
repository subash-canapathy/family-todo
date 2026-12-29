import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'focus_ring.dart';
import 'icons.dart';
import 'theme.dart';
import 'tokens.dart';

enum _ButtonLook { filled, outlined, destructive, quiet, onHeader }

/// A button with words. A dialog has one filled button, named after what it does.
class AppButton extends StatelessWidget {
  const AppButton.filled(this.text, {this.onPressed, this.icon, super.key})
    : _look = _ButtonLook.filled;

  const AppButton.outlined(this.text, {this.onPressed, this.icon, super.key})
    : _look = _ButtonLook.outlined;

  /// Deletes something. Never the one that Enter presses.
  const AppButton.destructive(this.text, {this.onPressed, this.icon, super.key})
    : _look = _ButtonLook.destructive;

  /// Only words, like "New list".
  const AppButton.quiet(this.text, {this.onPressed, this.icon, super.key})
    : _look = _ButtonLook.quiet;

  /// White, for a list's header.
  const AppButton.onHeader(this.text, {this.onPressed, this.icon, super.key})
    : _look = _ButtonLook.onHeader;

  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;
  final _ButtonLook _look;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    final enabled = onPressed != null;
    final filled = _look == _ButtonLook.filled && enabled;
    final colour = switch (_look) {
      _ButtonLook.onHeader => onListColour,
      _ when !enabled => c.textQuiet,
      _ButtonLook.filled => c.onPrimary,
      _ButtonLook.destructive => c.overdue,
      _ => c.primary,
    };
    final edge = switch (_look) {
      _ButtonLook.outlined => c.controlEdge,
      _ButtonLook.destructive => enabled ? c.overdue : c.controlEdge,
      _ButtonLook.filled when !enabled => c.controlEdge,
      _ => null,
    };
    return FocusRing(
      colour: filled || _look == _ButtonLook.onHeader ? colour : null,
      inset: filled ? 2 : 0, // at the very edge it would melt into the page
      child: TextButton(
        onPressed: onPressed,
        style: ButtonStyle(
          textStyle: const WidgetStatePropertyAll(AppText.label),
          foregroundColor: WidgetStatePropertyAll(colour),
          iconColor: WidgetStatePropertyAll(colour),
          backgroundColor: WidgetStatePropertyAll(filled ? c.primary : null),
          overlayColor: _hover(colour),
          side: edge == null
              ? null
              : WidgetStatePropertyAll(BorderSide(color: edge)),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(Corner.button)),
            ),
          ),
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(
              horizontal: edge != null || filled ? 18 : Space.m,
              vertical: Space.s,
            ),
          ),
          minimumSize: WidgetStatePropertyAll(Size.square(targetSize(context))),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppIconSize.normal),
              const SizedBox(width: Space.s),
            ],
            Flexible(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

WidgetStateProperty<Color?> _hover(Color colour) =>
    WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)
          ? colour.withValues(alpha: 0.1)
          : Colors.transparent,
    );

/// A button that is only an icon, with its name as tooltip and for screen readers.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    required this.icon,
    required this.label,
    this.onPressed,
    this.colour,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// `text` when not given; white on a list's header.
  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: label,
        child: _IconTarget(
          tooltip: label,
          ring: colour,
          onPressed: onPressed,
          child: Icon(
            icon,
            color: onPressed == null ? c.textQuiet : colour ?? c.text,
          ),
        ),
      ),
    );
  }
}

/// An icon that is on or off. Said as a switch: Flutter doesn't pass a button's pressed state on to
/// Windows and macOS.
class AppToggle extends StatelessWidget {
  const AppToggle({
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.on,
    required this.onPressed,
    super.key,
  }) : _star = false;

  /// Marks a task as important.
  const AppToggle.star({
    required this.label,
    required this.on,
    required this.onPressed,
    super.key,
  }) : tooltip = Texts.important,
       icon = on ? AppIcons.starFilled : AppIcons.star,
       _star = true;

  final String label;
  final String tooltip;
  final IconData icon;
  final bool on;
  final VoidCallback? onPressed;
  final bool _star;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    final colour = switch ((_star, on)) {
      _ when onPressed == null => c.textQuiet,
      (true, true) => c.star,
      (true, false) => c.controlEdge,
      (false, _) => c.text,
    };
    return MergeSemantics(
      child: Semantics(
        label: label,
        toggled: on,
        enabled: onPressed != null,
        child: _IconTarget(
          tooltip: tooltip,
          onPressed: onPressed,
          decoration: on && !_star && onPressed != null
              ? BoxDecoration(
                  color: c.selected,
                  border: Border.all(color: c.primary),
                  borderRadius: BorderRadius.circular(Corner.button),
                )
              : null,
          child: Icon(icon, color: colour),
        ),
      ),
    );
  }
}

class _IconTarget extends StatelessWidget {
  const _IconTarget({
    required this.tooltip,
    required this.onPressed,
    required this.child,
    this.ring,
    this.decoration,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Color? ring;
  final Decoration? decoration;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    excludeFromSemantics: true,
    child: FocusRing(
      colour: ring,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(Corner.button),
          overlayColor: _hover(ring ?? AppColours.of(context).text),
          child: Container(
            width: targetSize(context),
            height: targetSize(context),
            decoration: decoration,
            alignment: Alignment.center,
            child: ExcludeSemantics(child: child),
          ),
        ),
      ),
    ),
  );
}

/// The rounded square of a task or a step. [text] makes the words beside it part of the control.
class AppCheckbox extends StatefulWidget {
  const AppCheckbox({
    required this.label,
    required this.value,
    required this.onChanged,
    this.size = 22,
    this.text,
    super.key,
  });

  /// A step of a task: its title is beside the box.
  const AppCheckbox.step({
    required String title,
    required this.value,
    required this.onChanged,
    super.key,
  }) : label = title,
       text = title,
       size = 18;

  /// What a screen reader says.
  final String label;
  final String? text;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final double size;

  @override
  State<AppCheckbox> createState() => _AppCheckboxState();
}

class _AppCheckboxState extends State<AppCheckbox> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    final AppCheckbox(:value, :onChanged, :size, :text) = widget;
    final enabled = onChanged != null;
    final target = targetSize(context);
    final box = SizedBox.square(
      dimension: target,
      child: Center(
        child: SizedBox.square(
          dimension: size,
          child: RingBox(
            on: _focused,
            // On the coloured box the ring goes a little inside, where it can be seen.
            colour: value && enabled ? c.onPrimary : c.primary,
            corner: Corner.checkbox,
            inset: value && enabled ? 1.5 : 0,
            child: AnimatedContainer(
              duration: motion(context),
              decoration: BoxDecoration(
                color: value && enabled ? c.primary : null,
                border: value && enabled
                    ? null
                    : Border.all(
                        color: enabled ? c.controlEdge : c.textQuiet,
                        width: 2,
                      ),
                borderRadius: BorderRadius.circular(Corner.checkbox),
              ),
              alignment: Alignment.center,
              child: value
                  ? Icon(
                      AppIcons.check,
                      size: size - 6,
                      color: enabled ? c.onPrimary : c.textQuiet,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        label: widget.label,
        checked: value,
        enabled: enabled,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? () => onChanged(!value) : null,
            onFocusChange: (focused) => setState(() => _focused = focused),
            borderRadius: BorderRadius.circular(Corner.button),
            overlayColor: _hover(c.text),
            child: ExcludeSemantics(
              child: text == null
                  ? box
                  : Row(
                      children: [
                        box,
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: Space.s,
                            ),
                            child: Text(
                              text,
                              style: AppText.body.copyWith(
                                color: value ? c.textQuiet : c.text,
                                decoration: value
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A person's initials in a circle: circles are people, squares are tasks.
class PersonCircle extends StatelessWidget {
  const PersonCircle({
    required this.name,
    required this.initials,
    required this.colour,
    this.size = 28,
    this.onHeader = false,
    super.key,
  });

  final String name;
  final String initials;
  final ListColour colour;
  final double size;

  /// Adds a white edge, for a header that may have the same colour.
  final bool onHeader;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: name,
    excludeFromSemantics: true,
    child: Semantics(
      container: true,
      image: true,
      label: name,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colour.field,
          shape: BoxShape.circle,
          border: onHeader ? Border.all(color: onListColour, width: 2) : null,
        ),
        child: ExcludeSemantics(
          child: Text(
            initials,
            // The circle doesn't grow with the text; the name is in the tooltip.
            textScaler: TextScaler.noScaling,
            style: AppText.smallest.copyWith(
              color: onListColour,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Says what happened, whether work is safe, and what to do.
class AppNotice extends StatelessWidget {
  const AppNotice(this.text, {this.icon, this.action, super.key});

  final String text;
  final IconData? icon;

  /// One button that helps, usually [AppButton.outlined].
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = AppColours.of(context);
    return Container(
      padding: const EdgeInsets.all(Space.m),
      decoration: BoxDecoration(
        color: c.notice,
        borderRadius: BorderRadius.circular(Corner.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? AppIcons.circleAlert, color: c.onNotice),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: AppText.body.copyWith(color: c.onNotice)),
                if (action case final action?) ...[
                  const SizedBox(height: Space.s),
                  Material(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(Corner.button),
                    child: action,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One line of a menu, inside a [MenuAnchor].
class AppMenuItem extends StatelessWidget {
  const AppMenuItem(this.text, {this.onPressed, this.icon, super.key});

  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FocusRing(
    child: MenuItemButton(
      onPressed: onPressed,
      // The ring is for the keyboard, not for the mouse.
      requestFocusOnHover: false,
      leadingIcon: icon == null ? null : Icon(icon),
      child: Text(text),
    ),
  );
}

/// Asks before doing something. Gives true when [action] was pressed.
class AppDialog extends StatelessWidget {
  const AppDialog({
    required this.title,
    required this.text,
    required this.action,
    this.destructive = false,
    super.key,
  });

  final String title;
  final String text;

  /// Named after what it does, never "OK".
  final String action;
  final bool destructive;

  Future<bool> show(BuildContext context) async =>
      await showDialog<bool>(context: context, builder: (_) => this) ?? false;

  @override
  Widget build(BuildContext context) {
    void confirm() => Navigator.pop(context, true);
    return AlertDialog(
      title: Semantics(header: true, headingLevel: 1, child: Text(title)),
      content: SingleChildScrollView(child: Text(text)),
      actions: [
        AppButton.outlined(
          Texts.cancel,
          onPressed: () => Navigator.pop(context, false),
        ),
        destructive
            ? AppButton.destructive(action, onPressed: confirm)
            : AppButton.filled(action, onPressed: confirm),
      ],
    );
  }
}
