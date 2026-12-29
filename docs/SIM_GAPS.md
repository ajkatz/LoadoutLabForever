# Where the number differs from the logs and from other sims

<!-- Made by tools/gen_gaps.py from tools/gaps.json, tools/measured.json and Data/Logs.lua. Do not edit by hand. -->

Loadout Lab Forever's DPS number is a formula, not a played-out fight: each ability is used as often as its cooldown and what pays for it allow, the best for its time first, against ONE enemy, at every crit's and proc's own rate. It is made to rank gear. This page keeps track of where that number differs from what the top kills of Forever's public logs show and from what other sims model, so the gaps are known and closed in order of size.

How it is kept: the list of gaps is `tools/gaps.json`, changed in the same round that changes the model. The measured rows come from a saved report of a real character (`/ll diag` on a damage tab with a raid boss as the target, `/reload`, then `python tools/gen_gaps.py measure <saved file>`): the set's number against the best logged kill, and casts a minute spell by spell, ours beside the logs'. A row names a spec and a level, never a character.

Read a logged number for what it is: a raid kill, fully buffed, with consumables and the raid's debuffs on the boss, often with more than one enemy in reach, and a lucky one. A gap's size is the share of the logged damage it stands for, where the logs tell it.

57 gaps listed: 18 open, 21 not checked, 17 built, 1 left out on purpose. 0 measured rows. Logs read 2026-12-27.

The kit of the top kills (consumables, what is on the weapon, raid buffs, debuffs on the boss, enchants) is listed spec by spec; a thing the addon's own lists do not hold is in bold: 98 of them over the 20 specs.

## Compared with

| What | How it works | How ours is set against it | Last checked |
|---|---|---|---|
| Forever's public logs (forever.warcraftlogs.com) | Real kills: the 100 best of every raid boss by spec, and ten of them a boss read spell by spell | Best / 10th / 100th kill on the target's row in game; casts a minute and share of the damage per spell in `/ll model` and in the measured rows below | 2026-12-27 (20 damage specs, about 1,190 kills) |
| WoWSims Forever (github.com/wowsims/forever) | A played-out simulation, thousands of fights, every spell from the game's own tables; the engine behind every public Forever sim | Its measured rules are the reference for ours (attack table, resistance, regeneration, pets, ranks): nine of them applied 2026-12-24, Banes 2026-12-27. Numbers are not compared: it has no reading of a character as the game shows it | 2026-12-27 |
| Summary sites (talentsforever.com, forevermeta.gg, kami-labs.fr) | Median DPS / HPS per spec and boss, taken from the same logs | Only a range check of a spec's total; nothing about rotations, buffs or gear | 2026-12-26 |

## Every spec

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | One enemy only: nothing lands on a second enemy (Cleave, Whirlwind, Hellfire, Hurricane, Arcane Explosion, Volley, Multi-Shot's other targets, Chain Lightning's jumps) | Hellfire 9-16% of a warlock's logged damage; Hurricane 17% (Balance); Arcane Explosion 18% (Arcane); Cleave 5% (Fury) | 5-18% on fights with adds |
| open | Debuffs on the boss that are no ticks under Natural buffs: Gift of Arthas, Judgement of the Crusader, Shadow Weaving, Shadow Vulnerability (Improved Shadow Bolt), Hemorrhage, Winter's Chill, Fire Vulnerability (Improved Scorch) | On the boss in 65-97% of the kills (the first five); bold in every spec's kit block below |  |
| open | Explosives (Goblin Sapper Charge, Dense Dynamite) are not in the number | Sappers in 41% of the kills | 0.3-1.4% |
| built 2026-12-27 (the row sets your luckiest fight against the best kill) | The number is the average fight; a best logged kill is a lucky one | Swing crits of the ten best kills of one boss ran from 26% to 42% |  |
| built 2026-12-27 (Judgement of Wisdom, Dark and Demonic Runes) | Half of the number is paced by mana; the top kills are not mana-bound (potions, runes, Judgement of Wisdom) | Enhancement bench 2026-12-27: 1,009 with mana free against 1,020-1,170 logged |  |
| built 2026-12-27 | Hunter's Mark on the boss | 90% of the kills |  |
| built 2026-12-26 | Windfury Totem's extra attacks for a melee without Windfury Weapon | 6-16% of the logged damage of every melee spec |  |
| built 2026-12-26 | Chance-on-hit procs of weapons and trinkets | WoWSims' proc rates; Crusader on every warrior's weapon |  |
| built 2026-12-27 (Juju Power / Might, Dark and Demonic Runes added that day) | Consumables, weapon oils and stones, raid buffs and enchants of the top kills | Every one the kit blocks below list is in the addon's lists (checked by tools/gen_gaps.py at each build) |  |
| left out on purpose | Movement, target swaps, time away from the boss | A logged kill has them; a formula for one enemy does not |  |

## Balance Druid

