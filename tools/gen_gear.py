"""Writes Data/Gear.lua: every piece of gear Wowhead's Forever lists name a source for.

    python tools/gen_gear.py

In: tools/pages/armor_*.json, weapons_*.json (list pages read in the browser,
see tools/next.py), tools/pages/zones.json when it is there (zone names and
which zone is a dungeon or a raid), tools/pages/quests_*.json when they are
there (what a quest asks: level, class, side - see load_quests), tools/db2/*.csv
when they are there (which random enchantments a piece rolls - see load_suffixes).

Out, per kind of slot, one string of entries "id,class,subclass,level needed,
item level,quality,side,classes,kind,name,zone,marks,level to get it,tree"
joined by ';' - the addon
cuts it up only when a slot's list is asked for. `name` points into the names
list (who drops it, the quest, the profession), `zone` into the zones table.

Only what the addon cannot ask the game for is kept: the game tells a piece's
stats, binding and picture itself once it is asked about the id.

A HIDDEN CLASS (the user, 2026-12-14: "it's offering me T0.5 gear from outside of my class - you
specifically can only get your in-class items with that. there are items with hidden class
requirements"): some pieces name no class on the item, yet only one class can get them, because the
quest that gives them is that class's. Two signs, both only for a piece whose one source is a quest:
  * the quest is filed under a class (Wowhead's quest category -81 Warrior, -82 Shaman, ...);
  * the piece belongs to a set that names no class while a set of the SAME NAME does (the nine dungeon
    sets of the second kind: "The Five Thunders" 519 has no class, its twin 1679 is the shaman's) -
    tools/pages/itemsets.json, Wowhead's item-set list (wowhead.com/forever/item-sets, one page).
Such a piece gets that class in its `classes` field, as if the item said so.

PVP GEAR (the user, 2026-12-15: "not seeing pvp gear in the list"). Forever's honor gear is the sets whose
names start with "Premier"; Wowhead's rows say little about them, so pvp() below words their source:
  * rare, level 55: Honor and a battleground's marks, no rank. These rows carry a bonus tree (6130) like the
    pieces with a random enchantment do, but their stats are fixed - all 240 were dropped for it once;
  * epic, level 60: the rare piece and a Premier Emboldened Seal, which needs a rank. Wowhead names no
    source for them at all;
  * weapons, shields, tomes: rank 14; cloaks rank 3, necklace rank 4, the Greater Insignia rank 2.
Ranks per slot: Blizzard's article (worldofwarcraft.blizzard.com/en-us/news/24303316), read 2026-12-15.
Prices: skill-capped.com's PvP gear guide (2026-11-29), the same as the Dungeon Journal addon has them.
Their side is not on the row either: the epic's name has the rank (Warlord's = Horde, Marshal's = Alliance)
and a class's rare set shares its cloth word with the epic one ("Linked", "Flatmail").
The OLD rank sets (Warlord's Mail Armor, High Warlord's Blade ... sold by the same officers on Wowhead) are
left out: no page on Forever names one, the Dungeon Journal lists none of the 282, and their item sets were
taken apart. An inference - not seen at the vendor.

BEHIND A CLOSED RAID (the user, 2026-12-16: "it is showing fang of korialstrasz as an available weapon").
Wowhead files a quest under the place it is handed in: the Fang's is in Silithus, and nothing on the row says
that it takes the Scepter of the Shifting Sands. CLOSED_QUESTS and CLOSED_ITEMS below name such pieces and the
raid they wait for; they are written into the list's `behind` table, and the addon leaves them out for as long
as that raid is in Upgrades.CLOSED - nothing to regenerate the day it opens. How the lists were made, 2026-12-16:
  * quests: every quest of the list that Questie's list for Forever has as not available yet (Questie/Database/
    Corrections/ContentPhases/Forever.lua; its sections name the raid);
  * rows with no quest named: the same quests' rewards, by their faction and place (Brood of Nozdormu; the Argent
    Dawn's armaments of battle, which need Naxxramas), Nefarian's head, Atiesh;
  * crafted: pieces whose every recipe source AKForeverRecipes marks as an unreleased raid's.

REPLACED (REPLACED in the counts): the old second dungeon set (22xxx, quests 8905-9022). Forever has its own
pieces of the same names (226xxx / 227xxx) and its own quests for them; Questie has the old quests as replaced.
Told by the set: one that names no class while its twin does. NAMED "SANCTIFIED": Season of Discovery's
Inquisition armor, item level 98, its effects taken off.

NO SOURCE ON WOWHEAD, YET IN THE GAME (the audit of 2026-12-19; the user: "a crux of this addon will be to
able to keep up with the items in game"): 681 rows name no source, and about 157 of them are Forever's main raid
gear - the Tier 1 class sets (a raid boss drops a class token, a class quest takes it), 43 Hyjal Summit drops, 12
rewards of The Watchers. tools/extra_sources.json has their source as two installed addons both have it, and is
read for a row that names none of its own.

THE GAME'S OWN ITEM LEVELS AND WHAT IT TOOK OUT. Wowhead's rows are older than the server's hotfixes: 439 listed
pieces had another item level than the game (65 on the page, 68 or 70 in game), 2 were taken out of the game.
tools/audit.py keeps a snapshot of the game's item table per build (tools/snapshots); the newest one gives the
item level of every piece it has, and a piece it says was taken out is left out.

AMMUNITION AND QUIVERS (the user, 2026-12-23: "is LL modeling the ammo slot for hunters?" - "Add both").
Wowhead's armor and weapon lists hold neither. tools/ammo.json names the ones that are in the game (see its
`about`); they are written as two more kinds of slot: 24 ammunition, 27 quivers and ammo pouches.

Left out: a piece no source is named for, a piece with a random enchantment
("of the Bear": the list has the bare piece, its stats come with the suffix),
and a piece Wowhead marks "unconfirmed" (Season of Discovery leftovers that sit
in the game's files and were not seen in Forever).
"""
import glob
import json
import os
import re
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
PAGES = os.path.join(HERE, "pages")
OUT = os.path.join(HERE, "..", "Data", "Gear.lua")
EXTRA = os.path.join(HERE, "extra_sources.json")
AMMO = os.path.join(HERE, "ammo.json")  # a hunter's ammunition and quivers (see the top)
AMMO_SLOT, QUIVER_SLOT = 24, 27
INSIDE = os.path.join(HERE, "inside.json")  # pieces with a source and no place, found inside an instance (gen_inside.py)
INSIDE_RAIDS = {2159, 16597, 16871}       # Onyxia's Lair, Hyjal Summit, Barrow Deeps
SNAPSHOTS = os.path.join(HERE, "snapshots")

