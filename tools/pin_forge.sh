#!/usr/bin/env bash
# Moves an app to a Forge release: every forge package in pubspec.yaml (and in
# widgetbook/pubspec.yaml, where the app still has one) and forge_functions in
# functions/package.json, with their lock files. Prints the notes of every
# release it passes; their "Upgrade" parts are the app's to do.
# Usage: tools/pin_forge.sh <app dir> [vX.Y.Z]   (default: the latest release)
set -euo pipefail
app="$(cd "${1:?app dir}" && pwd)"
forge="$(cd "$(dirname "$0")/.." && pwd)"
repo=yigit-cuhadar/MobileAppForge
git -C "$forge" fetch -q --tags origin
tag="${2:-$(gh release view --repo "$repo" --json tagName -q .tagName)}"
# The commit, not the tag's name: the packages depend on each other by path,
# which pub resolves to the commit, and both must match.
ref="$(git -C "$forge" rev-list -n1 "$tag")"
old="$(sed -n '/forge_core:/,/path:/s/ *ref: *//p' "$app/pubspec.yaml")"

for dir in "$app" "$app/widgetbook"; do
  [ -f "$dir/pubspec.yaml" ] || continue
  perl -0pi -e "s|(url: https://github.com/$repo\\.git\\s+ref: )\\S+|\${1}$ref|g" \
    "$dir/pubspec.yaml"
  (cd "$dir" && flutter pub get >/dev/null)
done
if [ -f "$app/functions/package.json" ]; then
  perl -pi -e "s|(\"forge_functions\": \")[^\"]*|\${1}https://github.com/$repo/releases/download/$tag/forge_functions-${tag#v}.tgz|" \
    "$app/functions/package.json"
  (cd "$app/functions" && npm install --no-audit --no-fund >/dev/null)
fi

echo "$(basename "$app"): $(git -C "$forge" describe --tags "$old") -> $tag"
git -C "$forge" tag --sort=v:refname --merged "$ref" --no-merged "$old" 'v*' |
  while read -r passed; do
    printf '\n===== %s\n' "$passed"
    gh release view "$passed" --repo "$repo" --json body -q .body
  done
