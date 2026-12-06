import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../feature.dart';
import '../span_builder.dart';
import '../theme.dart';
import '../trigger.dart';

/// An app-defined atomic token with a trigger character and suggestions.
///
/// A token is inserted by picking a suggestion, deletes as one unit, and the
/// caret never lands inside it. Mentions, commands and hashtags are built on
/// this class; use it directly for your own kinds, such as `$ticker`:
///
/// ```dart
/// TokenFeature<Ticker>(
///   typeId: 'acme.ticker',
///   trigger: r'$',
///   search: (query) => tickers.search(query),
///   toToken: (t) => TokenData(display: '\$${t.symbol}', data: {'isin': t.isin}),
///   itemBuilder: (context, t, highlighted) => ListTile(title: Text(t.symbol)),
///   style: (base, theme) => base.copyWith(color: Colors.green),
/// );
/// ```
class TokenFeature<T> extends ComposerFeature {
  /// Creates a token feature. The feature id is [typeId], so several token
  /// features can live on one controller.
  const TokenFeature({
    required this.typeId,
    required this.trigger,
    required this.search,
    required this.toToken,
    this.itemBuilder,
    this.style,
    this.position = TriggerPosition.wordStart,
    this.queryPattern,
    this.allowSpaces = false,
    this.minQueryLength = 0,
    this.maxQueryLength = 32,
    this.debounce = Duration.zero,
    this.excludes = const {EntityType.anyStyle},
    this.deleteMode = TokenDeleteMode.removeWhole,
    this.trailingSpace = true,
    this.fromQuery,
    this.layout = SuggestionLayout.list,
    this.emptyBuilder,
    this.semanticsName,
  });

  /// The entity type id of the token, namespaced for app types.
  final String typeId;

  /// The character that opens the suggestions.
  final String trigger;

  /// Returns the suggestions for a query.
  final FutureOr<List<T>> Function(String query) search;

  /// Turns a picked item into the token's text and data.
  final TokenData Function(T item) toToken;

  /// Builds a suggestion row. Defaults to the token's display text.
  final Widget Function(BuildContext context, T item, bool highlighted)?
  itemBuilder;

  /// Styles the token in the field. Defaults to the theme's accent colour.
  final TextStyle Function(TextStyle base, RichComposerTheme theme)? style;

  /// Where the trigger character must stand.
  final TriggerPosition position;

  /// Allowed query characters. See [TriggerSpec.queryPattern].
  final RegExp? queryPattern;

  /// Whether queries may contain spaces.
  final bool allowSpaces;

  /// Shortest query that opens suggestions.
  final int minQueryLength;

  /// Longest query.
  final int maxQueryLength;

  /// Delay between the last keystroke and [search].
  final Duration debounce;

  /// Types that may not overlap the token. Defaults to every style, so a
  /// token is never bold or linked.
  final Set<String> excludes;

  /// What backspace does right after the token.
  final TokenDeleteMode deleteMode;

  /// Whether a space is added after a picked token.
  final bool trailingSpace;

  /// Converts a typed query that was ended with whitespace without a pick.
  /// Return null to leave the text plain.
  final TokenData? Function(String query)? fromQuery;

  /// Layout of the default popup.
  final SuggestionLayout layout;

  /// Shown when a search returns nothing.
  final WidgetBuilder? emptyBuilder;

  /// Word a screen reader says before the token text, such as `mention`.
  final String? semanticsName;

  @override
  String get id => typeId;

  /// The entity type registered for the token.
  EntityType get entityType =>
      EntityType.token(typeId, excludes: excludes, tokenDeleteMode: deleteMode);

  /// The result of picking [item]. Override to change what a pick does.
  @protected
  TriggerResult resultFor(T item, String query) =>
      InsertToken(typeId, toToken(item), trailingSpace: trailingSpace);

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(entityType, styler: _TokenStyler(style, semanticsName));
    registry.trigger(
      TriggerSpec<T>(
        id: typeId,
        typeId: typeId,
        char: trigger,
        position: position,
        queryPattern: queryPattern,
        allowSpaces: allowSpaces,
        minQueryLength: minQueryLength,
        maxQueryLength: maxQueryLength,
        debounce: debounce,
        layout: layout,
        emptyBuilder: emptyBuilder,
        search: search,
        itemBuilder:
            itemBuilder ??
            (context, item, highlighted) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(toToken(item).display),
            ),
        onPick: resultFor,
        onUnmatchedCommit: fromQuery == null
            ? null
            : (query) {
                final token = fromQuery!(query);
                return token == null
                    ? null
                    : InsertToken(typeId, token, trailingSpace: false);
              },
      ),
    );
  }
}

