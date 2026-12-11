import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../suggestions.dart';
import '../trigger.dart';
import 'editable_geometry.dart';

/// Where the suggestion popup is placed.
enum SuggestionPlacement {
  /// As wide as the field (up to a maximum), directly above it; below when
  /// there is no room.
  aboveField,

  /// Next to the trigger text, like a desktop autocomplete menu.
  atCaret,
}

/// Builds a replacement for the default suggestion popup.
///
/// The builder gets the [SuggestionsController], which holds the active
/// trigger, the results and `pick(item)`.
typedef RichSuggestionsBuilder = Widget Function(
  BuildContext context,
  SuggestionsController suggestions,
);

/// Shows the suggestion popup for the field in [child] while a trigger is
/// active and the field has focus.
///
/// `RichComposer` includes this. Use it directly around your own text field:
///
/// ```dart
/// RichSuggestionsHost(
///   suggestions: SuggestionsController(controller),
///   focusNode: focusNode,
///   child: TextField(controller: controller, focusNode: focusNode),
/// );
/// ```
class RichSuggestionsHost extends StatefulWidget {
  /// Creates the host.
  const RichSuggestionsHost({
    super.key,
    required this.suggestions,
    required this.focusNode,
    required this.child,
    this.placement = SuggestionPlacement.aboveField,
    this.maxWidth = 360,
    this.maxHeight = 240,
    this.builder,
    this.resultsAnnouncement = _defaultAnnouncement,
  });

  /// Holds the results to show.
  final SuggestionsController suggestions;

  /// The focus node of the text field in [child].
  final FocusNode focusNode;

  /// The subtree that contains the text field.
  final Widget child;

  /// Where the popup goes.
  final SuggestionPlacement placement;

  /// Largest width of the popup.
  final double maxWidth;

  /// Largest height of the popup, after which it scrolls.
  final double maxHeight;

  /// Replaces the default [RichSuggestionList].
  final RichSuggestionsBuilder? builder;

  /// The message a screen reader hears when the number of results changes.
  final String Function(int count) resultsAnnouncement;

  static String _defaultAnnouncement(int count) =>
      count == 1 ? '1 suggestion' : '$count suggestions';

  @override
  State<RichSuggestionsHost> createState() => _RichSuggestionsHostState();
}

