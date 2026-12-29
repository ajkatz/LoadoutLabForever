"""Keeps docs/SIM_GAPS.md: where the addon's number differs from Forever's public logs and from other sims.

    python tools/gen_gaps.py                      build docs/SIM_GAPS.md again
    python tools/gen_gaps.py measure <saved file> add a measured row from a saved report, then build
    python tools/gen_gaps.py check                exit 1 where docs/SIM_GAPS.md is not what a build gives
    python tools/gen_gaps.py kit <logs data>      read the kit of the top kills again, then build

Three sources, all in this folder's repository:
  tools/gaps.json      the list of gaps, kept by hand: one entry a gap, with what shows it, its size where
                       known and its status (open / built / unchecked / wont). Change it in the same round
                       that changes the model.
  tools/measured.json  rows this script adds from a saved report (the addon's `/ll diag`, then /reload):
                       the set's number against the best logged kill of the boss, and casts a minute and
                       share of the damage spell by spell, the model's beside the logs'. A class, a spec, a
                       level and numbers: no character, realm or account is named.
  Data/Logs.lua        what the top logged kills of each spec are made of (tools/gen_logs.py).
  tools/logged_kit.json  THE KIT of the top kills, spec by spec: buffs on the player and debuffs on the boss
                       (share of the kills, uptime), what is on the weapon, the enchants - made by `kit` from
                       the folder the logs were read into (sum-<Class>-<Spec>.json; not in this repository).
  tools/kit_map.json   kept by hand: which logged buff is which consumable ("Supreme Power" is Flask of
                       Supreme Power), which buffs are a raid's, which debuffs raise damage. A thing of the
                       kit is "in our lists" where the addon's own data has it: Data/Consumes.lua (by item),
                       WorldBuffs.lua (a buff or debuff, by name), Data/Enchants.lua (by what it adds).

<saved file> is the game's own copy of the addon's saved variables
(WTF/Account/<account>/SavedVariables/LoadoutLabForever.lua); it is read, never written.
"""
import datetime
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GAPS = os.path.join(HERE, "gaps.json")
MEASURED = os.path.join(HERE, "measured.json")
LOGS = os.path.join(ROOT, "Data", "Logs.lua")
OUT = os.path.join(ROOT, "docs", "SIM_GAPS.md")
KIT = os.path.join(HERE, "logged_kit.json")
KIT_MAP = os.path.join(HERE, "kit_map.json")
PAGES = os.path.join(HERE, "pages")
KIT_FROM = 0.25   # a buff in this share of a spec's kills or more is kept
KIT_SHOWN = 0.3   # ... and shown on the page from this share on
STATUSES = ("open", "unchecked", "built", "wont")
STATUS_WORDS = {"open": "open", "unchecked": "not checked", "built": "built", "wont": "left out on purpose"}
SHARE_FROM = 2.5  # a logged spell with this share of the damage or more is listed
OFF_BY = 0.25     # a spell whose casts a minute are this far from the logs' is marked


# ---- the game's saved variables: Lua tables of strings, numbers, true / false, nested ----
TOKEN = re.compile(r'\s*(?:--[^\n]*\n\s*)*(?:("(?:[^"\\]|\\.)*")|(-?\d+\.?\d*(?:[eE][-+]?\d+)?)|([A-Za-z_][A-Za-z_0-9]*)|([{}\[\]=,;]))')
ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"'}


def tokens(text):
    position = 0
    while True:
        match = TOKEN.match(text, position)
        if not match:
            if text[position:].strip() and not text[position:].lstrip().startswith("--"):
                raise ValueError("cannot read the saved file at %r" % text[position:position + 40])
            return
        position = match.end()
        string, number, word, mark = match.groups()
        if string is not None:
            yield "value", re.sub(r"\\(\d{1,3}|.)", lambda m: chr(int(m.group(1))) if m.group(1).isdigit() else ESCAPES.get(m.group(1), m.group(1)), string[1:-1])
        elif number is not None:
            yield "value", float(number) if any(c in number for c in ".eE") else int(number)
        elif word is not None:
            yield ("value", {"true": True, "false": False, "nil": None}[word]) if word in ("true", "false", "nil") else ("name", word)
        else:
            yield "mark", mark


