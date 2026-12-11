import 'boundaries.dart';
import 'entity.dart';
import 'operations.dart';
import 'reconcile.dart';
import 'registry.dart';
import 'rich_value.dart';
import 'text_edit.dart';

/// What an [InputRule] produced.
class InputRuleResult {
  /// Creates a result.
  const InputRuleResult(
    this.value,
    this.caret, {
    this.endedTypes = const {},
    this.startedTypes = const {},
  });

  /// The value after the rule.
  final RichValue value;

  /// Where the caret goes.
  final int caret;

  /// Style ids that the next typed character should not continue, so that
  /// typing after `**bold**` is plain again.
  final Set<String> endedTypes;

  /// Types, with their entity data, that the next typed text should get.
  /// A rule uses this to start a block on a line that is still empty, where
  /// no entity can exist yet.
  final Map<String, Map<String, Object?>> startedTypes;
}

/// A pattern checked against the text before the caret after each typed
/// character, used for Markdown-style shortcuts.
///
/// ```dart
/// class Arrow extends InputRule {
///   const Arrow();
///   @override
///   String get id => 'acme.arrow';
///   @override
///   InputRuleResult? apply(RichValue value, int caret, EntityRegistry types) {
///     if (caret < 2 || value.text.substring(caret - 2, caret) != '->') {
///       return null;
///     }
///     final next = reconcile(value, TextEdit(caret - 2, caret, '→'), types);
///     return InputRuleResult(next, caret - 1);
///   }
/// }
/// ```
abstract class InputRule {
  /// Const constructor for subclasses.
  const InputRule();

  /// A unique id, used to switch the rule off.
  String get id;

  /// Returns the rewritten value when the text before [caret] matches, or
  /// null. [caret] is right after the character that was just typed.
  InputRuleResult? apply(RichValue value, int caret, EntityRegistry registry);
}

/// Turns `<delimiter>text<delimiter>` into a styled `text` when the closing
/// delimiter is typed.
///
/// The rule does not fire when the text between the delimiters is empty,
/// starts or ends with whitespace or spans a line break, where the style
/// is not allowed (over a mention), or when a delimiter lies inside literal
/// text such as inline code.
///
/// ```dart
/// const DelimiterRule(id: 'acme.mark', delimiter: '==', typeId: 'acme.mark');
/// ```
class DelimiterRule extends InputRule {
  /// Creates a rule that applies [typeId] to text wrapped in [delimiter].
  const DelimiterRule({
    required this.id,
    required this.delimiter,
    required this.typeId,
    this.wordStart = false,
    this.data = const {},
  }) : assert(delimiter != '');

  @override
  final String id;

  /// The characters typed on both sides of the text.
  final String delimiter;

  /// The style to apply.
  final String typeId;

  /// Whether the opening delimiter must not directly follow a letter or a
  /// digit. Used for `_`, so that `snake_case_name` stays as typed.
  final bool wordStart;

  /// Data for the created entity.
  final Map<String, Object?> data;

  static final RegExp _word = RegExp(r'[\p{L}\p{N}]$', unicode: true);

  static bool _isSpace(String s, int i) {
    final c = s.codeUnitAt(i);
    return c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0xA0;
  }

