import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// Says a short message to screen readers and shows it, since every message must also be on screen
/// (accessibility.md).
///
/// Android discourages announcements, so there the visible text is a live region instead.
class Announcer extends ChangeNotifier {
  String _message = '';
  String get message => _message;

  void say(BuildContext context, String message) {
    _message = message;
    notifyListeners();
    if (MediaQuery.supportsAnnounceOf(context)) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        TextDirection.ltr,
      );
    }
  }
}

class AnnouncerText extends StatelessWidget {
  const AnnouncerText(this.announcer, {super.key});

  final Announcer announcer;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: announcer,
    builder: (context, _) => Semantics(
      container: true,
      liveRegion: !MediaQuery.supportsAnnounceOf(context),
      child: announcer.message.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                announcer.message,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
    ),
  );
}
