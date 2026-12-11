import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../feature.dart';
import 'basic_styles.dart' show InputRuleIds;
import '../span_builder.dart';
import '../toolbar_item.dart';

/// Spoiler text: hidden for readers until revealed. Shortcut: Mod+Shift+P.
/// Typing `||text||` applies it.
///
/// While editing the text stays readable and a tint marks the range.
class SpoilerFeature extends ComposerFeature {
  /// Creates the feature.
  const SpoilerFeature({
    this.shortcuts = true,
    this.markdown = true,
    this.label = 'Spoiler',
  });

  /// The toolbar label and tooltip.
  final String label;

  /// Whether typing `||text||` applies the style.
  final bool markdown;

  /// Whether the keyboard shortcut is registered.
  final bool shortcuts;

  @override
  String get id => 'spoiler';

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(
      StandardTypes.spoiler,
      styler: SpanStyler.build(
        (base, entity, theme) => base,
        decoration: (entity, theme) =>
            EntityDecoration(color: theme.spoilerColor),
      ),
    );
    final command = ComposerCommand.toggle(TypeIds.spoiler);
    registry.command(command);
    if (shortcuts) {
      registry.shortcut(
        const ComposerShortcut.mod(LogicalKeyboardKey.keyP, shift: true),
        command,
      );
    }
    registry.toolbarItem(
      ToolbarItem.toggle(
        typeId: TypeIds.spoiler,
        icon: Icons.visibility_off_outlined,
        label: label,
        order: 60,
      ),
    );
    if (markdown) {
      registry.inputRule(
        const DelimiterRule(
          id: InputRuleIds.spoilerPipes,
          delimiter: '||',
          typeId: TypeIds.spoiler,
        ),
      );
    }
  }
}
