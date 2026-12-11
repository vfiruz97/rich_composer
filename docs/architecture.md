# Architecture

How the code is organised and how a change flows through it. Read
`AGENTS.md` for the rules; this explains the design those rules protect.

## The idea

A message is **plain text plus a list of typed ranges**:

```dart
RichValue('Hi Ann', [
  Entity('bold', 0, 2),
  Entity('mention', 3, 6, {'id': '42', 'display': 'Ann'}),
])
```

The text field shows the plain text. The controller keeps the ranges and
moves them whenever the text changes. Because the field never holds anything
but real characters, the platform's text input keeps working unchanged.

Everything else follows from that choice.

## The two packages

### `rich_composer_core` (pure Dart)

| File | Holds |
| --- | --- |
| `entity.dart` | `Entity`, `EntityType` and its rules (`EntityKind`, `EdgeBehavior`, `excludes`, `mergeAdjacent`, `singleLine`, `literal`, `TokenDeleteMode`) |
| `registry.dart` | `EntityRegistry`: type id to `EntityType`. Unknown ids get `EntityType.unknown` and are preserved. |
| `rich_value.dart` | `RichValue`: immutable text and sorted entities |
| `text_edit.dart` | `TextEdit` and `TextEdit.diff`, which derives one edit from two strings |
| `boundaries.dart` | Line and grapheme boundary helpers |
| `reconcile.dart` | `reconcile(value, edit, registry)` and `expandEditForTokens` |
| `normalize.dart` | `normalize`: restores the invariants |
| `invariants.dart` | `checkInvariants`: verifies them |
| `operations.dart` | `applyEntity`, `removeType`, `clearFormatting`, `coverageOf`, `insertFragment`, `sliceValue`, `trimValue` |
| `standard_types.dart` | `TypeIds` and `StandardTypes`: shared definitions, not used by the engine |
| `codec.dart` | `RichCodec<T>` and `EntitiesJsonCodec` |
| `html_codec.dart`, `markdown_codec.dart` | The other codecs |
| `input_rule.dart` | `InputRule`, `DelimiterRule`, `LineStartRule` |
| `detector.dart` | `Detector`, `detectEntities`, `withDetected` |

**Three kinds of entity.** The kind decides how a range behaves as a unit:

- `style`: edited character by character. Its `EdgeBehavior` says whether
  text typed at a boundary joins it (bold grows at its end; a link does not
  grow at either end).
- `token`: atomic. Inserted and deleted whole; the caret never rests inside.
  Its text must equal `data['display']`.
- `block`: always whole lines (quote, code block). Blocks never overlap each
  other.

**Exclusion** is declared per type with `excludes`: ids, or the patterns
`*`, `kind:style`, `kind:token`, `kind:block`. It is symmetric.

**`reconcile` is the heart.** It is a pure function: old value, one edit,
the registry, new value. It shifts, grows, shrinks, splits or drops each
entity by the type's rules and then normalises. All text changes go through
it. It has table tests for every rule and seeded property tests that check
the invariants over random values and edits.

### `rich_composer` (Flutter)

