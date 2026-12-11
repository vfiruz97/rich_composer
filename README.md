# rich_composer

A rich text input for composing messages in Flutter. It is a stock
`TextField` driven by a controller that keeps formatting as typed ranges
over plain text, so the IME, autocorrect, selection handles and
accessibility keep working.

```dart
RichComposer(controller: controller, onSubmit: send)
```

![The formatting toolbar over selected text, with a mention, a code block and a link](packages/rich_composer/screenshots/toolbar.png)

## What it does

- Styles on any part of the text: bold, italic, underline, strikethrough,
  monospace, spoiler and link.
- Atomic tokens: mentions, commands, hashtags and your own, deleted as one
  unit.
- Suggestions on a trigger character, with your search and your item
  builder.
- A selection toolbar with inline link editing, keyboard shortcuts and
  Markdown as you type.
- Optional quote and code blocks.
- Undo, redo, copy and paste that keep formatting.
- JSON, Markdown and HTML output.
- A read-only widget that draws a sent message like the composer did.
- Every piece of UI is replaceable and follows the app's theme.

## Packages

| Package | What it is |
| --- | --- |
| [`rich_composer`](packages/rich_composer) | The Flutter package: controller, features and widgets. Start here. |
| [`rich_composer_core`](packages/rich_composer_core) | The pure-Dart model, reconciliation and codecs. Use it alone on a server. |
| [`example`](packages/rich_composer/example) | Three demo screens: full-featured, mentions only and a custom token. |

## Getting started

```sh
flutter pub add rich_composer
```

The [package README](packages/rich_composer/README.md) has the quick start,
the feature list and a guide to writing your own feature. Flutter 3.47 or
newer is required.

## Run the example

```sh
git clone https://github.com/vfiruz97/rich_composer.git
cd rich_composer/packages/rich_composer/example
flutter run
```

## Contributing

Work happens on `develop`. Read [CONTRIBUTING.md](CONTRIBUTING.md) for the
workflow and [AGENTS.md](AGENTS.md) for the rules every change follows,
whether a person or an AI agent writes it. The design is explained in
[docs/architecture.md](docs/architecture.md) and the choices behind it in
[docs/decisions.md](docs/decisions.md).

## License

[MIT](LICENSE)
