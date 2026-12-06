import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

final registry = StandardTypes.registry();
const text = '0123456789';

Entity bold(int s, int e) => Entity('bold', s, e);
Entity link(int s, int e) => Entity('link', s, e, {'href': 'https://a.b'});
Entity code(int s, int e) => Entity('code', s, e);
Entity mention(int s, int e, String display) =>
    Entity('mention', s, e, {'id': '1', 'display': display});
Entity quote(int s, int e) => Entity('quote', s, e);

/// Applies [edit] to [text] with one entity and returns the ranges left.
List<(int, int)> run(Entity entity, TextEdit edit, {String on = text}) =>
    reconcile(RichValue(on, [entity]), edit, registry)
        .entities
        .map((e) => (e.start, e.end))
        .toList();

void main() {
  group('pure insertion', () {
    const x = 'x';
    test('before the entity shifts it', () {
      expect(run(bold(3, 6), const TextEdit.insert(1, x)), [(4, 7)]);
      expect(run(mention(3, 6, '345'), const TextEdit.insert(1, x)), [(4, 7)]);
    });
    test('after the entity leaves it unchanged', () {
      expect(run(bold(3, 6), const TextEdit.insert(8, x)), [(3, 6)]);
    });
    test('strictly inside grows a style and drops a token', () {
      expect(run(bold(3, 6), const TextEdit.insert(4, x)), [(3, 7)]);
      expect(run(link(3, 6), const TextEdit.insert(4, x)), [(3, 7)]);
      expect(run(mention(3, 6, '345'), const TextEdit.insert(4, x)), isEmpty);
    });
    test('at the end extends only an inclusive end', () {
      expect(run(bold(3, 6), const TextEdit.insert(6, x)), [(3, 7)]);
      expect(run(link(3, 6), const TextEdit.insert(6, x)), [(3, 6)]);
      expect(run(mention(3, 6, '345'), const TextEdit.insert(6, x)), [(3, 6)]);
    });
    test('at the start never extends a style or token', () {
      expect(run(bold(3, 6), const TextEdit.insert(3, x)), [(4, 7)]);
      expect(run(link(3, 6), const TextEdit.insert(3, x)), [(4, 7)]);
      expect(run(mention(3, 6, '345'), const TextEdit.insert(3, x)), [(4, 7)]);
    });
    test('a line break splits a single-line style', () {
      expect(run(code(3, 6), const TextEdit.insert(4, '\n')), [(3, 4), (5, 7)]);
      expect(
          run(link(3, 6), const TextEdit.insert(4, 'a\nb')), [(3, 4), (7, 9)]);
      expect(run(code(3, 6), const TextEdit.insert(6, '\n')), [(3, 6)]);
      expect(run(bold(3, 6), const TextEdit.insert(4, '\n')), [(3, 7)]);
      expect(run(bold(3, 6), const TextEdit.insert(6, '\n')), [(3, 7)]);
    });
    test('an empty insertion is a no-op', () {
      expect(run(bold(3, 6), const TextEdit.insert(4, '')), [(3, 6)]);
    });
  });

  group('deletion', () {
    test('before the entity shifts it', () {
      expect(run(bold(3, 6), const TextEdit.delete(0, 2)), [(1, 4)]);
      expect(run(bold(3, 6), const TextEdit.delete(1, 3)), [(1, 4)]);
      expect(run(mention(3, 6, '345'), const TextEdit.delete(1, 3)), [(1, 4)]);
    });
    test('after the entity leaves it unchanged', () {
      expect(run(bold(3, 6), const TextEdit.delete(7, 9)), [(3, 6)]);
      expect(run(bold(3, 6), const TextEdit.delete(6, 8)), [(3, 6)]);
      expect(run(mention(3, 6, '345'), const TextEdit.delete(6, 8)), [(3, 6)]);
    });
    test('inside shrinks a style and drops a token', () {
      expect(run(bold(3, 6), const TextEdit.delete(4, 5)), [(3, 5)]);
      expect(run(link(3, 6), const TextEdit.delete(3, 4)), [(3, 5)]);
      expect(run(mention(3, 6, '345'), const TextEdit.delete(4, 5)), isEmpty);
    });
    test('covering the entity removes it', () {
      expect(run(bold(3, 6), const TextEdit.delete(3, 6)), isEmpty);
      expect(run(bold(3, 6), const TextEdit.delete(2, 7)), isEmpty);
      expect(run(mention(3, 6, '345'), const TextEdit.delete(0, 10)), isEmpty);
    });
    test('overlapping the start clips to the surviving tail', () {
      expect(run(bold(3, 6), const TextEdit.delete(2, 4)), [(2, 4)]);
      expect(run(mention(3, 6, '345'), const TextEdit.delete(2, 4)), isEmpty);
    });
    test('overlapping the end clips to the surviving head', () {
      expect(run(bold(3, 6), const TextEdit.delete(5, 8)), [(3, 5)]);
      expect(run(mention(3, 6, '345'), const TextEdit.delete(5, 8)), isEmpty);
    });
  });

  group('replacement', () {
    test('inside the entity resizes it', () {
      expect(run(bold(3, 6), const TextEdit(4, 5, 'xyz')), [(3, 8)]);
      expect(run(link(3, 6), const TextEdit(3, 5, 'x')), [(3, 5)]);
      expect(run(link(3, 6), const TextEdit(4, 6, 'xyz')), [(3, 7)]);
      expect(run(mention(3, 6, '345'), const TextEdit(4, 5, 'x')), isEmpty);
    });
    test('of exactly the whole range keeps only inclusive-end styles', () {
      expect(run(bold(3, 6), const TextEdit(3, 6, 'ab')), [(3, 5)]);
      expect(run(link(3, 6), const TextEdit(3, 6, 'ab')), isEmpty);
      expect(run(mention(3, 6, '345'), const TextEdit(3, 6, '345')), isEmpty);
    });
    test('covering more than the entity removes it', () {
      expect(run(bold(3, 6), const TextEdit(1, 8, 'x')), isEmpty);
      expect(run(bold(3, 6), const TextEdit(3, 7, 'x')), isEmpty);
      expect(run(bold(3, 6), const TextEdit(2, 6, 'x')), isEmpty);
    });
    test('overlapping the start keeps the tail after the new text', () {
      expect(run(bold(3, 6), const TextEdit(2, 4, 'xy')), [(4, 6)]);
      expect(run(bold(3, 6), const TextEdit(1, 5, 'x')), [(2, 3)]);
    });
    test('overlapping the end takes the new text only if inclusive', () {
      expect(run(bold(3, 6), const TextEdit(5, 8, 'xy')), [(3, 7)]);
      expect(run(link(3, 6), const TextEdit(5, 8, 'xy')), [(3, 5)]);
      expect(run(code(3, 6), const TextEdit(5, 8, 'x\ny')), [(3, 5)]);
    });
    test('adjacent to the entity does not touch it', () {
      expect(run(bold(3, 6), const TextEdit(0, 3, 'x')), [(1, 4)]);
      expect(run(bold(3, 6), const TextEdit(6, 8, 'xyz')), [(3, 6)]);
      expect(run(mention(3, 6, '345'), const TextEdit(0, 3, 'x')), [(1, 4)]);
      expect(run(mention(3, 6, '345'), const TextEdit(6, 8, 'x')), [(3, 6)]);
    });
    test('a line break splits a single-line style', () {
      expect(run(code(3, 7), const TextEdit(4, 5, '\n')), [(3, 4), (5, 7)]);
    });
  });

  group('blocks', () {
    const lines = 'ab\ncd\nef';
    test('grow with text typed at either edge', () {
      expect(
          run(quote(3, 5), const TextEdit.insert(3, 'x'), on: lines), [(3, 6)]);
      expect(
          run(quote(3, 5), const TextEdit.insert(5, 'x'), on: lines), [(3, 6)]);
    });
    test('keep a new line typed at the end', () {
      expect(run(quote(3, 5), const TextEdit.insert(5, '\n'), on: lines),
          [(3, 6)]);
      expect(
          run(quote(0, 2), const TextEdit.insert(2, '\n'), on: 'ab'), [(0, 3)]);
    });
    test('absorb a line joined from above or below', () {
      expect(
          run(quote(3, 5), const TextEdit.delete(2, 3), on: lines), [(0, 4)]);
      expect(
          run(quote(3, 5), const TextEdit.delete(5, 6), on: lines), [(3, 7)]);
    });
    test('are removed with their last character', () {
      expect(run(quote(3, 5), const TextEdit.delete(3, 5), on: lines), isEmpty);
      expect(run(quote(3, 5), const TextEdit.delete(2, 6), on: lines), isEmpty);
    });
    test('are not affected by edits on other lines', () {
      expect(
          run(quote(3, 5), const TextEdit.insert(1, 'x'), on: lines), [(4, 6)]);
      expect(
          run(quote(3, 5), const TextEdit.insert(7, 'x'), on: lines), [(3, 5)]);
      expect(
          run(quote(3, 5), const TextEdit.insert(2, 'x'), on: lines), [(4, 6)]);
    });
  });

  group('several entities', () {
    test('styles merge when a deletion makes them touch', () {
      final v = RichValue('ab  cd', [bold(0, 2), bold(4, 6)]);
      final r = reconcile(v, const TextEdit.delete(2, 4), registry);
      expect(r, RichValue('abcd', [bold(0, 4)]));
    });
    test('links with different targets stay separate', () {
      final other = Entity('link', 4, 6, {'href': 'https://c.d'});
      final v = RichValue('ab  cd', [link(0, 2), other]);
      final r = reconcile(v, const TextEdit.delete(2, 4), registry);
      expect(r.entities, [link(0, 2), other.moved(2, 4)]);
    });
    test('typing between bold and a following link extends only bold', () {
      final v = RichValue('abcd', [bold(0, 2), link(2, 4)]);
      final r = reconcile(v, const TextEdit.insert(2, 'x'), registry);
      expect(r.entities, [bold(0, 3), link(3, 5)]);
    });
    test('nested styles shift together', () {
      final v =
          RichValue('hello world', [bold(0, 11), Entity('italic', 6, 11)]);
      final r = reconcile(v, const TextEdit(0, 5, 'hi'), registry);
      expect(r.entities, [bold(0, 8), Entity('italic', 3, 8)]);
    });
    test('an unknown type shifts and survives', () {
      final v = RichValue(text, [
        Entity('acme.new', 3, 6, {'k': 1})
      ]);
      final r = reconcile(v, const TextEdit.insert(0, 'ab'), registry);
      expect(r.entities, [
        Entity('acme.new', 5, 8, {'k': 1})
      ]);
    });
    test('rejects an edit outside the text', () {
      expect(
        () => reconcile(RichValue('ab'), const TextEdit(1, 5, ''), registry),
        throwsRangeError,
      );
    });
  });

  group('expandEditForTokens', () {
    final v = RichValue('hi @Ann!', [mention(3, 7, '@Ann')]);
    TextEdit expand(TextEdit e) => expandEditForTokens(v, e, registry);

    test('backspace at the end removes the whole token', () {
      expect(expand(const TextEdit.delete(6, 7)), const TextEdit.delete(3, 7));
      final r = reconcile(v, expand(const TextEdit.delete(6, 7)), registry);
      expect(r, RichValue('hi !'));
    });
    test('a deletion reaching into the token is widened', () {
      expect(expand(const TextEdit.delete(2, 4)), const TextEdit.delete(2, 7));
      expect(expand(const TextEdit(5, 8, 'x')), const TextEdit(3, 8, 'x'));
    });
    test('an insertion inside replaces the token', () {
      expect(expand(const TextEdit.insert(5, 'x')), const TextEdit(3, 7, 'x'));
    });
    test('edits at the edges are left alone', () {
      expect(
          expand(const TextEdit.insert(3, 'x')), const TextEdit.insert(3, 'x'));
      expect(
          expand(const TextEdit.insert(7, 'x')), const TextEdit.insert(7, 'x'));
      expect(expand(const TextEdit.delete(7, 8)), const TextEdit.delete(7, 8));
      expect(expand(const TextEdit.delete(2, 3)), const TextEdit.delete(2, 3));
    });
  });
}
