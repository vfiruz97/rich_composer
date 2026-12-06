import 'package:rich_composer_core/rich_composer_core.dart';

import 'feature.dart';
import 'span_builder.dart';
import 'toolbar_item.dart';
import 'trigger.dart';

/// Everything the features of one controller have registered.
///
/// Apps do not create this; read it from `RichComposerController.registry`.
class ComposerRegistry implements FeatureRegistry, StylerLookup {
  /// Builds the registry by letting each of [features] register itself.
  ComposerRegistry(Iterable<ComposerFeature> features) {
    final ids = <String>{};
    for (final feature in features) {
      if (!ids.add(feature.id)) {
        throw ArgumentError('Feature "${feature.id}" is registered twice');
      }
      feature.register(this);
    }
  }

  /// The entity types and their editing rules.
  final EntityRegistry types = EntityRegistry();

  final Map<String, SpanStyler> _stylers = {};
  final Map<String, int> _priority = {};
  final Map<String, ComposerCommand> _commands = {};
  final Map<ComposerShortcut, ComposerCommand> _shortcuts = {};
  final List<ChangeInterceptor> _interceptors = [];
  final Map<String, ToolbarItem> _toolbarItems = {};

  /// The toolbar items, sorted by [ToolbarItem.order].
  List<ToolbarItem> get toolbarItems =>
      _toolbarItems.values.toList()..sort((a, b) => a.order.compareTo(b.order));

  @override
  void toolbarItem(ToolbarItem item) => _toolbarItems[item.id] = item;

  final Map<String, TriggerSpec<Object?>> _triggers = {};

  /// The registered triggers, in registration order.
  List<TriggerSpec<Object?>> get triggers => _triggers.values.toList();

  @override
  void trigger(TriggerSpec<Object?> spec) => _triggers[spec.id] = spec;

  /// The registered commands by id.
  Map<String, ComposerCommand> get commands => Map.unmodifiable(_commands);

  /// The registered key bindings.
  Map<ComposerShortcut, ComposerCommand> get shortcuts =>
      Map.unmodifiable(_shortcuts);

  /// The registered change interceptors, in order.
  List<ChangeInterceptor> get interceptors => List.unmodifiable(_interceptors);

  @override
  void entityType(EntityType type, {SpanStyler? styler}) {
    types.register(type);
    const rank = {
      EntityKind.block: 0,
      EntityKind.style: 1,
      EntityKind.token: 2,
    };
    _priority[type.id] = rank[type.kind]! * 100000 + _priority.length;
    if (styler != null) {
      _stylers[type.id] = styler;
    } else {
      _stylers.remove(type.id);
    }
  }

  @override
  void command(ComposerCommand command) => _commands[command.id] = command;

  @override
  void shortcut(ComposerShortcut shortcut, ComposerCommand command) {
    this.command(command);
    _shortcuts[shortcut] = command;
  }

  @override
  void changeInterceptor(ChangeInterceptor interceptor) =>
      _interceptors.add(interceptor);

  final Map<String, InputRule> _inputRules = {};
  final Map<String, Detector> _detectors = {};

  /// The registered typing rules, in registration order.
  List<InputRule> get inputRules => _inputRules.values.toList();

  /// The registered detectors, in registration order.
  List<Detector> get detectors => _detectors.values.toList();

  @override
  void inputRule(InputRule rule) => _inputRules[rule.id] = rule;

  @override
  void detector(Detector detector) => _detectors[detector.id] = detector;

  @override
  SpanStyler? stylerOf(String typeId) => _stylers[typeId];

  @override
  int priorityOf(String typeId) => _priority[typeId] ?? 0;
}
