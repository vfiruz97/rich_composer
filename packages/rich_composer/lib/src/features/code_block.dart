import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../controller.dart';
import '../feature.dart';
import '../span_builder.dart';
import '../toolbar_item.dart';
import 'basic_styles.dart' show InputRuleIds;

/// Code blocks: whole lines of monospace text with an optional language.
///
/// Typing three backticks, an optional language and a space or a line break
/// on an empty line starts one (`` ```dart `` then space). Inside a code
/// block the text is plain: styles, mentions and Markdown rules are off. A
/// line break continues the block; a line break on its empty last line, or
/// three backticks typed on a new last line, end it.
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
  const CodeBlockFeature({this.markdown = true, this.label = 'Code block'});

  /// The toolbar label and tooltip.
  final String label;

  /// Whether typing a fence starts and ends a code block.
  final bool markdown;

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
      ToolbarItem.toggle(
        typeId: TypeIds.codeBlock,
        icon: Icons.terminal,
        label: label,
        order: 80,
      ),
    );
    if (markdown) {
      registry.inputRule(_FenceRule());
    }
  }
}

/// The three ways a typed fence acts: with a space or a line break after it
/// on an empty line it starts a code block, and alone on the last line of a
/// code block it ends that block.
class _FenceRule extends InputRule {
  static const String _marker = '```';

  static final RegExp _line = RegExp(r'```([\w+#.-]*)$');

  final LineStartRule _open = LineStartRule(
    id: InputRuleIds.codeFence,
    pattern: RegExp(r'```([\w+#.-]*) '),
    typeId: TypeIds.codeBlock,
    emptyLineOnly: true,
    data: (match) => {
      if (match.group(1)!.isNotEmpty) EntityKeys.language: match.group(1),
    },
  );

  @override
  String get id => InputRuleIds.codeFence;

  @override
  InputRuleResult? apply(RichValue value, int caret, EntityRegistry registry) {
    return _close(value, caret, registry) ??
        _open.apply(value, caret, registry) ??
        _openOnBreak(value, caret, registry);
  }

  /// A line break right after a fence is read as the space that starts a
  /// block, so both ways of opening follow the same conditions.
  InputRuleResult? _openOnBreak(
    RichValue value,
    int caret,
    EntityRegistry registry,
  ) {
    final text = value.text;
    if (caret == 0 || text.codeUnitAt(caret - 1) != 0x0A) return null;
    final lineStart = text.lastIndexOf('\n', caret - 2) + 1;
    if (_line.matchAsPrefix(text.substring(lineStart, caret - 1)) == null) {
      return null;
    }
    final spaced = reconcile(value, TextEdit(caret - 1, caret, ' '), registry);
    return _open.apply(spaced, caret, registry);
  }

  InputRuleResult? _close(RichValue value, int caret, EntityRegistry registry) {
    final text = value.text;
    final lineStart = caret - _marker.length;
    if (lineStart < 0 ||
        !text.startsWith(_marker, lineStart) ||
        (lineStart > 0 && text.codeUnitAt(lineStart - 1) != 0x0A)) {
      return null;
    }
    for (final e in value.entities) {
      // Only on the last line of the block, with nothing after the fence.
      if (e.type != TypeIds.codeBlock ||
          e.end != caret ||
          e.start > lineStart) {
        continue;
      }
      var next = reconcile(value, TextEdit.delete(lineStart, caret), registry);
      if (e.start < lineStart) {
        // The emptied line stays, outside the block, for the caret.
        next = RichValue(next.text, [
          for (final other in next.entities)
            if (other.type == TypeIds.codeBlock &&
                other.start == e.start &&
                other.end >= lineStart)
              other.moved(other.start, lineStart - 1)
            else
              other,
        ]);
      }
      return InputRuleResult(
        next,
        lineStart,
        endedTypes: const {TypeIds.codeBlock},
      );
    }
    return null;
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
