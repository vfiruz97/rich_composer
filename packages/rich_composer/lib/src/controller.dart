import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';
import 'package:rich_composer_core/rich_composer_core.dart' as core;

import 'feature.dart';
import 'history.dart';
import 'registry.dart';
import 'span_builder.dart';
import 'theme.dart';
import 'trigger.dart';

/// What a paste is about to insert, given to a [PasteHandler].
class PasteRequest {
  /// Creates a request.
  const PasteRequest({
    required this.text,
    required this.fragment,
    required this.controller,
  });

  /// The plain text on the system clipboard, if any.
  final String? text;

  /// The styled fragment, when [text] was copied from a composer in this
  /// app.
  final RichValue? fragment;

  /// The controller being pasted into.
  final RichComposerController controller;
}

/// Decides what a paste inserts. Return null for the default behaviour, or
/// a value to insert instead; an empty value cancels the paste.
///
/// This is the place to read richer clipboard formats with a plugin of your
/// choice:
///
/// ```dart
/// pasteHandler: (request) async {
///   final html = await myClipboard.readHtml();
///   return html == null ? null : const HtmlCodec.foreign().decode(html);
/// },
/// ```
typedef PasteHandler = FutureOr<RichValue?> Function(PasteRequest request);

/// Writes a copied [fragment] to the clipboard. Return true when it did, or
/// false to let the controller write the plain text.
///
/// ```dart
/// copyHandler: (fragment) async {
///   await myClipboard.write(
///     text: fragment.text,
///     html: const HtmlCodec().encode(fragment),
///   );
///   return true;
/// },
/// ```
typedef CopyHandler = FutureOr<bool> Function(RichValue fragment);

/// What caused a change of the composer's value.
enum ChangeCause {
  /// The user typed, deleted, pasted or used the IME in the field.
  input,

  /// A formatting command, from a shortcut, the toolbar or the app.
  command,

  /// The app replaced the value (`richValue =`, `text =`, `clear`, `decode`).
  programmatic,

  /// Undo or redo.
  history,
}

/// The state of a style for the current selection, for toolbar buttons.
enum StyleState {
  /// The whole selection has the style, or it applies to text typed next.
  on,

  /// No part of the selection has the style.
  off,

  /// Part of the selection has the style.
  mixed,

  /// The style cannot be applied here, for example bold inside code.
  disabled,
}

/// A change of value, delivered on [RichComposerController.changes].
@immutable
class RichChange {
  /// Creates a change record.
  const RichChange(this.before, this.after, this.cause);

  /// The value before the change.
  final RichValue before;

  /// The value after the change.
  final RichValue after;

  /// What caused it.
  final ChangeCause cause;
}

/// A [TextEditingController] whose value is plain text plus entity ranges.
///
/// It works with a stock [TextField], which keeps IME, autocorrect, selection
/// handles and accessibility intact:
///
/// ```dart
/// final controller = RichComposerController();
/// TextField(controller: controller, maxLines: null);
///
/// controller.toggle(TypeIds.bold);     // style the selection
/// print(controller.rawText);           // plain text
/// print(controller.encode(const EntitiesJsonCodec())); // text + entities
/// ```
///
/// Every capability comes from a [ComposerFeature]; pass [features] to pick
/// them. The controller can also be used with no widget at all.
class RichComposerController extends TextEditingController {
  /// Creates a controller.
  ///
  /// Start from a rich [value] or from plain [text], not both.
  RichComposerController({
    RichValue? value,
    String? text,
    List<ComposerFeature>? features,
    this.onBeforeChange,
    this.markdownShortcuts = true,
    this.disabledInputRules = const {},
    this.parseMarkdownOnPaste = false,
    this.pasteHandler,
    this.copyHandler,
    int historyLimit = 100,
    Duration typingUndoWindow = const Duration(milliseconds: 500),
  }) : assert(value == null || text == null),
       _features = List.unmodifiable(features ?? ComposerFeature.defaults),
       _history = ComposerHistory(
         limit: historyLimit,
         coalesce: typingUndoWindow,
       ),
       super(text: value?.text ?? text) {
    _registry = ComposerRegistry(_features);
    _rich = normalize(value ?? RichValue(text ?? ''), _registry.types);
  }

  /// Whether Markdown typed in the field is converted, so that `**text**`
  /// becomes bold. Switches every registered [InputRule] on or off.
  bool markdownShortcuts;

  /// Ids of typing rules that stay off while [markdownShortcuts] is on.
  ///
  /// ```dart
  /// RichComposerController(
  ///   disabledInputRules: {InputRuleIds.italicUnderscore},
  /// );
  /// ```
  Set<String> disabledInputRules;

  /// Whether pasted plain text is read as Markdown.
  bool parseMarkdownOnPaste;

  /// Decides what a paste inserts. See [PasteHandler].
  PasteHandler? pasteHandler;

  /// Takes over writing a copied fragment to the clipboard. See
  /// [CopyHandler].
  CopyHandler? copyHandler;

  /// Called before every change. Return `proposed` or null to accept it,
  /// `old` to veto it, or another value to rewrite it.
  ///
  /// ```dart
  /// onBeforeChange: (old, proposed, cause) =>
  ///     proposed.text.length > 4096 ? old : proposed,
  /// ```
  ChangeInterceptor? onBeforeChange;

  List<ComposerFeature> _features;
  late ComposerRegistry _registry;
  late RichValue _rich;
  final ComposerHistory _history;
  final StreamController<RichChange> _changes =
      StreamController<RichChange>.broadcast(sync: true);

