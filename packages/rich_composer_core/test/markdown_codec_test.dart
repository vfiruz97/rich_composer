import 'dart:math';

import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

import 'property_test.dart' show randomValue;

void main() {
  const codec = MarkdownCodec();

  void golden(String name, RichValue value, String markdown,
      {MarkdownCodec codec = codec}) {
    test(name, () {
      expect(codec.encode(value), markdown);
      expect(codec.decode(markdown), value);
    });
  }

  group('golden', () {
    golden('plain text', RichValue('hello\nworld'), 'hello\nworld');
    golden(
        'literal syntax is escaped',
        RichValue(r'2 * 3 _x_ [a] `c` ~ | \ <u>'),
        r'2 \* 3 \_x\_ \[a\] \`c\` \~ \| \\ \<u>');
    golden('a leading > is escaped', RichValue('> not a quote\na > b'),
        '\\> not a quote\na > b');
    golden(
      'basic styles',
      RichValue('b i u s p c', [
        Entity('bold', 0, 1),
        Entity('italic', 2, 3),
        Entity('underline', 4, 5),
        Entity('strike', 6, 7),
        Entity('spoiler', 8, 9),
        Entity('code', 10, 11),
      ]),
      '**b** _i_ <u>u</u> ~~s~~ ||p|| `c`',
    );
    golden(
      'underline as double underscore',
      RichValue('u b', [Entity('underline', 0, 1), Entity('bold', 2, 3)]),
      '__u__ **b**',
      codec: const MarkdownCodec(underscoreUnderline: true),
    );
    golden(
      'nested styles',
      RichValue('abc', [Entity('bold', 0, 3), Entity('italic', 1, 2)]),
      '**a*b*c**',
    );
    golden(
      'bold italic',
      RichValue('ab c', [Entity('bold', 0, 2), Entity('italic', 0, 2)]),
      '**_ab_** c',
    );
    golden(
      'partly overlapping styles are split and rejoined',
      RichValue('abcdef', [Entity('bold', 0, 4), Entity('italic', 2, 6)]),
      '**ab*cd***_ef_',
    );
    golden(
      'italic inside a word uses a star',
      RichValue('abc', [Entity('italic', 1, 2)]),
      'a*b*c',
    );
    golden(
      'link',
      RichValue('see docs', [
        Entity('link', 4, 8, {'href': 'https://x.dev/a_b'}),
      ]),
      'see [docs](https://x.dev/a_b)',
    );
    golden(
      'link with awkward address',
      RichValue('x', [
        Entity('link', 0, 1, {'href': 'a b (c) <d>'})
      ]),
      r'[x](<a b (c) \<d\>>)',
    );
    golden(
      'styled link text',
      RichValue('ab', [
        Entity('link', 0, 2, {'href': 'u:1'}),
        Entity('bold', 0, 1),
      ]),
      '[**a**b](u:1)',
    );
    golden(
      'styled code puts the style outside the code span',
      RichValue('run npm i now', [
        Entity('bold', 0, 13),
        Entity('code', 4, 9),
        Entity('italic', 4, 9),
      ]),
      '**run _`npm i`_ now**',
    );
    test('a style over part of code splits the code span', () {
      final value = RichValue('abcd', [
        Entity('code', 0, 4),
        Entity('bold', 2, 4),
      ]);
      const codec = MarkdownCodec();
      expect(codec.encode(value), '`ab`**`cd`**');
      // The two spans read back as touching ranges, which merge.
      expect(
        normalize(codec.decode('`ab`**`cd`**'), StandardTypes.registry()),
        value,
      );
    });
    golden(
      'code is literal',
      RichValue(r'a*b\ ``c', [Entity('code', 0, 8)]),
      r'```a*b\ ``c```',
    );
    golden(
      'code with a backtick at the edge is padded',
      RichValue('`x', [Entity('code', 0, 2)]),
      '`` `x ``',
    );
    golden(
      'quote',
      RichValue('a\nq1\n\nq3\nb', [Entity('quote', 2, 8)]),
      'a\n> q1\n>\n> q3\nb',
    );
    golden(
      'a style over several lines',
      RichValue('a\nb', [Entity('bold', 0, 3)]),
      '**a**\n**b**',
    );
    golden(
      'code block',
      RichValue('a\nx = `1`;\n```\nb', [
        Entity('codeBlock', 2, 14, {'language': 'dart'}),
      ]),
      'a\n````dart\nx = `1`;\n```\n````\nb',
    );
    golden(
      'code block without a language, at the end',
      RichValue('**x**', [Entity('codeBlock', 0, 5)]),
      '```\n**x**\n```',
    );
  });

  group('bare web addresses', () {
    const codec = MarkdownCodec();
    void golden(RichValue v, String md) {
      expect(codec.encode(v), md);
      expect(codec.decode(md), v);
    }

    test('are written as typed between spaces and line edges', () {
      golden(
        RichValue('see https://ex.com/a_b?x=1*2~3 ok'),
        'see https://ex.com/a_b?x=1*2~3 ok',
      );
      golden(RichValue('www.ex.ru/_x_y'), 'www.ex.ru/_x_y');
      golden(
        RichValue('HTTP://EX.COM/a_b\nnext', [Entity('quote', 0, 17)]),
        '> HTTP://EX.COM/a_b\nnext',
      );
      golden(
        RichValue('https://ex.com/a_b b', [Entity('bold', 19, 20)]),
        'https://ex.com/a_b **b**',
      );
    });

    test('are escaped where they do not stand alone', () {
      // Inside a style, after punctuation, or followed by more text.
      golden(
        RichValue('https://ex.com/a_b', [Entity('bold', 0, 18)]),
        r'**https://ex.com/a\_b**',
      );
      golden(RichValue('(https://ex.com/a_b)'), r'(https://ex.com/a\_b)');
      golden(
        RichValue('https://ex.com/a_b', [Entity('italic', 15, 18)]),
        r'https://ex.com/_a\_b_',
      );
      // A delimiter last, which may close a style around the address.
      golden(
        RichValue('see www.ex.com', [Entity('bold', 0, 14)]),
        '**see www.ex.com**',
      );
      golden(RichValue('www.ex.com/a_'), r'www.ex.com/a\_');
      // A character that would end the address or open syntax.
      golden(RichValue('https://ex.com/[a]_b'), r'https://ex.com/\[a\]\_b');
    });

    test('read as typed, with no styles inside', () {
      expect(
        codec.decode('go www.ex.com/*a*_b_c and *d*'),
        RichValue('go www.ex.com/*a*_b_c and d', [Entity('italic', 26, 27)]),
      );
      // Escapes written by older versions still read as before.
      expect(
        codec.decode(r'https://ex.com/a\_b').text,
        'https://ex.com/a_b',
      );
    });
  });

  group('lossy by design', () {
    test('edge whitespace is left outside the delimiters', () {
      final v = RichValue(' ab  cd ', [Entity('bold', 0, 8)]);
      expect(codec.encode(v), ' **ab  cd** ');
      expect(codec.decode(' **ab  cd** ').entities, [Entity('bold', 1, 7)]);
    });

    test('tokens and app types are written as text', () {
      final v = RichValue('hi @Ann', [
        Entity('mention', 3, 7, {'id': 'ann', 'display': '@Ann'}),
        Entity('acme.mark', 0, 2),
      ]);
      expect(codec.encode(v), 'hi @Ann');
    });
  });

  test('entity links keep tokens and app types', () {
    const links = MarkdownCodec(entityLinks: true);
    final v = RichValue('hi @Ann (x)', [
      Entity('mention', 3, 7, {'id': 'a b', 'display': '@Ann'}),
      Entity('acme.mark', 0, 2),
    ]);
    final md = links.encode(v);
    expect(
      md,
      '[hi](entity:acme.mark) '
              '[@Ann](<entity:mention?%7B%22id%22%3A%22a%20b%22%2C%22display%22%3A%22%40Ann%22%7D>) (x)'
          .replaceFirst('(<entity', '(entity')
          .replaceFirst('%7D>)', '%7D)'),
    );
    expect(links.decode(md), v);
  });

  group('reading other dialects', () {
    test('stars and underscores', () {
      expect(
          codec.decode('*a* __b__ ***c***'),
          RichValue('a b c', [
            Entity('italic', 0, 1),
            Entity('bold', 2, 3),
            Entity('bold', 4, 5),
            Entity('italic', 4, 5),
          ]));
    });

    test('underscores inside words are literal', () {
      expect(
          codec.decode('snake_case_name __init__.py a__b__c'),
          RichValue(
              'snake_case_name init.py a__b__c', [Entity('bold', 16, 20)]));
    });

    test('unmatched or spaced delimiters are literal', () {
      for (final s in [
        'a * b * c',
        '**a',
        'a**',
        '** a **',
        '~a~',
        '[a](',
        '[a]',
        '`a'
      ]) {
        expect(codec.decode(s), RichValue(s), reason: s);
      }
    });

    test('link titles, quotes without a space, unclosed fences', () {
      expect(codec.decode('[a](http://x "title")').entities.single.data,
          {'href': 'http://x'});
      expect(
          codec.decode('>a\n>b'), RichValue('a\nb', [Entity('quote', 0, 3)]));
      expect(codec.decode('```\na'), RichValue('```\na'));
      expect(codec.decode('```js\n```\nb'), RichValue('b'));
    });
  });

  group('token links', () {
    const codec = MarkdownCodec(tokenLinks: [
      MarkdownTokenLink(typeId: 'mention', scheme: 'acme-user:'),
    ]);
    Entity mention(int s, int e, String id, String display) =>
        Entity('mention', s, e, {'id': id, 'display': display});

    golden(
      'a token is written with its own address',
      RichValue('hi @Ann ok', [mention(3, 7, '42', '@Ann')]),
      'hi [@Ann](acme-user:42) ok',
      codec: codec,
    );
    golden(
      'the label is escaped and the id encoded',
      RichValue('@a_b*', [mention(0, 5, 'x y(1)', '@a_b*')]),
      r'[@a\_b\*](acme-user:x%20y%281%29)',
      codec: codec,
    );
    golden(
      'a token inside bold',
      RichValue('to @Ann now', [
        Entity('bold', 0, 11),
        mention(3, 7, '42', '@Ann'),
      ]),
      '**to [@Ann](acme-user:42) now**',
      codec: codec,
    );

    test('a token without an id is written as its text', () {
      final value = RichValue('@Ann', [
        Entity('mention', 0, 4, {'display': '@Ann'}),
      ]);
      expect(codec.encode(value), '@Ann');
    });

    test('other links and other schemes are unchanged', () {
      expect(
        codec.decode('[a](https://x.dev) [b](other:1)'),
        RichValue('a b', [
          Entity('link', 0, 1, {'href': 'https://x.dev'}),
          Entity('link', 2, 3, {'href': 'other:1'}),
        ]),
      );
      expect(codec.decode('[@A](acme-user:)'), RichValue('[@A](acme-user:)'));
    });

    test('reads a link written by another program', () {
      // Escapes the program wrote that the encoder would not.
      expect(
        codec.decode(r'ping [@Ann \(QA\)](acme-user:7) please'),
        RichValue('ping @Ann (QA) please', [
          mention(5, 14, '7', '@Ann (QA)'),
        ]),
      );
    });

    test('takes precedence over entity links for its type', () {
      const both = MarkdownCodec(entityLinks: true, tokenLinks: [
        MarkdownTokenLink(typeId: 'mention', scheme: 'acme-user:'),
      ]);
      final value = RichValue('@Ann #x', [
        mention(0, 4, '42', '@Ann'),
        Entity('hashtag', 5, 7, {'display': '#x'}),
      ]);
      final md = both.encode(value);
      expect(md, startsWith('[@Ann](acme-user:42) [#x](entity:hashtag?'));
      expect(both.decode(md), value);
    });
  });

  test('random values: text survives and the result is stable', () {
    final registry = StandardTypes.registry();
    const types = [
      'bold', 'italic', 'underline', 'strike', 'spoiler', 'code', 'link', //
      'mention', 'quote', 'codeBlock',
    ];
    const alphabet = [
      'a', 'b', 'c', ' ', ' ', '\n', '*', '_', '`', '~', '|', '[', ']', '(', //
      ')', r'\', '>', '<', '😀', 'é', '```', '**', '<u>', '\r\n', '#',
      'https://', 'www.', '.', '/',
    ];
    for (final c in const [
      MarkdownCodec(),
      MarkdownCodec(underscoreUnderline: true, entityLinks: true),
      MarkdownCodec(tokenLinks: [
        MarkdownTokenLink(typeId: 'mention', scheme: 'acme-user:'),
      ]),
    ]) {
      for (var seed = 0; seed < 6000; seed++) {
        final r = Random(seed);
        final v = randomValue(r, registry, types, alphabet);
        final md = c.encode(v);
        final v1 = c.decode(md);
        expect(v1.text, v.text, reason: 'seed $seed: $v\n$md');
        final md1 = c.encode(v1);
        expect(c.decode(md1), v1, reason: 'seed $seed: $v1\n$md1');
        expect(checkInvariants(normalize(v1, registry), registry), isEmpty,
            reason: 'seed $seed');
      }
    }
  });
}
