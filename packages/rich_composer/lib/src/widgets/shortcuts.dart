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
