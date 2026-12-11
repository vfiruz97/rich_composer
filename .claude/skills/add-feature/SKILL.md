---
name: add-feature
description: Add a new capability to rich_composer as a ComposerFeature - a style, an atomic token, a block, a typing rule, a detector or a toolbar action. Use when asked to add formatting, a new kind of mention-like token, a new Markdown shortcut, or any new behaviour of the composer.
---

# Add a feature

Every capability is a `ComposerFeature`. The controller, the engine and the
widgets must not learn about your type id. Read `AGENTS.md` rules 3 and 4
first, and `docs/decisions.md` for behaviours already settled.

## 1. Decide the kind

| It is | Kind | Start from |
| --- | --- | --- |
| Formatting on any run of characters | `style` | `features/spoiler.dart` |
| A unit inserted and deleted whole | `token` | `TokenFeature<T>` in `features/token.dart` |
| Whole lines | `block` | `features/quote.dart` |
| Text replaced with other text on a trigger | no entity | `features/emoji.dart` |

For a token with a trigger, prefer constructing or subclassing
`TokenFeature<T>` over writing a new feature. `MentionFeature` is twelve
lines on top of it.

## 2. Define the type

```dart
const EntityType.style('acme.highlight', excludes: {TypeIds.code});
```

- The id is the wire name. Once released it never changes. App-defined ids
  are namespaced; a new built-in id goes in `TypeIds` and its definition in
  `StandardTypes` (both in the core), so servers share it.
- Choose the rules deliberately: `edges` (does typing at a boundary extend
  it?), `excludes`, `mergeAdjacent`, `singleLine`, `literal`,
  `tokenDeleteMode`.
- If the behaviour you need cannot be expressed with the existing rules,
  add a rule to `EntityType` and teach `reconcile` to honour it for every
  type. Do not special-case your id. That is an engine change: table test
  rows and a green `property_test.dart` are required.

## 3. Write the feature

Create `packages/rich_composer/lib/src/features/<name>.dart`:

```dart
class HighlightFeature extends ComposerFeature {
  const HighlightFeature({this.shortcuts = true, this.markdown = true});

  final bool shortcuts;
  final bool markdown;

  @override
  String get id => 'acme.highlight';

  @override
  void register(FeatureRegistry registry) {
    registry.entityType(type, styler: styler);
    final command = ComposerCommand.toggle(type.id);
    registry.command(command);
    if (shortcuts) registry.shortcut(shortcut, command);
    registry.toolbarItem(item);
    if (markdown) registry.inputRule(rule);
  }
}
```

Checklist:

- [ ] Const constructor. Every part that can be unwanted has a flag
      (`shortcuts`, `markdown`), matching the built-in features.
- [ ] Every string the user sees (toolbar label and tooltip, hint, button
      text) is a constructor parameter with an English default, such as
      `label = 'Highlight'`, so an app can translate it. Test that a given
      label reaches the drawn tooltip.
- [ ] Drawing goes through `SpanStyler`; colours come from
      `RichComposerTheme`, never a literal. A background is an
      `EntityDecoration` returned from the styler, not a text
      `backgroundColor`. Set `reserveSpace` when the shape would touch
      the neighbouring text. The same styler draws the type in
      `RichMessage`; test it there too.
- [ ] Code that draws a decoration reads it with
      `theme.decorationOf(entity, styler)`, never `styler.decoration`
      directly, so `RichComposerTheme.typeDecorations` can replace it.
- [ ] Anything drawn in an overlay that is not an `OverlayPortal` below
      the composer (the system text menu is one) is wrapped in
      `MaterialUiBridge`, or it breaks in apps on Flutter's own Material.
      `material_ui_bridge_test.dart` runs the composer without `material_ui`
      ancestors; extend it for new UI.
- [ ] A new colour or metric is a field on `RichComposerTheme` with a
      default from `ColorScheme`, and is added to `copyWith`, `lerp`, `==`
      and `hashCode`.
- [ ] The shortcut does not collide with one in the README table or with a
      platform shortcut (Mod+S, Mod+P and Mod+W are taken by apps).
- [ ] The toolbar `order` places the button sensibly; see the list in
      `docs/architecture.md`.
- [ ] A typing-rule id is a constant in `InputRuleIds`.
- [ ] User-visible strings are constructor parameters with English
      defaults.
- [ ] Tokens set `semanticsName` so screen readers announce them.
- [ ] Extra commands on the controller are an `extension` in the feature's
      file (see `LinkCommands`), not new methods on the controller.
- [ ] Exported from `lib/rich_composer.dart`.
- [ ] Decide whether it joins `ComposerFeature.defaults`. Features that need
      app data, and blocks, are opt-in.

## 4. Codecs

A new type is carried by JSON and HTML with no work (HTML uses a
`data-type` span). Check:

- [ ] Should `HtmlCodec` write a real tag for it? Add it to the tag maps and
      a golden test.
- [ ] Does `MarkdownCodec` have syntax for it? If not it is written as
      plain text, or as an entity link with `entityLinks`. Say which in the
      feature's doc comment.

## 5. Tests

- [ ] Controller-level tests in `packages/rich_composer/test/`: toggle on a
      range and with a caret, exclusion against links or tokens,
      combination with monospace, undo, the typing rule and its negative
      cases (including inside monospace, where it must not fire), a JSON
      round trip.
- [ ] A widget test for each key binding and for anything drawn. Assert on
      the painted span or the recorded paint calls, not only on the stored
      value.
- [ ] For a token: insertion, whole deletion, caret snapping, the trigger
      opening and closing, a pick.
- [ ] For a block: the caret's line, a multi-line selection, an empty line,
      a line break inside and on the empty last line. The shared block
      behaviour must hold for it too: its panel shows while it waits on an
      empty line (`pendingBlocks`) and over an empty last line, the arrow
      keys leave it at the edge of the text (`exitForward`,
      `exitBackward`), and deleting the last of its text or pressing
      Backspace in an empty field drops it (`dropPending`).
- [ ] For a trigger: a pick that returns `ShowSuggestions` or
      `CloseSuggestions`, if the feature exposes `onPick`.

## 6. Document and demonstrate

- [ ] Doc comment on the class with a sample and its shortcut.
- [ ] A row in the README's feature table (and shortcut and Markdown tables
      if it has them).
- [ ] Shown simply in the example's full-featured screen.
- [ ] An entry under `## Unreleased` in `CHANGELOG.md`.
- [ ] An entry in `docs/decisions.md` for any behaviour you had to choose.

## 7. Verify

Run the `verify` skill, then the `visual-check` skill if anything is drawn.
