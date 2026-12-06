import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../toolbar_item.dart';

/// Everything a toolbar needs to draw itself. Passed to a custom
/// `toolbarBuilder`.
///
/// ```dart
/// RichComposer(
///   toolbarBuilder: (context, state) => Card(
///     child: Row(mainAxisSize: MainAxisSize.min, children: [
///       for (final item in state.items)
///         RichToolbarButton(item: item, controller: state.controller),
///     ]),
///   ),
/// );
/// ```
class RichToolbarState {
  /// Creates the state.
  const RichToolbarState({
    required this.controller,
    required this.items,
    required this.panel,
    required this.panelScope,
  });

  /// The composer's controller. Listen to it to refresh button states.
  final RichComposerController controller;

  /// The buttons to show, in order.
  final List<ToolbarItem> items;

  /// The item whose panel is open, or null while the buttons are shown.
  final ToolbarItem? panel;

  /// The scope to build [panel]'s panel with; null when no panel is open.
  final ToolbarPanelScope? panelScope;
}

/// The default selection toolbar: a floating pill of toggle buttons, or the
/// active item's panel.
class RichToolbar extends StatelessWidget {
  /// Creates the toolbar for [state].
  const RichToolbar({super.key, required this.state});

  /// What to show.
  final RichToolbarState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final panel = state.panel;

    Widget content;
    if (panel != null && state.panelScope != null) {
      content = panel.panelBuilder!(context, state.panelScope!);
    } else {
      final children = <Widget>[];
      int? group;
      for (final item in state.items) {
        final itemGroup = item.order ~/ 100;
        if (group != null && itemGroup != group) {
          children.add(
            Container(
              width: 1,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: scheme.outlineVariant,
            ),
          );
        }
        group = itemGroup;
        children.add(
          RichToolbarButton(item: item, controller: state.controller),
        );
      }
      content = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      );
    }

    // The tap region keeps the composer focused while the toolbar is used.
    return TextFieldTapRegion(
      child: Material(
        elevation: 4,
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: const EdgeInsets.all(4), child: content),
      ),
    );
  }
}

/// One toggle button of the toolbar. It reflects the item's [StyleState] and
/// never takes the focus, so the text selection survives a press.
class RichToolbarButton extends StatelessWidget {
  /// Creates a button for [item].
  const RichToolbarButton({
    super.key,
    required this.item,
    required this.controller,
  });

  /// The item to show and run.
  final ToolbarItem item;

  /// The composer's controller.
  final RichComposerController controller;

  /// The tooltip: the label plus the shortcut of the command with the item's
  /// id, if one is bound.
  String tooltipFor(TargetPlatform platform) {
    for (final entry in controller.registry.shortcuts.entries) {
      if (entry.value.id == item.id && entry.key.appliesTo(platform)) {
        return '${item.label} (${entry.key.label(platform)})';
      }
    }
    return item.label;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final state = item.stateFor(controller);
        final enabled = state != StyleState.disabled;
        final background = switch (state) {
          StyleState.on => scheme.secondaryContainer,
          StyleState.mixed => scheme.secondaryContainer.withValues(alpha: 0.5),
          _ => null,
        };
        final foreground = switch (state) {
          StyleState.on || StyleState.mixed => scheme.onSecondaryContainer,
          StyleState.off => scheme.onSurfaceVariant,
          StyleState.disabled => scheme.onSurface.withValues(alpha: 0.38),
        };
        return Tooltip(
          message: tooltipFor(defaultTargetPlatform),
          child: Semantics(
            button: true,
            enabled: enabled,
            toggled: item.typeId == null ? null : state == StyleState.on,
            mixed: item.typeId == null ? null : state == StyleState.mixed,
            label: item.label,
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: Material(
                color: background ?? Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  canRequestFocus: false,
                  onTap: enabled ? () => item.activate(controller) : null,
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(item.icon, size: 20, color: foreground),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
