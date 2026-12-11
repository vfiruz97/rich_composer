import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

Entity bold(int s, int e) => Entity(TypeIds.bold, s, e);

Widget app(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme,
  home: Scaffold(body: Center(child: child)),
);

/// The styled span the field is actually painting.
List<TextSpan> paintedSpans(WidgetTester tester) {
  final state = tester.state<EditableTextState>(find.byType(EditableText));
  final root = state.renderEditable.text! as TextSpan;
  if (root.children == null) return [root];
  return root.children!.cast<TextSpan>();
}

void main() {
  group('span building', () {
    testWidgets('a stock TextField paints the entities', (tester) async {
      final c = RichComposerController(
        value: RichValue('plain bold both', [
          bold(6, 15),
          Entity(TypeIds.italic, 11, 15),
        ]),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(app(TextField(controller: c)));

      final spans = paintedSpans(tester);
      expect(spans.map((s) => s.text), ['plain ', 'bold ', 'both']);
      expect(spans[0].style?.fontWeight, isNot(FontWeight.bold));
      expect(spans[1].style?.fontWeight, FontWeight.bold);
      expect(spans[2].style?.fontWeight, FontWeight.bold);
      expect(spans[2].style?.fontStyle, FontStyle.italic);
      final state = tester.state<EditableTextState>(find.byType(EditableText));
      expect(state.renderEditable.text!.toPlainText(), c.text);
    });

    testWidgets('monospace combines with bold and italic', (tester) async {
      final c = RichComposerController(
        value: RichValue('a mono b', [
          Entity(TypeIds.code, 2, 6),
          bold(2, 4),
          Entity(TypeIds.italic, 4, 6),
        ]),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(app(TextField(controller: c)));
      final spans = paintedSpans(tester);
      expect(spans.map((s) => s.text), ['a ', 'mo', 'no', ' b']);
      expect(spans[1].style?.fontFamily, 'monospace');
      expect(spans[1].style?.fontWeight, FontWeight.bold);
      expect(spans[2].style?.fontFamily, 'monospace');
      expect(spans[2].style?.fontStyle, FontStyle.italic);
      expect(spans[2].style?.fontWeight, isNot(FontWeight.bold));
    });

    testWidgets('underline and strikethrough combine', (tester) async {
      final c = RichComposerController(
        value: RichValue('ab', [
          Entity(TypeIds.underline, 0, 2),
          Entity(TypeIds.strike, 0, 2),
        ]),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(app(TextField(controller: c)));
      final decoration = paintedSpans(tester).single.style!.decoration!;
      expect(decoration.contains(TextDecoration.underline), isTrue);
      expect(decoration.contains(TextDecoration.lineThrough), isTrue);
    });

    testWidgets('types without a styler render plain', (tester) async {
      final c = RichComposerController(
        value: RichValue('hello', [Entity('acme.unknown', 0, 5)]),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(app(TextField(controller: c)));
      expect(paintedSpans(tester).single.text, 'hello');
    });

    testWidgets('the theme extension overrides a type style', (tester) async {
      final c = RichComposerController(value: RichValue('hi', [bold(0, 2)]));
      addTearDown(c.dispose);
      final base = ThemeData.light();
      await tester.pumpWidget(
        app(
          TextField(controller: c),
          theme: base.copyWith(
            extensions: [
              RichComposerTheme.fallback(base).copyWith(
                typeStyles: {
                  TypeIds.bold: const TextStyle(color: Color(0xFFFF0000)),
                },
              ),
            ],
          ),
        ),
      );
      final style = paintedSpans(tester).single.style!;
      expect(style.color, const Color(0xFFFF0000));
      expect(style.fontWeight, FontWeight.bold);
    });

    testWidgets('toSpan gives the same styling for read-only display', (
      tester,
    ) async {
      final c = RichComposerController(
        value: RichValue('hi you', [bold(0, 2)]),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(Builder(builder: (context) => Text.rich(c.toSpan(context)))),
      );
      expect(find.text('hi you', findRichText: true), findsOneWidget);
    });

    testWidgets('restyling repaints without a text change', (tester) async {
      final c = RichComposerController(text: 'hello');
      addTearDown(c.dispose);
      await tester.pumpWidget(app(TextField(controller: c)));
      c.setStyle(TypeIds.bold, true, range: const TextRange(start: 0, end: 5));
      await tester.pump();
      expect(paintedSpans(tester).single.style?.fontWeight, FontWeight.bold);
    });
  });

  group('RichComposer', () {
    testWidgets('works with no configuration', (tester) async {
      RichValue? changed;
      await tester.pumpWidget(app(RichComposer(onChanged: (v) => changed = v)));
      await tester.enterText(find.byType(TextField), 'hello');
      expect(changed, RichValue('hello'));
    });

    testWidgets('has a thin caret that can be restyled', (tester) async {
      await tester.pumpWidget(app(const RichComposer()));
      EditableText field() => tester.widget(find.byType(EditableText));
      expect(field().cursorWidth, 1.5);

      await tester.pumpWidget(
        app(
          const RichComposer(
            cursorWidth: 3,
            cursorHeight: 18,
            cursorRadius: Radius.circular(2),
            cursorColor: Color(0xFF00AA00),
          ),
        ),
      );
      expect(field().cursorWidth, 3);
      expect(field().cursorHeight, 18);
      expect(field().cursorRadius, const Radius.circular(2));
      expect(field().cursorColor, const Color(0xFF00AA00));
    });

    testWidgets('typing in the field keeps entities in place', (tester) async {
      final c = RichComposerController(value: RichValue('hello', [bold(0, 5)]));
      addTearDown(c.dispose);
      await tester.pumpWidget(app(RichComposer(controller: c)));
      await tester.enterText(find.byType(TextField), 'hello world');
      expect(c.richValue, RichValue('hello world', [bold(0, 11)]));
    });

    testWidgets('shows leading, trailing and above slots', (tester) async {
      await tester.pumpWidget(
        app(
          const RichComposer(
            placeholder: 'Message',
            leading: [Icon(Icons.add)],
            trailing: [Icon(Icons.send)],
            above: Text('Replying'),
          ),
        ),
      );
      expect(find.text('Message'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byIcon(Icons.send), findsOneWidget);
      expect(find.text('Replying'), findsOneWidget);
    });

    for (final platform in [TargetPlatform.macOS, TargetPlatform.windows]) {
      final mod = platform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;

      Future<void> chord(
        WidgetTester tester,
        List<LogicalKeyboardKey> keys,
      ) async {
        for (final key in keys) {
          await tester.sendKeyDownEvent(key);
        }
        for (final key in keys.reversed) {
          await tester.sendKeyUpEvent(key);
        }
        await tester.pump();
      }

      testWidgets('Mod+B toggles bold on the selection ($platform)', (
        tester,
      ) async {
        final c = RichComposerController(text: 'hello world');
        addTearDown(c.dispose);
        await tester.pumpWidget(
          app(RichComposer(controller: c, autofocus: true)),
        );
        await tester.pump();
        c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);

        await chord(tester, [mod, LogicalKeyboardKey.keyB]);
        expect(c.entities, [bold(0, 5)]);
        expect(paintedSpans(tester).first.style?.fontWeight, FontWeight.bold);

        await chord(tester, [
          mod,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.keyX,
        ]);
        expect(c.stylesAt(), {TypeIds.bold, TypeIds.strike});

        await chord(tester, [mod, LogicalKeyboardKey.keyB]);
        expect(c.stylesAt(), {TypeIds.strike});
      }, variant: TargetPlatformVariant.only(platform));

      testWidgets('Mod+Z and Mod+Shift+Z restore entities ($platform)', (
        tester,
      ) async {
        final c = RichComposerController(text: 'hello');
        addTearDown(c.dispose);
        await tester.pumpWidget(
          app(RichComposer(controller: c, autofocus: true)),
        );
        await tester.pump();
        c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
        c.toggle(TypeIds.bold);
        c.toggle(TypeIds.italic);

        await chord(tester, [mod, LogicalKeyboardKey.keyZ]);
        expect(c.entities, [bold(0, 5)]);
        await chord(tester, [mod, LogicalKeyboardKey.keyZ]);
        expect(c.entities, isEmpty);
        expect(c.text, 'hello');
        await chord(tester, [
          mod,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.keyZ,
        ]);
        expect(c.entities, [bold(0, 5)]);
      }, variant: TargetPlatformVariant.only(platform));
    }

    testWidgets('a removed shortcut does nothing', (tester) async {
      final c = RichComposerController(text: 'hello');
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(
          RichComposer(
            controller: c,
            autofocus: true,
            shortcuts: Map.of(c.registry.shortcuts)
              ..removeWhere((key, command) => command.id == TypeIds.bold),
          ),
        ),
      );
      await tester.pump();
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      expect(c.stylesAt(), {TypeIds.italic});
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  group('submit', () {
    testWidgets('Enter submits a trimmed value and clears on desktop', (
      tester,
    ) async {
      final sent = <RichValue>[];
      final c = RichComposerController(value: RichValue(' hi  ', [bold(0, 5)]));
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(RichComposer(controller: c, autofocus: true, onSubmit: sent.add)),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, [
        RichValue('hi', [bold(0, 2)]),
      ]);
      expect(c.text, isEmpty);

      // A blank message is not sent.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, hasLength(1));
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('Shift+Enter does not submit', (tester) async {
      final sent = <RichValue>[];
      final c = RichComposerController(text: 'hi');
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(RichComposer(controller: c, autofocus: true, onSubmit: sent.add)),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(sent, isEmpty);
      expect(c.text, 'hi');
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('detected links can be part of the submitted value', (
      tester,
    ) async {
      final sent = <RichValue>[];
      final c = RichComposerController(
        features: const [LinkFeature(detect: true)],
        text: 'see http://a.b',
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(
          RichComposer(
            controller: c,
            autofocus: true,
            submitDetected: true,
            onSubmit: sent.add,
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent.single.entities.single.type, TypeIds.link);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('Enter does not submit on mobile by default', (tester) async {
      final sent = <RichValue>[];
      final c = RichComposerController(text: 'hi');
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(RichComposer(controller: c, autofocus: true, onSubmit: sent.add)),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, isEmpty);
    }, variant: TargetPlatformVariant.mobile());

    testWidgets('Enter is left to the IME while composing', (tester) async {
      final sent = <RichValue>[];
      final c = RichComposerController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(RichComposer(controller: c, autofocus: true, onSubmit: sent.add)),
      );
      await tester.pump();
      c.value = const TextEditingValue(
        text: 'ni',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('modEnter needs the modifier; the state can submit directly', (
      tester,
    ) async {
      final sent = <RichValue>[];
      final key = GlobalKey<RichComposerState>();
      final c = RichComposerController(text: 'hi');
      addTearDown(c.dispose);
      await tester.pumpWidget(
        app(
          RichComposer(
            key: key,
            controller: c,
            autofocus: true,
            onSubmit: sent.add,
            submitBehavior: SubmitBehavior.modEnter,
            clearOnSubmit: false,
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, isEmpty);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      expect(sent, hasLength(1));
      expect(c.text, 'hi');
      key.currentState!.submit();
      expect(sent, hasLength(2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  test('debug platform override is reset', () {
    expect(debugDefaultTargetPlatformOverride, isNull);
  });
}
