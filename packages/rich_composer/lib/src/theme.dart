import 'package:flutter/foundation.dart';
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
    required this.codeBackgroundColor,
    required this.spoilerColor,
    required this.inactiveSelectionColor,
    required this.quoteColor,
    this.tokenBackgroundColor,
    this.typeStyles = const {},
  });

  /// The defaults derived from [theme].
  factory RichComposerTheme.fallback(ThemeData theme) {
    final scheme = theme.colorScheme;
    return RichComposerTheme(
      accentColor: scheme.primary,
      monospaceFontFamily: 'monospace',
      monospaceFontFamilyFallback: const [
        'Menlo',
        'Consolas',
        'Roboto Mono',
        'Courier New',
      ],
      codeBackgroundColor: scheme.onSurface.withValues(alpha: 0.08),
      spoilerColor: scheme.onSurface.withValues(alpha: 0.2),
      inactiveSelectionColor: scheme.onSurface.withValues(alpha: 0.16),
      quoteColor: scheme.primary,
    );
  }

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

  /// Background of inline code.
  final Color codeBackgroundColor;

  /// Tint that marks spoiler text while editing.
  final Color spoilerColor;

  /// Background of the remembered selection while a toolbar panel has focus.
  final Color inactiveSelectionColor;

  /// Colour of the bar beside a quote. Its background is a light tint of
  /// the same colour.
  final Color quoteColor;

  /// Background of the pill drawn behind mentions and other tokens, or null
  /// for none.
  final Color? tokenBackgroundColor;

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
    Color? codeBackgroundColor,
    Color? spoilerColor,
    Color? inactiveSelectionColor,
    Color? quoteColor,
    Color? tokenBackgroundColor,
    Map<String, TextStyle>? typeStyles,
  }) => RichComposerTheme(
    accentColor: accentColor ?? this.accentColor,
    monospaceFontFamily: monospaceFontFamily ?? this.monospaceFontFamily,
    monospaceFontFamilyFallback:
        monospaceFontFamilyFallback ?? this.monospaceFontFamilyFallback,
    codeBackgroundColor: codeBackgroundColor ?? this.codeBackgroundColor,
    spoilerColor: spoilerColor ?? this.spoilerColor,
    inactiveSelectionColor:
        inactiveSelectionColor ?? this.inactiveSelectionColor,
    quoteColor: quoteColor ?? this.quoteColor,
    tokenBackgroundColor: tokenBackgroundColor ?? this.tokenBackgroundColor,
    typeStyles: typeStyles ?? this.typeStyles,
  );

  @override
  RichComposerTheme lerp(RichComposerTheme? other, double t) {
    if (other == null) return this;
    final pick = t < 0.5 ? this : other;
    return pick.copyWith(
      accentColor: Color.lerp(accentColor, other.accentColor, t),
      codeBackgroundColor: Color.lerp(
        codeBackgroundColor,
        other.codeBackgroundColor,
        t,
      ),
      spoilerColor: Color.lerp(spoilerColor, other.spoilerColor, t),
      quoteColor: Color.lerp(quoteColor, other.quoteColor, t),
      tokenBackgroundColor: Color.lerp(
        tokenBackgroundColor,
        other.tokenBackgroundColor,
        t,
      ),
      inactiveSelectionColor: Color.lerp(
        inactiveSelectionColor,
        other.inactiveSelectionColor,
        t,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RichComposerTheme &&
      other.accentColor == accentColor &&
      other.monospaceFontFamily == monospaceFontFamily &&
      other.codeBackgroundColor == codeBackgroundColor &&
      other.spoilerColor == spoilerColor &&
      other.inactiveSelectionColor == inactiveSelectionColor &&
      other.quoteColor == quoteColor &&
      other.tokenBackgroundColor == tokenBackgroundColor &&
      listEquals(
        other.monospaceFontFamilyFallback,
        monospaceFontFamilyFallback,
      ) &&
      mapEquals(other.typeStyles, typeStyles);

  @override
  int get hashCode => Object.hash(
    accentColor,
    monospaceFontFamily,
    codeBackgroundColor,
    spoilerColor,
    inactiveSelectionColor,
    typeStyles.length,
  );
}
