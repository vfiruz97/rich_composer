import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../feature.dart';
import '../toolbar_item.dart';

/// The "clear formatting" action: removes every style from the selection in
/// one step. Tokens and blocks are kept. Shortcut: Mod+Shift+N.
class ClearFormattingFeature extends ComposerFeature {
  /// Creates the feature.
  const ClearFormattingFeature({
    this.shortcuts = true,
    this.label = 'Clear formatting',
  });

  /// The toolbar label and tooltip.
  final String label;

  /// Id of the command and of the toolbar item.
  static const String commandId = 'clearFormatting';

  /// Whether the keyboard shortcut is registered.
  final bool shortcuts;

  @override
  String get id => commandId;

  static void _run(RichComposerController c) => c.clearFormatting();

  @override
  void register(FeatureRegistry registry) {
    const command = ComposerCommand(id: commandId, run: _run);
    registry.command(command);
    if (shortcuts) {
      registry.shortcut(
        const ComposerShortcut.mod(LogicalKeyboardKey.keyN, shift: true),
        command,
      );
    }
    registry.toolbarItem(
      ToolbarItem(
        id: commandId,
        icon: Icons.format_clear,
        label: label,
        order: 900,
        onPressed: _run,
      ),
    );
  }
}
