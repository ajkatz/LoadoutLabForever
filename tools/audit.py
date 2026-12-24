"""After a game update: what changed in the game's own item table, and what that means for Data/Gear.lua.

    python tools/audit.py                 report, and keep a snapshot of this build under tools/snapshots
    python tools/audit.py --no-save       report only
    python tools/audit.py --cache <path>  another DBCache.bin (default: the Forever client's)

WHERE THE GAME'S ITEMS ARE. The client keeps every item row the server has pushed since the build shipped in
`_forever_/Cache/ADB/enUS/DBCache.bin` - every item that is new in Forever and every Classic item Forever
re-statted (about 8,000 rows; a Classic item Forever left alone is in the build's own table, not here). The
file is only read. Its layout (version 9): `XFTH`, version, build, then entries of a 32-byte header (`XFTH`,
region, push id, unique id, table hash, record id, size, status) and the row. status 1 = a row, anything
else = the server took the row out.

An ItemSparse row is 4 bytes, the item's texts (zero-terminated, the name first) and 302 bytes of numbers.
Of those this reads four, found by laying 6,840 rows beside Wowhead's (2026-12-19, build 71542): quality
(byte 300: all 6,840 agree), inventory type (299), level needed (298), item level (280, two bytes). Every
run checks the same thing again and stops when the numbers no longer line up - a new build can move them.

WHAT IT SAYS
  * since the last snapshot: pieces that are new, gone, or changed (name, quality, item level, slot);
  * in the game, not in the addon's list - by why gen_gear.py leaves them out, the new ones first;
  * in the list, but taken out of the game;
  * which Wowhead list pages hold ids the saved pages have never seen (read those again: tools/next.py).
A row here proves an item is in the game's files, not that it can be had: Season of Discovery leftovers and
unreleased raids' loot are rows too. What is obtainable is still Wowhead's word, the Dungeon Journal's, or
what was seen in game.
"""
import glob
import json
import os
import re
import struct
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
PAGES = os.path.join(HERE, "pages")
SNAPSHOTS = os.path.join(HERE, "snapshots")
GEAR = os.path.join(HERE, "..", "Data", "Gear.lua")
CACHE = r"C:\Program Files (x86)\World of Warcraft\_forever_\Cache\ADB\enUS\DBCache.bin"

ITEM_SPARSE = 0x919BE54E
NUMBERS = 302  # the fixed part at the end of a row
QUALITY, SLOT, NEED, LEVEL = 300, 299, 298, 280
WORN = {1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 22, 23, 25, 26, 28}
JUNK = re.compile(r"test|\bdnt\b|placeholder|deprecated|unused|^monster -|\[ph\]|^\d+ (green|epic|blue) ", re.I)


def read_cache(path):
    """-> build, {item id: {name, quality, slot, need, level}}, {ids the server took out}"""
    with open(path, "rb") as handle:
        data = handle.read()
    if data[:4] != b"XFTH":
        raise SystemExit("not a hotfix cache: " + path)
    version, build = struct.unpack_from("<II", data, 4)
    if version != 9:
        raise SystemExit("hotfix cache version %d: this reads version 9" % version)
    at = 12
    if data[at:at + 4] != b"XFTH":
        at += 32
    latest = {}
    while at + 32 <= len(data):
        if data[at:at + 4] != b"XFTH":
            raise SystemExit("the cache does not line up at byte %d" % at)
        _region, push, _unique, table, record, size, status = struct.unpack_from("<iiIIIIB", data, at + 4)
        if table == ITEM_SPARSE and (record not in latest or push >= latest[record][0]):
            latest[record] = (push, status, data[at + 32:at + 32 + size])
        at += 32 + size
    items, gone = {}, set()
    for record, (_push, status, row) in latest.items():
        if status != 1 or len(row) < NUMBERS + 5:
            gone.add(record)
            continue
        numbers = row[-NUMBERS:]
        name = row[4:-NUMBERS].split(b"\0")[0].decode("utf-8", "replace")
        items[record] = {"name": name, "quality": numbers[QUALITY], "slot": numbers[SLOT], "need": numbers[NEED],
                         "level": struct.unpack_from("<H", numbers, LEVEL)[0]}
    return build, items, gone