| File | Holds |
| --- | --- |
| `controller.dart` | `RichComposerController extends TextEditingController` |
| `feature.dart` | `ComposerFeature`, `FeatureRegistry`, `ComposerCommand`, `ComposerShortcut` |
| `registry.dart` | `ComposerRegistry`: what the features of one controller registered |
| `history.dart` | Undo and redo snapshots |
| `span_builder.dart` | `buildRichSpan`, `SpanStyler`, `EntityDecoration` |
| `theme.dart` | `RichComposerTheme` (a `ThemeExtension`) |
| `toolbar_item.dart` | `ToolbarItem`, `ToolbarPanelScope` |
| `trigger.dart` | `TriggerSpec`, `TriggerState`, `TriggerResult` |
| `suggestions.dart` | `SuggestionsController`: search, debounce, highlight, pick |
| `features/*.dart` | One file per built-in feature |
| `widgets/rich_composer.dart` | The `RichComposer` shell |
| `widgets/shortcuts.dart` | `RichComposerShortcuts`: key bindings, undo, clipboard actions |
| `widgets/toolbar*.dart` | The selection toolbar and its overlay host |
| `widgets/suggestions_host.dart` | The suggestion popup and its overlay host |
| `widgets/context_menu.dart` | The system text menu with a Format entry |
| `widgets/decorations.dart` | `RichDecorations`: paints entity backgrounds in the field |
| `widgets/decoration_painting.dart` | The shapes themselves, shared by the field and `RichMessage` |
| `widgets/rich_message.dart` | `RichMessage`: a value drawn read-only |
| `widgets/exit_keys.dart` | The arrow-key commands that leave a block or a style |
| `widgets/material_ui_bridge.dart` | `MaterialUiBridge`: the `material_ui` pieces an app on Flutter's own Material lacks |
| `widgets/editable_geometry.dart` | Finds the `RenderEditable` and maps text ranges to rectangles |

## How one keystroke flows

1. The `TextField` assigns a new `TextEditingValue` to the controller.
2. The overridden `set value` compares old and new text.
   - Same text: a selection change. The caret is snapped out of tokens,
     pending styles are dropped, the trigger is re-evaluated.
   - Different text: continue.
3. `TextEdit.diff` derives the single edit, biased to end at the caret so
   that typing one of several equal characters lands where the user typed.
4. Special cases, in order, each skipped while the IME is composing:
   - a backspace right after a token follows the token's delete mode;
   - `expandEditForTokens` widens the edit so a token is never cut;
   - a line break on the empty last line of a block ends the block;
   - an insertion equal to the last copied fragment restores its entities.
5. `reconcile` moves the entities. Pending styles (toggled with a caret and
   no selection) are applied to the inserted text.
6. `_commit` is the single place a value is stored. It runs the features'
   change interceptors, then `onBeforeChange`, normalises anything they
   rewrote, records undo history, stores the value, notifies listeners,
   emits on `changes` and re-evaluates the trigger.
7. After a single typed character, the input rules run. A match is committed
   as its own undo step, so one undo brings back the literal characters.

Commands (`toggle`, `setStyle`, `insertToken`, `paste` and so on) skip steps
1 to 4 and enter at `reconcile` or at `_commit`.

Every stored value has passed through `normalize`. Nothing may write the
value by another path.

## Features

A feature is a small object with an `id` and a `register` method:

```dart
void register(FeatureRegistry registry) {
  registry.entityType(type, styler: styler); // the type and how it is drawn
  registry.command(command);                 // a named action
  registry.shortcut(shortcut, command);      // a key binding
  registry.toolbarItem(item);                // a selection-toolbar button
  registry.trigger(spec);                    // a suggestion trigger
  registry.inputRule(rule);                  // a typing rule
  registry.detector(detector);               // derived, unstored entities
  registry.changeInterceptor(interceptor);   // rewrite or veto changes
}
```

`ComposerRegistry` is rebuilt when `controller.features` is assigned.
Registering two features with one id throws. Order matters in three places:
the first matching trigger wins, the first matching input rule wins, and
earlier detectors win an overlap.

Toolbar items sort by `order`; a divider separates each hundred. The
built-in orders are bold 10, italic 20, underline 30, strikethrough 40,
monospace 50, spoiler 60, quote 70, code block 80, link 100, clear 900.

## Drawing

`buildTextSpan` calls `buildRichSpan`, which cuts the text at every entity
boundary and folds the active entities' `SpanStyler`s over the base style,
blocks first, then styles in registration order, then tokens. The result is
cached until the value, the style, the theme or the composing range changes.
The trigger range and the remembered selection are not in the cache key;
the code that changes them clears the cache.

