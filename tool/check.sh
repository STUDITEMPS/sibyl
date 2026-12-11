#!/usr/bin/env bash
# Hermetic gate: no network beyond pub get.
set -euo pipefail
cd "$(dirname "$0")/.."
fvm flutter pub get
fvm dart format --output=none --set-exit-if-changed packages
fvm flutter analyze --fatal-infos
(cd packages/sibyl && fvm dart test)
(cd packages/sibyl_flutter && fvm flutter test)
(cd packages/sibyl_gaps && fvm dart test)
(cd packages/sibyl_lints && fvm dart test)
./tool/check_skills.sh
