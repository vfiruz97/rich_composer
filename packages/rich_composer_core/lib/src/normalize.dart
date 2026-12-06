import 'boundaries.dart';
import 'entity.dart';
import 'registry.dart';
import 'rich_value.dart';

/// Returns [value] with every invariant enforced against [registry].
///
/// 1. Every range is inside the text, non-empty, and never splits a grapheme
///    cluster.
/// 2. Touching or overlapping styles of one type with equal data are merged.
/// 3. A token whose text differs from its `display` data is dropped.
/// 4. Excluding types do not overlap.
/// 5. Blocks cover whole lines.
///
/// When two entities conflict, blocks win over tokens, tokens win over
/// styles, and within one kind the entity later in the list wins. The loser
/// is clipped if it is a style or block, and dropped if it is a token (its
/// characters stay as plain text).
///
/// The function is idempotent and returns an equal value for valid input.
RichValue normalize(RichValue value, EntityRegistry registry) => RichValue(
    value.text, normalizeEntities(value.text, value.entities, registry));

/// The entity-list form of [normalize]. The order of [entities] decides which
/// of two conflicting entities of the same kind is the newer one: the later.
List<Entity> normalizeEntities(
  String text,
  Iterable<Entity> entities,
  EntityRegistry registry,
) {
  final byKind = [<Entity>[], <Entity>[], <Entity>[]];
  for (final entity in entities) {
    final type = registry.typeOf(entity.type);
    final prepared = _prepare(text, entity, type);
    if (prepared != null) byKind[type.kind.index].add(prepared);
  }

  var accepted = <Entity>[];
  for (final bucket in byKind) {
    for (final entity in bucket) {
      accepted = _place(text, accepted, entity, registry);
    }
  }
  return _merge(accepted, registry);
}

/// Whether [a] and [b], which overlap, are not allowed to.
bool entitiesConflict(Entity a, EntityType ta, Entity b, EntityType tb) {
  if (a.type == b.type) {
    if (ta.kind != EntityKind.style) return true;
    return ta.mergeAdjacent && !a.sameTypeAndData(b);
  }
  return EntityType.conflict(ta, tb);
}

Entity? _prepare(String text, Entity e, EntityType type) {
  var start = e.start < 0 ? 0 : e.start;
  var end = e.end > text.length ? text.length : e.end;
  if (start >= end) return null;

  if (type.kind == EntityKind.block) {
    final lines = snapToLines(text, start, end);
    if (lines == null) return null;
    (start, end) = lines;
  } else {
    start = graphemeBoundaryBefore(text, start);
    end = graphemeBoundaryAfter(text, end);
    if (type.kind == EntityKind.token) {
      final display = e.data[EntityKeys.display];
      if (display is String && text.substring(start, end) != display) {
        return null;
      }
    }
  }
  return start == e.start && end == e.end ? e : e.moved(start, end);
}

/// Adds [entity] as the winner over everything already in [accepted].
List<Entity> _place(
  String text,
  List<Entity> accepted,
  Entity entity,
  EntityRegistry registry,
) {
  final type = registry.typeOf(entity.type);
  final out = <Entity>[];
  for (final other in accepted) {
    if (!other.overlaps(entity.start, entity.end)) {
      out.add(other);
      continue;
    }
    final otherType = registry.typeOf(other.type);
    if (!entitiesConflict(other, otherType, entity, type)) {
      out.add(other);
      continue;
    }
    switch (otherType.kind) {
      case EntityKind.token:
        break; // dropped, text stays
      case EntityKind.style:
        if (other.start < entity.start) {
          out.add(other.moved(other.start, entity.start));
        }
        if (other.end > entity.end) {
          out.add(other.moved(entity.end, other.end));
        }
      case EntityKind.block:
        final before = snapToLines(text, other.start, entity.start - 1);
        if (before != null) out.add(other.moved(before.$1, before.$2));
        final after = snapToLines(text, entity.end + 1, other.end);
        if (after != null) out.add(other.moved(after.$1, after.$2));
    }
  }
  out.add(entity);
  return out;
}

List<Entity> _merge(List<Entity> entities, EntityRegistry registry) {
  entities.sort(Entity.compare);
  final out = <Entity>[];
  final lastOfType = <String, int>{};
  final seen = <Entity>{};
  for (final entity in entities) {
    final type = registry.typeOf(entity.type);
    if (type.kind == EntityKind.style && type.mergeAdjacent) {
      final index = lastOfType[entity.type];
      if (index != null) {
        final previous = out[index];
        if (entity.start <= previous.end && previous.sameTypeAndData(entity)) {
          if (entity.end > previous.end) {
            out[index] = previous.moved(previous.start, entity.end);
          }
          continue;
        }
      }
      lastOfType[entity.type] = out.length;
      out.add(entity);
    } else if (seen.add(entity)) {
      out.add(entity);
    }
  }
  return out..sort(Entity.compare);
}
