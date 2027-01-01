"""Checks tools/gen_gaps.py: a measured row is made of a saved report's comparison with the logs, a
character's name never gets into it, and docs/SIM_GAPS.md is what the script builds.

    python tests/test_gen_gaps.py
"""
import json, os, sys, tempfile
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
scratch = tempfile.mkdtemp()
sys.path.insert(0, os.path.join(root, "tools"))
import gen_gaps
saved = os.path.join(scratch, "fake_saved.lua")
open(saved, "w", encoding="utf-8").write('''
LoadoutLabForeverDB = {
["report"] = {
["character"] = "Somebody Secret",
["version"] = "dev",
["build"] = "1.60.1.71619",
["mode"] = "mine",
["consumes"] = {
["picks"] = {
{
["name"] = "Elixir of the Mongoose",
["kind"] = "elixir",
}, -- [1]
{
["name"] = "Winterfall Firewater",
}, -- [2]
},
},
["enchants"] = {
["weighed"] = {
["Head"] = {
["rows"] = {
{
["worth"] = 1.5,
["words"] = "+1% Haste",
}, -- [1]
{
["worth"] = 2.5,
["words"] = "+8 Agility",
}, -- [2]
{
["worth"] = 0,
["words"] = "+1% Dodge",
}, -- [3]
},
},
},
},
["logs"] = {
["spec"] = "SHAMAN/Enhancement",
["set"] = 870.44,
["luckiest"] = 982.26,
["level"] = 60,
["parse"] = {
["best"] = 1171,
["tenth"] = 1098,
["hundredth"] = 1019,
["boss"] = "The Wild King",
["luck"] = 2.15,
},
["rows"] = {
{
["name"] = "Stormstrike",
["perMinute"] = 6.01,
["share"] = 21.33,
["loggedPerMinute"] = 7.08,
["loggedShare"] = 5.9,
}, -- [1]
{
["name"] = "Lightning Bolt",
["perMinute"] = 2.2,
["share"] = 5,
["loggedPerMinute"] = 4.47,
["loggedShare"] = 11.8,
}, -- [2]
{
["name"] = "Fire \\"Nova\\"",
["loggedPerMinute"] = 6.82,
["loggedShare"] = 12.1,
["notInModel"] = true,
}, -- [3]
},
},
},
["chars"] = {
["Somebody Secret - Realm"] = {
},
},
}
OtherVariable = nil
''')
gen_gaps.MEASURED = os.path.join(scratch, "fake_measured.json")
if os.path.exists(gen_gaps.MEASURED): os.remove(gen_gaps.MEASURED)
row, why = gen_gaps.measure(saved, "2026-12-27")
assert why is None, why
assert row["spec"] == "SHAMAN/Enhancement" and row["boss"] == "The Wild King" and row["ours"] == 870.4 and row["luckiest"] == 982.3 and row["best"] == 1171 and row["level"] == 60, row
assert row["spells"][2] == {"name": 'Fire "Nova"', "logs": 6.82, "logsShare": 12.1, "notInModel": True}, row["spells"][2]
gen_gaps.measure(saved, "2026-12-27")   # the same again: still one row
gen_gaps.measure(saved, "2026-12-28")   # another day: a second
rows = json.load(open(gen_gaps.MEASURED, encoding="utf-8"))["rows"]
assert len(rows) == 2, len(rows)
text = open(gen_gaps.MEASURED, encoding="utf-8").read()
assert "Secret" not in text and "Realm" not in text, "a character's name got into the rows"
page = gen_gaps.build()
assert "**2026-12-28, The Wild King**: ours 870.4, luckiest 982.3; logged best 1171, 10th 1098, 100th 1019; ours is 74% of the best (addon dev, level 60)" in page, [l for l in page.splitlines() if "Wild King" in l][:3]
assert "| Lightning Bolt | 2.2 | 4.47 | 5% | 11.8% | -51% |" in page
assert '| Fire "Nova" |  | 6.82 |  | 12.1% | not in our number |' in page
assert "| Stormstrike | 6.01 | 7.08 | 21.3% | 5.9% |  |" in page
assert "Consumables the addon picked: Elixir of the Mongoose; Winterfall Firewater." in page
assert "Enchants the addon ranks first: Head +8 Agility." in page, "the one of the most worth"
assert "Secret" not in page

