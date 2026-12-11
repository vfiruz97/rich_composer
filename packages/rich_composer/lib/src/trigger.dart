import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

/// Where a trigger character must stand to open suggestions.
enum TriggerPosition {
  /// Anywhere in the text.
  anywhere,

  /// At the start of the text or after whitespace.
  wordStart,

  /// At the start of a line.
  lineStart,

  /// Only as the very first character of the text.
  textStart,
}

/// How the default popup lays out its items.
enum SuggestionLayout {
  /// A vertical list.
  list,

  /// One horizontally scrolling row, suited to emoji.
  strip,
}

/// The text and data of a token to insert.
///
/// ```dart
/// TokenData(display: '@Ann', data: {'id': 42});
/// ```
@immutable
class TokenData {
  /// Creates token data. [display] is the exact text placed in the field.
  const TokenData({required this.display, this.data = const {}});

  /// The characters the token occupies in the text.
  final String display;

  /// Extra JSON-compatible attributes stored on the entity.
  final Map<String, Object?> data;
}

/// What happens when a suggestion is picked.
sealed class TriggerResult {
  const TriggerResult();
}

/// Replace the trigger text with an atomic token.
class InsertToken extends TriggerResult {
  /// Inserts a token of type [typeId].
  const InsertToken(this.typeId, this.token, {this.trailingSpace = true});

  /// The token's entity type id.
  final String typeId;

  /// The token's text and data.
  final TokenData token;

  /// Whether a space follows the token.
  final bool trailingSpace;
}

/// Replace the trigger text with plain text, for example an emoji.
class InsertText extends TriggerResult {
  /// Inserts [text].
  const InsertText(this.text);

  /// The replacement text.
  final String text;
}

/// Remove the trigger text and submit [value] at once, for example a command
/// that is sent as soon as it is picked.
class SubmitNow extends TriggerResult {
  /// Submits [value].
  const SubmitNow(this.value);

  /// The value handed to the composer's `onSubmit`.
  final RichValue value;
}

/// Keep the trigger text and show [items] in place of the current
/// suggestions: a second level, such as the variants of an emoji or the
/// members of a group. Picking one of them calls the trigger's `onPick`
/// again.
///
/// ```dart
/// onPick: (emoji, query) => emoji.variants.isEmpty
///     ? InsertText(emoji.text)
///     : ShowSuggestions(emoji.variants),
/// ```
class ShowSuggestions extends TriggerResult {
  /// Shows [items], which must be of the trigger's item type.
  const ShowSuggestions(this.items);

  /// The items of the next level.
  final List<Object?> items;
}

/// Close the popup and insert nothing: the app takes over from here, for
/// example by opening its own picker.
///
/// ```dart
/// onPick: (category, query) {
///   openEmojiPanel(category);
///   return const CloseSuggestions();
/// },
/// ```
class CloseSuggestions extends TriggerResult {
  /// Closes the popup. With [removeText] the trigger character and the
  /// query are deleted; otherwise they stay as typed.
  const CloseSuggestions({this.removeText = true});

  /// Whether the trigger character and the query are deleted.
  final bool removeText;
}

/// A rule that watches the text before the caret, exposes a query while it
/// matches, and turns a picked suggestion into text or a token.
///
/// Mentions, commands, hashtags and emoji shortcodes are configurations of
/// this one mechanism. The app supplies [search] and [itemBuilder].
///
/// ```dart
/// TriggerSpec<User>(
///   id: 'mention',
///   char: '@',
///   search: (query) => api.searchMembers(query),
///   itemBuilder: (context, user, highlighted) => Text(user.name),
///   onPick: (user, query) => InsertToken(
///     'mention',
///     TokenData(display: '@${user.name}', data: {'id': user.id}),
///   ),
/// );
/// ```
class TriggerSpec<T> {
  /// Creates a trigger.
  TriggerSpec({
    required this.id,
    required this.char,
    required this.search,
    required this.itemBuilder,
    required this.onPick,
    this.position = TriggerPosition.wordStart,
    RegExp? queryPattern,
    this.minQueryLength = 0,
    this.maxQueryLength = 32,
    this.allowSpaces = false,
    this.debounce = Duration.zero,
    this.onUnmatchedCommit,
    this.layout = SuggestionLayout.list,
    this.emptyBuilder,
    this.typeId,
  }) : assert(char.isNotEmpty),
       queryPattern =
           queryPattern ??
           RegExp(
             allowSpaces ? r'[\p{L}\p{N}_ ]*' : r'[\p{L}\p{N}_]*',
             unicode: true,
           );

