import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../controller.dart';
import '../feature.dart';

/// Connects keyboard shortcuts and undo/redo to a [RichComposerController].
///
/// `RichComposer` includes this. Use it directly when you build your own
/// field around a stock [TextField]:
///
/// ```dart
/// RichComposerShortcuts(
///   controller: controller,
///   child: TextField(controller: controller, maxLines: null),
/// );
/// ```
///
/// It also routes the platform's undo and redo to the controller, whose
/// history restores entities; the text field's built-in history restores
/// text only.
class RichComposerShortcuts extends StatelessWidget {
  /// Creates the wrapper.
  const RichComposerShortcuts({
    super.key,
    required this.controller,
    required this.child,
    this.shortcuts,
    this.extraShortcuts = const {},
    this.richClipboard = true,
  });

  /// The controller that commands act on.
  final RichComposerController controller;

  /// The subtree that contains the text field.
  final Widget child;

  /// Replaces the bindings registered by the controller's features. Start
  /// from `controller.registry.shortcuts` to remove or remap single entries:
  ///
  /// ```dart
  /// shortcuts: Map.of(controller.registry.shortcuts)
  ///   ..removeWhere((key, command) => command.id == TypeIds.underline),
  /// ```
  final Map<ComposerShortcut, ComposerCommand>? shortcuts;

  /// Bindings added on top of [shortcuts].
  final Map<ComposerShortcut, ComposerCommand> extraShortcuts;

  /// Whether copy, cut and paste from the keyboard go through the
  /// controller, so that formatting survives a copy and paste inside the
  /// app.
  final bool richClipboard;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Features can change on a live controller.
      listenable: controller,
      builder: (context, child) {
        final platform = defaultTargetPlatform;
        final bindings = {
          ...shortcuts ?? controller.registry.shortcuts,
          ...extraShortcuts,
        };
        return Actions(
          actions: {
            ComposerCommandIntent: _CommandAction(controller),
            UndoTextIntent: CallbackAction<UndoTextIntent>(
              onInvoke: (_) => controller.undo(),
            ),
            RedoTextIntent: CallbackAction<RedoTextIntent>(
              onInvoke: (_) => controller.redo(),
            ),
            if (richClipboard) ...{
              CopySelectionTextIntent: _CopyAction(controller),
              PasteTextIntent: _PasteAction(controller),
            },
          },
          child: Shortcuts(
            shortcuts: {
              for (final entry in bindings.entries)
                if (entry.key.appliesTo(platform))
                  entry.key.toActivator(platform): ComposerCommandIntent(
                    entry.value,
                  ),
            },
            child: child!,
          ),
        );
      },
      child: child,
    );
  }
}

class _CommandAction extends Action<ComposerCommandIntent> {
  _CommandAction(this.controller);

  final RichComposerController controller;

  @override
  bool isEnabled(ComposerCommandIntent intent) =>
      intent.command.isEnabled?.call(controller) ?? true;

  @override
  Object? invoke(ComposerCommandIntent intent) {
    intent.command.run(controller);
    return null;
  }
}

/// The field that currently has the focus, when it edits [controller].
EditableTextState? _focusedField(RichComposerController controller) {
  final context = primaryFocus?.context;
  if (context == null) return null;
  final state = context.findAncestorStateOfType<EditableTextState>();
  return state != null && identical(state.widget.controller, controller)
      ? state
      : null;
}

void _afterClipboardEdit(RichComposerController controller) {
  final field = _focusedField(controller);
  if (field == null || !field.mounted) return;
  field.hideToolbar();
  if (controller.selection.isValid) {
    field.bringIntoView(controller.selection.extent);
  }
}

class _CopyAction extends Action<CopySelectionTextIntent> {
  _CopyAction(this.controller);

  final RichComposerController controller;

  @override
  bool isEnabled(CopySelectionTextIntent intent) {
    final s = controller.selection;
    return s.isValid && !s.isCollapsed;
  }

  @override
  Object? invoke(CopySelectionTextIntent intent) {
    final field = _focusedField(controller);
    if (field != null && field.widget.obscureText) return null;
    final readOnly = field?.widget.readOnly ?? false;
    if (intent.collapseSelection && !readOnly) {
      controller.cut().then((_) => _afterClipboardEdit(controller));
    } else {
      controller.copy();
    }
    return null;
  }
}

class _PasteAction extends Action<PasteTextIntent> {
  _PasteAction(this.controller);

  final RichComposerController controller;

  @override
  Object? invoke(PasteTextIntent intent) {
    if (_focusedField(controller)?.widget.readOnly ?? false) return null;
    controller.paste().then((_) => _afterClipboardEdit(controller));
    return null;
  }
}
