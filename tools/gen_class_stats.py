"""Data/ClassStats.lua: what a BUILT character of a class, race and level starts from (Built.lua) - the five
attributes, the class's base health and base mana at every level from 1 to 60, each race's offsets, and
which race can be which class.

Where each part is from:
  * LEVEL 60 attributes and base health, the race offsets, the racial per cents and which race can be
    which class: WoWSims Forever (sim/core/base_stats.go, racials.go, character_constants.go) - measured
    on WoW: Forever. Kept by hand below (FOREVER_60, RACES, CAN_BE), read 2026-12-28.
  * LEVELS 1 TO 59, and base mana at every level: Classic's, as the open-source server project cmangos
    records them (mangos-classic, sql/base/mangos.sql: player_levelstats, player_classlevelstats). The
    game files carry no such table, and nobody has measured Forever under level 60: NOT CHECKED ON FOREVER.
    That file gives a row per race and class with the race's offset (and a human's Spirit, a gnome's
    Intellect per cent) already in it; the class's own row is worked back out of it here, every race of
    a class has to agree on it, and only that class row is kept.
  * Where Forever's level 60 differs from Classic's (the shaman's Strength, Agility and Intellect; a
    priest's and a mage's base health), the lower levels are moved with it: an attribute by the same
    points (never under Classic's level 1), base health by the same share. An assumption.

  * THE RULES of a class (RULES below, kept by hand): what a point of Strength, Agility and Intellect
    gives. Attack power by level and stat: Classic's formulas (they give WoWSims Forever's level 60 flats).
    Crit per Agility, spell crit per Intellect: the game's own tables - level 60 from WoWSims Forever,
    levels 25, 40 and 50 from WoWSims' Season of Discovery sim (sim/core/base_stats.go: Classic's tables;
    its level 60 column is Forever's to the digit). Between two of them the POINTS FOR ONE PER CENT run
    in a straight line, and under 25 the 25-40 line runs on (the user's level 21 hunter, 2026-12-27:
    0.0633 crit a point of Agility, 0.0389 spell crit a point of Intellect - that line gives 0.0633 and
    0.0398). Base crit, base dodge, mana at 60: WoWSims Forever. Weapon kinds, the level mail and plate
    open at, the level two weapons open at: Classic's - NOT CHECKED ON FOREVER (a shaman's two-handed
    axes and maces are a talent's in Classic and are listed).
  * A race's side: the eight old races as ever; the two Skyborne by where WoWSims Forever lists them
    (High Order with the Alliance's, Windshaper with the Horde's) - an assumption.

    python tools/gen_class_stats.py <path to mangos.sql>
"""
import re, sys, os

