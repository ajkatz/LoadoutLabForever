"""Writes Data/Enchants.lua: what can be put on a piece for good - an enchanter's enchants, armor kits,
scopes, counterweights - with what each adds, in words Items.ReadAdds reads.

Input: tools/enchants.tsv, printed by tools/enchants_dump.lua out of AKForeverRecipes' recipe data
(foreverchanges.pro/professions). To refresh: run the dump in the AKForeverRecipes folder, then this.
And tools/extra_enchants.json, kept by hand: what no profession makes - a quest's arcanum for a helm or legs,
the Argent Dawn's mantle for shoulders - with the item's own Use: line (its `about` says where from).

    lua ../LoadoutLabForever/tools/enchants_dump.lua > ../LoadoutLabForever/tools/enchants.tsv
    python tools/gen_enchants.py

A row:  E(spell, slot, name, adds, skill, by, how, more)
  slot   chest | wrist | cloak | feet | hands | shield | weapon | twohand | neck | offhand | kit | scope |
         counterweight | headlegs | shoulder  (Enchants.lua says which pieces each fits)
  adds   "+15 Agility", "+35 Healing/+12 Spell Damage" - or "" where the number cannot weigh it
  more   says (its own words, where adds is ""), zone (the closed raid its recipe lies in), item (a kit's,
         a scope's item id), minItem (the item level the piece must have), side ("A" | "H": only that
         faction can learn it), proc (below), mats ({ { item id, count, name }, ... }: what the enchanter -
         or, for a kit or a scope, its maker - needs for one; from the same recipe data)

PROCS: two enchants that add no number of their own but are the usual pick for a melee weapon. The amounts
are read from their words; how often they go off is CLASSIC'S RATE, not measured on Forever:
  Crusader      about once a minute  (the Strength is counted for the share of a fight it is up)
  Fiery Weapon  about six times a minute
"""
import json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "enchants.tsv")
EXTRA = os.path.join(HERE, "extra_enchants.json")
TARGET = os.path.join(HERE, "..", "Data", "Enchants.lua")

SLOTS = {"Chest": "chest", "Bracer": "wrist", "Cloak": "cloak", "Boots": "feet", "Gloves": "hands", "Shield": "shield",
         "Weapon": "weapon", "2H Weapon": "twohand", "Necklace": "neck", "Off-Hand": "offhand"}
ZONES = {"Molten Core": 2717, "Blackwing Lair": 2677, "Zul'Gurub": 1977, "Ahn'Qiraj": 3428, "Ruins of Ahn'Qiraj": 3429,
         "Naxxramas": 3456}
# the names the number can weigh, as Items.ReadAdds knows them
RATED = {"stamina": "Stamina", "intellect": "Intellect", "spirit": "Spirit", "agility": "Agility", "strength": "Strength",
         "all stats": "All Stats", "defense": "Defense", "defense skill": "Defense", "armor": "Armor",
         "weapon damage": "Weapon Damage", "healing spells": "Healing", "damage spells": "Spell Damage",
         "spell power": "Spell Power", "attack power": "Attack Power"}
RATED_PERCENT = {"haste": "Haste", "dodge": "Dodge", "critical strike chance": "Critical Strike", "hit": "Hit",
                 "attack speed": "Attack Speed"}
PER_MINUTE = {"Crusader": 1, "Fiery Weapon": 6}
# an item's Use: line names what it adds in its own words
USED = {"strength": "Strength", "stamina": "Stamina", "agility": "Agility", "intellect": "Intellect", "spirit": "Spirit",
        "hit points": "Health", "mana": "Mana", "armor": "Armor"}


