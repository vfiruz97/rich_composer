import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../controller.dart';
import '../feature.dart';
import '../span_builder.dart';
import '../toolbar_item.dart';

/// Cleans up a typed URL. Returns null when the input is not a usable link.
typedef LinkNormalizer = String? Function(String input);

/// Links: a `link` style with an `href`, edited in a row inside the toolbar.
/// Shortcut: Mod+K.
///
/// Typing at either edge of a link does not extend it.
///
/// ```dart
/// RichComposerController(features: [
///   LinkFeature(normalizer: (input) =>
///       input.startsWith('https://') ? input : null),
/// ]);
///
/// controller.setLink('example.com'); // on the selection
/// controller.setLink(null);          // remove
/// ```
class LinkFeature extends ComposerFeature {
  /// Creates the feature.
  const LinkFeature({
    this.normalizer = defaultNormalizer,
    this.shortcuts = true,
    this.detect = false,
    this.label = 'Link',
    this.hintText = 'Enter URL',
    this.backLabel = 'Back',
    this.applyLabel = 'Apply link',
    this.removeLabel = 'Remove link',
  });

  /// Validates and cleans up a typed URL.
  final LinkNormalizer normalizer;

  /// The toolbar label and tooltip.
  final String label;

  /// Whether web addresses typed in the text are drawn as links.
  ///
  /// Detected links are not stored in the value. To send them, encode with
  /// `includeDetected: true`:
  ///
  /// ```dart
  /// controller.encode(const EntitiesJsonCodec(), includeDetected: true);
  /// ```
  final bool detect;

  /// The id of the detector registered by [detect].
  static const String detectorId = 'link.url';

  static final RegExp _url = RegExp(
    r'''\b(?:https?://|www\.)[^\s<>"']+''',
    caseSensitive: false,
  );
  static final RegExp _trailing = RegExp(r'''[.,;:!?'")\]]+$''');

  static Entity? _detected(Match match) {
    var url = match[0]!;
    // Punctuation that ends the sentence is not part of the address, and
    // neither is a bracket that was opened before it.
    final tail = _trailing.firstMatch(url);
    if (tail != null) {
      var cut = tail.start;
      while (cut < url.length &&
          url[cut] == ')' &&
          '('.allMatches(url.substring(0, cut)).length >
              ')'.allMatches(url.substring(0, cut)).length) {
        cut++;
      }
      url = url.substring(0, cut);
    }
    if (url.length < 5) return null;
    final href = url.toLowerCase().startsWith('www.') ? 'https://$url' : url;
    final uri = Uri.tryParse(href);
    if (uri == null || !uri.host.contains('.')) return null;
    return Entity(TypeIds.link, match.start, match.start + url.length, {
      EntityKeys.href: href,
    });
  }

  /// Whether the keyboard shortcut is registered.
  final bool shortcuts;

  /// Hint of the URL field.
  final String hintText;

  /// Tooltip of the back button.
  final String backLabel;

  /// Tooltip of the confirm button.
  final String applyLabel;

  /// Tooltip of the remove button.
  final String removeLabel;

  @override
  String get id => TypeIds.link;

  static final RegExp _scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:(?!\d)');
  static final RegExp _space = RegExp(r'\s');

  /// Trims the input, rejects text with spaces, and prepends `https://` when
  /// there is no scheme. Web links must have a host with a dot or be
  /// `localhost`.
  static String? defaultNormalizer(String input) {
    var url = input.trim();
    if (url.isEmpty || _space.hasMatch(url)) return null;
    if (!_scheme.hasMatch(url)) url = 'https://$url';
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      final host = uri.host;
      if (host.isEmpty || (!host.contains('.') && host != 'localhost')) {
        return null;
      }
    }
    return url;
  }

  static void _open(RichComposerController c) {
    final selection = c.selection;
    if (!selection.isValid) return;
    if (selection.isCollapsed) {
      // With the caret in a link, edit that link.
      final caret = selection.start;
      final link = c.entities
          .where(
            (e) => e.type == TypeIds.link && e.start <= caret && caret <= e.end,
          )
          .firstOrNull;
      if (link == null) return;
      c.selection = TextSelection(
        baseOffset: link.start,
        extentOffset: link.end,
      );
    }
    if (c.stateOf(TypeIds.link) == StyleState.disabled) return;
    c.toolbarPanel.value = TypeIds.link;
  }

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(
      StandardTypes.link,
      styler: SpanStyler.build(
        (base, entity, theme) => base.copyWith(color: theme.accentColor),
      ),
    );
    if (detect) {
      registry.detector(
        Detector(id: detectorId, pattern: _url, entity: _detected),
      );
    }
    const command = ComposerCommand(id: TypeIds.link, run: _open);
    registry.command(command);
    if (shortcuts) {
      registry.shortcut(
        const ComposerShortcut.mod(LogicalKeyboardKey.keyK),
        command,
      );
    }
    registry.toolbarItem(
      ToolbarItem(
        id: TypeIds.link,
        typeId: TypeIds.link,
        icon: Icons.link,
        label: label,
        order: 100,
        panelBuilder: (context, scope) =>
            LinkPanel(scope: scope, feature: this),
      ),
    );
  }
}