  Set<String>? _pending;
  Map<String, Map<String, Object?>> _pendingData = const {};
  int _decorationLayers = 0;
  bool _applying = false;
  _SpanCache? _spanCache;
  TextRange? _highlight;
  final ValueNotifier<TriggerState?> _trigger = ValueNotifier<TriggerState?>(
    null,
  );
  final StreamController<RichValue> _submissions =
      StreamController<RichValue>.broadcast(sync: true);
  (String, int)? _suppressedTrigger;

  /// The trigger that matches the text before the caret, or null. Drives the
  /// suggestion popup.
  ///
  /// ```dart
  /// controller.activeTrigger.addListener(() {
  ///   final state = controller.activeTrigger.value;
  ///   print(state?.query);
  /// });
  /// ```
  ValueListenable<TriggerState?> get activeTrigger => _trigger;

  /// Values that a feature asked to send at once, for example a command
  /// picked with [SubmitNow]. `RichComposer` forwards them to `onSubmit`.
  Stream<RichValue> get submissions => _submissions.stream;

  /// The id of the toolbar item whose panel is open, or null.
  ///
  /// Setting it asks the toolbar to replace its buttons with that item's
  /// panel, for example the link editor. It needs a non-empty selection.
  ///
  /// ```dart
  /// controller.toolbarPanel.value = TypeIds.link;
  /// ```
  final ValueNotifier<String?> toolbarPanel = ValueNotifier<String?>(null);

  /// A range drawn like an inactive selection, or null.
  ///
  /// Toolbar panels set it so the user still sees what will be changed while
  /// another field, such as the URL input, has the focus.
  TextRange? get highlightRange => _highlight;
  set highlightRange(TextRange? range) {
    if (range == _highlight) return;
    _highlight = range;
    _spanCache = null;
    notifyListeners();
  }

  // ---- features ----

  /// The features in use. Assigning a new list re-registers everything on the
  /// live controller; entities of removed types stay stored and render plain.
  List<ComposerFeature> get features => _features;
  set features(List<ComposerFeature> value) {
    _features = List.unmodifiable(value);
    _registry = ComposerRegistry(_features);
    _rich = normalize(_rich, _registry.types);
    _pending = null;
    _spanCache = null;
    _updateTrigger();
    notifyListeners();
  }

  /// What the features registered: types, stylers, commands and shortcuts.
  ComposerRegistry get registry => _registry;

  /// The registered feature of type [T], or null.
  ///
  /// ```dart
  /// final link = controller.feature<LinkFeature>();
  /// ```
  T? feature<T extends ComposerFeature>() {
    for (final f in _features) {
      if (f is T) return f;
    }
    return null;
  }

  // ---- read ----

  /// The plain text, same as [text].
  String get rawText => _rich.text;

  /// The entities over [rawText]. Unmodifiable.
  List<Entity> get entities => _rich.entities;

  /// The text and entities as one immutable value.
  RichValue get richValue => _rich;

  /// Replaces the whole value. The caret moves to the end.
  set richValue(RichValue value) {
    _commit(
      normalize(value, _registry.types),
      TextSelection.collapsed(offset: value.text.length),
      ChangeCause.programmatic,
    );
  }

  /// Whether the text is empty or only whitespace.
  bool get isBlank => _rich.text.trim().isEmpty;

  /// Converts the value with [codec].
  ///
  /// ```dart
  /// final json = controller.encode(const EntitiesJsonCodec());
  /// ```
  ///
  /// With [includeDetected] the entities found by detectors, such as typed
  /// web addresses, are part of the output.
  T encode<T>(
    RichCodec<T> codec, {
    bool trim = false,
    bool includeDetected = false,
  }) {
    final value = includeDetected ? valueWithDetected : _rich;
    return codec.encode(trim ? trimValue(value, _registry.types) : value);
  }

  /// The entities currently found by the registered detectors. They are
  /// drawn in the field but are not part of [entities].
  List<Entity> get detected {
    if (!identical(_detectedFor, _rich)) {
      _detectedFor = _rich;
      final detectors = _registry.detectors;
      _detected = detectors.isEmpty
          ? const []
          : detectEntities(_rich, detectors, _registry.types);
    }
    return _detected;
  }

  /// [richValue] together with the [detected] entities.
  RichValue get valueWithDetected =>
      withDetected(_rich, detected, _registry.types);

  RichValue? _detectedFor;
  List<Entity> _detected = const [];

  /// Replaces the value with [input] parsed by [codec].
  void decode<T>(RichCodec<T> codec, T input) =>
      richValue = codec.decode(input);

  /// A stream of every value change with its cause.
  Stream<RichChange> get changes => _changes.stream;

  @override
  set text(String newText) => richValue = RichValue(newText);

  @override
  void clear() => richValue = RichValue.empty;

  // ---- selection state ----

  TextSelection get _selection {
    final s = selection;
    return s.isValid ? s : TextSelection.collapsed(offset: _rich.text.length);
  }

  /// The style ids that text typed at [offset] would take by the edge rules.
  Set<String> _inheritedAt(int offset) => {
    for (final e in _rich.entities)
      if (_inherits(e, offset)) e.type,
  };

  bool _inherits(Entity e, int offset) {
    final type = _registry.types.typeOf(e.type);
    if (type.kind != EntityKind.style) return false;
    return (e.start < offset && offset < e.end) ||
        (offset == e.end && type.edges.growsAtEnd) ||
        (offset == e.start && type.edges.growsAtStart);
  }

  /// The ids of the styles on [selection] (default: the current selection).
  ///
  /// For a range these are the styles covering all of it. For a caret they
  /// are the styles the next typed character will get.
  Set<String> stylesAt([TextSelection? selection]) {
    final s = selection ?? _selection;
    if (s.isCollapsed) {
      return selection == null && _pending != null
          ? Set.of(_pending!)
          : _inheritedAt(s.start);
    }
    return {
      for (final type in _registry.types.types)
        if (type.kind == EntityKind.style &&
            coverageOf(_rich, type.id, s.start, s.end, _registry.types) ==
                Coverage.full)
          type.id,
    };
  }