  @override
  InputRuleResult? apply(RichValue value, int caret, EntityRegistry registry) {
    final text = value.text;
    final n = delimiter.length;
    final closeStart = caret - n;
    if (closeStart < n + 1 || !text.startsWith(delimiter, closeStart)) {
      return null;
    }
    final lineStart = text.lastIndexOf('\n', closeStart - 1) + 1;
    final c = delimiter[0];
    final repeated = delimiter.split('').every((ch) => ch == c);

    var open = text.lastIndexOf(delimiter, closeStart - n - 1);
    for (; open >= lineStart; open = text.lastIndexOf(delimiter, open - 1)) {
      final from = open + n;
      if (from >= closeStart) {
        if (open == 0) return null;
        continue;
      }
      // `**bold*` must not become italic before the last star arrives, so a
      // delimiter that is part of a longer run of its character is skipped.
      final inRun = repeated &&
          ((open > 0 && text[open - 1] == c) ||
              text[from] == c ||
              text[closeStart - 1] == c);
      final edgeSpace = _isSpace(text, from) || _isSpace(text, closeStart - 1);
      final midWord = wordStart &&
          open > 0 &&
          _word.hasMatch(text.substring(open > 1 ? open - 2 : 0, open));
      if (!inRun && !edgeSpace && !midWord) break;
      if (open == 0) return null;
    }
    if (open < lineStart) return null;

    final from = open + n;
    if (coverageOf(value, typeId, open, caret, registry) == Coverage.blocked) {
      return null;
    }
    for (final e in value.inRange(open, caret)) {
      final type = registry.typeOf(e.type);
      // Never edit inside a token, and never cut through an entity edge
      // with the delimiters. Delimiters inside literal text are text.
      if ((type.kind == EntityKind.token ||
              (type.literal && e.type != typeId)) &&
          (e.overlaps(open, from) || e.overlaps(closeStart, caret))) {
        return null;
      }
    }

    var next = reconcile(value, TextEdit.delete(closeStart, caret), registry);
    next = reconcile(next, TextEdit.delete(open, from), registry);
    final end = closeStart - n;
    next = applyEntity(next, Entity(typeId, open, end, data), registry,
        force: false);
    // Where the style could not be applied, the text stays as typed.
    if (!next.entities.any((e) => e.type == typeId && e.overlaps(open, end))) {
      return null;
    }
    return InputRuleResult(next, end, endedTypes: {typeId});
  }
}

/// Turns a line into a block when a marker is typed at its start, such as
/// `> ` for a quote.
///
/// [pattern] is matched against the text between the start of the line and
/// the caret and must match all of it. The marker is removed. When the rest
/// of the line is empty the block starts with the next typed character.
///
/// ```dart
/// LineStartRule(id: 'acme.note', pattern: RegExp(r'!! '), typeId: 'acme.note');
/// ```
class LineStartRule extends InputRule {
  /// Creates a rule that applies block [typeId] to the line.
  const LineStartRule({
    required this.id,
    required this.pattern,
    required this.typeId,
    this.data,
    this.emptyLineOnly = false,
  });

  @override
  final String id;

  /// The marker, matched from the start of the line to the caret.
  final RegExp pattern;

  /// The block type to apply.
  final String typeId;

  /// Builds the entity data from the match, for example a language.
  final Map<String, Object?> Function(RegExpMatch match)? data;

  /// Whether the rule only fires when nothing follows the caret on the line.
  final bool emptyLineOnly;

  @override
  InputRuleResult? apply(RichValue value, int caret, EntityRegistry registry) {
    final text = value.text;
    final lineStart = lineStartOf(text, caret);
    if (lineStart == caret) return null;
    final match = pattern.matchAsPrefix(text.substring(lineStart, caret));
    if (match == null || match.end != caret - lineStart) return null;
    final lineEnd = lineEndOf(text, caret);
    if (emptyLineOnly && lineEnd != caret) return null;

    // Not inside another block, a block of this type, or a token.
    final type = registry.typeOf(typeId);
    for (final e in value.inRange(lineStart, lineEnd)) {
      final other = registry.typeOf(e.type);
      if (other.kind == EntityKind.block ||
          (other.kind == EntityKind.token && e.overlaps(lineStart, caret)) ||
          other.excludesType(type)) {
        return null;
      }
    }
    for (final e in value.entities) {
      if (registry.typeOf(e.type).kind == EntityKind.block &&
          e.start <= lineStart &&
          e.end >= lineEnd) {
        return null;
      }
    }

    final entityData = data?.call(match as RegExpMatch) ?? const {};
    var next = reconcile(value, TextEdit.delete(lineStart, caret), registry);
    final end = lineEnd - (caret - lineStart);
    if (end == lineStart) {
      return InputRuleResult(
        next,
        lineStart,
        startedTypes: {typeId: entityData},
      );
    }
    next = applyEntity(
      next,
      Entity(typeId, lineStart, end, entityData),
      registry,
    );
    return InputRuleResult(next, lineStart);
  }
}
