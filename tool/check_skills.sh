#!/usr/bin/env bash
# Validates every skills/*/SKILL.md. Passes when there are no skills.
set -euo pipefail
cd "$(dirname "$0")/.."
status=0
shopt -s nullglob
for file in skills/*/SKILL.md; do
  dir=$(basename "$(dirname "$file")")
  name=$(sed -n 's/^name:[[:space:]]*//p' "$file" | head -1 | tr -d "\"'")
  if [ "$name" != "$dir" ]; then
    echo "$file: name '$name' does not equal directory '$dir'"; status=1
  fi
  if ! printf '%s' "$name" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' || [ ${#name} -gt 64 ]; then
    echo "$file: name '$name' is not a valid skill name"; status=1
  fi
  if ! grep -Eq '^description:[[:space:]]*[^[:space:]]' "$file"; then
    echo "$file: description is missing"; status=1
  fi
  lines=$(wc -l < "$file")
  if [ "$lines" -ge 500 ]; then
    echo "$file: $lines lines, must be under 500"; status=1
  fi
  if grep -nE 'pnpm|vitest|fast-check|node_modules' "$file"; then
    echo "$file: mentions npm/Vitest/fast-check tooling"; status=1
  fi
done
exit $status
