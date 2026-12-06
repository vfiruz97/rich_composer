---
name: verify
description: Run every check a change to rich_composer must pass (format, analysis, all three test suites, purity rules) and report the result honestly. Use before committing, before opening a pull request, and whenever asked whether the project is green.
---

# Verify

## Steps

1. From the repository root run:

   ```sh
   tool/check.sh
   ```

   It runs `flutter pub get`, the format check, the two purity checks (no
   Flutter import in the core, no deprecated Material import), then analysis
   and tests for the core, the package and the example.

2. It passes only if the last line is `All checks passed.` Any other ending
   is a failure, even when most suites were green.

3. On a failure, fix the cause. Do not:
   - delete or skip a test, or loosen its expectation, to get green;
   - add `// ignore:` to silence the analyzer;
   - edit `tool/check.sh` to drop a step.

   If a test's expectation is truly wrong, say so, show why, and change it
   in its own commit.

4. A failing property test prints `seed N` and the value. Reproduce with
   that seed, reduce it to the smallest value and edit you can, add that as
   a row in the matching table test, then fix the code.

5. Format failures: run `dart format` on the listed files and re-run.

## Reporting

State the counts from the output (tests per suite) and what was *not*
covered. The suites use a fake clipboard and a simulated keyboard; they do
not prove behaviour with a real IME, the system clipboard, or how anything
looks. If the change draws something, run the `visual-check` skill as well
and say which platform you looked at.

## One suite or one file

```sh
(cd packages/rich_composer_core && dart test test/reconcile_table_test.dart)
(cd packages/rich_composer && flutter test test/tokens_test.dart)
(cd packages/rich_composer && flutter test --plain-name 'Backspace')
```