  /// Unique id of the trigger.
  final String id;

  /// The character (or short string) that starts the trigger, such as `@`.
  final String char;

  /// Where [char] must stand.
  final TriggerPosition position;

  /// The query must match this pattern from start to end. Defaults to
  /// Unicode letters, digits and underscore.
  final RegExp queryPattern;

  /// Shortest query that opens suggestions; 0 opens on the bare [char].
  final int minQueryLength;

  /// Longest query; beyond it the trigger closes.
  final int maxQueryLength;

  /// Whether the query may contain spaces, for names such as `John Sm`.
  final bool allowSpaces;

  /// Returns the suggestions for a query, synchronously or not.
  final FutureOr<List<T>> Function(String query) search;

  /// Delay between the last keystroke and [search].
  final Duration debounce;

  /// Builds one suggestion row.
  final Widget Function(BuildContext context, T item, bool highlighted)
  itemBuilder;

  /// Turns the picked item into a result.
  final TriggerResult Function(T item, String query) onPick;

  /// Called when the user ends a non-empty query with whitespace without
  /// picking. Return a result to convert the typed text anyway, for example
  /// `#topic` into a hashtag; null leaves it as plain text.
  final TriggerResult? Function(String query)? onUnmatchedCommit;

  /// Layout of the default popup.
  final SuggestionLayout layout;

  /// Shown when a search returns nothing. Without it the popup closes.
  final WidgetBuilder? emptyBuilder;

  /// The entity type this trigger inserts, if any. The trigger stays closed
  /// where that type cannot exist, such as inside inline code.
  final String? typeId;

  /// Whether [query] is acceptable for this trigger.
  bool accepts(String query) {
    if (query.length > maxQueryLength) return false;
    final match = queryPattern.matchAsPrefix(query);
    return match != null && match.end == query.length;
  }

  // The methods below call the typed callbacks from code that only knows a
  // `TriggerSpec<Object?>`; reading the function fields there would fail.

  /// Runs [search].
  FutureOr<List<Object?>> runSearch(String query) => search(query);

  /// Runs [itemBuilder] for an item returned by [runSearch].
  Widget buildItem(BuildContext context, Object? item, bool highlighted) =>
      itemBuilder(context, item as T, highlighted);

  /// Runs [onPick] for an item returned by [runSearch].
  TriggerResult pick(Object? item, String query) => onPick(item as T, query);

  /// Runs [onUnmatchedCommit].
  TriggerResult? unmatched(String query) => onUnmatchedCommit?.call(query);
}

/// A trigger that currently matches the text before the caret.
@immutable
class TriggerState {
  /// Creates a state.
  const TriggerState(this.spec, this.query, this.range);

  /// The matching trigger.
  final TriggerSpec<Object?> spec;

  /// The text typed after the trigger character.
  final String query;

  /// The range that a pick replaces: the trigger character plus the query.
  final TextRange range;

  @override
  bool operator ==(Object other) =>
      other is TriggerState &&
      identical(other.spec, spec) &&
      other.query == query &&
      other.range == range;

  @override
  int get hashCode => Object.hash(spec.id, query, range);

  @override
  String toString() => 'TriggerState(${spec.id}, "$query", $range)';
}
