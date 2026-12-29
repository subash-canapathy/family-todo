import 'package:material_ui/material_ui.dart';

import 'design/focus_ring.dart';
import 'design/theme.dart';
import 'st1/sample_list.dart';
import 'st1/st1_screen.dart';
import 'texts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(FamilyToDoApp(lists: await loadSampleLists()));
}

/// Shows the ST1 test app until the owner decides on stop point 1 (docs/architecture/build-plan.md).
class FamilyToDoApp extends StatelessWidget {
  const FamilyToDoApp({required this.lists, super.key});

  final List<SampleList> lists;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: lightTheme,
      darkTheme: darkTheme,
      debugShowCheckedModeBanner: false,
      title: Texts.appName,
      builder: AppTabOrder.around,
      home: St1Screen(lists: lists),
    );
  }
}
