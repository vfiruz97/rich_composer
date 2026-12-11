import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

/// A fake system clipboard that holds plain text only.
class FakeClipboard {
  String? text;
  int writes = 0;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          switch (call.method) {
            case 'Clipboard.setData':
              text = (call.arguments as Map)['text'] as String?;
              writes++;
              return null;
            case 'Clipboard.getData':
              return text == null ? null : {'text': text};
            case 'Clipboard.hasStrings':
              return {'value': text != null && text!.isNotEmpty};
          }
          return null;
        });
  }
}

Entity bold(int s, int e) => Entity(TypeIds.bold, s, e);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeClipboard clipboard;

  setUp(() {
    clipboard = FakeClipboard()..install();
  });

  RichComposerController source() => RichComposerController(
    value: RichValue('one two three', [
      bold(0, 7),
      Entity(TypeIds.link, 4, 13, {'href': 'https://x.dev'}),
    ]),
  );

  test(
    'copy writes plain text; paste in the app restores the entities',
    () async {
      final a = source();
      a.selection = const TextSelection(baseOffset: 2, extentOffset: 9);
      expect(await a.copy(), isTrue);
      expect(clipboard.text, 'e two t');
      expect(a.text, 'one two three');

      final b = RichComposerController(text: '[]');
      b.selection = const TextSelection.collapsed(offset: 1);
      await b.paste();
      expect(
        b.richValue,
        RichValue('[e two t]', [
          bold(1, 6),
          Entity(TypeIds.link, 3, 8, {'href': 'https://x.dev'}),
        ]),
      );
      expect(b.selection, const TextSelection.collapsed(offset: 8));
      b.undo();
      expect(b.richValue, RichValue('[]'));
    },
  );

  test('copy with nothing selected does nothing', () async {
    final a = source();
    a.selection = const TextSelection.collapsed(offset: 3);
    expect(await a.copy(), isFalse);
    expect(clipboard.writes, 0);
  });

  test('cut removes the selection as one undo step', () async {
    final a = source();
    a.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    await a.cut();
    expect(clipboard.text, 'one ');
    expect(
      a.richValue,
      RichValue('two three', [
        bold(0, 3),
        Entity(TypeIds.link, 0, 9, {'href': 'https://x.dev'}),
      ]),
    );
    a.undo();
    expect(a.text, 'one two three');
  });

  test(
    'text from elsewhere is plain and takes the styles at the caret',
    () async {
      final a = source();
      a.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
      await a.copy();
      clipboard.text = 'other **text**\r\nline';

      final b = RichComposerController(value: RichValue('ab', [bold(0, 2)]));
      b.selection = const TextSelection.collapsed(offset: 1);
      await b.paste();
      expect(b.text, 'aother **text**\nlineb');
      expect(b.entities, [bold(0, 21)]);
    },
  );

  test('pasted Markdown can be parsed', () async {
    clipboard.text = 'a **b** [c](https://x.dev) @you';
    final c = RichComposerController(parseMarkdownOnPaste: true);
    await c.paste();
    expect(
      c.richValue,
      RichValue('a b c @you', [
        bold(2, 3),
        Entity(TypeIds.link, 4, 5, {'href': 'https://x.dev'}),
      ]),
    );
  });

  test('entities of types the target does not have are dropped', () async {
    final a = RichComposerController(
      features: [
        ...ComposerFeature.defaults,
        MentionFeature<String>(
          search: (q) => const [],
          toToken: (s) => TokenData(display: s),
        ),
      ],
      value: RichValue('hi @Ann', [
        bold(0, 2),
        Entity(TypeIds.mention, 3, 7, {'display': '@Ann'}),
      ]),
    );
    a.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
    await a.copy();

    final same = RichComposerController(features: a.features);
    await same.paste();
    expect(same.richValue, a.richValue);

    final plain = RichComposerController(
      features: const [BasicStylesFeature()],
    );
    await plain.paste();
    expect(plain.richValue, RichValue('hi @Ann', [bold(0, 2)]));
  });

  test('a pasted Markdown message becomes blocks and styles', () async {
    clipboard.text = '||hidden||\n`mono`\n\n> quoted\n\n```\ncode block\n```';
    final c = RichComposerController(
      parseMarkdownOnPaste: true,
      features: [
        ...ComposerFeature.defaults,
        const QuoteFeature(),
        const CodeBlockFeature(),
      ],
    );
    await c.paste();
    expect(
      c.richValue,
      RichValue('hidden\nmono\n\nquoted\n\ncode block', [
        Entity(TypeIds.spoiler, 0, 6),
        Entity(TypeIds.code, 7, 11),
        Entity(TypeIds.quote, 13, 19),
        Entity(TypeIds.codeBlock, 21, 31),
      ]),
    );

    // Without the option the same text arrives as typed.
    final plain = RichComposerController();
    await plain.paste();
    expect(plain.richValue, RichValue(clipboard.text!));
  });

  test('a paste into monospace is always plain', () async {
    final a = source();
    a.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    await a.copy();

    final b = RichComposerController(
      value: RichValue('code', [Entity(TypeIds.code, 0, 4)]),
    );
    b.selection = const TextSelection.collapsed(offset: 2);
    await b.paste();
    expect(b.richValue, RichValue('coonede', [Entity(TypeIds.code, 0, 7)]));
  });

  test('a paste handler can supply the content or decline', () async {
    clipboard.text = 'plain';
    final requests = <PasteRequest>[];
    RichValue? answer;
    final c = RichComposerController(
      pasteHandler: (request) {
        requests.add(request);
        return answer;
      },
    );

    await c.paste();
    expect(c.text, 'plain');
    expect(requests.single.text, 'plain');
    expect(requests.single.fragment, isNull);

    answer = const HtmlCodec.foreign().decode('<p>from <b>html</b></p>');
    await c.paste();
    expect(c.richValue, RichValue('plainfrom html', [bold(10, 14)]));

    answer = RichValue.empty;
    await c.paste();
    expect(c.text, 'plainfrom html', reason: 'an empty value cancels');
  });

  test('a copy handler can write the clipboard itself', () async {
    RichValue? seen;
    final a = RichComposerController(
      value: RichValue('ab', [bold(0, 1)]),
      copyHandler: (fragment) {
        seen = fragment;
        return true;
      },
    );
    a.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    await a.copy();
    expect(seen, RichValue('ab', [bold(0, 1)]));
    expect(clipboard.writes, 0);
  });

  test(
    'a paste that bypasses the controller still restores the entities',
    () async {
      final a = source();
      a.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
      await a.copy();

      // What the platform's own paste does: it inserts the plain text.
      final b = RichComposerController(text: '> ');
      b.value = const TextEditingValue(
        text: '> one two',
        selection: TextSelection.collapsed(offset: 9),
      );
      expect(
        b.richValue,
        RichValue('> one two', [
          bold(2, 9),
          Entity(TypeIds.link, 6, 9, {'href': 'https://x.dev'}),
        ]),
      );

      // Typing the same characters one by one is not a paste.
      final t = RichComposerController();
      for (var i = 1; i <= 7; i++) {
        t.value = TextEditingValue(
          text: 'one two'.substring(0, i),
          selection: TextSelection.collapsed(offset: i),
        );
      }
      expect(t.entities, isEmpty);
    },
  );

  group('in the field', () {
    Future<RichComposerController> pump(
      WidgetTester tester, {
      bool readOnly = false,
    }) async {
      final c = RichComposerController(
        value: RichValue('bold plain', [bold(0, 4)]),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RichComposer(
              controller: c,
              autofocus: true,
              readOnly: readOnly,
              clearOnSubmit: false,
            ),
          ),
        ),
      );
      await tester.pump();
      return c;
    }

    Future<void> chord(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('Mod+C and Mod+V keep the formatting', (tester) async {
      final c = await pump(tester);
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 6);
      await tester.pump();
      await chord(tester, LogicalKeyboardKey.keyC);
      expect(clipboard.text, 'bold p');

      c.selection = const TextSelection.collapsed(offset: 10);
      await tester.pump();
      await chord(tester, LogicalKeyboardKey.keyV);
      expect(
        c.richValue,
        RichValue('bold plainbold p', [bold(0, 4), bold(10, 14)]),
      );
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      expect(state.textEditingValue.text, 'bold plainbold p');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('Mod+X cuts', (tester) async {
      final c = await pump(tester);
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
      await tester.pump();
      await chord(tester, LogicalKeyboardKey.keyX);
      expect(clipboard.text, 'bold ');
      expect(c.richValue, RichValue('plain'));
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('a read-only field copies but does not cut or paste', (
      tester,
    ) async {
      final c = await pump(tester, readOnly: true);
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
      await tester.pump();
      await chord(tester, LogicalKeyboardKey.keyX);
      expect(clipboard.text, 'bold');
      expect(c.text, 'bold plain');
      await chord(tester, LogicalKeyboardKey.keyV);
      expect(c.text, 'bold plain');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('the context menu pastes through the controller', (
      tester,
    ) async {
      final c = await pump(tester);
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
      await c.copy();
      c.selection = const TextSelection.collapsed(offset: 10);
      await tester.pump();

      final state = tester.state<EditableTextState>(find.byType(EditableText));
      await state.clipboardStatus.update();
      state.showToolbar();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();
      expect(
        c.richValue,
        RichValue('bold plainbold', [bold(0, 4), bold(10, 14)]),
      );
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
