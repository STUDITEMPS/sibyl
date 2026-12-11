#!/usr/bin/env bash
# Proves the sibyl_lints plugin loads through the root analysis_options.yaml.
set -euo pipefail
cd "$(dirname "$0")/.."
seeded=packages/sibyl/test/_lint_smoke.dart
trap 'rm -f "$seeded"' EXIT
cp packages/sibyl_lints/test/smoke/seeded.dart.tmpl "$seeded"
dart=(dart)
command -v fvm >/dev/null && dart=(fvm dart)
output=$("${dart[@]}" analyze "$seeded" 2>&1 || true)
# The diagnostic line itself, not any mention (a plugin-load error names the
# rule too): `info - _lint_smoke.dart:15:25 - ... is not. ... - pure_model`.
if grep -Eq "_lint_smoke\.dart:[0-9]+:[0-9]+ - .*'DateTime\.now' is not\..* - pure_model$" <<<"$output"; then
  echo "lint_smoke: pure_model reported"
else
  echo "$output"
  echo "lint_smoke: pure_model NOT reported; the plugin did not load" >&2
  exit 1
fi
