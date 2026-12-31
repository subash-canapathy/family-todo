import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// One of the app's three parts: Lists, Tasks or Details. A named region that scrolls by itself, and
/// that F6 goes to (docs/design/navigation.md).
class Part extends StatelessWidget {
  const Part({
    required this.name,
    required this.node,
    required this.scroll,
    required this.children,
    this.header,
    this.side = 0,
    super.key,
  });

  final String name;
  final FocusNode node;
  final ScrollController scroll;

  /// Stays in place while the rest scrolls, unless it would leave too little room.
  final Widget? header;

  /// The margin left and right of [children].
  final double side;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final roomy =
        height * 16 / MediaQuery.textScalerOf(context).scale(16) > 480;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      role: SemanticsRole.region,
      label: name,
      child: Focus(
        focusNode: node,
        child: FocusTraversalGroup(
          policy: FocusTraversalGroup.of(context),
          child: CustomScrollView(
            controller: scroll,
            slivers: [
              if (header case final header?)
                roomy
                    ? PinnedHeaderSliver(child: header)
                    : SliverToBoxAdapter(child: header),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: side, vertical: 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
