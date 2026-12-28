import 'package:material_ui/material_ui.dart';

/// Draws a ring over its child while the child has the keyboard focus (accessibility.md: 3 px).
class FocusRing extends StatefulWidget {
  const FocusRing({required this.child, super.key});

  final Widget child;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onFocusChange: (focused) => setState(() => _focused = focused),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: _focused
            ? Border.all(color: Theme.of(context).colorScheme.primary, width: 3)
            : null,
      ),
      child: widget.child,
    ),
  );
}
