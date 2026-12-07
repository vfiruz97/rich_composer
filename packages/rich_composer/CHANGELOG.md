## Unreleased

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
