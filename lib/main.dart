import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'design/focus_ring.dart';
import 'design/theme.dart';
import 'probe/probe.dart';
import 'probe/probe_page.dart';
import 'st1/sample_list.dart';
import 'st1/st1_screen.dart';
import 'test_build_label.dart';
import 'texts.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  final probe = Probe();
  runApp(FamilyToDoApp(lists: await loadSampleLists(), probe: probe));

  const option = '--probe='; // not shown
  for (final argument in arguments) {
    if (argument.startsWith(option)) {
      unawaited(probe.run(argument.substring(option.length)));
    }
  }
}

/// Shows the ST1 test app, and the system checks of task 1.2d, until the real screens replace them.
class FamilyToDoApp extends StatelessWidget {
  const FamilyToDoApp({required this.lists, this.probe, super.key});

  final List<SampleList> lists;
  final Probe? probe;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: lightTheme,
      darkTheme: darkTheme,
      debugShowCheckedModeBanner: false,
      title: Texts.appName,
      builder: (context, page) =>
          AppTabOrder.around(context, TestBuildLabel.around(context, page)),
      home: St1Screen(lists: lists),
      routes: {
        ProbePage.route: (context) => ProbePage(probe: probe ?? Probe()),
      },
    );
  }
}
