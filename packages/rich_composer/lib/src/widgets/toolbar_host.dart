import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../toolbar_item.dart';
import 'toolbar.dart';

/// Builds a replacement for the default selection toolbar.
typedef RichToolbarBuilder = Widget Function(
  BuildContext context,
  RichToolbarState state,
);

/// Shows the selection toolbar above the selected text of the field in
/// [child] and keeps it positioned.
///
/// `RichComposer` includes this. Use it directly around your own text field:
///
/// ```dart
/// RichToolbarHost(
///   controller: controller,
///   focusNode: focusNode,
///   child: TextField(controller: controller, focusNode: focusNode),
/// );
/// ```
class RichToolbarHost extends StatefulWidget {
  /// Creates the host.
  const RichToolbarHost({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.child,
    this.scrollController,
    this.showOnSelection = true,
    this.items,
    this.builder,
  });

  /// The composer's controller.
  final RichComposerController controller;

  /// The focus node of the text field in [child].
  final FocusNode focusNode;

  /// The subtree that contains the text field.
  final Widget child;

  /// The scroll controller of the text field, so the toolbar follows the
  /// text when the field scrolls.
  final ScrollController? scrollController;

  /// Whether a non-empty selection shows the toolbar. When false the toolbar
  /// only appears for a panel, such as the link editor.
  final bool showOnSelection;

  /// The buttons to show. Defaults to the items registered by the features.
  final List<ToolbarItem>? items;

  /// Replaces the default [RichToolbar].
  final RichToolbarBuilder? builder;

  @override
  State<RichToolbarHost> createState() => _RichToolbarHostState();
}

