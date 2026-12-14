#!/usr/bin/env bash
# Runs the tests with coverage and makes an HTML report in coverage/html.
# Needs lcov (brew install lcov, or apt install lcov).
#
#   tool/coverage.sh               # every test
#   tool/coverage.sh test/domain   # one folder or file
set -euo pipefail

cd "$(dirname "$0")/.."
command -v genhtml >/dev/null || { echo "Needs lcov: brew install lcov" >&2; exit 1; }

rm -rf coverage
flutter test --coverage "$@"
# Generated code is not ours to test.
lcov --remove coverage/lcov.info '*/l10n/generated/*' '*.g.dart' '*.freezed.dart' \
  -o coverage/lcov_cleaned.info --ignore-errors unused
genhtml coverage/lcov_cleaned.info -o coverage/html --quiet
echo "Report: coverage/html/index.html"
if [[ $(uname) == Darwin ]]; then open coverage/html/index.html; fi
