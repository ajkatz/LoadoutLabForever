# Listing text - Loadout Lab Forever

**Summary (one line):** Your best set for the fight in front of you: the best piece you own for every slot - by role, spec, target and place - as a DPS / HPS number, with the upgrades the game has for each slot and a button that puts the set on.

**Category:** Bags & Inventory (also: Combat, Class)

## Description

**Loadout Lab Forever** - for WoW: Forever. The sibling of the Loadout Lab plugin for RuneLite.

Forever's gear is horizontal: many pieces of about the same level, each good at something else, some of
them better in one kind of place or against one kind of monster. `/ll` opens one window that answers
"what should I wear for this?".

- **Your best set, slot by slot**, laid out like the character sheet - picked from what you own (worn,
  bags, bank) for the role and target you choose. A slot that changes has a green edge and says what it
  gains. **Equip** puts the set on.
- **A number, not a stat list:** the set is weighed as DPS (or HPS, or effective health for a tank, or
  mana back per 5 seconds) by a model of your own character - the spells in your spellbook at the ranks
  you know, the talents you have, your pet or demon, mana, potions.
- **A tab per role or spec:** melee / caster / healer / tank and the like; Affliction, Demonology,
  Destruction; Frost, Fire, Arcane; Combat, Assassination, Subtlety; Arms, Fury; a hunter's Ranged, Melee
  and In/out - with a hunter's ammunition and quiver as slots of their own.
- **A target:** a boss three levels above you, an enemy of your level, a player (PvP) - or a raid, a
  dungeon, or one boss of them: its level, its kind (undead, demon, dragonkin ...), its place, the
  length of the fight (your own kill times, once you have some). A whole raid or dungeon gives one set
  and the pieces to carry for single bosses.
- **Upgrades for every slot:** click a slot for the ladder - what in the game would beat your piece and
  where it comes from (quest, dungeon, raid, PvP, vendor, crafted, world drop), with sidegrades and
  downgrades on request. Gear you cannot get yet is grey: a level, a reputation, a rank, a profession, a
  dungeon's door. **Drops here** lists what the target's raid or dungeon has for you.
- **Mine / BiS:** your own set, or the best set of everything you could go and get today - with the best
  enchant for each piece.
- **Enchants and consumables:** a small square on every slot for its enchant (green edge: a better one
  exists; click for the ladder; hover for the materials it takes and how many you have), and a strip of the food, flask, elixirs, weapon oil or stone and potions
  that add the most.
- **Minimums you set:** "at least 8% hit", "100 mana per 5 while casting", "150 fire resistance for this
  boss", a tank's defense - the set reaches them at the least cost to the number.
- **What counts where:** set bonuses, bonuses against a kind of monster, gear that is stronger in a kind
  of place (with the AKForeverBiomes addon installed), world buffs and a group's buffs as you tick them.
- **Twinks and levelling:** only gear your level can wear, the next five levels in grey - or a max level
  of your own (`/ll maxlevel 19`).

**About the number.** It is made to show relative improvements between gear. Your DPS may be lower or
higher on any given fight; on average it comes out to this with an optimal rotation. It is a formula
model, not a played-out simulation, and parts of it rest on Classic's rules where Forever's have not been
measured. `/ll model` shows what the number is made of and what it leaves out. If it looks wrong, the
**Report** button gives you a short text to paste in the Discord below - no character name in it.

**The gear list** is built for game build 1.60.1.71542: gear that is in the game now. Raids that have
not opened are left out. English client wording only.

It reads the game and equips on your click; it never acts in combat, and heavy work (the BiS search)
runs a little each frame, pauses in a fight and stops when the window closes.

## Commands

`/ll` (or `/loadout`):

| Command | What it does |
| --- | --- |
| `/ll` | the window |
| `/ll role <name>` | the role or spec the set is for |
| `/ll target <boss, raid, dungeon, +2, same, pvp ...>` | what the number is against |
| `/ll upgrades <slot>` | what would be better in a slot |
| `/ll bis`, `/ll mine` | the best set you could get now / the best of what you have |
| `/ll drops` | what the target's raid or dungeon has that beats your set |
| `/ll hit <per cent>`, `/ll mp5 <number>`, `/ll need fire 150` | minimums the set must reach (`off` clears) |
| `/ll fight <minutes>` | how long the fight lasts |
| `/ll buffs` | world buffs and a group's buffs in the number |
| `/ll sources` | which sources the lists and BiS may use |
| `/ll maxlevel <level>` | list nothing above this level |
| `/ll model` | what the number is made of |
| `/ll report` | text to send when the number looks wrong |

Settings are per character.

## Optional

**AKForeverBiomes** - with it installed, gear that is stronger in a kind of place counts for the place
you stand in, or for the raid or dungeon you target.

## Community

Questions, bugs, a number that looks wrong: the AK Addons Discord - https://discord.gg/cFvvvHVm4J - or
the comments here.
