import 'dart:async';

import 'package:flutter/foundation.dart';

import 'controller.dart';
import 'trigger.dart';

/// Runs the searches of the active trigger and tracks the highlighted item.
///
/// `RichComposer` creates one for its popup. Create your own to drive a
/// custom suggestion UI:
///
/// ```dart
/// final suggestions = SuggestionsController(controller);
/// suggestions.addListener(() => print(suggestions.items));
/// ```
class SuggestionsController extends ChangeNotifier {
  /// Starts following [composer]'s active trigger.
  SuggestionsController(this.composer) {
    composer.activeTrigger.addListener(_onTrigger);
    _onTrigger();
  }

  /// The composer whose triggers are followed.
  final RichComposerController composer;

  TriggerState? _trigger;
  List<Object?> _items = const [];
  int _highlighted = 0;
  bool _loading = false;
  int _sequence = 0;
  Timer? _debounce;

  /// The trigger the current [items] belong to, or null.
  TriggerState? get trigger => _trigger;

  /// The results of the latest finished search.
  List<Object?> get items => _items;

  /// Index of the highlighted item.
  int get highlighted => _highlighted;

  /// Whether a search is running.
  bool get loading => _loading;

  /// Whether a popup should be shown: a trigger is active and there are
  /// results, or the trigger has an empty-state builder.
  bool get isOpen {
    final trigger = _trigger;
    if (trigger == null) return false;
    return _items.isNotEmpty ||
        (!_loading && trigger.spec.emptyBuilder != null);
  }

  void _onTrigger() {
    final state = composer.activeTrigger.value;
    final previous = _trigger;
    _trigger = state;
    _debounce?.cancel();
    final sequence = ++_sequence;

    if (state == null) {
      _items = const [];
      _highlighted = 0;
      _loading = false;
      notifyListeners();
      return;
    }
    if (previous == null || !identical(previous.spec, state.spec)) {
      _items = const [];
      _highlighted = 0;
    }
    _loading = true;
    notifyListeners();

    if (state.spec.debounce == Duration.zero) {
      _search(state, sequence);
    } else {
      _debounce = Timer(state.spec.debounce, () => _search(state, sequence));
    }
  }

  Future<void> _search(TriggerState state, int sequence) async {
    List<Object?> result;
    try {
      final pending = state.spec.runSearch(state.query);
      result = pending is Future ? await pending : pending;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'rich_composer',
          context: ErrorDescription('while searching "${state.query}"'),
        ),
      );
      result = const [];
    }
    // A newer query was typed while this one was running.
    if (sequence != _sequence) return;
    _items = result;
    _highlighted = 0;
    _loading = false;
    notifyListeners();
  }

  /// Moves the highlight by [delta] items, wrapping around.
  void moveHighlight(int delta) {
    if (_items.isEmpty) return;
    _highlighted = (_highlighted + delta) % _items.length;
    notifyListeners();
  }

  /// Highlights the item at [index].
  void highlight(int index) {
    if (index == _highlighted || index < 0 || index >= _items.length) return;
    _highlighted = index;
    notifyListeners();
  }

  /// Picks [item]: the trigger text is replaced, or, when the pick leads to
  /// a second level ([ShowSuggestions]), [items] are.
  void pick(Object? item) {
    final state = _trigger;
    if (state == null) return;
    final result = state.spec.pick(item, state.query);
    if (result is ShowSuggestions) {
      // A search still running would overwrite the new level.
      _debounce?.cancel();
      _sequence++;
      _items = result.items;
      _highlighted = 0;
      _loading = false;
      notifyListeners();
      return;
    }
    composer.applySuggestion(state, result);
  }

  /// Picks the highlighted item. Returns false when there is none.
  bool pickHighlighted() {
    if (_trigger == null || _items.isEmpty) return false;
    pick(_items[_highlighted]);
    return true;
  }

  /// Closes the popup, keeping the typed text.
  void dismiss() => composer.dismissTrigger();

  @override
  void dispose() {
    _debounce?.cancel();
    _sequence++;
    composer.activeTrigger.removeListener(_onTrigger);
    super.dispose();
  }
}