# Wowhead's inventory types that go on a slot the addon knows
WORN = {1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 22, 23, 25, 26, 28}
SKILLS = {164: "Blacksmithing", 165: "Leatherworking", 197: "Tailoring", 202: "Engineering",
          171: "Alchemy", 333: "Enchanting", 186: "Mining", 185: "Cooking", 129: "First Aid", 356: "Fishing"}
# a source code of the list -> the kind the addon tags the piece with; the first that fits, in this order
#   q quest, v vendor, c crafted, p PvP, e event, f fished, d dungeon, r raid, m one monster or zone, w world drop
ORDER = [(4, "q"), (5, "v"), (1, "c"), (3, "p"), (11, "e"), (2, "drop"), (16, "f")]
# Wowhead's quest categories that are a class's own quests -> the class's bit (1 << (class id - 1))
CLASS_QUESTS = {-81: 1, -141: 2, -261: 4, -162: 8, -262: 16, -82: 64, -161: 128, -61: 256, -263: 1024}

# ---- PvP
FIXED_TREES = {6130}  # a bonus tree that is no random enchantment: the rare Premier sets
HORDE, ALLIANCE = 2, 1
RANK_SIDE = {}
for _side, _names in ((HORDE, "High Warlord|Warlord|General|Champion|Legionnaire|Centurion|Blood Guard|Senior Sergeant"),
                      (ALLIANCE, "Grand Marshal|Field Marshal|Marshal|Lieutenant Commander|Knight-Captain|"
                                 "Knight-Champion|Knight-Lieutenant|Master Sergeant")):
    for _name in _names.split("|"):
        RANK_SIDE[_name] = _side
PREMIER = re.compile(r"^Premier (?:(%s)'s )?([\w-]+)" % "|".join(sorted(RANK_SIDE, key=len, reverse=True)))
WSG, AB, AV, ISLES = "Warsong Gulch", "Arathi Basin", "Alterac Valley", "Darkspear Islands"
# inventory type -> (Honor, marks, whose marks) of a rare piece, and the rank its seal needs (20 = a robe)
RARE = {1: (9000, 15, AV), 3: (6350, 10, AB), 5: (9350, 15, AB), 20: (9350, 15, AB), 9: (4500, 10, WSG),
        10: (7500, 10, WSG), 6: (6000, 10, AB), 7: (9000, 15, WSG), 8: (7500, 10, ISLES)}
SEAL_RANK = {1: 13, 3: 12, 5: 13, 20: 13, 9: 8, 10: 10, 6: 8, 7: 12, 8: 9}
TWO_HANDS, HELD_OR_SHIELD = {17}, {14, 23}

