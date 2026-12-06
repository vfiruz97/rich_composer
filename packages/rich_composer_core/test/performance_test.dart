import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

void main() {
  test('reconcile stays fast at 4096 characters and 200 entities', () {
    final registry = StandardTypes.registry();
    final text = ('lorem ipsum dolor sit amet ' * 152).substring(0, 4096);
    const types = ['bold', 'italic', 'underline', 'strike'];
    var value = normalize(
      RichValue(text, [
        for (var i = 0; i < 200; i++)
          Entity(types[i % 4], i * 20 + (i % 4), i * 20 + 12 + (i % 4)),
      ]),
      registry,
    );
    expect(value.entities, hasLength(200));

    const rounds = 500;
    final watch = Stopwatch()..start();
    for (var i = 0; i < rounds; i++) {
      value = reconcile(value, TextEdit.insert(2000 + i, 'x'), registry);
    }
    final perEdit = watch.elapsedMicroseconds / rounds;
    printOnFailure('reconcile: $perEdit µs per edit');
    // Generous bound: the budget for a keystroke is a small part of a frame.
    expect(perEdit, lessThan(2000));
    expect(checkInvariants(value, registry), isEmpty);
  });
}
