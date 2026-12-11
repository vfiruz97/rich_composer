/// How an entity behaves as a unit.
enum EntityKind {
  /// A formatting range that is edited character by character (bold, link).
  style,

  /// An atomic range that is inserted and deleted as one unit (mention).
  token,

  /// A range that always covers whole lines (quote, code block).
  block,
}

/// Whether text inserted exactly at an entity boundary joins the entity.
enum EdgeBehavior {
  /// Text typed at either boundary stays outside the entity.
  exclusive,

  /// Text typed at the end joins the entity; text typed at the start does not.
  inclusiveEnd,

  /// Text typed at the start joins the entity; text typed at the end does not.
  inclusiveStart,

  /// Text typed at either boundary joins the entity.
  inclusive;

  /// Whether an insertion exactly at the entity start extends it.
  bool get growsAtStart => this == inclusiveStart || this == inclusive;

  /// Whether an insertion exactly at the entity end extends it.
  bool get growsAtEnd => this == inclusiveEnd || this == inclusive;
}

/// What a single backspace does when the caret is right after a token.
enum TokenDeleteMode {
  /// The whole token is removed in one step.
  removeWhole,

  /// The first press selects the token, the second removes it.
  selectThenRemove,

  /// The entity is dropped, its characters stay as plain text and one
  /// character is deleted.
  degradeToText,
}

/// The definition of one kind of entity: its id and editing rules.
///
/// Types are registered in an [EntityRegistry]. The reconciliation engine
/// reads only these rules and has no built-in knowledge of any type.
///
/// ```dart
/// const highlight = EntityType.style('acme.highlight');
/// const ticker = EntityType.token('acme.ticker');
/// ```
class EntityType {
  /// Creates a type with every rule given explicitly.
  const EntityType({
    required this.id,
    required this.kind,
    required this.edges,
    this.excludes = const {},
    this.mergeAdjacent = false,
    this.singleLine = false,
    this.literal = false,
    this.tokenDeleteMode = TokenDeleteMode.removeWhole,
  });

  /// Creates a style type. By default text typed at its end extends it and
  /// touching ranges with equal data merge.
  const EntityType.style(
    this.id, {
    this.edges = EdgeBehavior.inclusiveEnd,
    this.excludes = const {},
    this.mergeAdjacent = true,
    this.singleLine = false,
    this.literal = false,
  })  : kind = EntityKind.style,
        tokenDeleteMode = TokenDeleteMode.removeWhole;

  /// Creates an atomic token type.
  const EntityType.token(
    this.id, {
    this.excludes = const {},
    this.tokenDeleteMode = TokenDeleteMode.removeWhole,
  })  : kind = EntityKind.token,
        edges = EdgeBehavior.exclusive,
        mergeAdjacent = false,
        singleLine = true,
        literal = false;

  /// Creates a block type that always covers whole lines.
  const EntityType.block(
    this.id, {
    this.excludes = const {},
  })  : kind = EntityKind.block,
        edges = EdgeBehavior.inclusive,
        mergeAdjacent = false,
        singleLine = false,
        literal = false,
        tokenDeleteMode = TokenDeleteMode.removeWhole;

  /// The rules used for an id that is not registered: an opaque style that
  /// shifts with the text, never grows and never merges.
  const EntityType.unknown(String id)
      : this.style(id, edges: EdgeBehavior.exclusive, mergeAdjacent: false);

  /// Exclusion pattern that matches every other type.
  static const String any = '*';

  /// Exclusion pattern that matches every [EntityKind.style] type.
  static const String anyStyle = 'kind:style';

  /// Exclusion pattern that matches every [EntityKind.token] type.
  static const String anyToken = 'kind:token';

  /// Exclusion pattern that matches every [EntityKind.block] type.
  static const String anyBlock = 'kind:block';

  /// Unique id, namespaced by convention for app types (`acme.ticker`).
  final String id;

  /// Whether this is a style, a token or a block.
  final EntityKind kind;

  /// How insertions at the boundaries behave.
  final EdgeBehavior edges;

  /// Type ids, or the patterns [any], [anyStyle], [anyToken] and [anyBlock],
  /// that may not overlap this type. Exclusion is symmetric.
  final Set<String> excludes;

  /// Whether touching or overlapping ranges of this type with equal data are
  /// merged into one. Only meaningful for styles.
  final bool mergeAdjacent;

