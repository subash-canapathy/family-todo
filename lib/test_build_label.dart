import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'texts.dart';

/// Puts "Sample data only" above every page, so nobody takes a test build for the real app.
/// Every build works on made-up data until the real drives come in (build plan, 12.6a).
class TestBuildLabel extends StatelessWidget {
  const TestBuildLabel({required this.child, super.key});

  /// For [MaterialApp.builder], which is around all pages and dialogs.
  static Widget around(BuildContext context, Widget? child) =>
      TestBuildLabel(child: child!);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The notice colours in docs/design/design-system.md.
    // On Android the label is behind the clock and battery, so it also chooses how they are drawn.
    final (ground, text, statusBar) = switch (Theme.of(context).brightness) {
      Brightness.light => (
        const Color(0xFFFFF0CC),
        const Color(0xFF4A3500),
        SystemUiOverlayStyle.dark,
      ),
      Brightness.dark => (
        const Color(0xFF3D3110),
        const Color(0xFFFFE3A0),
        SystemUiOverlayStyle.light,
      ),
    };
    return Column(
      children: [
        // Material also gives the text its style: there is no Scaffold out here.
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: statusBar,
          child: Material(
            color: ground,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Semantics(
                    container: true,
                    child: Text(
                      Texts.testBuild,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            // A page hides what was drawn before it from screen readers, up to the nearest container.
            child: Semantics(container: true, child: child),
          ),
        ),
      ],
    );
  }
}
