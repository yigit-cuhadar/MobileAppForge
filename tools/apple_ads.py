#!/usr/bin/env python3
"""Reports on the Apple Ads campaigns of the account, pauses and resumes them.

  tools/apple_ads.py report <start> <end> [campaign id ...]
  tools/apple_ads.py pause <campaign id>
  tools/apple_ads.py resume <campaign id>
  e.g. tools/apple_ads.py report 2026-03-01 2026-03-07

report changes nothing. For every campaign, or those whose ids are given,
it prints the state, the schedule, the daily budget and the numbers of the
days start to end (YYYY-MM-DD, both included, in the account's time zone),
then a line per keyword and per search term that has numbers, and last the
total of the campaigns printed. "tap installs" are the installs that came
from taps. An average is "-" while there is nothing to divide by. Apple
leaves out search terms few people used, so they can add up to less than
the campaign.

pause and resume spend or stop spending real money: they set the
campaign's status, read it back and fail when it is not the one asked for.
An answer of Apple that is an error is printed with its status, and the
exit code is then not 0.

Needs PyJWT and the keychain secrets APPLE_ADS_PRIVATE_KEY (base64 of the
PEM), APPLE_ADS_CLIENT_ID, APPLE_ADS_KEY_ID and APPLE_ADS_ACCOUNT_ID.
"""

import base64
import datetime
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from decimal import Decimal

from asc_screenshots import secret

API = "https://api.ads.apple.com"
APPLE_ID = "https://appleid.apple.com"
PAGE_SIZE = 1000
STATUSES = {"pause": "PAUSED", "resume": "ENABLED"}
TOKEN = None
ACCOUNT = None


def parse(argv):
    """(command, its arguments)."""
    command, args = (argv[0], argv[1:]) if argv else (None, [])
    if command == "report" and len(args) >= 2:
        dates, ids = args[:2], args[2:]
    elif command in STATUSES and len(args) == 1:
        dates, ids = [], args
    else:
        sys.exit(__doc__)
    for day in dates:
        try:
            datetime.datetime.strptime(day, "%Y-%m-%d")
        except ValueError:
            sys.exit(f"Not a date (YYYY-MM-DD): {day}")
    for campaign in ids:
        if not campaign.isdecimal():
            sys.exit(f"Not a campaign id: {campaign}")
    return command, args


def send(method, url, data, headers):
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {url}: {e.code} {e.read().decode(errors='replace')}")


def token():
    import jwt

    client = secret("APPLE_ADS_CLIENT_ID")
    now = int(time.time())
    client_secret = jwt.encode(
        {"sub": client, "iss": client, "aud": APPLE_ID, "iat": now, "exp": now + 600},
        base64.b64decode(secret("APPLE_ADS_PRIVATE_KEY")),
        algorithm="ES256",
        headers={"kid": secret("APPLE_ADS_KEY_ID")},
    )
    form = {"grant_type": "client_credentials", "client_id": client,
            "client_secret": client_secret, "scope": "searchadsorg"}
    return send("POST", APPLE_ID + "/auth/oauth2/token", urllib.parse.urlencode(form).encode(),
                {"Content-Type": "application/x-www-form-urlencoded"})["access_token"]


def call(method, path, body=None):
    return send(method, API + path, None if body is None else json.dumps(body).encode(), {
        "Authorization": "Bearer " + TOKEN,
        "Content-Type": "application/json",
        "X-AP-Context": f"adAccountId={ACCOUNT}",
    })


def query(entity, start, end, campaign=None):
    """All rows of a report; those without numbers too, except for search
    terms, where Apple refuses to list them."""
    body = {
        "timeRange": {"start": start, "end": end, "timeZone": "ORTZ"},
        "filters": [] if campaign is None else [
            {"field": "campaignId", "operator": "EQUALS", "value": campaign}],
    }
    if entity != "searchterms":
        body["options"] = {"includeRows": ["EMPTY_METRICS"]}
    rows = []
    while True:
        body["pagination"] = {"offset": len(rows), "pageSize": PAGE_SIZE}
        answer = call("POST", f"/v1/reports/apps/{entity}/query", body)
        page = answer["result"].get("rows", [])
        rows += page
        if not page or len(rows) >= answer["pagination"]["totalCount"]:
            return rows


