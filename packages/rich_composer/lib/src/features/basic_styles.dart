import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../feature.dart';
import '../span_builder.dart';

/// Bold, italic, underline and strikethrough, with their keyboard shortcuts.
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
    ) {
      if (!enabled) return;
      registry.entityType(type, styler: styler);
      final command = ComposerCommand.toggle(type.id);
      registry.command(command);
      if (shortcuts) registry.shortcut(shortcut, command);
    }

    add(
      bold,
      StandardTypes.bold,
      const SpanStyler.style(TextStyle(fontWeight: FontWeight.bold)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyB),
    );
    add(
      italic,
      StandardTypes.italic,
      const SpanStyler.style(TextStyle(fontStyle: FontStyle.italic)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyI),
    );
    add(
      underline,
      StandardTypes.underline,
      const SpanStyler.style(TextStyle(decoration: TextDecoration.underline)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyU),
    );
    add(
      strike,
      StandardTypes.strike,
      const SpanStyler.style(TextStyle(decoration: TextDecoration.lineThrough)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyX, shift: true),
    );
  }
}
