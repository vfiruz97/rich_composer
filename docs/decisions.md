# Decisions

Behaviours that were chosen on purpose, and features that were left out on
purpose. Before changing one, read why it is the way it is; if you change
it, update this file in the same pull request.

Add new entries at the end of the relevant section: what was decided, and
the reason in a sentence or two.

## Model and engine

- **Tokens occupy real characters.** A mention is the text `@Ann` plus an
  entity, not a placeholder. Raw text stays readable, copy and paste work
  with any app, and the IME is unaffected.
- **A token is valid only while its text equals `data['display']`.** A
  token whose text was altered is dropped rather than repaired.
- **Conflict priority is block, then token, then style;** within one kind
  the newer entity wins.
- **Replacing exactly the range of a style keeps the style** when the type
  grows at its end. Selecting a bold word and typing over it stays bold.
- **A line break inside inline monospace or a link splits the style** and
  keeps both halves, rather than ending it and unstyling the rest.
- **CR LF is two units.** Lines are delimited by LF alone, so a block may
  end between CR and LF even though the pair is one grapheme cluster.
- **Malformed UTF-16 never throws.** The grapheme lookup falls back to
  surrogate-pair checks, because such text can reach a server.
- **Unknown type ids are preserved** as opaque, non-growing, non-merging
  styles, so a newer client's entities survive an older one.

## Controller

- **`text =` and `clear()` drop all entities.** They mean "replace
  everything with plain text".
- **Toggling a style with the toolbar does not override an excluding
  style.** A link over monospace leaves the monospace; the button is shown
  disabled there.
- **Monospace combines with bold, italic, underline, strikethrough and
  spoiler,** and excludes only links. It was exclusive up to 0.1.1; a
  version that old drops one of two overlapping styles it receives.
- **Text inside monospace is literal.** A typing rule does not fire when one
  of its delimiters lies inside it, so `__init__` and `**kwargs` stay as
  typed, and a paste into it keeps only the text. Delimiters typed around a
  monospace range do wrap it. This is the `literal` rule on `EntityType`.
- **Token atomicity and typing rules wait for the IME.** While a
  composition is active, entities still shift but nothing is expanded or
  rewritten until it commits.
- **Typing rules fire only on a single typed character.** Text inserted in
  one piece (paste, autocorrect, `insertText`) is never converted.
- **A typing rule is its own undo step.** One undo restores the literal
  characters.
- **An insertion equal to the last copied fragment restores its entities,**
  whatever path it arrived by. This makes the system menu's paste work.
  The cost is that typing-like insertions of that exact multi-character text
  are treated as a paste; single characters never are.
- **A paste into a literal type, or one that excludes all styles, is
  plain.**
- **Entities of types the target controller lacks are dropped on paste.**
- **Undo is the controller's own.** It is exact inside
  `RichComposerShortcuts`. Undo arriving by another route (a platform undo
  manager outside it) restores text only.
- **Right or down at the very end of the text stops the styles there** for
  what is typed next, without moving the caret. Inside the text a style
  boundary takes no extra key press; the key just moves on.

## Tokens and triggers

- **The app supplies the full display text,** including the trigger
  character if it wants one. The package does not add `@`.
- **A mention may be inserted inside inline monospace** and clips it. The
  trigger stays closed only where a type explicitly excludes the token,
  such as a code block.
- **Escape keeps a trigger closed for that word,** until the trigger
  character is deleted or the caret moves to another word.
- **Mention, command, hashtag and emoji features are opt-in.** They need app
  data, so they are not in `ComposerFeature.defaults`.
- **A second level of suggestions lives in the popup, not the controller.**
  `ShowSuggestions` replaces the items and leaves the trigger text alone;
  typing on runs a new search and replaces them again.
- **In a strip, left and right move the highlight** instead of the caret
  while the popup is open. In a list they still move the caret.

## Blocks

- **Quote and code block are opt-in,** not in the defaults.
- **A block cannot exist on an empty line,** because an entity has a
  positive length. Toggling a block there, or typing its marker, starts the
  block with the next typed character.
- **A line break continues a block; one on its empty last line ends it.**
  This is how the caret leaves from a soft keyboard.
- **An arrow key leaves a block only at the edge of the text.** Down or
  right on the last line of a block that ends the text adds a line after
  it; up or left on the first line of a block that starts the text adds one
  before it. Anywhere else the key already has somewhere to go, so it is
  left alone. "Last line" is the last row as the field wraps the text.
- **A deletion that empties the text, or joins two lines, drops what was
  waiting for the next character.** The block or style belonged to text
  that is gone. Deleting the last character of a line that is not the whole
  text keeps it, so the line can be retyped. Backspace at the start of an
  empty text has nothing to delete and drops it too; a soft keyboard sends
  nothing there, so on phones the first rule does the work.
- **An empty first or last line of a block is inside its panel.** It has no
  text box, so its extent comes from the caret's line.
- **A block waiting on an empty line is drawn, not stored.** Its panel is
  painted on the caret's line from the pending state. The value still holds
  no zero-length entity, and moving the caret away drops the block.
- **Backspace at the start of a block joins the previous line into it.** It
  does not unwrap the block; the toggle does.
- **A code fence opens with a space or a line break, on an empty line
  only,** and closes with three backticks alone on a new last line of the
  block. The closing fence leaves an empty line after the block for the
  caret. A fence above more lines of the block, or with text behind it,
  stays as typed. A fence that is the whole block removes the block.
