import 'package:family_todo/main.dart';
import 'package:flutter_test/flutter_test.dart';

import 'st1/support.dart';

void main() {
  testWidgets('the app starts and shows the sample list', (tester) async {
    await tester.pumpWidget(FamilyToDoApp(lists: sampleLists()));
    expect(find.text('Oat milk'), findsOneWidget);
  });
}
