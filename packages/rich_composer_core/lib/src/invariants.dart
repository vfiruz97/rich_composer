import 'boundaries.dart';
import 'entity.dart';
import 'normalize.dart';
import 'registry.dart';
import 'rich_value.dart';

/// Lists every invariant that [value] violates; empty when it is valid.
///
/// Useful on a server to reject malformed input, and in tests.
///
/// ```dart
/// final problems = checkInvariants(value, registry);
/// if (problems.isNotEmpty) throw FormatException(problems.join('; '));
/// ```
List<String> checkInvariants(RichValue value, EntityRegistry registry) {
  final problems = <String>[];
  final text = value.text;
  final entities = value.entities;

  for (var i = 0; i < entities.length; i++) {
    final e = entities[i];
    final type = registry.typeOf(e.type);

    if (!(0 <= e.start && e.start < e.end && e.end <= text.length)) {
      problems.add('$e is outside the text or empty');
      continue;
    }
    if (i > 0 && Entity.compare(entities[i - 1], e) > 0) {
      problems.add('$e is out of order');
    }

    if (type.kind == EntityKind.block) {
      if (!isLineStart(text, e.start) || !isLineEnd(text, e.end)) {
        problems.add('$e does not cover whole lines');
      }
    } else if (!isGraphemeBoundary(text, e.start) ||
        !isGraphemeBoundary(text, e.end)) {
      problems.add('$e splits a grapheme cluster');
    }

    if (type.kind == EntityKind.token) {
      final display = e.data[EntityKeys.display];
      if (display is String && value.textOf(e) != display) {
        problems.add('$e does not match its display text');
      }
    }

    for (var j = i + 1; j < entities.length; j++) {
      final other = entities[j];
      if (other.start > e.end) break;
      final otherType = registry.typeOf(other.type);
      final overlap = other.start < e.end;
      if (overlap && entitiesConflict(e, type, other, otherType)) {
        problems.add('$e and $other must not overlap');
      } else if (type.kind == EntityKind.style &&
          type.mergeAdjacent &&
          e.sameTypeAndData(other)) {
        problems.add('$e and $other should be merged');
      } else if (overlap && e == other) {
        problems.add('$e is duplicated');
      }
    }
  }
  return problems;
}
