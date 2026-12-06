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
    this.richClipboard = true,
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

  /// Whether Cut, Copy and Paste go through the controller, so that
  /// formatting survives a copy and paste inside the app.
  final bool richClipboard;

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
      void after() {
        if (!state.mounted) return;
        state.hideToolbar();
        if (controller.selection.isValid) {
          state.bringIntoView(controller.selection.extent);
        }
      }

      buttons = [
        for (final item in state.contextMenuButtonItems)
          if (!widget.richClipboard)
            item
          else
            switch (item.type) {
              ContextMenuButtonType.copy => item.copyWith(
                onPressed: () => controller.copy().then((_) => after()),
              ),
              ContextMenuButtonType.cut => item.copyWith(
                onPressed: () => controller.cut().then((_) => after()),
              ),
              ContextMenuButtonType.paste => item.copyWith(
                onPressed: () => controller.paste().then((_) => after()),
              ),
              _ => item,
            },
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
