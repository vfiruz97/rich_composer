import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

Entity quote(int s, int e) => Entity(TypeIds.quote, s, e);
Entity block(int s, int e) => Entity(TypeIds.codeBlock, s, e);
Entity code(int s, int e) => Entity(TypeIds.code, s, e);

RichComposerController make(RichValue value, int caret) =>
    RichComposerController(
      value: value,
      features: [
        ...ComposerFeature.defaults,
        const QuoteFeature(),
        const CodeBlockFeature(),
      ],
    )..selection = TextSelection.collapsed(offset: caret);

final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);

void main() {
  group('exitForward', () {
    test('adds a plain line after a block that ends the text', () {
      final c = make(RichValue('a\ncode', [block(2, 6)]), 4);
      expect(c.canExitForward, isTrue);
      expect(c.exitForward(), isTrue);
      expect(c.richValue, RichValue('a\ncode\n', [block(2, 6)]));
      expect(c.selection, const TextSelection.collapsed(offset: 7));
      expect(c.stateOf(TypeIds.codeBlock), StyleState.off);
      // The new line is plain, so there is nothing more to leave.
      expect(c.canExitForward, isFalse);
      expect(c.exitForward(), isFalse);
      expect(c.text, 'a\ncode\n');
    });

    test('is one undo step', () {
      final c = make(RichValue('q', [quote(0, 1)]), 1)..exitForward();
      expect(c.text, 'q\n');
      c.undo();
      expect(c.richValue, RichValue('q', [quote(0, 1)]));
    });

    test('text typed on the new line stays outside the block', () {
      final c = make(RichValue('q', [quote(0, 1)]), 1)..exitForward();
      c.value = const TextEditingValue(
        text: 'q\nx',
        selection: TextSelection.collapsed(offset: 3),
      );
      expect(c.richValue, RichValue('q\nx', [quote(0, 1)]));
    });

    test('does nothing above the last line of the block', () {
      final c = make(RichValue('one\ntwo', [quote(0, 7)]), 2);
      expect(c.canExitForward, isFalse);
      expect(c.exitForward(), isFalse);
      expect(c.text, 'one\ntwo');
    });

    test('does nothing when text follows the block', () {
      final c = make(RichValue('q\nafter', [quote(0, 1)]), 1);
      expect(c.exitForward(), isFalse);
    });

    test('at the end of the text stops the styles there', () {
      final c = make(RichValue('a mono', [code(2, 6)]), 6);
      expect(c.stylesAt(), {TypeIds.code});
      expect(c.exitForward(), isTrue);
      expect(c.text, 'a mono', reason: 'the text does not change');
      expect(c.stylesAt(), isEmpty);
      c.value = const TextEditingValue(
        text: 'a monox',
        selection: TextSelection.collapsed(offset: 7),
      );
      expect(c.richValue, RichValue('a monox', [code(2, 6)]));
    });

    test('inside a style, before the end of the text, does nothing', () {
      final c = make(RichValue('mono b', [code(0, 4)]), 4);
      expect(c.exitForward(), isFalse);
      expect(c.stylesAt(), {TypeIds.code});
    });

    test('drops a block that waits on an empty last line', () {
      final c = make(RichValue('a\n'), 2)..toggle(TypeIds.quote);
      expect(c.pendingBlocks.keys, [TypeIds.quote]);
      expect(c.exitForward(), isTrue);
      expect(c.pendingBlocks, isEmpty);
      expect(c.text, 'a\n');
    });

    test('needs a caret and no active composition', () {
      final c = make(RichValue('q', [quote(0, 1)]), 1);
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 1);
      expect(c.exitForward(), isFalse);
      c.value = const TextEditingValue(
        text: 'q',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );
      expect(c.exitForward(), isFalse);
    });
  });

  group('exitBackward', () {
    test('adds a plain line before a block that starts the text', () {
      final c = make(
        RichValue('code\nb', [block(0, 4), Entity(TypeIds.bold, 5, 6)]),
        2,
      );
      expect(c.exitBackward(), isTrue);
      expect(
        c.richValue,
        RichValue('\ncode\nb', [block(1, 5), Entity(TypeIds.bold, 6, 7)]),
      );
      expect(c.selection, const TextSelection.collapsed(offset: 0));
      expect(c.stateOf(TypeIds.codeBlock), StyleState.off);
      expect(c.exitBackward(), isFalse);
    });

    test('does nothing below the first line or after other text', () {
      expect(
        make(RichValue('one\ntwo', [quote(0, 7)]), 5).exitBackward(),
        isFalse,
      );
      expect(make(RichValue('a\nq', [quote(2, 3)]), 2).exitBackward(), isFalse);
    });
  });

  group('pendingBlocks', () {
    test('holds a block toggled on an empty line until text arrives', () {
      final c = make(RichValue(''), 0);
      expect(c.pendingBlocks, isEmpty);
      c.toggle(TypeIds.codeBlock, data: {'language': 'dart'});
      expect(c.pendingBlocks, {
        TypeIds.codeBlock: {'language': 'dart'},
      });
      c.value = const TextEditingValue(
        text: 'x',
        selection: TextSelection.collapsed(offset: 1),
      );
      expect(c.entities, [
        Entity(TypeIds.codeBlock, 0, 1, {'language': 'dart'}),
      ]);
      expect(c.pendingBlocks, isEmpty);
    });

    test('is empty for a pending style', () {
      final c = make(RichValue(''), 0)..toggle(TypeIds.bold);
      expect(c.pendingBlocks, isEmpty);
    });

    test('a typed fence and a line break leave a block waiting', () {
      final c = make(RichValue(''), 0);
      for (final text in ['`', '``', '```', '```\n']) {
        c.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
      expect(c.text, isEmpty);
      expect(c.pendingBlocks.keys, [TypeIds.codeBlock]);
    });

    test('moving the caret away drops it', () {
      final c = make(RichValue('a\n'), 2)..toggle(TypeIds.quote);
      c.selection = const TextSelection.collapsed(offset: 0);
      expect(c.pendingBlocks, isEmpty);
    });
  });

  group('what waits for the next character', () {
    void set(RichComposerController c, String text) =>
        c.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );

    test('goes when a deletion empties the text', () {
      final c = make(RichValue(''), 0)..toggle(TypeIds.codeBlock);
      set(c, 'x');
      expect(c.entities, [block(0, 1)]);
      set(c, '');
      expect(c.pendingBlocks, isEmpty);
      set(c, 'y');
      expect(c.richValue, RichValue('y'), reason: 'plain again');
    });

    test('a style goes the same way', () {
      final c = make(RichValue(''), 0)..toggle(TypeIds.spoiler);
      set(c, 'x');
      expect(c.entities, [Entity(TypeIds.spoiler, 0, 1)]);
      set(c, '');
      expect(c.stylesAt(), isEmpty);
      set(c, 'y');
      expect(c.richValue, RichValue('y'));
    });

    test('stays while other text remains, so the block can be retyped', () {
      final c = make(RichValue('a\n'), 2)..toggle(TypeIds.quote);
      set(c, 'a\nx');
      expect(c.entities, [quote(2, 3)]);
      set(c, 'a\n');
      expect(c.pendingBlocks.keys, [TypeIds.quote]);
      // Deleting the line break joins the lines and drops the quote.
      set(c, 'a');
      expect(c.pendingBlocks, isEmpty);
      set(c, 'ab');
      expect(c.richValue, RichValue('ab'));
    });

    test('dropPending clears it at the start of the text', () {
      final c = make(RichValue(''), 0);
      expect(c.canDropPending, isFalse);
      expect(c.dropPending(), isFalse);
      c.toggle(TypeIds.codeBlock);
      expect(c.canDropPending, isTrue);
      expect(c.dropPending(), isTrue);
      expect(c.pendingBlocks, isEmpty);
      expect(c.stateOf(TypeIds.codeBlock), StyleState.off);
      expect(c.dropPending(), isFalse);
    });

    test('dropPending leaves a line with text alone', () {
      final c = make(RichValue('ab'), 0)..toggle(TypeIds.bold);
      expect(c.dropPending(), isFalse);
      expect(c.stylesAt(), {TypeIds.bold});
    });
  });

  group('arrow keys', () {
    Future<RichComposerController> pump(
      WidgetTester tester,
      RichValue value,
      int caret, {
      bool exitKeys = true,
      bool stock = false,
    }) async {
      final c = make(value, caret);
      addTearDown(c.dispose);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              child: stock
                  ? RichComposerShortcuts(
                      controller: c,
                      child: TextField(
                        controller: c,
                        focusNode: focus,
                        maxLines: null,
                      ),
                    )
                  : RichComposer(
                      controller: c,
                      focusNode: focus,
                      exitKeys: exitKeys,
                    ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      c.selection = TextSelection.collapsed(offset: caret);
      await tester.pump();
      return c;
    }

    testWidgets('down on the last line leaves a block', (tester) async {
      final c = await pump(tester, RichValue('ab\ncd', [quote(0, 5)]), 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(c.richValue, RichValue('ab\ncd\n', [quote(0, 5)]));
      expect(c.selection, const TextSelection.collapsed(offset: 6));
      // A second press has nothing to leave and adds nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(c.text, 'ab\ncd\n');
    }, variant: desktop);

    testWidgets('down above the last line only moves the caret', (
      tester,
    ) async {
      final c = await pump(tester, RichValue('ab\ncd', [quote(0, 5)]), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(c.text, 'ab\ncd');
      expect(c.selection.start, greaterThan(2));
    }, variant: desktop);

    testWidgets('down on a wrapped line moves within it first', (tester) async {
      // One long line, wrapped by the narrow field into several rows.
      final text = List.filled(12, 'word').join(' ');
      final c = await pump(tester, RichValue(text, [quote(0, text.length)]), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(c.text, text, reason: 'the caret was not on the last row');
      expect(c.selection.start, greaterThan(1));
      c.selection = TextSelection.collapsed(offset: text.length - 2);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(c.text, '$text\n');
    }, variant: desktop);

    testWidgets('right leaves only from the very end', (tester) async {
      final c = await pump(tester, RichValue('cd', [block(0, 2)]), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(c.text, 'cd');
      expect(c.selection.start, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(c.richValue, RichValue('cd\n', [block(0, 2)]));
      expect(c.selection.start, 3);
    }, variant: desktop);

    testWidgets('up and left leave a block that starts the text', (
      tester,
    ) async {
      var c = await pump(tester, RichValue('ab\ncd', [quote(0, 5)]), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(c.richValue, RichValue('\nab\ncd', [quote(1, 6)]));
      expect(c.selection.start, 0);

      c = await pump(tester, RichValue('ab', [quote(0, 2)]), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(c.text, 'ab');
      expect(c.selection.start, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(c.richValue, RichValue('\nab', [quote(1, 3)]));
    }, variant: desktop);

    testWidgets('right at the end of the text stops monospace', (tester) async {
      final c = await pump(tester, RichValue('mono', [code(0, 4)]), 4);
      expect(c.stateOf(TypeIds.code), StyleState.on);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(c.text, 'mono');
      expect(c.stateOf(TypeIds.code), StyleState.off);
    }, variant: desktop);

    testWidgets('Shift with an arrow still extends the selection', (
      tester,
    ) async {
      final c = await pump(tester, RichValue('ab', [quote(0, 2)]), 1);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pump();
      expect(c.text, 'ab');
      expect(c.selection, const TextSelection(baseOffset: 1, extentOffset: 2));
    }, variant: desktop);

    testWidgets('Backspace in an empty field drops a waiting block', (
      tester,
    ) async {
      final c = await pump(tester, RichValue(''), 0);
      c.toggle(TypeIds.codeBlock);
      await tester.pump();
      expect(c.pendingBlocks.keys, [TypeIds.codeBlock]);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(c.pendingBlocks, isEmpty);
      expect(c.text, isEmpty);
    }, variant: desktop);

    testWidgets('Backspace still deletes where there is text', (tester) async {
      final c = await pump(tester, RichValue('ab'), 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(c.text, 'a');
    }, variant: desktop);

    testWidgets('can be switched off', (tester) async {
      final c = await pump(
        tester,
        RichValue('ab', [quote(0, 2)]),
        2,
        exitKeys: false,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(c.text, 'ab');
    }, variant: desktop);

    testWidgets('work around a stock text field too', (tester) async {
      final c = await pump(
        tester,
        RichValue('ab', [quote(0, 2)]),
        2,
        stock: true,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(c.richValue, RichValue('ab\n', [quote(0, 2)]));
    }, variant: desktop);
  });
}
