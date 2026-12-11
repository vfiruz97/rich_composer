import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import 'theme.dart';

/// Turns an entity into visual styling.
///
/// A styler is registered together with its [EntityType] by a feature.
///
/// ```dart
/// const SpanStyler.style(TextStyle(fontWeight: FontWeight.bold));
/// SpanStyler.build((base, entity, theme) => base.copyWith(color: theme.accentColor));
/// ```
abstract class SpanStyler {
  /// Const constructor for subclasses.
  const SpanStyler();

  /// A styler that merges a fixed [style] over the text.
  const factory SpanStyler.style(
    TextStyle style, {
    EntityDecorationBuilder? decoration,
  }) = _FixedStyler;

  /// A styler computed from the entity and the theme.
  const factory SpanStyler.build(
    TextStyle Function(TextStyle base, Entity entity, RichComposerTheme theme)
    builder, {
    EntityDecorationBuilder? decoration,
  }) = _BuilderStyler;

  /// Returns [base] with this entity's styling applied.
  ///
  /// Use [combineDecoration] instead of setting [TextStyle.decoration]
  /// directly, so underline and strikethrough can coexist.
  TextStyle apply(TextStyle base, Entity entity, RichComposerTheme theme);

  /// What a screen reader says for the entity instead of its raw text, or
  /// null to read the text. Tokens use it, for example `mention Ann`.
  String? semanticsLabel(Entity entity) => null;

  /// A background drawn behind [entity]: a rounded shape for inline text,
  /// or a full-width panel with a bar for a block. Null for none.
  ///
  /// Decorations are painted by `RichDecorations`, which `RichComposer`
  /// includes. Without it, an inline decoration falls back to a plain
  /// rectangular text background.
  EntityDecoration? decoration(Entity entity, RichComposerTheme theme) => null;

  /// Returns [base] with [decoration] added to the decorations it has.
  static TextStyle combineDecoration(
    TextStyle base,
    TextDecoration decoration,
  ) {
    final current = base.decoration;
    return base.copyWith(
      decoration: current == null || current == TextDecoration.none
          ? decoration
          : TextDecoration.combine([current, decoration]),
    );
  }
}

class _FixedStyler extends SpanStyler {
  const _FixedStyler(this.style, {EntityDecorationBuilder? decoration})
    : decorationBuilder = decoration;
  final TextStyle style;
  final EntityDecorationBuilder? decorationBuilder;

  @override
  EntityDecoration? decoration(Entity entity, RichComposerTheme theme) =>
      decorationBuilder?.call(entity, theme);

  @override
  TextStyle apply(TextStyle base, Entity entity, RichComposerTheme theme) {
    final decoration = style.decoration;
    final merged = base.merge(style);
    if (decoration == null || decoration == TextDecoration.none) return merged;
    return SpanStyler.combineDecoration(
      merged.copyWith(decoration: base.decoration),
      decoration,
    );
  }
}

class _BuilderStyler extends SpanStyler {
  const _BuilderStyler(this.builder, {EntityDecorationBuilder? decoration})
    : decorationBuilder = decoration;
  final TextStyle Function(TextStyle, Entity, RichComposerTheme) builder;
  final EntityDecorationBuilder? decorationBuilder;

  @override
  EntityDecoration? decoration(Entity entity, RichComposerTheme theme) =>
      decorationBuilder?.call(entity, theme);

  @override
  TextStyle apply(TextStyle base, Entity entity, RichComposerTheme theme) =>
      builder(base, entity, theme);
}

/// Builds the decoration of one entity.
typedef EntityDecorationBuilder = EntityDecoration? Function(
  Entity entity,
  RichComposerTheme theme,
);