  /// The toggle state of [typeId] for the current selection.
  StyleState stateOf(String typeId) {
    final s = _selection;
    final types = _registry.types;
    if (!s.isCollapsed) {
      return switch (coverageOf(_rich, typeId, s.start, s.end, types)) {
        Coverage.full => StyleState.on,
        Coverage.partial => StyleState.mixed,
        Coverage.none => StyleState.off,
        Coverage.blocked => StyleState.disabled,
      };
    }
    final type = types.typeOf(typeId);
    final caret = s.start;
    for (final e in _rich.entities) {
      if (e.type == typeId) continue;
      final other = types.typeOf(e.type);
      final inside = switch (other.kind) {
        EntityKind.style => _inherits(e, caret),
        EntityKind.token => e.start < caret && caret < e.end,
        EntityKind.block => e.start <= caret && caret <= e.end,
      };
      if (!inside) continue;
      if (other.excludesType(type) ||
          (other.kind.index > type.kind.index &&
              EntityType.conflict(type, other))) {
        return StyleState.disabled;
      }
    }
    if (type.kind == EntityKind.block) {
      final on =
          _blockAt(typeId, caret) != null ||
          (_pending?.contains(typeId) ?? false);
      return on ? StyleState.on : StyleState.off;
    }
    return stylesAt().contains(typeId) ? StyleState.on : StyleState.off;
  }

  Entity? _blockAt(String typeId, int caret) {
    for (final e in _rich.entities) {
      if (e.type == typeId && e.start <= caret && caret <= e.end) return e;
    }
    return null;
  }

  /// The blocks that start with the next typed character, by type id, with
  /// the data their entity will get.
  ///
  /// A block cannot exist on an empty line. After a block is toggled there,
  /// or its marker typed, it waits here until a character arrives.
  /// `RichDecorations` draws its panel on the caret's line meanwhile.
  ///
  /// ```dart
  /// controller.toggle(TypeIds.quote); // on an empty line
  /// print(controller.pendingBlocks.keys); // (quote)
  /// ```
  Map<String, Map<String, Object?>> get pendingBlocks {
    final pending = _pending;
    final s = selection;
    if (pending == null || pending.isEmpty || !s.isValid || !s.isCollapsed) {
      return const {};
    }
    final text = _rich.text;
    final caret = s.start;
    if (caret > text.length ||
        !isLineStart(text, caret) ||
        !isLineEnd(text, caret)) {
      return const {};
    }
    final types = _registry.types;
    return {
      for (final id in pending)
        if (types.typeOf(id).kind == EntityKind.block &&
            _blockAt(id, caret) == null)
          id: _pendingData[id] ?? const {},
    };
  }

  // ---- leaving ----

  /// The block that holds the caret and reaches the edge of the text on the
  /// caret's line: the end of the text when [forward], its start otherwise.
  Entity? _edgeBlock(int caret, bool forward) {
    final text = _rich.text;
    final types = _registry.types;
    for (final e in _rich.entities) {
      if (types.typeOf(e.type).kind != EntityKind.block ||
          e.start > caret ||
          caret > e.end) {
        continue;
      }
      final atEdge = forward
          ? e.end == text.length && lineEndOf(text, caret) == text.length
          : e.start == 0 && lineStartOf(text, caret) == 0;
      if (atEdge) return e;
    }
    return null;
  }

  bool get _canLeave {
    final v = value;
    return v.selection.isValid &&
        v.selection.isCollapsed &&
        (!v.composing.isValid || v.composing.isCollapsed);
  }

  /// Whether [exitForward] would do anything.
  bool get canExitForward {
    if (!_canLeave) return false;
    final caret = selection.start;
    if (_edgeBlock(caret, true) != null) return true;
    return caret == _rich.text.length &&
        (_pending ?? _inheritedAt(caret)).isNotEmpty;
  }

  /// Whether [exitBackward] would do anything.
  bool get canExitBackward {
    if (!_canLeave) return false;
    final caret = selection.start;
    if (_edgeBlock(caret, false) != null) return true;
    return caret == 0 && (_pending ?? _inheritedAt(caret)).isNotEmpty;
  }

  /// Moves the caret out of what it is in, towards the end of the text.
  ///
  /// On the last line of a block that ends the text, a new line is added
  /// after the block and the caret goes there. At the very end of the text
  /// inside a style, the style stops applying to what is typed next.
  /// `RichComposerShortcuts` binds the down and right arrow keys to this, so
  /// a quote, a code block or monospace at the end of a message can be left
  /// from the keyboard.
  ///
  /// Returns false, and changes nothing, when there is nothing to leave.
  ///
  /// ```dart
  /// if (!controller.exitForward()) moveCaretDown();
  /// ```
  bool exitForward() => _exit(true);

  /// Moves the caret out of what it is in, towards the start of the text.
  ///
  /// On the first line of a block that starts the text, a new line is added
  /// before the block and the caret goes there. `RichComposerShortcuts`
  /// binds the up and left arrow keys to this.
  ///
  /// Returns false, and changes nothing, when there is nothing to leave.
  ///
  /// ```dart
  /// controller.exitBackward();
  /// ```
  bool exitBackward() => _exit(false);

  /// Whether [dropPending] would do anything: the caret is at the start of
  /// the text, on an empty line, with a block or a style waiting for the
  /// next character.
  bool get canDropPending {
    if (!_canLeave || selection.start != 0) return false;
    final pending = _pending;
    return pending != null && pending.isNotEmpty && isLineEnd(_rich.text, 0);
  }

