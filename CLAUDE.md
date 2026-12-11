@AGENTS.md

## Claude Code

- Recipes for recurring jobs are skills under `.claude/skills/`:
  `verify`, `add-feature`, `add-codec`, `visual-check`, `release` and
  `integrate-app`. Use the matching one instead of improvising.
- Work on `develop` or a branch cut from it. Never commit to `main`.
- Commit only when asked. Push only when asked. Never run
  `pub publish` without `--dry-run`.
- The requirements document the package was first built from is not in the
  repository. `docs/architecture.md` and `docs/decisions.md` are the source
  of truth now; when they do not answer a question about intended
  behaviour, ask the maintainer.
