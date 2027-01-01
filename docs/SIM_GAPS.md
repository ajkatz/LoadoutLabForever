# Where the number differs from the logs and from other sims

<!-- Made by tools/gen_gaps.py from tools/gaps.json, tools/measured.json and Data/Logs.lua. Do not edit by hand. -->

Loadout Lab Forever's DPS number is a formula, not a played-out fight: each ability is used as often as its cooldown and what pays for it allow, the best for its time first, against ONE enemy, at every crit's and proc's own rate. It is made to rank gear. This page keeps track of where that number differs from what the top kills of Forever's public logs show and from what other sims model, so the gaps are known and closed in order of size.

How it is kept: the list of gaps is `tools/gaps.json`, changed in the same round that changes the model. The measured rows come from a saved report of a real character (`/ll diag` on a damage tab with a raid boss as the target, `/reload`, then `python tools/gen_gaps.py measure <saved file>`): the set's number against the best logged kill, and casts a minute spell by spell, ours beside the logs'. A row names a spec and a level, never a character.

Read a logged number for what it is: a raid kill, fully buffed, with consumables and the raid's debuffs on the boss, often with more than one enemy in reach, and a lucky one. A gap's size is the share of the logged damage it stands for, where the logs tell it.

76 gaps listed: 24 open, 23 not checked, 27 built, 2 left out on purpose. 0 measured rows. Logs read 2026-12-31.

The kit of the top kills (consumables, what is on the weapon, raid buffs, debuffs on the boss, enchants) is listed spec by spec; a thing the addon's own lists do not hold is in bold: 60 of them over the 20 specs.

## Compared with

| What | How it works | How ours is set against it | Last checked |
|---|---|---|---|
| Forever's public logs (forever.warcraftlogs.com) | Real kills: the 100 best of every raid boss by spec, and ten of them a boss read spell by spell | Best / 10th / 100th kill on the target's row in game; casts a minute and share of the damage per spell in `/ll model` and in the measured rows below | 2026-12-27 (20 damage specs, about 1,190 kills); weekly since 2026-12-30 (healers and tanks added, week set against week, a blind-spot list) |
| WoWSims Forever (github.com/wowsims/forever) | A played-out simulation, thousands of fights, every spell from the game's own tables; the engine behind every public Forever sim | Its measured rules are the reference for ours (attack table, resistance, regeneration, pets, ranks): nine of them applied 2026-12-24, Banes 2026-12-27. Numbers are not compared: it has no reading of a character as the game shows it | 2026-12-27 |
| Summary sites (talentsforever.com, forevermeta.gg, kami-labs.fr) | Median DPS / HPS per spec and boss, taken from the same logs | Only a range check of a spec's total; nothing about rotations, buffs or gear | 2026-12-26 |

## Every spec

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | More than one enemy in reach: what is cast on each enemy in turn (a damage over time on every one), Sweeping Strikes, Blade Flurry, and swapping to a second enemy are not counted | Measured per boss, week of 2026-12-30 (the share of a spec's logged damage that lands on other enemies than the one most hit): Bandalar, Summit Guardian 12-46% (19 specs), Umbrinoth 14-43% (17 specs), Nythus the Dreambound 10-22% (7 specs), The Wild King 13-25% (4 specs); under a tenth on every other boss. Built 2026-12-31 ('Enemies in reach', `/ll enemies`): a spell or strike whose own words reach several (Chain Lightning, Cleave, Whirlwind, Multi-Shot, a fire totem, Arcane Explosion, Hellfire, Hurricane, Volley) counts on each enemy in reach, and the logs' count is the one in use on those four bosses. What is left is this row. The wordings read are Classic's: a Forever spell worded otherwise counts on one enemy | unknown: the part of that 10-46% that is not a spell landing on several at once |
| open | Debuffs on the boss that are no ticks under Natural buffs: Gift of Arthas, Judgement of the Crusader, Shadow Weaving, Shadow Vulnerability (Improved Shadow Bolt), Hemorrhage, Winter's Chill, Fire Vulnerability (Improved Scorch) | On the boss in 65-97% of the kills (the first five); bold in every spec's kit block below |  |
| open | Explosives (Goblin Sapper Charge, Dense Dynamite) are not in the number | Sappers in 41% of the kills | 0.3-1.4% |
| open | A built character ('/ll as <class> <level>', '/ll as target') has no talents: none of a spec's talent abilities (Hemorrhage, Death Mark, Mortal Strike, Stormstrike...) and none of its passive talents are in its number. Its number ranks gear for the class; it is far below a real character's, and what scales with the rest (attack power, crit) is worth too little next to a flat effect (Fiery Weapon ranked first for a built rogue's off hand) | Field report 2026-12-29: a built level 60 Subtlety rogue in best-in-slot gear at 203 DPS, where the logs' 100th best Subtlety kill of a Barrow Deeps boss is 800 to 1,500; talent abilities are 42% of the logged Subtlety damage | more than half of the number |
| open | A tank's damage heavy set is chosen by damage, not threat: the threat a Sunder Armor, a Revenge, a Shield Slam or a stance adds beyond its damage is not counted | His pick 2026-12-29 ('Most damage above a health floor'); the model has no threat |  |
| open | Marks on the boss that add so much to every hit, or a crit chance: Gift of Arthas, Hemorrhage, Judgement of the Crusader, Winter's Chill | Gift of Arthas on the boss in 85% of the top kills, Hemorrhage in 78%; the model has no slot for 'so much more a hit' | under 1% for a slow weapon, more for many small hits |
| open | Talent moves weigh only the talents whose words the model reads | A stat, health or mana by a per cent, a chance to hit or crit, regen while casting and the procs it knows are weighed. What a talent does inside a spell's own numbers (its damage, cast, cooldown or cost) is in the spellbook with your real talents and cannot be taken out or put in: such a talent is never moved and is named 'not weighed'. A talent with two effects is weighed by the part that is read |  |
| not checked | Blackhand's Breadth and Judgement of Fury on the boss | In 98% and 64% of the top kills (up 27% and 18% of the fight); nothing we have read says what they do. The addon now asks the game (the saved report's `learn`) |  |
| not checked | Healing specs were never set against the logs | Read in full 2026-12-30 (60 top kills a spec). What the healing is made of: restoration shaman Chain Heal 68%, Healing Wave 15%, Riptide 13%; Discipline Power Word: Shield 55%, Penance 16%, Prayer of Healing 10%; Holy priest Renew 35%, Prayer of Mending 30%, Power Word: Shield 13%; restoration druid Regrowth 37%, Rejuvenation 30%, Wild Growth 17%, Bloom 10%; Holy paladin Holy Light 36%, Light's Vigil 24%, Flash of Light 24%, Holy Shock 15%. Our healing number is what one healer can do on one target flat out; a logged number is what the raid needed. The two were never compared |  |
| built 2026-12-27 (the row sets your luckiest fight against the best kill) | The number is the average fight; a best logged kill is a lucky one | Swing crits of the ten best kills of one boss ran from 26% to 42% |  |
| built 2026-12-27 (Judgement of Wisdom, Dark and Demonic Runes) | Half of the number is paced by mana; the top kills are not mana-bound (potions, runes, Judgement of Wisdom) | Enhancement bench 2026-12-27: 1,009 with mana free against 1,020-1,170 logged |  |
| built 2026-12-27 | Hunter's Mark on the boss | 90% of the kills |  |
| built 2026-12-26 | Windfury Totem's extra attacks for a melee without Windfury Weapon | 6-16% of the logged damage of every melee spec |  |
| built 2026-12-26 | Chance-on-hit procs of weapons and trinkets | WoWSims' proc rates; Crusader on every warrior's weapon |  |
| built 2026-12-27 (Juju Power / Might, Dark and Demonic Runes added that day) | Consumables, weapon oils and stones, raid buffs and enchants of the top kills | Every one the kit blocks below list is in the addon's lists (checked by tools/gen_gaps.py at each build) |  |
| built | A raid's marks on the boss that raise one school's damage: Shadow Weaving, Shadow Vulnerability (Improved Shadow Bolt), Fire Vulnerability (Improved Scorch) | On the boss in 67%, 69% and 28% of the top kills of all twenty damage specs (up 99%, 13% and 96% of the fight). Natural-buff ticks since 2026-12-30, at the logs' uptime; Classic's amounts until the game's own words are read | up to 15% of a shadow or fire caster's raid number |
| built 2026-12-30 | A heal that lands on more than one player (Chain Heal, Prayer of Healing, Wild Growth) | Chain Heal is 68% of a restoration shaman's logged healing, Prayer of Healing 10% of a priest's, Wild Growth 17% of a druid's. Raid healing (a healer's tab: One target / Raid, with 2 to 5 players hurt at once) counts such a heal once for each hurt player its own words reach. Read by Classic's wordings; unseen in game. Not counted: a healing totem, who stands in reach of whom |  |
| left out on purpose | Movement, target swaps, time away from the boss | A logged kill has them; a formula for one enemy does not |  |
| left out on purpose 2026-12-29 (by rule, not by number: a trinket slot is held for a break-out trinket, such pieces are named 'PvP utility' and can be pinned, the potions are a 'Carry (PvP)' bar) | Against a player: what breaks control, breaks a root, makes you run or stuns (a trinket's or a belt's Use effect, Free Action and the like) is not in the number | A set chosen by the number alone took the PvP trinket off (field report 2026-12-29) |  |

