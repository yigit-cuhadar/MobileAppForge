#!/usr/bin/env bash
# Creates apps/<name> from the template.
# Usage: tools/new_app.sh <name> <org> --team=<id> [--bundle-id=<id>]
#          [--macos] [--local] [--no-functions] [--github]
#   <name>     snake_case app name, e.g. habit_tracker
#   <org>      reverse-domain prefix, e.g. com.yigitcuhadar
#   --team=<id>  the Apple Developer team that signs the app (LOCAL.md);
#              flutter create would take whatever team this Mac's keychain has
#   --bundle-id=<id>  exact iOS bundle id / Android applicationId, when it
#              should not be <org>.<name>. Permanent once published.
#   --macos    add a macOS app with the iOS bundle id (one App ID, so one
#              purchase covers both)
#   --local    depend on packages by path instead of the latest forge tag
#              (forge_functions by file:, built first)
#   --no-functions  leave out functions/ (Cloud Functions on forge_functions)
#              and with it account deletion; consent and feedback stay
#   --github   create the private repo yigit-cuhadar/<name> and push
set -euo pipefail
name="${1:?app name}"; org="${2:?org, e.g. com.example}"; shift 2
local=false; github=false; functions=true; macos=false; bundle=""; team=""
for arg in "$@"; do
  case "$arg" in
    --local) local=true ;;
    --no-functions) functions=false ;;
    --github) github=true ;;
    --macos) macos=true ;;
    --bundle-id=*) bundle="${arg#*=}" ;;
    --team=*) team="${arg#*=}" ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ -n "$team" ] || { echo "--team=<Apple team id> is required" >&2; exit 2; }
forge="$(cd "$(dirname "$0")/.." && pwd)"
app="$forge/apps/$name"
[ -e "$app" ] && { echo "$app already exists" >&2; exit 1; }

# Without --local, the packages come from the latest tag. Checked before
# anything is created: a shallow clone (CI) has no tags, and a new tag's
# forge_functions asset appears only once the Release workflow has run.
if ! $local; then
  tag="$(git -C "$forge" describe --tags --abbrev=0)" ||
    { echo "no forge tag found; fetch the tags or use --local" >&2; exit 1; }
  # Pin the commit of the latest tag, not the tag name: the packages depend on
  # each other by path, which pub resolves to this commit, and both must match.
  ref="$(git -C "$forge" rev-list -n1 "$tag")"
  url="https://github.com/yigit-cuhadar/MobileAppForge.git"
  asset="https://github.com/yigit-cuhadar/MobileAppForge/releases/download/$tag/forge_functions-${tag#v}.tgz"
  if $functions && ! curl -fsIL -o /dev/null "$asset"; then
    echo "tag $tag has no forge_functions asset yet ($asset); wait for the" \
      "Release workflow or use --local" >&2
    exit 1
  fi
fi

platforms=ios,android
$macos && platforms+=,macos
flutter create --org "$org" --project-name "$name" --platforms "$platforms" "$app" >/dev/null
# From here a failure leaves a partial app: say where, and that it must go.
set -E
trap 'echo "new_app.sh failed at line $LINENO ($BASH_COMMAND); delete $app before trying again" >&2' ERR
cd "$app"
rm -f lib/main.dart test/widget_test.dart README.md
cp -R "$forge/template/." .
$macos || rm -rf macos
# Lines between `functions:start` and `functions:end` comments exist only
# with functions/, those between `no-functions:start` and `no-functions:end`
# only without; the marker lines always go.
marked="$(grep -rlE ' (no-)?functions:start' lib test .github AGENTS.md SPEC.md firestore.rules)"
if $functions; then
  sed -i.bak -e '/ no-functions:start/,/ no-functions:end/d' \
    -e '/ functions:start/d' -e '/ functions:end/d' $marked
else
  sed -i.bak -e '/ functions:start/,/ functions:end/d' \
    -e '/ no-functions:start/d' -e '/ no-functions:end/d' $marked
  rm -rf functions lib/features/account/data \
    lib/features/account/presentation/delete_account.dart
  printf '{\n  "firestore": {\n    "rules": "firestore.rules"\n  }\n}\n' > firebase.json
fi
sed -i.bak "s/{{APP_NAME}}/$name/g" SPEC.md AGENTS.md \
  $(grep -rl '{{APP_NAME}}' test integration_test)
