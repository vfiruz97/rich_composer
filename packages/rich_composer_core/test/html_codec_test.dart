import 'dart:math';

import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

import 'property_test.dart' show randomValue;

void main() {
  const codec = HtmlCodec();
  const foreign = HtmlCodec.foreign();

  void golden(String name, RichValue value, String html) {
    test(name, () {
      expect(codec.encode(value), html);
      expect(codec.decode(html), value);
    });
  }

  group('golden', () {
    golden('plain text is escaped', RichValue('a<b> & "c"'),
        'a&lt;b&gt; &amp; "c"');
    golden('line breaks', RichValue('a\n\nb'), 'a<br><br>b');
    golden(
      'basic styles',
      RichValue('bius c', [
        Entity('bold', 0, 1),
        Entity('italic', 1, 2),
        Entity('underline', 2, 3),
        Entity('strike', 3, 4),
        Entity('code', 5, 6),
      ]),
      '<b>b</b><i>i</i><u>u</u><s>s</s> <code>c</code>',
    );
    golden(
      'nested styles',
      RichValue('abc', [Entity('bold', 0, 3), Entity('italic', 1, 2)]),
      '<b>a<i>b</i>c</b>',
    );
    golden(
      'partly overlapping styles are split and rejoined',
      RichValue('abcdef', [Entity('bold', 0, 4), Entity('italic', 2, 6)]),
      '<b>ab<i data-c="0">cd</i></b><i data-c="0">ef</i>',
    );
    golden(
      'link',
      RichValue('x', [
        Entity('link', 0, 1, {'href': 'https://x.dev/?a=1&b="2"'}),
      ]),
      '<a href="https://x.dev/?a=1&amp;b=&quot;2&quot;">x</a>',
    );
    golden(
      'spoiler and app types use a span',
      RichValue('ab', [Entity('spoiler', 0, 1), Entity('acme.mark', 1, 2)]),
      '<span data-type="spoiler">a</span><span data-type="acme.mark">b</span>',
    );
    golden(
      'token',
      RichValue('hi @Ann', [
        Entity('mention', 3, 7, {'id': 'ann', 'display': '@Ann'}),
      ]),
      'hi <span data-type="mention" data-entity="{&quot;id&quot;:&quot;ann&quot;'
          ',&quot;display&quot;:&quot;@Ann&quot;}">@Ann</span>',
    );
    golden(
      'quote between lines',
      RichValue('a\nq1\nq2\nb', [Entity('quote', 2, 7)]),
      'a<br><blockquote>q1<br>q2</blockquote><br>b',
    );
    golden(
      'code block keeps its line breaks and language',
      RichValue('x = 1;\ny < 2;', [
        Entity('codeBlock', 0, 13, {'language': 'dart'}),
      ]),
      '<pre data-entity="{&quot;language&quot;:&quot;dart&quot;}">'
          'x = 1;\ny &lt; 2;</pre>',
    );
    golden(
      'a style across a quote boundary is split, the quote is not',
      RichValue('a\nb', [Entity('bold', 0, 3), Entity('quote', 2, 3)]),
      '<b data-c="0">a<br></b><blockquote><b data-c="0">b</b></blockquote>',
    );
  });

  test('extra tags', () {
    const marked = HtmlCodec(tags: {'acme.mark': 'mark'});
    final value = RichValue('ab', [Entity('acme.mark', 0, 1)]);
    expect(marked.encode(value), '<mark>a</mark>b');
    expect(marked.decode('<mark>a</mark>b'), value);
  });

  group('lenient decoding', () {
    test('synonyms, case and unknown tags', () {
      final v = codec.decode(
          '<STRONG>a</STRONG><em>b</em><del>c</del><ins>d</ins><font>e</font>');
      expect(v.text, 'abcde');
      expect(v.entities.map((e) => e.type),
          ['bold', 'italic', 'strike', 'underline']);
    });

    test('entities, comments and scripts', () {
      final v = codec.decode(
          'a&#65;&#x42;&nbsp;&unknown;<!-- x --><script>1<2</script><style>b{}</style>z');
      expect(v.text, 'aAB &unknown;z');
    });

    test('unclosed and stray tags do not throw', () {
      expect(codec.decode('<b>a<i>b').text, 'ab');
      expect(codec.decode('a</b>b</i>').text, 'ab');
      expect(codec.decode('a < b').text, 'a < b');
      expect(codec.decode('<a>no href</a>').entities, isEmpty);
      expect(codec.decode('<span data-type="x" data-entity="{bad">a</span>'),
          RichValue('a', [Entity('x', 0, 1)]));
    });

    test('a registry normalises what was read', () {
      final strict = HtmlCodec(registry: StandardTypes.registry());
      final v = strict.decode('<code>a<a href="x:1">b</a></code>');
      expect(v.entities, hasLength(1));
      // Bold inside code is kept: the two combine.
      expect(
        strict.decode('<code>a<b>b</b></code>').entities,
        [Entity('code', 0, 2), Entity('bold', 1, 2)],
      );
    });
  });

  group('foreign html', () {
    test('paragraphs become lines and whitespace collapses', () {
      final v = foreign.decode(
          '<p>Hello\n   <strong>world</strong></p>\n<p>Second&nbsp;line</p>\n');
      expect(v, RichValue('Hello world\nSecond line', [Entity('bold', 6, 11)]));
    });

    test('divs, lists and breaks', () {
      expect(foreign.decode('<div>a</div><div>b<br>c</div>').text, 'a\nb\nc');
      expect(
          foreign.decode('<ul><li>one</li><li>two</li></ul>').text, 'one\ntwo');
      expect(foreign.decode('a<p>b</p>c').text, 'a\nb\nc');
    });

    test('a highlighted code block', () {
      final v = foreign.decode(
          '<pre><code class="hljs language-dart">a  b\n  c</code></pre>');
      expect(
        v,
        RichValue('a  b\n  c', [
          Entity('codeBlock', 0, 8, {'language': 'dart'}),
        ]),
      );
    });

    test('a link and a full document', () {
      final v = foreign.decode('<html><head><title>t</title></head><body>'
          '<a href="https://a.b" target="_blank">site</a></body></html>');
      expect(
          v,
          RichValue('site', [
            Entity('link', 0, 4, {'href': 'https://a.b'})
          ]));
    });
  });

  test('round trip: decode(encode(v)) == v for random values', () {
    final registry = StandardTypes.registry();
    const types = [
      'bold', 'italic', 'underline', 'strike', 'spoiler', 'code', 'link', //
      'mention', 'hashtag', 'quote', 'codeBlock', 'acme.x',
    ];
    const alphabet = [
      'a', 'b', ' ', ' ', '\n', '<', '>', '&', '"', "'", '😀', 'é', '\r\n', //
      ' ', '&amp;', '<b>', '  ',
    ];
    for (var seed = 0; seed < 4000; seed++) {
      final r = Random(seed);
      final v = randomValue(r, registry, types, alphabet);
      final html = codec.encode(v);
      expect(codec.decode(html), v, reason: 'seed $seed: $v\n$html');
    }
  });
}
