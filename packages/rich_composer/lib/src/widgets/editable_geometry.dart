import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The field that currently has the focus, when it edits [controller].
EditableTextState? focusedFieldOf(TextEditingController controller) {
  final context = primaryFocus?.context;
  if (context == null) return null;
  final state = context.findAncestorStateOfType<EditableTextState>();
  return state != null && identical(state.widget.controller, controller)
      ? state
      : null;
}

/// Finds the render object of the text field below [context], or null.
RenderEditable? findRenderEditable(BuildContext context) {
  RenderEditable? found;
  void visit(Element element) {
    if (found != null) return;
    if (element is StatefulElement && element.state is EditableTextState) {
      found = (element.state as EditableTextState).renderEditable;
      return;
    }
    element.visitChildren(visit);
  }

  (context as Element).visitChildren(visit);
  return found;
}

/// The bounding box of the text [range] of the field below [context], in the
/// coordinates of the nearest [Overlay]. A collapsed range gives the caret
/// rectangle. Returns null when the range is not laid out or not visible.
Rect? textRangeRectInOverlay(BuildContext context, TextRange range) {
  final editable = findRenderEditable(context);
  final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
  if (editable == null || !editable.attached || overlay is! RenderBox) {
    return null;
  }
  final length = editable.text?.toPlainText().length ?? 0;
  if (!range.isValid || range.end > length) return null;

  Rect rect;
  if (range.isCollapsed) {
    rect = editable.getLocalRectForCaret(TextPosition(offset: range.start));
  } else {
    final boxes = editable.getBoxesForSelection(
      TextSelection(baseOffset: range.start, extentOffset: range.end),
    );
    if (boxes.isEmpty) return null;
    rect = boxes.first.toRect();
    for (final box in boxes.skip(1)) {
      rect = rect.expandToInclude(box.toRect());
    }
  }
  final bounds = Offset.zero & editable.size;
  if (!rect.overlaps(bounds) && !range.isCollapsed) return null;
  final visible = range.isCollapsed ? rect : rect.intersect(bounds);
  return MatrixUtils.transformRect(editable.getTransformTo(overlay), visible);
}
