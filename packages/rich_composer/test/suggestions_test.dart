import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

const users = ['Ann', 'Andrew', 'Bob', 'Natalya'];

List<String> searchUsers(String query) => users
    .where((u) => u.toLowerCase().startsWith(query.toLowerCase()))
    .toList();

MentionFeature<String> mentions({
  FutureOr<List<String>> Function(String)? search,
  Duration debounce = Duration.zero,
  WidgetBuilder? emptyBuilder,
}) => MentionFeature<String>(
  search: search ?? searchUsers,
  debounce: debounce,
  emptyBuilder: emptyBuilder,
  toToken: (name) =>
      TokenData(display: '@$name', data: {'id': name.toLowerCase()}),
  itemBuilder: (context, name, highlighted) => Padding(
    padding: const EdgeInsets.all(12),
    child: Text('user $name${highlighted ? ' *' : ''}'),
  ),
);

final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

Future<RichComposerController> pump(
  WidgetTester tester, {
  List<ComposerFeature>? features,
  ValueChanged<RichValue>? onSubmit,
  FocusNode? focusNode,
  RichSuggestionsBuilder? builder,
  SuggestionPlacement placement = SuggestionPlacement.aboveField,
}) async {
  final c = RichComposerController(features: features ?? [mentions()]);
  addTearDown(c.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: RichComposer(
            controller: c,
            autofocus: true,
            focusNode: focusNode,
            onSubmit: onSubmit,
            suggestionsBuilder: builder,
            suggestionPlacement: placement,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return c;
}

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('opens on the trigger and filters as the user types', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(RichSuggestionList), findsNothing);

    await type(tester, 'hi @');
    expect(find.byType(RichSuggestionList), findsOneWidget);
    expect(find.textContaining('user '), findsNWidgets(4));
    expect(find.text('user Ann *'), findsOneWidget); // first row highlighted

    await type(tester, 'hi @an');
    expect(find.textContaining('user '), findsNWidgets(2));

    await type(tester, 'hi @zz');
    expect(find.byType(RichSuggestionList), findsNothing);
  }, variant: desktop);

  testWidgets('sits above the field and is as wide as it, up to the maximum', (
    tester,
  ) async {
    await pump(tester);
    await type(tester, '@');
    final popup = tester.getRect(find.byType(RichSuggestionList));
    final field = tester.getRect(find.byType(TextField));
    expect(popup.bottom, lessThanOrEqualTo(field.top));
    // The field spans the screen here, so the popup keeps its 8 px margin.
    expect(popup.left, 8);
    expect(popup.width, 360);
  }, variant: desktop);

  testWidgets('its size limits can be set on the composer', (tester) async {
    final c = RichComposerController(features: [mentions()]);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 600,
              child: RichComposer(
                controller: c,
                autofocus: true,
                suggestionsMaxWidth: double.infinity,
                suggestionsMaxHeight: 60,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await type(tester, '@');
    final popup = tester.getRect(find.byType(RichSuggestionList));
    expect(popup.width, 600, reason: 'as wide as the field');
    expect(popup.height, lessThanOrEqualTo(60));
  }, variant: desktop);

  testWidgets('can be placed at the caret', (tester) async {
    await pump(tester, placement: SuggestionPlacement.atCaret);
    await type(tester, 'hello there @');
    final popup = tester.getRect(find.byType(RichSuggestionList));
    final field = tester.getRect(find.byType(EditableText));
    expect(popup.top, greaterThanOrEqualTo(field.top));
    expect(popup.left, greaterThan(field.left));
  }, variant: desktop);

  testWidgets('arrow keys move the highlight and Enter picks', (tester) async {
    final sent = <RichValue>[];
    final c = await pump(tester, onSubmit: sent.add);
    await type(tester, 'hi @an');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text('user Andrew *'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text('user Ann *'), findsOneWidget); // wraps
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(find.text('user Andrew *'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(c.text, 'hi @Andrew ');
    expect(c.entities.single.data['id'], 'andrew');
    expect(c.selection, const TextSelection.collapsed(offset: 11));
    expect(
      sent,
      isEmpty,
      reason: 'Enter must not submit while the popup is open',
    );
    expect(find.byType(RichSuggestionList), findsNothing);

    // With the popup closed, Enter submits again.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(sent.single.text, 'hi @Andrew');
  }, variant: desktop);

  testWidgets('Tab picks the highlighted item', (tester) async {
    final c = await pump(tester);
    await type(tester, '@b');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(c.text, '@Bob ');
  }, variant: desktop);

  testWidgets('Escape closes it, keeps the text and the focus', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final c = await pump(tester, focusNode: focus);
    await type(tester, '@an');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump();
    expect(find.byType(RichSuggestionList), findsNothing);
    expect(c.text, '@an');
    expect(focus.hasFocus, isTrue);

    // It stays closed while the same word is edited.
    await type(tester, '@ann');
    expect(find.byType(RichSuggestionList), findsNothing);
  }, variant: desktop);

  testWidgets('a tap picks and the field keeps the focus', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final c = await pump(tester, focusNode: focus);
    await type(tester, '@');
    await tester.tap(find.text('user Natalya'));
    await tester.pump();
    await tester.pump();
    expect(c.text, '@Natalya ');
    expect(focus.hasFocus, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('hides when the field loses focus', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await pump(tester, focusNode: focus);
    await type(tester, '@');
    expect(find.byType(RichSuggestionList), findsOneWidget);
    focus.unfocus();
    await tester.pump();
    await tester.pump();
    expect(find.byType(RichSuggestionList), findsNothing);
  }, variant: desktop);

  testWidgets('a slow result for an old query is discarded', (tester) async {
    final pending = <String, Completer<List<String>>>{};
    await pump(
      tester,
      features: [
        mentions(
          search: (q) => (pending[q] = Completer<List<String>>()).future,
        ),
      ],
    );
    await type(tester, '@a');
    await type(tester, '@b');
    pending['b']!.complete(['Bob']);
    await tester.pump();
    await tester.pump();
    expect(find.text('user Bob *'), findsOneWidget);

    pending['a']!.complete(['Ann']);
    await tester.pump();
    await tester.pump();
    expect(find.text('user Bob *'), findsOneWidget);
    expect(find.textContaining('Ann'), findsNothing);
  }, variant: desktop);

  testWidgets('search waits for the debounce', (tester) async {
    final queries = <String>[];
    await pump(
      tester,
      features: [
        mentions(
          debounce: const Duration(milliseconds: 200),
          search: (q) {
            queries.add(q);
            return searchUsers(q);
          },
        ),
      ],
    );
    await type(tester, '@a');
    await type(tester, '@an');
    expect(queries, isEmpty);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(queries, ['an']);
    expect(find.byType(RichSuggestionList), findsOneWidget);
  }, variant: desktop);

  testWidgets('a failing search closes the popup', (tester) async {
    await pump(
      tester,
      features: [mentions(search: (q) => throw StateError('offline'))],
    );
    await type(tester, '@a');
    expect(tester.takeException(), isStateError);
    expect(find.byType(RichSuggestionList), findsNothing);
  }, variant: desktop);

  testWidgets('an empty state can be shown', (tester) async {
    await pump(
      tester,
      features: [
        mentions(emptyBuilder: (context) => const Text('No one found')),
      ],
    );
    await type(tester, '@zz');
    expect(find.text('No one found'), findsOneWidget);
  }, variant: desktop);

  testWidgets('emoji use a strip and insert text', (tester) async {
    final c = await pump(
      tester,
      features: [
        EmojiFeature<String>(
          search: (q) => q.startsWith('sm') ? ['😀', '😄', '😁'] : [],
          toText: (e) => e,
        ),
      ],
    );
    await type(tester, ':sm');
    final first = tester.getCenter(find.text('😀'));
    final second = tester.getCenter(find.text('😄'));
    expect(first.dy, second.dy, reason: 'items sit in one row');
    await tester.tap(find.text('😄'));
    await tester.pump();
    expect(c.text, '😄');
    expect(c.entities, isEmpty);
  }, variant: desktop);

  testWidgets('left and right move the highlight in a strip', (tester) async {
    final c = await pump(
      tester,
      features: [
        EmojiFeature<String>(
          search: (q) => ['😀', '😄', '😁'],
          toText: (e) => e,
          itemBuilder: (context, e, highlighted) =>
              Text(highlighted ? '[$e]' : e),
        ),
      ],
    );
    await type(tester, ':sm');
    expect(find.text('[😀]'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('[😄]'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('[😁]'), findsOneWidget, reason: 'wraps around');
    expect(
      c.selection,
      const TextSelection.collapsed(offset: 3),
      reason: 'the caret stays in the query',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.text, '😁');
  }, variant: desktop);

  testWidgets('left and right still move the caret beside a list', (
    tester,
  ) async {
    final c = await pump(tester);
    await type(tester, 'hi @an');
    expect(find.byType(RichSuggestionList), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(c.selection, const TextSelection.collapsed(offset: 5));
  }, variant: desktop);

  testWidgets('a pick can show a second level before inserting', (
    tester,
  ) async {
    const tones = {
      '👍': ['👍🏻', '👍🏿'],
    };
    final picked = <String>[];
    final c = await pump(
      tester,
      features: [
        EmojiFeature<String>(
          search: (q) => ['👍', '🎉'],
          toText: (e) => e,
          onPick: (e, query) {
            picked.add('$e:$query');
            final next = tones[e];
            return next == null ? null : ShowSuggestions(next);
          },
        ),
      ],
    );
    await type(tester, 'ok :th');
    await tester.tap(find.text('👍'));
    await tester.pump();
    await tester.pump();
    // Nothing is inserted yet; the strip shows the variants instead.
    expect(c.text, 'ok :th');
    expect(find.text('🎉'), findsNothing);
    expect(find.text('👍🏻'), findsOneWidget);
    expect(find.text('👍🏿'), findsOneWidget);

    // The keyboard drives the second level like the first.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(c.text, 'ok 👍🏿');
    expect(picked, ['👍:th', '👍🏿:th']);
    expect(find.byType(RichSuggestionList), findsNothing);
  }, variant: desktop);

  testWidgets('typing on replaces the second level with a new search', (
    tester,
  ) async {
    await pump(
      tester,
      features: [
        EmojiFeature<String>(
          search: (q) => q.length > 2 ? ['🎉'] : ['👍'],
          toText: (e) => e,
          onPick: (e, query) =>
              e == '👍' ? const ShowSuggestions(['👍🏻']) : null,
        ),
      ],
    );
    await type(tester, ':th');
    await tester.tap(find.text('👍'));
    await tester.pump();
    expect(find.text('👍🏻'), findsOneWidget);
    await type(tester, ':thu');
    expect(find.text('👍🏻'), findsNothing);
    expect(find.text('🎉'), findsOneWidget);
  }, variant: desktop);

  testWidgets('a pick can close the popup and leave the rest to the app', (
    tester,
  ) async {
    var remove = true;
    final opened = <String>[];
    final c = await pump(
      tester,
      features: [
        EmojiFeature<String>(
          search: (q) => ['animals', 'food'],
          toText: (e) => e,
          onPick: (group, query) {
            opened.add(group);
            return CloseSuggestions(removeText: remove);
          },
        ),
      ],
    );
    await type(tester, 'a :an');
    await tester.tap(find.text('animals'));
    await tester.pump();
    await tester.pump();
    expect(opened, ['animals']);
    expect(c.text, 'a ', reason: 'the shortcode is removed');
    expect(find.byType(RichSuggestionList), findsNothing);

    remove = false;
    await type(tester, 'a :fo');
    await tester.tap(find.text('food'));
    await tester.pump();
    await tester.pump();
    expect(opened, ['animals', 'food']);
    expect(c.text, 'a :fo', reason: 'the shortcode stays as typed');
    expect(find.byType(RichSuggestionList), findsNothing);
    // What the app's own picker would do next.
    c.insertText('🐈');
    expect(c.text, 'a :fo🐈');
  }, variant: desktop);

  testWidgets('the popup can be replaced', (tester) async {
    final c = await pump(
      tester,
      builder: (context, suggestions) => Material(
        child: TextButton(
          onPressed: () => suggestions.pick(suggestions.items.first),
          child: Text('custom ${suggestions.items.length}'),
        ),
      ),
    );
    await type(tester, '@an');
    expect(find.byType(RichSuggestionList), findsNothing);
    await tester.tap(find.text('custom 2'));
    await tester.pump();
    expect(c.text, '@Ann ');
  }, variant: desktop);

  testWidgets('the trigger text is drawn in the accent colour', (tester) async {
    await pump(tester);
    await type(tester, 'hi @an');
    final state = tester.state<EditableTextState>(find.byType(EditableText));
    final spans = (state.renderEditable.text! as TextSpan).children!
        .cast<TextSpan>();
    expect(spans.map((s) => s.text), ['hi ', '@an']);
    expect(spans.last.style?.color, isNotNull);
  }, variant: desktop);

  testWidgets('deleting into a token in the field removes it whole', (
    tester,
  ) async {
    final c = await pump(tester);
    await type(tester, 'hi @an');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.text, 'hi @Ann ');

    await type(tester, 'hi @Ann'); // backspace over the space
    expect(c.entities, hasLength(1));
    await type(tester, 'hi @An'); // backspace into the token
    expect(c.text, 'hi ');
    expect(c.entities, isEmpty);
    final state = tester.state<EditableTextState>(find.byType(EditableText));
    expect(state.textEditingValue.text, 'hi ');
  }, variant: desktop);

  testWidgets('a token carries a semantics label', (tester) async {
    final c = await pump(tester);
    await type(tester, '@an');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final state = tester.state<EditableTextState>(find.byType(EditableText));
    final spans = (state.renderEditable.text! as TextSpan).children!
        .cast<TextSpan>();
    expect(spans.first.text, '@Ann');
    expect(spans.first.semanticsLabel, 'mention @Ann');
    expect(c.entities, hasLength(1));
  }, variant: desktop);
}
