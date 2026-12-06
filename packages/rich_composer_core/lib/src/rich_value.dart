import 'entity.dart';

/// An immutable rich text value: plain [text] plus typed [entities] over it.
///
/// This is the single source of truth of a composer. Styled output is always
/// derived from it.
///
/// ```dart
/// final value = RichValue('Hello world', [Entity('bold', 0, 5)]);
/// print(value.text); // Hello world
/// ```
///
/// The constructor only sorts the entities. Use `normalize` to enforce the
/// invariants (merging, exclusions, line snapping) against a registry.
class RichValue {
  /// Creates a value. [entities] are copied and sorted with [Entity.compare].
  factory RichValue(String text, [Iterable<Entity> entities = const []]) {
    final list = entities.toList()..sort(Entity.compare);
    return RichValue._(text, List.unmodifiable(list));
  }

  const RichValue._(this.text, this.entities);

  /// The value with no text and no entities.
  static const RichValue empty = RichValue._('', []);

  /// The raw text, exactly what the user sees minus styling.
  final String text;

  /// The entities, sorted by start, then longer first. Unmodifiable.
  final List<Entity> entities;

  /// Whether [text] is empty.
  bool get isEmpty => text.isEmpty;

  /// Whether there are no entities.
  bool get isPlain => entities.isEmpty;

  /// The entities whose type id is [type].
  Iterable<Entity> ofType(String type) => entities.where((e) => e.type == type);

  /// The entities that overlap `[start, end)`.
  Iterable<Entity> inRange(int start, int end) =>
      entities.where((e) => e.overlaps(start, end));

  /// The text covered by [entity].
  String textOf(Entity entity) => text.substring(entity.start, entity.end);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! RichValue ||
        other.text != text ||
        other.entities.length != entities.length) {
      return false;
    }
    for (var i = 0; i < entities.length; i++) {
      if (entities[i] != other.entities[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(text, Object.hashAll(entities));

  @override
  String toString() => 'RichValue(${_quote(text)}, $entities)';

  static String _quote(String s) => '"${s.replaceAll('\n', r'\n')}"';
}
