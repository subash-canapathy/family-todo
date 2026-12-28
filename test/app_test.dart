import 'package:family_todo/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the app starts and shows its name', (tester) async {
    await tester.pumpWidget(const FamilyToDoApp());
    expect(find.text('Family ToDo'), findsOneWidget);
  });
}
