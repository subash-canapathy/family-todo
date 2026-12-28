import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'probe.dart';

/// Buttons to try, by hand, what the free builds allow (docs/evals/probe-free-builds.md).
class ProbePage extends StatefulWidget {
  const ProbePage({required this.probe, super.key});

  static const route = '/checks';

  final Probe probe;

  @override
  State<ProbePage> createState() => _ProbePageState();
}

class _ProbePageState extends State<ProbePage> {
  @override
  Widget build(BuildContext context) {
    final probe = widget.probe;
    final android = defaultTargetPlatform == TargetPlatform.android;
    final buttons = {
      'Save a made-up secret': probe.saveSecrets,
      'Read the secret': probe.readSecrets,
      if (android) ...{
        'Set an alarm in 20 seconds': probe.setAlarm,
        'Allow exact alarms': probe.openAlarmSettings,
        'Show the last alarm': probe.lastAlarm,
        'Add the widget': probe.addWidget,
      } else
        'Notify in 20 seconds': probe.notifyWithWindowClosed,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('System checks')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('For testing only. Everything here is made up.'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final MapEntry(:key, :value) in buttons.entries)
                FilledButton(onPressed: value, child: Text(key)),
            ],
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: probe,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final line in probe.lines) SelectableText(line)],
            ),
          ),
        ],
      ),
    );
  }
}