  /// Drops the block and the styles that wait for the next character at
  /// the start of the text, where there is nothing left to delete.
  /// `RichComposerShortcuts` binds Backspace to this, so an empty code
  /// block, quote or style goes away with one more press.
  ///
  /// Returns false, and changes nothing, when nothing waits there.
  ///
  /// ```dart
  /// controller.toggle(TypeIds.quote); // in an empty field
  /// controller.dropPending(); // the quote is gone again
  /// ```
  bool dropPending() {
    if (!canDropPending) return false;
    _pending = {};
    notifyListeners();
    return true;
  }

  bool _exit(bool forward) {
    if (!(forward ? canExitForward : canExitBackward)) return false;
    final text = _rich.text;
    if (_edgeBlock(selection.start, forward) == null) {
      // Same offset, but what is typed next starts plain.
      _pending = {};
      notifyListeners();
      return true;
    }
    // Written directly: an insertion at the edge of a block would grow it.
    _commit(
      forward
          ? RichValue('$text\n', _rich.entities)
          : RichValue('\n$text', [
              for (final e in _rich.entities) e.moved(e.start + 1, e.end + 1),
            ]),
      TextSelection.collapsed(offset: forward ? text.length + 1 : 0),
      ChangeCause.command,
    );
    return true;
  }

  // ---- formatting ----

  /// Toggles style [typeId] on the selection.
  ///
  /// With a range: removes the style if all of the range has it, otherwise
  /// applies it to the whole range. With a caret: flips the style for the
  /// text typed next, leaving existing text untouched.
  void toggle(String typeId, {Map<String, Object?> data = const {}}) {
    final state = stateOf(typeId);
    if (state == StyleState.disabled) return;
    final s = _selection;
    if (s.isCollapsed &&
        _registry.types.typeOf(typeId).kind == EntityKind.block) {
      // A block always covers whole lines: toggle it for the caret's line.
      final start = lineStartOf(_rich.text, s.start);
      final end = lineEndOf(_rich.text, s.start);
      if (start < end) {
        setStyle(
          typeId,
          state != StyleState.on,
          range: TextRange(start: start, end: end),
          data: data,
        );
        return;
      }
      if (_blockAt(typeId, s.start) != null) return;
      // An empty line cannot hold an entity yet; the block starts with the
      // next typed character.
      final pending = _pending ?? _inheritedAt(s.start);
      _pending = pending.contains(typeId)
          ? (pending.toSet()..remove(typeId))
          : {...pending, typeId};
      _pendingData = {typeId: data};
      notifyListeners();
      return;
    }
    if (s.isCollapsed) {
      final pending = _pending ?? _inheritedAt(s.start);
      _pending = pending.contains(typeId)
          ? (pending.toSet()..remove(typeId))
          : {...pending, typeId};
      notifyListeners();
      return;
    }
    setStyle(typeId, state != StyleState.on, data: data);
  }

  /// Applies or removes style [typeId] on [range] (default: the selection).
  void setStyle(
    String typeId,
    bool on, {
    TextRange? range,
    Map<String, Object?> data = const {},
  }) {
    final r = _clamp(range ?? _selection);
    if (r.isCollapsed) return;
    final types = _registry.types;
    final next = on
        ? applyEntity(
            _rich,
            Entity(typeId, r.start, r.end, data),
            types,
            force: false,
          )
        : removeType(_rich, typeId, r.start, r.end, types);
    _commit(next, selection, ChangeCause.command, composing: value.composing);
  }

  /// Removes every style from [range] (default: the selection). Tokens and
  /// blocks are kept. With a caret, clears the styles for text typed next.
  void clearFormatting({TextRange? range}) {
    final r = _clamp(range ?? _selection);
    if (r.isCollapsed) {
      if (range == null && stylesAt().isNotEmpty) {
        _pending = {};
        notifyListeners();
      }
      return;
    }
    _commit(
      core.clearFormatting(_rich, r.start, r.end, _registry.types),
      selection,
      ChangeCause.command,
      composing: value.composing,
    );
  }

  /// Inserts [text] in place of [replacing] (default: the selection) and puts
  /// the caret after it.
  ///
  /// When [styles] is given the inserted text gets exactly those style ids;
  /// otherwise it takes the styles at the insertion point.
  void insertText(String text, {Set<String>? styles, TextRange? replacing}) {
    final r = _clamp(replacing ?? _selection);
    final edit = expandEditForTokens(
      _rich,
      TextEdit(r.start, r.end, text),
      _registry.types,
    );
    var next = reconcile(_rich, edit, _registry.types);
    next = _styleInserted(next, edit, styles ?? _pending);
    _commit(
      next,
      TextSelection.collapsed(offset: edit.start + text.length),
      ChangeCause.command,
    );
  }

  /// Inserts a rich [fragment] in place of [replacing] (default: the
  /// selection), keeping its entities, and puts the caret after it.
  void insertValue(RichValue fragment, {TextRange? replacing}) {
    final r = _clamp(replacing ?? _selection);
    final edit = expandEditForTokens(
      _rich,
      TextEdit(r.start, r.end, fragment.text),
      _registry.types,
    );
    _commit(
      insertFragment(_rich, edit.start, edit.end, fragment, _registry.types),
      TextSelection.collapsed(offset: edit.start + fragment.text.length),
      ChangeCause.command,
    );
  }

  TextRange _clamp(TextRange range) {
    final length = _rich.text.length;
    if (!range.isValid) return TextRange.collapsed(length);
    return TextRange(
      start: range.start.clamp(0, length),
      end: range.end.clamp(0, length),
    );
  }

