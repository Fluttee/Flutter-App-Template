#!/usr/bin/env bash
# Store screenshots of the screens listed in
# integration_test/screenshots_test.dart, in every app language, from the
# sample data build (no .env, no ads, no prompts). Saved as
# screenshots/<platform>/<language>/<name>.png.
#
#   flutter devices                      # pick a device id
#   tool/screenshots.sh <device id>
#
# Run once per store size (for example a 6.9" iPhone and a 13" iPad).
set -euo pipefail

[[ $# -eq 1 ]] || { echo "Usage: tool/screenshots.sh <device id>" >&2; exit 1; }
device=$1
cd "$(dirname "$0")/.."

flutter drive -d "$device" --dart-define=SAMPLE_DATA=true \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/screenshots_test.dart

echo "Saved in screenshots/."
