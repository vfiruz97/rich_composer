import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../feature.dart';
import '../span_builder.dart';
import '../toolbar_item.dart';
import 'basic_styles.dart' show InputRuleIds;

/// Block quotes. Shortcut: Mod+Shift+B. Typing `> ` at the start of a line
/// starts one.
///
/// A quote covers whole lines, and its panel is as wide as its longest line.
/// A line break inside it continues the quote;
/// a line break on its empty last line ends it. Links are not available
/// inside a quote.
///
/// The feature is not part of [ComposerFeature.defaults]:
///
/// ```dart
/// RichComposerController(
///   features: [...ComposerFeature.defaults, const QuoteFeature()],
/// );
/// controller.toggle(TypeIds.quote); // the line with the caret
/// ```
class QuoteFeature extends ComposerFeature {
  /// Creates the feature.
  const QuoteFeature({
    this.shortcuts = true,
    this.markdown = true,
    this.label = 'Quote',
  });

  /// The toolbar label and tooltip.
  final String label;

  /// Whether the keyboard shortcut is registered.
  final bool shortcuts;

  /// Whether typing `> ` at the start of a line starts a quote.
  final bool markdown;

  @override
  String get id => TypeIds.quote;

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(
      StandardTypes.quote,
      styler: SpanStyler.build(
        (base, entity, theme) => base,
        decoration: (entity, theme) => EntityDecoration.block(
          color: theme.quoteColor.withValues(alpha: 0.08),
          barColor: theme.quoteColor,
          hugContent: true,
        ),
      ),
    );
    final command = ComposerCommand.toggle(TypeIds.quote);
    registry.command(command);
    if (shortcuts) {
      registry.shortcut(
        const ComposerShortcut.mod(LogicalKeyboardKey.keyB, shift: true),
        command,
      );
    }
    registry.toolbarItem(
      ToolbarItem.toggle(
        typeId: TypeIds.quote,
        icon: Icons.format_quote,
        label: label,
        order: 70,
      ),
    );
    if (markdown) {
      registry.inputRule(
        LineStartRule(
          id: InputRuleIds.quoteMarker,
          pattern: RegExp('> '),
          typeId: TypeIds.quote,
        ),
      );
    }
  }
}
