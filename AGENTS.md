# Working on rich_composer

This file is the rulebook for anyone changing this repository: AI agents and
human contributors alike. Read it before the first edit. `CLAUDE.md` imports
it, so Claude Code loads it automatically.

More detail lives in:

- `docs/architecture.md`: how the code is organised and how a change flows
  through it.
- `docs/decisions.md`: behaviours that were decided on purpose, and features
  that were deferred. Check it before "fixing" something that looks odd.
- `CONTRIBUTING.md`: branches, commits, pull requests and releases.
- `.claude/skills/`: step-by-step recipes for the recurring jobs.

## What this is

A Flutter package for composing rich messages: a stock `TextField` driven by
a controller that keeps formatting as typed ranges over plain text.

| Path | What | Depends on |
| --- | --- | --- |
| `packages/rich_composer_core` | Value model, reconciliation, codecs, typing rules, detectors | `characters` only. Pure Dart. |
| `packages/rich_composer` | Controller, features, widgets, painters | Flutter, `material_ui`, the core |
| `packages/rich_composer/example` | Three demo screens | the package |

Each package resolves on its own. `tool/check.sh` runs `flutter pub get` in
all three. A `dependency_overrides` entry in the pubspec of the package and of the
example points `rich_composer_core` at the copy in this repository.

## Hard rules

These are not negotiable. A change that breaks one is not mergeable.

1. **No product or brand names of chat or messaging apps anywhere**: not in
   code, comments, identifiers, docs, tests, commit messages or the example.
   The package has its own neutral design. Describe behaviour, not where the
   idea came from.
2. **The core is pure Dart.** Nothing under `packages/rich_composer_core`
   may import Flutter or `dart:ui`. A server must be able to use it.
3. **The core knows no types.** `reconcile`, `normalize` and the operations
   read only the rules on `EntityType`. They never mention `bold`,
   `mention` or any other id. `StandardTypes` is a convenience on the side.
4. **Every capability is a feature.** Bold, links, mentions and the rest are
   `ComposerFeature`s that register on the controller. The controller and
   the widgets never special-case a type id. If you are about to write
   `if (typeId == TypeIds.something)` in the controller, add a rule to
   `EntityType` or a hook to `FeatureRegistry` instead.
5. **The field stays a stock `TextField`.** The span tree contains exactly
   the characters of the text, in order. No `WidgetSpan`, no placeholder
   characters, no custom render object for the text. This is what keeps the
   IME, autocorrect, selection handles and accessibility working.
6. **All UI is replaceable.** Anything the package draws (toolbar, popup,
   context menu) has a builder that swaps it out. Defaults follow the app's
   `ThemeData` through `RichComposerTheme`; never hard-code a colour.
7. **Import Material from `package:material_ui/material_ui.dart`**, never
   from `package:flutter/material.dart`, which is deprecated on the Flutter
   version this package targets. The two define different `ThemeData` and
   `TextField` classes and do not mix.
8. **No new dependencies** without a written reason in the pull request.
   Today the package depends on `characters` and `material_ui` only. Needs
   such as a rich system clipboard are met with hooks (`pasteHandler`,
   `copyHandler`) so the app chooses the plugin.
9. **Public API is documented.** `public_member_api_docs` is on and the
   analyzer must be clean. Every public class gets a short code sample.
10. **Never publish.** Publishing to pub.dev is done by the maintainer.
    Agents may run `pub publish --dry-run` and nothing more.

## The invariants

Every `RichValue` the controller holds satisfies these. `checkInvariants`
verifies them; `normalize` restores them. A change to the engine must keep
all five true for every input, including malformed UTF-16.

1. Entities are inside the text and have a positive length.
2. Entities are sorted: by start, then longer first, then by type id.
3. No boundary splits a grapheme cluster. (CR LF counts as two units, so a
   block can end before the LF.)
4. A token's text equals its `data['display']`. A token whose text changed
   is dropped, never left half-valid.
5. A block starts at a line start and ends at a line end. Lines are split by
   `\n` only.

Types that exclude each other never overlap. When they would, the priority
is block over token over style, and within one kind the newer entity wins.

## Checks

Run this before every commit. It formats, analyses and tests everything:

```sh
tool/check.sh
```

It must end with `All checks passed.` Do not commit otherwise, and do not
weaken a check to get there.

To run one package:

```sh
(cd packages/rich_composer_core && dart analyze && dart test)
(cd packages/rich_composer && flutter analyze && flutter test)
(cd packages/rich_composer && flutter test test/tokens_test.dart)
```

## How to work here

**Tests come with the change.** The engine was built test-first and the
suite is the specification.

- A change in `reconcile.dart`, `normalize.dart` or `operations.dart` needs a
  row in the table tests *and* must pass `property_test.dart`. When a
  property test fails it prints the seed; reproduce it, add the shrunk case
  to a table test, then fix.
- A codec needs golden strings, a round-trip test and a randomised test. See
  the `add-codec` skill.
- A feature needs controller-level tests (no widget) for its logic and a
  widget test for anything it draws or any key it binds. See the
  `add-feature` skill.
- Tests assert what is *painted or stored*, not only what was requested. A
  stored range that nothing draws once passed its tests here; the test now
  reads the painted span.

