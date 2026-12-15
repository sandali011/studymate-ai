import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';

void main() {
  testWidgets('StudyMate AI renders login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyMateApp());
    expect(find.text('StudyMate AI'), findsOneWidget);
  });
}
