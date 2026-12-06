import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../feature.dart';
import 'basic_styles.dart' show InputRuleIds;
import '../span_builder.dart';
import '../toolbar_item.dart';

/// Inline monospace text. Shortcut: Mod+Shift+M. Typing `` `text` `` applies
/// it.
///
/// Monospace excludes every other style: applying it clears them from the
/// range, and their toolbar buttons are disabled inside it.
///
/// ```dart
/// RichComposerController(features: const [CodeFeature()]);
/// ```
class CodeFeature extends ComposerFeature {
  /// Creates the feature.
  const CodeFeature({this.shortcuts = true, this.markdown = true});

  /// Whether typing backticks around text applies the style.
  final bool markdown;

  /// Whether the keyboard shortcut is registered.
  final bool shortcuts;

  @override
  String get id => 'code';

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(
      StandardTypes.code,
      styler: SpanStyler.build(
        (base, entity, theme) => base.copyWith(
          fontFamily: theme.monospaceFontFamily,
          fontFamilyFallback: theme.monospaceFontFamilyFallback,
        ),
        decoration: (entity, theme) =>
            EntityDecoration(color: theme.codeBackgroundColor),
      ),
    );
    final command = ComposerCommand.toggle(TypeIds.code);
    registry.command(command);
    if (shortcuts) {
      registry.shortcut(
        const ComposerShortcut.mod(LogicalKeyboardKey.keyM, shift: true),
        command,
      );
    }
    registry.toolbarItem(
      const ToolbarItem.toggle(
        typeId: TypeIds.code,
        icon: Icons.code,
        label: 'Monospace',
        order: 50,
      ),
    );
    if (markdown) {
      registry.inputRule(
        const DelimiterRule(
          id: InputRuleIds.codeBacktick,
          delimiter: '`',
          typeId: TypeIds.code,
        ),
      );
    }
  }
}
