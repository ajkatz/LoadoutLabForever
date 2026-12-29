"""Writes Data/Consumes.lua: the game's consumables that may give a lasting bonus, and where each comes from.

    python tools/gen_consumes.py

In: tools/pages/consumables_*.json (Wowhead's Forever list of consumables, read in
the browser - see tools/next.py), tools/pages/zones.json for zone names.

Out: one string of entries "id,kind of consumable,level needed,side,classes,
source kind,name,zone" joined by ';' - `name` points into the names list (who
sells or drops it, the quest, the profession), `zone` into the zones table.

WHAT A CONSUMABLE GIVES IS NOT HERE: the list's own numbers are patchy (an
elixir's Agility without its crit, no food buff at all), so the addon asks the
game for each one's "Use:" line and reads that (Consumes.lua).

Kept, by Wowhead's kind of consumable:
  elixirs (2), flasks (3), scrolls (4), food and drink (5), oils and stones for
  a weapon (-3, written 9): every one that names a source;
  potions (1), explosives and the like (0), "other" (8): only where the list
  shows a number of its own (a Juju, a rum) - the rest are mana potions,
  bandage-likes and tools.
Left out: permanent enchants and armor kits (6), bandages (7), what names no
source, what Wowhead marks "unconfirmed".

BEHIND A CLOSED RAID (the user, 2026-12-19: "suggesting brilliant mana oil (Not
in game yet - zg itme)"). The row says "crafted" and no more; that its formula is
sold for Zandalar Tribe standing, which Zul'Gurub alone gives, is AKForeverRecipes'
knowledge (every way to the recipe "unreleased" for both sides - Lookup.Sources).
CLOSED_RECIPES names them; they go into the list's `behind` table, as gear's do,
and the addon leaves them out for as long as that raid is in Upgrades.CLOSED.
How the list was made: every crafted consumable here looked up in AKForeverRecipes'
tables, 2026-12-19 - five, all Zandalar Tribe. To be done again after a refresh.
"""
import glob
import json
import os
import re
from collections import Counter

import gen_gear

HERE = os.path.dirname(os.path.abspath(__file__))
PAGES = os.path.join(HERE, "pages")
OUT = os.path.join(HERE, "..", "Data", "Consumes.lua")

ZG, AQ = 1977, 3428
CLOSED_RECIPES = {
    20002: ZG,  # Greater Dreamless Sleep Potion
    20004: ZG,  # Major Troll's Blood Elixir
    20007: ZG,  # Mageblood Elixir
    20748: ZG,  # Brilliant Mana Oil
    20749: ZG,  # Brilliant Wizard Oil
    # Dirge's Kickin' Chimaerok Chops (the user, 2026-12-28: "suggesting dirge's kickin chmaerok chops for pvp
    # which aren't in game i dont think"): its recipe is a quest's reward, and Questie's list for Forever
    # (Database/Corrections/ContentPhases/Forever.lua) has that chain - quests 8584 to 8587 - as not available
    # yet, in its Ahn'Qiraj section. Wowhead files the food under Tanaris, where the quest is handed in.
    21023: AQ,
}
# The mana potions: no number of their own in the list, but the model counts the best one you can drink
# (Consumes.ManaPotion reads what it restores off the item). Not the battleground's nor a quest's copies.
MANA_POTION = re.compile(r"^(Minor |Lesser |Greater |Superior |Major )?Mana Potion$")
# the healing potions of the plain line (the user, 2026-12-23: "can we also include appropriate level healing
# potions in supplies"): the addon shows the strongest one your level can drink. Not a battleground's own
# draught, not the "Discolored" ones - what those do beside healing is not known here.
HEALING_POTION = re.compile(r"^(Minor |Lesser |Greater |Superior |Major )?Healing Potion$")
# NOT ON WOWHEAD'S LIST OF CONSUMABLES, AND USED ALL THE SAME. Forever's public logs (forever.warcraftlogs.com,
# read through its API on 2026-12-27: 472 top kills of eight specs) show these cast or on the player, and
# Wowhead's Forever list of consumables has no row for them. Classic's item ids; what each gives is read in
# game like every other, and an id the game does not know is simply never shown.
#   (item, Wowhead's kind of consumable, source kind): 1 = potion-like (the model's mana), 8 = other;
#   "o" = no source known here ("Other").
EXTRA = [
    (12662, 1, "o"),  # Demonic Rune: its spell 16666 cast in 13% of the kills
    (20520, 1, "o"),  # Dark Rune: its spell 27869 cast in 28%
    (12451, 8, "o"),  # Juju Power: buff 16323 in 23% (68% of feral druids, 52% of enhancement shamans)
    (12460, 8, "o"),  # Juju Might: buff 16329 in 25% (70% of marksmanship hunters)
]
ALWAYS = {2, 3, 4, 5, -3}
WITH_A_NUMBER = {0, 1, 8}
# the fields of a list row that are not a number the consumable gives
META = {"classs", "displayName", "id", "level", "name", "quality", "slot", "subclass", "envChange", "firstseenpatch",
        "itemSquishEraId", "popularity", "flags2", "reqlevel", "sellprice", "source", "sourcemore", "cooldown", "avgbuyout",
        "namedesc", "reqskillrank", "reqskill", "buyprice", "maxcount", "reqclass", "classes", "subsubclass", "modelviewer",
        "side", "sheathtype", "slotbak", "reqrep", "reqfaction", "nslots", "dura", "avgmoney", "reqrace", "races", "reqspell",
        "dmgrange"}


