---
name: integrate-app
description: Put rich_composer into an existing app's message field - dependency, Material interop, the wire format the app already stores, the features its renderer can draw, and checks on the app's own toolchain. Use when asked to migrate an app's text input to the composer, or to try an unreleased version of the package in an app.
---

# Integrate into an app

The app is someone else's repository with its own rules. Read its agent
instructions first and follow them for its branches and commits; ask the
maintainer when they and this recipe disagree. Changes the integration
needs in the package are made here, under this repository's rules.

## 1. Learn the app before changing it

Answer each of these from the app's code, and note the answers for the
report:

- [ ] **Toolchain.** Which Flutter does the app pin (puro, fvm, a
      `.tool-versions`)? Run every app command with that one. It may be the
      package's minimum version, which CI here does not run.
- [ ] **Material library.** Does the app import
      `package:flutter/material.dart` or `material_ui`? With the former,
      `RichComposer` bridges itself (`MaterialUiBridge`); the app passes
      `materialTheme` and a `material_ui` `InputDecoration`, so it needs
      `material_ui` as a direct dependency.
- [ ] **Wire format.** What string or JSON does the server store for a
      message, and how are mentions and other tokens encoded in it today?
- [ ] **Renderer.** What draws received messages? List which formatting it
      can show; a style it cannot draw must not be offered in the field.
- [ ] **Other readers.** Push notifications, previews, search, other
      clients: anything that shows the stored text without the renderer
      will show its syntax and escapes.
- [ ] **The current field.** Controller, triggers and popup, drafts, edit
      and reply, emoji panel, send keys, focus handling, attachments.

## 2. Add the dependency

To try an unreleased version, depend on the local checkout by path and
override the core too. The package's own `dependency_overrides` is ignored
inside an app, so without this the app resolves the published core:

```yaml
dependencies:
  rich_composer:
    path: <checkout>/packages/rich_composer
dependency_overrides:
  rich_composer_core:
    path: <checkout>/packages/rich_composer_core
```

Say in the report that both lines go when a version is published.

## 3. Choose the codec

The composer's value must be written in the form the app already stores,
so old messages, other clients and the server keep working.

- Already Markdown: `MarkdownCodec`, with `tokenLinks` for each token the
  app writes as a link of its own (`[@Ann](acme-user:42)`).
- Its own JSON: `EntitiesJsonCodec`, or a codec of the app's built on
  `RichCodec`.
- Plain text only: keep plain text for the server, and store the rich
  value elsewhere only if the maintainer wants that.

If the app's form cannot be expressed, add an option to a codec here
(`add-codec` recipe), never a type id inside it.

## 4. Configure and wire

- [ ] Features: only what the renderer can draw, plus the app's tokens.
      Put the codec, the feature list and the `material_ui` theme in one
      small file beside the page, not in a page that is already long.
- [ ] Token search and rows reuse the app's own data and row widgets.
- [ ] Labels in the app's language: `label` on each feature (and the
      `BasicStylesFeature` labels), the link row's labels, and
      `formatMenuLabel` and `formatMenuBackLabel` on `RichComposer`.
- [ ] Look: the app's colours and font through `materialTheme`, with
      `RichComposerTheme` colours, `typeStyles` and `typeDecorations`. Links
      in the field drawn as the app's message list draws them.
- [ ] Send: encode `controller.richValue`; collect token ids from the
      entities. Keep the app's own send checks and keys; set
      `submitBehavior` so the composer and the app do not both handle
      Enter.
- [ ] Edit and drafts: `codec.decode` the stored text into `richValue`.
      Save drafts only for `ChangeCause.input` and `command`, so opening a
      message for editing does not overwrite the draft.
- [ ] Previews that showed the stored text: show `codec.decode(...).text`.
- [ ] A `TextField` parameter the app used that `RichComposer` lacks is
      added to `RichComposer` here, passed straight through.

## 5. Test

In the app, beside its other tests:

- [ ] A message in the old stored form decodes to the right entities.
- [ ] A message with tokens only is written exactly as before.
- [ ] What the composer writes reads back through the app's existing
      parser (the one the renderer and the server use).
- [ ] A widget test of the composer inside the app's own `MaterialApp`
      and locale: type the trigger, pick, and check the encoded string.

Then run the app's analysis and its full suite with its own toolchain, and
compile at least one release target (`build web` is the quickest).

Here: run `verify` for anything changed in the package.

## 6. Report

- What changed in the app and what changed in the package, separately.
- What was verified and how, on which Flutter version.
- What was not seen on screen. A chat screen usually needs a login, which
  is the maintainer's to do; list the flows to try.
- Decisions to confirm: features left out, padding or popup changes, and
  every other reader of the stored text that will now see new syntax.