def read_value(stream, token):
    kind, value = token
    if kind == "value":
        return value
    if (kind, value) != ("mark", "{"):
        raise ValueError("a value was expected, not %r" % (value,))
    keyed, listed = {}, []
    for token in stream:
        if token == ("mark", "}"):
            break
        if token in (("mark", ","), ("mark", ";")):
            continue
        if token == ("mark", "["):
            key = read_value(stream, next(stream))
            assert next(stream) == ("mark", "]") and next(stream) == ("mark", "=")
            keyed[key] = read_value(stream, next(stream))
        else:
            listed.append(read_value(stream, token))
    if not keyed:
        return listed
    for index, each in enumerate(listed):
        keyed[index + 1] = each
    if keyed and all(isinstance(key, int) for key in keyed) and sorted(keyed) == list(range(1, len(keyed) + 1)):
        return [keyed[index] for index in range(1, len(keyed) + 1)]
    return keyed


def saved_variables(text):
    """{ variable name: its table } of a SavedVariables file"""
    out, stream = {}, tokens(text)
    for kind, value in stream:
        if kind != "name":
            raise ValueError("a variable's name was expected, not %r" % (value,))
        assert next(stream) == ("mark", "=")
        out[value] = read_value(stream, next(stream))
    return out


# ---- a measured row ----
def number(value, places=1):
    return round(value, places) if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def row_of(report, day):
    """the measured row a saved report holds, or (None, why not)"""
    logs = report.get("logs") if isinstance(report, dict) else None
    if not isinstance(logs, dict) or not isinstance(logs.get("spec"), str):
        return None, "the saved report holds no comparison with the logs: open a damage tab with a raid boss as the target, type /ll diag, then /reload"
    parse = logs.get("parse") if isinstance(logs.get("parse"), dict) else {}
    spells = []
    for each in logs.get("rows") or []:
        if isinstance(each, dict) and isinstance(each.get("name"), str):
            spells.append({"name": each["name"], "ours": number(each.get("perMinute"), 2), "oursShare": number(each.get("share")),
                           "logs": number(each.get("loggedPerMinute"), 2), "logsShare": number(each.get("loggedShare")),
                           "notInModel": bool(each.get("notInModel")) or None})
    # what the addon picked for the set: its consumables, and the enchant it ranks first slot by slot
    consumes = report.get("consumes") if isinstance(report.get("consumes"), dict) else {}
    picked = [each["name"] for each in consumes.get("picks") or [] if isinstance(each, dict) and isinstance(each.get("name"), str)]
    weighed = report.get("enchants", {}).get("weighed") if isinstance(report.get("enchants"), dict) else None
    first = {}
    for slot, held in (weighed.items() if isinstance(weighed, dict) else []):
        ranked = [each for each in (held.get("rows") if isinstance(held, dict) else None) or []
                  if isinstance(each, dict) and isinstance(each.get("words"), str) and (each.get("worth") or 0) > 0]
        if ranked:
            first[slot] = max(ranked, key=lambda each: each["worth"])["words"]
    row = {
        "consumes": picked or None, "enchants": first or None,
        "day": day, "spec": logs["spec"], "version": report.get("version"), "level": logs.get("level"),
        "mode": report.get("mode"), "game": report.get("build"),
        "ours": number(logs.get("set")), "luckiest": number(logs.get("luckiest")),
        "best": number(parse.get("best"), 0), "tenth": number(parse.get("tenth"), 0), "hundredth": number(parse.get("hundredth"), 0),
        "boss": parse.get("boss") if isinstance(parse.get("boss"), str) else None,
        "spells": [{key: value for key, value in spell.items() if value is not None} for spell in spells],
    }
    return {key: value for key, value in row.items() if value is not None}, None


