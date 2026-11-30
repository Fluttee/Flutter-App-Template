#!/usr/bin/env bash
# Makes the launcher icons and native splash screens from assets/branding
# (README there). Run after changing the icon, SplashLogo or the splash
# colors.
set -euo pipefail
cd "$(dirname "$0")/.."

# The generators also rewrite these, with no change the app needs:
# flutter_native_splash reformats all of Info.plist to add UIStatusBarHidden
# false (the default), flutter_launcher_icons sets every ASSETCATALOG build
# setting to AppIcon, and drops manifest.json's last line break. They are
# put back, so settings that need those files are refused here.
if grep -qE '^\s*(fullscreen|background_color|theme_color|flavors?|ios: ")' \
  flutter_native_splash.yaml flutter_launcher_icons.yaml; then
  echo "fullscreen, web colors, flavors or an iOS icon name need Info.plist," >&2
  echo "project.pbxproj or manifest.json: change this script first." >&2
  exit 1
fi

keep=(ios/Runner/Info.plist ios/Runner.xcodeproj/project.pbxproj web/manifest.json)
saved=$(mktemp -d)
for file in "${keep[@]}"; do
  mkdir -p "$saved/$(dirname "$file")"
  cp "$file" "$saved/$file"
done
restore() {
  for file in "${keep[@]}"; do
    cp "$saved/$file" "$file"
  done
  rm -rf "$saved"
}
trap restore EXIT

flutter test tool/branding/render_splash_logo_test.dart
dart run flutter_launcher_icons
dart run flutter_native_splash:create
