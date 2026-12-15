#!/usr/bin/env python3
"""Sets an app's categories and age rating answers in App Store Connect.

  tools/asc_app_info.py [--dry-run] <app id> <answers json>
  e.g. tools/asc_app_info.py --dry-run 1234567890 apps/<name>/store/app_store_app_info.json

The JSON holds `primaryCategory` and `secondaryCategory` (App Store
Connect's category ids: HEALTH_AND_FITNESS, LIFESTYLE, ...) and
`ageRating`, the age rating declaration's attributes as the API names
them (`"healthOrWellnessTopics": true`, `"violenceRealistic": "NONE"`,
...). They go to the app info App Store Connect still lets change; the
API saves no answer until every question it asks is answered, and its
error names the first one missing. Then
it prints the rating App Store Connect computed and every declaration
attribute still unanswered. --dry-run prints what would change and
changes nothing. Needs what asc_listing.py needs.
"""

import json
import sys

import asc_listing as asc

CATEGORIES = ("primaryCategory", "secondaryCategory")


def main():
    args = sys.argv[1:]
    dry = "--dry-run" in args
    args = [a for a in args if a != "--dry-run"]
    if len(args) != 2:
        sys.exit(__doc__)
    app, answers = args[0], json.load(open(args[1], encoding="utf-8"))
    asc.TOKEN = asc.token()

    infos = [i for i in asc.call("GET", f"/v1/apps/{app}/appInfos?include={','.join(CATEGORIES)}")["data"]
             if i["attributes"]["appStoreState"] in asc.EDITABLE.split(",")]
    if not infos:
        sys.exit("No app info that can change.")
    info = infos[0]
    print("app info", info["id"], info["attributes"]["appStoreState"], "(dry run)" if dry else "")

    changed = {}
    for c in CATEGORIES:
        current = (info["relationships"][c].get("data") or {}).get("id")
        if c in answers and answers[c] != current:
            changed[c] = {"data": {"type": "appCategories", "id": answers[c]}}
            print(f"  {c}: {current} -> {answers[c]}")
    if changed and not dry:
        asc.call("PATCH", f"/v1/appInfos/{info['id']}",
                 {"data": {"type": "appInfos", "id": info["id"], "relationships": changed}})

    declaration = asc.call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")["data"]
    current = declaration["attributes"]
    unknown = sorted(set(answers.get("ageRating", {})) - set(current))
    if unknown:
        sys.exit(f"Not attributes of the declaration: {unknown}")
    changed = {k: v for k, v in answers.get("ageRating", {}).items() if current[k] != v}
    for k, v in sorted(changed.items()):
        print(f"  {k}: {current[k]} -> {v}")
    if changed and not dry:
        current = asc.call("PATCH", f"/v1/ageRatingDeclarations/{declaration['id']}", {"data": {
            "type": "ageRatingDeclarations", "id": declaration["id"], "attributes": changed}})["data"]["attributes"]

    if dry:
        current = {**current, **changed}
    else:
        info = asc.call("GET", f"/v1/appInfos/{info['id']}")["data"]
        print("rating", {k: v for k, v in info["attributes"].items() if k.endswith("AgeRating") or k.endswith("AgeRatingV2")})
    print("unanswered", sorted(k for k, v in current.items() if v is None))


if __name__ == "__main__":
    main()
