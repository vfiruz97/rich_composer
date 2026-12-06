import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../feature.dart';
import '../span_builder.dart';
import '../toolbar_item.dart';

/// Spoiler text: hidden for readers until revealed. Shortcut: Mod+Shift+P.
///
/// While editing the text stays readable and a tint marks the range.
class SpoilerFeature extends ComposerFeature {
  /// Creates the feature.
  const SpoilerFeature({this.shortcuts = true});

  /// Whether the keyboard shortcut is registered.
  final bool shortcuts;

  @override
  String get id => 'spoiler';

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(
      StandardTypes.spoiler,
      styler: SpanStyler.build(
        (base, entity, theme) =>
            base.copyWith(backgroundColor: theme.spoilerColor),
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
      const ToolbarItem.toggle(
        typeId: TypeIds.spoiler,
        icon: Icons.visibility_off_outlined,
        label: 'Spoiler',
        order: 60,
      ),
    );
  }
}
