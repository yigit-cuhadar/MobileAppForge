#!/usr/bin/env python3
"""Creates an app's custom product pages in App Store Connect and enters
their promotional text and search keywords.

  tools/asc_pages.py [--dry-run] <app id> <pages json> [page name ...]
  e.g. tools/asc_pages.py --dry-run 1234567890 apps/<name>/store/custom_product_pages.json
       tools/asc_pages.py 1234567890 apps/<name>/store/custom_product_pages.json "Page A"

The JSON's `pages` each hold `name` (the page's reference name),
`promotionalText` ({App Store locale: text}), once the page exists its
`id` in App Store Connect and, to have search keywords lead to the page,
`keywords` ({App Store locale: [terms]}); any other key, and a `keywords`
that is no such table, is left alone. Without page names every page of
the JSON is handled. A page with an `id` is found by it and must carry
the JSON's name; one without is found by name.

A page App Store Connect does not have is created with one localization
per locale. On a page it has, a version that can still change (prepare
for submission, rejected) gets the localizations it lacks and the texts
that differ; an approved version takes no text, so differences are only
reported. Each locale's keywords become the JSON's: Apple accepts only
terms of the live app version's keyword field in that locale, so a term
that is not one yet is named and skipped, and an assigned term the JSON
does not list is removed. A page with a version in review is left alone.
Whether Apple takes a keyword change on an approved page without a new
page version is not proven yet.

Everything is read and checked before the first write: the run stops
when a term to add stays assigned on another page of the app (one this
run does not handle, or cannot change). Then texts go in and keywords
are removed on every page before any is added, so a term can move from
one page to another. Screenshots go in with asc_screenshots.py --page;
adding a page to a review submission is not done here.
--dry-run prints what would change and changes nothing.
Needs what asc_screenshots.py needs: PyJWT and the keychain secrets
ASC_API_KEY_P8, ASC_KEY_ID and ASC_ISSUER_ID.
"""

import json
import sys

import asc_screenshots as asc

TEXT_LIMIT = 170
LOCALIZATION = "appCustomProductPageLocalizations"


def parse(argv):
    """(dry run, app id, json path, page names)."""
    args = [a for a in argv if a != "--dry-run"]
    if len(args) < 2 or any(a.startswith("--") for a in args):
        sys.exit(__doc__)
    return len(args) != len(argv), args[0], args[1], args[2:]


def keywords_of(page):
    """The page's keyword table, or None when it has none."""
    keywords = page.get("keywords")
    return keywords if isinstance(keywords, dict) else None


def load(path, names):
    """The JSON's pages, those named when names are given; stops on a bad one."""
    with open(path, encoding="utf-8") as f:
        pages = json.load(f)["pages"]
    unknown = [n for n in names if n not in [p["name"] for p in pages]]
    if unknown:
        sys.exit("Not in the JSON: " + ", ".join(unknown))
    seen = {}
    for page in pages:
        if not page.get("promotionalText"):
            sys.exit(f"{page['name']}: no promotionalText.")
        for locale, text in page["promotionalText"].items():
            if len(text) > TEXT_LIMIT:
                sys.exit(f"{page['name']} {locale}: promotional text is {len(text)} characters, "
                         f"the limit is {TEXT_LIMIT}.")
        for locale, terms in (keywords_of(page) or {}).items():
            for term in terms:
                other = seen.setdefault((locale, term), page["name"])
                if other != page["name"]:
                    sys.exit(f"{locale} {term!r} is on two pages: {other} and {page['name']}.")
    return [p for p in pages if not names or p["name"] in names]


def page_id_of(page, names):
    """The id of the JSON page in App Store Connect ({id: name}), or None."""
    if "id" not in page:
        return next((i for i, name in names.items() if name == page["name"]), None)
    if page["id"] not in names:
        sys.exit(f"{page['name']}: App Store Connect has no page with its id {page['id']}.")
    if names[page["id"]] != page["name"]:
        sys.exit(f"{page['name']}: the page with its id is named {names[page['id']]!r} in App Store Connect.")
    return page["id"]


