"""Data/Places.lua: Onyxia's Lair and the dungeons as targets - each place's zone and level range, each boss
fight's id (ENCOUNTER_START's), name, level and creature type.

  lua tools/dj_dump.lua "<...>/Interface/AddOns/ForeverDungeonJournal/Data" > dj.tsv
  python -I tools/gen_places.py dj.tsv "<...>/_forever_/Cache/WDB/enUS/creaturecache.wdb"

Facts only, from two places on this machine: the Dungeon Journal addon by Exehn (which bosses a dungeon
has, their levels, their fight ids, their npc ids) and the game's own creature cache (the type of every
creature the client was sent: proof, marked "g"). A type the cache does not hold comes from
tools/boss_types.json - Classic's, not checked on Forever, marked "c" - or is left out: that boss counts as
"Anything". A boss is a target only with a fight id (so its kills can be timed) and where it is no rare.
"""
import collections, json, os, struct, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TYPES = {1: "beast", 2: "dragonkin", 3: "demon", 4: "elemental", 5: "giant", 6: "undead", 7: "humanoid", 9: "mechanical"}
# a dungeon's area: the id its gear is listed under (Data/Gear.lua's zones) and AKForeverBiomes knows its place by
ZONES = {
    "Alcaz Prison": 16620, "Blackfathom Deeps": 719, "Blackmaw Hold": 16554, "Blackrock Depths": 1584, "City of Dalaran": 16544,
    "Dire Maul: East": 2557, "Dire Maul: North": 2557, "Dire Maul: West": 2557, "Excavation Site: Wetlands": 16732, "Gnomeregan": 721,
    "Hall of Thanes": 16919, "Krol'dok Stronghold": 16842, "Lower Blackrock Spire": 1583, "Maraudon": 2100, "Ragefire Chasm": 2437,
    "Razorfen Downs": 722, "Razorfen Kraul": 491, "Ruins of Lordaeron": 16611, "Scarlet Monastery: Armory": 796,
    "Scarlet Monastery: Cathedral": 796, "Scarlet Monastery: Graveyard": 796, "Scarlet Monastery: Library": 796, "Scholomance": 2057,
    "Shadowfang Keep": 209, "Shaper's Terrace": 16667, "Stratholme: Living": 2017, "Stratholme: Undead": 2017, "Sunken Temple": 1477,
    "The Deadmines": 1581, "The Drowned City": 16550, "The Stockade": 717, "Uldaman": 1337, "Upper Blackrock Spire": 1583,
    "Wailing Caverns": 718, "Zul'Farrak": 1176,
}
MORE_ZONES = {"City of Dalaran": [16560]}  # a second area its gear is listed under
# raids the Dungeon Journal has no boss list for: (name, zone, [(fight id, boss, level, npc id)])
RAIDS = [("Onyxia's Lair", 2159, [(1084, "Onyxia", 63, 10184)])]


def cache_types(path):
    data = open(path, "rb").read()
    pos, found = 24, {}
    while pos + 8 <= len(data):
        cid, length = struct.unpack_from("<II", data, pos)
        pos += 8
        if cid == 0 and length == 0:
            break
        body = data[pos:pos + length]
        pos += length
        end = body.find(b"\0", 15)
        if end < 0 or end + 14 > len(body):
            continue
        found[cid] = TYPES.get(body[end + 1 + 12])
    return found


# The level a dungeon's door asks - Classic's, as the community's lists have them (they do not all agree, and
# none is checked on Forever, whose own finder tells no door). A dungeon not here (Forever's new ones) has no
# door in the list: the addon then takes where its level range starts. By the name before a wing's ": ".
DOORS = {
    "Ragefire Chasm": 8, "Wailing Caverns": 10, "The Deadmines": 10, "Shadowfang Keep": 14, "Blackfathom Deeps": 15,
    "The Stockade": 15, "Razorfen Kraul": 17, "Gnomeregan": 19, "Scarlet Monastery": 21, "Razorfen Downs": 25,
    "Uldaman": 30, "Maraudon": 30, "Zul'Farrak": 35, "Sunken Temple": 35, "Blackrock Depths": 40,
    "Lower Blackrock Spire": 45, "Upper Blackrock Spire": 45, "Dire Maul": 45, "Scholomance": 45, "Stratholme": 45,
}