def money(value):
    return f"{Decimal(value['amount']):f} {value['currency']}" if value else "-"


def count(metrics, name):
    """Apple leaves some metrics out when they are zero."""
    return metrics.get(name, 0)


def spend(metrics):
    return metrics.get("localSpend") or {"amount": "0", "currency": ""}


def numbers(metrics):
    return (f"spend {money(spend(metrics))}, impressions {count(metrics, 'impressions')}, "
            f"taps {count(metrics, 'taps')}, tap installs {count(metrics, 'tapInstalls')}")


def print_campaign(row, keywords, terms):
    c, m = row["metadata"], row["totalMetrics"]
    cpt = money(m.get("cpt")) if count(m, "taps") else "-"
    cpi = money(m.get("tapInstallCPI")) if count(m, "tapInstalls") else "-"
    print(f"{c['name']} ({c['id']})")
    print(f"  status {c['status']}, displayStatus {c['displayStatus']}")
    print(f"  reasons: {', '.join(c.get('systemStatusReasons') or []) or 'none'}; "
          f"limiting: {', '.join(c.get('systemStatusLimitingReasons') or []) or 'none'}")
    print(f"  start {c['startTime']}, end {c.get('endTime') or 'none'}, "
          f"daily budget {money((c.get('dailyBudget') or {}).get('value'))}")
    print(f"  {numbers(m)}, total installs {count(m, 'totalInstalls')}, "
          f"average CPT {cpt}, cost per tap install {cpi}")
    print("  keywords:" if keywords else "  keywords: none")
    for k in keywords:
        d = k["metadata"]
        print(f"    {d['text']}: max bid {money(d.get('bid'))}, {d['displayStatus']}, {numbers(k['totalMetrics'])}")
    print("  search terms:" if terms else "  search terms: none")
    for t in terms:
        d = t["metadata"]
        keyword = (d.get("keyword") or {}).get("text") or "none"
        print(f"    {d.get('searchTermText') or '(not named by Apple)'} (keyword {keyword}): "
              f"{numbers(t['totalMetrics'])}")


def report(start, end, ids):
    campaigns = query("campaigns", start, end)
    unknown = set(ids) - {str(c["metadata"]["id"]) for c in campaigns}
    if unknown:
        sys.exit("Not a campaign of the account: " + ", ".join(sorted(unknown)))
    if ids:
        campaigns = [c for c in campaigns if str(c["metadata"]["id"]) in ids]
    for c in campaigns:
        campaign = c["metadata"]["id"]
        print_campaign(c, query("keywords", start, end, campaign), query("searchterms", start, end, campaign))
    metrics = [c["totalMetrics"] for c in campaigns]
    total = sum((Decimal(spend(m)["amount"]) for m in metrics), Decimal(0))
    currency = next((spend(m)["currency"] for m in metrics if spend(m)["currency"]), "")
    print(f"total: spend {money({'amount': total, 'currency': currency})}, "
          f"taps {sum(count(m, 'taps') for m in metrics)}, "
          f"tap installs {sum(count(m, 'tapInstalls') for m in metrics)}")


def set_status(campaign, status):
    path = f"/v1/campaigns/{campaign}"
    call("PUT", path, {"status": status})
    now = call("GET", path)["result"]["status"]
    print(f"campaign {campaign}: {now}")
    if now != status:
        sys.exit(f"Asked for {status}, but the campaign is {now}.")


def main(argv):
    global TOKEN, ACCOUNT
    command, args = parse(argv)
    ACCOUNT = secret("APPLE_ADS_ACCOUNT_ID")
    TOKEN = token()
    if command == "report":
        report(args[0], args[1], args[2:])
    else:
        set_status(args[0], STATUSES[command])


if __name__ == "__main__":
    main(sys.argv[1:])