**Report honestly.** Say what was verified and how. "Tests pass" is not
"checked on screen". If something was only tested against a fake (the
system clipboard, the IME), say so. If a step was skipped, say that.

**Scripted edits must be verified.** If you change files with a script or a
search-and-replace, assert that every replacement matched, then re-read or
grep the result. Formatting reflows code, so a pattern copied from before a
`dart format` run may no longer match. Silent misses have happened here.

**Stay in scope.** Do not reformat untouched files, rename public API, or
refactor on the side. Public API changes are breaking changes; see
`CONTRIBUTING.md`.

**Ask when the rules and the request disagree.** Do not pick one silently.

## Skills

A skill is a step-by-step recipe for a recurring job. Each is a plain
Markdown file, so any agent or person can follow it. Claude Code loads them
by name; with any other tool, open the file and follow it from the top.

| When you are about to | Read and follow |
| --- | --- |
| Commit, open a pull request, or say whether the project is green | `.claude/skills/verify/SKILL.md` |
| Add a style, token, block, typing rule, detector or toolbar action | `.claude/skills/add-feature/SKILL.md` |
| Add a wire format, or change what a codec reads or writes | `.claude/skills/add-codec/SKILL.md` |
| Change anything that is drawn, or confirm behaviour in the running app | `.claude/skills/visual-check/SKILL.md` |
| Prepare a version for the maintainer to publish | `.claude/skills/release/SKILL.md` |
| Put the composer into an existing app's message field | `.claude/skills/integrate-app/SKILL.md` |

If no skill fits, follow the rules in this file and say in your report that
you worked without a recipe. When a job comes up a second time, add a skill
for it: a folder under `.claude/skills/` with a `SKILL.md` that starts with
`name` and `description` front matter, written as steps and checklists.

## What an agent may and may not do

An agent may, without asking: read anything, edit files on `develop` or a
branch cut from it, run `tool/check.sh` and the test suites, build and run
the example, and run `pub publish --dry-run`.

An agent asks first before: committing, pushing, opening a pull request,
adding a dependency, changing public API, changing a behaviour listed in
`docs/decisions.md`, or deleting or loosening a test.

An agent never: commits to `main`, merges into `main`, pushes a tag,
publishes to pub.dev, or bypasses a check.

## A change from start to finish

1. Read this file, then the part of `docs/architecture.md` for the code you
   will touch, then search `docs/decisions.md` for the behaviour.
2. Pick the skill from the table above.
3. Start from `develop`: `git checkout develop && git pull`, then cut
   `feature/<name>`, `fix/<name>` or `docs/<name>`.
4. Write the failing test first, then the change.
5. Update the doc comments, the README, `CHANGELOG.md` under
   `## Unreleased`, and `docs/decisions.md` if you chose a behaviour.
6. Run `tool/check.sh`; for anything drawn, run the visual check.
7. Report: what changed, what was verified and how, what was not verified,
   and anything you decided that the maintainer should confirm.

## Where things go

| You want to | Put it in |
| --- | --- |
| Change how ranges move through an edit | `rich_composer_core/lib/src/reconcile.dart` |
| Add an editing rule every type can use | a field on `EntityType` in `entity.dart` |
| Add a wire format | a `RichCodec<T>` in the core |
| Add a style, token or block | a `ComposerFeature` under `rich_composer/lib/src/features/` |
| Add a Markdown-style typing rule | an `InputRule` registered by a feature |
| Draw a background behind an entity | `SpanStyler.decoration` returning an `EntityDecoration` |
| Change how sent messages are drawn | `widgets/rich_message.dart`; the shapes are shared in `widgets/decoration_painting.dart` |
| Add a key that acts at the edge of the text | `widgets/exit_keys.dart`, backed by a method on the controller that reads only `EntityType` rules |
| Add a toolbar button | `registry.toolbarItem` in a feature |
| Add something every feature may register | `FeatureRegistry` in `feature.dart` and `ComposerRegistry` in `registry.dart` |
| Add a colour or metric | `RichComposerTheme`, with a default derived from `ColorScheme` |

New public files are exported from the package's barrel file
(`lib/rich_composer.dart` or `lib/rich_composer_core.dart`).

## Style

- Match the surrounding code. `dart format` decides layout.
- Doc comments say what a thing does for its caller, in plain words. No
  history ("previously", "now") and no references to tasks or reviews.
- Comments explain why, not what. Most code needs none.
- App-defined type ids are namespaced (`acme.ticker`). Built-in ids live in
  `TypeIds`; typing-rule ids in `InputRuleIds`.
- User-visible strings (button labels, hints) are constructor parameters
  with English defaults, so apps can localise them.
- Offsets are UTF-16 code units everywhere, the same as a Dart `String`
  index.

## Known gaps

Work here is welcome; check `docs/decisions.md` for the reasoning first.

- Only the web build in a dark theme has been checked by eye. Android, iOS,
  macOS, Windows, Linux, a real IME and the real system clipboard have not.
- The example has no Windows or Linux runner folders yet.
- CI runs `tool/check.sh` on Linux with the stable channel only. The minimum
  Flutter version in the pubspec is not exercised.
- No syntax highlighting or language label for code blocks.
- No HTML on the system clipboard without an app-supplied `copyHandler`.