def measure(path, day=None):
    with open(path, encoding="utf-8", errors="replace") as fh:
        saved = saved_variables(fh.read())
    report = None
    for table in saved.values():
        if isinstance(table, dict) and isinstance(table.get("report"), dict):
            report = table["report"]
    row, why = row_of(report or {}, day or datetime.date.today().isoformat())
    if not row:
        return None, why
    rows = load(MEASURED, {"rows": []})
    # one row a spec, a boss, a mode and a day: a later reading of the same replaces it
    same = lambda each: all(each.get(key) == row.get(key) for key in ("day", "spec", "boss", "mode"))
    rows["rows"] = [each for each in rows["rows"] if not same(each)] + [row]
    with open(MEASURED, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(rows, fh, indent=1, ensure_ascii=False)
        fh.write("\n")
    return row, None


# ---- the kit of the top kills ----
def plain_name(name):
    return re.sub(r"\s*\(Rank \d+\)$", "", name)


def kit(folder):
    """tools/logged_kit.json from the sums of a logs folder; returns it and the buffs the map does not know"""
    import glob
    mapped = load(KIT_MAP)
    names = {}   # a consumable's name -> its item, from Wowhead's list pages where they are here
    for path in sorted(glob.glob(os.path.join(PAGES, "consumables_*.json"))):
        for row in load(path).get("rows", []):
            if isinstance(row.get("name"), str) and isinstance(row.get("id"), int):
                names.setdefault(row["name"], row["id"])
    items = {}
    for table in ("consumables", "weapon"):
        for logged, item in mapped[table].items():
            name, known = (item, None) if isinstance(item, str) else (item[0], item[1])
            items[logged] = [known or names.get(name), name]
    out, unknown = {"items": items, "specs": {}}, {}
    known = set(items) | set(mapped["raid"]) | set(mapped["same"]) | set(mapped["ignore"])
    for path in sorted(glob.glob(os.path.join(folder, "sum-*.json"))):
        summed = load(path)
        klass, spec = summed["spec"].split("/")
        entry = {"kills": summed.get("kills"), "ranks": summed.get("ranks"), "buffs": {}, "debuffs": {}, "temporary": {}, "enchants": {}}
        for table, least in (("buffs", KIT_FROM), ("debuffs", 0.5)):
            for row in summed.get(table) or []:
                name = plain_name(row["name"])
                if row["in"] >= least and row["in"] > entry[table].get(name, [0])[0]:
                    entry[table][name] = [round(row["in"], 2), round(row["uptime"], 2)]
        for name, (share, uptime) in entry["buffs"].items():
            if name not in known and share >= 0.5 and uptime >= 0.9:
                unknown.setdefault(name, []).append(spec)
        for table in ("temporary", "enchants"):
            for slot, rows in (summed.get(table) or {}).items():
                kept = [[name, round(share, 2)] for name, share in rows
                        if share >= 0.1 and name != "(none)" and not re.match(r"^(enchant|temporary) \d+$", name)][:3]
                if kept:
                    entry[table][slot] = kept
        out["specs"]["%s/%s" % (klass.upper(), spec)] = entry
    with open(KIT, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(out, fh, indent=1, ensure_ascii=False, sort_keys=True)
        fh.write("\n")
    return out, unknown


# two stats that are one where the logs name them ("Healing and Spell Damage +8" is our "+8 Spell Power")
SAME_PHRASES = (("healing and spell damage", "spell power"), ("spell damage and healing", "spell power"), ("healing and spell power", "spell power"))


def adds_of(words):
    """what an enchant's words add, whatever their order: "+10 Agility" and "Agility +10" are the same"""
    low = re.sub(r"\s+", " ", words.lower()).strip()
    for phrase, word in SAME_PHRASES:
        low = low.replace(phrase, word)
    found = set()
    for part in re.split(r",|/| and ", low):
        part = part.strip()
        match = re.match(r"^\+?(\d+)%? (.+)$", part) or None
        if match:
            found.add((match.group(1), match.group(2).strip()))
            continue
        match = re.match(r"^(.+?) \+(\d+)%?$", part)
        if match:
            found.add((match.group(2), match.group(1).strip()))
    return frozenset(found)


SAME_WORDS = {"critical strike chance": "crit", "critical": "crit", "critical strike": "crit", "all resistances": "resistance",
              "attack speed": "haste", "weapon damage": "damage"}


def same_words(adds):
    return frozenset((amount, SAME_WORDS.get(word, word)) for amount, word in adds)


def ours():
    """what the addon's own data holds: consumable item ids, buff and debuff names, what its enchants add and are called"""
    consumes = open(os.path.join(ROOT, "Data", "Consumes.lua"), encoding="utf-8").read()
    listed = re.search(r'items = "([^"]*)"', consumes)
    items = {int(entry.split(",")[0]) for entry in listed.group(1).split(";") if entry} if listed else set()
    buffs = set(re.findall(r'name = "([^"]+)"', open(os.path.join(ROOT, "WorldBuffs.lua"), encoding="utf-8").read()))
    adds, called = set(), []
    for name, added, rest in re.findall(r'^E\(\d+, "[^"]*", "([^"]*)", "([^"]*)",(.*)$', open(os.path.join(ROOT, "Data", "Enchants.lua"), encoding="utf-8").read(), re.M):
        says = re.search(r'says = "([^"]*)"', rest)
        for words in (added, says.group(1) if says else ""):
            if adds_of(words):
                adds.add(same_words(adds_of(words)))
        called.append(("%s %s %s" % (name, added, says.group(1) if says else "")).lower())
    return {"items": items, "buffs": buffs, "adds": adds, "called": called}


def enchant_known(name, have):
    found = same_words(adds_of(name))
    if found:
        return found in have["adds"]
    low = re.sub(r"\s*\(.*\)$", "", name.lower())
    return any(low in called for called in have["called"])


def kit_lines(spec, held, mapped, have):
    """the kit block of a spec, and how many of its things the addon's lists lack"""
    entry = held["specs"].get(spec)
    if not entry:
        return [], 0
    missing = 0
    def said(name, share, known):
        nonlocal missing
        missing += 0 if known else 1
        return ("%s %d%%" if known else "**%s %d%% (not in our lists)**") % (name, round(100 * share))
    same = mapped["same"]
    consumables, weapon, raid, boss = {}, [], [], []
    for name, (share, uptime) in sorted(entry["buffs"].items(), key=lambda each: -each[1][0]):
        if share < KIT_SHOWN:
            continue
        if name in mapped["consumables"]:
            item, called = held["items"].get(name) or [None, mapped["consumables"][name]]
            known = called == "food" or (item in have["items"])
            if called not in consumables:   # (two buffs of one thing: the first, the more common)
                consumables[called] = said("Food (Well Fed)" if called == "food" else called, share, known)
        elif name in mapped["raid"] or name in same:
            raid.append(said(name, share, same.get(name, name) in have["buffs"]))
    for name, (share, uptime) in sorted(entry["debuffs"].items(), key=lambda each: -each[1][0]):
        if name in mapped["debuffs"]:
            boss.append(said(name, share, name in have["buffs"]))
    for slot, rows in sorted(entry["temporary"].items()):
        for name, share in rows:
            if share >= KIT_SHOWN:
                item, called = held["items"].get(name) or [None, name]
                weapon.append("%s: %s" % (slot, said(called, share, item in have["items"])))
    enchants = []
    for slot in ("Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Legs", "Feet", "Main hand", "Off hand", "Ranged / relic"):
        rows = [each for each in entry["enchants"].get(slot, []) if each[1] >= KIT_SHOWN][:2]
        if rows:
            enchants.append("%s: %s" % (slot, ", ".join(said(name, share, enchant_known(name, have)) for name, share in rows)))
    lines = ["Kit in the top kills (share of the kills that had it):", ""]
    for head, things in (("Consumables", list(consumables.values())), ("On the weapon", weapon), ("Raid buffs", raid),
                         ("On the boss", boss), ("Enchants", enchants)):
        if things:
            lines.append("- %s: %s" % (head, "; ".join(things)))
    return lines + [""], missing


# ---- the page ----
def load(path, default=None):
    if not os.path.exists(path):
        return default
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def logged():
    """{ "CLASS/Spec": [(spell, casts a minute, per cent of the damage)] }, and the day the logs were read"""
    text = open(LOGS, encoding="utf-8").read()
    read = re.search(r'read = "([^"]+)"', text)
    out = {}
    for match in re.finditer(r'\["([A-Z]+/[A-Za-z]+)"\] = \{(.*?)\n        \},', text, re.S):
        out[match.group(1)] = [(name, float(pace), float(share))
                               for name, pace, share in re.findall(r'\{ "([^"]+)", ([\d.]+), ([\d.]+) \}', match.group(2))]
    return out, read.group(1) if read else "?"


def title(spec):
    klass, name = spec.split("/")
    name = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", name)
    return "%s %s" % (name, klass.capitalize())


def gap_lines(gaps):
    order = {status: index for index, status in enumerate(STATUSES)}
    lines = ["| Status | Gap | What shows it | Size |", "|---|---|---|---|"]
    for gap in sorted(gaps, key=lambda each: order[each["status"]]):
        status = STATUS_WORDS[gap["status"]] + (" " + gap["since"] if gap.get("since") else "")
        lines.append("| %s | %s | %s | %s |" % (status, gap["gap"], gap.get("evidence", ""), gap.get("size", "")))
    return lines


def measured_lines(rows):
    lines = []
    for row in sorted(rows, key=lambda each: each.get("day", ""), reverse=True):
        head = "**%s, %s%s**: ours %s" % (row.get("day"), row.get("boss") or "no logged boss",
                                           " (best gear)" if row.get("mode") == "bis" else "", row.get("ours", "?"))
        if row.get("luckiest"):
            head += ", luckiest %s" % row["luckiest"]
        if row.get("best"):
            head += "; logged best %d, 10th %s, 100th %s" % (row["best"], row.get("tenth", "?"), row.get("hundredth", "?"))
            if row.get("ours"):
                head += "; ours is %d%% of the best" % round(100 * row["ours"] / row["best"])
        lines += [head + (" (addon %s, level %s)" % (row.get("version", "?"), row.get("level", "?"))), "",
                  "| Spell | Ours a minute | Logs a minute | Our share | Logs' share | |", "|---|---|---|---|---|---|"]
        for spell in row.get("spells", []):
            ours, logs = spell.get("ours"), spell.get("logs")
            mark = ""
            if spell.get("notInModel"):
                mark = "not in our number"
            elif ours is not None and logs and abs(ours - logs) / logs > OFF_BY:
                mark = "%+d%%" % round(100 * (ours - logs) / logs)
            show = lambda value, unit="": "" if value is None else "%s%s" % (value, unit)
            lines.append("| %s | %s | %s | %s | %s | %s |" % (spell["name"], show(ours), show(logs), show(spell.get("oursShare"), "%"),
                                                           show(spell.get("logsShare"), "%"), mark))
        lines.append("")
        # beside the kit of the top kills above: what the addon picked for this set
        if row.get("consumes"):
            lines += ["Consumables the addon picked: " + "; ".join(row["consumes"]) + ".", ""]
        if row.get("enchants"):
            lines += ["Enchants the addon ranks first: " + "; ".join("%s %s" % (slot, row["enchants"][slot]) for slot in sorted(row["enchants"])) + ".", ""]
    return lines


def build():
    gaps, rows = load(GAPS), load(MEASURED, {"rows": []})["rows"]
    specs, read = logged()
    held, mapped, have = load(KIT, {"items": {}, "specs": {}}), load(KIT_MAP), ours()
    blocks = {spec: kit_lines(spec, held, mapped, have) for spec in specs}
    for gap in gaps["all"] + [each for listed in gaps["specs"].values() for each in listed]:
        if gap.get("status") not in STATUSES or not gap.get("gap"):
            raise ValueError("a gap needs its words and a status of %s: %r" % (", ".join(STATUSES), gap))
    unknown = sorted(set(gaps["specs"]) - set(specs))
    if unknown:
        raise ValueError("tools/gaps.json names specs the logs table has not: %s" % ", ".join(unknown))
    counted = lambda listed, status: sum(1 for each in listed if each["status"] == status)
    everything = gaps["all"] + [each for listed in gaps["specs"].values() for each in listed]
    lines = ["# Where the number differs from the logs and from other sims", "",
             "<!-- Made by tools/gen_gaps.py from tools/gaps.json, tools/measured.json and Data/Logs.lua. Do not edit by hand. -->", ""]
    lines += gaps["about"] + [""]
    lines += ["%d gaps listed: %d open, %d not checked, %d built, %d left out on purpose. %d measured rows. Logs read %s." % (
        len(everything), counted(everything, "open"), counted(everything, "unchecked"), counted(everything, "built"),
        counted(everything, "wont"), len(rows), read), ""]
    lacking = sum(missing for _, missing in blocks.values())
    lines += ["The kit of the top kills (consumables, what is on the weapon, raid buffs, debuffs on the boss, enchants) is listed spec by spec; "
              "a thing the addon's own lists do not hold is in bold: %d of them over the %d specs." % (lacking, len(specs)), ""]
    lines += ["## Compared with", "", "| What | How it works | How ours is set against it | Last checked |", "|---|---|---|---|"]
    for sim in gaps["sims"]:
        lines.append("| %s | %s | %s | %s |" % (sim["name"], sim["what"], sim["compared"], sim["checked"]))
    lines += ["", "## Every spec", ""] + gap_lines(gaps["all"]) + [""]
    for spec in sorted(specs):
        lines += ["## " + title(spec), ""]
        top = [(name, pace, share) for name, pace, share in specs[spec] if share >= SHARE_FROM]
        lines += ["Top logged kills: " + "; ".join("%s %s%%%s" % (name, ("%.1f" % share).rstrip("0").rstrip("."),
                                                                 " (%s a minute)" % ("%.1f" % pace).rstrip("0").rstrip(".") if pace > 0 else "")
                                                   for name, pace, share in top) + ".", ""]
        if gaps["specs"].get(spec):
            lines += gap_lines(gaps["specs"][spec]) + [""]
        else:
            lines += ["No gap of its own listed yet.", ""]
        lines += blocks[spec][0]
        mine = [row for row in rows if row.get("spec") == spec]
        lines += measured_lines(mine) if mine else ["Not measured yet: no saved report of this spec against a logged raid boss.", ""]
    return "\n".join(lines).rstrip("\n") + "\n"


def main(argv):
    command = argv[1] if len(argv) > 1 else "build"
    if command == "measure":
        if len(argv) < 3:
            print(__doc__)
            return 2
        row, why = measure(argv[2], argv[3] if len(argv) > 3 else None)
        if not row:
            print("No row added:", why)
            return 1
        print("Added: %s, %s: ours %s against a best logged %s (%d spells)" % (
            row["spec"], row.get("boss") or "no logged boss", row.get("ours"), row.get("best"), len(row["spells"])))
    elif command == "kit":
        if len(argv) < 3:
            print(__doc__)
            return 2
        held, unknown = kit(argv[2])
        print("%d specs -> %s" % (len(held["specs"]), os.path.normpath(KIT)))
        for name, where in sorted(held["items"].items()):
            if not where[0] and where[1] != "food":
                print("  no item found for %r (%s): name it in tools/kit_map.json as [name, item id]" % (name, where[1]))
        for name, where in sorted(unknown.items(), key=lambda each: -len(each[1])):
            print("  not in tools/kit_map.json, up all fight in over half the kills of %d specs: %s (%s)" % (len(where), name, ", ".join(where[:4])))
    elif command not in ("build", "check"):
        print(__doc__)
        return 2
    page = build()
    if command == "check":
        now = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
        if now.replace("\r\n", "\n") != page:
            print("docs/SIM_GAPS.md is not what tools/gen_gaps.py builds: run it")
            return 1
        print("docs/SIM_GAPS.md is in step")
        return 0
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(page)
    print("%d bytes -> %s" % (len(page.encode("utf-8")), os.path.normpath(OUT)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
