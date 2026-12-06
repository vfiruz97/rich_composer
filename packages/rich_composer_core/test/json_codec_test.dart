import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

void main() {
  const codec = EntitiesJsonCodec();
  final value = RichValue('Hi @Ann, see docs', [
    Entity('bold', 0, 2),
    Entity('mention', 3, 7, {'id': '42', 'display': '@Ann'}),
    Entity('link', 13, 17, {'href': 'https://example.com'}),
    Entity('acme.ticker', 9, 12, {
      'nested': {
        'a': [1, 2.5, null, true]
      }
    }),
  ]);

  test('encodes the documented shape', () {
    expect(codec.encode(RichValue('Hi Ann', [Entity('bold', 3, 6)])), {
      'v': 1,
      'text': 'Hi Ann',
      'entities': [
        {'type': 'bold', 'offset': 3, 'length': 3},
      ],
    });
  });
  test('round-trips through maps and strings, unknown types included', () {
    expect(codec.decode(codec.encode(value)), value);
    expect(codec.decodeString(codec.encodeString(value)), value);
  });
  test('drops entities outside the text', () {
    final decoded = codec.decode({
      'text': 'abc',
      'entities': [
        {'type': 'bold', 'offset': 1, 'length': 9},
        {'type': 'bold', 'offset': 0, 'length': 0},
        {'type': 'bold', 'offset': 0, 'length': 2},
      ],
    });
    expect(decoded, RichValue('abc', [Entity('bold', 0, 2)]));
  });
  test('normalises when given a registry', () {
    final strict = EntitiesJsonCodec(registry: StandardTypes.registry());
    final decoded = strict.decode({
      'text': 'abcd',
      'entities': [
        {'type': 'bold', 'offset': 0, 'length': 2},
        {'type': 'bold', 'offset': 2, 'length': 2},
      ],
    });
    expect(decoded, RichValue('abcd', [Entity('bold', 0, 4)]));
  });
  test('rejects malformed input', () {
    expect(() => codec.decode({'text': 1}), throwsFormatException);
    expect(() => codec.decode({'v': 2, 'text': ''}), throwsFormatException);
    expect(() => codec.decode({'text': '', 'entities': 'x'}),
        throwsFormatException);
    expect(
      () => codec.decode({
        'text': 'a',
        'entities': [
          {'type': 'bold'}
        ]
      }),
      throwsFormatException,
    );
    expect(() => codec.decodeString('[]'), throwsFormatException);
  });
}