# ---- What waits behind a raid that is not open (see the top)
MC, BWL, ZG, AQ, NAXX = 2717, 2677, 1977, 3428, 3456
CLOSED_QUESTS = {
    7486: MC,                                     # A Hero's Reward: the Hydraxian Waterlords
    7787: MC,                                     # Rise, Thunderfury!
    8316: AQ, 8376: AQ, 8377: AQ, 8378: AQ, 8379: AQ, 8380: AQ, 8381: AQ, 8382: AQ,  # Armaments of War
    8548: AQ, 8572: AQ, 8573: AQ, 8574: AQ,       # the Cenarion Circle's battlegear
    8447: AQ, 8620: AQ, 8729: AQ, 8736: AQ, 8745: AQ,  # the Scepter of the Shifting Sands, and after it
    8747: AQ, 8748: AQ, 8749: AQ, 8750: AQ, 8752: AQ, 8753: AQ, 8754: AQ, 8755: AQ,  # the Brood of Nozdormu's rings
    8757: AQ, 8758: AQ, 8759: AQ, 8760: AQ,
    9023: AQ,                                     # The Perfect Poison: venom from Zul'Gurub and Ahn'Qiraj
    9248: AQ,                                     # A Humble Offering: the Cenarion Circle's again
}
CLOSED_ITEMS = {
    19366: BWL, 19383: BWL, 19384: BWL,           # The Lord of Blackrock: Nefarian's head
    21200: AQ, 21205: AQ, 21210: AQ,              # the last of the Brood's rings
    22589: NAXX, 22630: NAXX, 22631: NAXX, 22632: NAXX,  # Atiesh
    22656: NAXX, 22657: NAXX, 22659: NAXX, 22667: NAXX, 22668: NAXX, 22678: NAXX, 22680: NAXX, 22681: NAXX,
    22688: NAXX, 22689: NAXX, 22690: NAXX,        # the Argent Dawn's armaments of battle
    # crafted, the recipe from a raid
    18263: MC, 18282: MC,
    19682: ZG, 19683: ZG, 19684: ZG, 19685: ZG, 19686: ZG, 19687: ZG, 19688: ZG, 19689: ZG, 19690: ZG, 19691: ZG,
    19692: ZG, 19693: ZG, 19694: ZG, 19695: ZG, 19998: ZG, 19999: ZG,
    22191: AQ, 22194: AQ, 22196: AQ, 22198: AQ,
    22383: NAXX, 22384: NAXX,                     # Sageblade, Persuader: plans from any of the closed raids
}


# ---- THROUGH A RAID (the user, 2026-12-28: "when i exclude raid gear im seeing the ony head ring reward: this
# is a quest reward but the drop comes from raid. i want that nuance recorded"). A piece that is not a raid's
# own loot - a quest's reward, a crafted piece - and still cannot be had without one: the list's `through`
# table, [the raid's zone] = its pieces. Two ways into it: the row's own place is a raid (the Forging of
# Quel'Serrar is filed under Onyxia's Lair), and THROUGH_ITEMS, kept by hand, for rows that name no place.
ONYXIA = 2159
THROUGH_ITEMS = {
    18403: ONYXIA, 18404: ONYXIA, 18406: ONYXIA,  # Victory for the Horde / the Alliance: the Head of Onyxia
}


def behind(row):
    """The closed raid a piece waits for when its row does not say so; None for any other."""
    if row["id"] in CLOSED_ITEMS:
        return CLOSED_ITEMS[row["id"]]
    quests = [more.get("ti") for more in row.get("sourcemore") or [] if more.get("t") == 5]
    if set(row.get("source") or []) == {4} and quests and all(quest in CLOSED_QUESTS for quest in quests):
        return CLOSED_QUESTS[quests[0]]
    return None
# pieces whose name says nothing: id -> (side, words)
NAMED = {272578: (HORDE, 3), 272589: (HORDE, 3), 272698: (ALLIANCE, 3), 272699: (ALLIANCE, 3),
         274444: (HORDE, 2), 274445: (ALLIANCE, 2)}
OFFICERS = {12777, 12782, 12792, 12793, 12799, 12805, 14581}  # the honor vendors of Stormwind and Orgrimmar
FACTION_SIDE = {509: ALLIANCE, 510: HORDE, 2799: ALLIANCE, 2798: HORDE}  # Arathi Basin's, Darkspear Islands'
QUARTERMASTERS = {14753, 14754, 15126, 15127, 263569, 263570}
# what the quartermasters of Alterac Valley and Warsong Gulch sell and Wowhead names no seller for
NO_SELLER = {}
NO_SELLER.update({item: AV for item in list(range(19083, 19105)) + list(range(19308, 19313)) + [19315, 19321, 19323, 19324, 19325, 21563]})
NO_SELLER.update({item: WSG for item in list(range(19578, 19598)) + [21565, 21566, 21567, 21568]})


def price(honor, marks=0, whose=""):
    return "{:,} Honor".format(honor) + (", %d %s marks" % (marks, whose) if marks else "")


def premier_sides(rows):
    """{ (class mask, the set's word): side } and { (class mask, word, inventory type): the rare piece's name }"""
    sides, rare = {}, {}
    for row in rows.values():
        found = PREMIER.match(row["name"])
        if not found or not row.get("reqclass"):
            continue
        slot = 5 if row.get("slot") == 20 else row.get("slot")
        if found.group(1):
            sides.setdefault((row["reqclass"], found.group(2)), set()).add(RANK_SIDE[found.group(1)])
        else:
            rare[(row["reqclass"], found.group(2), slot)] = row["name"]
    return {key: next(iter(value)) for key, value in sides.items() if len(value) == 1}, rare


