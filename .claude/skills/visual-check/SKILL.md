---
name: visual-check
description: Look at rich_composer running - build the example app and check on screen that a change draws and behaves correctly. Use after any change to widgets, painters, stylers, overlays, themes or the example, and whenever asked to confirm something works in the real app rather than only in tests.
---

# Visual check

Widget tests prove geometry against a test font. They do not show whether
something looks right. Anything drawn needs a look.

## Web (works on any machine with Chrome)

```sh
cd packages/rich_composer/example
flutter build web --release
cd build/web && python3 -m http.server 8765 --bind 127.0.0.1
```

Open `http://127.0.0.1:8765/`, wait a few seconds for the first frame, and
open a demo screen. Stop the server when done.

## Desktop or device

```sh
cd packages/rich_composer/example
flutter run -d macos     # or: -d chrome, an emulator, a phone
```

## What to exercise

In the full-featured screen:

- Type `**bold**`, `_italic_`, `` `mono` ``, `||secret||`: the delimiters
  vanish and the style appears; one undo brings them back.
- Type `> ` then text: the quote bar and panel appear beside the text
  without overlapping it. Add a line, then leave on an empty line.
- Type three backticks and a line break on an empty line: the code panel
  appears at once, before any character. Type code, then press the down
  arrow on its last line: a plain line appears below the panel.
- In a code block add a line (Shift+Enter): the panel covers the new empty
  line before anything is typed on it.
- Start a code block or a quote in an empty field and press Backspace: the
  empty panel goes away. Type one character in a new block and delete it:
  the panel goes with it.
- Paste Markdown (`**b**`, a `> ` line, a fenced block): it arrives
  formatted, because the demo sets `parseMarkdownOnPaste`.
- Tap a sent bubble: its text returns to the field with all formatting, and
  sending replaces that bubble.
- Select text inside monospace and press Mod+B: it becomes bold monospace.
  Type `__x__` inside monospace: it stays as typed.
- Type `` `mono` `` straight after a word and type on after it (use the
  right arrow at the end first): the background has a little room on both
  sides and does not touch the neighbouring letters.
- Send a message with a quote, a code block and monospace: the bubble above
  the field draws them like the field did.
- Type `:thu` and pick the thumb: a second strip of skin tones replaces the
  first; the left and right arrows move the highlight.
- Type `@an`: the popup sits above the field; arrows move the highlight,
  Enter picks, Escape closes and keeps focus. Backspace after the mention
  removes it whole.
- Select text: the toolbar appears above the selection with correct toggle
  states. Open the link button; the selection stays highlighted while the
  URL field has focus.
- Right-click (or long-press on a phone): the menu has Format.
- Copy a styled range and paste it: the formatting returns.
- Switch the output tabs: raw text, JSON, Markdown and HTML follow the
  field.

The example uses `material_ui` throughout. For a change to anything an app
on Flutter's own Material would show, also run the composer inside such an
app (one migrating to the package is ideal), or rely on
`material_ui_bridge_test.dart` and say so.

Then the mentions-only and custom-token screens, and both light and dark
themes (the example follows the system setting).

## Known limits of automated browsers

- An automated browser may not be allowed to write the system clipboard, so
  a paste cannot be driven from it. Paste by hand, or rely on
  `clipboard_test.dart`.
- Synthetic key presses may drop modifiers. Shift+Enter arriving as Enter
  will send the message; that is the tool, not the package. Key bindings are
  covered by widget tests.
- On the web, monospace needs a font bundled with the app.

## Reporting

Say exactly what you looked at: platform, theme, which screens, which of
the items above. List what you did not look at. "Checked on web, dark theme,
full-featured screen only" is a complete and useful report; "verified
visually" is not.