  /// Gives the text inserted by [edit] exactly the dataless styles in
  /// [styles]; null leaves the styles the edge rules produced.
  RichValue _styleInserted(
    RichValue value,
    TextEdit edit,
    Set<String>? styles,
  ) {
    if (styles == null || edit.replacement.isEmpty) return value;
    final types = _registry.types;
    final from = edit.start;
    final to = edit.start + edit.replacement.length;
    var result = value;
    for (final e in value.inRange(from, to).toList()) {
      if (types.typeOf(e.type).kind == EntityKind.style &&
          e.data.isEmpty &&
          !styles.contains(e.type)) {
        result = removeType(result, e.type, from, to, types);
      }
    }
    for (final id in styles) {
      // Already there, for example a block that grew with the new line.
      if (result.entities.any((e) => e.type == id && e.covers(from, to))) {
        continue;
      }
      result = applyEntity(
        result,
        Entity(id, from, to, _pendingData[id] ?? const {}),
        types,
        force: false,
      );
    }
    return result;
  }

  // ---- tokens ----

  /// The token whose interior contains [offset], or null. The caret never
  /// rests there; this is for hit testing.
  Entity? tokenAt(int offset) {
    for (final e in _rich.entities) {
      if (e.start >= offset) break;
      if (offset < e.end &&
          _registry.types.typeOf(e.type).kind == EntityKind.token) {
        return e;
      }
    }
    return null;
  }

  /// Inserts an atomic token of type [typeId] in place of [replacing]
  /// (default: the selection) and puts the caret after it.
  ///
  /// [display] is the exact text the token occupies. It is stored in the
  /// entity data, together with [data].
  ///
  /// ```dart
  /// controller.insertToken(TypeIds.mention, display: '@Ann', data: {'id': 42});
  /// ```
  void insertToken(
    String typeId, {
    required String display,
    Map<String, Object?> data = const {},
    TextRange? replacing,
    bool trailingSpace = true,
  }) {
    if (display.isEmpty) return;
    final types = _registry.types;
    final r = _clamp(replacing ?? _selection);
    var edit = expandEditForTokens(
      _rich,
      TextEdit(r.start, r.end, display),
      types,
    );
    final text = _rich.text;
    final spaceFollows =
        edit.end < text.length &&
        (text.codeUnitAt(edit.end) == 0x20 ||
            text.codeUnitAt(edit.end) == 0x0A);
    final addSpace = trailingSpace && !spaceFollows;
    if (addSpace) edit = TextEdit(edit.start, edit.end, '$display ');

    var next = reconcile(_rich, edit, types);
    final tokenEnd = edit.start + display.length;
    next = applyEntity(
      next,
      Entity(typeId, edit.start, tokenEnd, {
        ...data,
        EntityKeys.display: display,
      }),
      types,
    );
    if (addSpace) {
      // The space after a token is always plain.
      next = core.clearFormatting(next, tokenEnd, tokenEnd + 1, types);
    }
    _commit(
      next,
      TextSelection.collapsed(offset: trailingSpace ? tokenEnd + 1 : tokenEnd),
      ChangeCause.command,
    );
  }

  /// Moves a caret or selection edge out of a token: a caret goes to the
  /// nearer edge (or across, when it stepped in from an edge), and a range
  /// grows to include the whole token.
  TextSelection _snapSelection(TextSelection s, TextSelection old) {
    if (!s.isValid) return s;
    if (s.isCollapsed) {
      final token = tokenAt(s.start);
      if (token == null) return s;
      final int target;
      if (old.isValid && old.isCollapsed && old.start == token.start) {
        target = token.end;
      } else if (old.isValid && old.isCollapsed && old.start == token.end) {
        target = token.start;
      } else {
        target = s.start - token.start < token.end - s.start
            ? token.start
            : token.end;
      }
      return TextSelection.collapsed(offset: target, affinity: s.affinity);
    }
    final first = tokenAt(s.start);
    final last = tokenAt(s.end);
    if (first == null && last == null) return s;
    final start = first?.start ?? s.start;
    final end = last?.end ?? s.end;
    return s.baseOffset <= s.extentOffset
        ? s.copyWith(baseOffset: start, extentOffset: end)
        : s.copyWith(baseOffset: end, extentOffset: start);
  }

  // ---- triggers ----

  /// Replaces the active trigger's text with the result of picking [item].
  /// [state] must be the current value of [activeTrigger].
  void pickSuggestion(TriggerState state, Object? item) =>
      applySuggestion(state, state.spec.pick(item, state.query));

  /// Applies [result] to the active trigger's text. [state] must be the
  /// current value of [activeTrigger].
  ///
  /// A [ShowSuggestions] result changes nothing here; it is the popup that
  /// shows the new items.
  ///
  /// ```dart
  /// controller.applySuggestion(state, const InsertText('👍'));
  /// ```
  void applySuggestion(TriggerState state, TriggerResult result) {
    if (_trigger.value != state) return;
    _applyTriggerResult(result, state.range, true);
  }

  /// Closes the active trigger without changing the text. It stays closed
  /// until its trigger character is deleted or the caret moves to another
  /// word.
  void dismissTrigger() {
    final state = _trigger.value;
    if (state == null) return;
    _suppressedTrigger = (state.spec.id, state.range.start);
    _setTrigger(null);
  }

  void _applyTriggerResult(TriggerResult result, TextRange range, bool space) {
    switch (result) {
      case InsertToken():
        insertToken(
          result.typeId,
          display: result.token.display,
          data: result.token.data,
          replacing: range,
          trailingSpace: space && result.trailingSpace,
        );
      case InsertText():
        insertText(result.text, replacing: range);
      case SubmitNow():
        insertText('', replacing: range);
        _submissions.add(result.value);
      case CloseSuggestions():
        if (result.removeText) {
          insertText('', replacing: range);
        } else {
          dismissTrigger();
        }
      case ShowSuggestions():
        break;
    }
  }

