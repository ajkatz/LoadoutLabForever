"""tools/inside.json: pieces whose source Wowhead's Forever lists name without a place (a chest, an urn, a
boss with no zone, a quest "inside") and that two loot addons put INSIDE a dungeon or raid - so the level
its door asks holds them back, and the place's own list has them.

  python -I tools/gen_inside.py <atlasloot.json> <dungeonjournal.json>

The two inputs are this project's own extracts ({ "items": { item id: [ { kind, place, who } ] } }) of the
loot tables of AtlasLoot Forever and of the Dungeon Journal addon by Exehn, as installed on this machine.
Facts only: which instance an item is found in. Written: { item id: zone id }, for a piece of Data/Gear.lua
that has no zone and is a named drop ("m"), a quest's reward ("q"), or a blue or better with no source
named ("w": a green with no source named is a world drop, whatever boss's list an addon shows it under).
"""
import collections, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
# an addon's name of a place -> the id of its area (Data/Gear.lua's zones); the rest go by the zones' own names
ALIASES = {
    "mount hyjal": 16597, "hyjal summit": 16597, "barrow deeps": 16871, "onyxias lair": 2159, "onyxia's lair": 2159,
    "lower blackrock spire": 1583, "upper blackrock spire": 1583, "sunken temple": 1477,
}


def main(atlas, journal):
    text = open(os.path.join(HERE, "..", "Data", "Gear.lua"), encoding="utf-8").read()
    at = text.index("zones = {")
    zones = {name.lower(): int(zone) for zone, name in re.findall(r'\[(\d+)\] = "([^"]*)"', text[at:text.index("\n    },", at)])}

    def zone_of(place):
        key = (place or "").lower()
        key = re.sub(r"\s+-\s+.*$", "", key)  # "Scarlet Monastery - Graveyard"
        base = key.split(": ")[0]            # "Dire Maul: East"
        return ALIASES.get(key) or zones.get(key) or ALIASES.get(base) or zones.get(base)

    found = collections.defaultdict(set)
    for path in (atlas, journal):
        items = json.load(open(path, encoding="utf-8"))
        for item, sources in (items.get("items", items)).items():
            for source in sources or []:
                if source.get("kind") in ("dungeon", "raid"):
                    zone = zone_of(source.get("place"))
                    if zone:
                        found[int(item)].add(zone)
    entries = re.findall(r'(?:"|;)(\d+),\d+,\d+,\d+,\d+,(\d+),\d+,\d+,([a-z]),\d+,(\d+),', text)
    out, counts, split = {}, collections.Counter(), 0
    for item, quality, kind, zone in entries:
        places = found.get(int(item))
        if zone != "0" or not places:
            continue
        if not (kind in ("m", "q") or (kind == "w" and int(quality) >= 3)):
            continue
        if len(places) > 1:
            split += 1  # the addons name two instances: no telling
            continue
        out[item] = next(iter(places))
        counts[kind] += 1
    body = {
        "about": [
            "Pieces whose source Wowhead's Forever lists name without a place, and the instance two loot addons find",
            "them in (AtlasLoot Forever; the Dungeon Journal addon by Exehn) - made by tools/gen_inside.py. { item id: zone id }.",
        ],
        "items": {item: out[item] for item in sorted(out, key=int)},
    }
    with open(os.path.join(HERE, "inside.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(body, fh, indent=0)
        fh.write("\n")
    print("inside an instance:", len(out), dict(counts), "| two instances named, left alone:", split)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