class _RichToolbarHostState extends State<RichToolbarHost>
    with WidgetsBindingObserver {
  final OverlayPortalController _portal = OverlayPortalController();
  Rect? _anchor;
  TextRange? _panelRange;
  ScrollPosition? _ancestorScroll;
  bool _scheduled = false;

  RichComposerController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attach(widget);
  }

  void _attach(RichToolbarHost w) {
    w.controller.addListener(_schedule);
    w.controller.toolbarPanel.addListener(_onPanelChanged);
    w.focusNode.addListener(_schedule);
    w.scrollController?.addListener(_schedule);
  }

  void _detach(RichToolbarHost w) {
    w.controller.removeListener(_schedule);
    w.controller.toolbarPanel.removeListener(_onPanelChanged);
    w.focusNode.removeListener(_schedule);
    w.scrollController?.removeListener(_schedule);
  }

  @override
  void didUpdateWidget(RichToolbarHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.focusNode != widget.focusNode ||
        oldWidget.scrollController != widget.scrollController) {
      _detach(oldWidget);
      _attach(widget);
    }
    _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _ancestorScroll) {
      _ancestorScroll?.removeListener(_schedule);
      _ancestorScroll = position?..addListener(_schedule);
    }
  }

  @override
  void didChangeMetrics() => _schedule();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _detach(widget);
    _ancestorScroll?.removeListener(_schedule);
    super.dispose();
  }

  void _onPanelChanged() {
    final id = _controller.toolbarPanel.value;
    if (id == null) {
      _panelRange = null;
      _controller.highlightRange = null;
    } else {
      final selection = _controller.selection;
      if (!selection.isValid || selection.isCollapsed) {
        // A panel acts on a selection; without one there is nothing to edit.
        _controller.toolbarPanel.value = null;
        return;
      }
      _panelRange = TextRange(start: selection.start, end: selection.end);
      _controller.highlightRange = _panelRange;
    }
    _schedule();
  }

  void _closePanel({TextSelection? selection}) {
    final range = _panelRange;
    _controller.toolbarPanel.value = null;
    if (range != null) {
      _controller.selection =
          selection ??
          TextSelection(baseOffset: range.start, extentOffset: range.end);
    }
    widget.focusNode.requestFocus();
  }

  /// Geometry is read after layout, so updates wait for the frame to end.
  void _schedule() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _update();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void _update() {
    final selection = _controller.selection;
    var range = _panelRange;
    if (range != null && widget.focusNode.hasFocus) {
      // The user went back to the text and moved the selection: the panel no
      // longer matches what is selected.
      final same =
          selection.isValid &&
          selection.start == range.start &&
          selection.end == range.end;
      if (!same) {
        _controller.toolbarPanel.value = null;
        range = null;
      }
    }
    if (range == null &&
        widget.showOnSelection &&
        widget.focusNode.hasFocus &&
        selection.isValid &&
        !selection.isCollapsed) {
      range = TextRange(start: selection.start, end: selection.end);
    }

    final anchor = range == null ? null : _rectOf(range);
    if (anchor != _anchor) setState(() => _anchor = anchor);
    if (anchor == null) {
      if (_portal.isShowing) _portal.hide();
    } else if (!_portal.isShowing) {
      _portal.show();
    }
  }

  RenderEditable? _findEditable() {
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

  /// The bounding box of [range] in the overlay's coordinates, or null when
  /// it is not visible.
  Rect? _rectOf(TextRange range) {
    final editable = _findEditable();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (editable == null || !editable.attached || overlay is! RenderBox) {
      return null;
    }
    final length = _controller.text.length;
    if (range.end > length) return null;
    final boxes = editable.getBoxesForSelection(
      TextSelection(baseOffset: range.start, extentOffset: range.end),
    );
    if (boxes.isEmpty) return null;
    var rect = boxes.first.toRect();
    for (final box in boxes.skip(1)) {
      rect = rect.expandToInclude(box.toRect());
    }
    final visible = rect.intersect(Offset.zero & editable.size);
    if (visible.isEmpty) return null; // scrolled out of the field
    return MatrixUtils.transformRect(editable.getTransformTo(overlay), visible);
  }

  Widget _buildToolbar(BuildContext context) {
    final anchor = _anchor;
    if (anchor == null) return const SizedBox.shrink();
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _ToolbarLayout(
          anchor: anchor,
          padding: MediaQuery.paddingOf(context),
        ),
        child: ListenableBuilder(
          listenable: _controller.toolbarPanel,
          builder: (context, _) {
            final items = widget.items ?? _controller.registry.toolbarItems;
            final panelId = _controller.toolbarPanel.value;
            final panel = panelId == null
                ? null
                : items
                      .where((i) => i.id == panelId && i.panelBuilder != null)
                      .firstOrNull;
            final range = _panelRange;
            final state = RichToolbarState(
              controller: _controller,
              items: items,
              panel: range == null ? null : panel,
              panelScope: panel == null || range == null
                  ? null
                  : ToolbarPanelScope(
                      controller: _controller,
                      range: range,
                      close: _closePanel,
                    ),
            );
            return widget.builder?.call(context, state) ??
                RichToolbar(state: state);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildToolbar,
      child: widget.child,
    );
  }
}

/// Centres the toolbar above the anchor, flips it below when there is no
/// room, and keeps it on screen.
class _ToolbarLayout extends SingleChildLayoutDelegate {
  _ToolbarLayout({required this.anchor, required this.padding});

  final Rect anchor;
  final EdgeInsets padding;

  static const double _margin = 8;
  static const double _gap = 8;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: (constraints.maxWidth - 2 * _margin).clamp(
          0,
          double.infinity,
        ),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minX = _margin + padding.left;
    final maxX = size.width - _margin - padding.right - childSize.width;
    final x = maxX < minX
        ? minX
        : (anchor.center.dx - childSize.width / 2).clamp(minX, maxX);

    final top = _margin + padding.top;
    final bottom = size.height - _margin - padding.bottom - childSize.height;
    var y = anchor.top - _gap - childSize.height;
    if (y < top) y = anchor.bottom + _gap;
    if (y > bottom) y = bottom;
    if (y < top) y = top;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_ToolbarLayout oldDelegate) =>
      oldDelegate.anchor != anchor || oldDelegate.padding != padding;
}
