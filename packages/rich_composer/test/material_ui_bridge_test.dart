import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

/// An app with no `material_ui` ancestors at all, like one built with
/// Flutter's own Material library.
Widget foreignApp(Widget child, {Locale locale = const Locale('ru')}) =>
    WidgetsApp(
      color: const Color(0xFF000000),
      locale: locale,
      supportedLocales: [locale],
      builder: (context, _) => Overlay(
        initialEntries: [
          // Room above and below the field for the popup.
          OverlayEntry(builder: (_) => Center(child: child)),
        ],
      ),
    );

void main() {
  testWidgets('RichComposer works without material_ui ancestors', (
    tester,
  ) async {
    final c = RichComposerController(
      features: [
        ...ComposerFeature.defaults,
        MentionFeature<String>(
          search: (q) => ['Ann'],
          toToken: (s) => TokenData(display: '@$s', data: {'id': s}),
        ),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      foreignApp(RichComposer(controller: c, showToolbar: true)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.showKeyboard(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'hi @an');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.textContaining('Ann').last);
    await tester.pump();
    expect(c.entities.single.type, TypeIds.mention);

    c.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    await tester.pump();
    await tester.pump();
    expect(find.byType(RichToolbar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('the system menu is localised ($platform)', (tester) async {
      final c = RichComposerController(value: RichValue('hello world'));
      addTearDown(c.dispose);
      await tester.pumpWidget(foreignApp(RichComposer(controller: c)));
      await tester.showKeyboard(find.byType(EditableText));
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
      await tester.pump();
      tester.state<EditableTextState>(find.byType(EditableText)).showToolbar();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Копировать'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('a locale without a translation falls back to English', (
    tester,
  ) async {
    final c = RichComposerController(value: RichValue('hello world'));
    addTearDown(c.dispose);
    await tester.pumpWidget(
      foreignApp(RichComposer(controller: c), locale: const Locale('tlh')),
    );
    await tester.showKeyboard(find.byType(EditableText));
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    await tester.pump();
    tester.state<EditableTextState>(find.byType(EditableText)).showToolbar();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Copy'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('materialTheme reaches the field', (tester) async {
    final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3B2E47)),
    );
    await tester.pumpWidget(foreignApp(RichComposer(materialTheme: theme)));
    final context = tester.element(find.byType(EditableText));
    expect(Theme.of(context).colorScheme.primary, theme.colorScheme.primary);
  });

  testWidgets('adds nothing where material_ui is already there', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: RichComposer())),
    );
    final bridge = find.byType(MaterialUiBridge);
    expect(
      find.descendant(
        of: bridge.first,
        matching: find.byWidgetPredicate(
          (w) => w is Material && w.type == MaterialType.transparency,
        ),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: bridge.first, matching: find.byType(Localizations)),
      findsNothing,
    );
  });

  test('debug platform override is reset', () {
    expect(debugDefaultTargetPlatformOverride, isNull);
  });
}
