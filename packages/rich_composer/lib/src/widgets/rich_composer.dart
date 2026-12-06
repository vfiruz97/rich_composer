import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../controller.dart';
import '../feature.dart';
import '../toolbar_item.dart';
import 'context_menu.dart';
import 'shortcuts.dart';
import 'toolbar_host.dart';

/// Which key press sends the message.
enum SubmitBehavior {
  /// Enter submits on desktop and web; on phones Enter inserts a new line and
  /// the app provides a send button. Shift+Enter always inserts a new line.
  enterOnDesktop,

  /// Enter submits everywhere, including the soft keyboard's action key.
  enter,

  /// Mod+Enter submits; plain Enter inserts a new line.
  modEnter,

  /// No key submits. Call [RichComposerState.submit] from your own button.
  never,
}

/// A rich text input for composing messages.
///
/// ```dart
/// RichComposer(controller: controller, onSubmit: send)
/// ```
///
/// The widget is a stock [TextField] driven by a [RichComposerController],
/// plus keyboard shortcuts, a formatting toolbar on selection and submit
/// handling. It ships no buttons of its
/// own; put yours in [leading] and [trailing].
class RichComposer extends StatefulWidget {
  /// Creates a composer. Without a [controller] it creates its own with the
  /// default features.
  const RichComposer({
    super.key,
    this.controller,
    this.focusNode,
    this.onSubmit,
    this.onChanged,
    this.submitBehavior = SubmitBehavior.enterOnDesktop,
    this.trimOnSubmit = true,
    this.clearOnSubmit = true,
    this.minLines = 1,
    this.maxLines = 8,
    this.placeholder,
    this.decoration,
    this.style,
    this.leading = const [],
    this.trailing = const [],
    this.above,
    this.shortcuts,
    this.showToolbar,
    this.toolbarItems,
    this.toolbarBuilder,
    this.contextMenuBuilder,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.sentences,
    this.inputFormatters,
  });

  /// Holds the value. Create one to read the text, format it or set features.
  final RichComposerController? controller;

  /// Focus node of the field.
  final FocusNode? focusNode;

  /// Called with the value when the user submits. Blank messages are not
  /// submitted.
  final ValueChanged<RichValue>? onSubmit;

  /// Called after every change of text or entities.
  final ValueChanged<RichValue>? onChanged;

  /// Which key press submits.
  final SubmitBehavior submitBehavior;

  /// Whether the submitted value has leading and trailing whitespace removed.
  final bool trimOnSubmit;

  /// Whether the field is cleared after [onSubmit] returns.
  final bool clearOnSubmit;

  /// Smallest height of the field, in lines.
  final int minLines;

  /// Height in lines after which the content scrolls. Null grows without
  /// limit.
  final int? maxLines;

  /// Hint shown while the field is empty.
  final String? placeholder;

  /// Decoration of the field. Defaults to the app's input decoration theme
  /// with [placeholder] as the hint.
  final InputDecoration? decoration;

  /// Base text style. Defaults to the text field's themed style.
  final TextStyle? style;

  /// Widgets before the field, such as an attach button.
  final List<Widget> leading;

  /// Widgets after the field, such as a send button.
  final List<Widget> trailing;

  /// A widget above the field, such as a reply preview.
  final Widget? above;

  /// Replaces the key bindings registered by the controller's features. See
  /// [RichComposerShortcuts.shortcuts].
  final Map<ComposerShortcut, ComposerCommand>? shortcuts;

  /// Whether a floating formatting toolbar appears above selected text.
  ///
  /// Null picks by platform: shown on desktop and web, while phones get the
  /// same actions under Format in the system selection menu.
  final bool? showToolbar;

  /// Reorders, filters or extends the toolbar buttons. Receives the items
  /// registered by the features.
  ///
  /// ```dart
  /// toolbarItems: (items) =>
  ///     items.where((i) => i.id != TypeIds.spoiler).toList(),
  /// ```
  final List<ToolbarItem> Function(List<ToolbarItem> defaults)? toolbarItems;

  /// Replaces the default toolbar widget.
  final RichToolbarBuilder? toolbarBuilder;

  /// Replaces the selection menu. Defaults to [RichContextMenu], the platform
  /// menu plus a Format entry.
  final EditableTextContextMenuBuilder? contextMenuBuilder;

  /// Whether the field accepts input.
  final bool enabled;

  /// Whether the text can be selected but not changed.
  final bool readOnly;

  /// Whether the field takes focus when first built.
  final bool autofocus;

  /// How the soft keyboard capitalises.
  final TextCapitalization textCapitalization;

