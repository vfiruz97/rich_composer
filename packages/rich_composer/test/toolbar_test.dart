import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

Entity bold(int s, int e) => Entity(TypeIds.bold, s, e);
Entity link(int s, int e, String href) =>
    Entity(TypeIds.link, s, e, {'href': href});

final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

Future<RichComposerController> pumpComposer(
  WidgetTester tester, {
  RichValue? value,
  RichComposer Function(RichComposerController c)? build,
}) async {
  final c = RichComposerController(value: value ?? RichValue('hello world'));
  addTearDown(c.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: build?.call(c) ?? RichComposer(controller: c, autofocus: true),
        ),
      ),
    ),
  );
  await tester.pump();
  return c;
}

Future<void> select(
  WidgetTester tester,
  RichComposerController c,
  int a,
  int b,
) async {
  c.selection = TextSelection(baseOffset: a, extentOffset: b);
  await tester.pump(); // schedules the geometry read
  await tester.pump(); // shows the toolbar
}

Finder button(String label) => find.byWidgetPredicate(
  (w) => w is RichToolbarButton && w.item.label == label,
);

StyleState stateOf(WidgetTester tester, String label) {
  final w = tester.widget<RichToolbarButton>(button(label));
  return w.item.stateFor(w.controller);
}

void main() {
  group('visibility', () {
    testWidgets('appears for a selection and hides when it collapses', (
      tester,
    ) async {
      final c = await pumpComposer(tester);
      expect(find.byType(RichToolbar), findsNothing);
      await select(tester, c, 0, 5);
      expect(find.byType(RichToolbar), findsOneWidget);
      await select(tester, c, 2, 2);
      expect(find.byType(RichToolbar), findsNothing);
    }, variant: desktop);

    testWidgets('stays hidden when there are no items to show', (tester) async {
      final c = RichComposerController(
        text: 'hello world',
        features: [
          MentionFeature<String>(
            search: (q) => const ['Ann'],
            toToken: (s) => TokenData(display: '@$s'),
          ),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: RichComposer(controller: c, autofocus: true)),
          ),
        ),
      );
      await tester.pump();
      expect(c.registry.toolbarItems, isEmpty);
      await select(tester, c, 0, 5);
      expect(find.byType(RichToolbar), findsNothing);
    }, variant: desktop);

    testWidgets('sits above the selected text, inside the screen', (
      tester,
    ) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      final toolbar = tester.getRect(find.byType(RichToolbar));
      final field = tester.getRect(find.byType(EditableText));
      expect(toolbar.bottom, lessThanOrEqualTo(field.top + 8));
      expect(toolbar.left, greaterThanOrEqualTo(8));
      expect(toolbar.right, lessThanOrEqualTo(800 - 8));
    }, variant: desktop);

    testWidgets('flips below when there is no room above', (tester) async {
      final c = await pumpComposer(
        tester,
        build: (c) => RichComposer(controller: c, autofocus: true),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: RichComposer(controller: c, autofocus: true),
            ),
          ),
        ),
      );
      await tester.pump();
      await select(tester, c, 0, 5);
      final toolbar = tester.getRect(find.byType(RichToolbar));
      final field = tester.getRect(find.byType(EditableText));
      expect(toolbar.top, greaterThanOrEqualTo(field.top));
    }, variant: desktop);

    testWidgets('hides when the field loses focus', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final c = await pumpComposer(
        tester,
        build: (c) =>
            RichComposer(controller: c, focusNode: focus, autofocus: true),
      );
      await select(tester, c, 0, 5);
      expect(find.byType(RichToolbar), findsOneWidget);
      focus.unfocus();
      await tester.pump();
      await tester.pump();
      expect(find.byType(RichToolbar), findsNothing);
    }, variant: desktop);

    testWidgets('is off on phones by default and can be forced on', (
      tester,
    ) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      expect(find.byType(RichToolbar), findsNothing);

      final d = await pumpComposer(
        tester,
        build: (c) =>
            RichComposer(controller: c, autofocus: true, showToolbar: true),
      );
      await select(tester, d, 0, 5);
      expect(find.byType(RichToolbar), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('showToolbar false disables it', (tester) async {
      final c = await pumpComposer(
        tester,
        build: (c) =>
            RichComposer(controller: c, autofocus: true, showToolbar: false),
      );
      await select(tester, c, 0, 5);
      expect(find.byType(RichToolbar), findsNothing);
    }, variant: desktop);
  });

  group('buttons', () {
    testWidgets('come from the registered features, in order', (tester) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      final labels = tester
          .widgetList<RichToolbarButton>(find.byType(RichToolbarButton))
          .map((b) => b.item.label);
      expect(labels, [
        'Bold',
        'Italic',
        'Underline',
        'Strikethrough',
        'Monospace',
        'Spoiler',
        'Link',
        'Clear formatting',
      ]);
    }, variant: desktop);

    testWidgets('show on, off, mixed and disabled', (tester) async {
      final c = await pumpComposer(
        tester,
        value: RichValue('hello world code', [
          bold(0, 5),
          Entity(TypeIds.code, 12, 16),
        ]),
      );
      await select(tester, c, 0, 5);
      expect(stateOf(tester, 'Bold'), StyleState.on);
      expect(stateOf(tester, 'Italic'), StyleState.off);

      await select(tester, c, 3, 8);
      expect(stateOf(tester, 'Bold'), StyleState.mixed);

      await select(tester, c, 12, 16);
      expect(stateOf(tester, 'Monospace'), StyleState.on);
      expect(stateOf(tester, 'Bold'), StyleState.off);
      expect(stateOf(tester, 'Link'), StyleState.disabled);

      // A disabled button stays visible and does nothing.
      await tester.tap(button('Link'));
      await tester.pump();
      expect(c.entities, [bold(0, 5), Entity(TypeIds.code, 12, 16)]);

      // Bold combines with monospace.
      await tester.tap(button('Bold'));
      await tester.pump();
      expect(c.entities, [
        bold(0, 5),
        bold(12, 16),
        Entity(TypeIds.code, 12, 16),
      ]);
      expect(stateOf(tester, 'Bold'), StyleState.on);
      expect(stateOf(tester, 'Monospace'), StyleState.on);
    }, variant: desktop);

    testWidgets(
      'pressing keeps focus and selection, so styles can be chained',
      (tester) async {
        final focus = FocusNode();
        addTearDown(focus.dispose);
        final c = await pumpComposer(
          tester,
          build: (c) =>
              RichComposer(controller: c, focusNode: focus, autofocus: true),
        );
        await select(tester, c, 0, 5);
        await tester.tap(button('Bold'));
        await tester.pump();
        await tester.tap(button('Italic'));
        await tester.pump();
        expect(c.stylesAt(), {TypeIds.bold, TypeIds.italic});
        expect(focus.hasFocus, isTrue);
        expect(
          c.selection,
          const TextSelection(baseOffset: 0, extentOffset: 5),
        );
        expect(find.byType(RichToolbar), findsOneWidget);
        expect(stateOf(tester, 'Bold'), StyleState.on);

        await tester.tap(button('Bold'));
        await tester.pump();
        expect(c.stylesAt(), {TypeIds.italic});
      },
      variant: desktop,
    );

    testWidgets('monospace keeps the other styles', (tester) async {
      final c = await pumpComposer(
        tester,
        value: RichValue('hello', [bold(0, 5), Entity(TypeIds.italic, 0, 5)]),
      );
      await select(tester, c, 0, 5);
      await tester.tap(button('Monospace'));
      await tester.pump();
      expect(c.entities, [
        bold(0, 5),
        Entity(TypeIds.code, 0, 5),
        Entity(TypeIds.italic, 0, 5),
      ]);
    }, variant: desktop);

    testWidgets('clear formatting removes every style and keeps the toolbar', (
      tester,
    ) async {
      final c = await pumpComposer(
        tester,
        value: RichValue('hello', [bold(0, 5), link(0, 5, 'https://a.b')]),
      );
      await select(tester, c, 0, 5);
      await tester.tap(button('Clear formatting'));
      await tester.pump();
      expect(c.entities, isEmpty);
      expect(find.byType(RichToolbar), findsOneWidget);
    }, variant: desktop);

    testWidgets('tooltips include the shortcut', (tester) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      final b = tester.widget<RichToolbarButton>(button('Bold'));
      expect(b.tooltipFor(TargetPlatform.macOS), 'Bold (⌘B)');
      expect(b.tooltipFor(TargetPlatform.windows), 'Bold (Ctrl+B)');
    }, variant: desktop);

    testWidgets('every label can be given in the app\'s language', (
      tester,
    ) async {
      final c = RichComposerController(
        value: RichValue('hello world'),
        features: const [
          BasicStylesFeature(
            boldLabel: 'Жирный',
            italicLabel: 'Курсив',
            underlineLabel: 'Подчёркнутый',
            strikethroughLabel: 'Зачёркнутый',
          ),
          CodeFeature(label: 'Моноширинный'),
          SpoilerFeature(label: 'Скрытый'),
          LinkFeature(label: 'Ссылка'),
          QuoteFeature(label: 'Цитата'),
          CodeBlockFeature(label: 'Блок кода'),
          ClearFormattingFeature(label: 'Очистить'),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: RichComposer(controller: c, autofocus: true)),
          ),
        ),
      );
      await tester.pump();
      await select(tester, c, 0, 5);
      for (final tooltip in [
        'Жирный (⌘B)',
        'Курсив (⌘I)',
        'Подчёркнутый (⌘U)',
        'Зачёркнутый (⇧⌘X)',
        'Моноширинный (⇧⌘M)',
        'Скрытый (⇧⌘P)',
        'Ссылка (⌘K)',
        'Цитата (⇧⌘B)',
        'Блок кода',
        'Очистить (⇧⌘N)',
      ]) {
        expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
      }
    }, variant: desktop);

    testWidgets('toolbarItems filters and toolbarBuilder replaces the widget', (
      tester,
    ) async {
      final c = await pumpComposer(
        tester,
        build: (c) => RichComposer(
          controller: c,
          autofocus: true,
          toolbarItems: (items) =>
              items.where((i) => i.id == TypeIds.bold).toList(),
          toolbarBuilder: (context, state) => Material(
            child: Text('custom ${state.items.map((i) => i.id).join(',')}'),
          ),
        ),
      );
      await select(tester, c, 0, 5);
      expect(find.text('custom bold'), findsOneWidget);
      expect(find.byType(RichToolbar), findsNothing);
    }, variant: desktop);

    testWidgets('a feature adds its own button', (tester) async {
      final c = RichComposerController(
        text: 'hello',
        features: const [
          BasicStylesFeature(italic: false, underline: false, strike: false),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RichComposer(controller: c, autofocus: true)),
        ),
      );
      await tester.pump();
      await select(tester, c, 0, 5);
      expect(find.byType(RichToolbarButton), findsOneWidget);
    }, variant: desktop);
  });

  group('link row', () {
    testWidgets('applies a normalised link and puts the caret after it', (
      tester,
    ) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      await tester.tap(button('Link'));
      await tester.pump();
      await tester.pump();

      expect(find.byType(LinkPanel), findsOneWidget);
      expect(find.byType(RichToolbarButton), findsNothing);
      expect(c.highlightRange, const TextRange(start: 0, end: 5));
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText).first,
      );
      final painted = (editable.renderEditable.text! as TextSpan).children!
          .cast<TextSpan>();
      expect(painted.first.text, 'hello');
      expect(
        painted.first.style?.backgroundColor,
        isNotNull,
        reason: 'the remembered selection stays visible',
      );

      await tester.enterText(
        find.descendant(
          of: find.byType(LinkPanel),
          matching: find.byType(TextField),
        ),
        'example.com',
      );
      await tester.tap(find.byTooltip('Apply link'));
      await tester.pump();
      await tester.pump();

      expect(c.entities, [link(0, 5, 'https://example.com')]);
      expect(c.selection, const TextSelection.collapsed(offset: 5));
      expect(c.highlightRange, isNull);
      expect(find.byType(RichToolbar), findsNothing);
      // Typing after a link does not extend it.
      expect(c.stylesAt(), isEmpty);
    }, variant: desktop);

    testWidgets('Enter in the URL field confirms', (tester) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 6, 11);
      await tester.tap(button('Link'));
      await tester.pump();
      await tester.pump();
      await tester.enterText(
        find.descendant(
          of: find.byType(LinkPanel),
          matching: find.byType(TextField),
        ),
        'https://flutter.dev/docs',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(c.entities, [link(6, 11, 'https://flutter.dev/docs')]);
    }, variant: desktop);

    testWidgets('an invalid URL changes nothing and keeps the row open', (
      tester,
    ) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      await tester.tap(button('Link'));
      await tester.pump();
      await tester.pump();
      await tester.enterText(
        find.descendant(
          of: find.byType(LinkPanel),
          matching: find.byType(TextField),
        ),
        'not a url',
      );
      await tester.tap(find.byTooltip('Apply link'));
      await tester.pump();
      expect(c.entities, isEmpty);
      expect(find.byType(LinkPanel), findsOneWidget);
    }, variant: desktop);

    testWidgets('back restores the selection and focus', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final c = await pumpComposer(
        tester,
        build: (c) =>
            RichComposer(controller: c, focusNode: focus, autofocus: true),
      );
      await select(tester, c, 0, 5);
      await tester.tap(button('Link'));
      await tester.pump();
      await tester.pump();
      expect(focus.hasFocus, isFalse);

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      expect(c.selection, const TextSelection(baseOffset: 0, extentOffset: 5));
      expect(find.byType(LinkPanel), findsNothing);
      expect(find.byType(RichToolbarButton), findsWidgets);
      expect(c.entities, isEmpty);
    }, variant: desktop);

    testWidgets('Escape closes the row', (tester) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      await tester.tap(button('Link'));
      await tester.pump();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();
      expect(find.byType(LinkPanel), findsNothing);
      expect(c.selection, const TextSelection(baseOffset: 0, extentOffset: 5));
    }, variant: desktop);

    testWidgets('an existing link is pre-filled and can be removed', (
      tester,
    ) async {
      final c = await pumpComposer(
        tester,
        value: RichValue('hello world', [link(0, 5, 'https://a.b')]),
      );
      await select(tester, c, 0, 5);
      expect(stateOf(tester, 'Link'), StyleState.on);
      await tester.tap(button('Link'));
      await tester.pump();
      await tester.pump();
      expect(find.text('https://a.b'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove link'));
      await tester.pump();
      expect(c.entities, isEmpty);
    }, variant: desktop);

    testWidgets('Mod+K opens the row; with the caret in a link it edits it', (
      tester,
    ) async {
      final c = await pumpComposer(
        tester,
        value: RichValue('hello world', [link(0, 5, 'https://a.b')]),
      );
      await select(tester, c, 2, 2);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      await tester.pump();
      expect(find.byType(LinkPanel), findsOneWidget);
      expect(find.text('https://a.b'), findsOneWidget);
    }, variant: desktop);
  });

  group('setLink', () {
    test('normalises, rejects and removes', () {
      final c = RichComposerController(text: 'hello world');
      const range = TextRange(start: 0, end: 5);
      expect(c.setLink('not a url', range: range), isFalse);
      expect(c.setLink('example', range: range), isFalse);
      expect(
        c.setLink('example.com', range: const TextRange.collapsed(2)),
        isFalse,
      );
      expect(c.entities, isEmpty);

      expect(c.setLink(' example.com/a?b=1 ', range: range), isTrue);
      expect(c.linkAt(range), 'https://example.com/a?b=1');
      expect(c.setLink('mailto:a@b.c', range: range), isTrue);
      expect(c.entities, [link(0, 5, 'mailto:a@b.c')]);
      expect(c.setLink('localhost:3000', range: range), isTrue);
      expect(c.linkAt(range), 'https://localhost:3000');

      expect(c.setLink(null, range: range), isTrue);
      expect(c.entities, isEmpty);
    });

    test('uses the feature normaliser', () {
      final c = RichComposerController(
        text: 'hello',
        features: [
          LinkFeature(normalizer: (s) => s.startsWith('app:') ? s : null),
        ],
      );
      const range = TextRange(start: 0, end: 5);
      expect(c.setLink('https://a.b', range: range), isFalse);
      expect(c.setLink('app:home', range: range), isTrue);
    });
  });

  group('context menu', () {
    testWidgets('adds Format, which lists the formatting actions', (
      tester,
    ) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 0, 5);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      state.showToolbar();
      await tester.pumpAndSettle();
      expect(find.text('Format'), findsOneWidget);

      await tester.tap(find.text('Format'));
      await tester.pumpAndSettle();
      expect(find.text('Bold'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);

      await tester.tap(find.text('Bold'));
      await tester.pumpAndSettle();
      expect(c.entities, [bold(0, 5)]);
      expect(find.text('✓ Bold'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('its own labels can be given to the composer', (tester) async {
      final c = await pumpComposer(
        tester,
        build: (c) => RichComposer(
          controller: c,
          autofocus: true,
          formatMenuLabel: 'Формат',
          formatMenuBackLabel: 'Назад',
        ),
      );
      await select(tester, c, 0, 5);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      state.showToolbar();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Формат'));
      await tester.pumpAndSettle();
      expect(find.text('Назад'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('has no Format entry without a selection', (tester) async {
      final c = await pumpComposer(tester);
      await select(tester, c, 2, 2);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      state.showToolbar();
      await tester.pumpAndSettle();
      expect(find.text('Format'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
