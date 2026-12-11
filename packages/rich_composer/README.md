# rich_composer

A rich text input for composing messages. It is a stock `TextField` driven by
a controller that keeps formatting as ranges over plain text, so the IME,
autocorrect, selection handles and accessibility keep working.

```dart
RichComposer(controller: controller, onSubmit: send)
```

![The formatting toolbar over selected text, with a mention, a code block and a link](https://raw.githubusercontent.com/vfiruz97/rich_composer/main/packages/rich_composer/screenshots/toolbar.png)

![The composer with the raw text of the message shown under the field](https://raw.githubusercontent.com/vfiruz97/rich_composer/main/packages/rich_composer/screenshots/composer.png)

## Features

- **Styles on any part of the text**: bold, italic, underline, strikethrough,
  monospace, spoiler and link. They stack, and which ones exclude each other
  is configurable.
- **Atomic tokens**: mentions, commands, hashtags and your own. A token is
  deleted as one unit and the caret never lands inside it.
- **Suggestions on a trigger**: `@`, `/`, `#`, `:` or any character, with your
  search callback and your item builder.
- **Selection toolbar** with toggle states and inline link editing, plus a
  Format entry in the system text menu.
- **Keyboard shortcuts and Markdown as you type**, each removable.
- **Optional blocks**: quote and code block.
- **Undo and redo** that restore formatting.
- **Copy and paste** that keep formatting inside the app.
- **Codecs**: lossless JSON, Markdown and HTML, and an interface for your own.
- **A read-only view**, `RichMessage`, that draws a sent message the way the
  composer drew it.
- Every piece of UI (toolbar, suggestion popup, context menu) is replaceable,
  and colours follow the app's `ThemeData`.

Supports Android, iOS, web, macOS, Windows and Linux. The only dependencies
are `material_ui` and the pure-Dart `rich_composer_core`.

## Quick start

```dart
import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

class Chat extends StatefulWidget {
  const Chat({super.key});

  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final controller = RichComposerController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void send(RichValue message) {
    print(message.text); // plain text
    print(const EntitiesJsonCodec().encode(message)); // text + entities
  }

  @override
  Widget build(BuildContext context) {
    return RichComposer(
      controller: controller,
      placeholder: 'Message',
      onSubmit: send,
    );
  }
}
```

Enter sends on desktop and web; Shift+Enter adds a line. On phones Enter adds
a line, so put a send button in `trailing` and call
`RichComposerState.submit()`, or set `submitBehavior`.

## The value

The value is plain text plus a list of typed ranges:

```dart
controller.rawText;    // 'Hi Ann'
controller.entities;   // [Entity(bold, 0..2), Entity(mention, 3..6, {id: 42})]
controller.richValue;  // both, as one immutable RichValue

controller.encode(const EntitiesJsonCodec()); // lossless JSON map
controller.encode(const MarkdownCodec());     // **Hi** @Ann
controller.encode(const HtmlCodec());         // <b>Hi</b> <span ...>@Ann</span>

controller.decode(const EntitiesJsonCodec(), json); // load a draft
```

Offsets are UTF-16 code units, the same as a Dart `String` index. The JSON
shape is `{"v": 1, "text": "...", "entities": [{"type", "offset", "length",
"data"}]}`. Markdown is lossy by design (see `MarkdownCodec`); JSON and HTML
are lossless. Implement `RichCodec<T>` for your own wire format.

## Choosing features

Every capability is a `ComposerFeature`. The default set is the basic styles,
monospace, spoiler, link and clear formatting. Pass your own list to add or
remove:

```dart
final controller = RichComposerController(
  features: [
    const BasicStylesFeature(underline: false),
    const LinkFeature(detect: true), // draw typed web addresses as links
    const QuoteFeature(),
    const CodeBlockFeature(),
    MentionFeature<User>(
      search: (query) => api.searchMembers(query), // sync or async
      toToken: (u) => TokenData(display: '@${u.name}', data: {'id': u.id}),
      itemBuilder: (context, u, highlighted) =>
          ListTile(selected: highlighted, title: Text(u.name)),
    ),
    HashtagFeature(search: (query) => api.searchTags(query)),
  ],
);
```

| Feature | Adds |
| --- | --- |
| `BasicStylesFeature` | bold, italic, underline, strikethrough |
| `CodeFeature` | inline monospace; combines with the other styles except links, and Markdown typed inside it stays literal |
| `SpoilerFeature` | spoiler |
| `LinkFeature` | links with an inline URL editor; optional address detection |
| `ClearFormattingFeature` | a command and button that remove styles |
| `QuoteFeature` | block quote |
| `CodeBlockFeature` | code block with a language |
| `MentionFeature<T>` | `@` mentions |
| `CommandFeature<T>` | `/` commands at the start of the message |
| `HashtagFeature` | `#` hashtags, suggested or typed |
| `EmojiFeature<T>` | `:shortcode` to emoji text |
| `TokenFeature<T>` | your own token type and trigger |

### Shortcuts

| Action | Shortcut (Mod is Cmd on Apple platforms, Ctrl elsewhere) |
| --- | --- |
| Bold, italic, underline | Mod+B, Mod+I, Mod+U |
| Strikethrough | Mod+Shift+X |
| Monospace | Mod+Shift+M |
| Spoiler | Mod+Shift+P |
| Link | Mod+K |
| Quote | Mod+Shift+B |
| Clear formatting | Mod+Shift+N |

Pass `shortcuts: false` to a feature to drop its bindings, or give
`RichComposer.shortcuts` your own map.

The arrow keys also leave what the caret is in when it sits at the edge of
the text, where they would otherwise do nothing:

| Key | Where | Result |
| --- | --- | --- |
| Down or Right | last line of a quote or code block that ends the text | a new line after the block |
| Up or Left | first line of a block that starts the text | a new line before the block |
| Down or Right | the very end of the text, inside a style such as monospace | the style stops for what is typed next |
| Backspace | an empty field with a block or a style waiting for text | the block or style is dropped |

`exitKeys: false` switches this off. `controller.exitForward()` and
`exitBackward()` do the same from your own button, which is how a phone
without arrow keys can offer it.

### Markdown as you type

`**bold**`, `__bold__`, `*italic*`, `_italic_`, `~~strike~~`, `` `mono` ``,
`||spoiler||`, `> ` for a quote and `` ```dart `` plus a space or a line
break for a code block. Three backticks on a new last line of a code block
end it. One undo brings back the characters as typed.

```dart
RichComposerController(markdownShortcuts: false); // all off
RichComposerController(
  disabledInputRules: {InputRuleIds.italicUnderscore}, // one off
);
const BasicStylesFeature(underscoreUnderline: true); // __text__ underlines
```

## A custom token

`TokenFeature<T>` gives you a token type with its own trigger:

```dart
TokenFeature<Ticker>(
  typeId: 'acme.ticker',
  trigger: r'$',
  search: (query) => tickers.where((t) => t.symbol.startsWith(query)).toList(),
  toToken: (t) => TokenData(display: '\$${t.symbol}', data: {'symbol': t.symbol}),
  style: (base, theme) => base.copyWith(color: Colors.teal),
  itemBuilder: (context, t, highlighted) =>
      ListTile(selected: highlighted, title: Text(t.symbol)),
)
```

Tokens can also be inserted from code:

```dart
controller.insertToken(TypeIds.mention, display: '@Ann', data: {'id': '42'});
```

## Writing a custom feature

A feature registers what it contributes; the controller has no built-in
knowledge of any type. This one adds a highlight style with a shortcut, a
toolbar button and a typing rule:

```dart
class HighlightFeature extends ComposerFeature {
  const HighlightFeature();

  static const typeId = 'acme.highlight';

  @override
  String get id => typeId;

  @override
  void register(FeatureRegistry registry) {
    // 1. The type and its editing rules, and how it is drawn.
    registry.entityType(
      const EntityType.style(typeId, excludes: {TypeIds.code}),
      styler: SpanStyler.style(
        const TextStyle(),
        decoration: (entity, theme) =>
            const EntityDecoration(color: Color(0x55FFEB3B)),
      ),
    );

    // 2. A command, bound to Mod+Shift+H.
    registry.shortcut(
      const ComposerShortcut.mod(LogicalKeyboardKey.keyH, shift: true),
      ComposerCommand.toggle(typeId),
    );

    // 3. A toolbar button that shows the toggle state.
    registry.toolbarItem(const ToolbarItem.toggle(
      typeId: typeId,
      icon: Icons.highlight,
      label: 'Highlight',
      order: 65,
    ));

    // 4. ==text== applies it while typing.
    registry.inputRule(const DelimiterRule(
      id: 'acme.highlight.equals',
      delimiter: '==',
      typeId: typeId,
    ));
  }
}
```

A feature can also register a suggestion `trigger`, a `detector` (matches
drawn like entities without being stored) and a `changeInterceptor` that can
rewrite or veto every change.

## Customising the UI

```dart
RichComposer(
  controller: controller,
  leading: [IconButton(icon: const Icon(Icons.add), onPressed: attach)],
  trailing: [IconButton(icon: const Icon(Icons.send), onPressed: submit)],
  toolbarBuilder: (context, state) => MyToolbar(state),
  suggestionsBuilder: (context, suggestions) => MyPopup(suggestions),
  contextMenuBuilder: (context, editable) => MyMenu(editable),
  decoration: const InputDecoration(border: OutlineInputBorder()),
)
```

Every label is a parameter with an English default, so the composer can be
shown in any language: `label` on each feature (`boldLabel` and the rest on
`BasicStylesFeature`), the link row's `hintText`, `backLabel`, `applyLabel`
and `removeLabel`, and `formatMenuLabel` and `formatMenuBackLabel` on
`RichComposer`. The system text menu (Copy, Paste) follows the app's
localizations.

```dart
const BasicStylesFeature(boldLabel: 'Жирный', italicLabel: 'Курсив');
const QuoteFeature(label: 'Цитата');
```

Colours come from `RichComposerTheme`, a `ThemeExtension` whose defaults are
derived from the `ColorScheme`:

```dart
ThemeData(
  extensions: [
    RichComposerTheme.fallback(theme).copyWith(
      accentColor: Colors.teal,
      tokenBackgroundColor: Colors.teal.withValues(alpha: 0.12), // token pills
    ),
  ],
)
```

Each kind of formatting can be restyled on its own: `typeStyles` merges a
text style over a type, and `typeDecorations` replaces the panel or shape
behind it. Both apply in the field and in `RichMessage`. In a field with no
fill the shapes are painted behind the text, so opaque colours are fine; in
a filled field they are painted over it, so give translucent ones.

```dart
RichComposerTheme.fallback(theme).copyWith(
  typeStyles: {
    TypeIds.quote: const TextStyle(fontStyle: FontStyle.italic),
    TypeIds.codeBlock: const TextStyle(fontSize: 13),
  },
  typeDecorations: {
    TypeIds.quote: const EntityDecoration.block(
      color: Color(0x14000000),
      barColor: Colors.black,
      barWidth: 2,
      hugContent: true,
    ),
  },
)
```

The caret is set with `cursorWidth`, `cursorHeight`, `cursorRadius` and
`cursorColor`; it is 1.5 px wide by default.

### In an app built on Flutter's own Material library

The composer's widgets come from the `material_ui` package, which does not
see the `Material`, theme and localizations of `package:flutter/material.dart`.
`RichComposer` supplies what it is missing itself, so it works in such an
app unchanged. Give it the app's colours and font with `materialTheme`, a
`material_ui` `ThemeData`:

```dart
import 'package:material_ui/material_ui.dart' as mu;

RichComposer(
  controller: controller,
  materialTheme: mu.ThemeData(
    colorScheme: mu.ColorScheme.fromSeed(seedColor: brandColor),
    fontFamily: 'Inter',
  ),
  decoration: const mu.InputDecoration(border: mu.InputBorder.none),
)
```

`decoration` is a `material_ui` `InputDecoration` too. Wrap your own widgets
built on `material_ui` in `MaterialUiBridge` for the same effect.

The controller also works with a plain `TextField` when you do not want the
`RichComposer` shell. Wrap it with `RichComposerShortcuts` and
`RichDecorations` for the shortcuts and painted backgrounds.

## Showing a sent message

`RichMessage` draws a value read-only with the same styles, rounded
backgrounds, quote bar and code panels as the composer. Give it the registry
of the controller that composed the value, or one built from the same
features:

```dart
final registry = ComposerRegistry([
  ...ComposerFeature.defaults,
  const QuoteFeature(),
  const CodeBlockFeature(),
]);

RichMessage(value: message, stylers: registry)
```

The panels are drawn in the widget's own `padding` (12 px on each side by
default), so put the horizontal padding of a message bubble there instead of
around the widget. It does not reveal spoilers or open links on a tap.

## Editing a sent message

Keep the `RichValue` you got from `onSubmit` (or its JSON) and give it back
to the controller. Nothing is parsed, so every entity returns as it was:

```dart
controller.richValue = message;                       // the value itself
controller.decode(const EntitiesJsonCodec(), json);   // or its JSON
controller.decode(const MarkdownCodec(), markdown);   // or Markdown text
```

Markdown cannot carry mentions and other tokens unless it was written with
`MarkdownCodec(entityLinks: true)`; prefer JSON for storage.

When the server or the renderer already has its own link form for a token,
write it that way with `tokenLinks`:

```dart
const codec = MarkdownCodec(tokenLinks: [
  MarkdownTokenLink(typeId: TypeIds.mention, scheme: 'acme-user:'),
]);
codec.encode(controller.richValue); // Hi [@Ann](acme-user:42)
```

## Reacting to a picked suggestion

A trigger's `onPick` decides what a pick does. Besides inserting a token or
text it can show a second level in the same popup, or close the popup and
leave the rest to the app:

```dart
EmojiFeature<Emoji>(
  search: findEmoji,
  toText: (emoji) => emoji.text,
  onPick: (emoji, query) {
    if (emoji.tones.isNotEmpty) return ShowSuggestions(emoji.tones);
    if (emoji.isGroup) {
      openEmojiPanel(emoji); // your own picker
      return const CloseSuggestions();
    }
    return null; // insert the emoji
  },
)
```

In a strip the left and right arrow keys move the highlight, as up and down
do in a list.

## Paste and copy

Pasted text is inserted as it is: `**bold**` stays seven characters, the
same as when a whole word is inserted by autocorrect. Set
`parseMarkdownOnPaste: true` to read pasted text as Markdown instead, so
styles, quotes and fenced code blocks arrive formatted.

Text copied from a composer and pasted into any composer in the same app
keeps its formatting. Flutter can only put plain text on the system
clipboard, so other apps receive plain text. To read or write richer formats,
plug in the clipboard plugin of your choice:

```dart
RichComposerController(
  parseMarkdownOnPaste: true,
  pasteHandler: (request) async {
    final html = await myClipboard.readHtml();
    return html == null ? null : const HtmlCodec.foreign().decode(html);
  },
);
```

## Limiting input

```dart
RichComposerController(
  onBeforeChange: (old, proposed, cause) =>
      proposed.text.length > 4096 ? old : proposed,
);
```

## Notes

- Block panels and the quote bar are drawn in the field's content padding.
  With your own `InputDecoration`, keep at least 8 px of horizontal padding.
- On the web, monospace text needs a monospace font bundled with the app;
  set `RichComposerTheme.monospaceFontFamily` to it.
- A block toggled on an empty line, or started by its marker, shows its
  panel at once and becomes part of the value with the first character.
- Detected entities (`LinkFeature(detect: true)`) are not part of the value.
  Use `submitDetected: true` on `RichComposer` or
  `controller.encode(codec, includeDetected: true)` to send them.

## Example

The `example` app has three screens: a full-featured composer, a
mentions-only field and a custom `$ticker` token. Each shows the live raw
text, JSON, Markdown and HTML under the field.
