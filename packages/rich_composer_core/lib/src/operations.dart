import 'boundaries.dart';
import 'entity.dart';
import 'normalize.dart';
import 'reconcile.dart';
import 'registry.dart';
import 'rich_value.dart';
import 'text_edit.dart';

/// How much of a range carries a given type. See [coverageOf].
enum Coverage {
  /// No part of the range has the type.
  none,

  /// Some of the range has the type.
  partial,

  /// All of the range that can carry the type has it.
  full,

  /// The whole range is occupied by entities that exclude the type, so it
  /// cannot be applied there.
  blocked,
}

/// Adds [entity] to [value] as the newest entity.
///
/// Exclusion rules are applied with [entity] as the winner: older conflicting
/// styles are clipped. Tokens and blocks still win over a new style, which is
/// split around them.
///
/// With [force] set to false a new style also yields to existing entities
/// whose type excludes it, and is applied only around them. This is what a
/// toolbar toggle wants: Bold over a selection that contains inline code
/// leaves the code alone.
///
/// ```dart
/// final v = applyEntity(RichValue('Hello'), Entity('bold', 0, 5), registry);
/// ```
RichValue applyEntity(
  RichValue value,
  Entity entity,
  EntityRegistry registry, {
  bool force = true,
}) {
  var added = [entity];
  final type = registry.typeOf(entity.type);
  if (!force && type.kind == EntityKind.style) {
    for (final other in value.inRange(entity.start, entity.end)) {
      if (!registry.typeOf(other.type).excludesType(type)) continue;
      added = [
        for (final piece in added) ...[
          if (!piece.overlaps(other.start, other.end))
            piece
          else ...[
            if (piece.start < other.start)
              piece.moved(piece.start, other.start),
            if (piece.end > other.end) piece.moved(other.end, piece.end),
          ],
        ],
      ];
    }
    if (added.isEmpty) return value;
  }
  return RichValue(
    value.text,
    normalizeEntities(value.text, [...value.entities, ...added], registry),
  );
}

/// Removes type [typeId] from `[start, end)`.
///
/// Styles are clipped or split, tokens that overlap the range are dropped
/// (their text stays), and blocks lose every line the range touches.
RichValue removeType(
  RichValue value,
  String typeId,
  int start,
  int end,
  EntityRegistry registry,
) =>
    _subtract(value, start, end, registry, (e, t) => e.type == typeId);

/// Removes every entity of the given [kinds] from `[start, end)`.
///
/// By default only styles are cleared, so tokens and blocks survive a
/// "clear formatting" command.
RichValue clearFormatting(
  RichValue value,
  int start,
  int end,
  EntityRegistry registry, {
  Set<EntityKind> kinds = const {EntityKind.style},
}) =>
    _subtract(value, start, end, registry, (e, t) => kinds.contains(t.kind));

/// Reports how much of `[start, end)` carries type [typeId].
///
/// Parts of the range occupied by entities that exclude the type are ignored,
/// so a selection that spans bold text and a mention still counts as fully
/// bold. If nothing else is left the result is [Coverage.blocked]: bold is
/// blocked inside inline code or a code block.
/// Entities with data are matched only when [data] is null or equal.
Coverage coverageOf(
  RichValue value,
  String typeId,
  int start,
  int end,
  EntityRegistry registry, {
  Map<String, Object?>? data,
}) {
  if (start >= end) return Coverage.none;
  final type = registry.typeOf(typeId);
  final probe = data == null ? null : Entity(typeId, start, end, data);

  final blocked = <(int, int)>[];
  final covered = <(int, int)>[];
  for (final entity in value.inRange(start, end)) {
    final s = entity.start < start ? start : entity.start;
    final e = entity.end > end ? end : entity.end;
    if (entity.type == typeId) {
      if (probe == null || probe.sameTypeAndData(entity)) covered.add((s, e));
      continue;
    }
    final other = registry.typeOf(entity.type);
    if (other.excludesType(type) ||
        (other.kind.index > type.kind.index &&
            EntityType.conflict(type, other))) {
      blocked.add((s, e));
    }
  }

  final blockedLength = _unionLength(blocked);
  final available = (end - start) - blockedLength;
  if (available <= 0) return Coverage.blocked;
  // Covered and blocked ranges never overlap in a valid value.
  final coveredLength = _unionLength(covered);
  if (coveredLength == 0) return Coverage.none;
  return coveredLength >= available ? Coverage.full : Coverage.partial;
}

