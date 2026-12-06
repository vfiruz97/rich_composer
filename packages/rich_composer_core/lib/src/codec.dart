import 'dart:convert';

import 'entity.dart';
import 'normalize.dart';
import 'registry.dart';
import 'rich_value.dart';

/// Converts a [RichValue] to and from an external format [T].
///
/// Implement this to add an app-specific wire format.
abstract class RichCodec<T> {
  /// Const constructor for subclasses.
  const RichCodec();

  /// A stable id, used to look up per-type handlers.
  String get id;

  /// Converts [value] to the external format.
  T encode(RichValue value);

  /// Parses [input]. Throws a [FormatException] when it is malformed.
  RichValue decode(T input);
}

/// The canonical, lossless JSON form of a [RichValue].
///
/// ```json
/// {"v": 1, "text": "Hi Ann", "entities": [
///   {"type": "mention", "offset": 3, "length": 3, "data": {"id": "42"}}
/// ]}
/// ```
///
/// Offsets and lengths are UTF-16 code units. Unknown entity types are kept
/// as they are, so `decode(encode(v)) == v` for every valid value.
///
/// ```dart
/// const codec = EntitiesJsonCodec();
/// final json = codec.encode(value);
/// final same = codec.decode(json);
/// ```
class EntitiesJsonCodec extends RichCodec<Map<String, Object?>> {
  /// Creates the codec. When [registry] is given, decoded values are
  /// normalised against it; otherwise only out-of-range entities are dropped.
  const EntitiesJsonCodec({this.registry});

  /// The format version written to the `v` field.
  static const int version = 1;

  /// Registry used to normalise decoded values, if any.
  final EntityRegistry? registry;

  @override
  String get id => 'json';

  @override
  Map<String, Object?> encode(RichValue value) => {
        'v': version,
        'text': value.text,
        'entities': [
          for (final e in value.entities)
            {
              'type': e.type,
              'offset': e.start,
              'length': e.length,
              if (e.data.isNotEmpty) 'data': e.data,
            },
        ],
      };

  @override
  RichValue decode(Map<String, Object?> input) {
    final v = input['v'];
    if (v != null && v != version) {
      throw FormatException('Unsupported rich value version: $v');
    }
    final text = input['text'];
    if (text is! String) {
      throw const FormatException('"text" must be a string');
    }
    final rawEntities = input['entities'] ?? const <Object?>[];
    if (rawEntities is! List) {
      throw const FormatException('"entities" must be a list');
    }

    final entities = <Entity>[];
    for (final raw in rawEntities) {
      if (raw is! Map) {
        throw const FormatException('An entity must be an object');
      }
      final type = raw['type'];
      final offset = raw['offset'];
      final length = raw['length'];
      final data = raw['data'];
      if (type is! String || offset is! int || length is! int) {
        throw FormatException('Malformed entity: $raw');
      }
      if (data != null && data is! Map) {
        throw FormatException('Entity "data" must be an object: $raw');
      }
      if (offset < 0 || length <= 0 || offset + length > text.length) continue;
      entities.add(Entity(
        type,
        offset,
        offset + length,
        data == null ? const {} : Map<String, Object?>.from(data as Map),
      ));
    }

    final registry = this.registry;
    return registry == null
        ? RichValue(text, entities)
        : RichValue(text, normalizeEntities(text, entities, registry));
  }

  /// Encodes [value] as a JSON string.
  String encodeString(RichValue value) => jsonEncode(encode(value));

  /// Decodes a JSON string produced by [encodeString].
  RichValue decodeString(String source) {
    final Object? json = jsonDecode(source);
    if (json is! Map<String, Object?>) {
      throw const FormatException('Expected a JSON object');
    }
    return decode(json);
  }
}
