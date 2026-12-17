import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders the highlighted code demo', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Base Code View - Selection Test'), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('Dart'), findsOneWidget);
  });
}