/// Replaces `[start, end)` of [value] with [fragment], keeping the entities
/// of both. Used for paste and programmatic insertion.
RichValue insertFragment(
  RichValue value,
  int start,
  int end,
  RichValue fragment,
  EntityRegistry registry,
) {
  final base = reconcile(value, TextEdit(start, end, fragment.text), registry);
  if (fragment.isPlain) return base;
  return RichValue(
    base.text,
    normalizeEntities(
      base.text,
      [
        ...base.entities,
        for (final e in fragment.entities)
          e.moved(e.start + start, e.end + start),
      ],
      registry,
    ),
  );
}

/// Returns the part of [value] in `[start, end)` as its own value.
///
/// Styles are clipped to the range. Tokens cut by the range are dropped. The
/// range is widened to grapheme boundaries so no character is cut in half.
RichValue sliceValue(
  RichValue value,
  int start,
  int end,
  EntityRegistry registry,
) {
  RangeError.checkValidRange(start, end, value.text.length);
  start = graphemeBoundaryBefore(value.text, start);
  end = graphemeBoundaryAfter(value.text, end);
  final text = value.text.substring(start, end);
  final entities = <Entity>[];
  for (final e in value.inRange(start, end)) {
    final type = registry.typeOf(e.type);
    if (type.kind == EntityKind.token && !(e.start >= start && e.end <= end)) {
      continue;
    }
    final s = (e.start < start ? start : e.start) - start;
    final en = (e.end > end ? end : e.end) - start;
    entities.add(e.moved(s, en));
  }
  return RichValue(text, normalizeEntities(text, entities, registry));
}

/// Strips leading and trailing whitespace and shifts or clips the entities,
/// so a message never starts or ends with a styled space.
RichValue trimValue(RichValue value, EntityRegistry registry) {
  final text = value.text;
  final trimmedRight = text.trimRight();
  var result = value;
  if (trimmedRight.length != text.length) {
    result = reconcile(
      result,
      TextEdit.delete(trimmedRight.length, text.length),
      registry,
    );
  }
  final leading = trimmedRight.length - trimmedRight.trimLeft().length;
  if (leading > 0) {
    result = reconcile(result, TextEdit.delete(0, leading), registry);
  }
  return result;
}

RichValue _subtract(
  RichValue value,
  int start,
  int end,
  EntityRegistry registry,
  bool Function(Entity, EntityType) test,
) {
  if (start >= end) return value;
  final text = value.text;
  // A character is cleared whole, never half of it.
  start = graphemeBoundaryBefore(text, start);
  end = graphemeBoundaryAfter(text, end);
  final out = <Entity>[];
  var changed = false;
  for (final entity in value.entities) {
    final type = registry.typeOf(entity.type);
    if (!entity.overlaps(start, end) || !test(entity, type)) {
      out.add(entity);
      continue;
    }
    changed = true;
    switch (type.kind) {
      case EntityKind.token:
        break;
      case EntityKind.style:
        if (entity.start < start) out.add(entity.moved(entity.start, start));
        if (entity.end > end) out.add(entity.moved(end, entity.end));
      case EntityKind.block:
        final from = lineStartOf(text, start);
        final to = lineEndOf(text, end);
        final before = snapToLines(text, entity.start, from - 1);
        if (before != null) out.add(entity.moved(before.$1, before.$2));
        final after = snapToLines(text, to + 1, entity.end);
        if (after != null) out.add(entity.moved(after.$1, after.$2));
    }
  }
  if (!changed) return value;
  return RichValue(text, normalizeEntities(text, out, registry));
}

int _unionLength(List<(int, int)> ranges) {
  if (ranges.isEmpty) return 0;
  ranges.sort((x, y) => x.$1.compareTo(y.$1));
  var total = 0;
  var (curStart, curEnd) = ranges.first;
  for (final (s, e) in ranges.skip(1)) {
    if (s > curEnd) {
      total += curEnd - curStart;
      (curStart, curEnd) = (s, e);
    } else if (e > curEnd) {
      curEnd = e;
    }
  }
  return total + (curEnd - curStart);
}
