---
name: release
description: Prepare a release of rich_composer and rich_composer_core - version bump, changelogs, checks, dry run, and the merge from develop to main. Use when asked to cut, prepare or ship a version. Publishing itself is done by the maintainer.
---

# Release

Work lands on `develop`. A release is `develop` merged into `main`, tagged,
then published by the maintainer. **An agent never runs `pub publish`
without `--dry-run`, never merges into `main`, and never pushes a tag,
unless the maintainer asks for that step in so many words.**

## 1. Choose the version

Read the `## Unreleased` sections of both changelogs.

- Any entry marked **Breaking:** bumps the minor version while at `0.x`
  (`0.1.2` to `0.2.0`). Breaking includes a changed rule on a
  `StandardTypes` entry and a change to what a codec writes, not only a
  changed signature: a peer on the old version reads the data differently.
  If an entry describes such a change without the label, add the label
  before choosing.
- Otherwise bump the patch.

The two packages share a version number and are released together, even if
only one changed.

## 2. Prepare, on `develop`

- [ ] In both `CHANGELOG.md` files, rename `## Unreleased` to `## X.Y.Z`. A
      package with no changes gets "No changes; released with
      rich_composer X.Y.Z." or the reverse.
- [ ] Set `version: X.Y.Z` in `packages/rich_composer_core/pubspec.yaml`
      and `packages/rich_composer/pubspec.yaml`.
- [ ] In `packages/rich_composer/pubspec.yaml`, set the constraint
      `rich_composer_core: ^X.Y.Z` (for `0.x`, the caret pins the minor).
- [ ] Both pubspecs have a `repository:` field pointing at the GitHub
      repository.
- [ ] README samples still match the API; `readme_test.dart` covers the
      main ones.
- [ ] `docs/decisions.md` reflects anything that changed.

## 3. Check

```sh
tool/check.sh
(cd packages/rich_composer_core && dart pub publish --dry-run)
(cd packages/rich_composer && flutter pub publish --dry-run)
```

The dry runs must report no warnings. (Flutter prints "Failed to update
packages." after a dry run that has warnings; read the lines above it.) The
dry run for `rich_composer` resolves the core from its `dependency_overrides`, so it does
not prove the core is on pub.dev.

Run the `visual-check` skill on at least one platform.

## 4. Commit and hand over

Commit as `Release X.Y.Z` on `develop` and stop. Tell the maintainer:

- the version and why (which changelog entries);
- the check and dry-run results;
- what was looked at on screen and what was not;
- the remaining steps below.

## 5. Maintainer steps

```sh
git checkout main && git merge --no-ff develop
git tag vX.Y.Z && git push origin main --tags
(cd packages/rich_composer_core && dart pub publish)   # first
(cd packages/rich_composer && flutter pub publish)     # second: depends on the core
git checkout develop && git merge main && git push origin develop
```

Publishing cannot be undone: a version can be retracted but never replaced.
Publish the core first and confirm it is live before publishing the
package.

## 6. Reopen development

Add an empty `## Unreleased` section at the top of both changelogs.
