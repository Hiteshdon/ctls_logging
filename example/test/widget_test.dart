// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:example/main.dart';

void main() {
  testWidgets('CTLS example app renders', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('CTLS Logging Example'), findsOneWidget);

    expect(find.text('Logs'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);

    expect(find.textContaining('Write 10'), findsOneWidget);
  });
}
