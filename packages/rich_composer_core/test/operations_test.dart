import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

final registry = StandardTypes.registry();
Entity bold(int s, int e) => Entity('bold', s, e);
Entity mention(int s, int e, String display) =>
    Entity('mention', s, e, {'id': '1', 'display': display});

void main() {
  group('coverageOf', () {
    final v = RichValue('abcdefgh', [bold(2, 6)]);
    test('none, partial and full', () {
      expect(coverageOf(v, 'bold', 0, 2, registry), Coverage.none);
      expect(coverageOf(v, 'bold', 0, 4, registry), Coverage.partial);
      expect(coverageOf(v, 'bold', 2, 6, registry), Coverage.full);
      expect(coverageOf(v, 'bold', 3, 5, registry), Coverage.full);
      expect(coverageOf(v, 'bold', 3, 3, registry), Coverage.none);
    });
    test('ignores tokens that cannot carry the style', () {
      final m = mention(2, 6, '@Ann');
      final t = RichValue('a @Ann b', [bold(0, 2), m, bold(6, 8)]);
      expect(coverageOf(t, 'bold', 0, 8, registry), Coverage.full);
      expect(coverageOf(t, 'bold', 2, 6, registry), Coverage.blocked);
      expect(coverageOf(RichValue('a @Ann b', [m]), 'bold', 0, 8, registry),
          Coverage.none);
    });
    test('a code block blocks styles', () {
      final t = RichValue('ab\ncd', [Entity('codeBlock', 3, 5)]);
      expect(coverageOf(t, 'bold', 3, 5, registry), Coverage.blocked);
      expect(coverageOf(t, 'bold', 0, 5, registry), Coverage.none);
    });
    test('a link and inline code block each other', () {
      final link = Entity('link', 2, 4, {'href': 'x:1'});
      final t = RichValue('abcdef', [link, Entity('code', 4, 6)]);
      expect(coverageOf(t, 'code', 2, 4, registry), Coverage.blocked);
      expect(coverageOf(t, 'code', 2, 6, registry), Coverage.full);
      expect(coverageOf(t, 'link', 4, 6, registry), Coverage.blocked);
    });
    test('inline code does not block bold', () {
      final t = RichValue('abcdef', [Entity('code', 2, 4), bold(4, 6)]);
      expect(coverageOf(t, 'bold', 2, 4, registry), Coverage.none);
      expect(coverageOf(t, 'bold', 2, 6, registry), Coverage.partial);
    });
    test('matches data when asked', () {
      final t = RichValue('abcd', [
        Entity('link', 0, 4, {'href': 'x:1'})
      ]);
      expect(coverageOf(t, 'link', 0, 4, registry), Coverage.full);
      expect(coverageOf(t, 'link', 0, 4, registry, data: {'href': 'x:1'}),
          Coverage.full);
      expect(coverageOf(t, 'link', 0, 4, registry, data: {'href': 'x:2'}),
          Coverage.none);
    });
  });

  group('removeType and clearFormatting', () {
    test('splits a style', () {
      final v = RichValue('abcdefgh', [bold(0, 8)]);
      expect(removeType(v, 'bold', 2, 4, registry).entities,
          [bold(0, 2), bold(4, 8)]);
      expect(removeType(v, 'italic', 2, 4, registry), same(v));
    });
    test('clears styles but keeps tokens and blocks by default', () {
      final m = mention(2, 6, '@Ann');
      final q = Entity('quote', 0, 8);
      final v =
          RichValue('a @Ann b', [bold(0, 2), Entity('italic', 6, 8), m, q]);
      expect(clearFormatting(v, 0, 8, registry).entities, [q, m]);
      expect(
        clearFormatting(v, 0, 8, registry, kinds: EntityKind.values.toSet()),
        RichValue('a @Ann b'),
      );
    });
    test('removes a block from the touched lines only', () {
      final v = RichValue('ab\ncd\nef', [Entity('quote', 0, 8)]);
      expect(removeType(v, 'quote', 4, 4 + 1, registry).entities,
          [Entity('quote', 0, 2), Entity('quote', 6, 8)]);
    });
  });

  test('applyEntity without force yields to excluding entities', () {
    Entity code(int s, int e) => Entity('code', s, e);
    final link = Entity('link', 2, 4, {'href': 'x:1'});
    final v = RichValue('abcdef', [link]);
    expect(applyEntity(v, code(0, 6), registry, force: false).entities,
        [code(0, 2), link, code(4, 6)]);
    expect(applyEntity(v, code(2, 4), registry, force: false), same(v));
    expect(applyEntity(v, code(0, 6), registry).entities, [code(0, 6)]);
    // Bold and code do not exclude each other, so there is nothing to yield.
    final w = RichValue('abcdef', [code(2, 4)]);
    expect(applyEntity(w, bold(0, 6), registry, force: false).entities,
        [bold(0, 6), code(2, 4)]);
  });

  test('insertFragment keeps the entities of both sides', () {
    final v = RichValue('hello world', [Entity('italic', 0, 11)]);
    final fragment = RichValue('big ', [bold(0, 3)]);
    final r = insertFragment(v, 6, 6, fragment, registry);
    expect(
        r, RichValue('hello big world', [Entity('italic', 0, 15), bold(6, 9)]));
  });

  test('sliceValue clips styles and drops cut tokens', () {
    final m = mention(6, 10, '@Ann');
    final v = RichValue('hello @Ann x', [bold(0, 6), m]);
    expect(sliceValue(v, 3, 12, registry),
        RichValue('lo @Ann x', [bold(0, 3), m.moved(3, 7)]));
    expect(sliceValue(v, 0, 8, registry), RichValue('hello @A', [bold(0, 6)]));
  });

  test('trimValue strips whitespace and clips entities', () {
    final v = RichValue('  hi there \n', [bold(0, 4), Entity('italic', 5, 12)]);
    expect(trimValue(v, registry),
        RichValue('hi there', [bold(0, 2), Entity('italic', 3, 8)]));
    expect(trimValue(RichValue('   '), registry), RichValue.empty);
  });
}
