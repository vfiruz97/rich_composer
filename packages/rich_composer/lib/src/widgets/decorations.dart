import 'package:flutter/widgets.dart';

import '../controller.dart';
import '../span_builder.dart';
import '../theme.dart';
import 'editable_geometry.dart';

/// Paints the entity backgrounds of the text field in [child]: rounded
/// monospace and spoiler backgrounds, token pills, the quote bar and block
/// panels.
///
/// `RichComposer` includes this. Wrap your own field with it to get the same
/// drawing; without it inline backgrounds are plain rectangles and blocks
/// have no panel.
///
/// ```dart
/// RichDecorations(
///   controller: controller,
///   child: TextField(controller: controller, maxLines: null),
/// );
/// ```
///
/// The shapes are drawn over the field with translucent colours, so they
/// show with any [InputDecoration], filled or not.
class RichDecorations extends StatefulWidget {
  /// Creates the layer.
  const RichDecorations({
    super.key,
    required this.controller,
    required this.child,
  });

  /// The controller of the field in [child].
  final RichComposerController controller;

  /// The subtree that contains the text field.
  final Widget child;

  @override
  State<RichDecorations> createState() => _RichDecorationsState();
}

class _RichDecorationsState extends State<RichDecorations> {
  final ValueNotifier<int> _scrolled = ValueNotifier<int>(0);
  final GlobalKey _paintKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.controller.attachDecorations();
  }

  @override
  void didUpdateWidget(RichDecorations oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.detachDecorations();
      widget.controller.attachDecorations();
    }
  }

  @override
  void dispose() {
    widget.controller.detachDecorations();
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _scrolled.value++;
        return false;
      },
      child: CustomPaint(
        key: _paintKey,
        foregroundPainter: _DecorationPainter(
          controller: widget.controller,
          theme: RichComposerTheme.of(context),
          direction: Directionality.of(context),
          paintKey: _paintKey,
          repaint: Listenable.merge([widget.controller, _scrolled]),
        ),
        child: widget.child,
      ),
    );
  }
}

class _DecorationPainter extends CustomPainter {
  _DecorationPainter({
    required this.controller,
    required this.theme,
    required this.direction,
    required this.paintKey,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final RichComposerController controller;
  final RichComposerTheme theme;
  final TextDirection direction;
  final GlobalKey paintKey;

  @override
  void paint(Canvas canvas, Size size) {
    final context = paintKey.currentContext;
    if (context == null) return;
    final value = controller.valueWithDetected;
    if (value.entities.isEmpty) return;
    final box = context.findRenderObject();
    final editable = findRenderEditable(context);
    if (box is! RenderBox ||
        editable == null ||
        !editable.attached ||
        !editable.hasSize) {
      return;
    }
    // The field may not have laid out the newest text yet.
    final length = editable.text?.toPlainText().length ?? 0;
    final origin = MatrixUtils.transformPoint(
      editable.getTransformTo(box),
      Offset.zero,
    );
    final field = origin & editable.size;

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, field.top, size.width, field.bottom));
    final registry = controller.registry;
    final fill = Paint();
    for (final entity in value.entities) {
      if (entity.end > length) continue;
      final decoration = registry
          .stylerOf(entity.type)
          ?.decoration(entity, theme);
      if (decoration == null) continue;
      final boxes = editable.getBoxesForSelection(
        TextSelection(baseOffset: entity.start, extentOffset: entity.end),
      );
      if (boxes.isEmpty) continue;
      if (decoration.fullWidth) {
        _paintBlock(canvas, decoration, boxes, field, size, fill);
      } else {
        _paintInline(canvas, decoration, boxes, origin, fill);
      }
    }
    canvas.restore();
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
    for (final line in lines) {
      if (line.width <= 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          decoration.padding.inflateRect(line).shift(origin),
          radius,
        ),
        fill,
      );
    }
  }

  void _paintBlock(
    Canvas canvas,
    EntityDecoration decoration,
    List<TextBox> boxes,
    Rect field,
    Size bounds,
    Paint fill,
  ) {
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
    // The panel extends into the field's content padding. Where there is
    // none it stays inside the layer instead of being cut off.
    var left = field.left;
    var right = field.right;
    if (decoration.hugContent) {
      // The leading edge, where the bar is, stays at the edge of the field.
      if (direction == TextDirection.rtl) {
        left = field.left + textLeft;
      } else {
        right = (field.left + textRight).clamp(field.left, field.right);
      }
    }
    final rect = Rect.fromLTRB(
      (left - decoration.padding.left).clamp(0, bounds.width),
      field.top + top,
      (right + decoration.padding.right).clamp(0, bounds.width),
      field.top + bottom,
    );
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(decoration.radius),
    );
    final color = decoration.color;
    if (color != null) {
      fill.color = color;
      canvas.drawRRect(shape, fill);
    }
    final barColor = decoration.barColor;
    if (barColor != null && decoration.barWidth > 0) {
      fill.color = barColor;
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
      canvas.drawRect(bar, fill);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DecorationPainter oldDelegate) =>
      oldDelegate.theme != theme ||
      oldDelegate.direction != direction ||
      !identical(oldDelegate.controller, controller);
}
