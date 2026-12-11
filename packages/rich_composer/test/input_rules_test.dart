import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rich_composer/rich_composer.dart';

extension on RichComposerController {
  /// Types [s] one character at a time at the caret, as a keyboard does.
  void type(String s) {
    for (final ch in s.split('')) {
      final at = selection.isValid ? selection.start : text.length;
      value = TextEditingValue(
        text: text.replaceRange(at, selection.isValid ? selection.end : at, ch),
        selection: TextSelection.collapsed(offset: at + 1),
      );
    }
  }
}

void main() {
  test('typing the closing delimiter applies the style', () {
    final c = RichComposerController();
    c.type('say **hi**');
    expect(c.richValue, RichValue('say hi', [Entity(TypeIds.bold, 4, 6)]));
    expect(c.selection, const TextSelection.collapsed(offset: 6));
  });

  test('typing continues without the style', () {
    final c = RichComposerController();
    c.type('**hi** there');
    expect(c.richValue, RichValue('hi there', [Entity(TypeIds.bold, 0, 2)]));
  });

  test('a rule inside styled text keeps the outer style going', () {
    final c = RichComposerController();
    c.toggle(TypeIds.italic);
    c.type('a **b** c');
    expect(
      c.richValue,
      RichValue('a b c', [
        Entity(TypeIds.italic, 0, 5),
        Entity(TypeIds.bold, 2, 3),
      ]),
    );
  });

  test('one undo brings back the typed characters', () {
    final c = RichComposerController();
    c.type('**hi**');
    c.undo();
    expect(c.richValue, RichValue('**hi**'));
    expect(c.selection, const TextSelection.collapsed(offset: 6));
    c.redo();
    expect(c.richValue, RichValue('hi', [Entity(TypeIds.bold, 0, 2)]));
  });

  test('every built-in rule', () {
    final cases = {
      '**a**': TypeIds.bold,
      '__a__': TypeIds.bold,
      '*a*': TypeIds.italic,
      '_a_': TypeIds.italic,
      '~~a~~': TypeIds.strike,
      '`a`': TypeIds.code,
      '||a||': TypeIds.spoiler,
    };
    cases.forEach((typed, type) {
      final c = RichComposerController();
      c.type(typed);
      expect(c.richValue, RichValue('a', [Entity(type, 0, 1)]), reason: typed);
    });
  });

  test('double underscore can mean underline', () {
    final c = RichComposerController(
      features: const [BasicStylesFeature(underscoreUnderline: true)],
    );
    c.type('__a__');
    expect(c.entities, [Entity(TypeIds.underline, 0, 1)]);
  });

  test('the set can be switched off, and so can one rule', () {
    final off = RichComposerController(markdownShortcuts: false);
    off.type('**a** `b`');
    expect(off.richValue, RichValue('**a** `b`'));
    off.markdownShortcuts = true;
    off.type(' *c*');
    expect(off.entities, [Entity(TypeIds.italic, 10, 11)]);

    final one = RichComposerController(
      disabledInputRules: {InputRuleIds.italicUnderscore},
    );
    one.type('_a_ *b*');
    expect(one.richValue, RichValue('_a_ b', [Entity(TypeIds.italic, 4, 5)]));

    final feature = RichComposerController(
      features: const [BasicStylesFeature(markdown: false), CodeFeature()],
    );
    feature.type('**a** `b`');
    expect(
      feature.richValue,
      RichValue('**a** b', [Entity(TypeIds.code, 6, 7)]),
    );
  });

  test('rules follow the registered features', () {
    final c = RichComposerController(
      features: const [BasicStylesFeature(italic: false)],
    );
    c.type('*a* **b**');
    expect(c.richValue, RichValue('*a* b', [Entity(TypeIds.bold, 4, 5)]));
  });

  test('a style typed around monospace wraps it', () {
    final c = RichComposerController();
    c.type('**run `npm`');
    expect(c.richValue, RichValue('**run npm', [Entity(TypeIds.code, 6, 9)]));
    // The rule ended monospace, so the closing stars are outside it.
    c.type(' now**');
    expect(
      c.richValue,
      RichValue('run npm now', [
        Entity(TypeIds.bold, 0, 11),
        Entity(TypeIds.code, 4, 7),
      ]),
    );
  });

  test('inert inside monospace, on whitespace and in snake_case', () {
    final c = RichComposerController();
    c.toggle(TypeIds.code);
    c.type('x **a** _b_');
    expect(
      c.richValue,
      RichValue('x **a** _b_', [Entity(TypeIds.code, 0, 11)]),
    );

    final d = RichComposerController();
    d.type('2 * 3 * 4 and snake_case_name ** **');
    expect(d.entities, isEmpty);
  });

  test('waits for an IME composition to commit', () {
    final c = RichComposerController();
    c.type('**a*');
    c.value = const TextEditingValue(
      text: '**a**',
      selection: TextSelection.collapsed(offset: 5),
      composing: TextRange(start: 4, end: 5),
    );
    expect(c.richValue, RichValue('**a**'));
  });

  test('text inserted in one piece is not converted', () {
    final c = RichComposerController();
    c.value = const TextEditingValue(
      text: '**a**',
      selection: TextSelection.collapsed(offset: 5),
    );
    expect(c.richValue, RichValue('**a**'));
    c.insertText(' *b*');
    expect(c.entities, isEmpty);
  });

  test('a custom rule from a feature', () {
    final c = RichComposerController(features: const [_Arrows()]);
    c.type('a -> b');
    expect(c.text, 'a → b');
    c.undo();
    c.undo();
    expect(c.text, 'a ->');
  });

  group('detected links', () {
    RichComposerController make() => RichComposerController(
      features: const [
        BasicStylesFeature(),
        CodeFeature(),
        LinkFeature(detect: true),
      ],
    );

    test('are found, drawn and kept out of the value', () {
      final c = make();
      c.text = 'see https://x.dev/a_(b). and www.flutter.dev, ok';
      expect(c.entities, isEmpty);
      expect(c.detected, [
        Entity(TypeIds.link, 4, 23, {'href': 'https://x.dev/a_(b)'}),
        Entity(TypeIds.link, 29, 44, {'href': 'https://www.flutter.dev'}),
      ]);
      expect(c.encode(const EntitiesJsonCodec())['entities'], isEmpty);
      expect(
        c.encode(const EntitiesJsonCodec(), includeDetected: true)['entities'],
        hasLength(2),
      );
      expect(
        c.encode(const MarkdownCodec(), includeDetected: true),
        r'see [https://x.dev/a\_(b)](<https://x.dev/a_(b)>). and '
        '[www.flutter.dev](https://www.flutter.dev), ok',
      );
    });

    test('follow the text', () {
      final c = make();
      c.text = 'go to x.dev';
      expect(c.detected, isEmpty);
      c.text = 'go to http://x.dev';
      expect(c.detected, hasLength(1));
      c.value = c.value.copyWith(
        text: 'go to http:/x.dev',
        selection: const TextSelection.collapsed(offset: 11),
      );
      expect(c.detected, isEmpty);
    });

    test('skip monospace and stored links', () {
      final c = make();
      c.richValue = RichValue('http://a.b http://c.d', [
        Entity(TypeIds.code, 0, 10),
        Entity(TypeIds.link, 11, 21, {'href': 'https://elsewhere.dev'}),
      ]);
      expect(c.detected, isEmpty);
    });

    test('are off by default', () {
      final c = RichComposerController()..text = 'http://a.b';
      expect(c.detected, isEmpty);
    });

    testWidgets('are painted in the accent colour', (tester) async {
      final c = make()..text = 'see http://a.b now';
      addTearDown(c.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(builder: (context) => Text.rich(c.toSpan(context))),
        ),
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      final parts = span.children!.cast<TextSpan>();
      expect(parts.map((s) => s.text), ['see ', 'http://a.b', ' now']);
      expect(parts[1].style?.color, isNotNull);
    });
  });
}

class _Arrows extends ComposerFeature {
  const _Arrows();

  @override
  String get id => 'acme.arrows';

  @override
  void register(FeatureRegistry registry) =>
      registry.inputRule(const _ArrowRule());
}

class _ArrowRule extends InputRule {
  const _ArrowRule();

  @override
  String get id => 'acme.arrow';

  @override
  InputRuleResult? apply(RichValue value, int caret, EntityRegistry registry) {
    if (caret < 2 || value.text.substring(caret - 2, caret) != '->') {
      return null;
    }
    return InputRuleResult(
      reconcile(value, TextEdit(caret - 2, caret, '→'), registry),
      caret - 1,
    );
  }
}