def read_pages():
    rows = {}
    for path in sorted(glob.glob(os.path.join(PAGES, "armor_*.json")) + glob.glob(os.path.join(PAGES, "weapons_*.json"))):
        with open(path, encoding="utf-8") as handle:
            for row in json.load(handle)["rows"]:
                rows[row["id"]] = row
    return rows


def read_listed():
    """{ item id: item level } of the pieces Data/Gear.lua holds"""
    with open(GEAR, encoding="utf-8") as handle:
        text = handle.read()
    slots = text[text.index("slots = {"):]
    return {int(entry.split(",")[0]): int(entry.split(",")[4])
            for block in re.findall(r'\[\d+\] = "([^"]*)"', slots) for entry in block.split(";") if entry}


def check_layout(items, pages):
    """the numbers must still be where they were: lay the rows beside Wowhead's"""
    both = [(items[i], pages[i]) for i in items if i in pages and pages[i].get("name")]
    if len(both) < 500:
        raise SystemExit("only %d rows to check the layout against: are tools/pages there?" % len(both))
    agree = Counter()
    for mine, theirs in both:
        agree["name"] += mine["name"] == theirs["name"]
        agree["quality"] += mine["quality"] == (theirs.get("quality") or 0)
        agree["slot"] += mine["slot"] == (theirs.get("slot") or 0)
    share = {key: agree[key] / float(len(both)) for key in ("name", "quality", "slot")}
    # (names: Wowhead's are older than a hotfix now and then; slots: it files a few apart)
    if share["quality"] < 0.99 or share["name"] < 0.9 or share["slot"] < 0.9:
        raise SystemExit("the item rows no longer line up with Wowhead's (%s): the layout moved, measure it again"
                         % ", ".join("%s %.0f%%" % (key, 100 * value) for key, value in sorted(share.items())))
    return len(both), share


def is_gear(item):
    return item["slot"] in WORN and item["quality"] >= 2


def why_out(row):
    """why gen_gear.py does not list a row of the pages (a rough twin of its own order of checks)"""
    if set(row.get("bonustrees") or []) - {6130}:
        return "random enchantment (listed when tools/db2 knows its tree and Wowhead names a source)"
    if (row.get("envChange") or {}).get("status") == "unconfirmed":
        return "Wowhead: not confirmed in Forever"
    if not row.get("source"):
        return "no source named"
    return "other (old rank gear, replaced, ...)"


def last_snapshot(build):
    found = []
    for path in glob.glob(os.path.join(SNAPSHOTS, "items_*.json")):
        number = int(re.search(r"items_(\d+)\.json$", path).group(1))
        if number != build:
            found.append((number, path))
    if not found:
        return None, None
    number, path = max(found)
    with open(path, encoding="utf-8") as handle:
        return number, json.load(handle)


def show(title, ids, items, limit=40):
    print("\n%s: %d" % (title, len(ids)))
    for item in sorted(ids, reverse=True)[:limit]:
        row = items.get(item) or {}
        print("    %6d  q%s ilvl %-3s need %-2s slot %-2s  %s" % (item, row.get("quality", "?"), row.get("level", "?"),
                                                               row.get("need", "?"), row.get("slot", "?"), row.get("name", "?")))
    if len(ids) > limit:
        print("    ... and %d more" % (len(ids) - limit))