def versions_of(call, page_id):
    """The page's versions that count, each with its localizations:
    [(version, {locale: [id, promotional text, [assigned keywords]]})]."""
    result = []
    for v in call("GET", f"/v1/appCustomProductPages/{page_id}/appCustomProductPageVersions?limit=200")["data"]:
        if v["attributes"]["state"] == "REPLACED_WITH_NEW_VERSION":
            continue
        data = call("GET", f"/v1/appCustomProductPageVersions/{v['id']}/{LOCALIZATION}"
                           "?include=searchKeywords&limit[searchKeywords]=50&limit=200")["data"]
        result.append((v, {l["attributes"]["locale"]: [
            l["id"], l["attributes"].get("promotionalText"),
            [k["id"] for k in l["relationships"]["searchKeywords"]["data"]]] for l in data}))
    return result


def target(versions):
    """(version, localizations) that take changes, or (None, the state that stops them)."""
    for v, _ in versions:
        if v["attributes"]["state"] not in asc.PAGE_EDITABLE | {"APPROVED"}:
            return None, v["attributes"]["state"]
    editable = [x for x in versions if x[0]["attributes"]["state"] in asc.PAGE_EDITABLE]
    return (editable or versions)[0]


def text_changes(page, locs):
    """The locales whose promotional text is missing or differs."""
    return [l for l, text in page["promotionalText"].items() if l not in locs or locs[l][1] != text]


def keyword_changes(page, locs, coming, pool):
    """(removes, adds, waiting, absent): per locale the assigned terms the
    JSON does not list, the listed terms Apple takes and those it does not
    take yet; and the listed locales the page will not have. coming: the
    locales this run creates."""
    wanted = keywords_of(page)
    removes, adds, waiting = {}, {}, {}
    if wanted is None:
        return removes, adds, waiting, []
    for locale in list(locs) + [l for l in coming if l not in locs]:
        have = locs[locale][2] if locale in locs else []
        want = wanted.get(locale, [])
        new = [t for t in want if t not in have]
        take = [t for t in new if t in pool(locale)] if new else []
        for table, terms in ((removes, [t for t in have if t not in want]), (adds, take),
                             (waiting, [t for t in new if t not in take])):
            if terms:
                table[locale] = terms
    return removes, adds, waiting, [l for l in wanted if l not in locs and l not in coming]


def plan_of(page, page_id, versions, pool, out):
    """Reads and prints what the page needs; None when nothing can change."""
    name = page["name"]
    if page_id is None:
        out(f"page {name!r}: to create, with {len(page['promotionalText'])} localizations")
        version, locs, editable, texts = None, {}, True, list(page["promotionalText"])
    else:
        version, locs = target(versions)
        if version is None:
            out(f"page {name!r}: a version is {locs}, nothing can change now")
            return None
        out(f"page {name!r} version {version['attributes']['version']} {version['attributes']['state']}")
        editable = version["attributes"]["state"] in asc.PAGE_EDITABLE
        texts = text_changes(page, locs)
        if texts:
            said = "promotional text" if editable else "an approved version takes no promotional text; it differs in"
            out(f"  {said}: {', '.join(texts)}")
    removes, adds, waiting, absent = keyword_changes(page, locs, texts if editable else [], pool)
    if absent:
        out(f"  keywords for locales the page does not have: {', '.join(absent)}")
    for locale in list(locs) + [l for l in page["promotionalText"] if l not in locs]:
        if locale in removes:
            out(f"  {locale} keywords: - {', '.join(removes[locale])}")
        if locale in adds:
            out(f"  {locale} keywords: + {', '.join(adds[locale])}")
        if locale in waiting:
            out(f"  {locale} not keywords of the live version yet: {', '.join(waiting[locale])}")
    return {"page": page, "id": page_id, "version": version, "locs": locs, "editable": editable,
            "removes": removes, "adds": adds}


