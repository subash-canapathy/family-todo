import 'package:material_ui/material_ui.dart';

void main() => runApp(const FamilyToDoApp());

/// Placeholder until the real screens arrive (stories 1.2 and 1.3 in docs/architecture/build-plan.md).
class FamilyToDoApp extends StatelessWidget {
  const FamilyToDoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Family ToDo',
      home: Scaffold(body: Center(child: Text('Family ToDo'))),
    );
  }
}
