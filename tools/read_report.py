"""Reads a sim report a player pasted (Feedback.lua: '/ll report', the Report button).

    python tools/read_report.py report.txt        a file holding the pasted text
    python tools/read_report.py                   paste it, then end the input (Ctrl+Z Enter on Windows)
    python tools/read_report.py --json report.txt the details as JSON, for another script

The report is a few readable lines and one details line that starts with "LLF1!": sections joined by
"!", each "<key>=<body>"; a body is records joined by ";", a record is "key:value" pairs joined by ",";
a dotted key is a table inside a table. Feedback.lua's head says which sections there are. Nothing in the
text is run: it is cut up and printed.
"""
import json
import re
import sys

TAG = "LLF1"
# Feedback.lua's SHORT, the other way round
LONG = {
    "i": "id", "n": "name", "k": "kind", "s": "school", "cd": "cooldown", "c": "cost", "t": "cast", "bt": "baseCast",
    "f": "flat", "a": "amount", "co": "coefficient", "u": "uses", "e": "each", "p": "power", "w": "weapon", "o": "over",
    "b": "boost",
}
HEAD = {
    "v": "addon version", "g": "game build", "loc": "locale", "cl": "class", "rc": "race", "lv": "level", "sp": "build",
    "pt": "points", "ro": "role", "un": "unit", "sim": "sim, picked set", "now": "sim, as worn", "seen": "seen in game",
    "pl": "place", "ag": "against", "nm": "no model because",
}
TITLES = [
    ("h", "Who and what"), ("tg", "Target"), ("pa", "What the number is made of"), ("ab", "Abilities as they were read"),
    ("st", "What the model started from"), ("tk", "A tank's set by the attack table (the sheet; T... the table; W... a point's worth)"), ("it", "Picked pieces (slot: item / enchant / bonus ids)"),
    ("wo", "Worn pieces that differ"), ("w", "Weights"), ("ot", "Potion, Life Tap, skipped, procs"), ("ra", "Rates"),
]
RECORDS = {"pa", "ab"}
SLOTS = {1: "Head", 2: "Neck", 3: "Shoulder", 5: "Chest", 6: "Waist", 7: "Legs", 8: "Feet", 9: "Wrist", 10: "Hands",
         11: "Finger 1", 12: "Finger 2", 13: "Trinket 1", 14: "Trinket 2", 15: "Back", 16: "Main hand", 17: "Off hand",
         18: "Ranged"}


def value_of(text):
    if text == "T":
        return True
    try:
        number = float(text)
    except ValueError:
        return text.replace("+", " ")
    return int(number) if number == int(number) and "." not in text else number


def record(text, short):
    out = {}
    for pair in text.split(","):
        if ":" not in pair:
            continue
        key, value = pair.split(":", 1)
        if short:
            first, _, rest = key.partition(".")
            key = LONG.get(first, first) + (("." + rest) if rest else "")
        out[key] = value_of(value)
    return out


def unpack(text):
    """({section key: dict or list of dicts}, [the readable lines], [sections left out])"""
    lines = [line.strip() for line in text.replace("\r", "").split("\n") if line.strip()]
    block = ""
    readable = []
    for line in lines:
        found = re.search(re.escape(TAG) + r"!.*", line)
        if found:
            block = found.group(0)
            if line[:found.start()].strip():
                readable.append(line[:found.start()].strip())
        elif block and not re.match(r"^[A-Za-z ]+:", line):
            block += line  # a details line a chat program broke in two
        else:
            readable.append(line)
    if not block:
        raise SystemExit("no details line (it starts with %s!) in the text" % TAG)
    sections, cut = {}, []
    for part in block.split("!")[1:]:
        if "=" not in part:
            continue
        key, body = part.split("=", 1)
        if key == "cut":
            cut = body.split(",")
        elif key in RECORDS:
            sections[key] = [record(each, True) for each in body.split(";") if each]
        elif key in ("it", "wo"):
            sections[key] = dict(pair.split(":", 1) for pair in body.split(",") if ":" in pair)
        else:
            sections[key] = record(body, False)
    return sections, readable, cut


def show(sections, readable, cut):
    for line in readable:
        print(line)
    for key, title in TITLES:
        if key not in sections:
            continue
        print()
        print("== " + title)
        body = sections[key]
        if key == "h":
            for name, value in body.items():
                print("  %-18s %s" % (HEAD.get(name, name), value))
        elif key in RECORDS:
            for row in body:
                name = row.pop("name", "?")
                print("  %-22s %s" % (name, "  ".join("%s=%s" % pair for pair in row.items())))
        elif key in ("it", "wo"):
            for slot, item in sorted(body.items(), key=lambda pair: int(pair[0]) if pair[0].isdigit() else 99):
                ids = item.split("/")
                words = "item %s" % ids[0]
                if len(ids) > 1 and ids[1] != "0":
                    words += ", enchant %s" % ids[1]
                if len(ids) > 2:
                    words += ", bonus %s" % " ".join(ids[2:])
                print("  %-10s %s   wowhead.com/forever/item=%s" % (SLOTS.get(int(slot) if slot.isdigit() else 0, slot), words, ids[0]))
        elif key == "w":
            for name, value in sorted(body.items(), key=lambda pair: -pair[1] if isinstance(pair[1], (int, float)) else 0):
                print("  %-18s %s" % (name, value))
        else:
            for name, value in body.items():
                print("  %-28s %s" % (name, value))
    other = [key for key in sections if key not in dict(TITLES)]
    for key in other:
        print()
        print("== section %s (this reader does not know it)" % key)
        print("  %s" % sections[key])
    if cut:
        print()
        print("LEFT OUT to fit one message: %s  (ask for '/ll report whole')" % ", ".join(cut))
    head = sections.get("h", {})
    if isinstance(head.get("sim, picked set", head.get("sim")), (int, float)) and isinstance(head.get("seen"), (int, float)):
        sim, seen = head["sim"], head["seen"]
        print()
        print("Sim %s against %s seen: %+.0f%%" % (sim, seen, (sim / seen - 1) * 100))


def main():
    args = [arg for arg in sys.argv[1:] if not arg.startswith("--")]
    if args:
        with open(args[0], encoding="utf-8") as fh:
            text = fh.read()
    else:
        text = sys.stdin.read()
    sections, readable, cut = unpack(text)
    if "--json" in sys.argv:
        print(json.dumps({"lines": readable, "sections": sections, "cut": cut}, indent=2, ensure_ascii=False))
    else:
        show(sections, readable, cut)


if __name__ == "__main__":
    main()