def plain(words):
    """the stats of an enchanter's enchant -> adds, or None"""
    parts = [p.strip().rstrip(".") for p in re.split(r" \| |/|,", words) if p.strip()]
    out = []
    for part in parts:
        part = re.sub(r"\s+and$", "", part)
        m = re.match(r"^(.+?) \+(\d+)(%?)$", part) or None
        if m:
            name, amount, sign = m.group(1), m.group(2), m.group(3)
        else:
            m = re.match(r"^\+(\d+)(%?) (.+)$", part)
            if m:
                amount, sign, name = m.group(1), m.group(2), m.group(3)
            else:
                m = re.match(r"^Mana Regen (\d+) per 5 sec$", part)
                if not m:
                    return None
                out.append("+%s Mana per 5 sec" % m.group(1))
                continue
        known = (RATED_PERCENT if sign else RATED).get(name.lower())
        if not known:
            return None
        out.append("+%s%s %s" % (amount, sign, known))
    return "/".join(out) if out else None


def attached(words):
    """a kit's, a scope's, a counterweight's sentence -> slot, adds (or None), the item level it needs"""
    need = re.search(r"items level (\d+) and above", words)
    need = int(need.group(1)) if need else None
    if "scope" in words:
        m = re.search(r"increases its damage by (\d+)", words)
        if m:
            return "scope", "+%s Weapon Damage" % m.group(1), need
        m = re.search(r"increases its chance to hit by (\d+)%", words)
        if m:
            return "scope", "+%s%% Hit" % m.group(1), need
        m = re.search(r"increases its critical strike chance by (\d+)%", words)
        if m:
            return "scope", "+%s%% Critical Strike" % m.group(1), need
        return "scope", None, need
    if "counterweight" in words:
        m = re.search(r"making it (\d+)% faster", words)
        return "counterweight", m and ("+%s%% Attack Speed" % m.group(1)) or None, need
    if "chest, legs, hands" in words:
        found = re.findall(r"(?:the |and )+([A-Za-z]+(?: [A-Za-z]+)?) (?:value|Skill)(?: of an item worn on the chest, legs, hands,? or feet)? by (\d+)", words)
        out, seen = [], set()
        for name, amount in found:
            known = RATED.get(name.strip().lower())
            if not known:
                return "kit", None, need
            if known not in seen:
                seen.add(known)
                out.append("+%s %s" % (amount, known))
        return "kit", out and "/".join(out) or None, need
    if "shield" in words:
        return "shield", None, need
    if "boots" in words:
        return "feet", None, need
    if "weapon" in words:
        return "weapon", None, need
    return None, None, need


def used(words):
    """an item's Use: line ("Permanently adds 8 strength to a leg or head slot item.") -> adds, or None"""
    m = re.match(r"^Permanently adds \+?(\d+)(%?) (.+?) to a (?:leg or head|shoulder) slot item\.$", words)
    if not m:
        return None
    amount, sign, name = m.group(1), m.group(2), m.group(3).lower()
    if name == "to your healing and damage from spells":
        return "+%s Spell Power" % amount
    known = (RATED_PERCENT if sign else USED).get(name)
    return known and ("+%s%s %s" % (amount, sign, known)) or None


def proc(short, words):
    rate = PER_MINUTE.get(short)
    if not rate:
        return None
    m = re.search(r"increases (Strength|Agility) by (\d+) for (\d+) sec", words)
    if m:
        return 'proc = { stat = "%s", amount = %s, seconds = %s, perMinute = %s }' % (m.group(1)[:3].lower(), m.group(2), m.group(3), rate)
    m = re.search(r"strike for (\d+) additional", words)
    if m:
        return "proc = { damage = %s, perMinute = %s }" % (m.group(1), rate)
    return None


