import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

extension on RichComposerController {
  void type(String s) {
    for (final ch in s.split('')) {
      final at = selection.isValid ? selection.start : text.length;
      value = TextEditingValue(
        text: text.replaceRange(at, selection.isValid ? selection.end : at, ch),
        selection: TextSelection.collapsed(offset: at + 1),
      );
    }
  }

  void caret(int offset) => selection = TextSelection.collapsed(offset: offset);
}

Entity quote(int s, int e) => Entity(TypeIds.quote, s, e);

RichComposerController make({RichValue? value, String? text}) =>
    RichComposerController(
      value: value,
      text: text,
      features: [
        ...ComposerFeature.defaults,
        const QuoteFeature(),
        const CodeBlockFeature(),
        MentionFeature<String>(
          search: (q) => const ['Ann'],
          toToken: (s) => TokenData(display: '@$s'),
        ),
      ],
    );

void main() {
  group('toggle', () {
    test('wraps the line with the caret, and unwraps it', () {
      final c = make(text: 'one\ntwo\nthree')..caret(5);
      expect(c.stateOf(TypeIds.quote), StyleState.off);
      c.toggle(TypeIds.quote);
      expect(c.entities, [quote(4, 7)]);
      expect(c.stateOf(TypeIds.quote), StyleState.on);
      expect(c.selection, const TextSelection.collapsed(offset: 5));
      c.toggle(TypeIds.quote);
      expect(c.entities, isEmpty);
    });

    test('a selection wraps every line it touches', () {
      final c = make(text: 'one\ntwo\nthree');
      c.selection = const TextSelection(baseOffset: 2, extentOffset: 5);
      c.toggle(TypeIds.quote);
      expect(c.entities, [quote(0, 7)]);
      c.selection = const TextSelection(baseOffset: 5, extentOffset: 6);
      c.toggle(TypeIds.quote);
      expect(c.entities, [quote(0, 3)], reason: 'one line taken out');
    });

    test('on an empty line the block starts with the next character', () {
      final c = make(text: 'one\n')..caret(4);
      c.toggle(TypeIds.quote);
      expect(c.entities, isEmpty);
      expect(c.stateOf(TypeIds.quote), StyleState.on);
      c.type('hi');
      expect(c.richValue, RichValue('one\nhi', [quote(4, 6)]));
    });
  });

  group('line breaks', () {
    test('continue the block; one on its empty last line ends it', () {
      final c = make(value: RichValue('q', [quote(0, 1)]))..caret(1);
      c.type('\n');
      c.type('r');
      expect(c.richValue, RichValue('q\nr', [quote(0, 3)]));
      c.type('\n');
      expect(c.richValue, RichValue('q\nr\n', [quote(0, 4)]));
      c.type('\n');
      expect(
        c.richValue,
        RichValue('q\nr\n', [quote(0, 3)]),
        reason: 'no new line; the empty one left the quote',
      );
      expect(c.selection, const TextSelection.collapsed(offset: 4));
      expect(c.stateOf(TypeIds.quote), StyleState.off);
      c.type('out');
      expect(c.richValue, RichValue('q\nr\nout', [quote(0, 3)]));
    });
  });

  group('typing rules', () {
    test('> starts a quote', () {
      final c = make();
      c.type('> hi');
      expect(c.richValue, RichValue('hi', [quote(0, 2)]));
      c.undo();
      c.undo();
      expect(c.richValue, RichValue('> '));
    });

    test('> before existing text wraps the line', () {
      final c = make(text: 'hello')..caret(0);
      c.type('> ');
      expect(c.richValue, RichValue('hello', [quote(0, 5)]));
      expect(c.selection, const TextSelection.collapsed(offset: 0));
    });

    test('Markdown still works inside a quote', () {
      final c = make();
      c.type('> a **b**');
      expect(
        c.richValue,
        RichValue('a b', [quote(0, 3), Entity(TypeIds.bold, 2, 3)]),
      );
    });

    test('a fence starts a code block with its language', () {
      final c = make();
      c.type('```dart x = 1;');
      expect(
        c.richValue,
        RichValue('x = 1;', [
          Entity(TypeIds.codeBlock, 0, 6, {'language': 'dart'}),
        ]),
      );
      c.type('\ny');
      expect(c.entities.single.end, 8);
    });

    test('a fence and a line break start a code block', () {
      final c = make();
      c.type('```\n');
      expect(c.richValue, RichValue(''));
      expect(c.stateOf(TypeIds.codeBlock), StyleState.on);
      c.type('x');
      expect(c.richValue, RichValue('x', [Entity(TypeIds.codeBlock, 0, 1)]));
      c.undo();
      c.undo();
      expect(c.richValue, RichValue('```\n'));

      final d = make();
      d.type('a\n```dart\nx');
      expect(
        d.richValue,
        RichValue('a\nx', [
          Entity(TypeIds.codeBlock, 2, 3, {'language': 'dart'}),
        ]),
      );
    });

    test('a line break after a fence with text behind it stays literal', () {
      final c = make(text: '```tail')..caret(3);
      c.type('\n');
      expect(c.richValue, RichValue('```\ntail'));
    });

    test('a closing fence ends the code block', () {
      final c = make();
      c.type('```\nx\n```');
      expect(c.richValue, RichValue('x\n', [Entity(TypeIds.codeBlock, 0, 1)]));
      expect(c.selection, const TextSelection.collapsed(offset: 2));
      expect(c.stateOf(TypeIds.codeBlock), StyleState.off);
      c.type('out');
      expect(
        c.richValue,
        RichValue('x\nout', [Entity(TypeIds.codeBlock, 0, 1)]),
      );
    });

    test('one undo brings the closing fence back', () {
      final c = make(value: RichValue('x', [Entity(TypeIds.codeBlock, 0, 1)]))
        ..caret(1);
      c.type('\n```');
      expect(c.richValue, RichValue('x\n', [Entity(TypeIds.codeBlock, 0, 1)]));
      c.undo();
      expect(c.text, 'x\n```');
      expect(c.entities, [Entity(TypeIds.codeBlock, 0, 5)]);
    });

    test('a closing fence above more lines of the block stays literal', () {
      final c = make(
        value: RichValue('x\n\ny', [Entity(TypeIds.codeBlock, 0, 4)]),
      )..caret(2);
      c.type('```');
      expect(
        c.richValue,
        RichValue('x\n```\ny', [Entity(TypeIds.codeBlock, 0, 7)]),
      );
    });

    test('a fence that is the whole code block removes the block', () {
      final c = make();
      c.type('```\n```');
      expect(c.richValue, RichValue(''));
      expect(c.stateOf(TypeIds.codeBlock), StyleState.off);
    });

    test('the fence rules are switched off together', () {
      final c = make()..disabledInputRules = {InputRuleIds.codeFence};
      c.type('```\nx\n```');
      expect(c.richValue, RichValue('```\nx\n```'));
    });

    test('a fence inside a quote stays literal', () {
      final c = make();
      c.type('> a\n``` ');
      expect(c.richValue, RichValue('a\n``` ', [quote(0, 6)]));
    });

    test('rules can be removed', () {
      final c = RichComposerController(
        features: const [QuoteFeature(markdown: false)],
      );
      c.type('> a');
      expect(c.richValue, RichValue('> a'));
    });
  });

  group('code block', () {
    RichComposerController block() =>
        make(value: RichValue('x = 1;', [Entity(TypeIds.codeBlock, 0, 6)]))
          ..caret(6);

    test('holds plain text only', () {
      final c = block();
      c.type(' **a** @');
      expect(c.entities, [Entity(TypeIds.codeBlock, 0, 14)]);
      expect(c.activeTrigger.value, isNull);
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
      expect(c.stateOf(TypeIds.bold), StyleState.disabled);
      expect(c.stateOf(TypeIds.link), StyleState.disabled);
    });

    test('wrapping styled text removes the styles', () {
      final c = make(value: RichValue('ab', [Entity(TypeIds.bold, 0, 1)]))
        ..caret(1);
      c.toggle(TypeIds.codeBlock, data: {'language': 'js'});
      expect(c.entities, [
        Entity(TypeIds.codeBlock, 0, 2, {'language': 'js'}),
      ]);
    });

    test('the language can be changed', () {
      final c = block();
      expect(c.setCodeLanguage('dart'), isTrue);
      expect(c.codeBlockAt()!.data, {'language': 'dart'});
      c.setCodeLanguage(null);
      expect(c.codeBlockAt()!.data, isEmpty);
      c.richValue = RichValue('x');
      expect(c.setCodeLanguage('dart'), isFalse);
    });
  });

  test('links are off inside a quote', () {
    final c = make(value: RichValue('quoted', [quote(0, 6)]));
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    expect(c.stateOf(TypeIds.link), StyleState.disabled);
    expect(c.stateOf(TypeIds.bold), StyleState.off);
  });

  test('blocks survive every codec', () {
    final c = make(
      value: RichValue('a\nq1\nq2\nx = 1;', [
        quote(2, 7),
        Entity(TypeIds.bold, 2, 4),
        Entity(TypeIds.codeBlock, 8, 14, {'language': 'dart'}),
      ]),
    );
    expect(
      c.encode(const MarkdownCodec()),
      'a\n> **q1**\n> q2\n```dart\nx = 1;\n```',
    );
    for (final RichCodec<Object?> codec in const [
      EntitiesJsonCodec(),
      HtmlCodec(),
      MarkdownCodec(),
    ]) {
      final other = make()..decode(codec, c.encode(codec));
      expect(other.richValue, c.richValue, reason: codec.id);
    }
  });

  group('decorations', () {
    Future<RichComposerController> pump(
      WidgetTester tester,
      RichValue value, {
      bool composer = true,
      ThemeData? theme,
      InputDecoration? decoration,
    }) async {
      final c = make(value: value);
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(40),
              child: composer
                  ? RichComposer(controller: c, decoration: decoration)
                  : TextField(controller: c, maxLines: null),
            ),
          ),
        ),
      );
      await tester.pump();
      return c;
    }

    /// The text area in the coordinates the layer paints in.
    Rect fieldRect(WidgetTester tester) => tester
        .getRect(find.byType(EditableText))
        .shift(-tester.getTopLeft(find.byType(RichDecorations)));

    RenderObject layer(WidgetTester tester) => tester.renderObject(
      find
          .descendant(
            of: find.byType(RichDecorations),
            matching: find.byType(CustomPaint),
          )
          .first,
    );

    List<TextSpan> spans(WidgetTester tester) {
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      return (state.renderEditable.text! as TextSpan).children!.cast();
    }

    testWidgets('monospace gets a rounded background behind its text', (
      tester,
    ) async {
      await pump(tester, RichValue('a code b', [Entity(TypeIds.code, 2, 6)]));
      final field = fieldRect(tester);
      expect(spans(tester)[1].style?.backgroundColor, isNull);
      expect(
        layer(tester),
        paints
          ..clipRect()
          ..something((method, arguments) {
            if (method != #drawRRect) return false;
            final shape = arguments[0] as RRect;
            return shape.tlRadiusX == 4 &&
                shape.left > field.left &&
                shape.right < field.left + 120 &&
                shape.top >= field.top - 1 &&
                shape.bottom <= field.bottom + 1;
          }),
      );
    });

    testWidgets('a quote gets a panel as wide as its text and a bar', (
      tester,
    ) async {
      final theme = ThemeData.light();
      await pump(
        tester,
        RichValue('a\nquoted\nb', [quote(2, 8)]),
        theme: theme,
      );
      final field = fieldRect(tester);
      final lineHeight = field.height / 3;
      RRect? panel;
      Rect? bar;
      expect(
        layer(tester),
        paints
          ..rrect()
          ..rect(color: theme.colorScheme.primary),
      );
      expect(
        layer(tester),
        paints..everything((method, arguments) {
          if (method == #drawRRect) panel = arguments[0] as RRect;
          if (method == #drawRect) bar = arguments[0] as Rect;
          return true;
        }),
      );
      // From the field's edge to the end of the text, on the second line
      // only.
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      final textRight = state.renderEditable
          .getBoxesForSelection(
            const TextSelection(baseOffset: 2, extentOffset: 8),
          )
          .last
          .right;
      expect(textRight, lessThan(field.width / 2));
      expect(panel!.left, field.left - 8);
      expect(panel!.right, field.left + textRight + 8);
      expect(panel!.top, greaterThanOrEqualTo(field.top + lineHeight));
      expect(panel!.bottom, lessThanOrEqualTo(field.top + 2 * lineHeight + 2));
      expect(panel!.tlRadiusX, 6);
      expect(
        bar,
        Rect.fromLTRB(panel!.left, panel!.top, panel!.left + 3, panel!.bottom),
      );
    });

    testWidgets('a quote panel is as wide as its longest line', (tester) async {
      await pump(tester, RichValue('ab\nlonger\nc', [quote(0, 11)]));
      final field = fieldRect(tester);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      final longest = state.renderEditable
          .getBoxesForSelection(
            const TextSelection(baseOffset: 3, extentOffset: 9),
          )
          .last
          .right;
      RRect? panel;
      expect(
        layer(tester),
        paints..everything((method, arguments) {
          if (method == #drawRRect) panel = arguments[0] as RRect;
          return true;
        }),
      );
      expect(panel!.right, field.left + longest + 8);
      final lines = state.renderEditable.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 11),
      );
      expect(panel!.top, field.top + lines.first.top);
      expect(panel!.bottom, field.top + lines.last.bottom);
      expect(panel!.height, greaterThan(2.5 * lines.first.toRect().height));
    });

    testWidgets('a code block gets a panel across the field', (tester) async {
      await pump(tester, RichValue('x', [Entity(TypeIds.codeBlock, 0, 1)]));
      final field = fieldRect(tester);
      RRect? panel;
      expect(
        layer(tester),
        paints..everything((method, arguments) {
          if (method == #drawRRect) panel = arguments[0] as RRect;
          return true;
        }),
      );
      expect(panel!.left, field.left - 8);
      expect(panel!.right, field.right + 8);
    });

    testWidgets('tokens get a pill when the theme has a colour for it', (
      tester,
    ) async {
      final base = ThemeData.light();
      final value = RichValue('@Ann', [
        Entity(TypeIds.mention, 0, 4, {'display': '@Ann'}),
      ]);
      await pump(tester, value, theme: base);
      expect(layer(tester), isNot(paints..rrect()));

      await pump(
        tester,
        value,
        theme: base.copyWith(
          extensions: [
            RichComposerTheme.fallback(base)
                .copyWith(tokenBackgroundColor: const Color(0x2200AA00)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(layer(tester), paints..rrect(color: const Color(0x2200AA00)));
    });

    testWidgets('nothing is painted for plain text', (tester) async {
      await pump(tester, RichValue('plain'));
      expect(layer(tester), isNot(paints..rrect()));
    });

    testWidgets('a stock text field falls back to a text background', (
      tester,
    ) async {
      await pump(
        tester,
        RichValue('a code b', [Entity(TypeIds.code, 2, 6)]),
        composer: false,
      );
      expect(spans(tester)[1].style?.backgroundColor, isNotNull);
    });

    testWidgets('typing a quote in the field paints it', (tester) async {
      final c = await pump(tester, RichValue(''));
      await tester.showKeyboard(find.byType(TextField));
      tester.testTextInput.enterText('>');
      tester.testTextInput.enterText('> ');
      await tester.pump();
      expect(c.text, isEmpty);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'h',
          selection: TextSelection.collapsed(offset: 1),
        ),
      );
      await tester.pump();
      expect(c.richValue, RichValue('h', [quote(0, 1)]));
      expect(
        layer(tester),
        paints
          ..rrect()
          ..rect(),
      );
    });

    testWidgets('monospace has room of its own beside the text', (
      tester,
    ) async {
      await pump(tester, RichValue('ab-code-cd', [Entity(TypeIds.code, 3, 7)]));
      final field = fieldRect(tester);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      List<TextBox> boxes(int from, int to) =>
          state.renderEditable.getBoxesForSelection(
            TextSelection(baseOffset: from, extentOffset: to),
          );
      // The characters at the two edges are widened; no character is added.
      expect(state.renderEditable.text!.toPlainText(), 'ab-code-cd');
      final painted = spans(tester);
      expect(painted.map((s) => s.text), ['ab', '-', 'cod', 'e', '-cd']);
      // On top of whatever letter spacing the field's own style has.
      final base = state.renderEditable.text!.style?.letterSpacing ?? 0;
      expect(painted[1].style?.letterSpacing, base + 3);
      expect(painted[3].style?.letterSpacing, base + 3);
      expect(painted[2].style?.letterSpacing ?? base, base);

      final before = boxes(2, 3).single;
      final code = boxes(3, 7);
      final after = boxes(7, 8).single;
      final glyph = boxes(0, 1).single.toRect().width;
      expect(before.toRect().width, glyph + 3);
      expect(code.last.right - code.first.left, 4 * glyph + 3);

      RRect? shape;
      expect(
        layer(tester),
        paints..everything((method, arguments) {
          if (method == #drawRRect) shape = arguments[0] as RRect;
          return true;
        }),
      );
      // The shape starts where the character before ends and ends where
      // the character after starts, with 3 px clear of its own text.
      expect(shape!.left, field.left + code.first.left - 3);
      expect(shape!.left, field.left + before.left + glyph);
      expect(shape!.right, field.left + after.left);
      expect(shape!.right, field.left + code.first.left + 4 * glyph + 3);
    });

    testWidgets('a theme can restyle a block: its text and its panel', (
      tester,
    ) async {
      final base = ThemeData.light();
      const decoration = EntityDecoration.block(
        color: Color(0x2200AA00),
        barColor: Color(0xFF00AA00),
        barWidth: 5,
        radius: 2,
      );
      await pump(
        tester,
        RichValue('a\nquoted\nb', [quote(2, 8)]),
        theme: base.copyWith(
          extensions: [
            RichComposerTheme.fallback(base).copyWith(
              typeStyles: {
                TypeIds.quote: const TextStyle(
                  fontStyle: FontStyle.italic,
                  color: Color(0xFF555555),
                ),
              },
              typeDecorations: {TypeIds.quote: decoration},
            ),
          ],
        ),
      );
      final quoted = spans(tester)[1];
      expect(quoted.text, 'quoted');
      expect(quoted.style?.fontStyle, FontStyle.italic);
      expect(quoted.style?.color, const Color(0xFF555555));

      RRect? panel;
      Rect? bar;
      expect(
        layer(tester),
        paints..everything((method, arguments) {
          if (method == #drawRRect) panel = arguments[0] as RRect;
          if (method == #drawRect) bar = arguments[0] as Rect;
          return true;
        }),
      );
      expect(layer(tester), paints..rrect(color: const Color(0x2200AA00)));
      expect(panel!.tlRadiusX, 2);
      expect(bar!.width, 5);
      // Not hugging its text: the override replaces the whole decoration.
      expect(panel!.right, fieldRect(tester).right + 8);
    });

    group('an opaque panel', () {
      final base = ThemeData.light();
      final theme = base.copyWith(
        extensions: [
          RichComposerTheme.fallback(base).copyWith(
            typeDecorations: {
              TypeIds.quote: const EntityDecoration.block(
                color: Color(0xFFEDEBF3),
              ),
            },
          ),
        ],
      );
      final value = RichValue('a\nquoted\nb', [quote(2, 8)]);

      testWidgets('is drawn behind the text of a field with no fill', (
        tester,
      ) async {
        await pump(tester, value, theme: theme);
        final paint = layer(tester) as RenderCustomPaint;
        expect(paint.painter, isNotNull);
        expect(paint.foregroundPainter, isNull);
        // The panel first, then the text over it.
        expect(
          paint,
          paints
            ..rrect(color: const Color(0xFFEDEBF3))
            ..paragraph(),
        );
      });

      testWidgets('is drawn over a filled field, which would cover it', (
        tester,
      ) async {
        await pump(
          tester,
          value,
          theme: theme,
          decoration: const InputDecoration(filled: true),
        );
        final paint = layer(tester) as RenderCustomPaint;
        expect(paint.painter, isNull);
        expect(paint.foregroundPainter, isNotNull);
        expect(
          paint,
          paints
            ..paragraph()
            ..rrect(color: const Color(0xFFEDEBF3)),
        );
      });
    });

    testWidgets('a new empty line of a code block is inside its panel', (
      tester,
    ) async {
      final c = await pump(
        tester,
        RichValue('code', [Entity(TypeIds.codeBlock, 0, 4)]),
      );
      RRect panel() {
        RRect? found;
        expect(
          layer(tester),
          paints..everything((method, arguments) {
            if (method == #drawRRect) found = arguments[0] as RRect;
            return true;
          }),
        );
        return found!;
      }

      final oneLine = panel().height;
      c.value = const TextEditingValue(
        text: 'code\n',
        selection: TextSelection.collapsed(offset: 5),
      );
      await tester.pump();
      expect(c.entities, [Entity(TypeIds.codeBlock, 0, 5)]);
      final field = fieldRect(tester);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      final caret = state.renderEditable.getLocalRectForCaret(
        const TextPosition(offset: 5),
      );
      // One more line, down past the caret and still inside the field. An
      // empty line takes its height from the field's own font, so it need
      // not be exactly as tall as a line of code.
      expect(
        panel().height,
        oneLine + state.renderEditable.preferredLineHeight,
      );
      expect(panel().bottom, greaterThan(field.top + caret.center.dy));
      expect(panel().bottom, lessThanOrEqualTo(field.bottom + 0.5));
    });

    testWidgets('the hint is hidden while a block waits in the empty field', (
      tester,
    ) async {
      final c = await pump(
        tester,
        RichValue(''),
        decoration: const InputDecoration(hintText: 'Message'),
      );
      Color? hintColor() =>
          tester.widget<Text>(find.text('Message')).style?.color;
      c.selection = const TextSelection.collapsed(offset: 0);
      await tester.pump();
      expect(hintColor()?.a, isNot(0));

      c.toggle(TypeIds.quote);
      await tester.pump();
      expect(c.pendingBlocks.keys, [TypeIds.quote]);
      expect(hintColor()?.a, 0);
      // Same height: hidden, not removed.
      expect(find.text('Message'), findsOneWidget);

      c.toggle(TypeIds.quote);
      await tester.pump();
      expect(c.pendingBlocks, isEmpty);
      expect(hintColor()?.a, isNot(0));
    });

    testWidgets('a block toggled on an empty line shows its panel at once', (
      tester,
    ) async {
      final c = await pump(tester, RichValue('a\n'));
      c.selection = const TextSelection.collapsed(offset: 2);
      await tester.pump();
      expect(layer(tester), isNot(paints..rrect()));

      c.toggle(TypeIds.codeBlock);
      await tester.pump();
      expect(c.entities, isEmpty);
      final field = fieldRect(tester);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      final caret = state.renderEditable.getLocalRectForCaret(
        const TextPosition(offset: 2),
      );
      RRect? panel;
      expect(
        layer(tester),
        paints..everything((method, arguments) {
          if (method == #drawRRect) panel = arguments[0] as RRect;
          return true;
        }),
      );
      expect(panel, isNotNull);
      expect(panel!.left, field.left - 8);
      expect(panel!.right, field.right + 8);
      // On the caret's line, the second one, and one line tall.
      expect(panel!.top, lessThanOrEqualTo(field.top + caret.top));
      expect(panel!.bottom, greaterThanOrEqualTo(field.top + caret.bottom));
      expect(panel!.top, greaterThan(field.top + field.height / 2 - 2));
      expect(panel!.height, state.renderEditable.preferredLineHeight);

      // Moving away drops the waiting block and its panel.
      c.selection = const TextSelection.collapsed(offset: 0);
      await tester.pump();
      expect(layer(tester), isNot(paints..rrect()));
    });

    testWidgets('a quote waiting on an empty line shows its bar', (
      tester,
    ) async {
      final c = await pump(tester, RichValue(''));
      c.selection = const TextSelection.collapsed(offset: 0);
      c.toggle(TypeIds.quote);
      await tester.pump();
      expect(
        layer(tester),
        paints
          ..rrect()
          ..rect(),
      );
    });

    testWidgets('a typed fence and a line break show the code panel', (
      tester,
    ) async {
      final c = await pump(tester, RichValue(''));
      await tester.showKeyboard(find.byType(TextField));
      for (final text in ['`', '``', '```', '```\n']) {
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        );
      }
      await tester.pump();
      expect(c.text, isEmpty);
      final field = fieldRect(tester);
      expect(
        layer(tester),
        paints..something((method, arguments) {
          if (method != #drawRRect) return false;
          final shape = arguments[0] as RRect;
          return shape.left == field.left - 8 && shape.right == field.right + 8;
        }),
      );
    });
  });
}
