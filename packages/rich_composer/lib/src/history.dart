import 'dart:async';

import 'package:flutter/services.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

/// One undo step: a value and the selection that went with it.
class HistoryEntry {
  /// Creates an entry.
  const HistoryEntry(this.value, this.selection);

  /// The text and entities.
  final RichValue value;

  /// The selection at that moment.
  final TextSelection selection;
}

/// Undo and redo stacks of whole-value snapshots, so entities are restored
/// together with the text. Consecutive typing is coalesced into one step.
class ComposerHistory {
  /// Creates a history that keeps at most [limit] steps and merges typing
  /// that pauses for less than [coalesce].
  ComposerHistory({required this.limit, required this.coalesce});

  /// Maximum number of undo steps.
  final int limit;

  /// Idle time after which typing starts a new undo step.
  final Duration coalesce;

  final List<HistoryEntry> _undo = [];
  final List<HistoryEntry> _redo = [];
  Timer? _idle;

  /// Whether there is a step to undo.
  bool get canUndo => _undo.isNotEmpty;

  /// Whether there is a step to redo.
  bool get canRedo => _redo.isNotEmpty;

  /// Records that the state changed away from [before].
  void record(HistoryEntry before, {required bool typing}) {
    final merge = typing && (_idle?.isActive ?? false);
    if (!merge) {
      _undo.add(before);
      if (_undo.length > limit) _undo.removeAt(0);
    }
    _redo.clear();
    _idle?.cancel();
    _idle = typing ? Timer(coalesce, () {}) : null;
  }

  /// Ends the current typing burst, so the next keystroke is its own step.
  void breakBurst() {
    _idle?.cancel();
    _idle = null;
  }

  /// Steps back from [current]; returns the state to restore, or null.
  HistoryEntry? undo(HistoryEntry current) {
    if (_undo.isEmpty) return null;
    breakBurst();
    _redo.add(current);
    return _undo.removeLast();
  }

  /// Steps forward from [current]; returns the state to restore, or null.
  HistoryEntry? redo(HistoryEntry current) {
    if (_redo.isEmpty) return null;
    breakBurst();
    _undo.add(current);
    return _redo.removeLast();
  }

  /// Forgets every step.
  void clear() {
    breakBurst();
    _undo.clear();
    _redo.clear();
  }

  /// Releases the idle timer.
  void dispose() => breakBurst();
}
