## Unreleased

## 0.3.0

- Every toolbar label and tooltip can be translated: `label` on each
  feature, and `boldLabel`, `italicLabel`, `underlineLabel` and
  `strikethroughLabel` on `BasicStylesFeature`. `RichComposer` passes
  `formatMenuLabel` and `formatMenuBackLabel` to the text field's menu.
- The suggestion list scrolls only as far as needed to keep the highlight
  in view, instead of centring it on every arrow press.
- The arrow keys keep the highlighted suggestion in view with the mouse
  resting over the list. A row scrolled under the pointer no longer takes
  the highlight back; only moving the mouse does.

## 0.2.0

- `RichComposer` works in an app that builds its screens with Flutter's own
  Material library. It supplies the `material_ui` `Material` and
  localizations it needs itself (`MaterialUiBridge`), including around the
  system text menu. `materialTheme` gives it the app's colours and font.
- `RichComposer` has `onTap`, `autocorrect` and `enableSuggestions`, passed
  to its text field.
- `RichComposerTheme.typeDecorations` replaces the background of any type:
  the panel, bar, radius and padding of a quote or a code block, or the
  shape behind monospace. With `typeStyles` every kind of formatting can be
  restyled from the theme. `EntityDecoration` has value equality.
- `RichComposer.suggestionsMaxWidth` and `suggestionsMaxHeight` size the
  suggestion popup; `double.infinity` makes it as wide as the field.
- In a field with no fill, `RichComposer` paints panels and backgrounds
  behind the text, so a theme can give them opaque colours without hiding
  the text. A filled field still has them painted over the text, in
  translucent colours. `RichDecorations.paintBehindText` chooses the layer
  for a field of your own.
- `RichComposer` hides its hint while a block waits in the empty field, so
  the hint does not look like the block's text. It is made transparent,
  not removed, so the field keeps its height.

- **Breaking:** monospace combines with bold, italic, underline,
  strikethrough and spoiler instead of excluding them. Their buttons work
  inside it, and applying monospace keeps them. Links stay excluded.
  Markdown typed inside monospace still stays as typed, and a paste into it
  is still plain.
- `RichMessage`, a read-only widget that draws a value like the composer
  does, with the quote bar, code panels and rounded backgrounds.
- A block toggled on an empty line, or started by a typed fence or quote
  marker, shows its panel at once. `controller.pendingBlocks` lists them.
- The arrow keys leave a quote or a code block at the edge of the text by
  adding a line beside it, and stop a style at the very end of the text.
  `exitForward` and `exitBackward` on the controller do the same; `exitKeys`
  on `RichComposer` and `RichComposerShortcuts` switches the keys off.
- Inline monospace has 3 px of room on each side, so its background no
  longer touches the neighbouring text. `EntityDecoration.reserveSpace`
  gives any inline decoration the same.
- A pick can show a second level of suggestions (`ShowSuggestions`) or close
  the popup and insert nothing (`CloseSuggestions`). `EmojiFeature` has an
  `onPick` callback, and `controller.applySuggestion` applies a result.
- A new empty line at the end of a code block or a quote is inside its
  panel at once, in the field and in `RichMessage`.
- Deleting all the text also drops the block or the styles that would have
  applied to the next character, and so does deleting the line break in
  front of an empty line. Backspace in an empty field drops a block or a
  style that waits there (`controller.dropPending`).
- In a strip of suggestions the left and right arrow keys move the
  highlight.
- `RichComposer` has `cursorWidth`, `cursorHeight`, `cursorRadius` and
  `cursorColor`. The caret is 1.5 px wide by default instead of 2.

## 0.1.1

- A fence followed by a line break starts a code block, and three backticks
  on a new last line of a code block end it.
- The quote panel is as wide as the longest line of the quote instead of the
  whole field. `EntityDecoration.block` has a `hugContent` option for this;
  code blocks still span the field.
- Fixed: the selection toolbar appeared as an empty shape when no feature
  registered a toolbar item.

## 0.1.0

Initial release.

- `RichComposerController`, a `TextEditingController` that keeps typed ranges
  over plain text, with undo and redo that restore them.
- `RichComposer` widget, selection toolbar with inline link editing, Format
  entry in the context menu, suggestion popup.
- Features: basic styles, monospace, spoiler, link (with optional address
  detection), clear formatting, quote, code block, mention, command, hashtag,
  emoji and custom tokens.
- Keyboard shortcuts and Markdown typing rules, each removable.
- In-app rich copy and paste with paste and copy handler hooks.
- Painted decorations: rounded backgrounds, token pills, quote bar.
- Codec output from the controller with `encode` and `decode`, and
  `submitDetected` to send detected links.
- Example app with three screens.
