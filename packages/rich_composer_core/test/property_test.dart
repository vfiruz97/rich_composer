import 'dart:math';

import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

/// Hand-rolled property tests: seeded random values and edits, so a failure
/// is reproducible from the printed seed and iteration.

const _plain = ['a', 'b', 'c', ' ', ' ', '\n', '@', 'x'];
const _wide = [..._plain, '😀', 'é', '👨‍👩‍👧', '\r\n', 'é', '🇫🇷'];

String randomText(Random r, List<String> alphabet, int maxParts) {
  final n = r.nextInt(maxParts + 1);
  return [for (var i = 0; i < n; i++) alphabet[r.nextInt(alphabet.length)]]
      .join();
}

Entity randomEntity(Random r, String text, List<String> types) {
  final type = types[r.nextInt(types.length)];
  final a = r.nextInt(text.length + 1);
  final b = r.nextInt(text.length + 1);
  final start = min(a, b);
  final end = max(a, b);
  final data = switch (type) {
    'link' => {'href': 'x:${r.nextInt(2)}'},
    'mention' || 'hashtag' => {
        'id': '${r.nextInt(3)}',
        // Mostly matching, sometimes stale on purpose.
        'display': r.nextInt(8) == 0 ? 'zz' : text.substring(start, end),
      },
    'codeBlock' => {'language': 'dart'},
    _ => const <String, Object?>{},
  };
  return Entity(type, start, end, data);
}

RichValue randomValue(
  Random r,
  EntityRegistry registry,
  List<String> types,
  List<String> alphabet,
) {
  final text = randomText(r, alphabet, 14);
  final entities = [
    for (var i = r.nextInt(7); i > 0; i--) randomEntity(r, text, types),
  ];
  return RichValue(text, normalizeEntities(text, entities, registry));
}

TextEdit randomEdit(Random r, String text, List<String> alphabet) {
  final a = r.nextInt(text.length + 1);
  final b = r.nextInt(3) == 0 ? a : r.nextInt(text.length + 1);
  // Edits arrive on grapheme boundaries, as they do from a text field.
  final start = graphemeBoundaryBefore(text, min(a, b));
  final end = graphemeBoundaryAfter(text, max(a, b));
  return TextEdit(start, end, randomText(r, alphabet, 3));
}

