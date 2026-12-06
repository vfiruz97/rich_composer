import 'entity.dart';
import 'normalize.dart';
import 'registry.dart';
import 'rich_value.dart';

/// Finds ranges that should look like entities without being stored, such as
/// a web address the user typed.
///
/// Detected entities are recomputed whenever the text changes. They are
/// drawn like real ones but never become part of the value, so they are not
/// atomic and they disappear when the text stops matching.
///
/// ```dart
/// final tickers = Detector(
///   id: 'acme.ticker',
///   pattern: RegExp(r'\$[A-Z]{1,5}\b'),
///   entity: (m) => Entity('acme.ticker', m.start, m.end,
///       {'symbol': m[0]!.substring(1), 'display': m[0]}),
/// );
/// ```
class Detector {
  /// Creates a detector that calls [entity] for every match of [pattern].
  const Detector({
    required this.id,
    required this.pattern,
    required this.entity,
  });

  /// A unique id.
  final String id;

  /// What to look for.
  final Pattern pattern;

  /// Builds the entity for a match, or returns null to skip it. The entity
  /// may cover a part of the match.
  final Entity? Function(Match match) entity;
}

/// Runs [detectors] over [value] and returns the entities found.
///
/// A match is skipped when it overlaps a stored token, a stored entity of
/// the same type, or anything its type may not overlap (a web address inside
/// inline code). Earlier detectors win over later ones.
List<Entity> detectEntities(
  RichValue value,
  Iterable<Detector> detectors,
  EntityRegistry registry,
) {
  final text = value.text;
  if (text.isEmpty) return const [];
  final found = <Entity>[];
  for (final detector in detectors) {
    for (final match in detector.pattern.allMatches(text)) {
      final e = detector.entity(match);
      if (e == null || e.start < 0 || e.end > text.length || e.start >= e.end) {
        continue;
      }
      final type = registry.typeOf(e.type);
      var free = true;
      for (final other in value.inRange(e.start, e.end)) {
        final otherType = registry.typeOf(other.type);
        if (other.type == e.type ||
            otherType.kind == EntityKind.token ||
            EntityType.conflict(type, otherType)) {
          free = false;
          break;
        }
      }
      if (free && !found.any((f) => f.overlaps(e.start, e.end))) found.add(e);
    }
  }
  return found..sort(Entity.compare);
}

/// [value] with [detected] entities added, for drawing or encoding.
RichValue withDetected(
  RichValue value,
  List<Entity> detected,
  EntityRegistry registry,
) {
  if (detected.isEmpty) return value;
  return RichValue(
    value.text,
    normalizeEntities(
      value.text,
      [...value.entities, ...detected],
      registry,
    ),
  );
}