class _RichSuggestionsHostState extends State<RichSuggestionsHost> {
  final OverlayPortalController _portal = OverlayPortalController();
  Rect? _field;
  Rect? _caret;
  int _announced = -1;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    widget.suggestions.addListener(_schedule);
    widget.focusNode.addListener(_schedule);
  }

  @override
  void didUpdateWidget(RichSuggestionsHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suggestions != widget.suggestions) {
      oldWidget.suggestions.removeListener(_schedule);
      widget.suggestions.addListener(_schedule);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_schedule);
      widget.focusNode.addListener(_schedule);
    }
    _schedule();
  }

  @override
  void dispose() {
    widget.suggestions.removeListener(_schedule);
    widget.focusNode.removeListener(_schedule);
    super.dispose();
  }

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
    final suggestions = widget.suggestions;
    final open = suggestions.isOpen && widget.focusNode.hasFocus;
    Rect? field;
    Rect? caret;
    if (open) {
      final box = context.findRenderObject();
      final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
      if (box is RenderBox && overlay is RenderBox && box.hasSize) {
        field = MatrixUtils.transformRect(
          box.getTransformTo(overlay),
          Offset.zero & box.size,
        );
      }
      final range = suggestions.trigger!.range;
      caret = textRangeRectInOverlay(context, range);
    }
    if (field != _field || caret != _caret) {
      setState(() {
        _field = field;
        _caret = caret;
      });
    }
    if (field == null) {
      if (_portal.isShowing) _portal.hide();
      _announced = -1;
      return;
    }
    if (!_portal.isShowing) _portal.show();

    final count = suggestions.items.length;
    if (!suggestions.loading && count != _announced) {
      _announced = count;
      SemanticsService.sendAnnouncement(
        View.of(context),
        widget.resultsAnnouncement(count),
        Directionality.of(context),
      );
    }
  }

  Widget _buildPopup(BuildContext context) {
    final field = _field;
    if (field == null) return const SizedBox.shrink();
    final atCaret =
        widget.placement == SuggestionPlacement.atCaret && _caret != null;
    return Positioned.fill(
      child: CustomSingleChildLayout(
        delegate: _PopupLayout(
          anchor: atCaret ? _caret! : field,
          fieldWidth: field.width,
          atCaret: atCaret,
          maxWidth: widget.maxWidth,
          maxHeight: widget.maxHeight,
          padding: MediaQuery.paddingOf(context),
          textDirection: Directionality.of(context),
        ),
        child: ListenableBuilder(
          listenable: widget.suggestions,
          builder: (context, _) =>
              widget.builder?.call(context, widget.suggestions) ??
              RichSuggestionList(suggestions: widget.suggestions),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildPopup,
      child: widget.child,
    );
  }
}

class _PopupLayout extends SingleChildLayoutDelegate {
  _PopupLayout({
    required this.anchor,
    required this.fieldWidth,
    required this.atCaret,
    required this.maxWidth,
    required this.maxHeight,
    required this.padding,
    required this.textDirection,
  });

  final Rect anchor;
  final double fieldWidth;
  final bool atCaret;
  final double maxWidth;
  final double maxHeight;
  final EdgeInsets padding;
  final TextDirection textDirection;

  static const double _margin = 8;
  static const double _gap = 4;

  double _above(Size size) => anchor.top - _gap - _margin - padding.top;
  double _below(Size size) =>
      size.height - anchor.bottom - _gap - _margin - padding.bottom;

  /// A list above the field reads naturally in a chat layout; a menu at the
  /// caret opens downwards like any autocomplete.
  bool _placeAbove(Size size, double height) => atCaret
      ? _below(size) < height && _above(size) > _below(size)
      : _above(size) >= height || _above(size) >= _below(size);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final room = _above(size) > _below(size) ? _above(size) : _below(size);
    final width = atCaret
        ? maxWidth
        : (fieldWidth < maxWidth ? fieldWidth : maxWidth);
    final available = size.width - 2 * _margin;
    return BoxConstraints(
      minWidth: atCaret ? 0 : (width < available ? width : available),
      maxWidth: width < available ? width : available,
      maxHeight: room < maxHeight ? (room < 0 ? 0 : room) : maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final ltr = textDirection == TextDirection.ltr;
    var x = ltr ? anchor.left : anchor.right - childSize.width;
    final maxX = size.width - _margin - padding.right - childSize.width;
    final minX = _margin + padding.left;
    if (x > maxX) x = maxX;
    if (x < minX) x = minX;
    final y = _placeAbove(size, childSize.height)
        ? anchor.top - _gap - childSize.height
        : anchor.bottom + _gap;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_PopupLayout old) =>
      old.anchor != anchor ||
      old.fieldWidth != fieldWidth ||
      old.atCaret != atCaret ||
      old.maxWidth != maxWidth ||
      old.maxHeight != maxHeight ||
      old.padding != padding ||
      old.textDirection != textDirection;
}

/// The default suggestion popup: a list (or a horizontal strip) of the
/// trigger's items, with the highlighted one marked.
///
/// Tapping an item picks it. The field keeps the focus, so the soft keyboard
/// stays up.
class RichSuggestionList extends StatelessWidget {
  /// Creates the popup for [suggestions].
  const RichSuggestionList({super.key, required this.suggestions});

  /// The results to show.
  final SuggestionsController suggestions;

  @override
  Widget build(BuildContext context) {
    final trigger = suggestions.trigger;
    if (trigger == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final spec = trigger.spec;
    final items = suggestions.items;
    final strip = spec.layout == SuggestionLayout.strip;

    Widget content;
    if (items.isEmpty) {
      content = spec.emptyBuilder?.call(context) ?? const SizedBox.shrink();
    } else {
      final children = [
        for (var i = 0; i < items.length; i++)
          _SuggestionItem(
            key: ValueKey(i),
            highlighted: i == suggestions.highlighted,
            color: scheme.secondaryContainer,
            onTap: () => suggestions.pick(items[i]),
            onHover: () => suggestions.highlight(i),
            child: spec.buildItem(
              context,
              items[i],
              i == suggestions.highlighted,
            ),
          ),
      ];
      content = SingleChildScrollView(
        scrollDirection: strip ? Axis.horizontal : Axis.vertical,
        child: strip
            ? Row(mainAxisSize: MainAxisSize.min, children: children)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
      );
    }

    return TextFieldTapRegion(
      child: Material(
        elevation: 4,
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 120),
          alignment: Alignment.bottomCenter,
          child: content,
        ),
      ),
    );
  }
}

class _SuggestionItem extends StatefulWidget {
  const _SuggestionItem({
    super.key,
    required this.highlighted,
    required this.color,
    required this.onTap,
    required this.onHover,
    required this.child,
  });

  final bool highlighted;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback onHover;
  final Widget child;

  @override
  State<_SuggestionItem> createState() => _SuggestionItemState();
}

class _SuggestionItemState extends State<_SuggestionItem> {
  @override
  void didUpdateWidget(_SuggestionItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlighted && !oldWidget.highlighted) {
      // Keep the highlight in view when it moves by keyboard, scrolling
      // only as far as needed: the rows stay still while it moves among
      // the visible ones. Each call does nothing unless the row is past
      // that edge.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final policy in [
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ]) {
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: policy,
            duration: const Duration(milliseconds: 80),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.highlighted,
      // Only a moving pointer takes the highlight. A row scrolled under a
      // resting pointer must not take it back from the keyboard.
      child: MouseRegion(
        onHover: (_) {
          if (!widget.highlighted) widget.onHover();
        },
        child: Material(
          color: widget.highlighted ? widget.color : Colors.transparent,
          child: InkWell(
            canRequestFocus: false,
            onTap: widget.onTap,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
