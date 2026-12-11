/// A rich text input for composing messages.
///
/// The value is plain text plus typed entity ranges. Every capability is a
/// [ComposerFeature] registered on a [RichComposerController], which works
/// with a stock `TextField`.
library;

export 'package:rich_composer_core/rich_composer_core.dart';

export 'src/controller.dart';
export 'src/feature.dart';
export 'src/features/basic_styles.dart';
export 'src/features/clear_formatting.dart';
export 'src/features/code.dart';
export 'src/features/code_block.dart';
export 'src/features/emoji.dart';
export 'src/features/link.dart';
export 'src/features/quote.dart';
export 'src/features/spoiler.dart';
export 'src/features/token.dart';
export 'src/history.dart' show HistoryEntry;
export 'src/registry.dart';
export 'src/span_builder.dart';
export 'src/suggestions.dart';
export 'src/theme.dart';
export 'src/toolbar_item.dart';
export 'src/trigger.dart';
export 'src/widgets/context_menu.dart';
export 'src/widgets/decorations.dart';
export 'src/widgets/material_ui_bridge.dart';
export 'src/widgets/rich_composer.dart';
export 'src/widgets/rich_message.dart';
export 'src/widgets/shortcuts.dart';
export 'src/widgets/suggestions_host.dart';
export 'src/widgets/toolbar.dart';
export 'src/widgets/toolbar_host.dart';