/// A background painted behind an entity.
///
/// ```dart
/// SpanStyler.style(
///   const TextStyle(fontWeight: FontWeight.w600),
///   decoration: (entity, theme) => EntityDecoration(
///     color: theme.accentColor.withValues(alpha: 0.12),
///     radius: 999,
///   ),
/// );
/// ```
class EntityDecoration {
  /// A rounded background that hugs the text, line by line.
  ///
  /// With [reserveSpace] the line is widened by the horizontal [padding], so
  /// the shape has room of its own and does not touch the text beside it.
  const EntityDecoration({
    this.color,
    this.radius = 4,
    this.padding = const EdgeInsets.symmetric(horizontal: 2),
    this.reserveSpace = false,
  }) : fullWidth = false,
       hugContent = false,
       barColor = null,
       barWidth = 0;

  /// A panel from the first line of the entity to its last, with an optional
  /// bar on the leading edge. It spans the width of the field, or with
  /// [hugContent] ends where the longest line of the entity does.
  const EntityDecoration.block({
    this.color,
    this.barColor,
    this.barWidth = 3,
    this.radius = 6,
    this.padding = const EdgeInsets.symmetric(horizontal: 8),
    this.hugContent = false,
  }) : fullWidth = true,
       reserveSpace = false;

  /// The fill colour, or null for none.
  final Color? color;

  /// Corner radius.
  final double radius;

  /// How far the shape extends beyond the text.
  final EdgeInsets padding;

  /// Whether the text beside an inline shape moves aside by the horizontal
  /// [padding]. Without it the shape extends over its neighbours.
  ///
  /// The room is letter spacing on the characters at the two edges; no
  /// character is added to the text.
  final bool reserveSpace;

  /// Whether the shape is a panel over whole lines rather than a background
  /// behind the text.
  final bool fullWidth;

  /// Whether a panel is only as wide as the longest line of the entity. The
  /// leading edge stays at the edge of the field.
  final bool hugContent;

  /// Colour of the bar on the leading edge of a block.
  final Color? barColor;

  /// Width of the bar.
  final double barWidth;

  @override
  bool operator ==(Object other) =>
      other is EntityDecoration &&
      other.color == color &&
      other.radius == radius &&
      other.padding == padding &&
      other.reserveSpace == reserveSpace &&
      other.fullWidth == fullWidth &&
      other.hugContent == hugContent &&
      other.barColor == barColor &&
      other.barWidth == barWidth;

  @override
  int get hashCode => Object.hash(
    color,
    radius,
    padding,
    reserveSpace,
    fullWidth,
    hugContent,
    barColor,
    barWidth,
  );
}

/// Looks up how to render entity types. Implemented by the controller's
/// feature registry.
abstract class StylerLookup {
  /// The styler for [typeId], or null to render it as plain text.
  SpanStyler? stylerOf(String typeId);

  /// Sort key that fixes the order in which overlapping entities are folded:
  /// blocks first, then styles in registration order, then tokens.
  int priorityOf(String typeId);
}

