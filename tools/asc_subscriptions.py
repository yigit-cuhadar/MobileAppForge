#!/usr/bin/env python3
"""Enters an app's subscription names and description in every listing locale.

  tools/asc_subscriptions.py [--dry-run] <app id> <store dir> <arb dir> <product id>=<arb key> ...
  e.g. tools/asc_subscriptions.py --dry-run 1234567890 apps/<name>/store apps/<name>/lib/l10n \\
         <name>.premium.yearly=subscriptionPlanYearly <name>.premium.monthly=subscriptionPlanMonthly

For each `<store dir>/app_store_<locale>.txt` (asc_listing.py's files and
locales) it sets, per subscription named, the localization's name to the
app's own word for the plan, `<arb key>` in `<arb dir>/app_<locale>.arb`
(or its language's ARB, `en` for en-GB), and its description to the
file's SUBSCRIPTION DESCRIPTION. The subscriptions' group gets the same
display name in every locale: its en-US localization's, else its
reference name. A localization that does not exist yet is created.
--dry-run prints what would change and changes nothing.
Needs what asc_listing.py needs.
"""

import json
import os
import re
import sys

import asc_listing as asc

LIMITS = {"name": 30, "description": 55}
GROUP_NAME_LIMIT = 75


def plan_name(arb_dir, locale, key):
    for name in (locale.replace("-", "_"), locale.split("-")[0]):
        path = os.path.join(arb_dir, f"app_{name}.arb")
        if os.path.exists(path):
            value = json.load(open(path, encoding="utf-8")).get(key)
            if value:
                return value
    sys.exit(f"No ARB in {arb_dir} has {key} for {locale}")


def localizations(path):
    return {l["attributes"]["locale"]: l for l in asc.call("GET", path + "?limit=50")["data"]}


def main():
    args = sys.argv[1:]
    dry = "--dry-run" in args
    args = [a for a in args if a != "--dry-run"]
    if len(args) < 4 or not all("=" in a for a in args[3:]):
        sys.exit(__doc__)
    app, store, arb_dir = args[:3]
    plans = dict(a.split("=", 1) for a in args[3:])
    files = sorted(f for f in os.listdir(store) if re.fullmatch(r"app_store_[A-Za-z-]+\.txt", f)
                   and f[len("app_store_"):-4] not in ("declarations", "retention_message"))
    asc.TOKEN = asc.token()

    subs, group = {}, None
    for g in asc.call("GET", f"/v1/apps/{app}/subscriptionGroups?limit=50")["data"]:
        for s in asc.call("GET", f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=50")["data"]:
            if s["attributes"]["productId"] in plans:
                subs[s["attributes"]["productId"]] = s["id"]
                group = g
    if set(subs) != set(plans):
        sys.exit(f"Not found in app {app}: {sorted(set(plans) - set(subs))}")
    group_locs = localizations(f"/v1/subscriptionGroups/{group['id']}/subscriptionGroupLocalizations")
    group_name = group_locs["en-US"]["attributes"]["name"] if "en-US" in group_locs \
        else group["attributes"]["referenceName"]
    if len(group_name) > GROUP_NAME_LIMIT:
        sys.exit(f"Group name {group_name!r} is over {GROUP_NAME_LIMIT} characters")
    sub_locs = {p: localizations(f"/v1/subscriptions/{i}/subscriptionLocalizations") for p, i in subs.items()}
    print("group", group["attributes"]["referenceName"], "name", repr(group_name), "(dry run)" if dry else "")

    for f in files:
        short = f[len("app_store_"):-4]
        locale = asc.LOCALES.get(short, short)
        description = asc.sections(os.path.join(store, f)).get("SUBSCRIPTION DESCRIPTION")
        if not description:
            sys.exit(f"{f} has no SUBSCRIPTION DESCRIPTION")
        print(f"{short} -> {locale}")
        asc.upsert("subscriptionGroupLocalizations", "subscriptionGroup", group["id"], group_locs,
                   locale, {"name": group_name}, dry)
        for product, key in plans.items():
            attrs = {"name": plan_name(arb_dir, short, key), "description": description}
            for k, limit in LIMITS.items():
                if len(attrs[k]) > limit:
                    sys.exit(f"{locale} {product}: {k} {attrs[k]!r} is over {limit} characters")
            print(f"  {product}: {attrs['name']}")
            asc.upsert("subscriptionLocalizations", "subscription", subs[product], sub_locs[product],
                       locale, attrs, dry)


if __name__ == "__main__":
    main()
