import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../controller.dart';
import '../theme.dart';
import 'decoration_painting.dart';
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
/// By default the shapes are drawn over the field, so they show on a filled
/// [InputDecoration]; give them translucent colours then, or they hide the
/// text. With [paintBehindText] they are drawn behind the text, which suits
/// a field with no fill and lets opaque colours be used.
class RichDecorations extends StatefulWidget {
  /// Creates the layer.
  const RichDecorations({
    super.key,
    required this.controller,
    required this.child,
    this.paintBehindText = false,
  });

  /// The controller of the field in [child].
  final RichComposerController controller;

  /// The subtree that contains the text field.
  final Widget child;

  /// Whether the shapes are drawn behind [child] instead of over it.
  ///
  /// Behind, a filled field's background would cover them. `RichComposer`
  /// sets this when its field has no fill.
  final bool paintBehindText;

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
    final painter = _DecorationPainter(
      controller: widget.controller,
      theme: RichComposerTheme.of(context),
      direction: Directionality.of(context),
      paintKey: _paintKey,
      repaint: Listenable.merge([widget.controller, _scrolled]),
    );
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _scrolled.value++;
        return false;
      },
      child: CustomPaint(
        key: _paintKey,
        painter: widget.paintBehindText ? painter : null,
        foregroundPainter: widget.paintBehindText ? null : painter,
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
    if (value.entities.isEmpty && controller.pendingBlocks.isEmpty) return;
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
    paintEntityDecorations(
      canvas,
      value: value,
      stylers: controller.registry,
      theme: theme,
      direction: direction,
      area: field,
      bounds: size,
      boxesFor: (start, end) => end > length
          ? const []
          : editable.getBoxesForSelection(
              TextSelection(baseOffset: start, extentOffset: end),
            ),
      lineAt: (offset) => _lineAt(editable, offset),
    );
    _paintPendingBlocks(canvas, editable, field, size, length);
    canvas.restore();
  }

  /// The vertical extent of the line the caret would be on at [offset].
  static (double, double) _lineAt(RenderEditable editable, int offset) {
    final caret = editable.getLocalRectForCaret(TextPosition(offset: offset));
    final height = editable.preferredLineHeight;
    final top = caret.center.dy - height / 2;
    return (top, top + height);
  }

  /// A block toggled on an empty line has no entity yet. Its panel is drawn
  /// on the caret's line, so the user sees what the next character starts.
  void _paintPendingBlocks(
    Canvas canvas,
    RenderEditable editable,
    Rect field,
    Size size,
    int length,
  ) {
    final pending = controller.pendingBlocks;
    if (pending.isEmpty) return;
    final caret = controller.selection.start;
    if (caret < 0 || caret > length) return;
    final (top, bottom) = _lineAt(editable, caret);
    final registry = controller.registry;
    for (final entry in pending.entries) {
      final decoration = theme.decorationOf(
        Entity(entry.key, caret, caret, entry.value),
        registry.stylerOf(entry.key),
      );
      if (decoration == null || !decoration.fullWidth) continue;
      paintBlockDecoration(
        canvas,
        decoration,
        direction: direction,
        area: field,
        bounds: size,
        top: top,
        bottom: bottom,
        textLeft: direction == TextDirection.rtl ? field.width : 0,
        textRight: direction == TextDirection.rtl ? field.width : 0,
      );
    }
  }

  @override
  bool shouldRepaint(_DecorationPainter oldDelegate) =>
      oldDelegate.theme != theme ||
      oldDelegate.direction != direction ||
      !identical(oldDelegate.controller, controller);
}
