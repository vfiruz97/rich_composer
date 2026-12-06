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
  const factory SpanStyler.style(TextStyle style) = _FixedStyler;

  /// A styler computed from the entity and the theme.
  const factory SpanStyler.build(
    TextStyle Function(TextStyle base, Entity entity, RichComposerTheme theme)
    builder,
  ) = _BuilderStyler;

  /// Returns [base] with this entity's styling applied.
  ///
  /// Use [combineDecoration] instead of setting [TextStyle.decoration]
  /// directly, so underline and strikethrough can coexist.
  TextStyle apply(TextStyle base, Entity entity, RichComposerTheme theme);

  /// What a screen reader says for the entity instead of its raw text, or
  /// null to read the text. Tokens use it, for example `mention Ann`.
  String? semanticsLabel(Entity entity) => null;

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
  const _FixedStyler(this.style);
  final TextStyle style;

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
  const _BuilderStyler(this.builder);
  final TextStyle Function(TextStyle, Entity, RichComposerTheme) builder;

  @override
  TextStyle apply(TextStyle base, Entity entity, RichComposerTheme theme) =>
      builder(base, entity, theme);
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
TextSpan buildRichSpan({
  required RichValue value,
  required StylerLookup stylers,
  required RichComposerTheme theme,
  TextStyle? style,
  TextRange composing = TextRange.empty,
  TextRange highlight = TextRange.empty,
  TextRange trigger = TextRange.empty,
  List<Entity> extra = const [],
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
        segment = stylers.stylerOf(e.type)!.apply(segment, e, theme);
        final override = theme.typeStyles[e.type];
        if (override != null) segment = segment.merge(override);
        if (e.start == from && e.end == to) {
          label ??= stylers.stylerOf(e.type)!.semanticsLabel(e);
        }
      }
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
