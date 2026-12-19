#!/usr/bin/env bash
# Makes the account an app's Screens workflow signs in with: an email
# account on the app's -dev project, verified, with a new random password
# that is kept only as the app repo's Actions secret (SCREENS_PASSWORD,
# beside SCREENS_EMAIL). Run again, it gives the same account a new
# password. Prints the account's uid, for the app's own seeding.
# Usage: tools/screens_account.sh <app dir>
set -euo pipefail
app="$(cd "${1:?app dir}" && pwd)"
tools="$(cd "$(dirname "$0")" && pwd)"

project="$(sed -n "s/.*projectId: '\(.*-dev\)'.*/\1/p" "$app/lib/firebase_options_dev.dart" | head -1)"
[ -n "$project" ] || { echo "no -dev project in lib/firebase_options_dev.dart" >&2; exit 1; }
repo="$(cd "$app" && gh repo view --json nameWithOwner --jq .nameWithOwner)"
email="ci.screens@example.com"
password="$(openssl rand -hex 24)"
token="$("$tools/google_token.sh")"
api="https://identitytoolkit.googleapis.com/v1/projects/$project/accounts"

# The body comes on stdin, so the password is on no command line.
call() {
  curl -fsS -X POST "$1" -H "Authorization: Bearer $token" \
    -H "x-goog-user-project: $project" -H "Content-Type: application/json" -d @-
}
uid="$(printf '{"email":["%s"]}' "$email" | call "$api:lookup" \
  | python3 -c 'import json,sys; u=json.load(sys.stdin).get("users",[]); print(u[0]["localId"] if u else "")')"
account() {
  python3 -c 'import json,sys
body = {"email": sys.argv[1], "password": sys.stdin.read(), "emailVerified": True}
if sys.argv[2]: body["localId"] = sys.argv[2]
print(json.dumps(body))' "$email" "$uid" < <(printf %s "$password")
}
if [ -n "$uid" ]; then
  account | call "$api:update" >/dev/null
else
  uid="$(account | call "$api" | python3 -c 'import json,sys; print(json.load(sys.stdin)["localId"])')"
fi

gh secret set SCREENS_EMAIL --repo "$repo" --body "$email"
printf %s "$password" | gh secret set SCREENS_PASSWORD --repo "$repo"
echo "$uid"
