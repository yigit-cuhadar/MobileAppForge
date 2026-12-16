#!/usr/bin/env bash
# Builds an app's release bundle signed with its upload key and sends it to
# a Google Play track.
#
#   tools/android_upload.sh <app dir> <track|none> [flutter build args...]
#   e.g. tools/android_upload.sh apps/<name> internal \
#          --dart-define=REVENUECAT_ANDROID_KEY="$(tools/secret.sh get <app's Keychain name>)"
#
# An app on forge_purchases needs a non-empty REVENUECAT_ANDROID_KEY:
# without it the release build has no store and nobody can subscribe, so
# the script refuses before building. The app's SPEC.md names its Keychain
# entry.
# <track> is internal, alpha (closed testing), beta or production; none only
# builds, for the first bundle, which the owner uploads in Play Console
# because the API cannot reach an app that has none yet. Run it on main: the
# version code is main's commit count, as for iOS. Needs the keychain
# secrets ANDROID_UPLOAD_KEYSTORE_<app> (base64 of the PKCS12 keystore, alias
# upload), ANDROID_UPLOAD_KEYSTORE_PASSWORD_<app>, where <app> is the name in
# the app's pubspec.yaml, and PLAY_SERVICE_ACCOUNT_JSON (base64 of a key of
# a service account invited to the Play developer account) unless <track> is
# none.
set -euo pipefail

app="$(cd "${1:?app dir}" && pwd)"
track="${2:?track or none}"
shift 2
tools="$(cd "$(dirname "$0")" && pwd)"
secret="$tools/secret.sh"
cd "$app"
name="$(sed -n 's/^name: *//p' pubspec.yaml)"

if grep -q '^ *forge_purchases:' pubspec.yaml; then
  has_key=false
  for arg in "$@"; do
    [[ "$arg" == --dart-define=REVENUECAT_ANDROID_KEY=?* ]] && has_key=true
  done
  $has_key || {
    echo "$name uses forge_purchases: pass its RevenueCat key," >&2
    echo "  --dart-define=REVENUECAT_ANDROID_KEY=\"\$(tools/secret.sh get <app's Keychain name>)\"" >&2
    echo "(the app's SPEC.md names the Keychain entry). Without it the build has no store." >&2
    exit 1
  }
fi

package="$(grep -m1 -o 'applicationId = "[^"]*"' android/app/build.gradle.kts | cut -d'"' -f2)"
[[ -n "$package" ]] || { echo "applicationId not found" >&2; exit 1; }

# The keystore and its properties exist only for this build. Gradle's
# daemons stay behind with gigabytes that end up in swap, so they stop too.
umask 077
trap 'rm -f android/key.properties android/upload.jks
  (cd android && ./gradlew --stop -q) || true' EXIT
"$secret" get "ANDROID_UPLOAD_KEYSTORE_$name" | base64 -d > android/upload.jks
password="$("$secret" get "ANDROID_UPLOAD_KEYSTORE_PASSWORD_$name")"
cat > android/key.properties <<PROPS
storeFile=upload.jks
storePassword=$password
keyAlias=upload
keyPassword=$password
PROPS
unset password

flutter build appbundle --release \
  --build-number="$(git rev-list --count HEAD)" "$@"
bundle="$app/build/app/outputs/bundle/release/app-release.aab"

if [[ "$track" == none ]]; then
  echo "Built $bundle. Upload it in Play Console › Testing › Internal testing."
  exit 0
fi

"$secret" get PLAY_SERVICE_ACCOUNT_JSON | base64 -d |
  python3 -I "$tools/play_upload.py" "$package" "$track" "$bundle"