find . -name '*.bak' -not -path './ios/*' -not -path './android/*' -delete
printf '\n# MobileAppForge\npubspec_overrides.yaml\nfirebase-debug.log\n.firebase/\n' >> .gitignore

# Sign in with Apple: the Runner's entitlements (from the template).
perl -pi -e 's|^(\s*)(INFOPLIST_FILE = Runner/Info.plist;)|$1CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;\n$1$2|' \
  ios/Runner.xcodeproj/project.pbxproj

# Sign with the given team everywhere, never one picked from the keychain.
perl -pi -e 's/^(\s*)DEVELOPMENT_TEAM = [^;]*;\n//' ios/Runner.xcodeproj/project.pbxproj
perl -pi -e "s|^(\\s*)(PRODUCT_BUNDLE_IDENTIFIER = )|\\1DEVELOPMENT_TEAM = $team;\\n\\1\\2|" \
  ios/Runner.xcodeproj/project.pbxproj

if $macos; then
  # The macOS Runner takes its team and bundle id from this file. Flutter
  # signs it ad hoc, which its entitlements (Sign in with Apple, keychain)
  # do not allow.
  printf '\n// Signs with the given team, like the iOS app.\nDEVELOPMENT_TEAM = %s\nCODE_SIGN_IDENTITY = Apple Development\n' "$team" \
    >> macos/Runner/Configs/AppInfo.xcconfig
fi

# Firebase needs iOS 15+.
sed -i.bak 's/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]*;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/' \
  ios/Runner.xcodeproj/project.pbxproj
rm -f ios/Runner.xcodeproj/project.pbxproj.bak

# Google Sign-In's system sheet shows CFBundleName; flutter create leaves it
# as the snake_case project name.
# Edited as text: CI runs this on Linux, without PlistBuddy.
perl -0pi -e 'my ($d) = m|<key>CFBundleDisplayName</key>\s*<string>([^<]*)</string>|;
  s|(<key>CFBundleName</key>\s*<string>)[^<]*|$1$d|' ios/Runner/Info.plist

# Analytics and Crashlytics start off natively; forge_firebase's Telemetry
# turns them on for a user who agreed. Edited as text to keep comments.
plists=(ios/Runner/Info.plist)
$macos && plists+=(macos/Runner/Info.plist)
perl -0pi -e 's|<dict>\n|<dict>
\t<!-- Analytics and Crashlytics collect nothing until the user agrees;
\t     the app turns them on (forge_firebase Telemetry). -->
\t<key>FIREBASE_ANALYTICS_COLLECTION_ENABLED</key>
\t<false/>
\t<key>FirebaseCrashlyticsCollectionEnabled</key>
\t<false/>
\t<!-- With consent, still no vendor ID or ad personalisation signals. -->
\t<key>GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED</key>
\t<false/>
\t<key>GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS</key>
\t<false/>
\t<!-- Screen views come from the Flutter routes (forge_analytics), not
\t     from the native view controller. -->
\t<key>FirebaseAutomaticScreenReportingEnabled</key>
\t<false/>
|' "${plists[@]}"
perl -0pi -e 's|(\n\s*</application>)|
        <!-- Analytics and Crashlytics collect nothing until the user agrees;
             the app turns them on (forge_firebase Telemetry). -->
        <meta-data
            android:name="firebase_analytics_collection_enabled"
            android:value="false" />
        <meta-data
            android:name="firebase_crashlytics_collection_enabled"
            android:value="false" />
        <!-- With consent, still no advertising ID, Android ID or ad
             personalisation signals. -->
        <meta-data
            android:name="google_analytics_adid_collection_enabled"
            android:value="false" />
        <meta-data
            android:name="google_analytics_ssaid_collection_enabled"
            android:value="false" />
        <meta-data
            android:name="google_analytics_default_allow_ad_personalization_signals"
            android:value="false" />
        <!-- Screen views come from the Flutter routes (forge_analytics), not
             from the native activity. -->
        <meta-data
            android:name="google_analytics_automatic_screen_reporting_enabled"
            android:value="false" />$1|' android/app/src/main/AndroidManifest.xml

