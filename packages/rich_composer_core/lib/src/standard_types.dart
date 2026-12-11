import 'entity.dart';
import 'registry.dart';

/// The ids of the [StandardTypes], for use with formatting commands.
///
/// ```dart
/// controller.toggle(TypeIds.bold);
/// ```
abstract final class TypeIds {
  /// Bold text.
  static const bold = 'bold';

  /// Italic text.
  static const italic = 'italic';

  /// Underlined text.
  static const underline = 'underline';

  /// Struck-through text.
  static const strike = 'strike';

  /// Text hidden until revealed.
  static const spoiler = 'spoiler';

  /// Inline monospace.
  static const code = 'code';

  /// A link.
  static const link = 'link';

  /// A mention of a person.
  static const mention = 'mention';

  /// A command.
  static const command = 'command';

  /// A hashtag.
  static const hashtag = 'hashtag';

  /// A block quote.
  static const quote = 'quote';

  /// A code block.
  static const codeBlock = 'codeBlock';
}

/// Ready-made definitions of the common entity types.
///
/// The engine does not depend on these. They exist so that a client and a
/// server agree on ids and rules. Use [EntityType.copyWith] to change a rule.
///
/// ```dart
/// final registry = EntityRegistry(StandardTypes.all);
/// ```
abstract final class StandardTypes {
  /// Bold text.
  static const bold = EntityType.style('bold');

  /// Italic text.
  static const italic = EntityType.style('italic');

  /// Underlined text.
  static const underline = EntityType.style('underline');

  /// Struck-through text.
  static const strike = EntityType.style('strike');

  /// Text hidden until revealed.
  static const spoiler = EntityType.style('spoiler');

  /// Inline monospace. Combines with the other styles except [link], and
  /// its text is literal: typing rules leave it alone.
  static const code = EntityType.style(
    'code',
    excludes: {'link'},
    singleLine: true,
    literal: true,
  );

  /// A link with an `href`. Typing at its edges does not extend it.
  static const link = EntityType.style(
    'link',
    edges: EdgeBehavior.exclusive,
    excludes: {'code'},
    singleLine: true,
  );

  /// A mention of a person. Carries `id` and `display`; cannot be styled.
  static const mention = EntityType.token(
    'mention',
    excludes: {EntityType.anyStyle},
  );

  /// A command such as `/start`. Carries `display`; cannot be styled.
  static const command = EntityType.token(
    'command',
    excludes: {EntityType.anyStyle},
  );

  /// A hashtag. Carries `display`.
  static const hashtag = EntityType.token('hashtag', excludes: {'code'});

  /// A block quote.
  static const quote =
      EntityType.block('quote', excludes: {'codeBlock', 'link'});

  /// A code block with an optional `language`. Holds plain text only.
  static const codeBlock = EntityType.block(
    'codeBlock',
    excludes: {EntityType.anyStyle, EntityType.anyToken},
  );

  /// Every standard type.
  static const List<EntityType> all = [
    bold,
    italic,
    underline,
    strike,
    spoiler,
    code,
    link,
    mention,
    command,
    hashtag,
    quote,
    codeBlock,
  ];

  /// A new registry holding [all].
  static EntityRegistry registry() => EntityRegistry(all);
}
