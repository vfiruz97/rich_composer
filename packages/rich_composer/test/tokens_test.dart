import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rich_composer/rich_composer.dart';

const users = ['Ann', 'Andrew', 'Bob', 'Natalya'];

List<String> searchUsers(String query) => users
    .where((u) => u.toLowerCase().startsWith(query.toLowerCase()))
    .toList();

TokenData userToken(String name) =>
    TokenData(display: '@$name', data: {'id': name.toLowerCase()});

MentionFeature<String> mentions({
  TokenDeleteMode deleteMode = TokenDeleteMode.removeWhole,
  bool allowSpaces = false,
}) => MentionFeature<String>(
  search: searchUsers,
  toToken: userToken,
  deleteMode: deleteMode,
  allowSpaces: allowSpaces,
);

Entity mention(int start, String name) => Entity(
  TypeIds.mention,
  start,
  start + name.length + 1,
  {'id': name.toLowerCase(), 'display': '@$name'},
);

extension on RichComposerController {
  void type(String inserted) {
    final s = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    value = TextEditingValue(
      text: text.replaceRange(s.start, s.end, inserted),
      selection: TextSelection.collapsed(offset: s.start + inserted.length),
    );
  }

  void backspace() {
    final s = selection;
    final start = s.isCollapsed ? s.start - 1 : s.start;
    value = TextEditingValue(
      text: text.replaceRange(start, s.end, ''),
      selection: TextSelection.collapsed(offset: start),
    );
  }

  void caret(int offset) => selection = TextSelection.collapsed(offset: offset);

  String? get query => activeTrigger.value?.query;
}

RichComposerController withMention({
  TokenDeleteMode deleteMode = TokenDeleteMode.removeWhole,
}) {
  final c = RichComposerController(
    features: [
      ...ComposerFeature.defaults,
      mentions(deleteMode: deleteMode),
    ],
    text: 'hi ',
  );
  c.caret(3);
  c.insertToken(TypeIds.mention, display: '@Ann', data: {'id': 'ann'});
  return c;
}

