"""Writes Data/Logs.lua: what the top kills of Forever's public logs show, spec by spec.

    python tools/gen_logs.py <folder of the logs' summaries>

In: the `sum-<Class>-<Spec>.json` files a reader of forever.warcraftlogs.com's own API wrote (one a
spec: the hundred best kills of every raid boss by their damage a second, and what was cast in the ten
best of six of them). The reader and its data are not part of this repository; only numbers, boss
names and spell names come out of it - no player, guild or report is named anywhere.

Out, a spec:
  parses[boss's encounter id] = { the best kill's DPS, the 10th's, the 50th's, the 100th's, seconds }
  casts = { { spell, casts a minute (0: not something cast), per cent of the damage }, ... } - what at
          least half of the kills read in detail used, the biggest share first
  luck  = how lucky the LUCKIEST kill read in detail was, in spreads (standard deviations) of chance:
          every kill's crit share over all its hits is set against the usual of its own boss's kills,
          in units of what chance alone does to that many hits; the highest of the spec is taken, and
          divided by how much wider the kills scatter than chance explains (gear and talents differ).
          Kept between 1.28 (one fight in ten) and 3.5. It is the addon's "luckiest" fight.

THE USER'S ASKS (2026-12-27): "deep trawl through the warcraft forever public logs available for dps
specs and really tailor our rotations, consumes, buffs, etc. to what is actually being used", and
"would be cool to show the 100 parse in a fight is this much dps and set that as like the max
percentile".
"""
import glob
import json
import math
import statistics
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Data", "Logs.lua")
MOST = 12          # spells a spec
LEAST_IN = 0.5     # of the kills read in detail
LEAST_SHARE = 0.005


def quoted(text):
    return '"' + str(text).replace("\\", "\\\\").replace('"', '\\"') + '"'


def plain(name):
    return re.sub(r"\s*\(Rank \d+\)$", "", name or "")


LEAST_LUCK, MOST_LUCK = 1.2816, 3.5


def luck_of(folder, stem):
    """How many spreads out the luckiest kill of a spec was (see the top of the file); None without kills."""
    scores = []
    for path in sorted(glob.glob(os.path.join(folder, "kills", stem + "-*.json"))):
        with open(path, encoding="utf-8") as fh:
            kills = list(json.load(fh).values())
        rows = []
        for kill in kills:
            hits = crits = 0
            for row in kill.get("damage") or []:
                if row.get("name") == "Pet":
                    continue
                landed = row.get("hitCount") or 0
                if landed > 0:
                    hits += landed
                    crits += row.get("critHitCount") or 0
            if hits >= 20:
                rows.append((crits / hits, hits))
        if len(rows) < 5:
            continue
        usual = statistics.median(share for share, _ in rows)
        if not 0 < usual < 1:
            continue
        scores.extend((share - usual) / math.sqrt(usual * (1 - usual) / hits) for share, hits in rows)
    if len(scores) < 10:
        return None
    wider = max(1.0, statistics.pstdev(scores))
    return round(min(MOST_LUCK, max(LEAST_LUCK, max(scores) / wider)), 2)


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    folder = argv[1]
    specs, bosses, day = [], {}, ""
    for path in sorted(glob.glob(os.path.join(folder, "sum-*.json"))):
        with open(path, encoding="utf-8") as fh:
            read = json.load(fh)
        day = max(day, time.strftime("%Y-%m-%d", time.localtime(os.path.getmtime(path))))
        klass, spec = read["spec"].split("/")
        parses = {}
        for row in read.get("spread") or []:
            bosses[row["id"]] = row["name"]
            parses[row["id"]] = (row["top"], row["tenth"], row["fiftieth"], row["last"], row["seconds"])
        # a spell's cast and its hit can be two spells of one name (Fire Nova: the cast, and the burst that
        # lands), and its ranks are several: by name, the casts of the one most cast and the shares together
        named = {}
        for ability in read.get("abilities") or []:
            name = plain(ability.get("name"))
            if not name:
                continue
            row = named.setdefault(name, {"pace": 0, "share": 0, "in": 0})
            row["pace"] = max(row["pace"], ability.get("castsPerMinute") or 0)
            row["share"] += ability.get("share") or 0
            row["in"] = max(row["in"], ability.get("in") or 0)
        casts = [(name, row["pace"], round(100 * row["share"], 1)) for name, row in named.items()
                 if row["in"] >= LEAST_IN and row["share"] >= LEAST_SHARE]
        casts.sort(key=lambda row: (-row[2], row[0]))
        casts = casts[:MOST]
        if parses:
            specs.append((klass.upper(), spec, read.get("kills") or 0, read.get("ranks") or 0, parses, casts,
                          luck_of(folder, klass + "-" + spec)))
    out = [
        "-- Generated by tools/gen_logs.py from the top kills of Forever's public logs (forever.warcraftlogs.com,",
        "-- read through its own API). Do not edit by hand. %d specs; read %s." % (len(specs), day),
        "-- Numbers, boss names and spell names only: no player, guild or report is named.",
        "local _, ns = ...",
        "",
        "ns.LogData = {",
        "    read = %s," % quoted(day),
        "    bosses = {",
    ]
    for encounter in sorted(bosses):
        out.append("        [%d] = %s," % (encounter, quoted(bosses[encounter])))
    out.append("    },")
    out.append("    -- parses[encounter] = { best, 10th, 50th, 100th (DPS), the median kill's seconds }")
    out.append("    -- casts = { { spell, casts a minute, per cent of the damage }, ... }")
    out.append("    -- luck = how many spreads of chance out the luckiest kill read of the spec was (the addon's \"luckiest\" fight)")
    out.append("    specs = {")
    for klass, spec, kills, ranks, parses, casts, luck in specs:
        out.append("        [%s] = {" % quoted(klass + "/" + spec))
        out.append("            kills = %d, ranks = %d,%s" % (kills, ranks, " luck = %s," % luck if luck else ""))
        out.append("            parses = {")
        for encounter in sorted(parses):
            out.append("                [%d] = { %s }," % (encounter, ", ".join(str(value) for value in parses[encounter])))
        out.append("            },")
        out.append("            casts = {")
        for name, pace, share in casts:
            out.append("                { %s, %s, %s }," % (quoted(name), ("%.2f" % pace).rstrip("0").rstrip("."), ("%.1f" % share).rstrip("0").rstrip(".")))
        out.append("            },")
        out.append("        },")
    out.append("    },")
    out.append("}")
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out) + "\n")
    print(len(specs), "specs,", len(bosses), "bosses,", os.path.getsize(OUT), "bytes ->", os.path.normpath(OUT))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