# the kit of the top kills: what the logs call a thing against the addon's own lists
adds = gen_gaps.adds_of
assert adds("+10 Agility") == adds("Agility +10") == frozenset({("10", "agility")})
assert gen_gaps.same_words(adds("Healing and Spell Damage +8")) == gen_gaps.same_words(adds("+8 Spell Power"))
assert gen_gaps.same_words(adds("Spell Power +6 and Armor +40")) == gen_gaps.same_words(adds("+6 Spell Power/+40 Armor"))
assert adds("Crusader") == frozenset()
have = {"items": {13452, 20750}, "buffs": {"Sunder Armor", "Power Word: Fortitude"}, "adds": {gen_gaps.same_words(adds("+10 Agility"))},
        "called": ["enchant weapon - crusader  "]}
assert gen_gaps.enchant_known("Agility +10", have) and not gen_gaps.enchant_known("Agility +15", have)
assert gen_gaps.enchant_known("Crusader", have) and not gen_gaps.enchant_known("Lifestealing", have)
held = {"items": {"Elixir of the Mongoose": [13452, "Elixir of the Mongoose"], "Supreme Power": [13512, "Flask of Supreme Power"],
                  "Wizard Oil": [20750, "Wizard Oil"]},
        "specs": {"MAGE/Fire": {"buffs": {"Elixir of the Mongoose": [1.0, 1.0], "Supreme Power": [0.9, 1.0], "Well Fed": [1.0, 1.0],
                                           "Prayer of Fortitude": [0.8, 1.0], "Heating Up": [1.0, 0.5], "Juju Power": [0.2, 1.0]},
                                "debuffs": {"Sunder Armor": [1.0, 0.98], "Gift of Arthas": [0.88, 0.9], "Rend": [0.9, 0.6]},
                                "temporary": {"Main hand": [["Wizard Oil", 0.97]]},
                                "enchants": {"Hands": [["Agility +10", 0.6], ["Agility +15", 0.35], ["Strength +5", 0.2]]}}}}
mapped = {"consumables": {"Elixir of the Mongoose": "Elixir of the Mongoose", "Supreme Power": "Flask of Supreme Power", "Well Fed": "food",
                          "Juju Power": ["Juju Power", 12451]},
          "weapon": {"Wizard Oil": "Wizard Oil"}, "raid": ["Battle Shout"], "same": {"Prayer of Fortitude": "Power Word: Fortitude"},
          "debuffs": ["Sunder Armor", "Gift of Arthas"], "ignore": ["Heating Up"]}
lines, missing = gen_gaps.kit_lines("MAGE/Fire", held, mapped, have)
assert lines[2] == "- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 100%; **Flask of Supreme Power 90% (not in our lists)**", lines[2]
assert lines[3] == "- On the weapon: Main hand: Wizard Oil 97%"
assert lines[4] == "- Raid buffs: Prayer of Fortitude 80%", "a group version is the buff our list names"
assert lines[5] == "- On the boss: Sunder Armor 100%; **Gift of Arthas 88% (not in our lists)**", "a debuff that raises no damage is not listed"
assert lines[6] == "- Enchants: Hands: Agility +10 60%, **Agility +15 35% (not in our lists)**", lines[6]
assert missing == 3 and "Juju" not in " ".join(lines) and "Heating Up" not in " ".join(lines)
assert gen_gaps.kit_lines("MAGE/Frost", held, mapped, have) == ([], 0)
# every consumable and weapon thing of the map is named to an item: none silently unknown
real = json.load(open(os.path.join(root, "tools", "logged_kit.json"), encoding="utf-8"))
# (every spec the page has a block for has its kit; since the weekly logs round of 2026-12-30 the healers and the
# tanks are read too - 28 specs - though the page speaks of the 20 damage specs only)
paged = json.load(open(os.path.join(root, "tools", "gaps.json"), encoding="utf-8"))["specs"]
assert len(paged) == 20 and all(spec in real["specs"] for spec in paged), sorted(set(paged) - set(real["specs"]))
assert all(item[0] or item[1] == "food" for item in real["items"].values()), real["items"]
# a report with no logs section: no row, and why
open(saved, "w", encoding="utf-8").write('LoadoutLabForeverDB = {\n["report"] = {\n["class"] = "SHAMAN",\n},\n}\n')
row, why = gen_gaps.measure(saved)
assert row is None and "holds no comparison" in why
# the page in the repository is the one the script builds
gen_gaps.MEASURED = os.path.join(root, "tools", "measured.json")
assert open(gen_gaps.OUT, encoding="utf-8").read().replace("\r\n", "\n") == gen_gaps.build(), "docs/SIM_GAPS.md is stale: python tools/gen_gaps.py"
print("gen_gaps: ok")