def lua(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main(tsv, cache):
    rows = [line.rstrip("\n").split("\t") for line in open(tsv, encoding="utf-8")]
    proven = cache_types(cache)
    classic = json.load(open(os.path.join(HERE, "boss_types.json"), encoding="utf-8"))
    levels = {(r[1], r[2]): r[3] for r in rows if r[0] == "L"}
    fights = collections.defaultdict(list)
    for r in rows:
        if r[0] == "E":
            fights[(r[2], r[3])].append(int(r[1]))
    ranges = {r[1]: r[2] for r in rows if r[0] == "D"}
    places, counts = [], collections.Counter()

    def boss_line(place, name, ids, level, npc):
        kind, source = proven.get(npc), "g"
        if not kind:
            kind, source = classic.get(place, {}).get(name), "c"
        counts[source if kind else "none"] += 1
        low = str(level).split("-")[-1]  # "52-53": the higher one
        parts = [str(ids[0]), lua(name), low if low.isdigit() else "false", lua(kind) if kind else "false", lua(source) if kind else "false"]
        if len(ids) > 1:
            parts.append("{ " + ", ".join(str(i) for i in ids[1:]) + " }")
        return "{ " + ", ".join(parts) + " }"

    for name, zone, bosses in RAIDS:
        places.append((0, 'kind = "raid", name = %s, zone = %d' % (lua(name), zone), [boss_line(name, b, [i], lv, npc) for i, b, lv, npc in bosses]))
    seen = set()
    for r in rows:
        if r[0] != "B" or r[1] not in ZONES:
            continue
        ids = sorted(fights.get((r[1], r[2]), []))
        if not ids or r[4] == "true":
            continue
        if r[1] not in seen:
            seen.add(r[1])
            lo, _, hi = ranges.get(r[1], "").partition("-")
            wing = r[1].split(": ")[1].lower() if ": " in r[1] and list(ZONES.values()).count(ZONES[r[1]]) > 1 else None
            if r[1] in ("Lower Blackrock Spire", "Upper Blackrock Spire"):
                wing = r[1].split(" ")[0].lower()
            head = 'kind = "dungeon", name = %s, zone = %d, levels = { %s, %s }' % (lua(r[1]), ZONES[r[1]], lo or "false", hi or lo or "false")
            door = DOORS.get(r[1].split(": ")[0])
            if door:
                head += ", door = %d" % door
            if wing:
                head += ", wing = %s" % lua(wing)
            if r[1] in MORE_ZONES:
                head += ", zones = { " + ", ".join(str(z) for z in MORE_ZONES[r[1]]) + " }"
            places.append((int(lo) if lo.isdigit() else 99, head, []))
        npc = int(r[3]) if r[3].isdigit() else None
        places[-1][2].append(boss_line(r[1], r[2], ids, levels.get((r[1], r[2]), ""), npc)) if places[-1][1].find(lua(r[1])) >= 0 else None
    # the bosses of a dungeon are not always in one run of rows: gather by name
    merged, order = {}, []
    for rank, head, bosses in places:
        if head not in merged:
            merged[head] = (rank, bosses)
            order.append(head)
    order.sort(key=lambda h: (0 if 'kind = "raid"' in h else 1, merged[h][0]))
    out = ["-- Generated by tools/gen_places.py - do not edit by hand.",
           "-- Onyxia's Lair and the dungeons as targets: a place's area and level range; a boss fight's id, name,",
           "-- level, creature type and where the type comes from (\"g\": the game's own creature cache, \"c\": Classic's,",
           "-- not checked on Forever; false: not known - the boss counts as \"Anything\"), then its other fight ids.",
           "-- Which bosses a dungeon has, their levels and fight ids: the Dungeon Journal addon by Exehn.",
           "local _, ns = ...", "", "ns.PlaceData = {", "    places = {"]
    total = 0
    for head in order:
        bosses = merged[head][1]
        if not bosses:
            continue
        out.append("        { " + head + ", bosses = {")
        for line in bosses:
            out.append("            " + line + ",")
            total += 1
        out.append("        } },")
    out += ["    },", "}", ""]
    open(os.path.join(HERE, "..", "Data", "Places.lua"), "w", encoding="utf-8", newline="\n").write("\n".join(out))
    print("places", len([h for h in order if merged[h][1]]), "bosses", total, dict(counts))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