  /// Formatters applied to typed text before entities are reconciled.
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<RichComposer> createState() => RichComposerState();
}

/// State of a [RichComposer]. Reach it through a [GlobalKey] to submit from a
/// custom send button:
///
/// ```dart
/// final key = GlobalKey<RichComposerState>();
/// IconButton(onPressed: () => key.currentState!.submit(), icon: sendIcon);
/// ```
class RichComposerState extends State<RichComposer> {
  RichComposerController? _ownController;
  FocusNode? _ownFocusNode;
  final ScrollController _scroll = ScrollController();
  StreamSubscription<RichChange>? _subscription;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  /// The controller in use, whether supplied or created by the widget.
  RichComposerController get controller =>
      widget.controller ?? (_ownController ??= RichComposerController());

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(RichComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (widget.controller != null) {
        _ownController?.dispose();
        _ownController = null;
      }
      _listen();
    }
  }

  void _listen() {
    _subscription?.cancel();
    _subscription = controller.changes.listen(
      (change) => widget.onChanged?.call(change.after),
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _ownController?.dispose();
    _ownFocusNode?.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Sends the current value to [RichComposer.onSubmit]. Does nothing when
  /// the text is blank.
  void submit() {
    final c = controller;
    if (c.isBlank) return;
    final value = widget.trimOnSubmit
        ? trimValue(c.richValue, c.registry.types)
        : c.richValue;
    widget.onSubmit?.call(value);
    if (widget.clearOnSubmit) c.clear();
  }

  static bool get _isDesktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  Map<ComposerShortcut, ComposerCommand> get _submitShortcuts {
    final command = ComposerCommand(
      id: 'submit',
      run: (_) => submit(),
      // Enter must reach the IME while it is composing.
      isEnabled: (c) =>
          !c.value.composing.isValid || c.value.composing.isCollapsed,
    );
    return switch (widget.submitBehavior) {
      SubmitBehavior.enterOnDesktop =>
        _isDesktop
            ? {
                const ComposerShortcut(LogicalKeyboardKey.enter): command,
                const ComposerShortcut(LogicalKeyboardKey.numpadEnter): command,
              }
            : const {},
      SubmitBehavior.enter => {
        const ComposerShortcut(LogicalKeyboardKey.enter): command,
        const ComposerShortcut(LogicalKeyboardKey.numpadEnter): command,
      },
      SubmitBehavior.modEnter => {
        const ComposerShortcut.mod(LogicalKeyboardKey.enter): command,
        const ComposerShortcut.mod(LogicalKeyboardKey.numpadEnter): command,
      },
      SubmitBehavior.never => const {},
    };
  }

  @override
  Widget build(BuildContext context) {
    final submitsFromKeyboard = widget.submitBehavior == SubmitBehavior.enter;
    final registered = controller.registry.toolbarItems;
    final items = widget.toolbarItems?.call(registered) ?? registered;
    final field = TextField(
      controller: controller,
      focusNode: _focusNode,
      scrollController: _scroll,
      contextMenuBuilder:
          widget.contextMenuBuilder ??
          (context, editableTextState) => RichContextMenu(
            controller: controller,
            editableTextState: editableTextState,
            items: items,
          ),
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      style: widget.style,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
      textCapitalization: widget.textCapitalization,
      inputFormatters: widget.inputFormatters,
      keyboardType: TextInputType.multiline,
      textInputAction: submitsFromKeyboard
          ? TextInputAction.send
          : TextInputAction.newline,
      // Keep focus and the soft keyboard after sending.
      onEditingComplete: submitsFromKeyboard ? () {} : null,
      onSubmitted: submitsFromKeyboard ? (_) => submit() : null,
      decoration:
          widget.decoration ?? InputDecoration(hintText: widget.placeholder),
    );

    Widget body = RichToolbarHost(
      controller: controller,
      focusNode: _focusNode,
      scrollController: _scroll,
      showOnSelection: (widget.showToolbar ?? _isDesktop) && !widget.readOnly,
      items: items,
      builder: widget.toolbarBuilder,
      child: field,
    );
    final hosted = body;
    if (widget.leading.isNotEmpty || widget.trailing.isNotEmpty) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ...widget.leading,
          Expanded(child: hosted),
          ...widget.trailing,
        ],
      );
    }
    if (widget.above != null) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [widget.above!, body],
      );
    }

    return RichComposerShortcuts(
      controller: controller,
      shortcuts: widget.shortcuts,
      extraShortcuts: _submitShortcuts,
      child: body,
    );
  }
}
