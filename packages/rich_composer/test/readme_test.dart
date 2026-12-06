import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

/// The custom feature from the README, kept compiling and working.
class HighlightFeature extends ComposerFeature {
  const HighlightFeature();

  static const typeId = 'acme.highlight';

  @override
  String get id => typeId;

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(
      const EntityType.style(typeId, excludes: {TypeIds.code}),
      styler: SpanStyler.style(
        const TextStyle(),
        decoration: (entity, theme) =>
            const EntityDecoration(color: Color(0x55FFEB3B)),
      ),
    );
    registry.shortcut(
      const ComposerShortcut.mod(LogicalKeyboardKey.keyH, shift: true),
      ComposerCommand.toggle(typeId),
    );
    registry.toolbarItem(
      const ToolbarItem.toggle(
        typeId: typeId,
        icon: Icons.highlight,
        label: 'Highlight',
        order: 65,
      ),
    );
    registry.inputRule(
      const DelimiterRule(
        id: 'acme.highlight.equals',
        delimiter: '==',
        typeId: typeId,
      ),
    );
  }
}

void main() {
  test('the README feature: command, toolbar item and typing rule', () {
    final c = RichComposerController(
      features: [...ComposerFeature.defaults, const HighlightFeature()],
      text: 'mark me',
    );
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    c.toggle(HighlightFeature.typeId);
    expect(c.entities, [Entity(HighlightFeature.typeId, 0, 4)]);
    expect(
      c.registry.toolbarItems.map((i) => i.id),
      contains(HighlightFeature.typeId),
    );

    c.selection = const TextSelection.collapsed(offset: 7);
    for (final ch in ' ==x=='.split('')) {
      final at = c.selection.start;
      c.value = TextEditingValue(
        text: c.text.replaceRange(at, at, ch),
        selection: TextSelection.collapsed(offset: at + 1),
      );
    }
    expect(c.text, 'mark me x');
    expect(c.entities.last, Entity(HighlightFeature.typeId, 8, 9));

    const codec = EntitiesJsonCodec();
    final copy = RichComposerController(features: c.features)
      ..decode(codec, c.encode(codec));
    expect(copy.richValue, c.richValue);
  });

  testWidgets('the one-liner works', (tester) async {
    final sent = <RichValue>[];
    final controller = RichComposerController(text: 'hello');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RichComposer(controller: controller, onSubmit: sent.add),
        ),
      ),
    );
    tester.state<RichComposerState>(find.byType(RichComposer)).submit();
    expect(sent.single.text, 'hello');
  });
}
