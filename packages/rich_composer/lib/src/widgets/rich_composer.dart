import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../controller.dart';
import '../feature.dart';
import '../suggestions.dart';
import '../toolbar_item.dart';
import '../trigger.dart';
import 'context_menu.dart';
import 'decorations.dart';
import 'exit_keys.dart';
import 'material_ui_bridge.dart';
import 'shortcuts.dart';
import 'suggestions_host.dart';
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
    this.formatMenuLabel = 'Format',
    this.formatMenuBackLabel = 'Back',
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
    this.suggestionsBuilder,
    this.suggestionPlacement = SuggestionPlacement.aboveField,
    this.suggestionsMaxWidth = 360,
    this.suggestionsMaxHeight = 240,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.sentences,
    this.inputFormatters,
    this.contentInsertionConfiguration,
    this.submitDetected = false,
    this.exitKeys = true,
    this.cursorWidth = 1.5,
    this.cursorHeight,
    this.cursorRadius,
    this.cursorColor,
    this.materialTheme,
    this.onTap,
    this.autocorrect = true,
    this.enableSuggestions = true,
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

  /// The entry of the text field's menu that opens the formatting actions.
  /// Ignored when [contextMenuBuilder] is given.
  final String formatMenuLabel;

  /// The entry of the formatting actions that returns to the text field's
  /// own menu. Ignored when [contextMenuBuilder] is given.
  final String formatMenuBackLabel;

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

  /// Replaces the default suggestion popup shown for triggers such as `@`.
  ///
  /// ```dart
  /// suggestionsBuilder: (context, suggestions) => MyPopup(
  ///   items: suggestions.items,
  ///   onPick: suggestions.pick,
  /// ),
  /// ```
  final RichSuggestionsBuilder? suggestionsBuilder;

  /// Where the suggestion popup goes.
  final SuggestionPlacement suggestionPlacement;

  /// Largest width of the suggestion popup. Above the field it is as wide
  /// as the field up to this; `double.infinity` makes it the field's width.
  final double suggestionsMaxWidth;

  /// Largest height of the suggestion popup, after which it scrolls.
  final double suggestionsMaxHeight;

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

  /// Whether entities found by detectors, such as typed web addresses, are
  /// part of the value given to [onSubmit].
  final bool submitDetected;

  /// Whether the arrow keys leave a block or a style at the edge of the
  /// text. See [RichComposerShortcuts.exitKeys].
  final bool exitKeys;

  /// Thickness of the caret.
  final double cursorWidth;

  /// Height of the caret. Defaults to the height of the line.
  final double? cursorHeight;

  /// Corner radius of the caret.
  final Radius? cursorRadius;

  /// Colour of the caret. Defaults to the app's text selection theme.
  final Color? cursorColor;

  /// Called when the field is tapped.
  final GestureTapCallback? onTap;

  /// Whether the soft keyboard corrects words as they are typed.
  final bool autocorrect;

  /// Whether the soft keyboard shows word suggestions.
  final bool enableSuggestions;

  /// The `material_ui` theme of the field, its toolbar and its popup, for
  /// an app that builds its screens with Flutter's own Material library and
  /// so has no `material_ui` theme of its own. See [MaterialUiBridge].
  final ThemeData? materialTheme;

  /// Receives images and other files inserted from the keyboard or the
  /// clipboard. The composer does not handle them itself.
  final ContentInsertionConfiguration? contentInsertionConfiguration;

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
  StreamSubscription<RichValue>? _submissions;
  SuggestionsController? _suggestions;
  RichComposerController? _watched;

  /// Whether a block waits in the empty field: the hint would sit inside
  /// its panel as if it were the block's text.
  bool _hideHint = false;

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
    _submissions?.cancel();
    _submissions = controller.submissions.listen(
      (value) => widget.onSubmit?.call(value),
    );
    _suggestions?.dispose();
    _suggestions = SuggestionsController(controller);
    _watched?.removeListener(_onValue);
    _watched = controller..addListener(_onValue);
    _hideHint = _blockWaitsInEmptyField;
  }

  bool get _blockWaitsInEmptyField =>
      controller.text.isEmpty && controller.pendingBlocks.isNotEmpty;

  void _onValue() {
    final hide = _blockWaitsInEmptyField;
    if (hide != _hideHint) setState(() => _hideHint = hide);
  }

  InputDecoration _hidingHint(InputDecoration decoration) {
    if (!_hideHint) return decoration;
    // Hidden, not removed, so the field keeps its height.
    final hint = decoration.hint;
    return hint != null
        ? decoration.copyWith(hint: Opacity(opacity: 0, child: hint))
        : decoration.copyWith(
            hintStyle: (decoration.hintStyle ?? const TextStyle()).copyWith(
              color: const Color(0x00000000),
            ),
          );
  }

  @override
  void dispose() {
    _watched?.removeListener(_onValue);
    _subscription?.cancel();
    _submissions?.cancel();
    _suggestions?.dispose();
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
    final whole = widget.submitDetected ? c.valueWithDetected : c.richValue;
    final value = widget.trimOnSubmit
        ? trimValue(whole, c.registry.types)
        : whole;
    widget.onSubmit?.call(value);
    if (widget.clearOnSubmit) c.clear();
  }

  static bool get _isDesktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  bool get _popupOpen => (_suggestions?.isOpen ?? false) && _focusNode.hasFocus;

  bool _enterSubmits(ComposerShortcut shortcut) =>
      switch (widget.submitBehavior) {
        SubmitBehavior.enterOnDesktop => !shortcut.mod && _isDesktop,
        SubmitBehavior.enter => !shortcut.mod,
        SubmitBehavior.modEnter => shortcut.mod,
        SubmitBehavior.never => false,
      };

  /// Enter picks the highlighted suggestion while the popup is open and
  /// submits otherwise. Arrow keys, Tab and Escape drive the popup; with no
  /// popup the arrow keys leave a block or a style at the edge of the text.
  Map<ComposerShortcut, ComposerCommand> get _keyBindings {
    bool notComposing(RichComposerController c) =>
        !c.value.composing.isValid || c.value.composing.isCollapsed;

    ComposerCommand enter(ComposerShortcut shortcut) => ComposerCommand(
      id: 'submit',
      // Otherwise Enter reaches the field (new line) or the IME.
      isEnabled: (c) =>
          notComposing(c) && (_popupOpen || _enterSubmits(shortcut)),
      run: (_) {
        if (_popupOpen && !shortcut.mod) {
          _suggestions!.pickHighlighted();
        } else {
          submit();
        }
      },
    );

    ComposerCommand popup(
      String id,
      void Function(SuggestionsController) run, {
      bool Function()? when,
      ComposerCommand? otherwise,
    }) {
      bool active() => _popupOpen && (when?.call() ?? true);
      final fallback = widget.exitKeys ? otherwise : null;
      return ComposerCommand(
        id: id,
        isEnabled: (c) => active() || (fallback?.isEnabled?.call(c) ?? false),
        run: (c) => active() ? run(_suggestions!) : fallback?.run(c),
      );
    }

    // In a strip the items sit side by side, so the horizontal arrows move
    // the highlight as well.
    bool strip() =>
        _suggestions?.trigger?.spec.layout == SuggestionLayout.strip;

    const plain = [
      ComposerShortcut(LogicalKeyboardKey.enter),
      ComposerShortcut(LogicalKeyboardKey.numpadEnter),
    ];
    const withMod = [
      ComposerShortcut.mod(LogicalKeyboardKey.enter),
      ComposerShortcut.mod(LogicalKeyboardKey.numpadEnter),
    ];
    return {
      for (final shortcut in [...plain, ...withMod]) shortcut: enter(shortcut),
      const ComposerShortcut(LogicalKeyboardKey.arrowDown): popup(
        'suggestions.next',
        (s) => s.moveHighlight(1),
        otherwise: exitCommand(forward: true, vertical: true),
      ),
      const ComposerShortcut(LogicalKeyboardKey.arrowUp): popup(
        'suggestions.previous',
        (s) => s.moveHighlight(-1),
        otherwise: exitCommand(forward: false, vertical: true),
      ),
      const ComposerShortcut(LogicalKeyboardKey.arrowRight): popup(
        'suggestions.right',
        (s) => s.moveHighlight(1),
        when: strip,
        otherwise: exitCommand(forward: true, vertical: false),
      ),
      const ComposerShortcut(LogicalKeyboardKey.arrowLeft): popup(
        'suggestions.left',
        (s) => s.moveHighlight(-1),
        when: strip,
        otherwise: exitCommand(forward: false, vertical: false),
      ),
      const ComposerShortcut(LogicalKeyboardKey.tab): popup(
        'suggestions.pick',
        (s) => s.pickHighlighted(),
      ),
      const ComposerShortcut(LogicalKeyboardKey.escape): popup(
        'suggestions.dismiss',
        (s) => s.dismiss(),
      ),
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
      // The menu is built in the app's overlay, outside the bridge below.
      contextMenuBuilder: (context, editableTextState) => MaterialUiBridge(
        theme: widget.materialTheme,
        child:
            widget.contextMenuBuilder?.call(context, editableTextState) ??
            RichContextMenu(
              controller: controller,
              editableTextState: editableTextState,
              items: items,
              formatLabel: widget.formatMenuLabel,
              backLabel: widget.formatMenuBackLabel,
            ),
      ),
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      style: widget.style,
      cursorWidth: widget.cursorWidth,
      cursorHeight: widget.cursorHeight,
      cursorRadius: widget.cursorRadius,
      cursorColor: widget.cursorColor,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
      textCapitalization: widget.textCapitalization,
      onTap: widget.onTap,
      autocorrect: widget.autocorrect,
      enableSuggestions: widget.enableSuggestions,
      inputFormatters: widget.inputFormatters,
      contentInsertionConfiguration: widget.contentInsertionConfiguration,
      keyboardType: TextInputType.multiline,
      textInputAction: submitsFromKeyboard
          ? TextInputAction.send
          : TextInputAction.newline,
      // Keep focus and the soft keyboard after sending.
      onEditingComplete: submitsFromKeyboard ? () {} : null,
      onSubmitted: submitsFromKeyboard ? (_) => submit() : null,
      decoration: _hidingHint(
        widget.decoration ??
            InputDecoration(
              hintText: widget.placeholder,
              // Room for the quote bar and block panels beside the text.
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
      ),
    );

    // Read below the bridge, which may supply the theme. Behind the text,
    // opaque panel colours leave it readable; a fill would cover them.
    final decorated = Builder(
      builder: (context) => RichDecorations(
        controller: controller,
        paintBehindText:
            !(widget.decoration?.filled ??
                InputDecorationTheme.of(context).filled),
        child: field,
      ),
    );

    Widget body = RichToolbarHost(
      controller: controller,
      focusNode: _focusNode,
      scrollController: _scroll,
      showOnSelection: (widget.showToolbar ?? _isDesktop) && !widget.readOnly,
      items: items,
      builder: widget.toolbarBuilder,
      child: RichSuggestionsHost(
        suggestions: _suggestions!,
        focusNode: _focusNode,
        placement: widget.suggestionPlacement,
        maxWidth: widget.suggestionsMaxWidth,
        maxHeight: widget.suggestionsMaxHeight,
        builder: widget.suggestionsBuilder,
        child: decorated,
      ),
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

    return MaterialUiBridge(
      theme: widget.materialTheme,
      child: RichComposerShortcuts(
        controller: controller,
        shortcuts: widget.shortcuts,
        extraShortcuts: _keyBindings,
        exitKeys: widget.exitKeys,
        child: body,
      ),
    );
  }
}