def main():
    zones = gen_gear.load_zones()
    rows = {}
    pages = sorted(glob.glob(os.path.join(PAGES, "consumables_*.json")))
    for path in pages:
        with open(path, encoding="utf-8") as fh:
            for row in json.load(fh)["rows"]:
                rows[row["id"]] = row
    names, name_at, used_zones, entries = [], {}, {}, []
    left, kinds = Counter(), Counter()
    for item in sorted(rows):
        row = rows[item]
        sub = row.get("subclass")
        if (row.get("envChange") or {}).get("status") == "unconfirmed":
            left["not confirmed in Forever"] += 1
            continue
        if sub not in ALWAYS and sub not in WITH_A_NUMBER:
            left["not a kind that lasts (enchants, bandages, tools)"] += 1
            continue
        if sub in WITH_A_NUMBER and not any(key not in META for key in row) and not (sub == 1 and (MANA_POTION.match(row.get("name") or "") or HEALING_POTION.match(row.get("name") or ""))):
            left["a potion or other thing with no number of its own"] += 1
            continue
        found = gen_gear.kind_of(row, zones)
        if not found:
            left["no source"] += 1
            continue
        kind, name, zone, _ = found
        if name and name not in name_at:
            names.append(name)
            name_at[name] = len(names)
        if zone:
            used_zones[zone] = zones.get(zone, ("", ""))[0]
        entries.append("%d,%d,%d,%d,%d,%s,%d,%d" % (
            item, 9 if sub == -3 else sub, row.get("reqlevel") or 0, row.get("side") or 0, row.get("reqclass") or 0,
            kind, name_at.get(name, 0), zone))
        kinds[sub] += 1
    listed = {int(entry.split(",")[0]) for entry in entries}
    for item, sub, kind in EXTRA:
        if item not in listed:
            entries.append("%d,%d,0,0,0,%s,0,0" % (item, sub, kind))
            kinds[sub] += 1
    entries.sort(key=lambda entry: int(entry.split(",")[0]))

    def quoted(text):
        return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'

    out = [
        "-- Generated by tools/gen_consumes.py from Wowhead's Forever list of consumables. Do not edit by hand.",
        "-- %d consumables from %d list pages; left out: %s." % (
            len(entries), len(pages), ", ".join("%d %s" % (count, why) for why, count in sorted(left.items())) or "none"),
        "-- %d of them are not on that list: seen in use in Forever's public logs (the generator's EXTRA)." % len(EXTRA),
        "local _, ns = ...",
        "",
        "ns.ConsumeData = {",
        "    count = %d," % len(entries),
        "    names = {",
    ]
    for name in names:
        out.append("        %s," % quoted(name))
    out.append("    },")
    out.append("    zones = {")
    for zone in sorted(used_zones):
        if used_zones[zone]:
            out.append("        [%d] = %s," % (zone, quoted(used_zones[zone])))
    out.append("    },")
    kept = {int(entry.split(",")[0]) for entry in entries}
    waits = {}
    for item, raid in sorted(CLOSED_RECIPES.items()):
        if item in kept:
            waits.setdefault(raid, []).append(item)
    out.append("    -- what waits for a raid that is not open: [the raid's zone] = \"ids\"")
    out.append("    behind = {")
    for raid in sorted(waits):
        out.append("        [%d] = %s," % (raid, quoted(",".join(str(item) for item in waits[raid]))))
    out.append("    },")
    out.append("    -- \"id,kind of consumable,level needed,side,classes,source kind,name,zone;...\"")
    out.append("    items = %s," % quoted(";".join(entries)))
    out.append("}")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out) + "\n")
    print(len(rows), "rows read from", len(pages), "pages")
    print("kept", len(entries), dict(kinds))
    print("left out", dict(left))
    print("behind a closed raid", {raid: len(items) for raid, items in waits.items()})
    print("bytes", os.path.getsize(OUT))


if __name__ == "__main__":
    main()
