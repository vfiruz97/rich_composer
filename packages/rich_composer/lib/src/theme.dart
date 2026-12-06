import 'package:material_ui/material_ui.dart';

/// Colours and text styles used by the composer's default stylers.
///
/// Every default derives from the app's [ThemeData], so light and dark themes
/// work without configuration. To customise, add an instance to
/// [ThemeData.extensions]:
///
/// ```dart
/// final theme = ThemeData.light();
/// MaterialApp(
///   theme: theme.copyWith(extensions: [
///     RichComposerTheme.fallback(theme).copyWith(accentColor: Colors.teal),
///   ]),
/// );
/// ```
@immutable
class RichComposerTheme extends ThemeExtension<RichComposerTheme> {
  /// Creates a theme with every value given.
  const RichComposerTheme({
    required this.accentColor,
    required this.monospaceFontFamily,
    required this.monospaceFontFamilyFallback,
    this.typeStyles = const {},
  });

  /// The defaults derived from [theme].
  factory RichComposerTheme.fallback(ThemeData theme) => RichComposerTheme(
    accentColor: theme.colorScheme.primary,
    monospaceFontFamily: 'monospace',
    monospaceFontFamilyFallback: const [
      'Menlo',
      'Consolas',
      'Roboto Mono',
      'Courier New',
    ],
  );

  /// The theme registered on the ambient [Theme], or the fallback.
  static RichComposerTheme of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<RichComposerTheme>() ??
        RichComposerTheme.fallback(theme);
  }

  /// Colour of links, tokens and other accented text.
  final Color accentColor;

  /// Font family of monospace text.
  final String monospaceFontFamily;

  /// Fallback families for monospace text.
  final List<String> monospaceFontFamilyFallback;

  /// Extra style merged over a type's default rendering, keyed by type id.
  ///
  /// ```dart
  /// typeStyles: {'bold': TextStyle(color: Colors.red)}
  /// ```
  final Map<String, TextStyle> typeStyles;

  @override
  RichComposerTheme copyWith({
    Color? accentColor,
    String? monospaceFontFamily,
    List<String>? monospaceFontFamilyFallback,
    Map<String, TextStyle>? typeStyles,
  }) => RichComposerTheme(
    accentColor: accentColor ?? this.accentColor,
    monospaceFontFamily: monospaceFontFamily ?? this.monospaceFontFamily,
    monospaceFontFamilyFallback:
        monospaceFontFamilyFallback ?? this.monospaceFontFamilyFallback,
    typeStyles: typeStyles ?? this.typeStyles,
  );

  @override
  RichComposerTheme lerp(RichComposerTheme? other, double t) {
    if (other == null) return this;
    final pick = t < 0.5 ? this : other;
    return pick.copyWith(
      accentColor: Color.lerp(accentColor, other.accentColor, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RichComposerTheme &&
      other.accentColor == accentColor &&
      other.monospaceFontFamily == monospaceFontFamily &&
      _listEquals(
        other.monospaceFontFamilyFallback,
        monospaceFontFamilyFallback,
      ) &&
      _mapEquals(other.typeStyles, typeStyles);

  @override
  int get hashCode =>
      Object.hash(accentColor, monospaceFontFamily, typeStyles.length);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key) || a[key] != b[key]) return false;
  }
  return true;
}