  /// Whether a line break typed inside the range ends it there instead of
  /// growing it (inline code, links).
  final bool singleLine;

  /// Whether text inside the range is taken as typed: a typing rule whose
  /// delimiters lie inside it does not fire, and a paste into it keeps only
  /// its text (inline code).
  final bool literal;

  /// What backspace does right after a token of this type.
  final TokenDeleteMode tokenDeleteMode;

  /// Whether [excludes] names [other], directly or through a pattern.
  bool excludesType(EntityType other) {
    if (excludes.isEmpty || other.id == id) return false;
    return excludes.contains(other.id) ||
        excludes.contains(any) ||
        excludes.contains('kind:${other.kind.name}');
  }

  /// Whether ranges of types [a] and [b] may not overlap.
  ///
  /// True when either excludes the other, and always for two tokens or two
  /// blocks, which never overlap each other.
  static bool conflict(EntityType a, EntityType b) {
    if (a.kind == b.kind && a.kind != EntityKind.style) return true;
    return a.excludesType(b) || b.excludesType(a);
  }

  /// Returns a copy with some rules replaced, to relax or tighten a default.
  EntityType copyWith({
    EdgeBehavior? edges,
    Set<String>? excludes,
    bool? mergeAdjacent,
    bool? singleLine,
    bool? literal,
    TokenDeleteMode? tokenDeleteMode,
  }) =>
      EntityType(
        id: id,
        kind: kind,
        edges: edges ?? this.edges,
        excludes: excludes ?? this.excludes,
        mergeAdjacent: mergeAdjacent ?? this.mergeAdjacent,
        singleLine: singleLine ?? this.singleLine,
        literal: literal ?? this.literal,
        tokenDeleteMode: tokenDeleteMode ?? this.tokenDeleteMode,
      );

  @override
  String toString() => 'EntityType($id, ${kind.name})';
}

/// Well-known keys of [Entity.data].
abstract final class EntityKeys {
  /// The exact text a token occupies. A token whose text no longer equals
  /// this string is dropped.
  static const String display = 'display';

  /// The target of a link.
  static const String href = 'href';

  /// The app-level id a token points to (user id, tag id).
  static const String id = 'id';

  /// The language of a code block.
  static const String language = 'language';
}

/// One typed range over the text of a [RichValue].
///
/// Offsets are UTF-16 code units, the same unit as a Dart [String] index.
///
/// ```dart
/// final bold = Entity('bold', 0, 5);
/// final link = Entity('link', 6, 11, {'href': 'https://example.com'});
/// ```
class Entity {
  /// Creates an entity of [type] covering `[start, end)`.
  Entity(this.type, this.start, this.end,
      [Map<String, Object?> data = const {}])
      : data = data.isEmpty ? const {} : Map.unmodifiable(data);

  /// The id of the entity's [EntityType].
  final String type;

  /// Start offset, inclusive.
  final int start;

  /// End offset, exclusive.
  final int end;

  /// Extra JSON-compatible attributes (link target, user id, language).
  final Map<String, Object?> data;

  /// Number of code units covered.
  int get length => end - start;

  /// Whether this range and `[start, end)` share at least one code unit.
  bool overlaps(int start, int end) => this.start < end && this.end > start;

  /// Whether this range fully contains `[start, end)`.
  bool covers(int start, int end) => this.start <= start && this.end >= end;

  /// Returns a copy at a new position, keeping type and data.
  Entity moved(int start, int end) => Entity(type, start, end, data);

  /// Returns a copy with different data.
  Entity withData(Map<String, Object?> data) => Entity(type, start, end, data);

  /// Whether [other] has the same type and deeply equal data.
  bool sameTypeAndData(Entity other) =>
      type == other.type && _deepEquals(data, other.data);

  /// Canonical order: by start, then longer first, then by type id.
  static int compare(Entity a, Entity b) {
    var c = a.start.compareTo(b.start);
    if (c != 0) return c;
    c = b.end.compareTo(a.end);
    if (c != 0) return c;
    return a.type.compareTo(b.type);
  }

  @override
  bool operator ==(Object other) =>
      other is Entity &&
      other.start == start &&
      other.end == end &&
      sameTypeAndData(other);

  @override
  int get hashCode => Object.hash(type, start, end, data.length);

  @override
  String toString() =>
      'Entity($type, $start..$end${data.isEmpty ? '' : ', $data'})';
}

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
