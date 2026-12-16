import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';

void main() {
  testWidgets('StudyMate AI app builds cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyMateApp());
    await tester.pump();
    expect(find.byType(StudyMateApp), findsOneWidget);
  });
}
