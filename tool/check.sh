#!/usr/bin/env bash
# Runs every check a change must pass: formatting, analysis and all tests.
# Usage: tool/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== pub get"
(cd packages/rich_composer_core && flutter pub get >/dev/null)
(cd packages/rich_composer && flutter pub get >/dev/null)
(cd packages/rich_composer/example && flutter pub get >/dev/null)

echo "== format"
dart format --output=none --set-exit-if-changed \
  packages/rich_composer_core/lib packages/rich_composer_core/test \
  packages/rich_composer/lib packages/rich_composer/test \
  packages/rich_composer/example/lib packages/rich_composer/example/test

echo "== core: no Flutter import"
if grep -rn "package:flutter\|dart:ui" packages/rich_composer_core/lib; then
  echo "rich_composer_core must stay pure Dart" >&2
  exit 1
fi

echo "== package: no deprecated Material import"
if grep -rn "package:flutter/material.dart" \
  packages/rich_composer/lib packages/rich_composer/test \
  packages/rich_composer/example/lib; then
  echo "import package:material_ui/material_ui.dart instead" >&2
  exit 1
fi

echo "== rich_composer_core"
(cd packages/rich_composer_core && dart analyze --fatal-infos && dart test)

echo "== rich_composer"
(cd packages/rich_composer && flutter analyze && flutter test)

echo "== example"
(cd packages/rich_composer/example && flutter analyze && flutter test)

echo "All checks passed."
