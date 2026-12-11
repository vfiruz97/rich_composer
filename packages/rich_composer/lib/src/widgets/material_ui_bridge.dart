import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Supplies what the composer's widgets need from `material_ui` when the app
/// around them does not: a [Material], the Material localizations and,
/// optionally, a [Theme].
///
/// The composer is built on the `material_ui` package. An app that still
/// builds its screens with Flutter's own Material library has a `Material`,
/// a theme and localizations of that library's classes, which `material_ui`
/// does not see. `RichComposer` wraps itself in this widget, so it works in
/// such an app as it is. Where the app already uses `material_ui`, nothing
/// is added.
///
/// Pass [theme] to give the composer the app's colours and font:
///
/// ```dart
/// MaterialUiBridge(
///   theme: ThemeData(
///     colorScheme: ColorScheme.fromSeed(seedColor: brandColor),
///     fontFamily: 'Inter',
///   ),
///   child: TextField(controller: controller),
/// );
/// ```
class MaterialUiBridge extends StatelessWidget {
  /// Wraps [child] in what it is missing.
  const MaterialUiBridge({super.key, this.theme, required this.child});

  /// The `material_ui` theme for [child], or null to keep the ambient one,
  /// which is the default light theme when the app has none.
  final ThemeData? theme;

  /// The subtree that uses `material_ui` widgets.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    var result = child;
    if (Material.maybeOf(context) == null) {
      // Transparent: it draws nothing, so the app's own surface shows.
      result = Material(type: MaterialType.transparency, child: result);
    }
    final theme = this.theme;
    if (theme != null) result = Theme(data: theme, child: result);
    if (Localizations.of<MaterialLocalizations>(
          context,
          MaterialLocalizations,
        ) ==
        null) {
      final locale = Localizations.maybeLocaleOf(context);
      final supported =
          locale != null &&
          GlobalMaterialLocalizations.delegate.isSupported(locale);
      result = Localizations.override(
        context: context,
        delegates: supported
            ? GlobalMaterialLocalizations.delegates
            : const [_EnglishMaterialLocalizations()],
        child: result,
      );
    }
    return result;
  }
}

/// English Material texts for a locale `material_ui` has no translation of.
class _EnglishMaterialLocalizations
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _EnglishMaterialLocalizations();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(const DefaultMaterialLocalizations());

  @override
  bool shouldReload(_EnglishMaterialLocalizations old) => false;
}