## Balance Druid

Top logged kills: Starfire 41% (12.7 a minute); Hurricane 16.8% (1.1 a minute); Moonfire 14.4% (4.2 a minute); Insect Swarm 13.5% (4.1 a minute); Wrath 12.9% (7.4 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Hurricane on several enemies | 17% of the logged damage at 1 cast a minute | 17% |
| open | Nature's Grace (a shorter cast after a spell crit) | On every top kill, up 34% of the fight; not counted |  |
| not checked | Whether Starfire / Wrath / Moonfire / Insect Swarm come out at the logs' pace | No saved report of a Balance druid yet |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 100%; Food (Well Fed) 98%; Elixir of the Mongoose 87%; Elixir of Nature Power 85%; Major Spellblasting Potion 75%; Elixir of the Phalanx 30%
- On the weapon: Main hand: Wizard Oil 97%
- Raid buffs: Gift of the Wild 95%; Prayer of Fortitude 93%; Prayer of Spirit 93%; Arcane Brilliance 80%; Greater Blessing of Kings 75%; Greater Blessing of Wisdom 55%; Battle Shout 48%; Greater Blessing of Might 30%
- On the boss: Judgement of Wisdom 100%; Curse of the Elements 98%; Sunder Armor 95%; **Hemorrhage 87% (not in our lists)**; Faerie Fire 82%; Hunter's Mark 82%; Shadow Vulnerability 80%; **Gift of Arthas 77% (not in our lists)**; **Judgement of the Crusader 75% (not in our lists)**; Shadow Weaving 60%
- Enchants: Head: Healing and Spell Damage +8 76%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 30%; Chest: Spell Power +6 and Armor +40 88%; Wrist: +16 Spell Power 97%; Hands: Spell Power +6 and Armor +40 36%, Arcane Damage +20 34%; Legs: Healing and Spell Damage +8 47%, Spell Power +6 and Armor +40 38%; Feet: Spell Power +6 and Armor +40 66%; Main hand: +65 Spell Power 63%, Revelation 32%; Off hand: +6 Intellect and +5 Spirit 54%

Not measured yet: no saved report of this spec against a logged raid boss.

## Feral Druid

Top logged kills: Shred 25.4% (16 a minute); Melee 23.8%; Rip 19.8% (3.9 a minute); Rake 13.3% (6 a minute); Windfury Totem 7.4%; Ferocious Bite 6.3% (1.8 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Powershifting for energy, Tiger's Fury | Shifting 6.5 times a minute in the logs; our cat casts about half the logs' rate |  |
| built 2026-12-27 | Combo points, finishers and bleeds | Shred 15.6 / Rake 6.1 / Rip 3.9 / Ferocious Bite 1.9 a minute |  |
| built 2026-12-29 | A dungeon set's 'chance on melee attack to restore energy' | WoWSims Forever EV-0144: 0.8 a minute for the rogue's sets, 1 for the druid's, counted in logs |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 100%; Flask of Natural Aggression 88%; Mighty Rage Potion 85%; Juju Power 82%; Winterfall Firewater 82%; Elixir of the Phalanx 67%; Rumsey Rum Black Label 60%; Ground Scorpok Assay 32%
- On the weapon: Main hand: Dense Weightstone 70%
- Raid buffs: Prayer of Fortitude 95%; Prayer of Spirit 95%; Gift of the Wild 93%; Arcane Brilliance 83%; Greater Blessing of Kings 80%; Greater Blessing of Might 53%; Battle Shout 42%; Blessing of Might 38%; Leader of the Pack 33%; Greater Blessing of Wisdom 32%
- On the boss: Faerie Fire 98%; Sunder Armor 98%; **Gift of Arthas 97% (not in our lists)**; Judgement of Wisdom 97%; Curse of the Elements 88%; Hunter's Mark 85%; **Judgement of the Crusader 85% (not in our lists)**; Shadow Weaving 75%; **Hemorrhage 72% (not in our lists)**; Shadow Vulnerability 67%
- Enchants: Head: Agility +8 77%; Neck: Agility +5 99%; Back: +5 Agility 92%; Chest: All Stats +4 58%, All Stats +3 39%; Wrist: +9 Agility 92%; Hands: Agility +10 87%; Legs: Agility +8 68%; Feet: Agility +7 86%; Main hand: Weapon Damage +9 90%

Not measured yet: no saved report of this spec against a logged raid boss.

## Beast Mastery Hunter

Top logged kills: Auto Shot 28.9% (24.1 a minute); Pet 23.2%; Serpent Sting 10.4% (4.1 a minute); Aimed Shot 10.1% (6 a minute); Summon Hawk 9.8% (6 a minute); Volley 4.8% (0.9 a minute); Multi-Shot 3% (1.5 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Quick Shots (Improved Aspect of the Hawk's ranged haste) | On every top kill, up 46% of the fight; not counted |  |
| not checked | Summon Hawk | 10% of the logged damage at 5.9 casts a minute | 10% |
| built 2026-12-23 | The pet's swings and abilities | Pet 23% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Food (Well Fed) 100%; Elixir of the Mongoose 98%; Juju Might 73%; Major Frenzy Potion 73%; Flask of Natural Aggression 63%; Elixir of Greater Fortitude 47%; Ground Scorpok Assay 33%; Elixir of the Phalanx 32%
- On the weapon: Main hand: Lesser Mana Oil 83%; Off hand: Lesser Mana Oil 76%
- Raid buffs: Prayer of Spirit 97%; Gift of the Wild 95%; Prayer of Fortitude 95%; Arcane Brilliance 80%; Greater Blessing of Kings 78%; Greater Blessing of Wisdom 72%; Battle Shout 32%
- On the boss: Hunter's Mark 100%; **Gift of Arthas 98% (not in our lists)**; Judgement of Wisdom 97%; Curse of the Elements 95%; Faerie Fire 95%; Sunder Armor 95%; **Hemorrhage 73% (not in our lists)**; **Judgement of the Crusader 73% (not in our lists)**; Shadow Vulnerability 70%; Shadow Weaving 58%
- Enchants: Head: Agility +8 61%; Neck: Agility +5 100%; Back: +5 Agility 92%; Chest: All Stats +4 49%, All Stats +3 48%; Wrist: +9 Agility 91%; Hands: Agility +10 95%; Legs: Agility +8 43%; Feet: Agility +7 55%; Main hand: Agility +25 94%; Ranged / relic: +2% Crit 74%

Not measured yet: no saved report of this spec against a logged raid boss.

## Marksmanship Hunter

Top logged kills: Auto Shot 34.7% (24.8 a minute); Aimed Shot 12.5% (5.2 a minute); Serpent Sting 12.5% (4 a minute); Arcane Shot 10.6% (9.9 a minute); Sniper Shot 6.4% (2.7 a minute); Volley 6.3% (0.8 a minute); Multi-Shot 4.9% (2.5 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Quick Shots (Improved Aspect of the Hawk's ranged haste) | On every top kill, up 46% of the fight; not counted |  |
| not checked | Sniper Shot, and Volley on several enemies | 6.9% and 6.5% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 100%; Juju Might 73%; Flask of Natural Aggression 65%; Major Frenzy Potion 63%; Elixir of Greater Fortitude 47%; Elixir of the Phalanx 37%; Ground Scorpok Assay 32%; Rumsey Rum Black Label 30%; Major Troll's Blood Elixir 30%
- On the weapon: Main hand: Lesser Mana Oil 91%; Off hand: Lesser Mana Oil 92%
- Raid buffs: Gift of the Wild 95%; Prayer of Fortitude 95%; Prayer of Spirit 93%; Arcane Brilliance 82%; Greater Blessing of Kings 73%; Greater Blessing of Wisdom 67%; Battle Shout 37%; Greater Blessing of Might 32%; Leader of the Pack 30%
- On the boss: Hunter's Mark 100%; Sunder Armor 100%; Curse of the Elements 98%; **Gift of Arthas 97% (not in our lists)**; Faerie Fire 95%; Judgement of Wisdom 95%; **Hemorrhage 73% (not in our lists)**; **Judgement of the Crusader 72% (not in our lists)**; Shadow Vulnerability 68%; Shadow Weaving 62%
- Enchants: Head: Agility +8 85%; Neck: Agility +5 100%; Back: +5 Agility 94%; Chest: All Stats +4 56%, All Stats +3 41%; Wrist: +9 Agility 95%; Hands: Agility +10 98%; Legs: Agility +8 67%; Feet: Agility +7 50%, Speed Increase 42%; Main hand: Agility +25 95%; Off hand: Agility +15 98%; Ranged / relic: +2% Crit 87%

Not measured yet: no saved report of this spec against a logged raid boss.

## Survival Hunter

Top logged kills: Auto Shot 12.1% (14.3 a minute); Melee 11.8%; Raptor Strike 10% (6.9 a minute); Serpent Sting 7.8% (5.8 a minute); Explosive Trap 7.4% (1.2 a minute); Mongoose Bite 5.7% (4.4 a minute); Windfury Totem 5.7%; Arcane Shot 4.9% (7.1 a minute); Aimed Shot 4.6% (3.6 a minute); Multi-Shot 4.3% (2.8 a minute); Immolation Trap 3.1% (2 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | In and out: Raptor Strike weaving, Mongoose Bite by dodge chance | Raptor Strike 7.4 a minute, Mongoose Bite 5.2: far more Mongoose Bite than a dodge chance gives |  |
| not checked | Traps (Explosive, Immolation) | 7.1% and 3% of the logged damage | 10% |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 98%; Food (Well Fed) 90%; Major Frenzy Potion 72%; Juju Might 63%; Juju Power 60%; Flask of Natural Aggression 52%; Elixir of Greater Fortitude 47%; Elixir of the Phalanx 42%; Winterfall Firewater 38%; Elixir of Greater Strength 37%; Rumsey Rum Black Label 30%; Ground Scorpok Assay 30%
- On the weapon: Main hand: Elemental Sharpening Stone 61%; Off hand: Dense Sharpening Stone 46%; Off hand: Elemental Sharpening Stone 43%
- Raid buffs: Gift of the Wild 97%; Prayer of Fortitude 93%; Prayer of Spirit 92%; Greater Blessing of Kings 77%; Arcane Brilliance 68%; Greater Blessing of Wisdom 60%; Greater Blessing of Might 53%; Battle Shout 35%; Leader of the Pack 33%
- On the boss: Faerie Fire 100%; Hunter's Mark 100%; Sunder Armor 100%; **Gift of Arthas 97% (not in our lists)**; Curse of the Elements 95%; Judgement of Wisdom 95%; **Judgement of the Crusader 77% (not in our lists)**; Shadow Weaving 75%; **Hemorrhage 73% (not in our lists)**; Shadow Vulnerability 72%
- Enchants: Head: Agility +8 58%, Attack Speed +1% 37%; Neck: Agility +5 100%; Back: +5 Agility 94%; Chest: All Stats +4 56%, All Stats +3 38%; Wrist: +9 Agility 93%; Hands: Agility +10 75%; Legs: Agility +8 45%, Attack Speed +1% 37%; Feet: Speed Increase 73%; Main hand: Agility +25 47%, Crusader 30%; Off hand: Agility +15 84%; Ranged / relic: +2% Crit 58%, Scope (+7 Damage) 42%

Not measured yet: no saved report of this spec against a logged raid boss.

## Arcane Mage

Top logged kills: Arcane Explosion 18.8% (3.7 a minute); Arcane Missiles 18.5% (19.2 a minute); Arcane Wrath 14.6% (3 a minute); Arcane Blast 14.5% (10 a minute); Fire Blast 12.7% (7.1 a minute); Pyroblast 11.9% (2.8 a minute); Ignite 3.5%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | The Arcane tab casts arcane spells only; the logs' Arcane mages cast Fire Blast and Pyroblast too | Fire Blast 13.3%, Pyroblast 12.3% | 26% |
| not checked | Arcane Explosion on several enemies; Arcane Wrath | 18.2% and 14.9% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 100%; Food (Well Fed) 98%; Elixir of the Mongoose 95%; Elixir of Fire Power 90%; Elixir of the Phalanx 45%; Major Spellblasting Potion 45%; Elixir of Greater Fortitude 40%; Rumsey Rum Black Label 38%
- On the weapon: Main hand: Wizard Oil 98%
- Raid buffs: Arcane Brilliance 97%; Prayer of Fortitude 93%; Gift of the Wild 92%; Prayer of Spirit 90%; Greater Blessing of Kings 82%; Greater Blessing of Wisdom 75%; Leader of the Pack 40%; Battle Shout 32%
- On the boss: Curse of the Elements 100%; Judgement of Wisdom 100%; Sunder Armor 98%; **Gift of Arthas 97% (not in our lists)**; Faerie Fire 93%; Hunter's Mark 83%; **Judgement of the Crusader 80% (not in our lists)**; **Hemorrhage 78% (not in our lists)**; Shadow Vulnerability 75%; Shadow Weaving 75%
- Enchants: Head: Healing and Spell Damage +8 87%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 39%; Chest: Intellect +10 49%, Spell Power +6 and Armor +40 37%; Wrist: +16 Spell Power 98%; Hands: Spell Power +6 and Armor +40 51%; Legs: Healing and Spell Damage +8 61%; Feet: Spell Power +6 and Armor +40 53%, Speed Increase 41%; Main hand: Revelation 60%, +65 Spell Power 38%; Off hand: +6 Intellect and +5 Spirit 87%

Not measured yet: no saved report of this spec against a logged raid boss.

## Fire Mage

Top logged kills: Pyroblast 23.8% (4.9 a minute); Fire Blast 18% (8.4 a minute); Scorch 17.2% (14.2 a minute); Ignite 10.6%; Arcane Explosion 6.7% (1.9 a minute); Arcane Missiles 4.4% (7.3 a minute); Blast Wave 3.4% (0.9 a minute); Arcane Blast 2.9% (2.8 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | The Fire tab casts fire spells only; the logs' Fire mages cast Arcane Explosion, Missiles and Blast too | 6.8%, 4% and 3% | 14% |
| open | Ignite, Combustion | Ignite is a row of its own in the logs (3% of an Arcane mage's damage, inside Pyroblast and Fireball for Fire); Combustion on 98% of the top Fire kills, up 6% of the fight. Neither is counted |  |
| not checked | Ignite | 10.4% of the logged damage | 10% |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 100%; Elixir of the Mongoose 98%; Food (Well Fed) 98%; Elixir of Fire Power 90%; Major Spellblasting Potion 50%; Elixir of Greater Fortitude 47%; Elixir of the Phalanx 40%; Rumsey Rum Black Label 37%
- On the weapon: Main hand: Wizard Oil 98%
- Raid buffs: Arcane Brilliance 95%; Gift of the Wild 87%; Prayer of Fortitude 87%; Prayer of Spirit 87%; Greater Blessing of Wisdom 77%; Greater Blessing of Kings 75%; Leader of the Pack 45%; Battle Shout 38%
- On the boss: Curse of the Elements 100%; Fire Vulnerability 100%; Judgement of Wisdom 95%; Sunder Armor 95%; Faerie Fire 93%; Hunter's Mark 92%; **Gift of Arthas 88% (not in our lists)**; **Hemorrhage 82% (not in our lists)**; **Judgement of the Crusader 73% (not in our lists)**; Shadow Vulnerability 73%; Shadow Weaving 65%
- Enchants: Head: Healing and Spell Damage +8 86%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 35%; Chest: Spell Power +6 and Armor +40 81%; Wrist: +16 Spell Power 97%; Hands: Spell Power +6 and Armor +40 78%; Legs: Healing and Spell Damage +8 51%, Spell Power +6 and Armor +40 36%; Feet: Spell Power +6 and Armor +40 58%, Speed Increase 35%; Main hand: +65 Spell Power 65%, Revelation 34%; Off hand: +6 Intellect and +5 Spirit 73%

Not measured yet: no saved report of this spec against a logged raid boss.

## Frost Mage

Top logged kills: Frostbolt 52.9% (15.6 a minute); Cone of Cold 16.1% (2.7 a minute); Ice Lance 8.1% (2.1 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Cone of Cold and Ice Lance beside Frostbolt | 16.5% and 8.5% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Greater Arcane Elixir 97%; Food (Well Fed) 95%; Elixir of the Mongoose 84%; Major Spellblasting Potion 43%
- On the weapon: Main hand: Wizard Oil 93%
- Raid buffs: Arcane Brilliance 79%; Gift of the Wild 76%; Prayer of Fortitude 71%; Prayer of Spirit 71%; Battle Shout 59%; Greater Blessing of Wisdom 59%; Greater Blessing of Kings 57%; Leader of the Pack 40%
- On the boss: Judgement of Wisdom 93%; Sunder Armor 93%; Curse of the Elements 91%; **Winter's Chill 91% (not in our lists)**; Hunter's Mark 90%; Faerie Fire 86%; **Judgement of the Crusader 79% (not in our lists)**; **Hemorrhage 71% (not in our lists)**; **Gift of Arthas 66% (not in our lists)**; Shadow Weaving 64%; Shadow Vulnerability 59%
- Enchants: Head: Healing and Spell Damage +8 67%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 34%; Chest: Spell Power +6 and Armor +40 53%; Wrist: +16 Spell Power 89%; Hands: Spell Power +6 and Armor +40 42%, Haste +1% 38%; Legs: Spell Power +6 and Armor +40 36%, Healing and Spell Damage +8 34%; Feet: Spell Power +6 and Armor +40 45%, Speed Increase 34%; Main hand: +65 Spell Power 53%, Revelation 43%; Off hand: +6 Intellect and +5 Spirit 64%

Not measured yet: no saved report of this spec against a logged raid boss.

## Retribution Paladin

Top logged kills: Seal of Command 21.2% (7.6 a minute); Melee 18.1%; Consecration 12% (6.1 a minute); Windfury Totem 11%; Holy Strike 8.9% (5.8 a minute); Judgement of Command 8.2%; Seal of Righteousness 6.4% (4.1 a minute); Hammer of Wrath 3.7% (1.9 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Seals and judgements (Seal of Command, Judgement of Command, Seal of Righteousness) | 20.4%, 8.2% and 6.3% of the logged damage | 35% |
| not checked | Consecration, Holy Strike, Hammer of Wrath below 20% health | 12.5%, 8.8% and 3.4% |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Greater Arcane Elixir 98%; Elixir of the Mongoose 95%; Food (Well Fed) 95%; Winterfall Firewater 88%; Major Spellblasting Potion 65%; Elixir of the Phalanx 58%; Juju Power 52%; Elixir of Greater Strength 43%; Rumsey Rum Black Label 33%
- On the weapon: Main hand: Elemental Sharpening Stone 41%; Main hand: Shadow Oil 33%
- Raid buffs: Gift of the Wild 83%; Prayer of Fortitude 83%; Prayer of Spirit 83%; Greater Blessing of Kings 72%; Arcane Brilliance 68%; Greater Blessing of Might 50%; Greater Blessing of Wisdom 45%; Battle Shout 33%
- On the boss: Curse of the Elements 98%; Judgement of Wisdom 97%; **Judgement of the Crusader 97% (not in our lists)**; Sunder Armor 97%; **Gift of Arthas 95% (not in our lists)**; Faerie Fire 93%; **Hemorrhage 85% (not in our lists)**; Hunter's Mark 80%; Shadow Vulnerability 73%; Shadow Weaving 63%
- Enchants: Head: Attack Speed +1% 83%; Neck: +6 Spell Power 77%; Back: +5 Agility 87%; Chest: All Stats +4 50%, All Stats +3 39%; Wrist: +16 Spell Power 90%; Hands: Haste +1% 38%; Legs: Attack Speed +1% 78%; Feet: Agility +7 61%; Main hand: Crusader 95%

Not measured yet: no saved report of this spec against a logged raid boss.

## Shadow Priest

Top logged kills: Mind Flay 34.8% (10.5 a minute); Shadow Word: Pain 26.8% (4.3 a minute); Mind Blast 17.3% (6.6 a minute); Devouring Plague 10.7% (2.4 a minute); Shadow Word: Death 8% (3 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Whether Mind Flay / Shadow Word: Pain / Mind Blast / Devouring Plague / Shadow Word: Death come out at the logs' pace | No saved report of a shadow priest yet |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Elixir of Shadow Power 100%; Flask of Supreme Power 100%; Food (Well Fed) 100%; Elixir of the Mongoose 88%; Major Spellblasting Potion 85%; Elixir of the Phalanx 37%; Elixir of Greater Fortitude 35%
- On the weapon: Main hand: Wizard Oil 99%
- Raid buffs: Gift of the Wild 98%; Prayer of Fortitude 98%; Prayer of Spirit 98%; Arcane Brilliance 82%; Greater Blessing of Wisdom 75%; Greater Blessing of Kings 70%; Leader of the Pack 42%; Battle Shout 37%
- On the boss: Curse of the Elements 100%; Faerie Fire 100%; Shadow Weaving 100%; Judgement of Wisdom 98%; Sunder Armor 95%; **Gift of Arthas 90% (not in our lists)**; Hunter's Mark 90%; **Hemorrhage 87% (not in our lists)**; **Judgement of the Crusader 72% (not in our lists)**; Shadow Vulnerability 67%
- Enchants: Head: Healing and Spell Damage +8 90%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 37%; Chest: Spell Power +6 and Armor +40 90%; Wrist: +16 Spell Power 98%; Hands: Spell Power +6 and Armor +40 90%; Legs: Spell Power +6 and Armor +40 47%, Healing and Spell Damage +8 44%; Feet: Speed Increase 47%, Spell Power +6 and Armor +40 46%; Main hand: +65 Spell Power 81%; Off hand: +6 Intellect and +5 Spirit 58%

Not measured yet: no saved report of this spec against a logged raid boss.

## Assassination Rogue

Top logged kills: Eviscerate 24.7% (10.6 a minute); Mutilate 22.1% (14.3 a minute); Melee 21.9%; Deadly Poison IV 8.5%; Instant Poison VI 7.4%; Windfury Totem 6.1%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Vanish to open from stealth again | Model's own note |  |
| built 2026-12-29 | Poisons (Instant and Deadly, one a weapon; unseen against a log - Wound Poison and what a talent adds to a poison are not counted) | Deadly Poison 8.8% and Instant Poison 7.7% of the logged damage | 16% |
| built 2026-12-27 | Combo points, finishers, the opener from stealth | Mutilate 14.3 / Eviscerate 9.9 a minute; Garrote opens |  |
| built 2026-12-29 | A dungeon set's 'chance on melee attack to restore energy' | WoWSims Forever EV-0144: 0.8 a minute for the rogue's sets, 1 for the druid's, counted in logs |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 87%; Winterfall Firewater 85%; Major Frenzy Potion 80%; Elixir of the Phalanx 58%; Elixir of Greater Strength 58%; Flask of Natural Aggression 40%; Juju Power 40%
- On the weapon: Main hand: Elemental Sharpening Stone 58%; Main hand: Dense Sharpening Stone 40%; Off hand: Elemental Sharpening Stone 63%; Off hand: Dense Sharpening Stone 35%
- Raid buffs: Gift of the Wild 98%; Prayer of Fortitude 88%; Prayer of Spirit 87%; Arcane Brilliance 80%; Greater Blessing of Kings 72%; Greater Blessing of Might 72%; Battle Shout 43%; Leader of the Pack 38%
- On the boss: Sunder Armor 98%; Faerie Fire 95%; **Gift of Arthas 95% (not in our lists)**; Judgement of Wisdom 93%; Hunter's Mark 88%; Curse of the Elements 87%; **Judgement of the Crusader 80% (not in our lists)**; Shadow Weaving 68%; Shadow Vulnerability 62%; **Hemorrhage 57% (not in our lists)**
- Enchants: Head: Agility +8 57%; Neck: Agility +5 100%; Back: +5 Agility 93%; Chest: All Stats +4 48%, All Stats +3 37%; Wrist: +9 Agility 93%; Hands: Agility +10 97%; Legs: Agility +8 41%; Feet: Speed Increase 75%; Main hand: Crusader 99%; Off hand: Crusader 94%; Ranged / relic: Scope (+7 Damage) 53%

Not measured yet: no saved report of this spec against a logged raid boss.

## Combat Rogue

Top logged kills: Melee 34.3%; Sinister Strike 21.3% (20.1 a minute); Eviscerate 11.3% (3.4 a minute); Windfury Totem 8.9%; Deadly Poison IV 8.6%; Instant Poison VI 5.8%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| built 2026-12-29 | Poisons (Instant and Deadly, one a weapon; unseen against a log - Wound Poison and what a talent adds to a poison are not counted) | Deadly Poison 8.4% and Instant Poison 5.4% of the logged damage | 14% |
| built 2026-12-27 | Combo points and finishers | Sinister Strike 20 / Eviscerate 3.6 a minute |  |
| built 2026-12-29 | A dungeon set's 'chance on melee attack to restore energy' | WoWSims Forever EV-0144: 0.8 a minute for the rogue's sets, 1 for the druid's, counted in logs |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Winterfall Firewater 95%; Major Frenzy Potion 86%; Elixir of Greater Strength 66%; Food (Well Fed) 61%; Elixir of Greater Fortitude 52%; Elixir of the Phalanx 34%; Juju Power 34%; Rumsey Rum Black Label 32%
- On the weapon: Main hand: Elemental Sharpening Stone 51%; Main hand: Dense Sharpening Stone 33%; Off hand: Elemental Sharpening Stone 53%; Off hand: Dense Sharpening Stone 39%
- Raid buffs: Prayer of Spirit 95%; Gift of the Wild 93%; Prayer of Fortitude 93%; Arcane Brilliance 71%; Greater Blessing of Kings 71%; Greater Blessing of Might 66%; Battle Shout 50%; Leader of the Pack 46%
- On the boss: Sunder Armor 98%; Curse of the Elements 95%; Faerie Fire 95%; Judgement of Wisdom 95%; **Gift of Arthas 86% (not in our lists)**; Hunter's Mark 86%; **Judgement of the Crusader 84% (not in our lists)**; Shadow Weaving 73%; Shadow Vulnerability 59%
- Enchants: Head: Agility +8 54%; Neck: Agility +5 100%; Back: +5 Agility 88%; Chest: All Stats +4 45%, All Stats +3 39%; Wrist: +9 Agility 91%; Hands: Agility +10 94%; Legs: Agility +8 37%; Feet: Speed Increase 67%; Main hand: Crusader 99%; Off hand: Crusader 95%; Ranged / relic: Scope (+7 Damage) 69%

Not measured yet: no saved report of this spec against a logged raid boss.

## Subtlety Rogue

Top logged kills: Death Mark 24.8% (5.3 a minute); Melee 18.1%; Hemorrhage 16.5% (18.2 a minute); Rupture 9.8% (2.7 a minute); Garrote 8.7% (2.2 a minute); Windfury Totem 8.1%; Deadly Poison IV 5.3% (0.4 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Death Mark | 25.1% of the logged damage at 5.3 casts a minute | 25% |
| built 2026-12-29 | Poisons (Instant and Deadly, one a weapon; unseen against a log - Wound Poison and what a talent adds to a poison are not counted) | Deadly Poison 5.2% of the logged damage | 5% |
| built 2026-12-27 | Openers from stealth, Premeditation, bleeds | Garrote 8.8%, Rupture 9.8% |  |
| built 2026-12-29 | A dungeon set's 'chance on melee attack to restore energy' | WoWSims Forever EV-0144: 0.8 a minute for the rogue's sets, 1 for the druid's, counted in logs |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Major Frenzy Potion 97%; Winterfall Firewater 78%; Food (Well Fed) 72%; Juju Power 62%; Elixir of the Phalanx 57%; Flask of Natural Aggression 53%; Rumsey Rum Black Label 45%; Ground Scorpok Assay 45%; Elixir of Greater Strength 38%; Elixir of Greater Fortitude 33%
- On the weapon: Main hand: Elemental Sharpening Stone 75%; Off hand: Elemental Sharpening Stone 80%
- Raid buffs: Gift of the Wild 98%; Prayer of Fortitude 95%; Prayer of Spirit 93%; Greater Blessing of Might 90%; Greater Blessing of Kings 78%; Arcane Brilliance 72%; Battle Shout 38%; Leader of the Pack 33%
- On the boss: **Gift of Arthas 100% (not in our lists)**; **Hemorrhage 100% (not in our lists)**; Sunder Armor 100%; Faerie Fire 95%; Judgement of Wisdom 95%; Curse of the Elements 90%; Hunter's Mark 82%; **Judgement of the Crusader 78% (not in our lists)**; Shadow Weaving 65%; Shadow Vulnerability 62%
- Enchants: Head: Agility +8 78%; Neck: Agility +5 100%; Back: +5 Agility 96%; Chest: All Stats +4 60%, All Stats +3 30%; Wrist: +9 Agility 96%; Hands: Agility +10 98%; Legs: Agility +8 62%; Feet: Speed Increase 80%; Main hand: Crusader 100%; Off hand: Crusader 80%; Ranged / relic: Scope (+7 Damage) 81%

Not measured yet: no saved report of this spec against a logged raid boss.

## Elemental Shaman

Top logged kills: Lightning Bolt 52.7% (19.8 a minute); Chain Lightning 19.7% (5.2 a minute); Magma Totem 8.2% (1.1 a minute); Flame Shock 7.9% (2.7 a minute); Fire Nova 7.5% (1.7 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Lightning Overload: a second bolt at half damage on about 3 casts in 10 | 7.2% (Lightning Bolt) + 1.9% (Chain Lightning) of the logged damage | 9% |
| not checked | Lightning Mastery / Clearcasting | On every logged elemental shaman, about 14% of the time |  |
| built 2026-12-26 | Magma Totem and Fire Nova on one enemy | 7.7% and 7.1% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Food (Well Fed) 100%; Greater Arcane Elixir 98%; Elixir of Nature Power 97%; Elixir of the Mongoose 83%; Major Spellblasting Potion 80%; Elixir of Fire Power 72%; Elixir of Greater Fortitude 43%
- On the weapon: Main hand: Wizard Oil 98%
- Raid buffs: Gift of the Wild 97%; Prayer of Spirit 93%; Prayer of Fortitude 92%; Arcane Brilliance 75%; Greater Blessing of Kings 75%; Greater Blessing of Wisdom 73%; Battle Shout 57%; Greater Blessing of Might 37%
- On the boss: Curse of the Elements 98%; Judgement of Wisdom 95%; Sunder Armor 90%; Faerie Fire 88%; Hunter's Mark 88%; **Gift of Arthas 83% (not in our lists)**; **Hemorrhage 78% (not in our lists)**; **Judgement of the Crusader 78% (not in our lists)**; Shadow Vulnerability 68%; Shadow Weaving 63%
- Enchants: Head: Healing and Spell Damage +8 61%; Neck: +6 Spell Power 100%; Chest: Spell Power +6 and Armor +40 81%; Wrist: +16 Spell Power 95%; Hands: Nature Damage +20 37%; Legs: Spell Power +6 and Armor +40 38%, Healing and Spell Damage +8 33%; Feet: Spell Power +6 and Armor +40 60%; Main hand: Revelation 84%; Off hand: +1% Critical Strike Chance 38%

Not measured yet: no saved report of this spec against a logged raid boss.

## Enhancement Shaman

Top logged kills: Melee 18.7%; Windfury Weapon 17.3%; Fire Nova 11.9% (7.1 a minute); Lightning Bolt 11.5% (4.5 a minute); Earth Shock 9% (6.2 a minute); Magma Totem 8.8% (1.5 a minute); Windfury Totem 6.6% (0.3 a minute); Stormstrike 5.9% (7.1 a minute); Flame Shock 5.2% (2.6 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | A Maelstrom stack won while the stacks are full is lost | Model's own note |  |
| built 2026-12-26 | Maelstrom Weapon's Lightning Bolt, Stormstrike's charge on nature damage | Lightning Bolt 11.8% of the logged damage at 4.5 casts a minute |  |
| built 2026-12-26 | Magma Totem, Fire Nova, Windfury Totem | 9%, 12.1% and 6.2% of the logged damage |  |
| built 2026-12-30 | Elemental Devastation (melee crit after a spell crit) | Its buff is on every top kill, up 44% of the fight. Read from the talent's words and counted for the share of the fight it is up (Classic's wording; unseen in game) |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 98%; Elixir of the Mongoose 92%; Elixir of Nature Power 90%; Winterfall Firewater 85%; Elixir of Fire Power 78%; Elixir of the Phalanx 58%; Food (Well Fed) 58%; Juju Power 52%; Elixir of Greater Strength 38%
- On the weapon: Main hand: Elemental Sharpening Stone 38%; Main hand: Shadow Oil 30%
- Raid buffs: Gift of the Wild 93%; Prayer of Fortitude 88%; Prayer of Spirit 88%; Arcane Brilliance 83%; Greater Blessing of Kings 75%; Greater Blessing of Might 53%; Greater Blessing of Wisdom 42%; Battle Shout 38%; Leader of the Pack 38%; Blessing of Might 32%
- On the boss: Sunder Armor 100%; Curse of the Elements 95%; Faerie Fire 95%; Judgement of Wisdom 95%; **Gift of Arthas 90% (not in our lists)**; **Hemorrhage 85% (not in our lists)**; Hunter's Mark 80%; **Judgement of the Crusader 78% (not in our lists)**; Shadow Vulnerability 75%; Shadow Weaving 63%
- Enchants: Head: Attack Speed +1% 90%; Neck: Strength +5 86%; Back: +5 Agility 82%; Chest: All Stats +4 52%, All Stats +3 38%; Wrist: Strength +9 40%, +16 Spell Power 33%; Hands: Haste +1% 71%; Legs: Attack Speed +1% 86%; Feet: Speed Increase 61%; Main hand: Crusader 71%

Not measured yet: no saved report of this spec against a logged raid boss.

## Affliction Warlock

Top logged kills: Wrack 25.8% (8.1 a minute); Bane of Agony 24.5% (2.7 a minute); Corruption 21.4% (3.5 a minute); Siphon Life 6.2% (1.9 a minute); Shadow Bolt 5.8% (2.3 a minute); Inferno 5.6% (0.3 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Shadow Trance: Shadow Bolt only when it is free and instant | Shadow Bolt 5.7% at 2.3 casts a minute; Shadow Trance up 11% of the time | 6% |
| open | Shadow Trance (Nightfall's instant Shadow Bolt) and the Infernal | Shadow Trance on 98% of the top kills, up 11% of the fight; the Infernal 6% of the logged damage (3% for Destruction). Neither is counted |  |
| not checked | Wrack as the filler, with the DoTs kept up | Wrack 25.5% at 8.4 casts a minute; Bane of Agony 24.6%, Corruption 21.3%, Siphon Life 6.3% |  |
| built 2026-12-27 | One Bane on the enemy at a time | WoWSims Forever, sim/warlock/warlock.go |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Elixir of Shadow Power 100%; Flask of Supreme Power 100%; Food (Well Fed) 100%; Major Spellblasting Potion 92%; Elixir of the Mongoose 87%; Elixir of Greater Fortitude 50%; Elixir of the Phalanx 35%; Elixir of Fire Power 30%
- On the weapon: Main hand: Wizard Oil 98%
- Raid buffs: Prayer of Fortitude 90%; Prayer of Spirit 90%; Gift of the Wild 87%; Greater Blessing of Kings 80%; Greater Blessing of Wisdom 75%; Arcane Brilliance 65%; Leader of the Pack 42%; Battle Shout 37%
- On the boss: Curse of the Elements 100%; Faerie Fire 97%; **Gift of Arthas 95% (not in our lists)**; Hunter's Mark 95%; Judgement of Wisdom 95%; Sunder Armor 95%; Shadow Vulnerability 92%; **Hemorrhage 82% (not in our lists)**; **Judgement of the Crusader 78% (not in our lists)**; Shadow Weaving 65%
- Enchants: Head: Healing and Spell Damage +8 94%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 41%; Chest: Spell Power +6 and Armor +40 94%; Wrist: +16 Spell Power 99%; Hands: Spell Power +6 and Armor +40 91%; Legs: Healing and Spell Damage +8 59%, Spell Power +6 and Armor +40 32%; Feet: Speed Increase 52%, Spell Power +6 and Armor +40 40%; Main hand: +65 Spell Power 81%; Off hand: +6 Intellect and +5 Spirit 57%

Not measured yet: no saved report of this spec against a logged raid boss.

## Demonology Warlock

Top logged kills: Searing Pain 18.3% (10 a minute); Hellfire Effect 15.3%; Bane of Doom 8.1% (0.7 a minute); Pet 7.8% (0.1 a minute); Corruption 7.6% (2.8 a minute); Immolate 6.4% (3.3 a minute); Soul Fire 3.4% (1.5 a minute); Bane of Agony 2.9% (0.8 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Decimation: Soul Fire made quick | Soul Fire 3.6% of the logged damage at 1.5 casts a minute | 4% |
| not checked | Demonic Pact / Demonic Knowledge / Demonic Brand | On every logged demonology warlock |  |
| built 2026-12-23 | The demon's swings and abilities | Pet and Succubus about 15% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Food (Well Fed) 100%; Greater Arcane Elixir 97%; Elixir of Shadow Power 93%; Elixir of the Mongoose 83%; Elixir of Fire Power 80%; Major Spellblasting Potion 60%; Elixir of Greater Fortitude 32%
- On the weapon: Main hand: Wizard Oil 95%
- Raid buffs: Prayer of Fortitude 97%; Gift of the Wild 95%; Prayer of Spirit 95%; Arcane Brilliance 78%; Greater Blessing of Kings 67%; Greater Blessing of Wisdom 67%; Battle Shout 37%; Blood Pact 37%; Leader of the Pack 37%
- On the boss: Curse of the Elements 100%; Sunder Armor 97%; Judgement of Wisdom 92%; Faerie Fire 88%; Hunter's Mark 88%; **Hemorrhage 83% (not in our lists)**; **Gift of Arthas 78% (not in our lists)**; **Judgement of the Crusader 70% (not in our lists)**; Shadow Vulnerability 68%; Shadow Weaving 55%
- Enchants: Head: Healing and Spell Damage +8 77%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 36%; Chest: Spell Power +6 and Armor +40 85%; Wrist: +16 Spell Power 92%; Hands: Spell Power +6 and Armor +40 57%, Haste +1% 30%; Legs: Spell Power +6 and Armor +40 45%, Healing and Spell Damage +8 33%; Feet: Speed Increase 58%; Main hand: +65 Spell Power 55%, Revelation 34%; Off hand: +6 Intellect and +5 Spirit 48%

Not measured yet: no saved report of this spec against a logged raid boss.

## Destruction Warlock

Top logged kills: Incinerate 33.6% (11 a minute); Hellfire Effect 16.4%; Immolate 13.3% (3.8 a minute); Conflagrate 10.9% (4.7 a minute); Bane of Doom 7.3% (0.7 a minute); Shadowburn 5.6% (3.5 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Incinerate / Immolate / Conflagrate / Shadowburn at the logs' pace | 34.6% (10.8 a minute), 13.7%, 11.2% (4.7), 6% (3.5) |  |
| not checked | Bane of Doom's own share of spell power (ours: a long damage-over-time spell's) | The game's tables, unread |  |
| built 2026-12-27 | The Destruction tab cast no Bane | Bane of Doom in 86% of the logged kills (7.3% of the damage), Bane of Agony in 58% | 7% |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Food (Well Fed) 98%; Elixir of Fire Power 96%; Greater Arcane Elixir 96%; Elixir of the Mongoose 86%; Elixir of Shadow Power 84%; Elixir of the Phalanx 47%; Major Spellblasting Potion 45%; Major Troll's Blood Elixir 37%; Elixir of Greater Fortitude 31%
- On the weapon: Main hand: Wizard Oil 93%
- Raid buffs: Gift of the Wild 92%; Arcane Brilliance 90%; Prayer of Fortitude 90%; Prayer of Spirit 90%; Greater Blessing of Kings 73%; Greater Blessing of Wisdom 55%; Leader of the Pack 51%; Battle Shout 49%
- On the boss: Curse of the Elements 100%; Faerie Fire 94%; Sunder Armor 94%; Hunter's Mark 92%; Judgement of Wisdom 92%; **Hemorrhage 80% (not in our lists)**; **Gift of Arthas 71% (not in our lists)**; **Judgement of the Crusader 71% (not in our lists)**; Shadow Weaving 71%; Fire Vulnerability 51%
- Enchants: Head: Healing and Spell Damage +8 69%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 37%; Chest: Spell Power +6 and Armor +40 76%; Wrist: +16 Spell Power 87%; Hands: Spell Power +6 and Armor +40 45%, Haste +1% 34%; Legs: Spell Power +6 and Armor +40 44%; Feet: Speed Increase 51%, Spell Power +6 and Armor +40 32%; Main hand: Revelation 45%, +65 Spell Power 41%; Off hand: +6 Intellect and +5 Spirit 50%

Not measured yet: no saved report of this spec against a logged raid boss.

## Arms Warrior

Top logged kills: Mortal Strike 17.3% (7.8 a minute); Windfury Totem 15.7%; Melee 14.9%; Heroic Strike 8.8% (6 a minute); Execute 8.7% (3.1 a minute); Overpower 7.1% (4.1 a minute); Slam 4.7% (3.5 a minute); Deep Wound 4.3%; Spearing Strike 3.2% (3.3 a minute); Whirlwind 3% (1.1 a minute); Sweeping Strikes 2.7% (1.1 a minute); Cleave 2.6% (1.6 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Execute phase: the last fifth of a fight | Execute 8.4% of the logged damage | 8% |
| not checked | Deep Wound | 4.1% of the logged damage | 4% |
| not checked | Overpower (after a dodge), Slam, Spearing Strike | 7.3%, 5.1% and 3.3% of the logged damage |  |
| not checked | Heroic Strike as a rage dump on the next swing | 9.1% at 6.1 casts a minute |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 100%; Mighty Rage Potion 95%; Winterfall Firewater 90%; Flask of Natural Aggression 85%; Elixir of the Phalanx 77%; Rumsey Rum Black Label 67%; Juju Power 58%; Elixir of Greater Strength 42%; Major Troll's Blood Elixir 33%
- On the weapon: Main hand: Elemental Sharpening Stone 85%
- Raid buffs: Prayer of Fortitude 97%; Gift of the Wild 95%; Prayer of Spirit 93%; Greater Blessing of Might 87%; Greater Blessing of Kings 80%; Arcane Brilliance 75%; Battle Shout 40%; Leader of the Pack 37%
- On the boss: Sunder Armor 100%; Faerie Fire 93%; Judgement of Wisdom 92%; **Gift of Arthas 90% (not in our lists)**; Hunter's Mark 90%; Curse of the Elements 87%; **Judgement of the Crusader 78% (not in our lists)**; **Hemorrhage 77% (not in our lists)**; Shadow Weaving 70%; Shadow Vulnerability 60%
- Enchants: Head: Attack Speed +1% 77%; Neck: Strength +5 95%; Back: +5 Agility 87%; Chest: All Stats +4 52%, All Stats +3 42%; Wrist: Strength +9 69%; Hands: Strength +10 77%; Legs: Attack Speed +1% 67%; Feet: Speed Increase 58%; Main hand: Crusader 100%; Ranged / relic: Scope (+7 Damage) 50%

Not measured yet: no saved report of this spec against a logged raid boss.

## Fury Warrior

Top logged kills: Melee 22.3%; Whirlwind 12.6% (5.8 a minute); Heroic Strike 12.5% (11.3 a minute); Windfury Totem 12.2%; Execute 11.7% (4.9 a minute); Bloodthirst 10% (7 a minute); Cleave 5.1% (4.6 a minute); Deep Wound 4.1%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Execute phase: the last fifth of a fight | Execute 11.4% of the logged damage | 11% |
| not checked | Deep Wound | 4.2% of the logged damage | 4% |
| not checked | Heroic Strike as a rage dump on the next swing; Flurry's uptime | Heroic Strike 13.4% at 12.1 casts a minute; Flurry up 87% of the time |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 100%; Mighty Rage Potion 93%; Juju Power 88%; Winterfall Firewater 88%; Elixir of the Phalanx 75%; Flask of Natural Aggression 72%; Rumsey Rum Black Label 72%; Major Troll's Blood Elixir 48%; R.O.I.D.S. 43%
- On the weapon: Main hand: Elemental Sharpening Stone 92%; Off hand: Elemental Sharpening Stone 87%
- Raid buffs: Gift of the Wild 95%; Prayer of Fortitude 90%; Prayer of Spirit 90%; Arcane Brilliance 80%; Greater Blessing of Kings 80%; Greater Blessing of Might 77%; Leader of the Pack 32%
- On the boss: Sunder Armor 100%; **Gift of Arthas 98% (not in our lists)**; Curse of the Elements 97%; Faerie Fire 93%; Judgement of Wisdom 92%; Hunter's Mark 83%; **Judgement of the Crusader 82% (not in our lists)**; **Hemorrhage 80% (not in our lists)**; Shadow Vulnerability 70%; Shadow Weaving 67%
- Enchants: Head: Attack Speed +1% 88%; Neck: Strength +5 97%; Back: +5 Agility 93%; Chest: All Stats +4 68%, All Stats +3 30%; Wrist: Strength +9 86%; Hands: Strength +10 77%; Legs: Attack Speed +1% 88%; Feet: Speed Increase 51%, Agility +7 40%; Main hand: Crusader 100%; Off hand: Crusader 100%; Ranged / relic: Scope (+7 Damage) 49%

Not measured yet: no saved report of this spec against a logged raid boss.
