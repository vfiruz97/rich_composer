import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rich_composer/rich_composer.dart';

Entity bold(int s, int e) => Entity(TypeIds.bold, s, e);
Entity italic(int s, int e) => Entity(TypeIds.italic, s, e);

/// Simulates what a text field does when the user edits: assigns `value`.
extension on RichComposerController {
  void type(String inserted) {
    final s = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    value = TextEditingValue(
      text: text.replaceRange(s.start, s.end, inserted),
      selection: TextSelection.collapsed(offset: s.start + inserted.length),
    );
  }

  void select(int base, [int? extent]) =>
      selection = TextSelection(baseOffset: base, extentOffset: extent ?? base);
}

void main() {
  group('value', () {
    test('starts from text or a rich value', () {
      expect(RichComposerController(text: 'hi').rawText, 'hi');
      final c = RichComposerController(value: RichValue('hi', [bold(0, 2)]));
      expect(c.text, 'hi');
      expect(c.entities, [bold(0, 2)]);
    });

    test('typing shifts entities through the edit', () {
      final c = RichComposerController(
        value: RichValue('hello world', [bold(6, 11)]),
      );
      c.select(0);
      c.type('oh ');
      expect(c.richValue, RichValue('oh hello world', [bold(9, 14)]));
      c.select(14);
      c.type('!');
      expect(c.entities, [bold(9, 15)]);
    });

    test('text setter and clear drop entities', () {
      final c = RichComposerController(value: RichValue('hi', [bold(0, 2)]));
      c.text = 'new';
      expect(c.richValue, RichValue('new'));
      c.richValue = RichValue('hi', [bold(0, 2)]);
      c.clear();
      expect(c.richValue, RichValue.empty);
      expect(c.isBlank, isTrue);
    });

    test('encodes and decodes through codecs', () {
      const codec = EntitiesJsonCodec();
      final c = RichComposerController(value: RichValue(' hi ', [bold(1, 3)]));
      expect(c.encode(codec)['text'], ' hi ');
      expect(
        c.encode(codec, trim: true),
        codec.encode(RichValue('hi', [bold(0, 2)])),
      );
      final other = RichComposerController()..decode(codec, c.encode(codec));
      expect(other.richValue, c.richValue);
    });

    test('keeps entities of unknown types', () {
      final unknown = Entity('acme.new', 0, 2, {'k': 1});
      final c = RichComposerController(value: RichValue('hi there', [unknown]));
      c.select(0);
      c.type('x');
      expect(c.entities, [unknown.moved(1, 3)]);
    });

    test('reports changes with their cause', () {
      final c = RichComposerController();
      final causes = <ChangeCause>[];
      c.changes.listen((change) => causes.add(change.cause));
      c.type('hello');
      c.select(0, 5);
      c.toggle(TypeIds.bold);
      c.undo();
      c.clear();
      expect(causes, [
        ChangeCause.input,
        ChangeCause.command,
        ChangeCause.history,
        ChangeCause.programmatic,
      ]);
    });
  });

  group('toggle on a range', () {
    test('applies, then removes', () {
      final c = RichComposerController(text: 'hello world');
      c.select(0, 5);
      expect(c.stateOf(TypeIds.bold), StyleState.off);
      c.toggle(TypeIds.bold);
      expect(c.entities, [bold(0, 5)]);
      expect(c.stateOf(TypeIds.bold), StyleState.on);
      expect(c.selection, const TextSelection(baseOffset: 0, extentOffset: 5));
      c.toggle(TypeIds.bold);
      expect(c.entities, isEmpty);
    });

    test('a mixed selection becomes fully styled', () {
      final c = RichComposerController(
        value: RichValue('hello world', [bold(0, 5)]),
      );
      c.select(3, 8);
      expect(c.stateOf(TypeIds.bold), StyleState.mixed);
      c.toggle(TypeIds.bold);
      expect(c.entities, [bold(0, 8)]);
    });

    test('styles stack', () {
      final c = RichComposerController(text: 'hello');
      c.select(0, 5);
      c.toggle(TypeIds.bold);
      c.toggle(TypeIds.italic);
      c.toggle(TypeIds.strike);
      expect(c.stylesAt(), {TypeIds.bold, TypeIds.italic, TypeIds.strike});
    });

    test('setStyle and clearFormatting take explicit ranges', () {
      final c = RichComposerController(text: 'hello world');
      c.setStyle(TypeIds.bold, true, range: const TextRange(start: 0, end: 11));
      c.setStyle(
        TypeIds.italic,
        true,
        range: const TextRange(start: 0, end: 5),
      );
      c.clearFormatting(range: const TextRange(start: 3, end: 8));
      expect(c.entities, [bold(0, 3), italic(0, 3), bold(8, 11)]);
    });
  });

  group('toggle on a caret', () {
    test('styles the text typed next and leaves the rest alone', () {
      final c = RichComposerController(text: 'ab');
      c.select(2);
      c.toggle(TypeIds.bold);
      expect(c.entities, isEmpty);
      expect(c.stateOf(TypeIds.bold), StyleState.on);
      c.type('c');
      c.type('d');
      expect(c.richValue, RichValue('abcd', [bold(2, 4)]));
    });

    test('a second toggle turns it off again', () {
      final c = RichComposerController(text: 'ab');
      c.select(2);
      c.toggle(TypeIds.bold);
      c.toggle(TypeIds.bold);
      expect(c.stateOf(TypeIds.bold), StyleState.off);
      c.type('c');
      expect(c.entities, isEmpty);
    });

    test('can switch a style off at the end of a styled run', () {
      final c = RichComposerController(value: RichValue('ab', [bold(0, 2)]));
      c.select(2);
      expect(c.stateOf(TypeIds.bold), StyleState.on);
      c.toggle(TypeIds.bold);
      c.type('c');
      c.type('d');
      expect(c.richValue, RichValue('abcd', [bold(0, 2)]));
    });

    test('moving the caret clears pending styles', () {
      final c = RichComposerController(text: 'ab');
      c.select(2);
      c.toggle(TypeIds.bold);
      c.select(1);
      expect(c.stateOf(TypeIds.bold), StyleState.off);
      c.type('x');
      expect(c.entities, isEmpty);
    });

    test('works in an empty, unfocused field', () {
      final c = RichComposerController();
      c.toggle(TypeIds.italic);
      c.type('hi');
      expect(c.richValue, RichValue('hi', [italic(0, 2)]));
    });

    test('pending styles follow an IME composition', () {
      final c = RichComposerController();
      c.toggle(TypeIds.bold);
      c.value = const TextEditingValue(
        text: 'k',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );
      c.value = const TextEditingValue(
        text: 'か',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );
      c.value = const TextEditingValue(
        text: 'かな',
        selection: TextSelection.collapsed(offset: 2),
      );
      expect(c.richValue, RichValue('かな', [bold(0, 2)]));
    });
  });

  group('insertion commands', () {
    test('insertText replaces the selection and can set styles', () {
      final c = RichComposerController(
        value: RichValue('hello world', [bold(0, 11)]),
      );
      c.select(6, 11);
      c.insertText('you', styles: {TypeIds.italic});
      expect(c.richValue, RichValue('hello you', [bold(0, 6), italic(6, 9)]));
      expect(c.selection, const TextSelection.collapsed(offset: 9));
    });

    test('insertValue keeps the fragment entities', () {
      final c = RichComposerController(text: 'a b');
      c.select(2);
      c.insertValue(RichValue('big ', [bold(0, 3)]));
      expect(c.richValue, RichValue('a big b', [bold(2, 5)]));
    });
  });

  group('history', () {
    testWidgets('undo and redo restore entities', (tester) async {
      final c = RichComposerController(text: 'hello');
      addTearDown(c.dispose);
      c.select(0, 5);
      c.toggle(TypeIds.bold);
      c.toggle(TypeIds.italic);
      expect(c.canUndo, isTrue);
      c.undo();
      expect(c.entities, [bold(0, 5)]);
      c.undo();
      expect(c.entities, isEmpty);
      expect(c.canUndo, isFalse);
      c.redo();
      c.redo();
      expect(c.entities, [bold(0, 5), italic(0, 5)]);
      expect(c.canRedo, isFalse);
    });

    testWidgets('typing is coalesced until a pause', (tester) async {
      final c = RichComposerController();
      addTearDown(c.dispose);
      c.type('a');
      await tester.pump(const Duration(milliseconds: 100));
      c.type('b');
      await tester.pump(const Duration(milliseconds: 100));
      c.type('c');
      await tester.pump(const Duration(milliseconds: 600));
      c.type('d');
      c.type('e');
      expect(c.text, 'abcde');
      c.undo();
      expect(c.text, 'abc');
      c.undo();
      expect(c.text, '');
      c.redo();
      expect(c.text, 'abc');
    });

    testWidgets('a new edit clears the redo stack', (tester) async {
      final c = RichComposerController();
      addTearDown(c.dispose);
      c.type('a');
      c.undo();
      c.type('b');
      expect(c.canRedo, isFalse);
    });

    testWidgets('the depth is limited', (tester) async {
      final c = RichComposerController(text: 'x', historyLimit: 3);
      addTearDown(c.dispose);
      for (var i = 0; i < 10; i++) {
        c.select(0, 1);
        c.toggle(TypeIds.bold);
      }
      var steps = 0;
      while (c.canUndo) {
        c.undo();
        steps++;
      }
      expect(steps, 3);
    });
  });

  group('hooks', () {
    test('onBeforeChange can veto', () {
      final c = RichComposerController(
        text: 'abc',
        onBeforeChange: (old, proposed, cause) =>
            proposed.text.length > 4 ? old : proposed,
      );
      c.select(3);
      c.type('d');
      expect(c.text, 'abcd');
      c.type('e');
      expect(c.text, 'abcd');
      expect(c.selection, const TextSelection.collapsed(offset: 4));
    });

    test('onBeforeChange can rewrite', () {
      final c = RichComposerController(
        onBeforeChange: (old, proposed, cause) => cause == ChangeCause.input
            ? RichValue(proposed.text.replaceAll('\n', ' '), proposed.entities)
            : proposed,
      );
      c.type('a\nb');
      expect(c.text, 'a b');
    });

    test('feature interceptors run before the host hook', () {
      final order = <String>[];
      final c = RichComposerController(
        features: [_Interceptor(() => order.add('feature'))],
        onBeforeChange: (old, proposed, cause) {
          order.add('host');
          return null;
        },
      );
      c.type('a');
      expect(order, ['feature', 'host']);
    });
  });

  group('features', () {
    test('only registered types are known', () {
      final c = RichComposerController(
        features: const [BasicStylesFeature(underline: false, strike: false)],
      );
      expect(c.registry.types.contains(TypeIds.bold), isTrue);
      expect(c.registry.types.contains(TypeIds.underline), isFalse);
      expect(c.registry.commands.keys, [TypeIds.bold, TypeIds.italic]);
    });

    test('shortcuts can be switched off', () {
      final c = RichComposerController(
        features: const [BasicStylesFeature(shortcuts: false)],
      );
      expect(c.registry.shortcuts, isEmpty);
      expect(
        RichComposerController(features: const [BasicStylesFeature()])
            .registry
            .shortcuts,
        hasLength(4),
      );
    });

    test('can be replaced on a live controller; entities stay stored', () {
      final c = RichComposerController(value: RichValue('hi', [bold(0, 2)]));
      var notified = 0;
      c.addListener(() => notified++);
      c.features = const [];
      expect(notified, 1);
      expect(c.entities, [bold(0, 2)]);
      expect(c.registry.stylerOf(TypeIds.bold), isNull);
    });

    test('a duplicate feature id is rejected', () {
      expect(
        () => RichComposerController(
          features: const [BasicStylesFeature(), BasicStylesFeature()],
        ),
        throwsArgumentError,
      );
    });
  });

  test('shortcut labels follow the platform', () {
    const s = ComposerShortcut.mod(LogicalKeyboardKey.keyX, shift: true);
    expect(s.label(TargetPlatform.macOS), '⇧⌘X');
    expect(s.label(TargetPlatform.windows), 'Ctrl+Shift+X');
    expect(
      s.toActivator(TargetPlatform.macOS),
      isA<SingleActivator>().having((a) => a.meta, 'meta', isTrue),
    );
  });
}

class _Interceptor extends ComposerFeature {
  const _Interceptor(this.onCall);
  final void Function() onCall;

  @override
  String get id => 'test.interceptor';

  @override
  void register(FeatureRegistry registry) {
    registry.changeInterceptor((old, proposed, cause) {
      onCall();
      return proposed;
    });
  }
}