Text styles cannot round a corner or span the field's width, so backgrounds
are separate. A styler may return an `EntityDecoration`; `RichDecorations`
wraps the field and paints those shapes, reading rectangles from
`RenderEditable.getBoxesForSelection` during paint. It paints behind the
text when the field has no fill, so opaque colours work, and over it in a
filled field, where colours must be translucent.
Without that layer the span builder falls back to a plain text background.

An inline decoration with `reserveSpace` gets room of its own. The span
builder cuts off the last character of the range and the character before
the range and gives each letter spacing equal to the padding; the engine
puts letter spacing after the glyph. The box of the range then already
includes the trailing room, so the painter extends the shape on the leading
side only.

An empty line at the start or the end of a block has no boxes; the panel
is extended to the line a caret there would be on.

A block that waits on an empty line has no entity. The painter reads
`controller.pendingBlocks` and draws the panel at the caret's line.

`RichMessage` builds the same span with `Text.rich` and paints the same
shapes behind it, reading rectangles from the `RenderParagraph`.

Overlays (toolbar, popup) use `OverlayPortal`. They are wrapped in
`TextFieldTapRegion` and their buttons do not request focus, so tapping them
does not dismiss the keyboard.

## Triggers and suggestions

After every change the controller looks backwards from the caret for a
registered trigger character whose position rule and query pattern match,
and publishes a `TriggerState` on `activeTrigger`. `SuggestionsController`
listens, runs the feature's `search` (with debounce, discarding stale
results by sequence number) and holds the items and the highlight. A pick
returns a `TriggerResult`: insert a token, insert text, or submit.

Typed callbacks of a generic `TriggerSpec<T>` are only ever called through
its own methods (`runSearch`, `buildItem`, `pick`, `unmatched`), because the
registry stores specs as `TriggerSpec<Object?>` and a direct call would fail
at run time.

`SuggestionsController.pick` asks the spec for the result first. A
`ShowSuggestions` result replaces the items and stays in the popup; any
other result goes to `controller.applySuggestion`.

## Leaving a block or a style

`exitForward` and `exitBackward` on the controller read only the kind and
edge rules of the types. A block is left by writing a line break beside it
directly, because an insertion at a block's edge would grow it. The key
bindings live in `RichComposerShortcuts`; each is enabled only where it
applies, so the key otherwise reaches the text field. `RichComposer` shares
the arrow keys with the suggestion popup, which comes first while it is
open.

## Undo

The controller keeps its own snapshots of value and selection, because the
text field's built-in history restores text only. Typing coalesces into
bursts by a timer; commands are single steps. `RichComposerShortcuts`
routes the platform's undo and redo intents to the controller.

## Clipboard

`copy`, `cut` and `paste` live on the controller. Copy writes plain text to
the system clipboard and remembers the styled fragment in memory, shared by
all controllers in the app. Paste restores the fragment when the clipboard
text still matches it. `pasteHandler` and `copyHandler` let an app add
richer formats with a plugin of its choice.

## Tests

| Suite | What it proves |
| --- | --- |
| core `reconcile_table_test.dart` | Each reconciliation rule, one row per case |
| core `property_test.dart` | Invariants hold for random values and edits; reproducible by seed |
| core `*_codec_test.dart` | Golden strings, round trips, randomised round trips |
| core `input_rule_test.dart`, `detector_test.dart` | Rule and detector matching |
| core `performance_test.dart` | Reconciliation stays fast on long text |
| package `controller_test.dart` | Controller logic without a widget |
| package `tokens_test.dart`, `blocks_test.dart`, `input_rules_test.dart`, `clipboard_test.dart` | Features at controller level, plus widget tests where they draw |
| package `rich_composer_test.dart`, `toolbar_test.dart`, `suggestions_test.dart` | Widgets, keys and overlays |
| package `exit_test.dart` | Leaving blocks and styles, at controller level and by key |
| package `rich_message_test.dart` | What the read-only view paints |
| package `readme_test.dart` | The README's samples compile and work |
| example `smoke_test.dart` | Each demo screen opens and shows output |
