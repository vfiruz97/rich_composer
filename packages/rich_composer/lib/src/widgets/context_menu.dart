import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../toolbar_item.dart';

/// The platform text selection menu (Cut, Copy, Paste and so on) with an
/// extra Format entry that opens the composer's formatting actions.
///
/// `RichComposer` uses it by default. With your own text field:
///
/// ```dart
/// TextField(
///   controller: controller,
///   contextMenuBuilder: (context, editableTextState) => RichContextMenu(
///     controller: controller,
///     editableTextState: editableTextState,
///   ),
/// );
/// ```
class RichContextMenu extends StatefulWidget {
  /// Creates the menu.
  const RichContextMenu({
    super.key,
    required this.controller,
    required this.editableTextState,
    this.items,
    this.formatLabel = 'Format',
    this.backLabel = 'Back',
  });

  /// The composer's controller.
  final RichComposerController controller;

  /// The state of the field that opened the menu.
  final EditableTextState editableTextState;

  /// The formatting actions. Defaults to the registered toolbar items.
  final List<ToolbarItem>? items;

  /// Label of the entry that opens the formatting actions.
  final String formatLabel;

  /// Label of the entry that returns to the standard actions.
  final String backLabel;

  @override
  State<RichContextMenu> createState() => _RichContextMenuState();
}

class _RichContextMenuState extends State<RichContextMenu> {
  bool _formatting = false;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final state = widget.editableTextState;
    final items = widget.items ?? controller.registry.toolbarItems;
    final selection = controller.selection;
    final canFormat =
        items.isNotEmpty &&
        selection.isValid &&
        !selection.isCollapsed &&
        !state.widget.readOnly;

    final List<ContextMenuButtonItem> buttons;
    if (_formatting && canFormat) {
      buttons = [
        ContextMenuButtonItem(
          label: widget.backLabel,
          onPressed: () => setState(() => _formatting = false),
        ),
        for (final item in items)
          if (item.stateFor(controller) case final itemState
              when itemState != StyleState.disabled)
            ContextMenuButtonItem(
              label: itemState == StyleState.on
                  ? '✓ ${item.label}'
                  : item.label,
              onPressed: () {
                item.activate(controller);
                if (item.panelBuilder != null) {
                  state.hideToolbar();
                } else {
                  setState(() {});
                }
              },
            ),
      ];
    } else {
      buttons = [
        ...state.contextMenuButtonItems,
        if (canFormat)
          ContextMenuButtonItem(
            label: widget.formatLabel,
            onPressed: () => setState(() => _formatting = true),
          ),
      ];
    }

    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: buttons,
    );
  }
}
