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
