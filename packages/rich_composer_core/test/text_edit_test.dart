import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:test/test.dart';

void main() {
  test('equal texts give no edit', () {
    expect(TextEdit.diff('abc', 'abc'), isNull);
  });
  test('finds insertion, deletion and replacement', () {
    expect(TextEdit.diff('helo', 'hello'), const TextEdit.insert(3, 'l'));
    expect(TextEdit.diff('hello', 'helo'), const TextEdit.delete(3, 4));
    expect(TextEdit.diff('teh cat', 'the cat'), const TextEdit(1, 3, 'he'));
    expect(TextEdit.diff('', 'abc'), const TextEdit.insert(0, 'abc'));
    expect(TextEdit.diff('abc', ''), const TextEdit.delete(0, 3));
  });
  test('the caret places an edit among repeated characters', () {
    expect(
        TextEdit.diff('aaa', 'aaaa', caret: 1), const TextEdit.insert(0, 'a'));
    expect(
        TextEdit.diff('aaa', 'aaaa', caret: 2), const TextEdit.insert(1, 'a'));
    expect(
        TextEdit.diff('aaa', 'aaaa', caret: 4), const TextEdit.insert(3, 'a'));
    expect(TextEdit.diff('aaa', 'aa', caret: 0), const TextEdit.delete(0, 1));
    expect(TextEdit.diff('aaa', 'aa', caret: 1), const TextEdit.delete(1, 2));
    expect(TextEdit.diff('a\n\nb', 'a\n\n\nb', caret: 2),
        const TextEdit.insert(1, '\n'));
  });
  test('a caret unrelated to the change still gives a minimal edit', () {
    expect(TextEdit.diff('hello world', 'hallo world', caret: 11),
        const TextEdit(1, 2, 'a'));
    expect(TextEdit.diff('hello world', 'hallo world', caret: 0),
        const TextEdit(1, 2, 'a'));
    expect(
        TextEdit.diff('abc', 'abXc', caret: 99), const TextEdit.insert(2, 'X'));
  });
  test('never cuts a surrogate pair', () {
    // Both emoji share the high surrogate D83D.
    final edit = TextEdit.diff('a😀b', 'a😁b')!;
    expect(edit, const TextEdit(1, 3, '😁'));
  });
  test('applying the diff reproduces the new text', () {
    const pairs = [
      ('', 'x'),
      ('abcabc', 'abc'),
      ('abc', 'abcabc'),
      ('xyz', 'abc'),
      ('aXbXc', 'aXc'),
    ];
    for (final (a, b) in pairs) {
      for (var caret = -1; caret <= b.length; caret++) {
        final edit = TextEdit.diff(a, b, caret: caret < 0 ? null : caret)!;
        expect(edit.applyTo(a), b, reason: '$a -> $b caret $caret');
      }
    }
  });
}
