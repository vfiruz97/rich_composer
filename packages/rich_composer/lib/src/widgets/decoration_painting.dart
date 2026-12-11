import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../span_builder.dart';
import '../theme.dart';

/// Paints the [EntityDecoration]s of [value] for text laid out in [area].
///
/// [boxesFor] returns the boxes of a text range relative to the top left of
/// [area], and [lineAt] the vertical extent of the line a caret at an
/// offset is on, which locates lines that are empty. Block panels extend beyond [area] by their padding, as far as
/// [bounds] allows.
void paintEntityDecorations(
  Canvas canvas, {
  required RichValue value,
  required StylerLookup stylers,
  required RichComposerTheme theme,
  required TextDirection direction,
  required Rect area,
  required Size bounds,
  required List<TextBox> Function(int start, int end) boxesFor,
  required (double top, double bottom) Function(int offset) lineAt,
}) {
  final text = value.text;
  final fill = Paint();
  for (final entity in value.entities) {
    final decoration = theme.decorationOf(
      entity,
      stylers.stylerOf(entity.type),
    );
    if (decoration == null) continue;
    final boxes = boxesFor(entity.start, entity.end);
    if (boxes.isEmpty) continue;
    if (decoration.fullWidth) {
      var top = boxes.first.top;
      var bottom = boxes.first.bottom;
      var textLeft = boxes.first.left;
      var textRight = boxes.first.right;
      for (final b in boxes) {
        if (b.top < top) top = b.top;
        if (b.bottom > bottom) bottom = b.bottom;
        if (b.left < textLeft) textLeft = b.left;
        if (b.right > textRight) textRight = b.right;
      }
      // An empty first or last line of a block has no box of its own.
      if (text.codeUnitAt(entity.start) == 0x0A) {
        final (lineTop, _) = lineAt(entity.start);
        if (lineTop < top) top = lineTop;
      }
      if (text.codeUnitAt(entity.end - 1) == 0x0A) {
        final (_, lineBottom) = lineAt(entity.end);
        if (lineBottom > bottom) bottom = lineBottom;
      }
      paintBlockDecoration(
        canvas,
        decoration,
        direction: direction,
        area: area,
        bounds: bounds,
        top: top,
        bottom: bottom,
        textLeft: textLeft,
        textRight: textRight,
        fill: fill,
      );
    } else {
      _paintInline(canvas, decoration, boxes, area.topLeft, fill);
    }
  }
}

void _paintInline(
  Canvas canvas,
  EntityDecoration decoration,
  List<TextBox> boxes,
  Offset origin,
  Paint fill,
) {
  final color = decoration.color;
  if (color == null) return;
  fill.color = color;
  // One shape per line: boxes on the same line are joined.
  final lines = <Rect>[];
  for (final b in boxes) {
    final rect = b.toRect();
    if (lines.isNotEmpty &&
        (lines.last.top - rect.top).abs() < 1 &&
        rect.left <= lines.last.right + 1) {
      lines[lines.length - 1] = lines.last.expandToInclude(rect);
    } else {
      lines.add(rect);
    }
  }
  final radius = Radius.circular(decoration.radius);
  final padding = decoration.padding;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.width <= 0) continue;
    // With reserved space the room after the last character is part of its
    // box already.
    final trailing = decoration.reserveSpace && i == lines.length - 1
        ? 0.0
        : padding.right;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          line.left - padding.left,
          line.top - padding.top,
          line.right + trailing,
          line.bottom + padding.bottom,
        ).shift(origin),
        radius,
      ),
      fill,
    );
  }
}

/// Paints one block panel over the lines from [top] to [bottom], which are
/// relative to [area] like [textLeft] and [textRight], the horizontal extent
/// of the block's text.
void paintBlockDecoration(
  Canvas canvas,
  EntityDecoration decoration, {
  required TextDirection direction,
  required Rect area,
  required Size bounds,
  required double top,
  required double bottom,
  required double textLeft,
  required double textRight,
  Paint? fill,
}) {
  final paint = fill ?? Paint();
  // The panel extends into the padding around the text. Where there is
  // none it stays inside the layer instead of being cut off.
  var left = area.left;
  var right = area.right;
  if (decoration.hugContent) {
    // The leading edge, where the bar is, stays at the edge of the text
    // area.
    if (direction == TextDirection.rtl) {
      left = (area.left + textLeft).clamp(area.left, area.right);
    } else {
      right = (area.left + textRight).clamp(area.left, area.right);
    }
  }
  final rect = Rect.fromLTRB(
    (left - decoration.padding.left).clamp(0, bounds.width),
    area.top + top,
    (right + decoration.padding.right).clamp(0, bounds.width),
    area.top + bottom,
  );
  final shape = RRect.fromRectAndRadius(
    rect,
    Radius.circular(decoration.radius),
  );
  final color = decoration.color;
  if (color != null) {
    paint.color = color;
    canvas.drawRRect(shape, paint);
  }
  final barColor = decoration.barColor;
  if (barColor != null && decoration.barWidth > 0) {
    paint.color = barColor;
    final bar = direction == TextDirection.rtl
        ? Rect.fromLTRB(
            rect.right - decoration.barWidth,
            rect.top,
            rect.right,
            rect.bottom,
          )
        : Rect.fromLTRB(
            rect.left,
            rect.top,
            rect.left + decoration.barWidth,
            rect.bottom,
          );
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(bar, paint);
    canvas.restore();
  }
}