def pvp(row, sides, rare):
    """(words for the source, side) of a piece got by PvP; None for any other; False for an old rank piece."""
    item, slot = row["id"], row.get("slot") or 0
    more = (row.get("sourcemore") or [{}])[0]
    if item in NAMED:
        side, rank = NAMED[item]
        return "Rank %d, %s" % (rank, price(4500, 10, AB) if rank == 3 else price(5250)), side
    found = PREMIER.match(row["name"])
    if found:
        rank, word = found.groups()
        classes = row.get("reqclass") or 0
        if classes and rank:
            twin = rare.get((classes, word, 5 if slot == 20 else slot))
            return "Rank %d seal, used on %s" % (SEAL_RANK[slot], twin or "the rare piece"), RANK_SIDE[rank]
        if classes:
            return price(*RARE[slot]), sides[(classes, word)]
        if slot == 2:
            return "Rank 4, " + price(7500, 10, ISLES), RANK_SIDE[rank]
        if slot in TWO_HANDS:
            return "Rank 14, " + price(22500, 20, AV), RANK_SIDE[rank]
        return "Rank 14, " + price(10500 if slot in HELD_OR_SHIELD else 12000, 10, ISLES), RANK_SIDE[rank]
    if more.get("ti") in OFFICERS:
        return False
    if item in NO_SELLER and 5 in (row.get("source") or []):
        side = HORDE if row["name"].startswith("Frostwolf") else ALLIANCE if row["name"].startswith("Stormpike") else 0
        return NO_SELLER[item] + " quartermaster", row.get("side") or side
    if more.get("ti") in QUARTERMASTERS or row.get("reqfaction") in FACTION_SIDE:
        return more.get("n") or "Battleground quartermaster", row.get("side") or FACTION_SIDE.get(row.get("reqfaction"), 0)
    return None


def load_set_classes():
    """{ set id: class mask } for the sets that name no class while one set of the same name does."""
    path = os.path.join(PAGES, "itemsets.json")
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as fh:
        sets = json.load(fh)["rows"]
    named = {}
    for row in sets:
        if row.get("reqclass"):
            named.setdefault(row["name"], set()).add(row["reqclass"])
    out = {}
    for row in sets:
        masks = named.get(row["name"]) or set()
        if not row.get("reqclass") and len(masks) == 1:
            out[row["id"]] = next(iter(masks))
    return out


def hidden_class(row, set_classes):
    """The class mask of a piece that names none but comes from one class's quest; 0 otherwise."""
    if row.get("reqclass") or set(row.get("source") or []) != {4}:
        return 0
    more = (row.get("sourcemore") or [{}])[0]
    return CLASS_QUESTS.get(more.get("c") or 0) or set_classes.get(row.get("itemset") or 0, 0)


def load_extra():
    """{ item id: (kind, name, zone id, boss) } - tools/extra_sources.json"""
    if not os.path.exists(EXTRA):
        return {}
    with open(EXTRA, encoding="utf-8") as fh:
        return {int(item): (found["kind"], found["name"], found["zone"], bool(found["boss"]))
                for item, found in json.load(fh)["items"].items()}


# A raid boss's chest: Wowhead names the chest (an object, with no place), the Dungeon Journal addon lists the
# same pieces under the boss - both are said: "Sonya Darkhallow (Cache of the Warden)". Read 2026-12-27.
CHESTS = {"Cache of the Warden": "Sonya Darkhallow", "Del'lynar's Effects": "Del'lynar Songwood",
          "Dreambound Cache": "Nythus the Dreambound",
          # ... and a fight that is not named after who drops the loot: Wowhead names the one it is looted from,
          # the raid's list (and the target menu) the fight. Told by the pieces the two addons had under the
          # fight and Wowhead now has under the name: 10 of 10, 5 of 6, 4 of 4.
          "Valdrus Blackthorne": "The Wild King", "Mave Whisperwind": "Council of Thorns", "Lady Starsong": "Council of Thorns"}


def with_place(found, known):
    """A row whose source Wowhead names WITHOUT what tools/extra_sources.json knows of it, read 2026-12-27:
    a chest with no place ("Dreambound Cache", no zone: it was a named drop of nowhere), a raid with no
    boss, a Tier 1 piece as its class quest alone (the token is a raid boss's). Where the two addons had the
    piece in a raid, it stays that raid's: the place, and the name where Wowhead has none - or, for a quest,
    the addons' "boss (Tier 1 token: quest)". Wowhead's own boss or chest, where it names one in a raid or a
    dungeon, is kept."""
    kind, name, zone, boss = found
    known_kind, known_name, known_zone, known_boss = known
    if known_kind != "r" or not known_zone:
        return found
    if kind == "q":
        return known
    if kind in ("m", "w") and not zone:
        return ("r", name or known_name, known_zone, boss or (not name and known_boss))
    if kind == "r" and zone == known_zone and not name:
        return (kind, known_name, zone, known_boss)
    return found


