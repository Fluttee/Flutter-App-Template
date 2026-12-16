#!/usr/bin/env bash
# Turns a fresh copy of the template into a new app: store ids, app name
# and Dart package name. Run once, on a clean tree, from any folder:
#
#   tool/new_app.sh <dart_name> <org> "<App Name>"
#   tool/new_app.sh habit_log com.example "Habit Log"
#
# Android gets <org>.<dart_name> (com.example.habit_log), iOS and macOS
# <org>.<dartName> (com.example.habitLog): Apple ids cannot hold "_".
# The app's link scheme is the name without "_" (habitlog://open/...).
# Platform files are changed by package_rename (pinned below); the Dart
# name, the l10n, iOS Vietnamese, web and landing titles and the Supabase
# project id by this script. See docs/NEW_APP.md for the steps after it.
set -euo pipefail

rename_version=1.10.1
old_dart=flutter_app_template
old_org=dev.chungxon
old_title='Flutter App Template'
old_scheme=flutterapptemplate

# Dart, Java and Kotlin words: none can be a package name or an id part.
reserved=" abstract as assert async await base break byte case catch char class
  const continue covariant default deferred do double dynamic else enum export
  extends extension external factory false final finally float for fun
  function get goto hide if implements import in inline int interface is late
  library long mixin native new null object of on operator package part
  private protected public required rethrow return sealed set short show
  static strictfp super switch sync synchronized this throw throws transient
  true try type typealias typedef typeof val var void volatile when while with
  yield "
reserved=$(echo $reserved)
reserved=" $reserved "
# Link schemes the system or another app already answers.
taken_schemes=" about blob content data facetime file ftp geo http https
  intent itms javascript mailto maps market sms tel "
taken_schemes=" $(echo $taken_schemes) "

die() { echo "$*" >&2; exit 1; }

[[ $# -eq 3 ]] || die 'Usage: tool/new_app.sh <dart_name> <org> "<App Name>"'
dart_name=$1
org=$2
title=$3

[[ $dart_name =~ ^[a-z][a-z0-9_]*$ && $dart_name != *_ && $dart_name != *__* ]] ||
  die "dart_name: lowercase letters, digits and single _ (like habit_log)"
[[ $org =~ ^[a-z][a-z0-9]*(\.[a-z][a-z0-9]*)+$ ]] ||
  die "org: lowercase parts with dots, no _ or - (like com.example)"
for part in ${org//./ } "$dart_name"; do
  [[ $reserved != *" $part "* ]] || die "\"$part\" is a reserved word in Dart, Java or Kotlin."
done
# URL schemes cannot hold "_" either.
scheme=${dart_name//_/}
[[ $taken_schemes != *" $scheme "* ]] ||
  die "\"$scheme\" is a link scheme the system uses: pick another dart_name."
[[ -n $title && $title != *[\"\\\&\<\>{}]* && $title != *[[:cntrl:]]* && $title != [@?]* ]] ||
  die 'App Name: not empty, without " \ & < > { } or a line break, not starting with @ or ?'

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
grep -qx "name: $old_dart" pubspec.yaml || die "Already renamed: pubspec.yaml has another name."
! grep -qE "^  $dart_name:" pubspec.yaml || die "\"$dart_name\" is the name of a package the app uses."
[[ -z "$(git status --porcelain)" ]] || die "Commit or stash your changes first."
trap '[[ $? -eq 0 ]] || echo "Stopped half way. Undo with: git restore . && git clean -fd" >&2' EXIT

# habit_log -> habitLog
camel=$(echo "$dart_name" | perl -pe 's/_([a-z0-9])/\u$1/g')
android_id="$org.$dart_name"
apple_id="$org.$camel"

config_dir=$(mktemp -d)
config="$config_dir/package_rename_config.yaml"
cat >"$config" <<YAML
package_rename_config:
  android:
    app_name: "$title"
    package_name: $android_id
    override_old_package: $old_org.$old_dart
    lang: kotlin
  ios:
    app_name: "$title"
    bundle_name: $dart_name
    package_name: $apple_id
  macos:
    app_name: $dart_name
    package_name: $apple_id
    copyright_notice: "Copyright © $(date +%Y). All rights reserved."
YAML

dart pub global activate package_rename "$rename_version" >/dev/null
# It logs a failed platform and still exits 0: the check at the end
# catches what it left.
dart pub global run package_rename --path "$config"
rm -rf "$config_dir"

# Runs perl -pi -e <expression> on the files under <paths> that hold <text>.
replace() {
  local text=$1 expression=$2
  shift 2
  local files
  files=$(git grep -l -F "$text" -- "$@" || true)
  [[ -z $files ]] || echo "$files" | tr '\n' '\0' | xargs -0 perl -pi -e "$expression"
}

# The Dart package, the title in the l10n files, Supabase, web
# (package_rename would rewrite all of index.html).
export NEW_DART="$dart_name" NEW_TITLE="$title"
replace "name: $old_dart" 's/^name: \Q'"$old_dart"'\E$/name: $ENV{NEW_DART}/' pubspec.yaml
replace "package:$old_dart/" 's{package:\Q'"$old_dart"'\E/}{package:$ENV{NEW_DART}/}g' \
  lib test integration_test test_driver tool
replace "$old_title" 's/\Q'"$old_title"'\E/$ENV{NEW_TITLE}/g' lib/l10n ios/Runner/vi.lproj
replace "\"$old_dart\"" 's/^project_id = "\Q'"$old_dart"'\E"/project_id = "$ENV{NEW_DART}"/' supabase/config.toml
replace "$old_dart" 's/\Q'"$old_dart"'\E/$ENV{NEW_TITLE}/g' web/index.html web/manifest.json
export NEW_SCHEME="$scheme"
replace "$old_scheme" 's/\Q'"$old_scheme"'\E/$ENV{NEW_SCHEME}/g' \
  lib/src/core/links ios/Runner/Info.plist android/app/src/main/AndroidManifest.xml
export NEW_ANDROID="$android_id" NEW_APPLE="$apple_id"
# Not landing/README.md: its fill-in list names the placeholders.
replace "App Name" 's/App Name/$ENV{NEW_TITLE}/g' landing ':!landing/README.md'
replace "com.example.app" 's/\Qcom.example.app\E\b/$ENV{NEW_ANDROID}/g' landing ':!landing/README.md'
replace "com.example.iosApp" 's/\Qcom.example.iosApp\E\b/$ENV{NEW_APPLE}/g' landing ':!landing/README.md'
# Cloudflare names: lowercase, digits and dashes.
export NEW_SITE="${dart_name//_/-}-site"
replace "app-name-site" 's/\Qapp-name-site\E/$ENV{NEW_SITE}/g' landing/wrangler.jsonc

flutter pub get >/dev/null
# The new name sorts the package: imports in another place.
dart fix --apply --code=directives_ordering >/dev/null

# Docs keep the template's name until you rewrite them.
left=$(git grep -n -I --untracked -e "$old_dart" -e "$old_org" -e "$old_title" -e "$old_scheme" \
  -e "$(echo "$old_dart" | perl -pe 's/_([a-z])/\u$1/g')" -- . \
  ':!README.md' ':!AGENTS.md' ':!docs' ':!tool/new_app.sh' ':!.claude' || true)
if [[ -n $left ]]; then
  echo "$left" >&2
  die "These still hold the template's ids. Fix them, then run dart analyze."
fi

echo
echo "Renamed: Android $android_id, iOS and macOS $apple_id, Dart $dart_name, links $scheme://open/."
echo "Review git diff, then follow docs/NEW_APP.md."