Top logged kills: Starfire 39.9% (12 a minute); Hurricane 17.2% (1 a minute); Moonfire 14.7% (4.1 a minute); Insect Swarm 14% (4.1 a minute); Wrath 12.8% (7.6 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Hurricane on several enemies | 17% of the logged damage at 1 cast a minute | 17% |
| not checked | Whether Starfire / Wrath / Moonfire / Insect Swarm come out at the logs' pace | No saved report of a Balance druid yet |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Food (Well Fed) 100%; Greater Arcane Elixir 97%; Elixir of Nature Power 87%; Elixir of the Mongoose 75%; Major Spellblasting Potion 72%
- On the weapon: Main hand: Wizard Oil 96%
- Raid buffs: Prayer of Spirit 88%; Prayer of Fortitude 87%; Gift of the Wild 85%; Arcane Brilliance 68%; Greater Blessing of Wisdom 65%; Greater Blessing of Kings 58%; Battle Shout 45%
- On the boss: Curse of the Elements 98%; Judgement of Wisdom 98%; Sunder Armor 97%; Faerie Fire 88%; **Hemorrhage 85% (not in our lists)**; Hunter's Mark 83%; **Judgement of the Crusader 75% (not in our lists)**; **Gift of Arthas 73% (not in our lists)**; **Shadow Vulnerability 68% (not in our lists)**; **Shadow Weaving 52% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 80%; Neck: +6 Spell Power 100%; Chest: Spell Power +6 and Armor +40 87%; Wrist: +16 Spell Power 96%; Hands: Spell Power +6 and Armor +40 37%, Arcane Damage +20 31%; Legs: Healing and Spell Damage +8 48%, Spell Power +6 and Armor +40 39%; Feet: Spell Power +6 and Armor +40 66%; Main hand: +65 Spell Power 59%, Revelation 36%; Off hand: +6 Intellect and +5 Spirit 51%

Not measured yet: no saved report of this spec against a logged raid boss.

## Feral Druid

Top logged kills: Shred 25% (15.6 a minute); Melee 23.2%; Rip 20.3% (3.9 a minute); Rake 13.8% (6.1 a minute); Windfury Totem 7.1%; Ferocious Bite 6.5% (1.9 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Powershifting for energy, Tiger's Fury | Shifting 6.5 times a minute in the logs; our cat casts about half the logs' rate |  |
| built 2026-12-27 | Combo points, finishers and bleeds | Shred 15.6 / Rake 6.1 / Rip 3.9 / Ferocious Bite 1.9 a minute |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 100%; Mighty Rage Potion 85%; Winterfall Firewater 85%; Flask of Natural Aggression 83%; Juju Power 68%; Elixir of the Phalanx 63%; Rumsey Rum Black Label 40%; Elixir of Greater Strength 30%
- On the weapon: Main hand: Dense Weightstone 67%
- Raid buffs: Gift of the Wild 95%; Prayer of Fortitude 90%; Prayer of Spirit 88%; Greater Blessing of Kings 75%; Arcane Brilliance 68%; Greater Blessing of Might 55%; Greater Blessing of Wisdom 50%; Blessing of Might 37%; Leader of the Pack 35%; Battle Shout 32%
- On the boss: Faerie Fire 98%; **Gift of Arthas 98% (not in our lists)**; Curse of the Elements 95%; Judgement of Wisdom 95%; Sunder Armor 95%; Hunter's Mark 90%; **Hemorrhage 83% (not in our lists)**; **Judgement of the Crusader 77% (not in our lists)**; **Shadow Weaving 75% (not in our lists)**; **Shadow Vulnerability 65% (not in our lists)**
- Enchants: Head: Agility +8 73%; Neck: Agility +5 99%; Back: +5 Agility 91%; Chest: All Stats +4 54%, All Stats +3 43%; Wrist: +9 Agility 90%; Hands: Agility +10 90%; Legs: Agility +8 63%; Feet: Agility +7 83%; Main hand: Weapon Damage +9 84%

Not measured yet: no saved report of this spec against a logged raid boss.

## Beast Mastery Hunter

Top logged kills: Auto Shot 28.7% (24 a minute); Pet 23.3%; Serpent Sting 10.9% (4 a minute); Aimed Shot 10.8% (6 a minute); Summon Hawk 10% (5.9 a minute); Volley 4.7% (0.9 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Summon Hawk | 10% of the logged damage at 5.9 casts a minute | 10% |
| built 2026-12-23 | The pet's swings and abilities | Pet 23% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 98%; Flask of Natural Aggression 65%; Juju Might 63%; Elixir of Greater Fortitude 38%; Elixir of the Phalanx 38%
- On the weapon: Main hand: Lesser Mana Oil 82%; Off hand: Lesser Mana Oil 88%
- Raid buffs: Gift of the Wild 85%; Prayer of Spirit 85%; Prayer of Fortitude 83%; Greater Blessing of Kings 77%; Greater Blessing of Wisdom 73%; Arcane Brilliance 72%; Leader of the Pack 35%
- On the boss: Hunter's Mark 100%; Curse of the Elements 98%; Faerie Fire 97%; **Gift of Arthas 97% (not in our lists)**; Sunder Armor 97%; Judgement of Wisdom 95%; **Hemorrhage 77% (not in our lists)**; **Judgement of the Crusader 75% (not in our lists)**; **Shadow Vulnerability 73% (not in our lists)**
- Enchants: Head: Agility +8 61%; Neck: Agility +5 100%; Back: +5 Agility 90%; Chest: All Stats +3 50%, All Stats +4 45%; Wrist: +9 Agility 89%; Hands: Agility +10 95%; Legs: Agility +8 43%; Feet: Agility +7 50%, Speed Increase 30%; Main hand: Agility +25 93%; Ranged / relic: +2% Crit 62%, Scope (+7 Damage) 38%

Not measured yet: no saved report of this spec against a logged raid boss.

## Marksmanship Hunter

Top logged kills: Auto Shot 35.1% (24.1 a minute); Aimed Shot 13.4% (5.7 a minute); Serpent Sting 13.2% (4 a minute); Arcane Shot 12.2% (10.3 a minute); Sniper Shot 6.9% (2.6 a minute); Volley 6.5% (0.9 a minute); Multi-Shot 4.5% (2.3 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Sniper Shot, and Volley on several enemies | 6.9% and 6.5% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 98%; Juju Might 70%; Flask of Natural Aggression 63%; Elixir of Greater Fortitude 42%
- On the weapon: Main hand: Lesser Mana Oil 90%; Off hand: Lesser Mana Oil 82%
- Raid buffs: Gift of the Wild 93%; Prayer of Fortitude 93%; Prayer of Spirit 93%; Arcane Brilliance 73%; Greater Blessing of Kings 70%; Greater Blessing of Wisdom 65%; Greater Blessing of Might 35%; Leader of the Pack 32%
- On the boss: Hunter's Mark 100%; Judgement of Wisdom 100%; Curse of the Elements 97%; Faerie Fire 97%; Sunder Armor 97%; **Gift of Arthas 88% (not in our lists)**; **Hemorrhage 73% (not in our lists)**; **Judgement of the Crusader 73% (not in our lists)**; **Shadow Weaving 72% (not in our lists)**; **Shadow Vulnerability 67% (not in our lists)**
- Enchants: Head: Agility +8 85%; Neck: Agility +5 100%; Back: +5 Agility 92%; Chest: All Stats +4 57%, All Stats +3 40%; Wrist: +9 Agility 95%; Hands: Agility +10 98%; Legs: Agility +8 65%; Feet: Agility +7 48%, Speed Increase 42%; Main hand: Agility +25 94%; Off hand: Agility +15 100%; Ranged / relic: +2% Crit 82%

Not measured yet: no saved report of this spec against a logged raid boss.

## Survival Hunter

Top logged kills: Melee 13.9%; Auto Shot 10% (12.7 a minute); Raptor Strike 9.9% (7.4 a minute); Pet 9.3%; Explosive Trap 7.1% (1.2 a minute); Serpent Sting 6.7% (2.8 a minute); Windfury Totem 6%; Mongoose Bite 5.8% (5.2 a minute); Arcane Shot 4.2% (7.3 a minute); Multi-Shot 3.8% (3.5 a minute); Aimed Shot 3.2% (2.9 a minute); Immolation Trap 3% (1.6 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | In and out: Raptor Strike weaving, Mongoose Bite by dodge chance | Raptor Strike 7.4 a minute, Mongoose Bite 5.2: far more Mongoose Bite than a dodge chance gives |  |
| not checked | Traps (Explosive, Immolation) | 7.1% and 3% of the logged damage | 10% |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 88%; Winterfall Firewater 55%; Elixir of Greater Strength 48%; Juju Power 48%; Flask of Natural Aggression 40%; Juju Might 40%; Elixir of the Phalanx 37%; Elixir of Greater Fortitude 33%
- On the weapon: Main hand: Elemental Sharpening Stone 54%; Main hand: Dense Sharpening Stone 31%; Off hand: Dense Sharpening Stone 52%; Off hand: Elemental Sharpening Stone 35%
- Raid buffs: Gift of the Wild 88%; Prayer of Fortitude 88%; Prayer of Spirit 87%; Arcane Brilliance 72%; Greater Blessing of Kings 70%; Greater Blessing of Wisdom 55%; Greater Blessing of Might 52%; Leader of the Pack 40%; Battle Shout 38%
- On the boss: Hunter's Mark 100%; Sunder Armor 100%; Faerie Fire 97%; Judgement of Wisdom 95%; **Gift of Arthas 93% (not in our lists)**; Curse of the Elements 92%; **Judgement of the Crusader 82% (not in our lists)**; **Hemorrhage 72% (not in our lists)**; **Shadow Weaving 70% (not in our lists)**; **Shadow Vulnerability 67% (not in our lists)**
- Enchants: Head: Agility +8 54%, Attack Speed +1% 40%; Neck: Agility +5 100%; Back: +5 Agility 92%; Chest: All Stats +4 54%, All Stats +3 40%; Wrist: +9 Agility 92%; Hands: Agility +10 72%; Legs: Agility +8 42%, Attack Speed +1% 39%; Feet: Speed Increase 69%; Main hand: Agility +25 42%, Crusader 38%; Off hand: Agility +15 81%; Ranged / relic: Scope (+7 Damage) 50%, +2% Crit 50%

Not measured yet: no saved report of this spec against a logged raid boss.

## Arcane Mage

Top logged kills: Arcane Missiles 19% (18.7 a minute); Arcane Explosion 18.2% (3.9 a minute); Arcane Wrath 14.9% (3.1 a minute); Arcane Blast 14.2% (9.1 a minute); Fire Blast 13.3% (7.6 a minute); Pyroblast 12.3% (2.8 a minute); Ignite 3.2%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | The Arcane tab casts arcane spells only; the logs' Arcane mages cast Fire Blast and Pyroblast too | Fire Blast 13.3%, Pyroblast 12.3% | 26% |
| not checked | Arcane Explosion on several enemies; Arcane Wrath | 18.2% and 14.9% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 100%; Food (Well Fed) 97%; Elixir of Fire Power 88%; Elixir of the Mongoose 86%; Elixir of Greater Fortitude 46%; Major Spellblasting Potion 46%; Elixir of the Phalanx 42%; Rumsey Rum Black Label 32%
- On the weapon: Main hand: Wizard Oil 97%
- Raid buffs: Arcane Brilliance 95%; Prayer of Fortitude 92%; Prayer of Spirit 92%; Gift of the Wild 88%; Greater Blessing of Kings 76%; Greater Blessing of Wisdom 66%; Battle Shout 37%; Leader of the Pack 36%
- On the boss: Curse of the Elements 100%; Judgement of Wisdom 98%; Sunder Armor 97%; Faerie Fire 95%; **Gift of Arthas 86% (not in our lists)**; **Hemorrhage 86% (not in our lists)**; Hunter's Mark 85%; **Judgement of the Crusader 76% (not in our lists)**; **Shadow Weaving 71% (not in our lists)**; **Shadow Vulnerability 64% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 88%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 38%; Chest: Intellect +10 44%, Spell Power +6 and Armor +40 40%; Wrist: +16 Spell Power 98%; Hands: Spell Power +6 and Armor +40 55%; Legs: Healing and Spell Damage +8 57%, Spell Power +6 and Armor +40 32%; Feet: Spell Power +6 and Armor +40 52%, Speed Increase 40%; Main hand: Revelation 66%, +65 Spell Power 32%; Off hand: +6 Intellect and +5 Spirit 86%

Not measured yet: no saved report of this spec against a logged raid boss.

## Fire Mage

Top logged kills: Pyroblast 24.2% (4.7 a minute); Fire Blast 18.2% (8.3 a minute); Scorch 17.6% (14.2 a minute); Ignite 10.4%; Arcane Explosion 6.8% (1.9 a minute); Arcane Missiles 4% (6.3 a minute); Arcane Blast 3% (2.7 a minute); Blast Wave 2.7% (0.9 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | The Fire tab casts fire spells only; the logs' Fire mages cast Arcane Explosion, Missiles and Blast too | 6.8%, 4% and 3% | 14% |
| not checked | Ignite | 10.4% of the logged damage | 10% |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 100%; Food (Well Fed) 100%; Elixir of the Mongoose 93%; Elixir of Fire Power 87%; Elixir of Greater Fortitude 47%; Major Spellblasting Potion 42%; Elixir of the Phalanx 33%
- On the weapon: Main hand: Wizard Oil 97%
- Raid buffs: Arcane Brilliance 92%; Gift of the Wild 90%; Prayer of Fortitude 87%; Prayer of Spirit 85%; Greater Blessing of Wisdom 78%; Greater Blessing of Kings 62%; Battle Shout 42%
- On the boss: Curse of the Elements 100%; **Fire Vulnerability 100% (not in our lists)**; Judgement of Wisdom 95%; Sunder Armor 93%; Faerie Fire 92%; **Hemorrhage 85% (not in our lists)**; Hunter's Mark 82%; **Gift of Arthas 80% (not in our lists)**; **Shadow Vulnerability 80% (not in our lists)**; **Judgement of the Crusader 75% (not in our lists)**; **Shadow Weaving 65% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 85%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 34%; Chest: Spell Power +6 and Armor +40 79%; Wrist: +16 Spell Power 97%; Hands: Spell Power +6 and Armor +40 75%; Legs: Healing and Spell Damage +8 48%, Spell Power +6 and Armor +40 38%; Feet: Spell Power +6 and Armor +40 56%, Speed Increase 36%; Main hand: +65 Spell Power 63%, Revelation 35%; Off hand: +6 Intellect and +5 Spirit 72%

Not measured yet: no saved report of this spec against a logged raid boss.

## Frost Mage

Top logged kills: Frostbolt 52.3% (15 a minute); Cone of Cold 16.5% (2.9 a minute); Ice Lance 8.5% (2.2 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Cone of Cold and Ice Lance beside Frostbolt | 16.5% and 8.5% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Food (Well Fed) 95%; Greater Arcane Elixir 93%; Elixir of the Mongoose 86%; Major Spellblasting Potion 43%
- On the weapon: Main hand: Wizard Oil 93%
- Raid buffs: Arcane Brilliance 70%; Prayer of Fortitude 68%; Prayer of Spirit 68%; Gift of the Wild 66%; Battle Shout 59%; Greater Blessing of Kings 50%; Greater Blessing of Wisdom 45%; Leader of the Pack 43%; Trueshot Aura 30%
- On the boss: Curse of the Elements 96%; Sunder Armor 95%; Judgement of Wisdom 91%; **Winter's Chill 91% (not in our lists)**; Faerie Fire 88%; Hunter's Mark 88%; **Judgement of the Crusader 71% (not in our lists)**; **Hemorrhage 68% (not in our lists)**; **Shadow Vulnerability 68% (not in our lists)**; **Shadow Weaving 64% (not in our lists)**; **Gift of Arthas 61% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 68%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 31%; Chest: Spell Power +6 and Armor +40 54%; Wrist: +16 Spell Power 89%; Hands: Spell Power +6 and Armor +40 43%, Haste +1% 35%; Legs: Healing and Spell Damage +8 35%, Spell Power +6 and Armor +40 35%; Feet: Spell Power +6 and Armor +40 44%, Speed Increase 34%; Main hand: +65 Spell Power 49%, Revelation 47%; Off hand: +6 Intellect and +5 Spirit 62%

Not measured yet: no saved report of this spec against a logged raid boss.

## Retribution Paladin

Top logged kills: Seal of Command 20.4% (7.3 a minute); Melee 17.9%; Consecration 12.5% (6.1 a minute); Windfury Totem 10.4%; Holy Strike 8.8% (5.8 a minute); Judgement of Command 8.2%; Seal of Righteousness 6.3% (4.1 a minute); Hammer of Wrath 3.4% (1.7 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Seals and judgements (Seal of Command, Judgement of Command, Seal of Righteousness) | 20.4%, 8.2% and 6.3% of the logged damage | 35% |
| not checked | Consecration, Holy Strike, Hammer of Wrath below 20% health | 12.5%, 8.8% and 3.4% |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 100%; Food (Well Fed) 95%; Elixir of the Mongoose 93%; Winterfall Firewater 88%; Major Spellblasting Potion 68%; Elixir of the Phalanx 50%; Elixir of Greater Strength 50%; Juju Power 43%
- On the weapon: Main hand: Shadow Oil 54%
- Raid buffs: Gift of the Wild 80%; Prayer of Fortitude 72%; Prayer of Spirit 72%; Greater Blessing of Kings 70%; Arcane Brilliance 58%; Greater Blessing of Might 47%; Battle Shout 45%; Greater Blessing of Wisdom 40%; Leader of the Pack 32%
- On the boss: Curse of the Elements 98%; Sunder Armor 98%; Judgement of Wisdom 97%; Faerie Fire 95%; **Judgement of the Crusader 92% (not in our lists)**; **Gift of Arthas 87% (not in our lists)**; **Hemorrhage 85% (not in our lists)**; Hunter's Mark 83%; **Shadow Vulnerability 72% (not in our lists)**; **Shadow Weaving 63% (not in our lists)**
- Enchants: Head: Attack Speed +1% 79%; Neck: +6 Spell Power 82%; Back: +5 Agility 86%; Chest: All Stats +4 46%, All Stats +3 42%; Wrist: +16 Spell Power 91%; Hands: Haste +1% 39%, Strength +10 31%; Legs: Attack Speed +1% 76%; Feet: Agility +7 59%; Main hand: Crusader 94%

Not measured yet: no saved report of this spec against a logged raid boss.

## Shadow Priest

Top logged kills: Mind Flay 34.9% (10.4 a minute); Shadow Word: Pain 26.4% (3.4 a minute); Mind Blast 17.2% (6.7 a minute); Devouring Plague 10.8% (2.4 a minute); Shadow Word: Death 7.2% (2.9 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Whether Mind Flay / Shadow Word: Pain / Mind Blast / Devouring Plague / Shadow Word: Death come out at the logs' pace | No saved report of a shadow priest yet |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 98%; Elixir of Shadow Power 98%; Flask of Supreme Power 98%; Food (Well Fed) 97%; Elixir of the Mongoose 93%; Major Spellblasting Potion 85%; Elixir of Greater Fortitude 37%
- On the weapon: Main hand: Wizard Oil 98%
- Raid buffs: Prayer of Fortitude 92%; Prayer of Spirit 92%; Gift of the Wild 88%; Arcane Brilliance 72%; Greater Blessing of Kings 67%; Greater Blessing of Wisdom 63%; Battle Shout 47%; Leader of the Pack 38%
- On the boss: Curse of the Elements 98%; **Shadow Weaving 98% (not in our lists)**; Sunder Armor 95%; Faerie Fire 93%; Judgement of Wisdom 92%; **Gift of Arthas 85% (not in our lists)**; Hunter's Mark 82%; **Hemorrhage 78% (not in our lists)**; **Judgement of the Crusader 72% (not in our lists)**; **Shadow Vulnerability 70% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 90%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 35%; Chest: Spell Power +6 and Armor +40 89%; Wrist: +16 Spell Power 98%; Hands: Spell Power +6 and Armor +40 87%; Legs: Spell Power +6 and Armor +40 48%, Healing and Spell Damage +8 40%; Feet: Spell Power +6 and Armor +40 46%, Speed Increase 46%; Main hand: +65 Spell Power 78%; Off hand: +6 Intellect and +5 Spirit 61%

Not measured yet: no saved report of this spec against a logged raid boss.

## Assassination Rogue

Top logged kills: Eviscerate 23.1% (9.8 a minute); Melee 22.3%; Mutilate 20.8% (14.2 a minute); Deadly Poison IV 8.8% (0.1 a minute); Instant Poison VI 7.7% (0.1 a minute); Windfury Totem 6.2%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Poisons | Deadly Poison 8.8% and Instant Poison 7.7% of the logged damage | 16% |
| open | Vanish to open from stealth again | Model's own note |  |
| built 2026-12-27 | Combo points, finishers, the opener from stealth | Mutilate 14.3 / Eviscerate 9.9 a minute; Garrote opens |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Winterfall Firewater 90%; Food (Well Fed) 88%; Elixir of Greater Strength 67%; Rumsey Rum Black Label 42%; Elixir of the Phalanx 35%; Flask of Natural Aggression 35%; Elixir of Greater Fortitude 33%; Juju Power 33%
- On the weapon: Main hand: Elemental Sharpening Stone 50%; Main hand: Dense Sharpening Stone 48%; Off hand: Elemental Sharpening Stone 53%; Off hand: Dense Sharpening Stone 45%
- Raid buffs: Gift of the Wild 85%; Prayer of Fortitude 80%; Prayer of Spirit 80%; Greater Blessing of Might 70%; Arcane Brilliance 67%; Greater Blessing of Kings 63%; Battle Shout 47%; Leader of the Pack 30%
- On the boss: Faerie Fire 98%; Judgement of Wisdom 97%; Sunder Armor 97%; Curse of the Elements 92%; **Gift of Arthas 92% (not in our lists)**; Hunter's Mark 85%; **Judgement of the Crusader 77% (not in our lists)**; **Shadow Vulnerability 73% (not in our lists)**; **Shadow Weaving 73% (not in our lists)**; **Hemorrhage 52% (not in our lists)**
- Enchants: Head: Agility +8 55%, Attack Speed +1% 30%; Neck: Agility +5 100%; Back: +5 Agility 93%; Chest: All Stats +4 48%, All Stats +3 37%; Wrist: +9 Agility 92%; Hands: Agility +10 97%; Legs: Agility +8 40%; Feet: Speed Increase 73%; Main hand: Crusader 99%; Off hand: Crusader 94%

Not measured yet: no saved report of this spec against a logged raid boss.

## Combat Rogue

Top logged kills: Melee 34.3%; Sinister Strike 21.3% (20 a minute); Eviscerate 11.6% (3.6 a minute); Windfury Totem 8.9%; Deadly Poison IV 8.4%; Instant Poison VI 5.4%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Poisons | Deadly Poison 8.4% and Instant Poison 5.4% of the logged damage | 14% |
| built 2026-12-27 | Combo points and finishers | Sinister Strike 20 / Eviscerate 3.6 a minute |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Winterfall Firewater 96%; Food (Well Fed) 74%; Elixir of Greater Strength 68%; Elixir of Greater Fortitude 46%; Flask of Natural Aggression 32%; Juju Power 32%
- On the weapon: Main hand: Elemental Sharpening Stone 42%; Main hand: Dense Sharpening Stone 40%; Off hand: Dense Sharpening Stone 48%; Off hand: Elemental Sharpening Stone 44%
- Raid buffs: Prayer of Fortitude 96%; Prayer of Spirit 95%; Gift of the Wild 88%; Greater Blessing of Kings 74%; Greater Blessing of Might 70%; Arcane Brilliance 68%; Battle Shout 44%; Leader of the Pack 39%
- On the boss: Sunder Armor 98%; Curse of the Elements 95%; **Gift of Arthas 93% (not in our lists)**; Judgement of Wisdom 93%; Faerie Fire 89%; Hunter's Mark 89%; **Judgement of the Crusader 77% (not in our lists)**; **Shadow Weaving 75% (not in our lists)**; **Shadow Vulnerability 63% (not in our lists)**
- Enchants: Head: Agility +8 52%; Neck: Agility +5 100%; Back: +5 Agility 86%; Chest: All Stats +3 42%, All Stats +4 41%; Wrist: +9 Agility 89%; Hands: Agility +10 93%; Legs: Agility +8 36%; Feet: Speed Increase 65%; Main hand: Crusader 99%; Off hand: Crusader 95%; Ranged / relic: Scope (+7 Damage) 68%

Not measured yet: no saved report of this spec against a logged raid boss.

## Subtlety Rogue

Top logged kills: Death Mark 25.1% (5.3 a minute); Melee 17.8%; Hemorrhage 16.1% (17.8 a minute); Rupture 9.8% (2.8 a minute); Garrote 8.8% (2.2 a minute); Windfury Totem 8.1%; Deadly Poison IV 5.2% (0.4 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Poisons | Deadly Poison 5.2% of the logged damage | 5% |
| not checked | Death Mark | 25.1% of the logged damage at 5.3 casts a minute | 25% |
| built 2026-12-27 | Openers from stealth, Premeditation, bleeds | Garrote 8.8%, Rupture 9.8% |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Winterfall Firewater 83%; Elixir of the Phalanx 57%; Juju Power 55%; Food (Well Fed) 55%; Rumsey Rum Black Label 50%; Elixir of Greater Strength 43%; Flask of Natural Aggression 42%; Elixir of Greater Fortitude 32%
- On the weapon: Main hand: Elemental Sharpening Stone 66%; Off hand: Elemental Sharpening Stone 69%
- Raid buffs: Gift of the Wild 93%; Prayer of Fortitude 90%; Prayer of Spirit 90%; Greater Blessing of Might 77%; Greater Blessing of Kings 67%; Arcane Brilliance 65%; Leader of the Pack 38%; Battle Shout 35%
- On the boss: **Hemorrhage 100% (not in our lists)**; Sunder Armor 100%; Faerie Fire 98%; Curse of the Elements 95%; **Gift of Arthas 95% (not in our lists)**; Judgement of Wisdom 93%; Hunter's Mark 83%; **Judgement of the Crusader 77% (not in our lists)**; **Shadow Weaving 70% (not in our lists)**; **Shadow Vulnerability 67% (not in our lists)**
- Enchants: Head: Agility +8 77%; Neck: Agility +5 100%; Back: +5 Agility 96%; Chest: All Stats +4 55%, All Stats +3 34%; Wrist: +9 Agility 96%; Hands: Agility +10 98%; Legs: Agility +8 59%; Feet: Speed Increase 82%; Main hand: Crusader 100%; Off hand: Crusader 85%; Ranged / relic: Scope (+7 Damage) 83%

Not measured yet: no saved report of this spec against a logged raid boss.

## Elemental Shaman

Top logged kills: Lightning Bolt 53.8% (19.8 a minute); Chain Lightning 19% (5 a minute); Flame Shock 8.2% (2.7 a minute); Magma Totem 7.7% (1.1 a minute); Fire Nova 7.1% (1.4 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Lightning Overload: a second bolt at half damage on about 3 casts in 10 | 7.2% (Lightning Bolt) + 1.9% (Chain Lightning) of the logged damage | 9% |
| not checked | Lightning Mastery / Clearcasting | On every logged elemental shaman, about 14% of the time |  |
| built 2026-12-26 | Magma Totem and Fire Nova on one enemy | 7.7% and 7.1% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Flask of Supreme Power 100%; Food (Well Fed) 98%; Elixir of Nature Power 93%; Major Spellblasting Potion 78%; Elixir of the Mongoose 77%; Elixir of Fire Power 70%; Elixir of Greater Fortitude 35%
- On the weapon: Main hand: Wizard Oil 97%
- Raid buffs: Gift of the Wild 95%; Prayer of Fortitude 92%; Prayer of Spirit 92%; Greater Blessing of Kings 80%; Arcane Brilliance 77%; Greater Blessing of Wisdom 65%; Battle Shout 53%; Greater Blessing of Might 42%
- On the boss: Curse of the Elements 100%; Faerie Fire 97%; Judgement of Wisdom 97%; Sunder Armor 92%; Hunter's Mark 88%; **Hemorrhage 78% (not in our lists)**; **Gift of Arthas 73% (not in our lists)**; **Judgement of the Crusader 73% (not in our lists)**; **Shadow Vulnerability 72% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 70%; Neck: +6 Spell Power 100%; Chest: Spell Power +6 and Armor +40 78%; Wrist: +16 Spell Power 94%; Hands: Nature Damage +20 35%, Spell Power +6 and Armor +40 31%; Legs: Spell Power +6 and Armor +40 40%, Healing and Spell Damage +8 36%; Feet: Spell Power +6 and Armor +40 59%; Main hand: Revelation 84%; Off hand: +6 Intellect and +5 Spirit 32%

Not measured yet: no saved report of this spec against a logged raid boss.

## Enhancement Shaman

Top logged kills: Melee 18%; Windfury Weapon 16.5%; Fire Nova 12.1% (6.8 a minute); Lightning Bolt 11.8% (4.5 a minute); Earth Shock 9.2% (6.1 a minute); Magma Totem 9% (1.5 a minute); Windfury Totem 6.2% (0.2 a minute); Stormstrike 5.9% (7.1 a minute); Flame Shock 5.3% (2.6 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | A Maelstrom stack won while the stacks are full is lost | Model's own note |  |
| built 2026-12-26 | Maelstrom Weapon's Lightning Bolt, Stormstrike's charge on nature damage | Lightning Bolt 11.8% of the logged damage at 4.5 casts a minute |  |
| built 2026-12-26 | Magma Totem, Fire Nova, Windfury Totem | 9%, 12.1% and 6.2% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 98%; Flask of Supreme Power 98%; Elixir of the Mongoose 90%; Winterfall Firewater 86%; Elixir of Nature Power 70%; Elixir of Fire Power 62%; Juju Power 52%; Food (Well Fed) 46%; Elixir of the Phalanx 44%; Rumsey Rum Black Label 38%; Elixir of Greater Strength 36%; Elixir of Greater Fortitude 30%
- On the weapon: Main hand: Shadow Oil 58%
- Raid buffs: Gift of the Wild 82%; Prayer of Fortitude 78%; Prayer of Spirit 78%; Arcane Brilliance 66%; Greater Blessing of Kings 60%; Battle Shout 46%; Greater Blessing of Might 34%; Leader of the Pack 34%; Greater Blessing of Wisdom 30%
- On the boss: Sunder Armor 100%; Faerie Fire 98%; Curse of the Elements 92%; Judgement of Wisdom 92%; **Gift of Arthas 90% (not in our lists)**; Hunter's Mark 82%; **Hemorrhage 80% (not in our lists)**; **Judgement of the Crusader 70% (not in our lists)**; **Shadow Vulnerability 66% (not in our lists)**; **Shadow Weaving 66% (not in our lists)**
- Enchants: Head: Attack Speed +1% 91%; Neck: Strength +5 90%; Back: +5 Agility 84%; Chest: All Stats +4 52%, All Stats +3 38%; Wrist: Strength +9 44%; Hands: Haste +1% 72%; Legs: Attack Speed +1% 85%; Feet: Speed Increase 61%; Main hand: Crusader 78%

Not measured yet: no saved report of this spec against a logged raid boss.

## Affliction Warlock

Top logged kills: Wrack 25.5% (8.3 a minute); Bane of Agony 24.6% (2.6 a minute); Corruption 21.3% (3.7 a minute); Siphon Life 6.3% (2 a minute); Inferno 6% (0.4 a minute); Shadow Bolt 5.7% (2.3 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Shadow Trance: Shadow Bolt only when it is free and instant | Shadow Bolt 5.7% at 2.3 casts a minute; Shadow Trance up 11% of the time | 6% |
| not checked | Wrack as the filler, with the DoTs kept up | Wrack 25.5% at 8.4 casts a minute; Bane of Agony 24.6%, Corruption 21.3%, Siphon Life 6.3% |  |
| built 2026-12-27 | One Bane on the enemy at a time | WoWSims Forever, sim/warlock/warlock.go |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Greater Arcane Elixir 100%; Elixir of Shadow Power 100%; Flask of Supreme Power 100%; Food (Well Fed) 100%; Major Spellblasting Potion 93%; Elixir of the Mongoose 88%; Elixir of Greater Fortitude 53%; Rumsey Rum Black Label 42%; Elixir of Fire Power 33%
- On the weapon: Main hand: Wizard Oil 97%
- Raid buffs: Gift of the Wild 87%; Prayer of Fortitude 85%; Prayer of Spirit 85%; Greater Blessing of Kings 75%; Greater Blessing of Wisdom 72%; Arcane Brilliance 62%; Leader of the Pack 38%; Battle Shout 35%
- On the boss: Curse of the Elements 98%; Faerie Fire 97%; **Gift of Arthas 97% (not in our lists)**; Hunter's Mark 95%; Sunder Armor 95%; Judgement of Wisdom 93%; **Shadow Vulnerability 90% (not in our lists)**; **Hemorrhage 83% (not in our lists)**; **Judgement of the Crusader 75% (not in our lists)**; **Shadow Weaving 72% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 94%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 42%; Chest: Spell Power +6 and Armor +40 93%; Wrist: +16 Spell Power 99%; Hands: Spell Power +6 and Armor +40 91%; Legs: Healing and Spell Damage +8 58%, Spell Power +6 and Armor +40 32%; Feet: Speed Increase 54%, Spell Power +6 and Armor +40 38%; Main hand: +65 Spell Power 80%; Off hand: +6 Intellect and +5 Spirit 59%

Not measured yet: no saved report of this spec against a logged raid boss.

## Demonology Warlock

Top logged kills: Searing Pain 18.3% (11.3 a minute); Hellfire Effect 15.7%; Pet 8.2% (0.1 a minute); Bane of Doom 7.8% (0.7 a minute); Corruption 7.8% (2.8 a minute); Immolate 7.1% (3.3 a minute); Soul Fire 3.6% (1.5 a minute); Bane of Agony 3.2% (0.8 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Decimation: Soul Fire made quick | Soul Fire 3.6% of the logged damage at 1.5 casts a minute | 4% |
| not checked | Demonic Pact / Demonic Knowledge / Demonic Brand | On every logged demonology warlock |  |
| built 2026-12-23 | The demon's swings and abilities | Pet and Succubus about 15% of the logged damage |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Food (Well Fed) 100%; Greater Arcane Elixir 97%; Elixir of Shadow Power 93%; Elixir of the Mongoose 86%; Elixir of Fire Power 78%; Major Spellblasting Potion 49%; Elixir of Greater Fortitude 39%
- On the weapon: Main hand: Wizard Oil 95%
- Raid buffs: Gift of the Wild 88%; Prayer of Fortitude 88%; Prayer of Spirit 88%; Arcane Brilliance 78%; Greater Blessing of Kings 56%; Greater Blessing of Wisdom 51%; Battle Shout 42%; Leader of the Pack 39%; Blood Pact 32%
- On the boss: Curse of the Elements 98%; Sunder Armor 98%; Faerie Fire 93%; Hunter's Mark 83%; Judgement of Wisdom 83%; **Judgement of the Crusader 75% (not in our lists)**; **Hemorrhage 73% (not in our lists)**; **Gift of Arthas 69% (not in our lists)**; **Shadow Weaving 68% (not in our lists)**; **Shadow Vulnerability 66% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 80%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 37%; Chest: Spell Power +6 and Armor +40 85%; Wrist: +16 Spell Power 90%; Hands: Spell Power +6 and Armor +40 60%; Legs: Spell Power +6 and Armor +40 46%, Healing and Spell Damage +8 34%; Feet: Speed Increase 55%; Main hand: +65 Spell Power 50%, Revelation 41%; Off hand: +6 Intellect and +5 Spirit 47%

Not measured yet: no saved report of this spec against a logged raid boss.

## Destruction Warlock

Top logged kills: Incinerate 34.6% (10.8 a minute); Immolate 13.7% (3.7 a minute); Conflagrate 11.2% (4.7 a minute); Bane of Doom 7.3% (0.7 a minute); Shadowburn 6% (3.5 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| not checked | Incinerate / Immolate / Conflagrate / Shadowburn at the logs' pace | 34.6% (10.8 a minute), 13.7%, 11.2% (4.7), 6% (3.5) |  |
| not checked | Bane of Doom's own share of spell power (ours: a long damage-over-time spell's) | The game's tables, unread |  |
| built 2026-12-27 | The Destruction tab cast no Bane | Bane of Doom in 86% of the logged kills (7.3% of the damage), Bane of Agony in 58% | 7% |

Kit in the top kills (share of the kills that had it):

- Consumables: Flask of Supreme Power 100%; Food (Well Fed) 100%; Greater Arcane Elixir 98%; Elixir of Fire Power 88%; Elixir of the Mongoose 84%; Elixir of Shadow Power 78%; Major Spellblasting Potion 56%; Major Troll's Blood Elixir 34%; Elixir of Greater Fortitude 30%; Elixir of the Phalanx 30%
- On the weapon: Main hand: Wizard Oil 91%
- Raid buffs: Gift of the Wild 88%; Prayer of Fortitude 84%; Prayer of Spirit 84%; Arcane Brilliance 76%; Greater Blessing of Wisdom 66%; Greater Blessing of Kings 58%; Battle Shout 54%; Leader of the Pack 52%
- On the boss: Curse of the Elements 100%; Judgement of Wisdom 98%; Faerie Fire 96%; Sunder Armor 96%; Hunter's Mark 94%; **Hemorrhage 84% (not in our lists)**; **Judgement of the Crusader 72% (not in our lists)**; **Gift of Arthas 68% (not in our lists)**; **Shadow Weaving 68% (not in our lists)**
- Enchants: Head: Healing and Spell Damage +8 64%; Neck: +6 Spell Power 100%; Back: +5 All Resistances 32%; Chest: Spell Power +6 and Armor +40 72%; Wrist: +16 Spell Power 81%; Hands: Spell Power +6 and Armor +40 40%, Haste +1% 35%; Legs: Spell Power +6 and Armor +40 45%; Feet: Speed Increase 47%, Spell Power +6 and Armor +40 30%; Main hand: Revelation 52%, +65 Spell Power 37%; Off hand: +6 Intellect and +5 Spirit 44%

Not measured yet: no saved report of this spec against a logged raid boss.

## Arms Warrior

Top logged kills: Mortal Strike 17.7% (8 a minute); Windfury Totem 15.8%; Melee 14.8%; Heroic Strike 9.1% (6.1 a minute); Execute 8.4% (3 a minute); Overpower 7.3% (3.9 a minute); Slam 5.1% (3.5 a minute); Deep Wound 4.1%; Spearing Strike 3.3% (3.3 a minute); Whirlwind 2.7% (1.2 a minute); Sweeping Strikes 2.6% (1 a minute); Rend 2.5% (2.6 a minute).

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Execute phase: the last fifth of a fight | Execute 8.4% of the logged damage | 8% |
| not checked | Deep Wound | 4.1% of the logged damage | 4% |
| not checked | Overpower (after a dodge), Slam, Spearing Strike | 7.3%, 5.1% and 3.3% of the logged damage |  |
| not checked | Heroic Strike as a rage dump on the next swing | 9.1% at 6.1 casts a minute |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 98%; Mighty Rage Potion 90%; Winterfall Firewater 87%; Elixir of the Phalanx 77%; Flask of Natural Aggression 77%; Juju Power 62%; Rumsey Rum Black Label 58%; Elixir of Greater Strength 38%; Major Troll's Blood Elixir 32%
- On the weapon: Main hand: Elemental Sharpening Stone 81%
- Raid buffs: Prayer of Fortitude 93%; Prayer of Spirit 92%; Gift of the Wild 90%; Greater Blessing of Might 80%; Greater Blessing of Kings 73%; Arcane Brilliance 72%; Battle Shout 52%; Leader of the Pack 40%
- On the boss: Sunder Armor 100%; Faerie Fire 93%; Judgement of Wisdom 90%; Hunter's Mark 87%; Curse of the Elements 85%; **Gift of Arthas 85% (not in our lists)**; **Hemorrhage 80% (not in our lists)**; **Judgement of the Crusader 73% (not in our lists)**; **Shadow Weaving 68% (not in our lists)**; **Shadow Vulnerability 67% (not in our lists)**
- Enchants: Head: Attack Speed +1% 75%; Neck: Strength +5 94%; Back: +5 Agility 85%; Chest: All Stats +4 47%, All Stats +3 44%; Wrist: Strength +9 65%; Hands: Strength +10 75%; Legs: Attack Speed +1% 64%; Feet: Speed Increase 56%; Main hand: Crusader 100%; Ranged / relic: Scope (+7 Damage) 53%

Not measured yet: no saved report of this spec against a logged raid boss.

## Fury Warrior

Top logged kills: Melee 22.1%; Heroic Strike 13.4% (12.1 a minute); Whirlwind 12.7% (5.8 a minute); Execute 11.4% (4.9 a minute); Windfury Totem 11.4%; Bloodthirst 10.2% (7.4 a minute); Cleave 4.6% (4.3 a minute); Deep Wound 4.2%.

| Status | Gap | What shows it | Size |
|---|---|---|---|
| open | Execute phase: the last fifth of a fight | Execute 11.4% of the logged damage | 11% |
| not checked | Deep Wound | 4.2% of the logged damage | 4% |
| not checked | Heroic Strike as a rage dump on the next swing; Flurry's uptime | Heroic Strike 13.4% at 12.1 casts a minute; Flurry up 87% of the time |  |

Kit in the top kills (share of the kills that had it):

- Consumables: Elixir of the Mongoose 100%; Food (Well Fed) 100%; Winterfall Firewater 92%; Juju Power 87%; Mighty Rage Potion 87%; Elixir of the Phalanx 78%; Flask of Natural Aggression 67%; Rumsey Rum Black Label 67%; Major Troll's Blood Elixir 55%
- On the weapon: Main hand: Elemental Sharpening Stone 89%; Off hand: Elemental Sharpening Stone 82%
- Raid buffs: Gift of the Wild 90%; Prayer of Spirit 87%; Prayer of Fortitude 85%; Greater Blessing of Kings 80%; Greater Blessing of Might 78%; Arcane Brilliance 67%; Leader of the Pack 40%; Battle Shout 30%
- On the boss: Sunder Armor 100%; Faerie Fire 98%; Curse of the Elements 97%; Judgement of Wisdom 97%; **Gift of Arthas 95% (not in our lists)**; **Hemorrhage 85% (not in our lists)**; Hunter's Mark 85%; **Judgement of the Crusader 80% (not in our lists)**; **Shadow Vulnerability 65% (not in our lists)**; **Shadow Weaving 65% (not in our lists)**
- Enchants: Head: Attack Speed +1% 88%; Neck: Strength +5 97%; Back: +5 Agility 93%; Chest: All Stats +4 63%, All Stats +3 36%; Wrist: Strength +9 82%; Hands: Strength +10 81%; Legs: Attack Speed +1% 85%; Feet: Speed Increase 54%, Agility +7 37%; Main hand: Crusader 100%; Off hand: Crusader 100%; Ranged / relic: Scope (+7 Damage) 50%

Not measured yet: no saved report of this spec against a logged raid boss.