def load_inside():
    """{ item id: zone id } - tools/inside.json"""
    if not os.path.exists(INSIDE):
        return {}
    with open(INSIDE, encoding="utf-8") as fh:
        return {int(item): int(zone) for item, zone in json.load(fh)["items"].items()}


def load_ammo():
    """[(slot, row)] - tools/ammo.json's ammunition (slot 24, item class 6) and quivers (slot 27, class 11)"""
    if not os.path.exists(AMMO):
        return []
    with open(AMMO, encoding="utf-8") as fh:
        data = json.load(fh)
    return [(AMMO_SLOT, 6, row) for row in data["ammo"]] + [(QUIVER_SLOT, 11, row) for row in data["quivers"]]


def load_game():
    """the newest snapshot of the game's item table: ({ item id: item level }, { ids taken out }, build)"""
    newest = None
    for path in glob.glob(os.path.join(SNAPSHOTS, "items_*.json")):
        build = int(re.search(r"items_(\d+)\.json$", path).group(1))
        if not newest or build > newest[0]:
            newest = (build, path)
    if not newest:
        return {}, set(), None
    with open(newest[1], encoding="utf-8") as fh:
        snapshot = json.load(fh)
    return {int(item): row["level"] for item, row in snapshot["items"].items()}, set(snapshot["gone"]), newest[0]


def load_zones():
    """{ id: (name, 'd' | 'r' | '') }"""
    zones = {}
    path = os.path.join(PAGES, "zones.json")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as fh:
            for row in json.load(fh)["rows"]:
                # Wowhead: instance 2 and 5 = dungeon, 3 7 8 = raid (1 = transit, 4 = battleground)
                how = {2: "d", 5: "d", 3: "r", 7: "r", 8: "r"}.get(row.get("instance") or 0, "")
                zones[row["id"]] = (row["name"], how)
    return zones


def kind_of(row, zones):
    """(kind, name, zone id, boss) of a list row; None when no source is named."""
    codes = row.get("source") or []
    for code, kind in ORDER:
        if code not in codes:
            continue
        # of several sources the one that is of this kind (a quest is type 5), else the first: the frost
        # resistance pieces name their craft first, and were a quest of "Wetlands" for it
        mores = row.get("sourcemore") or [{}]
        more = next((each for each in mores if kind == "q" and each.get("t") == 5), mores[0])
        zone = more.get("z") or 0
        name = more.get("n") or ""
        if kind == "q":
            zone = more.get("c") if (more.get("c") or 0) > 0 else 0
        elif kind == "c":
            name = SKILLS.get(more.get("s"), "")
            zone = 0
        elif kind == "drop":
            where = zones.get(zone, ("", ""))[1]
            deep = more.get("dd") or 0
            if where == "r" or deep > 0:
                kind = "r"
            elif where == "d" or deep < 0:
                kind = "d"
            elif name or zone:
                kind = "m"
            else:
                kind = "w"
        return kind, name, zone or 0, bool(more.get("bd"))
    return None


# the game's number of a stat (ItemBonus type 2's Value_0) -> the field a piece holds it in (Items.lua);
# what the number does not weigh (defense, health a second, resistances) is left out
SUFFIX_STATS = {3: "agi", 4: "str", 5: "int", 6: "spi", 7: "sta", 38: "ap", 41: "healing", 42: "spellDamage", 43: "mp5",
                45: "spellPower", 84: "holyDamage", 85: "fireDamage", 86: "natureDamage", 87: "frostDamage", 88: "shadowDamage",
                89: "arcaneDamage"}


