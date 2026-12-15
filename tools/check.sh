#!/usr/bin/env bash
# Format check, analyze and test the shared packages; an npm package
# (forge_functions) is linted, built and tested, and a Python package
# (forge_sound_training) format-checked, linted and tested with $PYTHON
# (default python3), which must have the package installed with its `dev`
# extra; on a Mac its export tests run too, which need the `export` extra.
# The Kotlin cores (forge_night_capture, forge_alarm) need a JDK 17 or later.
# Usage: tools/check.sh [package ...]   (default: every Dart package; CI
# passes the packages tools/affected.py names)
set -euo pipefail
cd "$(dirname "$0")/../packages"

if [ $# -eq 0 ]; then
  for d in */; do
    if [ -f "$d/pubspec.yaml" ]; then set -- "$@" "$d"; fi
  done
fi
for p in "$@"; do
  p="${p%/}"
  echo "== $p"
  (
    cd "$p"
    if [ -f package.json ]; then
      npm ci
      npm test
      exit
    fi
    if [ -f pyproject.toml ]; then
      py="${PYTHON:-python3}"
      "$py" -m ruff format --check .
      "$py" -m ruff check .
      if [ "$(uname)" = Darwin ]; then export FORGE_SOUND_TRAINING_EXPORT=1; fi
      "$py" -m unittest discover -s tests -t .
      exit
    fi
    if grep -q 'sdk: flutter' pubspec.yaml; then tool=flutter; else tool=dart; fi
    $tool pub get >/dev/null
    dart format --output=none --set-exit-if-changed lib $([ -d test ] && echo test)
    $tool analyze
    if [ -d test ] && [ -n "$(ls test)" ]; then $tool test; fi
    # The Swift core's tests, the epoch fixture among them; macOS only.
    if [ "$p" = forge_night_capture ] && [ "$(uname)" = Darwin ]; then
      FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path ios/forge_night_capture
    fi
    # The Kotlin core's tests, the epoch fixture among them, on the JVM.
    if [ "$p" = forge_night_capture ]; then
      android/core_test/gradlew -p android/core_test test -q --console=plain
    fi
    # Local-day logic: run again in a zone with daylight saving time, as
    # CI runs in UTC.
    if [ "$p" = forge_health ]; then TZ=Europe/Berlin $tool test; fi
    # The authoring tools (Python) check the fixtures, and solve them as the
    # Dart solver's golden answers say.
    if [ "$p" = forge_motion ]; then
      python3 tool/validate.py --kits test/fixtures/kits.json test/fixtures/recipes/*.json
      python3 -m unittest discover -s tool
      python3 tool/golden.py --check test/fixtures/rig.json test/fixtures/kits.json \
        test/fixtures/golden.json test/fixtures/recipes/*.json
    fi
    # The alarm's Swift core; macOS only.
    if [ "$p" = forge_alarm ] && [ "$(uname)" = Darwin ]; then
      FORGE_ALARM_CORE=1 swift test --package-path ios/forge_alarm
    fi
    # The alarm's Kotlin core, on the JVM.
    if [ "$p" = forge_alarm ]; then
      android/core_test/gradlew -p android/core_test test -q --console=plain
    fi
  )
done