CLASS_IDS = {1: "WARRIOR", 2: "PALADIN", 3: "HUNTER", 4: "ROGUE", 5: "PRIEST", 7: "SHAMAN", 8: "MAGE", 9: "WARLOCK", 11: "DRUID"}
ORDER = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"]
# the file's race ids -> our keys
RACE_IDS = {1: "Human", 2: "Orc", 3: "Dwarf", 4: "NightElf", 5: "Undead", 6: "Tauren", 7: "Gnome", 8: "Troll"}
# WoWSims Forever, RaceOffsets: str, agi, sta, int, spi. `percent`: racials that multiply a stat.
# (key, name, offsets, racial per cents, side: 1 Alliance, 2 Horde, the game's own token for the race)
RACES = [
    ("Human", "Human", (0, 0, 0, 0, 0), {"spi": 10, "crit": 1}, 1, "Human"),
    ("Dwarf", "Dwarf", (2, -4, 3, -1, -1), {}, 1, "Dwarf"),
    ("NightElf", "Night Elf", (-3, 5, -1, 0, 0), {"dodge": 1}, 1, "NightElf"),
    ("Gnome", "Gnome", (-5, 3, -1, 3, 0), {"mana": 5}, 1, "Gnome"),  # Expansive Mind: mana for priest, mage, warlock
    ("HighOrderSkyborne", "High Order Skyborne", (-3, 4, -1, 4, -3), {}, 1, ""),
    ("Orc", "Orc", (3, -3, 2, -3, 3), {}, 2, "Orc"),
    ("Undead", "Undead", (-1, -2, 1, -2, 5), {}, 2, "Scourge"),
    ("Tauren", "Tauren", (5, -5, 2, -5, 2), {"health": 5}, 2, "Tauren"),
    ("Troll", "Troll", (1, 2, 1, -4, 1), {}, 2, "Troll"),
    ("WindshaperSkyborne", "Windshaper Skyborne", (-4, 3, 0, -1, 3), {}, 2, ""),
]
GNOME_MANA = ["PRIEST", "MAGE", "WARLOCK"]
# WoWSims Forever, ClassRaceCapabilities
CAN_BE = {
    "WARRIOR": ["Human", "Dwarf", "NightElf", "Gnome", "HighOrderSkyborne", "Orc", "Undead", "Tauren", "Troll", "WindshaperSkyborne"],
    "PALADIN": ["Human", "Dwarf", "Undead"],
    "HUNTER": ["Human", "Dwarf", "NightElf", "HighOrderSkyborne", "Orc", "Tauren", "Troll", "WindshaperSkyborne"],
    "ROGUE": ["Human", "Dwarf", "NightElf", "Gnome", "HighOrderSkyborne", "Orc", "Undead", "Troll", "WindshaperSkyborne"],
    "PRIEST": ["Human", "Dwarf", "NightElf", "Gnome", "Undead", "Troll"],
    "SHAMAN": ["Dwarf", "Orc", "Tauren", "Troll", "WindshaperSkyborne"],
    "MAGE": ["Human", "Gnome", "HighOrderSkyborne", "Orc", "Undead", "Troll"],
    "WARLOCK": ["Human", "Gnome", "Orc", "Undead", "Troll"],
    "DRUID": ["NightElf", "HighOrderSkyborne", "Tauren", "WindshaperSkyborne"],
}
# WoWSims Forever, ClassBaseStats and ExtraClassBaseStats at level 60: str, agi, sta, int, spi, base health, base mana
FOREVER_60 = {
    "WARRIOR": (120, 80, 110, 30, 45, 1689, 0), "PALADIN": (105, 65, 100, 70, 75, 1381, 1512),
    "HUNTER": (55, 125, 90, 65, 70, 1467, 1720), "ROGUE": (80, 130, 75, 35, 50, 1523, 0),
    "PRIEST": (35, 40, 50, 120, 125, 1397, 1376), "SHAMAN": (88, 52, 95, 87, 100, 1280, 1520),
    "MAGE": (30, 35, 45, 125, 120, 1370, 1213), "WARLOCK": (45, 50, 65, 110, 115, 1414, 1373),
    "DRUID": (65, 60, 70, 100, 110, 1483, 1244),
}
# The item subclasses of a weapon (the game's): what each class can train (Classic's).
AX1, AX2, BOW, GUN, MACE1, MACE2, POLE, SW1, SW2, STAFF, FIST, DAGGER, THROWN, XBOW, WAND = 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18, 19
# per class: ap = (a level, flat, a point of Strength, of Agility); rap = (a level, flat, a point of Agility) or None;
# power; crit, spellCrit, dodge: the class's base per cents; parry, block: per cents as the sheet shows them;
# critAgi, critInt: per cent a point at levels 25, 40, 50, 60; dodgeTwice: dodge a point of Agility is twice the
# crit; weapons; dual: the level two weapons open at.
RULES = {
    "WARRIOR": dict(ap=(3, -20, 2, 0), rap=(1, -10, 1), power="rage", crit=0, spellCrit=0, dodge=0, parry=5, block=5,
                    critAgi=(0.1111, 0.0758, 0.0610, 0.0500), critInt=(0, 0, 0, 0),
                    weapons=(AX1, AX2, BOW, GUN, MACE1, MACE2, POLE, SW1, SW2, STAFF, FIST, DAGGER, THROWN, XBOW), dual=20),
    "PALADIN": dict(ap=(3, -20, 2, 0), rap=None, power="mana", crit=0.7, spellCrit=3.5, dodge=0.7, parry=5, block=5,
                    critAgi=(0.1075, 0.0741, 0.0606, 0.0506), critInt=(0.0357, 0.0246, 0.0200, 0.0167),
                    weapons=(AX1, AX2, MACE1, MACE2, POLE, SW1, SW2)),
    "HUNTER": dict(ap=(2, -20, 1, 1), rap=(2, -10, 2), power="mana", crit=0, spellCrit=3.6, dodge=0, parry=5, block=0,
                   critAgi=(0.0515, 0.0303, 0.0234, 0.0189), critInt=(0.0350, 0.0241, 0.0197, 0.0165), dodgeTwice=True,
                   weapons=(AX1, AX2, BOW, GUN, POLE, SW1, SW2, STAFF, FIST, DAGGER, THROWN, XBOW), dual=20),
    "ROGUE": dict(ap=(2, -20, 1, 1), rap=(1, -10, 1), power="energy", crit=0, spellCrit=0, dodge=0, parry=5, block=0,
                  critAgi=(0.0952, 0.0556, 0.0427, 0.0345), critInt=(0, 0, 0, 0), dodgeTwice=True,
                  weapons=(BOW, GUN, MACE1, SW1, FIST, DAGGER, THROWN, XBOW), dual=10),
    "PRIEST": dict(ap=(0, -10, 1, 0), rap=None, power="mana", crit=3.0, spellCrit=0.8, dodge=3.0, parry=0, block=0,
                   critAgi=(0.0769, 0.0645, 0.0571, 0.0500), critInt=(0.0457, 0.0269, 0.0208, 0.0168),
                   weapons=(MACE1, STAFF, DAGGER, WAND)),
    "SHAMAN": dict(ap=(2, -20, 2, 0), rap=None, power="mana", crit=1.7, spellCrit=2.3, dodge=1.7, parry=5, block=5,
                   critAgi=(0.0971, 0.0717, 0.0600, 0.0508), critInt=(0.0422, 0.0262, 0.0208, 0.0169),
                   weapons=(AX1, AX2, MACE1, MACE2, STAFF, FIST, DAGGER)),
    "MAGE": dict(ap=(0, -10, 1, 0), rap=None, power="mana", crit=3.2, spellCrit=0.2, dodge=3.2, parry=0, block=0,
                 critAgi=(0.0720, 0.0621, 0.0563, 0.0514), critInt=(0.0475, 0.0276, 0.0211, 0.0168),
                 weapons=(SW1, STAFF, DAGGER, WAND)),
    "WARLOCK": dict(ap=(0, -10, 1, 0), rap=None, power="mana", crit=2.0, spellCrit=1.7, dodge=2.0, parry=0, block=0,
                    critAgi=(0.0909, 0.0698, 0.0588, 0.0500), critInt=(0.0429, 0.0262, 0.0204, 0.0165),
                    weapons=(SW1, STAFF, DAGGER, WAND)),
    "DRUID": dict(ap=(0, -20, 2, 0), rap=None, power="mana", crit=0.9, spellCrit=1.8, dodge=0.9, parry=0, block=0,
                  critAgi=(0.1025, 0.0719, 0.0594, 0.0500), critInt=(0.0427, 0.0260, 0.0205, 0.0167),
                  weapons=(MACE1, MACE2, STAFF, FIST, DAGGER)),
}
# armor a class wears only from a level on (the item subclass: 3 mail, 4 plate) - Classic's
ARMOR_FROM = {3: {"HUNTER": 40, "SHAMAN": 40}, 4: {"WARRIOR": 40, "PALADIN": 40}}
STATS = ("str", "agi", "sta", "int", "spi")