/// Link commands on the controller, available with [LinkFeature].
extension LinkCommands on RichComposerController {
  /// Sets the link of [range] (default: the selection) to [href], or removes
  /// it when [href] is null.
  ///
  /// The URL goes through the feature's [LinkFeature.normalizer]. Returns
  /// false, changing nothing, when the URL is rejected or the range is empty.
  bool setLink(String? href, {TextRange? range}) {
    final target = range ?? selection;
    if (!target.isValid || target.isCollapsed) return false;
    if (href == null) {
      setStyle(TypeIds.link, false, range: target);
      return true;
    }
    final normalize =
        feature<LinkFeature>()?.normalizer ?? LinkFeature.defaultNormalizer;
    final url = normalize(href);
    if (url == null) return false;
    setStyle(TypeIds.link, true, range: target, data: {EntityKeys.href: url});
    return true;
  }

  /// The target of the first link in [range] (default: the selection), or
  /// null.
  String? linkAt([TextRange? range]) {
    final target = range ?? selection;
    if (!target.isValid) return null;
    for (final e in entities) {
      if (e.type != TypeIds.link) continue;
      final hit = target.isCollapsed
          ? e.start <= target.start && target.start <= e.end
          : e.overlaps(target.start, target.end);
      if (hit) return e.data[EntityKeys.href] as String?;
    }
    return null;
  }
}

/// The URL row shown inside the toolbar: back, a URL field, remove (when the
/// selection already has a link) and confirm.
class LinkPanel extends StatefulWidget {
  /// Creates the panel for [scope].
  const LinkPanel({super.key, required this.scope, required this.feature});

  /// The toolbar panel scope.
  final ToolbarPanelScope scope;

  /// The feature that supplies labels and the normaliser.
  final LinkFeature feature;

  @override
  State<LinkPanel> createState() => _LinkPanelState();
}

class _LinkPanelState extends State<LinkPanel> {
  late final String? _existing = widget.scope.controller.linkAt(
    widget.scope.range,
  );
  late final TextEditingController _url = TextEditingController(
    text: _existing,
  );
  final FocusNode _focus = FocusNode();
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    // `autofocus` would not move the focus away from the composer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _url.dispose();
    super.dispose();
  }

  void _apply() {
    final scope = widget.scope;
    if (scope.controller.setLink(_url.text, range: scope.range)) {
      scope.close(selection: TextSelection.collapsed(offset: scope.range.end));
    } else {
      setState(() => _invalid = true);
    }
  }

  void _remove() {
    final scope = widget.scope;
    scope.controller.setLink(null, range: scope.range);
    scope.close();
  }

  @override
  Widget build(BuildContext context) {
    final feature = widget.feature;
    final scheme = Theme.of(context).colorScheme;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.scope.close,
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: feature.backLabel,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_back, size: 20),
            onPressed: widget.scope.close,
          ),
          Flexible(
            child: SizedBox(
              width: 220,
              child: TextField(
                controller: _url,
                focusNode: _focus,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                style: _invalid ? TextStyle(color: scheme.error) : null,
                decoration: InputDecoration(
                  hintText: feature.hintText,
                  isDense: true,
                  border: InputBorder.none,
                ),
                onChanged: (_) {
                  if (_invalid) setState(() => _invalid = false);
                },
                onSubmitted: (_) => _apply(),
              ),
            ),
          ),
          if (_existing != null)
            IconButton(
              tooltip: feature.removeLabel,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.link_off, size: 20),
              onPressed: _remove,
            ),
          IconButton(
            tooltip: feature.applyLabel,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.check, size: 20),
            onPressed: _apply,
          ),
        ],
      ),
    );
  }
}
