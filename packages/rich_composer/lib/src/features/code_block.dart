import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../controller.dart';
import '../feature.dart';
import '../span_builder.dart';
import '../toolbar_item.dart';
import 'basic_styles.dart' show InputRuleIds;

/// Code blocks: whole lines of monospace text with an optional language.
///
/// Typing three backticks, an optional language and a space on an empty
/// line starts one (`` ```dart `` then space). Inside a code block the text
/// is plain: styles, mentions and Markdown rules are off. A line break
/// continues the block; a line break on its empty last line ends it.
///
/// The feature is not part of [ComposerFeature.defaults]:
///
/// ```dart
/// RichComposerController(
///   features: [...ComposerFeature.defaults, const CodeBlockFeature()],
/// );
/// controller.toggle(TypeIds.codeBlock, data: {'language': 'dart'});
/// ```
class CodeBlockFeature extends ComposerFeature {
  /// Creates the feature.
  const CodeBlockFeature({this.markdown = true});

  /// Whether typing a fence on an empty line starts a code block.
  final bool markdown;

  static final RegExp _fence = RegExp(r'```([\w+#.-]*) ');

  @override
  String get id => TypeIds.codeBlock;

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(
      StandardTypes.codeBlock,
      styler: SpanStyler.build(
        (base, entity, theme) => base.copyWith(
          fontFamily: theme.monospaceFontFamily,
          fontFamilyFallback: theme.monospaceFontFamilyFallback,
        ),
        decoration: (entity, theme) =>
            EntityDecoration.block(color: theme.codeBackgroundColor),
      ),
    );
    registry.command(ComposerCommand.toggle(TypeIds.codeBlock));
    registry.toolbarItem(
      const ToolbarItem.toggle(
        typeId: TypeIds.codeBlock,
        icon: Icons.terminal,
        label: 'Code block',
        order: 80,
      ),
    );
    if (markdown) {
      registry.inputRule(
        LineStartRule(
          id: InputRuleIds.codeFence,
          pattern: _fence,
          typeId: TypeIds.codeBlock,
          emptyLineOnly: true,
          data: (match) => {
            if (match.group(1)!.isNotEmpty) EntityKeys.language: match.group(1),
          },
        ),
      );
    }
  }
}

/// Code block commands on the controller, available with
/// [CodeBlockFeature].
extension CodeBlockCommands on RichComposerController {
  /// The code block at [offset] (default: the caret), or null.
  Entity? codeBlockAt([int? offset]) {
    final at = offset ?? (selection.isValid ? selection.start : rawText.length);
    for (final e in entities) {
      if (e.type == TypeIds.codeBlock && e.start <= at && at <= e.end) {
        return e;
      }
    }
    return null;
  }

  /// Sets the language of the code block at the caret, or clears it with
  /// null. Returns false when the caret is not in a code block.
  bool setCodeLanguage(String? language) {
    final block = codeBlockAt();
    if (block == null) return false;
    setStyle(
      TypeIds.codeBlock,
      true,
      range: TextRange(start: block.start, end: block.end),
      data: {
        if (language != null && language.isNotEmpty)
          EntityKeys.language: language,
      },
    );
    return true;
  }
}
