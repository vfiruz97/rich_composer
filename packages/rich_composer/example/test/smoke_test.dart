import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';
import 'package:rich_composer_example/main.dart';

void main() {
  for (final title in [
    'Full-featured composer',
    'Mentions only',
    r'Custom token: $ticker',
  ]) {
    testWidgets('$title opens and shows its output', (tester) async {
      await tester.pumpWidget(const ExampleApp());
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.byType(RichComposer), findsOneWidget);
      expect(find.text('(empty)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'hello');
      await tester.pump();
      expect(find.text('hello'), findsWidgets);
      await tester.tap(find.text('JSON'));
      await tester.pumpAndSettle();
      expect(find.textContaining('"text": "hello"'), findsOneWidget);
    });
  }
}