class _TokenStyler extends SpanStyler {
  const _TokenStyler(this.style, this.semanticsName);

  final TextStyle Function(TextStyle, RichComposerTheme)? style;
  final String? semanticsName;

  @override
  TextStyle apply(TextStyle base, Entity entity, RichComposerTheme theme) =>
      style?.call(base, theme) ?? base.copyWith(color: theme.accentColor);

  @override
  EntityDecoration? decoration(Entity entity, RichComposerTheme theme) {
    final color = theme.tokenBackgroundColor;
    return color == null ? null : EntityDecoration(color: color, radius: 999);
  }

  @override
  String? semanticsLabel(Entity entity) {
    final display = entity.data[EntityKeys.display];
    if (semanticsName == null || display is! String) return null;
    return '$semanticsName $display';
  }
}

/// Mentions of people: an `@` trigger that inserts a `mention` token.
///
/// ```dart
/// MentionFeature<User>(
///   search: (query) => api.searchMembers(query),
///   toToken: (u) => TokenData(display: '@${u.name}', data: {'id': u.id}),
///   itemBuilder: (context, u, highlighted) => ListTile(title: Text(u.name)),
/// );
/// ```
class MentionFeature<T> extends TokenFeature<T> {
  /// Creates the feature.
  const MentionFeature({
    required super.search,
    required super.toToken,
    super.itemBuilder,
    super.style,
    super.trigger = '@',
    super.position,
    super.queryPattern,
    super.allowSpaces,
    super.minQueryLength,
    super.maxQueryLength,
    super.debounce,
    super.deleteMode,
    super.trailingSpace,
    super.emptyBuilder,
    super.semanticsName = 'mention',
  }) : super(typeId: TypeIds.mention);
}

/// Commands: a `/` trigger at the start of the text that inserts a `command`
/// token, or sends it at once with [submitOnPick].
///
/// ```dart
/// CommandFeature<String>(
///   search: (query) => ['start', 'help'].where((c) => c.startsWith(query)).toList(),
///   toToken: (name) => TokenData(display: '/$name', data: {'name': name}),
/// );
/// ```
class CommandFeature<T> extends TokenFeature<T> {
  /// Creates the feature.
  const CommandFeature({
    required super.search,
    required super.toToken,
    super.itemBuilder,
    super.style,
    super.trigger = '/',
    super.position = TriggerPosition.textStart,
    super.queryPattern,
    super.maxQueryLength,
    super.debounce,
    super.deleteMode,
    super.trailingSpace,
    super.emptyBuilder,
    super.semanticsName = 'command',
    this.submitOnPick = false,
  }) : super(typeId: TypeIds.command);

  /// Whether picking a command submits it immediately instead of inserting
  /// it into the field.
  final bool submitOnPick;

  @override
  TriggerResult resultFor(T item, String query) {
    if (!submitOnPick) return super.resultFor(item, query);
    final token = toToken(item);
    return SubmitNow(
      RichValue(token.display, [
        Entity(typeId, 0, token.display.length, {
          ...token.data,
          EntityKeys.display: token.display,
        }),
      ]),
    );
  }
}

/// Hashtags: a `#` trigger that inserts a `hashtag` token.
///
/// Suggestions are optional. By default a typed `#topic` followed by a space
/// becomes a token as well.
///
/// ```dart
/// const HashtagFeature();
/// HashtagFeature(search: (query) => api.searchTags(query));
/// ```
class HashtagFeature extends TokenFeature<String> {
  /// Creates the feature. [search] returns tag names without the `#`.
  const HashtagFeature({
    super.search = _noSuggestions,
    super.itemBuilder,
    super.style,
    super.trigger = '#',
    super.queryPattern,
    super.maxQueryLength,
    super.debounce,
    super.deleteMode,
    super.trailingSpace,
    super.emptyBuilder,
    super.semanticsName = 'hashtag',
    bool tokenizeTyped = true,
  }) : super(
         typeId: TypeIds.hashtag,
         toToken: _tagToken,
         fromQuery: tokenizeTyped ? _tagToken : null,
         excludes: const {TypeIds.code},
       );

  static List<String> _noSuggestions(String query) => const [];

  static TokenData _tagToken(String tag) =>
      TokenData(display: '#$tag', data: {'tag': tag});
}