/// Builds the styled span tree for [value].
///
/// The tree contains exactly the characters of the text, in order, which is
/// what lets a stock text field keep its caret, selection and IME handling.
/// Entities without a registered styler render as plain text. [composing] is
/// underlined, [highlight] is drawn like an inactive selection and [trigger]
/// (the text a suggestion pick will replace) in a faded accent colour.
///
/// With [decorationFallback] an inline [EntityDecoration] becomes a plain
/// text background; pass false when `RichDecorations` paints them. Only then
/// is the room of [EntityDecoration.reserveSpace] made.
TextSpan buildRichSpan({
  required RichValue value,
  required StylerLookup stylers,
  required RichComposerTheme theme,
  TextStyle? style,
  TextRange composing = TextRange.empty,
  TextRange highlight = TextRange.empty,
  TextRange trigger = TextRange.empty,
  List<Entity> extra = const [],
  bool decorationFallback = true,
}) {
  final text = value.text;
  final base = style ?? const TextStyle();
  final hasComposing =
      composing.isValid &&
      !composing.isCollapsed &&
      composing.end <= text.length;

  final entities = <Entity>[
    for (final e in value.entities)
      if (stylers.stylerOf(e.type) != null) e,
    for (final e in extra)
      if (stylers.stylerOf(e.type) != null) e,
  ];
  final hasHighlight =
      highlight.isValid &&
      !highlight.isCollapsed &&
      highlight.end <= text.length;
  final hasTrigger =
      trigger.isValid && !trigger.isCollapsed && trigger.end <= text.length;
  if (entities.isEmpty && !hasComposing && !hasHighlight && !hasTrigger) {
    return TextSpan(text: text, style: style);
  }
  if (extra.isNotEmpty) entities.sort(Entity.compare);

  final cuts = <int>{0, text.length};
  for (final e in entities) {
    cuts
      ..add(e.start)
      ..add(e.end);
  }
  if (hasComposing) {
    cuts
      ..add(composing.start)
      ..add(composing.end);
  }
  if (hasTrigger) {
    cuts
      ..add(trigger.start)
      ..add(trigger.end);
  }
  if (hasHighlight) {
    cuts
      ..add(highlight.start)
      ..add(highlight.end);
  }
  // Room beside inline decorations, keyed by the offset where the widened
  // character ends.
  final spacing = <int, double>{};
  if (!decorationFallback) {
    for (final e in entities) {
      final decoration = theme.decorationOf(e, stylers.stylerOf(e.type));
      if (decoration == null ||
          decoration.fullWidth ||
          !decoration.reserveSpace) {
        continue;
      }
      void widen(int end, double by) {
        if (by <= 0 || end <= 0 || text.codeUnitAt(end - 1) == 0x0A) return;
        cuts.add(graphemeBoundaryBefore(text, end - 1));
        spacing[end] = (spacing[end] ?? 0) + by;
      }

      // Letter spacing follows its character, so the leading room belongs
      // to the character before the entity.
      widen(e.start, decoration.padding.left);
      widen(e.end, decoration.padding.right);
    }
  }
  final offsets = cuts.toList()..sort();

  final children = <TextSpan>[];
  final active = <Entity>[];
  var next = 0;
  for (var i = 0; i + 1 < offsets.length; i++) {
    final from = offsets[i];
    final to = offsets[i + 1];
    active.removeWhere((e) => e.end <= from);
    while (next < entities.length && entities[next].start <= from) {
      if (entities[next].end > from) active.add(entities[next]);
      next++;
    }

    var segment = base;
    String? label;
    if (active.isNotEmpty) {
      final ordered = active.length == 1
          ? active
          : (active.toList()..sort(
              (a, b) => stylers
                  .priorityOf(a.type)
                  .compareTo(stylers.priorityOf(b.type)),
            ));
      for (final e in ordered) {
        final styler = stylers.stylerOf(e.type)!;
        segment = styler.apply(segment, e, theme);
        if (decorationFallback) {
          final decoration = theme.decorationOf(e, styler);
          if (decoration != null &&
              !decoration.fullWidth &&
              decoration.color != null) {
            segment = segment.copyWith(backgroundColor: decoration.color);
          }
        }
        final override = theme.typeStyles[e.type];
        if (override != null) segment = segment.merge(override);
        if (e.start == from && e.end == to) {
          label ??= stylers.stylerOf(e.type)!.semanticsLabel(e);
        }
      }
    }
    final extra = spacing[to];
    if (extra != null) {
      segment = segment.copyWith(
        letterSpacing: (segment.letterSpacing ?? 0) + extra,
      );
    }
    if (hasTrigger && from >= trigger.start && to <= trigger.end) {
      segment = segment.copyWith(
        color: theme.accentColor.withValues(alpha: 0.7),
      );
    }
    if (hasComposing && from >= composing.start && to <= composing.end) {
      segment = SpanStyler.combineDecoration(segment, TextDecoration.underline);
    }
    if (hasHighlight && from >= highlight.start && to <= highlight.end) {
      segment = segment.copyWith(backgroundColor: theme.inactiveSelectionColor);
    }
    children.add(
      TextSpan(
        text: text.substring(from, to),
        style: identical(segment, base) ? null : segment,
        semanticsLabel: label,
      ),
    );
  }
  return TextSpan(style: style, children: children);
}
