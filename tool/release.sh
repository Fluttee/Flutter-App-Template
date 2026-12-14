#!/usr/bin/env bash
# A store build from a clean commit, after the analyzer and the tests.
# Nothing leaves the Mac without --upload.
#
#   tool/release.sh android           # app bundle for Play Console
#   tool/release.sh ios               # ipa, with its signing shown
#   tool/release.sh ios --upload      # the same, then sent to TestFlight
#
# Raise the build number after + in pubspec.yaml first: a store never takes
# the same one twice. README, Release, has the one-time setup.
set -euo pipefail

die() { echo "$*" >&2; exit 1; }

# Play needs the 64-bit native libraries aligned to 16 KB pages (Android
# 15+ devices): every LOAD segment at 2**14 or more. 32-bit ones may stay.
check_16kb_pages() {
  local sdk objdump libs so bad=""
  sdk=${ANDROID_HOME:-$(sed -n "s/^sdk\.dir=//p" android/local.properties 2>/dev/null || true)}
  objdump=$(ls "$sdk"/ndk/*/toolchains/llvm/prebuilt/*/bin/llvm-objdump 2>/dev/null | sort -V | tail -1 || true)
  if [[ -z $objdump ]]; then
    echo "warning: no NDK in $sdk, the 16 KB page check is skipped." >&2
    return
  fi
  libs=$(mktemp -d)
  unzip -q "$1" 'base/lib/arm64-v8a/*' 'base/lib/x86_64/*' -d "$libs" 2>/dev/null || true
  for so in "$libs"/base/lib/*/*.so; do
    [[ -e $so ]] || continue
    if "$objdump" -p "$so" |
      awk '/LOAD/ { split($NF, a, /\*\*/); if (a[2] < 14) low = 1 } END { exit !low }'; then
      bad+=" ${so#"$libs"/base/}"
    fi
  done
  rm -rf "$libs"
  [[ -z $bad ]] ||
    die "Not aligned to 16 KB pages:$bad. Update the plugin that ships it (android-16kb-page-size skill)."
  echo "Native libraries aligned to 16 KB pages."
}

platform=${1:-}
upload=${2:-}
[[ ($platform == android || $platform == ios) && (-z $upload || $upload == --upload) ]] ||
  die "Usage: tool/release.sh android|ios [--upload]"
[[ $platform == ios || -z $upload ]] ||
  die "Android: upload the bundle in Play Console (no API key here)."

cd "$(dirname "$0")/.."
[[ -z "$(git status --porcelain)" ]] || die "Commit first: a release is built from a commit."
[[ $platform == ios || -f android/key.properties ]] ||
  die "No android/key.properties: see README, Release."

version=$(sed -n 's/^version: *//p' pubspec.yaml)
echo "Building $version from $(git rev-parse --short HEAD)."

# The analyzer reads packages as the last pub get left them.
flutter pub get
dart analyze --fatal-infos
flutter test

if [[ $platform == android ]]; then
  flutter build appbundle --release
  aab=build/app/outputs/bundle/release/app-release.aab
  # Play refuses a bundle signed with the debug key.
  ! keytool -printcert -jarfile "$aab" 2>/dev/null | grep -q "CN=Android Debug" ||
    die "$aab is signed with the debug key: check android/key.properties."
  check_16kb_pages "$aab"
  echo
  echo "Upload $aab in Play Console."
else
  flutter build ipa --release
  # The team and one App Store profile per target: check before it leaves.
  plutil -p build/ios/ipa/DistributionSummary.plist
  if [[ $upload == --upload ]]; then
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    cp build/ios/ipa/ExportOptions.plist "$work/upload.plist"
    plutil -replace destination -string upload "$work/upload.plist"
    # Keep the version and build from pubspec.yaml.
    plutil -replace manageAppVersionAndBuildNumber -bool false "$work/upload.plist"
    xcodebuild -exportArchive \
      -archivePath build/ios/archive/Runner.xcarchive \
      -exportOptionsPlist "$work/upload.plist" \
      -exportPath "$work/out" \
      -allowProvisioningUpdates
    echo
    echo "Sent. It shows in TestFlight once App Store Connect has processed it."
  else
    echo
    echo "The ipa is in build/ios/ipa. Send it with: tool/release.sh ios --upload"
  fi
fi
echo "Tag it once it is out: git tag v$version"