def load_suffixes():
    """({tree id: [bonus ids]}, {bonus id: "of the Eagle"}): the random enchantments a piece can roll, from the
    game's own tables (tools/db2/ItemBonusTreeNode.csv, ItemBonus.csv, ItemNameDescription.csv: wago.tools'
    CSV of the installed build, `https://wago.tools/db2/<Table>/csv?build=<build>`). A Wowhead row names its
    tree (`bonustrees`); a tree's nodes name bonus lists (or another tree); a bonus list that carries a
    name (type 5) and at least one stat (type 2) is a suffix. In game the suffix is a bonus id on the item's
    link, and the game itself says what the piece then gives - the tables' amounts are not copied.
    ({}, {}) when the tables are not there: random-enchantment pieces are then left out, as before."""
    import csv

    def table(name):
        path = os.path.join(HERE, "db2", name + ".csv")
        if not os.path.exists(path):
            return None
        with open(path, encoding="utf-8", newline="") as fh:
            return list(csv.DictReader(fh))

    nodes, bonus, described = table("ItemBonusTreeNode"), table("ItemBonus"), table("ItemNameDescription")
    if nodes is None or bonus is None or described is None:
        return {}, {}, {}
    words = {int(row["ID"]): row["Description_lang"] for row in described}
    named, stats, shapes = {}, set(), {}
    for row in bonus:
        owner, kind = int(row["ParentItemBonusListID"]), int(row["Type"])
        if kind == 5 and words.get(int(row["Value_0"])):
            named[owner] = words[int(row["Value_0"])]
        elif kind == 2:
            stats.add(owner)
            # WHICH stats a suffix raises and in what shares (not the amounts: those the game says) - so
            # that the addon can tell which few suffixes of a piece are worth reading for a role (BiS)
            field = SUFFIX_STATS.get(int(row["Value_0"]))
            if field:
                shapes.setdefault(owner, []).append((field, int(row["Value_1"])))
    children = {}
    for row in nodes:
        children.setdefault(int(row["ParentItemBonusTreeID"]), []).append(
            (int(row["ChildItemBonusListID"]), int(row["ChildItemBonusTreeID"])))

    def lists(tree, seen):
        out = []
        if tree in seen:
            return out
        seen.add(tree)
        for bonus_list, child in children.get(tree, []):
            if bonus_list in named and bonus_list in stats and bonus_list not in out:
                out.append(bonus_list)
            if child:
                out.extend(each for each in lists(child, seen) if each not in out)
        return out

    trees = {}
    for tree in children:
        found = lists(tree, set())
        if found:
            trees[tree] = found
    return trees, named, shapes


def load_quests():
    """{item id: [quest rows that reward it]} and {quest id: row}, from tools/pages/quests_*.json: Wowhead's
    Forever quest list (wowhead.com/forever/quests?filter=30:30;2:4;<from>:<to>, listview `quests`), read
    in the browser like the item pages. A row says the level a quest asks (`reqlevel`), its classes
    (`reqclass`) and its side - what an item's own row does not say of a quest reward."""
    by_item, by_id = {}, {}
    for path in sorted(glob.glob(os.path.join(PAGES, "quests_*.json"))):
        with open(path, encoding="utf-8") as fh:
            page = json.load(fh)
        for row in page["rows"]:
            if row["id"] in by_id or (row.get("envChange") or {}).get("status") == "unconfirmed":
                continue
            by_id[row["id"]] = row
            for item, _count in (row.get("itemrewards") or []) + (row.get("itemchoices") or []):
                by_item.setdefault(item, []).append(row)
    return by_item, by_id


def quest_terms(row, by_item, by_id):
    """(level, classes, side) the quests behind a reward ask, each 0 where they ask nothing or disagree:
    the lowest level among them, the classes when every one names some, the side they share."""
    quests = list(by_item.get(row["id"]) or [])
    if not quests:
        quests = [by_id[each["ti"]] for each in (row.get("sourcemore") or []) if each.get("t") == 5 and each.get("ti") in by_id]
    if not quests:
        return None
    level = min(max(0, quest.get("reqlevel") or 0) for quest in quests)
    classes = 0
    if all((quest.get("reqclass") or 0) > 0 for quest in quests):
        for quest in quests:
            classes |= quest["reqclass"]
    side = 0
    for quest in quests:
        side |= quest.get("side") or 3
    return (level if level > 1 else 0), classes, (side if side in (1, 2) else 0)