  void _setTrigger(TriggerState? state) {
    if (_trigger.value == state) return;
    _trigger.value = state;
    _spanCache = null;
    notifyListeners();
  }

  void _updateTrigger() {
    final state = _matchTrigger();
    final suppressed = _suppressedTrigger;
    if (suppressed != null) {
      if (state != null &&
          state.spec.id == suppressed.$1 &&
          state.range.start == suppressed.$2) {
        return _setTrigger(null);
      }
      _suppressedTrigger = null;
    }
    _setTrigger(state);
  }

  TriggerState? _matchTrigger() {
    final triggers = _registry.triggers;
    if (triggers.isEmpty) return null;
    final v = super.value;
    final s = v.selection;
    if (!s.isValid || !s.isCollapsed) return null;
    if (v.composing.isValid && !v.composing.isCollapsed) return null;
    final text = v.text;
    final caret = s.start;
    final types = _registry.types;

    for (final spec in triggers) {
      final length = spec.char.length;
      final lowest = caret - spec.maxQueryLength - length;
      for (var i = caret - length; i >= 0 && i >= lowest; i--) {
        final unit = text.codeUnitAt(i);
        if (unit == 0x0A) break;
        if (text.startsWith(spec.char, i)) {
          final query = text.substring(i + length, caret);
          if (_positionOk(spec.position, text, i) &&
              spec.accepts(query) &&
              !_triggerBlocked(spec, i, caret, types)) {
            if (query.length < spec.minQueryLength) break;
            return TriggerState(spec, query, TextRange(start: i, end: caret));
          }
        }
        if (!spec.allowSpaces && (unit == 0x20 || unit == 0x09)) break;
      }
    }
    return null;
  }

  static bool _positionOk(TriggerPosition position, String text, int index) {
    if (index == 0) return true;
    final before = text.codeUnitAt(index - 1);
    return switch (position) {
      TriggerPosition.anywhere => true,
      TriggerPosition.wordStart =>
        before == 0x20 || before == 0x0A || before == 0x09 || before == 0xA0,
      TriggerPosition.lineStart => before == 0x0A,
      TriggerPosition.textStart => false,
    };
  }

  bool _triggerBlocked(
    TriggerSpec<Object?> spec,
    int start,
    int end,
    EntityRegistry types,
  ) {
    final target = spec.typeId == null ? null : types.typeOf(spec.typeId!);
    for (final e in _rich.entities) {
      if (e.start > end) break;
      if (!e.overlaps(start, end)) continue;
      final type = types.typeOf(e.type);
      if (type.kind == EntityKind.token) return true;
      if (target != null && type.excludesType(target)) return true;
    }
    return false;
  }

  // ---- history ----

  /// Whether [undo] would change anything.
  bool get canUndo => _history.canUndo;

  /// Whether [redo] would change anything.
  bool get canRedo => _history.canRedo;

  /// Restores the previous value, entities included.
  void undo() => _restore(_history.undo(_snapshot()));

  /// Reapplies the value undone last.
  void redo() => _restore(_history.redo(_snapshot()));

  HistoryEntry _snapshot() => HistoryEntry(_rich, selection);

  void _restore(HistoryEntry? entry) {
    if (entry == null) return;
    _commit(entry.value, entry.selection, ChangeCause.history);
  }

  // ---- the single mutation path ----

  @override
  set value(TextEditingValue newValue) {
    if (_applying) {
      super.value = newValue;
      return;
    }
    final old = super.value;
    if (newValue.text == old.text) {
      var adjusted = newValue;
      if (newValue.selection != old.selection) {
        _pending = null;
        _history.breakBurst();
        final composing =
            newValue.composing.isValid && !newValue.composing.isCollapsed;
        if (!composing) {
          final snapped = _snapSelection(newValue.selection, old.selection);
          if (snapped != newValue.selection) {
            adjusted = newValue.copyWith(selection: snapped);
          }
        }
      }
      super.value = adjusted;
      _updateTrigger();
      return;
    }

    final types = _registry.types;
    final sel = newValue.selection;
    var edit = TextEdit.diff(
      old.text,
      newValue.text,
      caret: sel.isValid && sel.isCollapsed ? sel.baseOffset : null,
    )!;
    var selection = sel;
    var composing = newValue.composing;
    final isComposing = composing.isValid && !composing.isCollapsed;
    var expand = !isComposing;
    if (expand &&
        edit.replacement.isEmpty &&
        old.selection.isValid &&
        old.selection.isCollapsed &&
        old.selection.start == edit.end) {
      // A backspace right after a token follows the type's delete mode.
      final token = _tokenEndingAt(edit.end);
      if (token != null) {
        switch (types.typeOf(token.type).tokenDeleteMode) {
          case TokenDeleteMode.removeWhole:
            break;
          case TokenDeleteMode.selectThenRemove:
            super.value = old.copyWith(
              selection: TextSelection(
                baseOffset: token.start,
                extentOffset: token.end,
              ),
              composing: TextRange.empty,
            );
            return;
          case TokenDeleteMode.degradeToText:
            expand = false;
        }
      }
    }
    if (expand) {
      // Token atomicity is deferred until an IME composition commits.
      final expanded = expandEditForTokens(_rich, edit, types);
      if (expanded != edit) {
        edit = expanded;
        selection = TextSelection.collapsed(
          offset: edit.start + edit.replacement.length,
        );
        composing = TextRange.empty;
      }
    }
    if (!isComposing &&
        edit.isInsertion &&
        edit.replacement == '\n' &&
        _leaveBlock(edit.start)) {
      return;
    }

    RichValue next;
    final copied = _copied;
    if (!isComposing &&
        copied != null &&
        !copied.isPlain &&
        edit.replacement.length > 1 &&
        edit.replacement == copied.text &&
        !_plainOnly(edit.start, edit.end)) {
      // A paste that did not go through [paste], such as one from the
      // system menu: the text matches what was copied here, so its entities
      // come back with it.
      next = insertFragment(
        _rich,
        edit.start,
        edit.end,
        _registered(copied),
        types,
      );
    } else {
      next = reconcile(_rich, edit, types);
      next = _styleInserted(next, edit, _pending);
    }
    final before = _trigger.value;
    // A deletion that empties the text, or joins two lines, leaves behind
    // what was waiting for the next character: the block or the styles
    // belonged to text that is gone.
    final dropsPending =
        !isComposing &&
        edit.replacement.isEmpty &&
        (next.text.isEmpty ||
            old.text.substring(edit.start, edit.end).contains('\n'));
    _commit(
      next,
      selection,
      ChangeCause.input,
      composing: composing,
      keepPending: !dropsPending,
    );

    if (!isComposing &&
        edit.replacement.length == 1 &&
        selection.isCollapsed &&
        selection.start == edit.start + 1 &&
        identical(_rich, next) &&
        _applyInputRules(selection.start)) {
      return;
    }

    // A query ended with whitespace without a pick: let the trigger convert
    // what was typed, for example `#topic` into a hashtag.
    if (before != null &&
        !isComposing &&
        before.query.isNotEmpty &&
        edit.isInsertion &&
        edit.start == before.range.end &&
        edit.replacement.isNotEmpty &&
        edit.replacement.trim().isEmpty &&
        _rich.text.startsWith(edit.replacement, edit.start) &&
        _trigger.value?.range.start != before.range.start) {
      final result = before.spec.unmatched(before.query);
      if (result != null) {
        _applyTriggerResult(result, before.range, false);
        if (result is! SubmitNow) {
          // The caret belongs after the whitespace the user typed.
          final caret = this.selection.start + edit.replacement.length;
          if (caret <= _rich.text.length) {
            this.selection = TextSelection.collapsed(offset: caret);
          }
        }
      }
    }
  }