- **A quote panel is as wide as the quote's longest line; a code block
  panel spans the field.** The bar side stays at the edge of the field.
- **Links are excluded inside a quote**, and so detected web addresses are
  not drawn there either.

## Codecs

- **JSON is the canonical, lossless form** and carries a version field.
- **HTML is lossless** through `data-type`, `data-entity` and `data-c`
  (which names the pieces of an entity split to keep tags nested).
  `HtmlCodec.foreign()` is the lenient reader for other programs' HTML.
- **Markdown is lossy by design.** Whitespace at the edge of a styled range
  is left unstyled, because spaced delimiters are not emphasis. Tokens and
  app types are written as plain text unless `entityLinks` is on.
- **In Markdown, italic is written with `_`** and falls back to `*` inside a
  word. Italic is always the innermost emphasis, so bold or underline never
  open inside it; that removes an ambiguity between single and double
  delimiters.
- **`__text__` is bold by default,** in the codec and in the typing rule.
  Underline is then `<u>text</u>`. `underscoreUnderline` switches both.
- **In Markdown a style on monospace is written outside the code span,**
  since nothing inside one is parsed. A style over part of a monospace
  range splits it into two spans, which merge again when read back through
  a registry.
- **`tokenLinks` take precedence over `entityLinks`** for their types. A
  token without an id is written as its plain text, since there is nothing
  to link to. Parentheses in the id are percent-encoded so the address
  never needs angle brackets, which simpler readers do not understand.
- **Markdown is chat-flavoured:** a line break is a line break; there are no
  paragraphs, headings or lists.

## Widgets and drawing

- **Material comes from the `material_ui` package,** with a minimum Flutter
  of 3.47, because the Material library inside Flutter is deprecated there.
- **`RichComposer` bridges to apps still on Flutter's Material library.**
  Such an app has no `material_ui` `Material` or localizations, and the
  field throws without them. `MaterialUiBridge` adds only what is missing,
  so it does nothing in a `material_ui` app. The system text menu is built
  in the app's overlay, outside the field, so it is wrapped separately. The
  package itself still imports only `material_ui`; the app's theme is not
  read across, it is given with `materialTheme`.
- **`clearOnSubmit` defaults to true.**
- **Enter sends on desktop and web; on phones it adds a line.** Shift+Enter
  always adds a line.
- **Phones get a Format entry in the system text menu** instead of the
  floating toolbar by default. It is a second level of the same menu, not a
  nested submenu.
- **The toolbar appears one frame after the selection changes,** because it
  reads its position from the laid-out text.
- **The toolbar does not appear when there are no items to show.**
- **Decorations are painted behind the text when the field has no fill,**
  so a theme may give opaque panel colours and the text stays readable.
  Over a filled field they are painted over the text, since the fill would
  cover them; colours must then be translucent. `RichComposer` reads the
  fill from its `InputDecoration` or the input decoration theme;
  `RichDecorations` paints over unless `paintBehindText` is set.
- **Markdown writes a lone web address as typed.** Between spaces or line
  edges, an address is not escaped, so a renderer that links bare
  addresses gets the right one; the reader takes it as typed. An address
  that ends in `*`, `_` or `~`, or touches other text, is escaped, because
  a delimiter there may belong to a style around it.
- **The hint is hidden while a block waits in the empty field.** Drawn in
  the block's panel it reads as the block's text. It is made transparent
  rather than removed, so the field does not change height.
- **`RichComposer`'s default decoration has 12 px of content padding,** so
  the quote bar has room. With no horizontal padding the panel stays inside
  the field and the bar overlaps the first pixels of text.
- **Token pills are off by default** and switched on by
  `RichComposerTheme.tokenBackgroundColor`.
- **Room beside inline monospace is letter spacing,** on the last character
  of the range and on the character before it. Nothing else can widen a
  line without adding a character or a placeholder, which the field must
  not contain. The room is made only when the decorations are painted
  (`RichDecorations`, `RichMessage`); the plain-background fallback has
  none. Checked for left-to-right text only.
- **A theme decoration replaces the type's own whole,** not field by
  field, so what the app writes is what is drawn. Text styles merge, as
  `typeStyles` always did.
- **The caret is 1.5 px wide by default,** thinner than the text field's 2.
- **`RichMessage` takes its horizontal padding itself,** 12 px by default,
  for the same reason the composer does: panels and the quote bar are drawn
  in it. It paints behind the text; the composer paints over it.
- **`RichMessage` is display only.** It does not hide spoilers until tapped
  or make links tappable.
- **Detected entities are never stored.** They are drawn, and included in
  output only on request (`includeDetected`, `submitDetected`).
- **Button labels are English strings on the items,** passed in by
  constructor, so apps localise them without a delegate.
- **Only plain text goes to the system clipboard.** Flutter cannot write
  other formats without a plugin, and the package takes no such dependency.

## Deferred

Not built yet, by agreement. Each is a reasonable next feature.

- A date or time style.
- Image tokens (custom emoji drawn as pictures).
- A Delta-style codec.
- Tap handling in `RichMessage`: revealing spoilers and opening links.
- A way to add a line between two adjacent blocks, and beside a block from
  a soft keyboard without a button of the app's own.
- An option to count offsets in code points instead of UTF-16 code units.
- A language label and syntax highlighting for code blocks.
- Collapsed quotes.
- A CI job on the minimum supported Flutter version.
- Windows and Linux runner folders for the example.
