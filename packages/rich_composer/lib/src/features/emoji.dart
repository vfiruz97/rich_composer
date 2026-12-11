import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../feature.dart';
import '../trigger.dart';

/// Emoji shortcodes: typing `:smi` opens a strip of matches, and picking one
/// replaces the shortcode with the emoji text. No entity is stored.
/// [onPick] can turn a pick into something else, such as a second strip of
/// variants.
///
/// ```dart
/// EmojiFeature<String>(
///   search: (query) => emojiByName.entries
///       .where((e) => e.key.startsWith(query))
///       .map((e) => e.value)
///       .toList(),
///   toText: (emoji) => emoji,
/// );
/// ```
class EmojiFeature<T> extends ComposerFeature {
  /// Creates the feature.
  const EmojiFeature({
    required this.search,
    required this.toText,
    this.itemBuilder,
    this.onPick,
    this.trigger = ':',
    this.minQueryLength = 2,
    this.maxQueryLength = 32,
    this.debounce = Duration.zero,
    this.layout = SuggestionLayout.strip,
  });

  /// Returns the emoji matching a shortcode prefix.
  final FutureOr<List<T>> Function(String query) search;

  /// The text inserted for a picked item, usually the emoji character.
  final String Function(T item) toText;

  /// Builds one suggestion. Defaults to the emoji text.
  final Widget Function(BuildContext context, T item, bool highlighted)?
  itemBuilder;

  /// Decides what a pick does. Return null to insert [toText] of the item,
  /// which is also what happens without this callback.
  ///
  /// This is the place to react to a pick: show a second level with
  /// [ShowSuggestions], or open a picker of your own and return
  /// [CloseSuggestions].
  ///
  /// ```dart
  /// onPick: (emoji, query) =>
  ///     emoji.tones.isEmpty ? null : ShowSuggestions(emoji.tones),
  /// ```
  final TriggerResult? Function(T item, String query)? onPick;

  /// The character that starts a shortcode.
  final String trigger;

  /// Shortest shortcode that opens suggestions.
  final int minQueryLength;

  /// Longest shortcode.
  final int maxQueryLength;

  /// Delay between the last keystroke and [search].
  final Duration debounce;

  /// Layout of the default popup.
  final SuggestionLayout layout;

  @override
  String get id => 'emoji';

  @override
  void register(FeatureRegistry registry) {
    registry.trigger(
      TriggerSpec<T>(
        id: id,
        char: trigger,
        minQueryLength: minQueryLength,
        maxQueryLength: maxQueryLength,
        debounce: debounce,
        layout: layout,
        queryPattern: RegExp(r'[\p{L}\p{N}_+\-]*', unicode: true),
        search: search,
        itemBuilder:
            itemBuilder ??
            (context, item, highlighted) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(toText(item), style: const TextStyle(fontSize: 22)),
            ),
        onPick: (item, query) =>
            onPick?.call(item, query) ?? InsertText(toText(item)),
      ),
    );
  }
}
