# Contributing

Thank you for helping. Read `AGENTS.md` first: it holds the rules every
change must follow, whether a person or an AI agent writes it.

## Setup

You need the latest stable Flutter (3.47 or newer).

```sh
git clone https://github.com/vfiruz97/rich_composer.git
cd rich_composer
git checkout develop
flutter pub get        # once, at the root: this is a pub workspace
tool/check.sh          # everything should pass before you start
```

Run the example:

```sh
cd packages/rich_composer/example
flutter run
```

## Branches

| Branch | Purpose |
| --- | --- |
| `main` | What is published, or about to be. Only receives merges from `develop`. |
| `develop` | Integration branch. All work lands here first. |
| `feature/<name>`, `fix/<name>`, `docs/<name>` | One change each, cut from `develop`. |

The flow is: branch from `develop`, open a pull request into `develop`, and
when a release is ready the maintainer merges `develop` into `main`, tags it
and publishes. Nobody commits to `main` directly.

## Commits

- One logical change per commit. The subject is an imperative sentence of
  about 70 characters or fewer: `Add a Delta codec`, `Fix caret snapping
  after a token at the end of a line`.
- The body says what changed and why, when the subject is not enough.
- No brand names of chat apps, in line with rule 1 of `AGENTS.md`.
- AI-assisted commits keep the `Co-Authored-By` trailer the tool adds.

## Pull requests

A pull request is ready when:

- [ ] `tool/check.sh` ends with `All checks passed.` CI runs the same script
      on every pull request and must be green.
- [ ] New behaviour has tests, at the level `AGENTS.md` asks for.
- [ ] New public API has doc comments with a short sample.
- [ ] `CHANGELOG.md` of each touched package has an entry under
      `## Unreleased`.
- [ ] The README is updated if a user would need to know.
- [ ] `docs/decisions.md` has an entry if you chose between behaviours, or
      changed one that is listed there.
- [ ] The description says what was verified and how, and what was not.
      For anything drawn, say which platforms you looked at.

Keep pull requests small. A feature and an unrelated refactor are two pull
requests.

## Contributing with an AI agent

AI agents are welcome here, and the repository is set up for them.

- `AGENTS.md` is the single rulebook. Tools that read `AGENTS.md` pick it up
  on their own; Claude Code gets it through `CLAUDE.md`. If your tool reads
  neither, tell it to read `AGENTS.md` before anything else.
- The recipes in `.claude/skills/` are plain Markdown. Claude Code runs them
  by name (`verify`, `add-feature`, `add-codec`, `visual-check`,
  `release`); any other agent can be pointed at the file. The table in
  `AGENTS.md` says which one fits which job.
- You are responsible for what your agent produces. Read the diff before
  you open the pull request, and run `tool/check.sh` yourself.
- Say in the pull request that an agent was used, and keep the
  `Co-Authored-By` trailer it adds to commits.
- The pull request must say what was actually verified. An agent's "tests
  pass" covers a fake clipboard and a simulated keyboard, not a real device;
  if nobody looked at the screen, write that.
- Agents do not commit to `main`, merge into it, tag, or publish. Those are
  the maintainer's steps.

A good first prompt for an agent:

> Read AGENTS.md. Then follow .claude/skills/add-feature/SKILL.md to add
> <what you want>. Work on a branch from develop, run tool/check.sh, and
> report what you verified and what you did not.

## Compatibility

The packages follow semantic versioning. While the version is `0.x`, a
breaking change bumps the minor version (`0.1.0` to `0.2.0`) and everything
else bumps the patch.

Breaking means any of:

- removing or renaming public API, or changing a signature;
- changing a default that alters what an existing app does;
- changing the JSON shape written by `EntitiesJsonCodec` (it carries a
  version field `v`; a new shape needs a new version and a reader for the
  old one);
- changing what `HtmlCodec` or `MarkdownCodec` write for an existing type;
- changing an `EntityType` rule in `StandardTypes`.

Mark it in the changelog with **Breaking:** and say how to migrate.

## Releasing

Only the maintainer publishes. The steps are in the `release` skill
(`.claude/skills/release/SKILL.md`); in short:

1. On `develop`: move `## Unreleased` to the new version in both
   changelogs, bump both `pubspec.yaml` versions, and update the
   `rich_composer_core` constraint in `rich_composer`.
2. `tool/check.sh`, then `pub publish --dry-run` in both packages.
3. Merge `develop` into `main` and tag `vX.Y.Z`.
4. Publish `rich_composer_core` first, then `rich_composer`, which depends
   on it.

## Reporting a bug

Include the Flutter version, the platform, the keyboard or IME in use, the
feature list of the controller, and the smallest sequence of edits that
shows the problem. If you can, give it as a `RichValue` and a `TextEdit`:
most bugs reduce to one call of `reconcile`.
