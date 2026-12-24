"""Says which Wowhead list page to read next.

A list page shows at most 1,000 rows and says how many it found. A page that
found more is cut into smaller id ranges - by where the ids of its own 1,000
rows fall - and those are read instead. Everything is worked out from the pages
saved under tools/pages, so the fetch can stop and go on at any time.

    python tools/next.py            the next page: its name and address
    python tools/next.py --all      every page still to read
    python tools/next.py --found <name> <count>   note how many a saved page found
    python tools/next.py --accept <name>          take a capped page as it is
"""
import json
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PAGES = os.path.join(HERE, "pages")
ROOTS = [("armor", 1, 9999), ("armor", 10000, 24999), ("armor", 25000, 400000), ("weapons", 1, 400000),
         ("consumables", 1, 400000)]
SHORT_OK = 10
PER_PAGE = 600  # aimed at per page: well under the 1,000 shown, the ids of a capped page are a rough guide
BASE = "https://www.wowhead.com/forever/items/%s/quality:2:3:4:5?filter=151:151;2:4;%d:%d"
# consumables of every quality: food and most elixirs are white
BASES = {"consumables": "https://www.wowhead.com/forever/items/consumables?filter=151:151;2:4;%d:%d"}


def address(kind, lo, hi):
    if kind in BASES:
        return BASES[kind] % (lo, hi)
    return BASE % (kind, lo, hi)


def name_of(kind, lo, hi):
    return "%s_%d_%d" % (kind, lo, hi)


def load(name):
    path = os.path.join(PAGES, name + ".json")
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def children(kind, lo, hi, page):
    ids = sorted(row["id"] for row in page["rows"] if lo <= row["id"] <= hi)
    parts = max(2, int(math.ceil(page["found"] / float(PER_PAGE))))
    cuts = []
    for index in range(1, parts):
        cut = ids[int(len(ids) * index / parts)]
        if cut > lo and cut < hi and (not cuts or cut > cuts[-1]):
            cuts.append(cut)
    out, start = [], lo
    for cut in cuts:
        out.append((kind, start, cut))
        start = cut + 1
    out.append((kind, start, hi))
    return out


def pending(kind, lo, hi, out):
    page = load(name_of(kind, lo, hi))
    if page is None:
        out.append((kind, lo, hi))
        return
    found = page.get("found") or len(page["rows"])
    # a page a handful short of what it found is taken as it is: the rows left out are the ones the
    # site ranks last, and two more pages for them is ten minutes
    if found > len(page["rows"]) + SHORT_OK and not page.get("accept"):
        page["found"] = found
        for child in children(kind, lo, hi, page):
            pending(*child, out=out)


def main():
    if len(sys.argv) > 3 and sys.argv[1] == "--found":
        path = os.path.join(PAGES, sys.argv[2] + ".json")
        page = load(sys.argv[2])
        page["found"] = int(sys.argv[3])
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(page, fh, ensure_ascii=False, separators=(",", ":"))
    if len(sys.argv) > 2 and sys.argv[1] == "--accept":
        # take a capped page as it is (what it leaves out was judged not worth more pages)
        path = os.path.join(PAGES, sys.argv[2] + ".json")
        page = load(sys.argv[2])
        page["accept"] = True
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(page, fh, ensure_ascii=False, separators=(",", ":"))
    todo = []
    for root in ROOTS:
        pending(*root, out=todo)
    if not todo:
        print("done")
        return
    for kind, lo, hi in (todo if "--all" in sys.argv else todo[:1]):
        print(name_of(kind, lo, hi), address(kind, lo, hi))
    print(len(todo), "to read")


if __name__ == "__main__":
    main()
