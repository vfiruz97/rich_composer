import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

void main() {
  group('line start rules', lineStartRules);
  final registry = StandardTypes.registry();
  const bold = DelimiterRule(id: 'b', delimiter: '**', typeId: 'bold');
  const italic = DelimiterRule(id: 'i', delimiter: '*', typeId: 'italic');
  const under =
      DelimiterRule(id: 'u', delimiter: '_', typeId: 'italic', wordStart: true);
  const code = DelimiterRule(id: 'c', delimiter: '`', typeId: 'code');

  /// Applies [rule] to [text] with the caret at the end.
  RichValue? run(InputRule rule, String text,
          [List<Entity> entities = const []]) =>
      rule.apply(RichValue(text, entities), text.length, registry)?.value;

  test('wraps the text and removes the delimiters', () {
    final r = bold.apply(RichValue('say **hi there**'), 16, registry)!;
    expect(r.value, RichValue('say hi there', [Entity('bold', 4, 12)]));
    expect(r.caret, 12);
    expect(r.endedTypes, {'bold'});
  });

  test('fires at the caret, not only at the end of the text', () {
    final r = bold.apply(RichValue('a **b** c'), 7, registry)!;
    expect(r.value, RichValue('a b c', [Entity('bold', 2, 3)]));
    expect(r.caret, 3);
  });

  test('a single star waits while a double one is being typed', () {
    expect(run(italic, '**bold*'), isNull);
    expect(run(italic, '**bold**'), isNull);
    expect(run(bold, '**bold**'), RichValue('bold', [Entity('bold', 0, 4)]));
    expect(run(italic, '*it*'), RichValue('it', [Entity('italic', 0, 2)]));
  });

  test('does not fire on empty, spaced or multi-line content', () {
    for (final s in [
      '****',
      '** **',
      '** a**',
      '**a **',
      '**a\nb**',
      'a**',
      '**'
    ]) {
      expect(run(bold, s), isNull, reason: s);
    }
    expect(run(italic, '2 * 3 * 4 *'), isNull);
    expect(run(italic, '2 * 3*'), isNull);
  });

  test('picks the nearest usable opener', () {
    expect(run(italic, '2 * 3 *4*'),
        RichValue('2 * 3 4', [Entity('italic', 6, 7)]));
  });

  test('underscores inside words are left alone', () {
    expect(run(under, 'snake_case_'), isNull);
    expect(run(under, 'a _b_'), RichValue('a b', [Entity('italic', 2, 3)]));
    expect(run(under, '_b_'), RichValue('b', [Entity('italic', 0, 1)]));
    expect(run(under, 'é_b_'), isNull);
  });

  test('keeps styles already inside', () {
    expect(
      run(bold, '**a b**', [Entity('italic', 2, 3)]),
      RichValue('a b', [Entity('bold', 0, 3), Entity('italic', 0, 1)]),
    );
  });

  test('is inert inside code and across a mention', () {
    // A delimiter inside literal text is text, wherever the other one is.
    expect(run(bold, 'x **a**', [Entity('code', 0, 7)]), isNull);
    expect(run(bold, '**a**', [Entity('code', 2, 5)]), isNull);
    expect(run(bold, '**a**', [Entity('code', 0, 3)]), isNull);
    final mention = Entity('mention', 2, 6, {'display': '@Ann'});
    expect(run(bold, '**@Ann**', [mention]), isNull);
  });

  test('wraps code that lies between the delimiters', () {
    expect(
      run(bold, '**a**', [Entity('code', 2, 3)]),
      RichValue('a', [Entity('bold', 0, 1), Entity('code', 0, 1)]),
    );
    // Monospace combines with the styles under it.
    expect(
      run(code, '`x`', [Entity('bold', 0, 3)]),
      RichValue('x', [Entity('bold', 0, 1), Entity('code', 0, 1)]),
    );
  });
}

void lineStartRules() {
  final registry = StandardTypes.registry();
  final quote = LineStartRule(id: 'q', pattern: RegExp('> '), typeId: 'quote');
  final fence = LineStartRule(
    id: 'f',
    pattern: RegExp(r'```(\w*) '),
    typeId: 'codeBlock',
    emptyLineOnly: true,
    data: (m) => {if (m.group(1)!.isNotEmpty) 'language': m.group(1)},
  );

  test('a marker before text wraps the line', () {
    final r = quote.apply(RichValue('a\n> hello\nb'), 4, registry)!;
    expect(r.value, RichValue('a\nhello\nb', [Entity('quote', 2, 7)]));
    expect(r.caret, 2);
    expect(r.startedTypes, isEmpty);
  });

  test('a marker on an empty line starts the block with the next text', () {
    final r = quote.apply(RichValue('a\n> '), 4, registry)!;
    expect(r.value, RichValue('a\n'));
    expect(r.caret, 2);
    expect(r.startedTypes, {'quote': <String, Object?>{}});
  });

  test('only at the start of a line', () {
    expect(quote.apply(RichValue('a > '), 4, registry), isNull);
    expect(quote.apply(RichValue('> '), 1, registry), isNull);
  });

  test('not inside a block', () {
    final inQuote = RichValue('> x', [Entity('quote', 0, 3)]);
    expect(quote.apply(inQuote, 2, registry), isNull);
    final inCode = RichValue('``` x', [Entity('quote', 0, 5)]);
    expect(fence.apply(inCode, 4, registry), isNull);
    final emptyLineOfBlock = RichValue('a\n> ', [Entity('codeBlock', 0, 4)]);
    expect(quote.apply(emptyLineOfBlock, 4, registry), isNull);
  });

  test('a fence carries its language and needs an empty line', () {
    final r = fence.apply(RichValue('```dart '), 8, registry)!;
    expect(r.value, RichValue(''));
    expect(r.startedTypes, {
      'codeBlock': {'language': 'dart'},
    });
    expect(fence.apply(RichValue('``` '), 4, registry)!.startedTypes,
        {'codeBlock': <String, Object?>{}});
    expect(fence.apply(RichValue('``` x'), 4, registry), isNull);
  });
}