def rows(sql, table):
    start = sql.index("INSERT INTO `%s` VALUES" % table)
    end = sql.index(";", start)
    return [tuple(int(x) for x in found.split(",")) for found in re.findall(r"\(([\d, ]+)\)", sql[start:end])]


def classic(sql):
    """{class: [(str, agi, sta, int, spi, health, mana) for level 1..60]}, and what did not agree."""
    offsets = {race[0]: race[2] for race in RACES}
    by, odd = {}, []
    for race, cls, level, *stats in rows(sql, "player_levelstats"):
        by.setdefault((CLASS_IDS[cls], level), {})[RACE_IDS[race]] = stats
    base = {(CLASS_IDS[cls], level): (hp, mana) for cls, level, hp, mana in rows(sql, "player_classlevelstats")}
    out = {}
    for cls in ORDER:
        out[cls] = []
        for level in range(1, 61):
            row = []
            for at in range(5):
                votes = {}
                for race, stats in by[(cls, level)].items():
                    if (race == "Human" and at == 4) or (race == "Gnome" and at == 3):
                        continue  # that file has the racial per cent in these two
                    value = stats[at] - offsets[race][at]
                    votes[value] = votes.get(value, 0) + 1
                assert votes, (cls, level, at)
                best = max(votes, key=lambda v: (votes[v], -v))
                if len(votes) > 1:
                    odd.append((cls, level, STATS[at], dict(votes)))
                row.append(best)
            out[cls].append(tuple(row) + base[(cls, level)])
    return out, odd