  /// A line break typed on the empty last line of a block ends the block
  /// there instead of adding another line to it. This is how the caret
  /// leaves a quote or a code block.
  bool _leaveBlock(int at) {
    final text = _rich.text;
    if (at == 0 || text.codeUnitAt(at - 1) != 0x0A || !isLineEnd(text, at)) {
      return false;
    }
    final types = _registry.types;
    for (final e in _rich.entities) {
      if (e.end != at || types.typeOf(e.type).kind != EntityKind.block) {
        continue;
      }
      _commit(
        RichValue(text, [
          for (final other in _rich.entities)
            if (!identical(other, e))
              other
            else if (at - 1 > e.start)
              e.moved(e.start, at - 1),
        ]),
        TextSelection.collapsed(offset: at),
        ChangeCause.input,
      );
      return true;
    }
    return false;
  }

  /// Runs the typing rules on the text before [caret]. The rewrite is its
  /// own undo step, so one undo brings back the characters as typed.
  bool _applyInputRules(int caret) {
    if (!markdownShortcuts) return false;
    for (final rule in _registry.inputRules) {
      if (disabledInputRules.contains(rule.id)) continue;
      final result = rule.apply(_rich, caret, _registry.types);
      if (result == null) continue;
      _commit(
        normalize(result.value, _registry.types),
        TextSelection.collapsed(offset: result.caret),
        ChangeCause.command,
      );
      if (result.endedTypes.isNotEmpty || result.startedTypes.isNotEmpty) {
        final inherited = _inheritedAt(selection.start);
        if (result.startedTypes.isNotEmpty ||
            inherited.any(result.endedTypes.contains)) {
          _pending = inherited
            ..removeAll(result.endedTypes)
            ..addAll(result.startedTypes.keys);
          _pendingData = result.startedTypes;
          notifyListeners();
        }
      }
      return true;
    }
    return false;
  }

  // ---- clipboard ----

  /// The last fragment copied or cut from any composer in this app.
  static RichValue? _copied;

  static String _unixLines(String text) => text.replaceAll('\r\n', '\n');

  RichValue _registered(RichValue value) {
    final types = _registry.types;
    if (value.entities.every((e) => types.contains(e.type))) return value;
    return RichValue(value.text, [
      for (final e in value.entities)
        if (types.contains(e.type)) e,
    ]);
  }

  /// Whether text put in `[start, end)` lands inside a type that takes no
  /// pasted formatting: literal text such as inline code, or a type that
  /// excludes every style, such as a code block.
  bool _plainOnly(int start, int end) {
    final types = _registry.types;
    for (final e in _rich.entities) {
      final type = types.typeOf(e.type);
      if (type.kind == EntityKind.token) continue;
      if (!type.literal &&
          !type.excludes.contains(EntityType.anyStyle) &&
          !type.excludes.contains(EntityType.any)) {
        continue;
      }
      final inside = e.start < start || type.edges.growsAtStart;
      final before = end < e.end || type.edges.growsAtEnd;
      if (e.start <= start && end <= e.end && inside && before) return true;
    }
    return false;
  }

  /// Copies the selection: plain text to the system clipboard, and the
  /// styled fragment to an in-app clipboard that [paste] restores exactly.
  ///
  /// Returns false when nothing is selected.
  Future<bool> copy() async {
    final s = selection;
    if (!s.isValid || s.isCollapsed) return false;
    final fragment = sliceValue(_rich, s.start, s.end, _registry.types);
    _copied = fragment;
    final handled = await copyHandler?.call(fragment) ?? false;
    if (!handled) await Clipboard.setData(ClipboardData(text: fragment.text));
    return true;
  }

