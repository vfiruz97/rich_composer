import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

void main() {
  final registry = StandardTypes.registry();
  final urls = Detector(
    id: 'url',
    pattern: RegExp(r'https?://\S+'),
    entity: (m) => Entity('link', m.start, m.end, {'href': m[0]}),
  );
  final tags = Detector(
    id: 'tag',
    pattern: RegExp(r'#\w+'),
    entity: (m) => Entity('hashtag', m.start, m.end, {'display': m[0]}),
  );

  test('finds every match', () {
    final v = RichValue('see http://a.b and #x');
    expect(detectEntities(v, [urls, tags], registry), [
      Entity('link', 4, 14, {'href': 'http://a.b'}),
      Entity('hashtag', 19, 21, {'display': '#x'}),
    ]);
  });

  test('skips code, tokens and stored entities of the same type', () {
    final v = RichValue('http://a.b http://c.d @Ann#x http://e.f', [
      Entity('code', 0, 10),
      Entity('link', 11, 21, {'href': 'other'}),
      Entity('mention', 22, 28, {'display': '@Ann#x'}),
    ]);
    expect(detectEntities(v, [urls, tags], registry), [
      Entity('link', 29, 39, {'href': 'http://e.f'}),
    ]);
  });

  test('earlier detectors win an overlap', () {
    final v = RichValue('http://a.b/#x');
    expect(detectEntities(v, [urls, tags], registry), hasLength(1));
    expect(detectEntities(v, [tags, urls], registry).single.type, 'hashtag');
  });

  test('withDetected merges for display and leaves the value alone', () {
    final v = RichValue('b http://a.b', [Entity('bold', 0, 12)]);
    final d = detectEntities(v, [urls], registry);
    final shown = withDetected(v, d, registry);
    expect(shown.entities, hasLength(2));
    expect(v.entities, hasLength(1));
    expect(checkInvariants(shown, registry), isEmpty);
  });
}