def quote(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    rows, unrated, closed, with_mats = [], 0, 0, 0
    for line in open(SOURCE, encoding="utf-8"):
        f = line.rstrip("\r\n").split("\t")
        if len(f) < 11:
            continue
        spell, name, skill, a, h, _kinds, where, words, _recipe, item, prof = f[:11]
        prof = prof[:1].upper() + prof[1:]
        more = []
        if prof == "Enchanting":
            m = re.match(r"^Enchant (.+?) - (.+)$", name)
            if not m or m.group(1) not in SLOTS:
                print("skipped (no slot):", name)
                continue
            slot, short = SLOTS[m.group(1)], m.group(2)
            adds, need = plain(words), None
            found = proc(short, words)
            if found:
                more.append(found)
        else:
            slot, adds, need = attached(words)
            if not slot:
                print("skipped (no slot):", name)
                continue
        if not adds:
            more.append("says = " + quote(words.replace(" | ", ", ")))
            unrated += 0 if any(x.startswith("proc") for x in more) else 1
        state = a if a not in ("open", "none") else (h if h not in ("open", "none") else None)
        if state and a != "open" and h != "open":
            zone = ZONES.get(state.split(" / ")[0])
            if not zone:
                print("unknown closed place:", state, name)
            else:
                more.append("zone = %d" % zone)
                closed += 1
        if a == "none" and h == "none":
            print("skipped (no source):", name)
            continue
        if a == "none":
            more.append('side = "H"')
        elif h == "none":
            more.append('side = "A"')
        if int(item or 0) > 0:
            more.append("item = %s" % item)
        if need:
            more.append("minItem = %d" % need)
        mats = []
        for part in (f[11] if len(f) > 11 else "").split(";"):
            bits = part.split(":", 2)
            if len(bits) == 3 and bits[0].isdigit() and bits[1].isdigit():
                mats.append("{ %s, %s, %s }" % (bits[0], bits[1], quote(bits[2])))
        if mats:
            more.append("mats = { " + ", ".join(mats) + " }")
            with_mats += 1
        where = where.replace("any " + prof.lower() + " trainer", "any " + prof + " trainer")
        how = prof + " " + skill + (where and (": " + where) or "")
        rows.append("E(%s, %s, %s, %s, %s, %s, %s%s)" % (spell, quote(slot), quote(name), quote(adds or ""), skill, quote(prof), quote(how),
                                                         more and (", { " + ", ".join(more) + " }") or ""))
    crafted, extra = len(rows), json.load(open(EXTRA, encoding="utf-8"))["rows"]
    for row in extra:
        adds = used(row["use"])
        more = []
        if not adds:
            more.append("says = " + quote(row["use"]))
            unrated += 1
        more.append("item = %d" % row["item"])
        rows.append("E(0, %s, %s, %s, 0, %s, %s, { %s })" % (quote(row["slot"]), quote(row["name"]), quote(adds or ""), quote(row["by"]),
                                                             quote(row["how"]), ", ".join(more)))
    zones = sorted(set(ZONES.items()), key=lambda z: z[1])
    out = [
        "-- GENERATED by tools/gen_enchants.py - do not edit by hand; edit the generator and run it again.",
        "-- Source: AKForeverRecipes' recipe data (foreverchanges.pro/professions), by way of tools/enchants_dump.lua;",
        "-- the last %d rows (a quest's arcanum, the Argent Dawn's mantle) from tools/extra_enchants.json." % len(extra),
        "--",
        "-- E(spell, slot, name, adds, skill, by, how, more): what can be put on a piece for good - %d rows, %d of them" % (len(rows), unrated),
        "-- with nothing the number can weigh (more.says: their own words), %d behind a raid that is not open (more.zone)." % closed,
        "-- The fields are described in tools/gen_enchants.py; Enchants.lua reads them.",
        "local _, ns = ...",
        "",
        "ns.EnchantData = { rows = {}, zones = {",
    ]
    for name, zone in zones:
        out.append("    [%d] = %s," % (zone, quote(name)))
    out += [
        "} }",
        "local rows = ns.EnchantData.rows",
        "local function E(spell, slot, name, adds, skill, by, how, more)",
        "    local row = more or {}",
        "    row.spell, row.slot, row.name, row.adds, row.skill, row.by, row.how = spell, slot, name, adds, skill, by, how",
        "    rows[#rows + 1] = row",
        "end",
        "",
    ]
    out += rows
    open(TARGET, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
    print("%d rows (%d crafted, %d by hand), %d unrated, %d closed, %d with materials -> %s"
          % (len(rows), crafted, len(extra), unrated, closed, with_mats, os.path.normpath(TARGET)))


if __name__ == "__main__":
    main()