def forever(table):
    """Classic's rows moved so that level 60 is what was measured on Forever. Returns the rows and what moved."""
    moved, out = [], {}
    for cls in ORDER:
        was, now = table[cls][59], FOREVER_60[cls]
        delta = [now[at] - was[at] for at in range(5)]
        share = now[5] / was[5]
        mana = now[6] / was[6] if was[6] else 1
        if any(delta) or now[5] != was[5] or now[6] != was[6]:
            moved.append((cls, tuple(delta), now[5] - was[5], now[6] - was[6]))
        first = table[cls][0]
        rows_out = []
        for level, row in enumerate(table[cls], 1):
            stats = [max(first[at] if delta[at] < 0 else 0, row[at] + delta[at]) for at in range(5)]
            rows_out.append(tuple(stats) + (int(round(row[5] * share)), int(round(row[6] * mana))))
        rows_out[59] = now
        out[cls] = rows_out
    return out, moved


def lua(table, moved):
    out = ["-- Generated by tools/gen_class_stats.py. Do not edit by hand.",
           "-- What a built character starts from (Built.lua): per class and level the five attributes before the",
           "-- race, the class's base health and base mana; each race's offsets; which race can be which class.",
           "-- LEVEL 60, the races and who can be what: WoWSims Forever (measured on WoW: Forever), read 2026-12-28.",
           "-- LEVELS 1-59 and base mana: Classic's, as cmangos' mangos-classic records them (the class rows worked",
           "-- back out of its race rows) - NOT CHECKED ON FOREVER. Moved to meet Forever's level 60: "
           + "; ".join("%s %s" % (cls.lower(), " ".join(["%s %+d" % (STATS[at], d) for at, d in enumerate(delta) if d]
                                                         + (["base health %+d" % hp] if hp else [])
                                                         + (["base mana %+d" % mp] if mp else []))) for cls, delta, hp, mp in moved) + ".",
           "-- (The user, 2026-12-28: \"can i make it so i can view myself as another class at a desired level?\";",
           "--  \"Read the table\".)",
           "local _, ns = ...", "", "ns.ClassStats = {",
           "    -- [class] = \"str,agi,sta,int,spi,base health,base mana;...\" - level 1 first, sixty levels",
           "    levels = {"]
    for cls in ORDER:
        out.append('        %s = "%s",' % (cls, ";".join(",".join(str(v) for v in row) for row in table[cls])))
    out.append("    },")
    out.append("    -- a race: its name, what it adds to str, agi, sta, int, spi, the stats its racials raise by a per cent, the")
    out.append("    -- points they add to a chance (crit, dodge), its side (1 Alliance, 2 Horde) and the game's token for it")
    out.append("    races = {")
    for key, name, add, percent, side, token in RACES:
        points = {k: v for k, v in percent.items() if k in ("crit", "dodge")}  # added to a chance, not a share of a stat
        shares = {k: v for k, v in percent.items() if k not in points}
        out.append('        %s = { name = "%s", add = { %s }, percent = { %s }, points = { %s }, side = %d, token = "%s" },' % (
            key, name, ", ".join(str(v) for v in add), ", ".join("%s = %d" % kv for kv in sorted(shares.items())),
            ", ".join("%s = %d" % kv for kv in sorted(points.items())), side, token))
    out.append("    },")
    out.append("    -- a class's rules: attack power = a level * ap[1] + ap[2] + Strength * ap[3] + Agility * ap[4] (rap alike, by")
    out.append("    -- Agility); base per cents; crit a point of Agility and spell crit a point of Intellect at levels 25, 40, 50")
    out.append("    -- and 60; the weapon kinds it can train (the game's item subclasses); the level two weapons open at")
    out.append("    rules = {")
    for cls in ORDER:
        rule = RULES[cls]
        parts = ["ap = { %s }" % ", ".join(str(v) for v in rule["ap"])]
        if rule["rap"]:
            parts.append("rap = { %s }" % ", ".join(str(v) for v in rule["rap"]))
        parts.append('power = "%s"' % rule["power"])
        for key in ("crit", "spellCrit", "dodge", "parry", "block"):
            parts.append("%s = %s" % (key, rule[key]))
        parts.append("critAgi = { %s }" % ", ".join("%.4f" % v for v in rule["critAgi"]))
        parts.append("critInt = { %s }" % ", ".join("%.4f" % v for v in rule["critInt"]))
        if rule.get("dodgeTwice"):
            parts.append("dodgeTwice = true")
        parts.append("weapons = { %s }" % ", ".join("[%d] = true" % v for v in rule["weapons"]))
        if rule.get("dual"):
            parts.append("dual = %d" % rule["dual"])
        out.append("        %s = { %s }," % (cls, ", ".join(parts)))
    out.append("    },")
    out.append("    -- the levels the crit columns are of")
    out.append("    critLevels = { 25, 40, 50, 60 },")
    out.append("    -- armor a class wears only from a level on: [the item subclass] = { [class] = level }")
    out.append("    armorFrom = { %s }," % ", ".join("[%d] = { %s }" % (sub, ", ".join("%s = %d" % kv for kv in sorted(classes.items())))
                                                  for sub, classes in sorted(ARMOR_FROM.items())))
    out.append("    -- a gnome's Expansive Mind raises mana for these classes only")
    out.append("    gnomeMana = { %s }," % ", ".join("%s = true" % cls for cls in GNOME_MANA))
    out.append("    -- the races that can be the class on Forever")
    out.append("    canBe = {")
    for cls in ORDER:
        out.append('        %s = { %s },' % (cls, ", ".join('"%s"' % race for race in CAN_BE[cls])))
    out.append("    },")
    out.append("}")
    out.append("")
    return "\n".join(out)


