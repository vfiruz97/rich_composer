import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import 'controller.dart';
import 'features/basic_styles.dart';
import 'features/clear_formatting.dart';
import 'features/code.dart';
import 'features/link.dart';
import 'features/spoiler.dart';
import 'span_builder.dart';
import 'toolbar_item.dart';
import 'trigger.dart';

/// One capability of the composer, such as basic styles or mentions.
///
/// A feature registers entity types, stylers, commands and shortcuts with the
/// controller. The controller itself knows nothing about bold or mentions, so
/// an app enables exactly the features it needs:
///
/// ```dart
/// final controller = RichComposerController(
///   features: [const BasicStylesFeature()],
/// );
/// ```
///
/// To write your own, extend this class:
///
/// ```dart
/// class HighlightFeature extends ComposerFeature {
///   const HighlightFeature();
///
///   static const type = EntityType.style('acme.highlight');
///
///   @override
///   String get id => 'acme.highlight';
///
///   @override
///   void register(FeatureRegistry registry) {
///     registry.entityType(
///       type,
///       styler: const SpanStyler.style(
///         TextStyle(backgroundColor: Color(0x55FFEB3B)),
///       ),
///     );
///     registry.shortcut(
///       const ComposerShortcut.mod(LogicalKeyboardKey.keyH, shift: true),
///       ComposerCommand.toggle(type.id),
///     );
///   }
/// }
/// ```
abstract class ComposerFeature {
  /// Const constructor for subclasses.
  const ComposerFeature();

  /// The features a controller uses when none are given.
  static List<ComposerFeature> get defaults => const [
    BasicStylesFeature(),
    CodeFeature(),
    SpoilerFeature(),
    LinkFeature(),
    ClearFormattingFeature(),
  ];

  /// Unique id of the feature. Two features with the same id cannot be
  /// registered on one controller.
  String get id;

  /// Registers everything this feature contributes.
  void register(FeatureRegistry registry);
}

/// Where a [ComposerFeature] registers what it contributes.
abstract class FeatureRegistry {
  /// Registers an entity type and how it is drawn. Without a [styler] the
  /// type is tracked but rendered as plain text.
  void entityType(EntityType type, {SpanStyler? styler});

  /// Registers a named action that shortcuts and UI can run.
  void command(ComposerCommand command);

  /// Binds a key combination to [command]. The command is registered too.
  void shortcut(ComposerShortcut shortcut, ComposerCommand command);

  /// Adds a button to the selection toolbar. Items are sorted by
  /// [ToolbarItem.order]; a divider separates each hundred.
  void toolbarItem(ToolbarItem item);

  /// Registers a suggestion trigger. When several triggers match, the one
  /// registered first wins.
  void trigger(TriggerSpec<Object?> spec);

  /// Registers a hook that can rewrite or veto every change. Interceptors
  /// run in registration order, before the controller's `onBeforeChange`.
  void changeInterceptor(ChangeInterceptor interceptor);

  /// Registers a rule that rewrites what was just typed, such as turning
  /// `**text**` into bold. Rules are tried in registration order and the
  /// first match wins.
  void inputRule(InputRule rule);

  /// Registers a detector whose matches are drawn like entities without
  /// being stored in the value.
  void detector(Detector detector);
}

/// Inspects a change before it is applied.
///
/// Return [proposed] or null to accept, [old] to veto, or any other value to
/// rewrite the change.
typedef ChangeInterceptor = RichValue? Function(
  RichValue old,
  RichValue proposed,
  ChangeCause cause,
);

/// A named action on the controller, run by a shortcut or a button.
@immutable
class ComposerCommand {
  /// Creates a command.
  const ComposerCommand({required this.id, required this.run, this.isEnabled});

  /// A command that toggles the style [typeId]. Its id is the type id.
  ComposerCommand.toggle(String typeId)
    : this(id: typeId, run: (c) => c.toggle(typeId));

  /// Unique id, used to find or remove the command and its shortcuts.
  final String id;

  /// Performs the action.
  final void Function(RichComposerController controller) run;

  /// Whether the command can run now. When it returns false the key press
  /// is passed on to the text field. Null means always enabled.
  final bool Function(RichComposerController controller)? isEnabled;

  @override
  bool operator ==(Object other) => other is ComposerCommand && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'ComposerCommand($id)';
}

/// A platform-neutral key combination.
///
/// `mod` means Cmd on Apple platforms and Ctrl elsewhere.
///
/// ```dart
/// const ComposerShortcut.mod(LogicalKeyboardKey.keyB); // Cmd+B or Ctrl+B
/// ```
@immutable
class ComposerShortcut {
  /// A combination with explicit modifiers.
  const ComposerShortcut(
    this.key, {
    this.mod = false,
    this.shift = false,
    this.alt = false,
    this.platforms,
  });

  /// [key] together with the platform's main modifier.
  const ComposerShortcut.mod(
    this.key, {
    this.shift = false,
    this.alt = false,
    this.platforms,
  }) : mod = true;

  /// The trigger key.
  final LogicalKeyboardKey key;

  /// Whether Cmd (Apple) or Ctrl (elsewhere) must be held.
  final bool mod;

  /// Whether Shift must be held.
  final bool shift;

  /// Whether Alt or Option must be held.
  final bool alt;

  /// The platforms the shortcut applies to, or null for all.
  final Set<TargetPlatform>? platforms;

  static bool _isApple(TargetPlatform p) =>
      p == TargetPlatform.macOS || p == TargetPlatform.iOS;

  /// Whether the shortcut exists on [platform].
  bool appliesTo(TargetPlatform platform) =>
      platforms == null || platforms!.contains(platform);

  /// The Flutter activator for [platform].
  ShortcutActivator toActivator(TargetPlatform platform) {
    final apple = _isApple(platform);
    return SingleActivator(
      key,
      meta: mod && apple,
      control: mod && !apple,
      shift: shift,
      alt: alt,
    );
  }

  /// A short human-readable label such as `⌘B` or `Ctrl+B`, for tooltips.
  String label(TargetPlatform platform) {
    final apple = _isApple(platform);
    final name = key.keyLabel.isEmpty ? (key.debugName ?? '') : key.keyLabel;
    if (apple) {
      return '${alt ? '⌥' : ''}${shift ? '⇧' : ''}${mod ? '⌘' : ''}$name';
    }
    return [
      if (mod) 'Ctrl',
      if (alt) 'Alt',
      if (shift) 'Shift',
      name,
    ].join('+');
  }

  @override
  bool operator ==(Object other) =>
      other is ComposerShortcut &&
      other.key == key &&
      other.mod == mod &&
      other.shift == shift &&
      other.alt == alt &&
      setEquals(other.platforms, platforms);

  @override
  int get hashCode => Object.hash(key, mod, shift, alt);

  @override
  String toString() => 'ComposerShortcut(${label(TargetPlatform.linux)})';
}

/// The intent dispatched by a composer shortcut. Map your own key to it to
/// add a binding:
///
/// ```dart
/// Shortcuts(
///   shortcuts: {
///     const SingleActivator(LogicalKeyboardKey.f2):
///         ComposerCommandIntent(ComposerCommand.toggle(TypeIds.bold)),
///   },
///   child: composer,
/// );
/// ```
class ComposerCommandIntent extends Intent {
  /// Creates an intent that runs [command].
  const ComposerCommandIntent(this.command);

  /// The command to run.
  final ComposerCommand command;
}