def main(argv):
    cache = argv[argv.index("--cache") + 1] if "--cache" in argv else CACHE
    build, items, gone = read_cache(cache)
    pages = read_pages()
    listed = read_listed()
    compared, share = check_layout(items, pages)
    gear = {item: row for item, row in items.items() if is_gear(row)}
    print("Build %d: %d item rows pushed by the server (%d taken out), %d of them gear; the list holds %d pieces."
          % (build, len(items), len(gone), len(gear), len(listed)))
    print("Layout check: %d rows beside Wowhead's - quality %.1f%%, slot %.1f%%, name %.1f%% agree."
          % (compared, 100 * share["quality"], 100 * share["slot"], 100 * share["name"]))

    # 1. since the last snapshot
    before_build, before = last_snapshot(build)
    if before:
        old = {int(key): value for key, value in before["items"].items()}
        new = [item for item in gear if item not in old]
        lost = [item for item in old if item not in items and is_gear(old[item])]
        changed = [item for item in gear if item in old and any(old[item].get(key) != gear[item][key]
                                                              for key in ("name", "quality", "level", "slot"))]
        print("\nSINCE BUILD %d" % before_build)
        show("  new gear", new, items)
        show("  gear taken out", lost, old)
        show("  gear changed (name, quality, item level or slot)", changed, items)
    else:
        print("\nNo earlier snapshot: this one is the first to compare the next build with.")

    # 2. in the game, not in the list
    out = Counter()
    unseen = []
    for item, row in gear.items():
        if item in listed:
            continue
        if item not in pages:
            if not JUNK.search(row["name"]):
                unseen.append(item)
            out["not on the saved Wowhead pages" if not JUNK.search(row["name"]) else "a test item"] += 1
        else:
            out[why_out(pages[item])] += 1
    print("\nIN THE GAME'S TABLE, NOT IN THE LIST: %d" % sum(out.values()))
    for reason, count in out.most_common():
        print("    %5d  %s" % (count, reason))
    show("  never seen on a saved Wowhead page (new since the pages were read, or Wowhead has no page for them)", unseen, items, 80)

    # 3. in the list, taken out of the game
    show("IN THE LIST, TAKEN OUT OF THE GAME", [item for item in listed if item in gone], {i: {"name": pages.get(i, {}).get("name", "?")} for i in listed})

    # 4. item levels the list has wrong (the addon sorts and windows by them)
    drift = [item for item in listed if item in items and listed[item] != items[item]["level"]]
    print("\nIn the list with another item level than the game has now: %d%s"
          % (len(drift), drift and " - keep this snapshot, then run tools/gen_gear.py" or ""))

    # 5. pages to read again
    ranges = Counter()
    for item in unseen:
        # the narrowest saved page of its kind (Wowhead files shields, tomes and relics under armor)
        kind = "weapons" if items[item]["slot"] in (13, 15, 17, 21, 22, 25, 26) else "armor"
        best = None
        for path in glob.glob(os.path.join(PAGES, kind + "_*.json")):
            match = re.search(r"_(\d+)_(\d+)\.json$", path)
            low, high = int(match.group(1)), int(match.group(2))
            if low <= item <= high and (not best or high - low < best[0]):
                best = (high - low, os.path.basename(path))
        if best:
            ranges[best[1]] += 1
    if ranges:
        print("\nWowhead pages whose id range holds unseen pieces (read the smallest ranges again, one page per five minutes):")
        for name, count in sorted(ranges.items(), key=lambda pair: (-pair[1], pair[0])):
            print("    %4d  %s" % (count, name))

    if "--no-save" not in argv:
        os.makedirs(SNAPSHOTS, exist_ok=True)
        path = os.path.join(SNAPSHOTS, "items_%d.json" % build)
        with open(path, "w", encoding="utf-8") as handle:
            json.dump({"build": build, "items": {str(item): row for item, row in sorted(items.items())}, "gone": sorted(gone)},
                      handle, separators=(",", ":"))
        print("\nSnapshot kept: tools/snapshots/items_%d.json" % build)


if __name__ == "__main__":
    main(sys.argv[1:])
