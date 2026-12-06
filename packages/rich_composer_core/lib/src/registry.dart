import 'entity.dart';

/// The set of [EntityType]s known to a composer or a server.
///
/// Ids that are not registered resolve to [EntityType.unknown], so entities
/// written by a newer client are preserved and shifted, never dropped.
///
/// ```dart
/// final registry = EntityRegistry([
///   const EntityType.style('bold'),
///   const EntityType.token('mention', excludes: {EntityType.anyStyle}),
/// ]);
/// ```
class EntityRegistry {
  /// Creates a registry holding [types].
  EntityRegistry([Iterable<EntityType> types = const []]) {
    types.forEach(register);
  }

  final Map<String, EntityType> _types = {};
  final Map<String, EntityType> _unknown = {};

  /// Adds [type], replacing any type registered under the same id.
  void register(EntityType type) => _types[type.id] = type;

  /// Removes the type registered under [id], if any.
  void unregister(String id) => _types.remove(id);

  /// Whether a type is registered under [id].
  bool contains(String id) => _types.containsKey(id);

  /// The type registered under [id], or null.
  EntityType? lookup(String id) => _types[id];

  /// The type registered under [id], or the [EntityType.unknown] rules.
  EntityType typeOf(String id) =>
      _types[id] ?? (_unknown[id] ??= EntityType.unknown(id));

  /// All registered types, in registration order.
  Iterable<EntityType> get types => _types.values;
}
