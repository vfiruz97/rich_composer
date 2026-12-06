# rich_composer_core

Pure-Dart data model behind the `rich_composer` Flutter package. It has no
Flutter dependency, so a server can validate, convert or edit messages with
the same code the client uses.

A value is plain text plus a list of typed ranges:

```dart
import 'package:rich_composer_core/rich_composer_core.dart';

final registry = StandardTypes.registry();

var value = RichValue('Hello world', [Entity('bold', 0, 5)]);

// Shift the ranges through an edit.
value = reconcile(value, const TextEdit.insert(5, '!'), registry);

// Lossless JSON.
const codec = EntitiesJsonCodec();
final json = codec.encode(value);
assert(codec.decode(json) == value);

// Reject malformed input.
assert(checkInvariants(value, registry).isEmpty);
```

## What is in the box

- `RichValue`, `Entity`, `EntityType`, `EntityRegistry`: the model.
- `reconcile`: shifts every range through a text edit.
- `normalize` and `checkInvariants`: enforce and verify the invariants.
- `applyEntity`, `removeType`, `clearFormatting`, `coverageOf`,
  `insertFragment`, `sliceValue`, `trimValue`: formatting operations.
- `TextEdit.diff`: derives one edit from an old and a new string.
- `EntitiesJsonCodec`: the canonical, lossless wire format.
- `HtmlCodec`: lossless HTML, plus `HtmlCodec.foreign()` for HTML written by
  other programs.
- `MarkdownCodec`: chat-flavoured Markdown.
- `InputRule`, `DelimiterRule`, `LineStartRule`: Markdown-style typing rules.
- `Detector`: ranges that are found in the text instead of stored.

The engine has no built-in knowledge of any type. `StandardTypes` is an
optional set of definitions (bold, link, mention and so on) that clients and
servers can share.
