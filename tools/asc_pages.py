#!/usr/bin/env python3
"""Creates an app's custom product pages in App Store Connect and enters
their promotional text and search keywords.

  tools/asc_pages.py [--dry-run] <app id> <pages json> [page name ...]
  e.g. tools/asc_pages.py --dry-run 1234567890 apps/<name>/store/custom_product_pages.json
       tools/asc_pages.py 1234567890 apps/<name>/store/custom_product_pages.json "Gym log"

The JSON's `pages` each hold `name` (the page's reference name),
`promotionalText` ({App Store locale: text}) and, to have search keywords
lead to the page, `keywords` ({App Store locale: [terms]}); any other key,
and a `keywords` that is no such table, is left alone. Without page names
every page of the JSON is handled.

A page App Store Connect does not have is created with one localization
per locale. On a page it has, a version that can still change (prepare
for submission, rejected) gets the localizations it lacks and the texts
that differ; an approved version takes no text, so differences are only
reported. Each locale's keywords become the JSON's: Apple accepts only
terms of the live app version's keyword field in that locale, so a term
that is not one yet is reported and skipped, and an assigned term the
JSON does not list is removed. Keywords are removed on every page before
any is added, so a term can move from one page to another. A page with a
version in review is left alone. Screenshots go in with
asc_screenshots.py --page; adding a page to a review submission is not
done here.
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


def version_of(call, page_id):
    """The page's version that takes changes, or (None, the state that stops them)."""
    versions = [v for v in call("GET", f"/v1/appCustomProductPages/{page_id}"
                                       "/appCustomProductPageVersions?limit=200")["data"]
                if v["attributes"]["state"] != "REPLACED_WITH_NEW_VERSION"]
    for v in versions:
        if v["attributes"]["state"] not in asc.PAGE_EDITABLE | {"APPROVED"}:
            return None, v["attributes"]["state"]
    editable = [v for v in versions if v["attributes"]["state"] in asc.PAGE_EDITABLE]
    return (editable or versions)[0], None


def localizations(call, version_id):
    """{locale: [id, promotional text, [assigned keywords]]} of a page version."""
    data = call("GET", f"/v1/appCustomProductPageVersions/{version_id}/{LOCALIZATION}"
                       "?include=searchKeywords&limit[searchKeywords]=50&limit=200")["data"]
    return {l["attributes"]["locale"]: [
        l["id"], l["attributes"].get("promotionalText"),
        [k["id"] for k in l["relationships"]["searchKeywords"]["data"]]] for l in data}


def texts(call, page, version, locs, dry, out):
    """Enters the page's promotional texts into a version that can change."""
    editable = version["attributes"]["state"] in asc.PAGE_EDITABLE
    differing = []
    for locale, text in page["promotionalText"].items():
        loc = locs.get(locale)
        if loc and loc[1] == text:
            continue
        differing.append(locale)
        if not editable or dry:
            continue
        if loc:
            call("PATCH", f"/v1/{LOCALIZATION}/{loc[0]}", {"data": {
                "type": LOCALIZATION, "id": loc[0], "attributes": {"promotionalText": text}}})
            loc[1] = text
        else:
            locs[locale] = [call("POST", f"/v1/{LOCALIZATION}", {"data": {
                "type": LOCALIZATION,
                "attributes": {"locale": locale, "promotionalText": text},
                "relationships": {"appCustomProductPageVersion": {
                    "data": {"type": "appCustomProductPageVersions", "id": version["id"]}}},
            }})["data"]["id"], text, []]
    if differing:
        said = "promotional text" if editable else "an approved version takes no promotional text; it differs in"
        out(f"  {said}: {', '.join(differing)}")


def keywords(call, pool, page, locs, coming, dry, out):
    """Removes the keywords the JSON does not list; returns those to add as
    (localization id, locale, terms). coming: the locales a dry run would
    have created."""
    wanted = keywords_of(page)
    if wanted is None:
        return []
    absent = [l for l in wanted if l not in locs and l not in coming]
    if absent:
        out(f"  keywords for locales the page does not have: {', '.join(absent)}")
    adds, waiting = [], {}
    for locale in list(locs) + [l for l in wanted if l in coming and l not in locs]:
        loc_id, _, have = locs.get(locale, (None, None, []))
        want = wanted.get(locale, [])
        remove = [t for t in have if t not in want]
        new = [t for t in want if t not in have]
        add = [t for t in new if t in pool(locale)] if new else []
        if len(add) < len(new):
            waiting[locale] = [t for t in new if t not in add]
        if remove:
            out(f"  {locale} keywords: - {', '.join(remove)}")
            if not dry:
                call("DELETE", f"/v1/{LOCALIZATION}/{loc_id}/relationships/searchKeywords",
                     {"data": [{"type": "appKeywords", "id": t} for t in remove]})
        if add:
            adds.append((loc_id, locale, add))
    if waiting:
        out(f"  not keywords of the live version yet: {sum(map(len, waiting.values()))} terms in "
            f"{len(waiting)} locales ({', '.join(waiting)})")
    return adds


def run(call, argv, out=print):
    dry, app, path, names = parse(argv)
    pages = load(path, names)
    ids = {p["attributes"]["name"]: p["id"]
           for p in call("GET", f"/v1/apps/{app}/appCustomProductPages?limit=200")["data"]}
    pools = {}

    def pool(locale):
        if locale not in pools:
            pools[locale] = {k["id"] for k in call(
                "GET", f"/v1/apps/{app}/searchKeywords?filter[platform]=IOS"
                       f"&filter[locale]={locale}&limit=200")["data"]}
        return pools[locale]

    adds = []
    for page in pages:
        name, page_id = page["name"], ids.get(page["name"])
        if page_id is None and dry:
            out(f"page {name!r}: would be created with {len(page['promotionalText'])} localizations")
            adds.append((name, keywords(call, pool, page, {}, page["promotionalText"], dry, out)))
            continue
        if page_id is None:
            locale, text = next(iter(page["promotionalText"].items()))
            page_id = create(call, app, name, locale, text)
            out(f"page {name!r}: created")
        version, stopped = version_of(call, page_id)
        if version is None:
            out(f"page {name!r}: a version is {stopped}, nothing can change now")
            continue
        out(f"page {name!r} version {version['attributes']['version']} {version['attributes']['state']}"
            + (" (dry run)" if dry else ""))
        locs = localizations(call, version["id"])
        texts(call, page, version, locs, dry, out)
        coming = page["promotionalText"] if dry and version["attributes"]["state"] in asc.PAGE_EDITABLE else ()
        adds.append((name, keywords(call, pool, page, locs, coming, dry, out)))
    for name, page_adds in adds:
        for loc_id, locale, terms in page_adds:
            out(f"  {name} {locale} keywords: + {', '.join(terms)}")
            if not dry:
                call("POST", f"/v1/{LOCALIZATION}/{loc_id}/relationships/searchKeywords",
                     {"data": [{"type": "appKeywords", "id": t} for t in terms]})


def main():
    parse(sys.argv[1:])
    asc.TOKEN = asc.token()
    run(asc.call, sys.argv[1:])


if __name__ == "__main__":
    main()
