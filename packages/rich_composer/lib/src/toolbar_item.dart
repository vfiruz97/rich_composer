import 'package:flutter/widgets.dart';

import 'controller.dart';

/// What a toolbar panel can see and do. See [ToolbarItem.panelBuilder].
class ToolbarPanelScope {
  /// Creates a scope.
  const ToolbarPanelScope({
    required this.controller,
    required this.range,
    required this.close,
  });

  /// The composer's controller.
  final RichComposerController controller;

  /// The selection the panel was opened for. It stays highlighted while the
  /// panel has the focus.
  final TextRange range;

  /// Closes the panel and returns focus to the composer.
  ///
  /// By default the original selection is restored; pass [selection] to put
  /// the caret somewhere else, for example after a new link.
  final void Function({TextSelection? selection}) close;
}

/// One button of the selection toolbar, contributed by a feature.
///
/// ```dart
/// registry.toolbarItem(const ToolbarItem.toggle(
///   typeId: 'acme.highlight',
///   icon: Icons.highlight,
///   label: 'Highlight',
///   order: 70,
/// ));
/// ```
@immutable
class ToolbarItem {
  /// Creates an item. Give [typeId] for a style toggle, [onPressed] for a
  /// plain action, or [panelBuilder] for an action that needs more input.
  const ToolbarItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.order,
    this.typeId,
    this.onPressed,
    this.panelBuilder,
    this.state,
  });

  /// A button that toggles the style [typeId] and shows its state.
  const ToolbarItem.toggle({
    required String this.typeId,
    required this.icon,
    required this.label,
    required this.order,
  }) : id = typeId,
       onPressed = null,
       panelBuilder = null,
       state = null;

  /// Unique id. By convention the id of the command the button runs, which
  /// lets the tooltip show that command's shortcut.
  final String id;

  /// The button's icon.
  final IconData icon;

  /// Tooltip and accessibility label.
  final String label;

  /// Position in the toolbar. Items in different hundreds are separated by a
  /// divider: 0-99 inline styles, 100-199 links, 200-299 blocks, 900+ other.
  final int order;

  /// The entity type the button toggles and reflects, if any.
  final String? typeId;

  /// Runs when the button is pressed. Defaults to toggling [typeId].
  final void Function(RichComposerController controller)? onPressed;

  /// Builds a panel that replaces the buttons while this item is active, for
  /// actions that need input such as a URL.
  final Widget Function(BuildContext context, ToolbarPanelScope scope)?
  panelBuilder;

  /// Overrides how the button's state is computed. Defaults to the state of
  /// [typeId], or [StyleState.off] without one.
  final StyleState Function(RichComposerController controller)? state;

  /// The button's state for the current selection.
  StyleState stateFor(RichComposerController controller) =>
      state?.call(controller) ??
      (typeId == null ? StyleState.off : controller.stateOf(typeId!));

  /// Performs the button's action.
  void activate(RichComposerController controller) {
    if (panelBuilder != null) {
      controller.toolbarPanel.value = id;
    } else if (onPressed != null) {
      onPressed!(controller);
    } else if (typeId != null) {
      controller.toggle(typeId!);
    }
  }

  /// Returns a copy with a different look or position.
  ToolbarItem copyWith({IconData? icon, String? label, int? order}) =>
      ToolbarItem(
        id: id,
        icon: icon ?? this.icon,
        label: label ?? this.label,
        order: order ?? this.order,
        typeId: typeId,
        onPressed: onPressed,
        panelBuilder: panelBuilder,
        state: state,
      );
}