def main():
    zones = load_zones()
    quest_items, quest_ids = load_quests()
    asked = Counter()
    suffix_trees, suffix_names, suffix_shapes = load_suffixes()
    used_trees = {}
    set_classes = load_set_classes()
    extra = load_extra()
    inside = load_inside()
    game_levels, taken_out, game_build = load_game()
    filled, levelled = Counter(), 0
    kept_place = Counter()
    placed = Counter()
    hidden = Counter()
    rows = {}
    pages = sorted(glob.glob(os.path.join(PAGES, "armor_*.json")) + glob.glob(os.path.join(PAGES, "weapons_*.json")))
    page_zones = {}
    # the page read LAST has the say on a row (a range read again after a game update, while the page
    # it was once cut out of still holds the old rows): by the time each was read, not by its name
    loaded = []
    for path in pages:
        with open(path, encoding="utf-8") as fh:
            loaded.append(json.load(fh))
    for page in sorted(loaded, key=lambda each: each.get("at") or ""):
        for row in page["rows"]:
            rows[row["id"]] = row
        for zone, name in (page.get("zones") or {}).items():
            page_zones[int(zone)] = name

    names, name_at = [], {}
    waits, through = {}, {}
    used_zones = {}
    slots = {}
    left = Counter()
    kinds = Counter()
    sides, rare = premier_sides(rows)
    for item in sorted(rows):
        row = rows[item]
        slot = row.get("slot") or 0
        if slot not in WORN:
            left["not worn on a slot"] += 1
            continue
        if item in taken_out:
            left["taken out of the game"] += 1
            continue
        tree = 0
        random_trees = sorted(set(row.get("bonustrees") or []) - FIXED_TREES)
        if random_trees:
            # a piece of random enchantments: kept where the game's tables say what its tree rolls
            known = [each for each in random_trees if each in suffix_trees]
            if len(known) != 1 or len(random_trees) != 1:
                left["random enchantment, tree unknown"] += 1
                continue
            tree = known[0]
        if (row.get("envChange") or {}).get("status") == "unconfirmed":
            # Wowhead's own mark on Season of Discovery leftovers: in the game's files, not seen in Forever
            left["not confirmed in Forever"] += 1
            continue
        if row.get("namedesc") == "Sanctified":
            left["Season of Discovery"] += 1
            continue
        if set(row.get("source") or []) == {4} and row.get("itemset") in set_classes:
            left["replaced in Forever"] += 1
            continue
        fought = pvp(row, sides, rare)
        if fought is False:
            left["old rank gear"] += 1
            continue
        found = kind_of(row, zones)
        side = row.get("side") or 0
        if fought:
            words, side = fought
            found = ("p", words, found[2] if found else 0, False)
        if not found and item in extra:
            found = extra[item]
            filled[found[0]] += 1
        elif found and item in extra and not fought:
            found = with_place(found, extra[item])
            if found[2] == extra[item][2] and found[0] == extra[item][0]:
                kept_place[found[0]] += 1
        if not found:
            left["no source"] += 1
            continue
        kind, name, zone, boss = found
        if name in CHESTS and kind in ("r", "m", "w"):
            name, boss = "%s (%s)" % (CHESTS[name], name), True
        # a source that names no place, and the instance it is found in: the place - and so its door - is the
        # instance's (the user, 2026-12-23: a level 16 was offered the Hakkari Shroud, out of an urn in the
        # Sunken Temple). A quest stays a quest; a drop is the dungeon's or the raid's.
        if not zone and item in inside and (kind in ("m", "q") or (kind == "w" and (row.get("quality") or 0) >= 3)):
            zone = inside[item]
            if kind != "q":
                kind = "r" if zone in INSIDE_RAIDS else "d"
            placed[kind] += 1
        if name and name not in name_at:
            names.append(name)
            name_at[name] = len(names)
        if zone:
            used_zones[zone] = zones.get(zone, (page_zones.get(zone, ""), ""))[0]
        marks = {"new": "n", "updated": "u"}.get((row.get("envChange") or {}).get("status"), "") + ("b" if boss else "")
        classes = row.get("reqclass") or 0
        if not classes:
            classes = hidden_class(row, set_classes)
            if classes:
                hidden[classes] += 1
        level = row.get("level") or 0
        if game_levels.get(item, level) != level:
            level, levelled = game_levels[item], levelled + 1
        get = 0
        if kind == "q":
            terms = quest_terms(row, quest_items, quest_ids)
            if terms:
                get = terms[0]
                asked["known"] += 1
                if get:
                    asked["level"] += 1
                if not classes and terms[1]:
                    classes = terms[1]
                    asked["classes"] += 1
                if not side and terms[2]:
                    side = terms[2]
                    asked["side"] += 1
            else:
                asked["unknown"] += 1
        entry = "%d,%d,%d,%d,%d,%d,%d,%d,%s,%d,%d,%s,%d,%d" % (
            item, row.get("classs") or 0, max(0, row.get("subclass") or 0),  # Wowhead files rings, necks and the like under negative subclasses: 0, "everyone's"
            row.get("reqlevel") or 0, level,
            row.get("quality") or 0, side, classes, kind, name_at.get(name, 0), zone, marks, get, tree)
        if tree:
            used_trees[tree] = used_trees.get(tree, 0) + 1
        slots.setdefault(slot, []).append(entry)
        raid = behind(row)
        if raid:
            waits.setdefault(raid, []).append(item)
        by_raid = THROUGH_ITEMS.get(item) or (kind != "r" and zone and (zone in INSIDE_RAIDS or zones.get(zone, ("", ""))[1] == "r") and zone)
        if by_raid and not raid:
            through.setdefault(by_raid, []).append(item)
            used_zones.setdefault(by_raid, zones.get(by_raid, (page_zones.get(by_raid, ""), ""))[0])
        kinds[kind] += 1

    # a hunter's ammunition and quivers: tools/ammo.json's rows, in the same shape
    shot = 0
    for slot, classs, row in load_ammo():
        if row["id"] in taken_out:
            left["taken out of the game"] += 1
            continue
        name, zone = row["name"], row["zone"]
        if name not in name_at:
            names.append(name)
            name_at[name] = len(names)
        if zone:
            used_zones[zone] = zones.get(zone, (page_zones.get(zone, ""), ""))[0]
        marks = ("n" if row["new"] else "") + ("b" if row["boss"] else "")
        slots.setdefault(slot, []).append("%d,%d,%d,%d,%d,%d,%d,%d,%s,%d,%d,%s,%d,%d" % (
            row["id"], classs, row["sub"], row["need"], game_levels.get(row["id"], row["level"]), row["quality"], row["side"], 0,
            row["kind"], name_at[name], zone, marks, row["get"], 0))
        kinds[row["kind"]] += 1
        shot += 1

    def quoted(text):
        return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'

    out = [
        "-- Generated by tools/gen_gear.py from Wowhead's Forever item lists. Do not edit by hand.",
        "-- %d pieces from %d list pages; left out: %s." % (
            sum(len(entries) for entries in slots.values()), len(pages),
            ", ".join("%d %s" % (count, why) for why, count in sorted(left.items())) or "none"),
        "-- %d of them with a source from tools/extra_sources.json; item levels of %d from the game's table%s." % (
            sum(filled.values()), levelled, game_build and (" (build %d)" % game_build) or ""),
        "-- %d of them a hunter's ammunition and quivers, from tools/ammo.json." % shot,
        "-- Quest rewards: %d with their quest known (%d ask a level, %d a class, %d a side the item's row did not say), %d without." % (
            asked["known"], asked["level"], asked["classes"], asked["side"], asked["unknown"]),
        "local _, ns = ...",
        "",
        "ns.GearData = {",
        "    pieces = %d," % sum(len(entries) for entries in slots.values()),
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
    out.append("    -- [a raid's zone] = the pieces that need it though their source names another place")
    out.append("    behind = {")
    for raid in sorted(waits):
        out.append("        [%d] = %s," % (raid, quoted(",".join(str(item) for item in waits[raid]))))
    out.append("    },")
    out.append("    -- [a raid's zone] = the pieces that are not its loot and still need it (a quest that takes a raid drop)")
    out.append("    through = {")
    for raid in sorted(through):
        out.append("        [%d] = %s," % (raid, quoted(",".join(str(item) for item in sorted(through[raid])))))
    out.append("    },")
    out.append("    -- Random enchantments (\"of the Eagle\"): [a piece's tree] = the bonus ids it can roll; in game a")
    out.append("    -- suffix is that id on the item's link, and the game says what the piece then gives.")
    out.append("    trees = {")
    for tree in sorted(used_trees):
        out.append("        [%d] = %s," % (tree, quoted(",".join(str(each) for each in suffix_trees[tree]))))
    out.append("    },")
    out.append("    suffixes = {")
    for bonus_list in sorted(set(each for tree in used_trees for each in suffix_trees[tree])):
        out.append("        [%d] = %s," % (bonus_list, quoted(suffix_names[bonus_list])))
    out.append("    },")
    out.append("    -- [a suffix] = which stats it raises and in what shares (\"agi:6666,sta:6666\") - not the amounts, which the")
    out.append("    -- game says: only so that BiS can tell which few suffixes of a piece are worth reading for a role")
    out.append("    shapes = {")
    for bonus_list in sorted(set(each for tree in used_trees for each in suffix_trees[tree])):
        if suffix_shapes.get(bonus_list):
            out.append("        [%d] = %s," % (bonus_list, quoted(",".join("%s:%d" % pair for pair in suffix_shapes[bonus_list]))))
    out.append("    },")
    out.append("    -- [the game's inventory type] = \"id,class,subclass,level needed,item level,quality,side,classes,kind,name,zone,marks,level to get it,tree;...\"")
    out.append("    slots = {")
    for slot in sorted(slots):
        out.append("        [%d] = %s," % (slot, quoted(";".join(slots[slot]))))
    out.append("    },")
    out.append("}")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out) + "\n")
    print(len(rows), "rows read from", len(pages), "pages")
    print("kept", sum(len(e) for e in slots.values()), dict(kinds))
    print("quest rewards", dict(asked))
    print("random enchantment: %d pieces of %d trees, %d suffixes" % (
        sum(used_trees.values()), len(used_trees), len(set(each for tree in used_trees for each in suffix_trees[tree]))))
    print("left out", dict(left))
    print("source from extra_sources.json", dict(filled), "- item level from the game, build", game_build, ":", levelled)
    print("placed inside an instance by tools/inside.json", dict(placed))
    print("a raid's by tools/extra_sources.json though Wowhead names a source", dict(kept_place))
    print("behind a closed raid", {raid: len(items) for raid, items in waits.items()})
    print("through a raid, not its loot", {raid: len(items) for raid, items in through.items()})
    print("a class's own by its quest or its set's twin:", sum(hidden.values()), dict(hidden), "- sets", len(set_classes))
    print("names", len(names), "zones", len(used_zones), "unnamed zones", sorted(z for z, n in used_zones.items() if not n)[:40])
    print("bytes", os.path.getsize(OUT))


if __name__ == "__main__":
    main()
