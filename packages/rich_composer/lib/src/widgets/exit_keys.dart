import 'package:flutter/services.dart';

import '../controller.dart';
import '../feature.dart';
import 'editable_geometry.dart';

/// The keys that leave a block or a style at the edge of the text: the
/// arrow keys, and Backspace where there is nothing left to delete.
///
/// Each command is enabled only where the key would otherwise do nothing
/// useful: on the last (or first) line of the field, inside something that
/// reaches the end (or start) of the text. Everywhere else the key goes on
/// to the text field.
Map<ComposerShortcut, ComposerCommand> exitKeyBindings() => {
  const ComposerShortcut(LogicalKeyboardKey.arrowDown): exitCommand(
    forward: true,
    vertical: true,
  ),
  const ComposerShortcut(LogicalKeyboardKey.arrowRight): exitCommand(
    forward: true,
    vertical: false,
  ),
  const ComposerShortcut(LogicalKeyboardKey.arrowUp): exitCommand(
    forward: false,
    vertical: true,
  ),
  const ComposerShortcut(LogicalKeyboardKey.arrowLeft): exitCommand(
    forward: false,
    vertical: false,
  ),
  const ComposerShortcut(LogicalKeyboardKey.backspace): ComposerCommand(
    id: 'exit.dropPending',
    isEnabled: (c) => c.canDropPending,
    run: (c) => c.dropPending(),
  ),
};

/// The command behind one arrow key of [exitKeyBindings].
ComposerCommand exitCommand({required bool forward, required bool vertical}) {
  return ComposerCommand(
    id: 'exit.${forward ? 'forward' : 'backward'}.${vertical ? 'line' : 'char'}',
    isEnabled: (c) {
      if (!(forward ? c.canExitForward : c.canExitBackward)) return false;
      final edge = forward ? c.text.length : 0;
      final caret = c.selection.start;
      if (!vertical) return caret == edge;
      return caret == edge || _sameVisualLine(c, caret, edge);
    },
    run: (c) {
      if (!(forward ? c.exitForward() : c.exitBackward())) return;
      final field = focusedFieldOf(c);
      if (field != null && field.mounted && c.selection.isValid) {
        field.bringIntoView(c.selection.extent);
      }
    },
  );
}

/// Whether offsets [a] and [b] are on one line as the field wraps the text.
/// Without a field on screen the answer is yes: the controller has already
/// checked the line breaks.
bool _sameVisualLine(RichComposerController controller, int a, int b) {
  final field = focusedFieldOf(controller);
  if (field == null || !field.mounted) return true;
  final editable = field.renderEditable;
  if (!editable.attached || !editable.hasSize) return true;
  final length = editable.text?.toPlainText().length ?? 0;
  if (a > length || b > length) return true;
  final first = editable.getLocalRectForCaret(TextPosition(offset: a));
  final second = editable.getLocalRectForCaret(TextPosition(offset: b));
  return (first.center.dy - second.center.dy).abs() < first.height / 2;
}