if [ -n "$bundle" ]; then
  # The Android namespace (Kotlin package) keeps its generated value; only the
  # ids the stores see change.
  sed -i.bak "s/applicationId = \"[^\"]*\"/applicationId = \"$bundle\"/" \
    android/app/build.gradle.kts
  sed -i.bak -E "/RunnerTests;/!s/PRODUCT_BUNDLE_IDENTIFIER = [A-Za-z0-9._-]+;/PRODUCT_BUNDLE_IDENTIFIER = $bundle;/; \
    s/PRODUCT_BUNDLE_IDENTIFIER = [A-Za-z0-9._-]+\.RunnerTests;/PRODUCT_BUNDLE_IDENTIFIER = $bundle.RunnerTests;/" \
    ios/Runner.xcodeproj/project.pbxproj
  rm -f android/app/build.gradle.kts.bak ios/Runner.xcodeproj/project.pbxproj.bak
  if $macos; then
    sed -i.bak "s/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = $bundle/" \
      macos/Runner/Configs/AppInfo.xcconfig
    sed -i.bak -E "s/PRODUCT_BUNDLE_IDENTIFIER = [A-Za-z0-9._-]+\.RunnerTests;/PRODUCT_BUNDLE_IDENTIFIER = $bundle.RunnerTests;/" \
      macos/Runner.xcodeproj/project.pbxproj
    rm -f macos/Runner/Configs/AppInfo.xcconfig.bak macos/Runner.xcodeproj/project.pbxproj.bak
  fi
fi

packages=(forge_core forge_ui forge_firebase forge_auth forge_account forge_support
  forge_device)
deps=()
if $local; then
  for p in "${packages[@]}"; do deps+=("$p:{\"path\":\"../../packages/$p\"}"); done
else
  for p in "${packages[@]}"; do
    deps+=("$p:{\"git\":{\"url\":\"$url\",\"ref\":\"$ref\",\"path\":\"packages/$p\"}}")
  done
fi
flutter pub remove cupertino_icons >/dev/null
flutter pub add "${deps[@]}" firebase_core flutter_bloc get_it go_router material_ui \
  dev:bloc_test dev:fake_cloud_firestore dev:mocktail \
  'dev:integration_test:{"sdk":"flutter"}' >/dev/null

# Cloud Functions on forge_functions: the latest tag's release asset, or the
# local package (built first) installed as a copy, so one firebase-admin and
# firebase-functions is loaded.
if $functions; then
  if $local; then
    (cd "$forge/packages/forge_functions" && npm ci && npm run build)
    functions_dep="file:../../../packages/forge_functions"
    printf 'install-links=true\n' > functions/.npmrc
  else
    functions_dep="$asset"
  fi
  sed -i.bak -e "s/{{APP_SLUG}}/${name//_/-}/" -e "s#{{FORGE_FUNCTIONS}}#$functions_dep#" \
    functions/package.json
  # The Sign in with Apple client deletion revokes: the iOS bundle id.
  ios_bundle="$(sed -n -E '/RunnerTests;/!s/.*PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);.*/\1/p' \
    ios/Runner.xcodeproj/project.pbxproj | head -1)"
  sed -i.bak -e "s/{{BUNDLE_ID}}/$ios_bundle/" -e "s/FILL_IN_APPLE_TEAM_ID/$team/" \
    functions/src/config.ts
  rm functions/package.json.bak functions/src/config.ts.bak
  (cd functions && npm install)
fi

# The app's Widgetbook: the template's catalog files over a web scaffold.
flutter create --project-name "${name}_widgetbook" --platforms web --empty \
  widgetbook_scaffold >/dev/null
cp -R widgetbook/. widgetbook_scaffold/
rm -rf widgetbook widgetbook_scaffold/README.md
mv widgetbook_scaffold widgetbook
printf '\n# Generated by build_runner\n*.g.dart\n' >> widgetbook/.gitignore
if $local; then
  ui='forge_ui:{"path":"../../../packages/forge_ui"}'
else
  ui="forge_ui:{\"git\":{\"url\":\"$url\",\"ref\":\"$ref\",\"path\":\"packages/forge_ui\"}}"
fi
(
  cd widgetbook
  flutter pub add "$ui" "$name:{\"path\":\"..\"}" material_ui widgetbook widgetbook_annotation \
    dev:widgetbook_generator dev:build_runner >/dev/null
)

git init -q -b main
git add -A
git commit -q -m "Scaffold $name with MobileAppForge"
if $github; then
  gh repo create "yigit-cuhadar/$name" --private --source . --push
fi
echo "Created $app"
