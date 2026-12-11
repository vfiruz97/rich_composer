import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

final registry = StandardTypes.registry();

Entity bold(int s, int e) => Entity('bold', s, e);
Entity code(int s, int e) => Entity('code', s, e);
Entity link(int s, int e, [String href = 'https://a.b']) =>
    Entity('link', s, e, {'href': href});
Entity mention(int s, int e, String display) =>
    Entity('mention', s, e, {'id': '1', 'display': display});

List<Entity> norm(String text, List<Entity> entities) =>
    normalize(RichValue(text, entities), registry).entities;

void main() {
  group('invariant 1: bounds and clusters', () {
    test('clamps and drops empty or outside ranges', () {
      expect(norm('abc', [bold(-2, 2), bold(5, 9), Entity('italic', 2, 2)]),
          [bold(0, 2)]);
      expect(norm('abc', [bold(1, 99)]), [bold(1, 3)]);
    });
    test('never splits a surrogate pair', () {
      expect(norm('a😀b', [bold(0, 2)]), [bold(0, 3)]);
      expect(norm('a😀b', [bold(2, 4)]), [bold(1, 4)]);
    });
    test('never splits a grapheme cluster', () {
      const family = '👨‍👩‍👧';
      expect(norm('a${family}b', [bold(0, 4)]), [bold(0, 1 + family.length)]);
      expect(norm('éx', [bold(0, 1)]), [bold(0, 2)]);
    });
  });

  test('malformed UTF-16 does not throw', () {
    expect(norm('\uDE00xy', [bold(1, 2)]), [bold(1, 2)]);
    expect(norm('\uDDEB\u{1F1F7}x', [bold(1, 2)]), [bold(1, 3)]);
  });

  group('invariant 2: merging', () {
    test('merges touching and overlapping same-type styles', () {
      expect(norm('abcdef', [bold(0, 2), bold(2, 4)]), [bold(0, 4)]);
      expect(norm('abcdef', [bold(0, 3), bold(1, 6)]), [bold(0, 6)]);
      expect(norm('abcdef', [bold(0, 6), bold(2, 3)]), [bold(0, 6)]);
    });
    test('keeps separated ranges apart', () {
      expect(
          norm('abcdef', [bold(0, 2), bold(3, 5)]), [bold(0, 2), bold(3, 5)]);
    });
    test('does not merge different data; the later wins an overlap', () {
      expect(norm('abcdef', [link(0, 3, 'x:1'), link(3, 6, 'x:2')]),
          [link(0, 3, 'x:1'), link(3, 6, 'x:2')]);
      expect(norm('abcdef', [link(0, 4, 'x:1'), link(2, 6, 'x:2')]),
          [link(0, 2, 'x:1'), link(2, 6, 'x:2')]);
    });
  });

  group('invariant 3: tokens', () {
    test('drops a token whose text differs from its display', () {
      expect(norm('hi @Ann', [mention(3, 7, '@Ann')]), [mention(3, 7, '@Ann')]);
      expect(norm('hi @Anx', [mention(3, 7, '@Ann')]), isEmpty);
    });
    test('tokens never overlap; the later wins', () {
      final first = mention(0, 4, '@Ann');
      final second = Entity('hashtag', 1, 4, {'display': 'Ann'});
      // Order of the input list decides.
      expect(
        normalizeEntities('@Ann', [second, first], registry),
        [first],
      );
      expect(
        normalizeEntities('@Ann', [first, second], registry),
        [second],
      );
    });
  });

  group('invariant 4: exclusions', () {
    test('applying code over a link leaves only code there', () {
      final v = applyEntity(
          RichValue('abcdefgh', [link(0, 4)]), code(2, 6), registry);
      expect(v.entities, [link(0, 2), code(2, 6)]);
    });
    test('the newer style wins over older code', () {
      final v = applyEntity(
          RichValue('abcdefgh', [code(2, 6)]), link(0, 4), registry);
      expect(v.entities, [link(0, 4), code(4, 6)]);
    });
    test('code and the plain styles overlap freely', () {
      final v = applyEntity(
          RichValue('abcdefgh', [bold(0, 4)]), code(2, 6), registry);
      expect(v.entities, [bold(0, 4), code(2, 6)]);
      final w = applyEntity(RichValue('abcdefgh', [code(2, 6)]),
          Entity('italic', 0, 8), registry);
      expect(w.entities, [Entity('italic', 0, 8), code(2, 6)]);
      expect(checkInvariants(w, registry), isEmpty);
    });
    test('a style is split around a token that excludes it', () {
      final m = mention(2, 6, '@Ann');
      final v = applyEntity(RichValue('a @Ann b', [m]), bold(0, 8), registry);
      expect(v.entities, [bold(0, 2), m, bold(6, 8)]);
    });
    test('a token clears styles it excludes', () {
      final m = mention(2, 6, '@Ann');
      final v = applyEntity(RichValue('a @Ann b', [bold(0, 8)]), m, registry);
      expect(v.entities, [bold(0, 2), m, bold(6, 8)]);
    });
    test('non-excluding types overlap freely', () {
      final list = [bold(0, 4), Entity('italic', 2, 6), link(1, 5)];
      expect(norm('abcdef', list), RichValue('abcdef', list).entities);
    });
    test('a code block removes styles and tokens inside it', () {
      final v = applyEntity(
        RichValue('x\n@Ann b\ny', [mention(2, 6, '@Ann'), bold(0, 10)]),
        Entity('codeBlock', 2, 8),
        registry,
      );
      expect(v.entities, [bold(0, 2), Entity('codeBlock', 2, 8), bold(8, 10)]);
    });
    test('a quote excludes links but keeps bold', () {
      final v = applyEntity(
        RichValue('ab\ncd', [link(0, 5), bold(0, 5)]),
        Entity('quote', 3, 5),
        registry,
      );
      expect(v.entities, [bold(0, 5), link(0, 3), Entity('quote', 3, 5)]);
    });
  });

  group('invariant 5: blocks', () {
    test('snap to whole lines', () {
      expect(
          norm('ab\ncd\nef', [Entity('quote', 4, 5)]), [Entity('quote', 3, 5)]);
      expect(
          norm('ab\ncd\nef', [Entity('quote', 1, 4)]), [Entity('quote', 0, 5)]);
    });
    test('do not swallow a neighbouring line through its line break', () {
      expect(
          norm('ab\ncd\nef', [Entity('quote', 2, 6)]), [Entity('quote', 3, 5)]);
      expect(norm('ab\ncd', [Entity('quote', 2, 3)]), isEmpty);
    });
    test('may end with an empty line', () {
      expect(norm('ab\n', [Entity('quote', 0, 3)]), [Entity('quote', 0, 3)]);
    });
    test('do not nest; the later block takes its lines', () {
      expect(
        norm('ab\ncd\nef', [Entity('quote', 0, 8), Entity('codeBlock', 3, 5)]),
        [
          Entity('quote', 0, 2),
          Entity('codeBlock', 3, 5),
          Entity('quote', 6, 8)
        ],
      );
    });
  });

  test('checkInvariants reports each violation', () {
    expect(checkInvariants(RichValue('abc', [bold(0, 9)]), registry),
        hasLength(1));
    expect(
        checkInvariants(RichValue('abcd', [bold(0, 2), bold(2, 4)]), registry),
        hasLength(1));
    expect(
        checkInvariants(RichValue('abcd', [link(0, 3), code(2, 4)]), registry),
        hasLength(1));
    expect(
        checkInvariants(RichValue('abcd', [bold(0, 3), code(2, 4)]), registry),
        isEmpty);
    expect(
        checkInvariants(RichValue('@Anx', [mention(0, 4, '@Ann')]), registry),
        hasLength(1));
    expect(
        checkInvariants(RichValue('ab\ncd', [Entity('quote', 1, 4)]), registry),
        hasLength(1));
    expect(checkInvariants(RichValue('a😀', [bold(0, 2)]), registry),
        hasLength(1));
    expect(
        checkInvariants(RichValue('abcd', [bold(0, 2), code(2, 4)]), registry),
        isEmpty);
  });
}
