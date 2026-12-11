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
/// Typing Markdown applies a style when the closing delimiter arrives:
///
/// | Typed | Result | Rule id |
/// | --- | --- | --- |
/// | `**text**` | bold | [InputRuleIds.boldStars] |
/// | `__text__` | bold, or underline with [underscoreUnderline] | [InputRuleIds.doubleUnderscore] |
/// | `*text*` | italic | [InputRuleIds.italicStar] |
/// | `_text_` | italic | [InputRuleIds.italicUnderscore] |
/// | `~~text~~` | strikethrough | [InputRuleIds.strikeTildes] |
///
/// Each style can be switched off, and so can the shortcuts and the rules:
///
/// ```dart
/// const BasicStylesFeature(underline: false, shortcuts: false);
/// const BasicStylesFeature(markdown: false);
/// ```
class BasicStylesFeature extends ComposerFeature {
  /// Creates the feature with every style enabled by default.
  const BasicStylesFeature({
    this.bold = true,
    this.italic = true,
    this.underline = true,
    this.strike = true,
    this.shortcuts = true,
    this.markdown = true,
    this.underscoreUnderline = false,
    this.boldLabel = 'Bold',
    this.italicLabel = 'Italic',
    this.underlineLabel = 'Underline',
    this.strikethroughLabel = 'Strikethrough',
  });

  /// The toolbar label and tooltip of bold.
  final String boldLabel;

  /// The toolbar label and tooltip of italic.
  final String italicLabel;

  /// The toolbar label and tooltip of underline.
  final String underlineLabel;

  /// The toolbar label and tooltip of strikethrough.
  final String strikethroughLabel;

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

  /// Whether the Markdown typing rules are registered.
  final bool markdown;

  /// Whether typing `__text__` underlines instead of making bold.
  final bool underscoreUnderline;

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
      ToolbarItem.toggle(
        typeId: TypeIds.bold,
        icon: Icons.format_bold,
        label: boldLabel,
        order: 10,
      ),
    );
    add(
      italic,
      StandardTypes.italic,
      const SpanStyler.style(TextStyle(fontStyle: FontStyle.italic)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyI),
      ToolbarItem.toggle(
        typeId: TypeIds.italic,
        icon: Icons.format_italic,
        label: italicLabel,
        order: 20,
      ),
    );
    add(
      underline,
      StandardTypes.underline,
      const SpanStyler.style(TextStyle(decoration: TextDecoration.underline)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyU),
      ToolbarItem.toggle(
        typeId: TypeIds.underline,
        icon: Icons.format_underlined,
        label: underlineLabel,
        order: 30,
      ),
    );
    add(
      strike,
      StandardTypes.strike,
      const SpanStyler.style(TextStyle(decoration: TextDecoration.lineThrough)),
      const ComposerShortcut.mod(LogicalKeyboardKey.keyX, shift: true),
      ToolbarItem.toggle(
        typeId: TypeIds.strike,
        icon: Icons.strikethrough_s,
        label: strikethroughLabel,
        order: 40,
      ),
    );

    if (!markdown) return;
    // Double delimiters come first so that `**` is never read as two `*`.
    if (bold) {
      registry.inputRule(
        const DelimiterRule(
          id: InputRuleIds.boldStars,
          delimiter: '**',
          typeId: TypeIds.bold,
        ),
      );
    }
    if (underscoreUnderline ? underline : bold) {
      registry.inputRule(
        DelimiterRule(
          id: InputRuleIds.doubleUnderscore,
          delimiter: '__',
          typeId: underscoreUnderline ? TypeIds.underline : TypeIds.bold,
          wordStart: true,
        ),
      );
    }
    if (strike) {
      registry.inputRule(
        const DelimiterRule(
          id: InputRuleIds.strikeTildes,
          delimiter: '~~',
          typeId: TypeIds.strike,
        ),
      );
    }
    if (italic) {
      registry
        ..inputRule(
          const DelimiterRule(
            id: InputRuleIds.italicStar,
            delimiter: '*',
            typeId: TypeIds.italic,
          ),
        )
        ..inputRule(
          const DelimiterRule(
            id: InputRuleIds.italicUnderscore,
            delimiter: '_',
            typeId: TypeIds.italic,
            wordStart: true,
          ),
        );
    }
  }
}

/// The ids of the built-in Markdown typing rules, for
/// `RichComposerController.disabledInputRules`.
abstract final class InputRuleIds {
  /// `**text**` makes bold.
  static const boldStars = 'bold.stars';

  /// `__text__` makes bold or underline.
  static const doubleUnderscore = 'doubleUnderscore';

  /// `*text*` makes italic.
  static const italicStar = 'italic.star';

  /// `_text_` makes italic.
  static const italicUnderscore = 'italic.underscore';

  /// `~~text~~` makes strikethrough.
  static const strikeTildes = 'strike.tildes';

  /// `` `text` `` makes monospace.
  static const codeBacktick = 'code.backtick';

  /// `||text||` makes a spoiler.
  static const spoilerPipes = 'spoiler.pipes';

  /// `> ` at the start of a line makes a quote.
  static const quoteMarker = 'quote.marker';

  /// Three backticks, an optional language and a space or a line break on
  /// an empty line start a code block; three backticks on a new last line
  /// end it.
  static const codeFence = 'codeBlock.fence';
}
