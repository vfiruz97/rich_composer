import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../feature.dart';
import '../span_builder.dart';
import '../toolbar_item.dart';

/// Bold, italic, underline and strikethrough, with their keyboard shortcuts
/// and toolbar buttons.
///
/// | Style | Shortcut |
/// | --- | --- |
/// | Bold | Mod+B |
/// | Italic | Mod+I |
/// | Underline | Mod+U |
/// | Strikethrough | Mod+Shift+X |
///
/// Each style can be switched off, and so can the shortcuts:
///
/// ```dart
/// const BasicStylesFeature(underline: false, shortcuts: false);
/// ```
class BasicStylesFeature extends ComposerFeature {
  /// Creates the feature with every style enabled by default.
  const BasicStylesFeature({
    this.bold = true,
    this.italic = true,
    this.underline = true,
    this.strike = true,
    this.shortcuts = true,
  });

  /// Whether bold is available.
  final bool bold;

  /// Whether italic is available.
  final bool italic;

  /// Whether underline is available.
  final bool underline;

  /// Whether strikethrough is available.
  final bool strike;

  /// Whether the keyboard shortcuts are registered.
  final bool shortcuts;

  @override
  String get id => 'basicStyles';

  @override
  void register(FeatureRegistry registry) {
    void add(
      bool enabled,
      EntityType type,
      SpanStyler styler,
      ComposerShortcut shortcut,
      ToolbarItem item,
    ) {
      if (!enabled) return;
      registry.entityType(type, styler: styler);
      final command = ComposerCommand.toggle(type.id);
      registry.command(command);
      if (shortcuts) registry.shortcut(shortcut, command);
      registry.toolbarItem(item);
    }

    add(
      bold,
      StandardTypes.bold,
      const SpanStyler.style(TextStyle(fontWeight: FontWeight.bold)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyB),
      const ToolbarItem.toggle(
        typeId: TypeIds.bold,
        icon: Icons.format_bold,
        label: 'Bold',
        order: 10,
      ),
    );
    add(
      italic,
      StandardTypes.italic,
      const SpanStyler.style(TextStyle(fontStyle: FontStyle.italic)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyI),
      const ToolbarItem.toggle(
        typeId: TypeIds.italic,
        icon: Icons.format_italic,
        label: 'Italic',
        order: 20,
      ),
    );
    add(
      underline,
      StandardTypes.underline,
      const SpanStyler.style(TextStyle(decoration: TextDecoration.underline)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyU),
      const ToolbarItem.toggle(
        typeId: TypeIds.underline,
        icon: Icons.format_underlined,
        label: 'Underline',
        order: 30,
      ),
    );
    add(
      strike,
      StandardTypes.strike,
      const SpanStyler.style(TextStyle(decoration: TextDecoration.lineThrough)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyX, shift: true),
      const ToolbarItem.toggle(
        typeId: TypeIds.strike,
        icon: Icons.strikethrough_s,
        label: 'Strikethrough',
        order: 40,
      ),
    );
  }
}
