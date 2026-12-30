#!/usr/bin/env python3
"""Counts per day how often the public pages are opened, without any personal data.

Runs once a night from /etc/cron.d/page-counts. It reads the access logs of Caddy, which are deleted after 14 days,
and keeps one line per day and site in page-counts/pages.tsv, so what stays are sums only. It looks at the time, the
method, the path, the status and the kind of an answer, never at the address of who asked. A browser counts unless it
calls itself headless, as those of our own tests do.

  opened      HTML pages that were served, those for search engines, our own checks and other programs included
  in_browser  pages that a browser ran, seen by a file that only the script of the page asks for

A day is written once it is over and the logs hold all of it. A run that was missed is made up for by the next one.

Environment overrides: PAGE_COUNTS_LOGS (folder of the logs), PAGE_COUNTS_FILE, PAGE_COUNTS_TODAY (YYYY-MM-DD, for tests)
"""

import collections
import datetime
import glob
import gzip
import json
import os
import pathlib
import sys

# What only the script of the page asks for. The shop asks for the cart on every page, also around the docs, and
# Speaker Simulator 5 for its PHP.
SITES = {
    "sdwa5.org": "/widgets/checkout/info",
    "3d.sdwa5.org": "/php/php.wasm",
}
HEAD = "day\tsite\topened\tin_browser\n"


def log_files(folder, site):
    """The logs of one site. While Caddy packs a file, both forms of it exist, and only the first one counts."""
    names = set(glob.glob(f"{glob.escape(folder)}/access-{site}.log") + glob.glob(f"{glob.escape(folder)}/access-{site}-*"))
    return sorted(name for name in names if name.removesuffix(".gz") == name or name.removesuffix(".gz") not in names)


def day_of(entry):
    return datetime.date.fromtimestamp(entry["ts"])


def kind_of(entry, script_file):
    """Which of the two counts a request belongs to, if any."""
    request = entry["request"]
    if request["method"] != "GET" or entry["status"] not in (200, 204, 304):
        return None
    path = request["uri"].split("?")[0]
    if path.endswith(script_file):
        return "in_browser"
    if "/widgets/" in path or entry["status"] == 204:
        return None
    # An answer "not modified" names no kind, so there the path has to tell.
    served = "".join(entry.get("resp_headers", {}).get("Content-Type", []))
    is_page = served.startswith("text/html") if served else path.endswith(("/", ".html"))
    return "opened" if is_page else None


def count(folder, site):
    """The first day in the logs of a site, and its counts per day."""
    first = None
    counts = collections.defaultdict(collections.Counter)
    for name in log_files(folder, site):
        with (gzip.open if name.endswith(".gz") else open)(name, "rt", errors="replace") as lines:
            for line in lines:
                try:
                    entry = json.loads(line)
                    day, kind = day_of(entry), kind_of(entry, SITES[site])
                except (ValueError, KeyError, TypeError):
                    continue  # A line that is still being written, or one that is not about a request.
                first = min(first or day, day)
                if kind and "HeadlessChrome" not in line:
                    counts[day][kind] += 1
    return first, counts


def main():
    folder = os.environ.get("PAGE_COUNTS_LOGS", "/var/log/caddy")
    kept = pathlib.Path(os.environ.get("PAGE_COUNTS_FILE", pathlib.Path(__file__).resolve().parents[1] / "page-counts/pages.tsv"))
    today = datetime.date.fromisoformat(os.environ.get("PAGE_COUNTS_TODAY", datetime.date.today().isoformat()))
    one_day = datetime.timedelta(days=1)

    text = kept.read_text() if kept.exists() else HEAD
    last = {}
    for line in text.splitlines()[1:]:
        day, site = line.split("\t")[:2]
        last[site] = datetime.date.fromisoformat(day)

    lines = []
    for site in SITES:
        first, counts = count(folder, site)
        if first is None:
            print(f"no log of {site} in {folder}", file=sys.stderr)
            continue
        # The first day in the logs began before them.
        day = max(first, last.get(site, first)) + one_day
        while day < today:
            lines.append(f"{day}\t{site}\t{counts[day]['opened']}\t{counts[day]['in_browser']}\n")
            day += one_day

    if lines:
        kept.parent.mkdir(mode=0o700, exist_ok=True)
        fresh = kept.with_suffix(".new")
        fresh.write_text(text + "".join(sorted(lines)))
        fresh.replace(kept)
    print(f"{len(lines)} new lines in {kept}")


if __name__ == "__main__":
    main()