void main() {
  final all = StandardTypes.registry();
  final allTypes = [...StandardTypes.all.map((t) => t.id), 'acme.unknown'];

  // Types that never clip each other, for exact per-character checks.
  final free = EntityRegistry([
    StandardTypes.bold,
    StandardTypes.italic,
    StandardTypes.underline,
    StandardTypes.link.copyWith(excludes: {}, singleLine: false),
  ]);
  const freeTypes = ['bold', 'italic', 'underline', 'link'];

  test('random values are valid and normalize is idempotent', () {
    final r = Random(1);
    for (var i = 0; i < 4000; i++) {
      final v = randomValue(r, all, allTypes, _wide);
      expect(checkInvariants(v, all), isEmpty, reason: '#$i $v');
      expect(normalize(v, all), v, reason: '#$i $v');
    }
  });

  test('normalize of arbitrary input is valid and idempotent', () {
    final r = Random(2);
    for (var i = 0; i < 4000; i++) {
      final text = randomText(r, _wide, 14);
      final raw = RichValue(text, [
        for (var k = r.nextInt(8); k > 0; k--) randomEntity(r, text, allTypes),
      ]);
      final once = normalize(raw, all);
      expect(checkInvariants(once, all), isEmpty, reason: '#$i $raw -> $once');
      expect(normalize(once, all), once, reason: '#$i $raw');
    }
  });

  test('reconcile keeps every invariant for any edit', () {
    final r = Random(3);
    for (var i = 0; i < 8000; i++) {
      var v = randomValue(r, all, allTypes, _wide);
      for (var step = 0; step < 4; step++) {
        final edit = randomEdit(r, v.text, _wide);
        final next = reconcile(v, edit, all);
        expect(next.text, edit.applyTo(v.text));
        expect(checkInvariants(next, all), isEmpty,
            reason: '#$i.$step $v + $edit -> $next');
        v = next;
      }
    }
  });

  test('with token expansion a token is intact or gone', () {
    final r = Random(4);
    for (var i = 0; i < 6000; i++) {
      final v =
          randomValue(r, all, const ['mention', 'hashtag', 'bold'], _plain);
      final edit = expandEditForTokens(v, randomEdit(r, v.text, _plain), all);
      final next = reconcile(v, edit, all);
      final before =
          v.entities.where((e) => all.typeOf(e.type).kind == EntityKind.token);
      final after = next.entities
          .where((e) => all.typeOf(e.type).kind == EntityKind.token);
      // No token is dropped while its characters are left behind as debris:
      // every token either survives whole or lies fully inside the edit.
      for (final t in before) {
        final survived = after.any((n) => n.sameTypeAndData(t));
        final deleted = edit.start <= t.start && edit.end >= t.end;
        expect(survived || deleted, isTrue, reason: '#$i $v + $edit -> $next');
      }
    }
  });

  test('surviving characters keep exactly their styles', () {
    final r = Random(5);
    Set<String> stylesAt(RichValue v, int i) => {
          for (final e in v.entities)
            if (e.start <= i && i < e.end) '${e.type}${e.data}',
        };
    for (var i = 0; i < 8000; i++) {
      final v = randomValue(r, free, freeTypes, _plain);
      final edit = randomEdit(r, v.text, _plain);
      final next = reconcile(v, edit, free);
      for (var c = 0; c < v.text.length; c++) {
        if (c >= edit.start && c < edit.end) continue;
        final moved = c < edit.start ? c : c + edit.delta;
        expect(stylesAt(next, moved), stylesAt(v, c),
            reason: '#$i char $c: $v + $edit -> $next');
      }
    }
  });

  test('inserted text takes styles by the edge rules', () {
    final r = Random(6);
    for (var i = 0; i < 6000; i++) {
      final v = randomValue(r, free, freeTypes, _plain);
      if (v.text.isEmpty) continue;
      final at = r.nextInt(v.text.length + 1);
      final next = reconcile(v, TextEdit.insert(at, 'Q'), free);
      final got = {
        for (final e in next.entities)
          if (e.start <= at && at < e.end) '${e.type}${e.data}',
      };
      final want = {
        for (final e in v.entities)
          if ((e.start < at && at < e.end) ||
              (at == e.end && free.typeOf(e.type).edges.growsAtEnd))
            '${e.type}${e.data}',
      };
      expect(got, want, reason: '#$i $v insert at $at -> $next');
    }
  });

  test('entities away from the edit only shift', () {
    final r = Random(7);
    for (var i = 0; i < 6000; i++) {
      final v = randomValue(r, free, freeTypes, _plain);
      final edit = randomEdit(r, v.text, _plain);
      final next = reconcile(v, edit, free);
      for (final e in v.entities) {
        if (e.end < edit.start) {
          expect(next.entities, contains(e), reason: '#$i $v + $edit');
        } else if (e.start > edit.end) {
          final moved = e.moved(e.start + edit.delta, e.end + edit.delta);
          // It may have merged with a neighbour, but must still be covered.
          expect(
            next.entities.any((n) =>
                n.sameTypeAndData(moved) && n.covers(moved.start, moved.end)),
            isTrue,
            reason: '#$i $v + $edit -> $next',
          );
        }
      }
    }
  });

  test('applying an edit then its inverse restores the text', () {
    final r = Random(8);
    for (var i = 0; i < 3000; i++) {
      final v = randomValue(r, all, allTypes, _wide);
      final edit = randomEdit(r, v.text, _wide);
      final removed = v.text.substring(edit.start, edit.end);
      final next = reconcile(v, edit, all);
      final inverse =
          TextEdit(edit.start, edit.start + edit.replacement.length, removed);
      final back = reconcile(next, inverse, all);
      expect(back.text, v.text);
      expect(checkInvariants(back, all), isEmpty);
    }
  });

  test('diff of two texts reconciles to the new text', () {
    final r = Random(9);
    for (var i = 0; i < 6000; i++) {
      final v = randomValue(r, all, allTypes, _wide);
      final edit = randomEdit(r, v.text, _wide);
      final target = edit.applyTo(v.text);
      final caret = r.nextBool() ? edit.start + edit.replacement.length : null;
      final derived = TextEdit.diff(v.text, target, caret: caret);
      if (derived == null) {
        expect(target, v.text);
        continue;
      }
      expect(derived.applyTo(v.text), target, reason: '#$i $edit / $derived');
      expect(checkInvariants(reconcile(v, derived, all), all), isEmpty);
    }
  });

  test('apply, remove, slice and trim keep the invariants', () {
    final r = Random(10);
    for (var i = 0; i < 5000; i++) {
      final v = randomValue(r, all, allTypes, _wide);
      if (v.text.isEmpty) continue;
      final e = randomEntity(r, v.text, allTypes);
      final results = [
        applyEntity(v, e, all),
        removeType(v, e.type, e.start, e.end, all),
        clearFormatting(v, e.start, e.end, all,
            kinds: EntityKind.values.toSet()),
        sliceValue(v, e.start, e.end, all),
        trimValue(v, all),
        insertFragment(
            v, e.start, e.end, randomValue(r, all, allTypes, _wide), all),
      ];
      for (final result in results) {
        expect(checkInvariants(result, all), isEmpty,
            reason: '#$i $v / $e -> $result');
      }
      // Removing a type leaves none of it in the range.
      final type = all.typeOf(e.type);
      if (type.kind == EntityKind.style && e.start < e.end) {
        final s = graphemeBoundaryBefore(v.text, e.start);
        final en = graphemeBoundaryAfter(v.text, e.end);
        expect(
            results[1].inRange(s, en).where((x) => x.type == e.type), isEmpty,
            reason: '#$i $v / $e -> ${results[1]}');
      }
    }
  });

  test('the JSON codec round-trips every valid value', () {
    const codec = EntitiesJsonCodec();
    final r = Random(11);
    for (var i = 0; i < 4000; i++) {
      final v = randomValue(r, all, allTypes, _wide);
      expect(codec.decode(codec.encode(v)), v);
      expect(codec.decodeString(codec.encodeString(v)), v);
      expect(EntitiesJsonCodec(registry: all).decode(codec.encode(v)), v);
    }
  });
}