def conflicts(plans, assigned):
    """Stops when a term to add stays assigned on another page.
    assigned: {page name: [localizations of each version]}."""
    removed = {(p["page"]["name"], locale, t) for p in plans for locale, ts in p["removes"].items() for t in ts}
    held = {}
    for name, versions in assigned.items():
        for locs in versions:
            for locale, (_, _, terms) in locs.items():
                for term in terms:
                    if (name, locale, term) not in removed:
                        held[(locale, term)] = name
    for plan in plans:
        for locale, terms in plan["adds"].items():
            for term in terms:
                other = held.get((locale, term), plan["page"]["name"])
                if other != plan["page"]["name"]:
                    sys.exit(f"{plan['page']['name']} {locale}: {term!r} stays assigned on page {other!r}, "
                             "which this run does not change. Nothing was changed.")


def create(call, app, name, locale, text):
    """Makes the page with its first version and one localization."""
    return call("POST", "/v1/appCustomProductPages", {
        "data": {
            "type": "appCustomProductPages",
            "attributes": {"name": name},
            "relationships": {
                "app": {"data": {"type": "apps", "id": app}},
                "appCustomProductPageVersions": {
                    "data": [{"type": "appCustomProductPageVersions", "id": "${version}"}]},
            },
        },
        "included": [
            {"type": "appCustomProductPageVersions", "id": "${version}",
             "relationships": {"appCustomProductPageLocalizations": {
                 "data": [{"type": LOCALIZATION, "id": "${localization}"}]}}},
            {"type": LOCALIZATION, "id": "${localization}",
             "attributes": {"locale": locale, "promotionalText": text}},
        ],
    })["data"]["id"]


def write_texts(call, app, plan):
    """Creates the page when it is new, then enters the texts that differ."""
    page = plan["page"]
    if plan["id"] is None:
        locale, text = next(iter(page["promotionalText"].items()))
        plan["id"] = create(call, app, page["name"], locale, text)
        plan["version"], plan["locs"] = target(versions_of(call, plan["id"]))
    if not plan["editable"]:
        return
    locs = plan["locs"]
    for locale in text_changes(page, locs):
        text = page["promotionalText"][locale]
        if locale in locs:
            call("PATCH", f"/v1/{LOCALIZATION}/{locs[locale][0]}", {"data": {
                "type": LOCALIZATION, "id": locs[locale][0], "attributes": {"promotionalText": text}}})
        else:
            locs[locale] = [call("POST", f"/v1/{LOCALIZATION}", {"data": {
                "type": LOCALIZATION,
                "attributes": {"locale": locale, "promotionalText": text},
                "relationships": {"appCustomProductPageVersion": {
                    "data": {"type": "appCustomProductPageVersions", "id": plan["version"]["id"]}}},
            }})["data"]["id"], text, []]


def write_keywords(call, method, plan, table):
    for locale, terms in plan[table].items():
        call(method, f"/v1/{LOCALIZATION}/{plan['locs'][locale][0]}/relationships/searchKeywords",
             {"data": [{"type": "appKeywords", "id": t} for t in terms]})


def run(call, argv, out=print):
    dry, app, path, names = parse(argv)
    pages = load(path, names)
    existing = {p["id"]: p["attributes"]["name"]
                for p in call("GET", f"/v1/apps/{app}/appCustomProductPages?limit=200")["data"]}
    ids = {page["name"]: page_id_of(page, existing) for page in pages}
    versions = {page_id: versions_of(call, page_id) for page_id in existing}
    pools = {}

    def pool(locale):
        if locale not in pools:
            pools[locale] = {k["id"] for k in call(
                "GET", f"/v1/apps/{app}/searchKeywords?filter[platform]=IOS"
                       f"&filter[locale]={locale}&limit=200")["data"]}
        return pools[locale]

    plans = [plan_of(page, ids[page["name"]], versions.get(ids[page["name"]]), pool, out)
             for page in pages]
    plans = [p for p in plans if p]
    conflicts(plans, {existing[i]: [locs for _, locs in versions[i]] for i in existing})
    if dry:
        out("dry run: nothing changed")
        return
    for plan in plans:
        write_texts(call, app, plan)
        write_keywords(call, "DELETE", plan, "removes")
    for plan in plans:
        write_keywords(call, "POST", plan, "adds")


def main():
    parse(sys.argv[1:])
    asc.TOKEN = asc.token()
    run(asc.call, sys.argv[1:])


if __name__ == "__main__":
    main()