def main():
    table, odd = classic(open(sys.argv[1], encoding="utf-8", errors="replace").read())
    wide = [o for o in odd if max(o[3]) - min(o[3]) > 2]
    print("cells where the races of a class disagree: %d of %d (the most common value is taken); by more than 2: %d %s" % (
        len(odd), 9 * 60 * 5, len(wide), wide[:6]))
    for cls in ORDER:
        print("classic 60 %-8s %s   forever %s" % (cls, table[cls][59], FOREVER_60[cls]))
    table, moved = forever(table)
    dips = 0
    for cls in ORDER:
        assert len(table[cls]) == 60, cls
        for at in range(7):
            column = [row[at] for row in table[cls]]
            assert all(value >= 0 for value in column), (cls, at)
            if at < 5:
                assert column == sorted(column), (cls, STATS[at], column)  # an attribute never falls with a level
            dips += sum(1 for a, b in zip(column, column[1:]) if b < a)  # (Classic's base health dips at a few levels)
    print("levels where base health or mana dips:", dips)
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Data", "ClassStats.lua")
    open(path, "w", encoding="utf-8", newline="\n").write(lua(table, moved))
    print("moved:", moved)
    print("%d classes, %d disagreements" % (len(table), len(odd)))


if __name__ == "__main__":
    main()