void main() {
  group('insertToken', () {
    test('inserts the display text, the entity and a trailing space', () {
      final c = withMention();
      expect(c.richValue, RichValue('hi @Ann ', [mention(3, 'Ann')]));
      expect(c.selection, const TextSelection.collapsed(offset: 8));
    });

    test('does not double an existing space', () {
      final c = RichComposerController(features: [mentions()], text: 'a  b');
      c.caret(2);
      c.insertToken(TypeIds.mention, display: '@Ann', data: {'id': 'ann'});
      expect(c.text, 'a @Ann b');
      expect(c.selection, const TextSelection.collapsed(offset: 7));
    });

    test('a token inside bold text stays unstyled, and so does its space', () {
      final c = RichComposerController(
        features: [...ComposerFeature.defaults, mentions()],
        value: RichValue('ab', [Entity(TypeIds.bold, 0, 2)]),
      );
      c.caret(1);
      c.insertToken(TypeIds.mention, display: '@Ann', data: {'id': 'ann'});
      expect(
        c.richValue,
        RichValue('a@Ann b', [
          Entity(TypeIds.bold, 0, 1),
          mention(1, 'Ann'),
          Entity(TypeIds.bold, 6, 7),
        ]),
      );
    });

    test('is one undo step and undo restores the token', () {
      final c = withMention();
      c.undo();
      expect(c.richValue, RichValue('hi '));
      c.redo();
      expect(c.entities, [mention(3, 'Ann')]);
    });
  });

  group('deleting', () {
    test('backspace removes the trailing space, then the whole token', () {
      final c = withMention();
      c.backspace();
      expect(c.richValue, RichValue('hi @Ann', [mention(3, 'Ann')]));
      c.backspace();
      expect(c.richValue, RichValue('hi '));
      expect(c.selection, const TextSelection.collapsed(offset: 3));
      c.undo();
      expect(c.entities, [mention(3, 'Ann')]);
    });

    test('forward delete at the start removes the whole token', () {
      final c = withMention();
      c.value = const TextEditingValue(
        text: 'hi Ann ',
        selection: TextSelection.collapsed(offset: 3),
      );
      expect(c.richValue, RichValue('hi  '));
    });

    test('a selection that cuts into a token deletes all of it', () {
      final c = withMention();
      c.value = const TextEditingValue(
        text: 'hnn ',
        selection: TextSelection.collapsed(offset: 1),
      );
      expect(c.richValue, RichValue('h '));
    });

    test('selectThenRemove selects on the first backspace', () {
      final c = withMention(deleteMode: TokenDeleteMode.selectThenRemove);
      c.backspace(); // the space
      c.backspace();
      expect(c.text, 'hi @Ann');
      expect(c.selection, const TextSelection(baseOffset: 3, extentOffset: 7));
      c.backspace();
      expect(c.richValue, RichValue('hi '));
    });

    test('degradeToText keeps the characters and drops the entity', () {
      final c = withMention(deleteMode: TokenDeleteMode.degradeToText);
      c.backspace();
      c.backspace();
      expect(c.richValue, RichValue('hi @An'));
    });

    test('atomicity waits for an IME composition to commit', () {
      final c = withMention();
      c.value = const TextEditingValue(
        text: 'hi @Anx ',
        selection: TextSelection.collapsed(offset: 7),
        composing: TextRange(start: 6, end: 7),
      );
      // Not expanded to the whole token while composing.
      expect(c.text, 'hi @Anx ');
      expect(c.entities, isEmpty);
    });
  });

  group('caret', () {
    test('never rests inside a token', () {
      final c = withMention();
      c.caret(4);
      expect(c.selection.start, 3);
      c.caret(6);
      expect(c.selection.start, 7);
      expect(c.tokenAt(5), mention(3, 'Ann'));
      expect(c.tokenAt(3), isNull);
      expect(c.tokenAt(7), isNull);
    });

    test('arrow keys step over a token', () {
      final c = withMention();
      c.caret(3);
      c.caret(4); // arrow right
      expect(c.selection.start, 7);
      c.caret(6); // arrow left
      expect(c.selection.start, 3);
    });

    test('a range grows to include a token it cuts', () {
      final c = withMention();
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
      expect(c.selection, const TextSelection(baseOffset: 0, extentOffset: 7));
      c.selection = const TextSelection(baseOffset: 8, extentOffset: 5);
      expect(c.selection, const TextSelection(baseOffset: 8, extentOffset: 3));
    });
  });

  test('select all and bold leaves the mention unstyled', () {
    final c = withMention();
    c.type('x');
    c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    c.toggle(TypeIds.bold);
    expect(c.entities, [
      Entity(TypeIds.bold, 0, 3),
      mention(3, 'Ann'),
      Entity(TypeIds.bold, 7, 9),
    ]);
    expect(c.stateOf(TypeIds.bold), StyleState.on);
    c.selection = const TextSelection(baseOffset: 3, extentOffset: 7);
    expect(c.stateOf(TypeIds.bold), StyleState.disabled);
  });

  group('trigger matching', () {
    RichComposerController make({List<ComposerFeature>? features}) =>
        RichComposerController(
          features: features ?? [...ComposerFeature.defaults, mentions()],
        );

    test('opens on the bare character and tracks the query', () {
      final c = make();
      c.type('hi ');
      expect(c.activeTrigger.value, isNull);
      c.type('@');
      expect(c.query, '');
      expect(c.activeTrigger.value!.range, const TextRange(start: 3, end: 4));
      c.type('an');
      expect(c.query, 'an');
      expect(c.activeTrigger.value!.range, const TextRange(start: 3, end: 6));
      c.backspace();
      expect(c.query, 'a');
    });

    test('needs a word start', () {
      final c = make();
      c.type('mail@an');
      expect(c.activeTrigger.value, isNull);
      c.type('\n@an');
      expect(c.query, 'an');
    });

    test('closes on a space, a moved caret or a deleted character', () {
      final c = make();
      c.type('@an');
      c.type(' ');
      expect(c.activeTrigger.value, isNull);

      c.text = '';
      c.type('@an x');
      c.caret(3);
      expect(c.query, 'an');
      c.caret(5);
      expect(c.activeTrigger.value, isNull);

      c.text = '';
      c.type('@');
      c.backspace();
      expect(c.activeTrigger.value, isNull);
    });

    test('allowSpaces keeps multi-word queries open', () {
      final c = make(features: [mentions(allowSpaces: true)]);
      c.type('@john sm');
      expect(c.query, 'john sm');
    });

    test('rejects characters outside the pattern and long queries', () {
      final c = make();
      c.type('@a!b');
      expect(c.activeTrigger.value, isNull);
      c.text = '';
      c.type('@${'a' * 33}');
      expect(c.activeTrigger.value, isNull);
    });

    test('opens inside styled text; the token then clips the style', () {
      final c = make();
      c.type('x @an');
      c.setStyle(TypeIds.bold, true, range: const TextRange(start: 0, end: 5));
      c.caret(5);
      expect(c.query, 'an');
      c.pickSuggestion(c.activeTrigger.value!, 'Ann');
      expect(c.entities, [Entity(TypeIds.bold, 0, 2), mention(2, 'Ann')]);
    });

    test('stays closed where the token type is excluded', () {
      const sealed = EntityType.style(
        'acme.sealed',
        excludes: {TypeIds.mention},
      );
      final c = make(features: [mentions(), const _TypeOnly(sealed)]);
      c.type('x @an');
      c.setStyle('acme.sealed', true, range: const TextRange(start: 0, end: 5));
      c.caret(5);
      expect(c.activeTrigger.value, isNull);
    });

    test('is not active while the IME is composing or text is selected', () {
      final c = make();
      c.value = const TextEditingValue(
        text: '@a',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 1, end: 2),
      );
      expect(c.activeTrigger.value, isNull);
      c.value = const TextEditingValue(
        text: '@a',
        selection: TextSelection.collapsed(offset: 2),
      );
      expect(c.query, 'a');
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
      expect(c.activeTrigger.value, isNull);
    });

    test('the trigger registered first wins', () {
      final c = make(
        features: [
          TokenFeature<String>(
            typeId: 'acme.first',
            trigger: '@',
            search: (q) => const [],
            toToken: (s) => TokenData(display: s),
          ),
          mentions(),
        ],
      );
      c.type('@a');
      expect(c.activeTrigger.value!.spec.id, 'acme.first');
    });

    test('a command opens only at the start of the text', () {
      final c = make(
        features: [
          CommandFeature<String>(
            search: (q) => ['start', 'help'],
            toToken: (name) => TokenData(display: '/$name'),
          ),
        ],
      );
      c.type('/st');
      expect(c.query, 'st');
      c.text = '';
      c.type('say /st');
      expect(c.activeTrigger.value, isNull);
    });

    test('an emoji shortcode needs two characters', () {
      final c = make(
        features: [
          EmojiFeature<String>(search: (q) => ['😀'], toText: (e) => e),
        ],
      );
      c.type(':s');
      expect(c.activeTrigger.value, isNull);
      c.type('m');
      expect(c.query, 'sm');
    });
  });

  group('picking and dismissing', () {
    test('a pick replaces the query with a token and a space', () {
      final c = RichComposerController(features: [mentions()]);
      c.type('hi @an');
      c.pickSuggestion(c.activeTrigger.value!, 'Ann');
      expect(c.richValue, RichValue('hi @Ann ', [mention(3, 'Ann')]));
      expect(c.selection, const TextSelection.collapsed(offset: 8));
      expect(c.activeTrigger.value, isNull);
    });

    test('an emoji pick inserts plain text', () {
      final c = RichComposerController(
        features: [
          EmojiFeature<String>(search: (q) => ['😀'], toText: (e) => e),
        ],
      );
      c.type('ok :smi');
      c.pickSuggestion(c.activeTrigger.value!, '😀');
      expect(c.richValue, RichValue('ok 😀'));
    });

    test('dismiss keeps the text and stays closed for that word', () {
      final c = RichComposerController(features: [mentions()]);
      c.type('@an');
      c.dismissTrigger();
      expect(c.text, '@an');
      expect(c.activeTrigger.value, isNull);
      c.type('n');
      expect(c.activeTrigger.value, isNull);

      // A new word opens it again.
      c.type(' @b');
      expect(c.query, 'b');

      // So does deleting the trigger character and typing it again.
      c.dismissTrigger();
      c.backspace();
      c.backspace();
      c.type('@');
      expect(c.query, '');
    });

    test('a typed hashtag becomes a token when a space ends it', () {
      final c = RichComposerController(features: const [HashtagFeature()]);
      c.type('see #flutter');
      expect(c.entities, isEmpty);
      c.type(' ');
      expect(
        c.richValue,
        RichValue('see #flutter ', [
          Entity(TypeIds.hashtag, 4, 12, {
            'tag': 'flutter',
            'display': '#flutter',
          }),
        ]),
      );
      expect(c.selection, const TextSelection.collapsed(offset: 13));
      c.type('x');
      expect(c.text, 'see #flutter x');
    });

    test('tokenizeTyped can be switched off', () {
      final c = RichComposerController(
        features: const [HashtagFeature(tokenizeTyped: false)],
      );
      c.type('#flutter ');
      expect(c.entities, isEmpty);
    });

    test('a command can submit on pick', () {
      final c = RichComposerController(
        features: [
          CommandFeature<String>(
            search: (q) => ['start'],
            toToken: (name) =>
                TokenData(display: '/$name', data: {'name': name}),
            submitOnPick: true,
          ),
        ],
      );
      final sent = <RichValue>[];
      c.submissions.listen(sent.add);
      c.type('/st');
      c.pickSuggestion(c.activeTrigger.value!, 'start');
      expect(c.text, isEmpty);
      expect(sent.single.text, '/start');
      expect(sent.single.entities.single.type, TypeIds.command);
    });
  });

  test('tokens survive a JSON round trip', () {
    final c = withMention();
    const codec = EntitiesJsonCodec();
    final other = RichComposerController(features: [mentions()])
      ..decode(codec, c.encode(codec));
    expect(other.richValue, c.richValue);
    expect(c.encode(codec)['entities'], [
      {
        'type': 'mention',
        'offset': 3,
        'length': 4,
        'data': {'id': 'ann', 'display': '@Ann'},
      },
    ]);
  });
}

class _TypeOnly extends ComposerFeature {
  const _TypeOnly(this.type);
  final EntityType type;

  @override
  String get id => type.id;

  @override
  void register(FeatureRegistry registry) => registry.entityType(type);
}
