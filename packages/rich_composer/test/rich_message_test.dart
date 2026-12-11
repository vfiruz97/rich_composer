import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

final registry = ComposerRegistry([
  ...ComposerFeature.defaults,
  const QuoteFeature(),
  const CodeBlockFeature(),
]);

void main() {
  Future<void> pump(
    WidgetTester tester,
    RichValue value, {
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 12),
    ThemeData? theme,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: RichMessage(value: value, stylers: registry, padding: padding),
        ),
      ),
    ),
  );

  RenderParagraph paragraph(WidgetTester tester) => tester.renderObject(
    find.descendant(
      of: find.byType(RichMessage),
      matching: find.byType(RichText),
    ),
  );

  /// The span the widget built, below the one `Text` wraps it in.
  TextSpan built(WidgetTester tester) =>
      (paragraph(tester).text as TextSpan).children!.single as TextSpan;

  RenderObject layer(WidgetTester tester) => tester.renderObject(
    find
        .descendant(
          of: find.byType(RichMessage),
          matching: find.byType(CustomPaint),
        )
        .first,
  );

  List<Object> shapes(WidgetTester tester) {
    final found = <Object>[];
    expect(
      layer(tester),
      paints..everything((method, arguments) {
        if (method == #drawRRect || method == #drawRect) {
          found.add(arguments[0] as Object);
        }
        return true;
      }),
    );
    return found;
  }

  testWidgets('shows the text with its styles', (tester) async {
    await pump(tester, RichValue('plain bold', [Entity(TypeIds.bold, 6, 10)]));
    final root = built(tester);
    expect(root.toPlainText(), 'plain bold');
    final spans = root.children!.cast<TextSpan>();
    expect(spans.map((s) => s.text), ['plain ', 'bold']);
    expect(spans[1].style?.fontWeight, FontWeight.bold);
    expect(layer(tester), isNot(paints..rrect()));
  });

  testWidgets('a code block gets a panel across the message', (tester) async {
    final theme = ThemeData.light();
    await pump(
      tester,
      RichValue('this code\nprint(1)\nshows', [
        Entity(TypeIds.codeBlock, 10, 18),
      ]),
      theme: theme,
    );
    final text = paragraph(tester);
    final size = tester.getSize(find.byType(RichMessage));
    expect(size.width, text.size.width + 24);
    final line = text.getBoxesForSelection(
      const TextSelection(baseOffset: 10, extentOffset: 18),
    );
    final panel = shapes(tester).single as RRect;
    // The text starts 12 px in; the panel reaches 8 px into that padding on
    // both sides and covers the second line only.
    expect(panel.left, 4);
    expect(panel.right, size.width - 4);
    expect(panel.top, line.first.top);
    expect(panel.bottom, line.last.bottom);
    expect(panel.tlRadiusX, 6);
    expect(
      layer(tester),
      paints
        ..rrect(color: RichComposerTheme.fallback(theme).codeBackgroundColor),
    );
    final spans = built(tester).children!.cast<TextSpan>();
    expect(spans[1].text, 'print(1)');
    expect(spans[1].style?.fontFamily, 'monospace');
  });

  testWidgets('a quote gets its bar and a panel as wide as its text', (
    tester,
  ) async {
    final theme = ThemeData.light();
    await pump(
      tester,
      RichValue('q\na much longer line', [Entity(TypeIds.quote, 0, 1)]),
      theme: theme,
    );
    final text = paragraph(tester);
    final quoted = text
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        )
        .single;
    final painted = shapes(tester);
    final panel = painted[0] as RRect;
    final bar = painted[1] as Rect;
    expect(panel.left, 4);
    expect(panel.right, 12 + quoted.right + 8);
    expect(panel.right, lessThan(text.size.width / 2));
    expect(bar, Rect.fromLTRB(4, panel.top, 7, panel.bottom));
    expect(layer(tester), paints..rect(color: theme.colorScheme.primary));
  });

  testWidgets('monospace gets its rounded background and its room', (
    tester,
  ) async {
    await pump(tester, RichValue('a-code-b', [Entity(TypeIds.code, 2, 6)]));
    final text = paragraph(tester);
    final code = text.getBoxesForSelection(
      const TextSelection(baseOffset: 2, extentOffset: 6),
    );
    final after = text
        .getBoxesForSelection(
          const TextSelection(baseOffset: 6, extentOffset: 7),
        )
        .single;
    final shape = shapes(tester).single as RRect;
    expect(shape.tlRadiusX, 4);
    expect(shape.left, 12 + code.first.left - 3);
    expect(shape.right, 12 + after.left);
    final spans = built(tester).children!.cast<TextSpan>();
    expect(spans.every((s) => s.style?.backgroundColor == null), isTrue);
  });

  testWidgets('an empty last line of a block is inside its panel', (
    tester,
  ) async {
    await pump(tester, RichValue('x', [Entity(TypeIds.codeBlock, 0, 1)]));
    final oneLine = (shapes(tester).single as RRect).height;
    await pump(tester, RichValue('x\n', [Entity(TypeIds.codeBlock, 0, 2)]));
    final size = tester.getSize(find.byType(RichMessage));
    final panel = shapes(tester).single as RRect;
    // Down to the end of the second line, which is the end of the text.
    expect(panel.height, greaterThan(1.5 * oneLine));
    expect(panel.bottom, closeTo(size.height, 0.5));
  });

  testWidgets('follows the theme overrides for a type', (tester) async {
    final base = ThemeData.light();
    await pump(
      tester,
      RichValue('x', [Entity(TypeIds.codeBlock, 0, 1)]),
      theme: base.copyWith(
        extensions: [
          RichComposerTheme.fallback(base).copyWith(
            typeStyles: {TypeIds.codeBlock: const TextStyle(fontSize: 11)},
            typeDecorations: {
              TypeIds.codeBlock: const EntityDecoration.block(
                color: Color(0x330000FF),
                radius: 1,
              ),
            },
          ),
        ],
      ),
    );
    expect(layer(tester), paints..rrect(color: const Color(0x330000FF)));
    final span = built(tester).children!.cast<TextSpan>().single;
    expect(span.style?.fontSize, 11);
  });

  testWidgets('without padding the panel stays inside the widget', (
    tester,
  ) async {
    await pump(
      tester,
      RichValue('x', [Entity(TypeIds.codeBlock, 0, 1)]),
      padding: EdgeInsets.zero,
    );
    final size = tester.getSize(find.byType(RichMessage));
    final panel = shapes(tester).single as RRect;
    expect(panel.left, 0);
    expect(panel.right, size.width);
  });

  testWidgets('repaints when the value changes', (tester) async {
    await pump(tester, RichValue('x', [Entity(TypeIds.codeBlock, 0, 1)]));
    expect(layer(tester), paints..rrect());
    await pump(tester, RichValue('x'));
    expect(layer(tester), isNot(paints..rrect()));
  });
}