  /// Copies the selection like [copy] and removes it.
  Future<void> cut() async {
    final s = selection;
    if (!await copy()) return;
    if (selection == s) insertText('');
  }

  /// Pastes from the clipboard in place of the selection.
  ///
  /// A fragment copied from a composer in this app comes back with its
  /// entities. Other text is inserted as plain text with the styles at the
  /// caret, or parsed as Markdown with [parseMarkdownOnPaste]. A
  /// [pasteHandler] can replace all of that. Inside inline code a paste is
  /// always plain.
  Future<void> paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text == null ? null : _unixLines(data!.text!);
    final copied = _copied;
    final own = copied != null && _unixLines(copied.text) == text
        ? copied
        : null;
    final custom = await pasteHandler?.call(
      PasteRequest(text: text, fragment: own, controller: this),
    );
    final RichValue? incoming;
    if (custom != null) {
      incoming = custom;
    } else if (own != null) {
      incoming = own;
    } else if (text == null || text.isEmpty) {
      incoming = null;
    } else if (parseMarkdownOnPaste) {
      incoming = const MarkdownCodec().decode(text);
    } else {
      incoming = RichValue(text);
    }
    if (incoming != null) insertPasted(incoming);
  }

  /// Inserts [incoming] the way a paste does: entities of types this
  /// controller does not have are dropped, and inside inline code only the
  /// text is kept.
  void insertPasted(RichValue incoming) {
    if (incoming.text.isEmpty) return;
    final r = _clamp(_selection);
    final kept = _registered(incoming);
    if (kept.isPlain || _plainOnly(r.start, r.end)) {
      insertText(kept.text);
    } else {
      insertValue(kept);
    }
  }

  Entity? _tokenEndingAt(int offset) {
    for (final e in _rich.entities) {
      if (e.end == offset &&
          _registry.types.typeOf(e.type).kind == EntityKind.token) {
        return e;
      }
    }
    return null;
  }

  void _commit(
    RichValue next,
    TextSelection selection,
    ChangeCause cause, {
    TextRange composing = TextRange.empty,
    bool keepPending = false,
  }) {
    final before = _rich;
    final beforeSelection = super.value.selection;

    var proposed = next;
    for (final interceptor in _registry.interceptors) {
      proposed = interceptor(before, proposed, cause) ?? proposed;
    }
    proposed = onBeforeChange?.call(before, proposed, cause) ?? proposed;

    if (!identical(proposed, next)) {
      if (identical(proposed, before) || proposed == before) {
        // Vetoed: keep everything as it was.
        proposed = before;
        selection = beforeSelection;
        composing = TextRange.empty;
      } else {
        proposed = normalize(proposed, _registry.types);
        if (proposed.text != next.text) composing = TextRange.empty;
      }
    }

    final length = proposed.text.length;
    if (selection.isValid &&
        (selection.start > length || selection.end > length)) {
      selection = TextSelection(
        baseOffset: selection.baseOffset.clamp(0, length),
        extentOffset: selection.extentOffset.clamp(0, length),
      );
    }
    if (composing.isValid && composing.end > length) {
      composing = TextRange.empty;
    }

    final changed = proposed != before;
    if (changed && cause != ChangeCause.history) {
      _history.record(
        HistoryEntry(before, beforeSelection),
        typing: cause == ChangeCause.input,
      );
    }
    if (!keepPending) _pending = null;
    _rich = proposed;
    if (changed) _spanCache = null;

    final editing = TextEditingValue(
      text: proposed.text,
      selection: selection,
      composing: composing,
    );
    final notifies = editing != super.value;
    _applying = true;
    try {
      super.value = editing;
    } finally {
      _applying = false;
    }
    _updateTrigger();
    if (changed) {
      if (!notifies) notifyListeners();
      _changes.add(RichChange(before, proposed, cause));
    }
  }

  // ---- rendering ----

  /// Builds a styled span of the value for read-only display elsewhere.
  ///
  /// ```dart
  /// Text.rich(controller.toSpan(context));
  /// ```
  InlineSpan toSpan(BuildContext context, {TextStyle? style}) => buildRichSpan(
    value: valueWithDetected,
    stylers: _registry,
    theme: RichComposerTheme.of(context),
    style: style,
  );

  /// Tells the controller that a `RichDecorations` widget paints entity
  /// backgrounds, so the text itself is drawn without them. Call
  /// [detachDecorations] when the widget goes away.
  void attachDecorations() {
    _decorationLayers++;
    _spanCache = null;
  }

  /// Reverses [attachDecorations].
  void detachDecorations() {
    _decorationLayers--;
    _spanCache = null;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final theme = RichComposerTheme.of(context);
    final composing = withComposing && value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;
    final cache = _spanCache;
    if (cache != null &&
        cache.style == style &&
        cache.theme == theme &&
        cache.composing == composing) {
      return cache.span;
    }
    final span = buildRichSpan(
      value: valueWithDetected,
      stylers: _registry,
      theme: theme,
      style: style,
      composing: composing,
      highlight: _highlight ?? TextRange.empty,
      trigger: _trigger.value?.range ?? TextRange.empty,
      decorationFallback: _decorationLayers == 0,
    );
    _spanCache = _SpanCache(span, style, theme, composing);
    return span;
  }

  @override
  void dispose() {
    _history.dispose();
    _changes.close();
    toolbarPanel.dispose();
    _trigger.dispose();
    _submissions.close();
    super.dispose();
  }
}

class _SpanCache {
  _SpanCache(this.span, this.style, this.theme, this.composing);
  final TextSpan span;
  final TextStyle? style;
  final RichComposerTheme theme;
  final TextRange composing;
}
