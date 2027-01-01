# Loadout Lab Forever

The best piece you own for every slot - for your role, for the place you are in - and a button that puts
them on. For the **WoW: Forever** game mode - the sibling of the Loadout Lab plugin for RuneLite, under
the same mark.

*Part of a small family of addons built for the WoW: Forever game mode, with one mission: minimalistic UI
additions that bring out the utility Blizzard's UI does not give - minimal in nature, no Lua errors,
always smooth.*

Status: **0.1.0 - the first release.** The number is a formula model and parts of it have had little play in the
game yet: the Report button (`/ll report`) is there for a number that looks wrong.

## What it does

Forever's gear is horizontal: many pieces of about the same level, each good at something else, some of
them better in one kind of place. `/ll` opens one window:

- **Your gear slots**, each where the character sheet has it - eight down the left (the shirt and the
  tabard in their places, faded: not gear, left alone), eight down the right, the three weapons side by
  side in the middle of the bottom: in each the piece picked for it. A slot that
  changes has a green edge, the piece's name and what it gains over the one that is on; beside it, what
  is *not* in that number (a "Use:" effect, a proc, an enchant it could not read).
- **Best for** - the role: melee damage, spell damage, healing, tank, ranged, cat, bear - the ones your
  class has - and, for a class that heals, **mana regen (in combat)**: the most mana coming back while
  you cast. A hunter, mage or warlock adds that role if they want it (**+** > "Role: Mana regen (in
  combat)", or `/ll role regen`; `/ll role regen off` takes it away). It starts on the role your talents
  point at.
- A hunter is not offered a thrown weapon, and one in the bags is not for the set: it fires no Auto Shot.
- **A spec is a tab of its own** for the classes whose specs play differently: warlock (Affliction,
  Demonology, Destruction), mage (Frost, Fire, Arcane), priest (Healer, Shadow, Holy damage), rogue
  (Combat, Assassination, Subtlety), warrior (Arms, Fury, Tank). A spec's tab is worked out by the same
  model as before, limited to the spells that spec plays - Affliction, Shadow and a mage's three: the
  spells of their school; Destruction: no DoT of Affliction's or drain (by name, and by the
  spellbook's own tab), but a Bane - every warlock keeps ONE Bane up, the one that does more in a fight
  of this length (Bane of Doom lands a minute after its cast); Combat / Assassination / Subtlety: Sinister Strike / Backstab / Hemorrhage as the
  builder; Arms: no Bloodthirst and no second weapon, Fury: no Mortal Strike. The talents are the ones
  you HAVE: the tab of your own spec is the true one, the others say what that way of playing would do
  with your talents as they are. The window opens on the spec you are in.
- **Rogues and cats: openers, combo points, finishing moves.** An ability that must be used from stealth
  or while prowling (Ambush, Garrote, Ravage, Pounce) is used once a fight - the best one, since the
  first takes you out of stealth - and Premeditation's points go with it. "Awards N combo points" is
  read off each builder; a finishing move is read at its five-point line (Eviscerate, Ferocious Bite,
  Rupture, Rip, Slice and Dice's haste) and takes five points, so the builders pace the finishers.
  Relentless Strikes, Ruthlessness, Seal Fate and Initiative are read from their own words. Attack
  power's share in a finisher or a bleed is WoWSims Forever's measured one. A bleed is not lowered by
  armor. All of them are rows of the Rotation panel; `/ll model` says the points made and spent a
  minute. Not counted: Vanish to open again, poisons, energy from shifting forms or Tiger's Fury, a
  finisher at fewer than five points, Expose Armor's worth to others.
- **Your pet is in the number** - a hunter's beast, a warlock's demon. While it is out its own sheet is
  read (what a swing of it does, how fast, its attack power) and its own spellbook (Claw, Bite,
  Firebolt, Lash of Pain: what their words say); that is kept, so the number holds while the pet is
  away. Its swings and abilities are parts of the number ("Cat: swings", "Imp: Firebolt"); one that
  casts does not swing; a beast's abilities go no faster than its focus pays for (6 a second: Classic's).
  A pet takes stats from you, so your gear is weighed with the pet in mind. How much it takes is
  LEARNED from the game: every look notes your stat and the pet's, and once they have been seen to move
  together (you changed a piece with the pet out) the share is the game's own. Until then a starting
  rule stands, the WoWSims Forever engine's - a hunter's pet: a tenth of your higher attack power
  (melee or ranged) as attack power; a demon: 17% of your spell damage as attack power and a tenth on a
  cast of its own. `/ll model` says what the pet was read as and which share is in use; `/ll ability pet
  off` leaves it out.
- **Solo or with a tank** - a chip for a melee role (and a hunter's In/out). With a tank you stand
  behind the enemy: nothing is parried. Solo it faces you: it parries your swings (14 in a hundred for a
  boss: Classic's), a strike that must come from behind (Backstab) is out, and what answers a dodge of
  yours (Mongoose Bite) is in. `/ll solo on | off | auto`. Unsaid: with a tank - but for a hunter in the
  Melee tab.
- **A hunter has three roles**, a tab each. **Ranged**: Auto Shot and the shots - no strike that needs
  the enemy at arm's length. **Melee**: swings and melee strikes - no shot (a minimum range, like
  Classic's). **In/out**: you shoot as in Ranged and step in each time Raptor Strike is ready - the
  strike and one swing of the weapon, then out again; a trip costs a second of shooting (`/ll trip 1.5`
  says yours). Mongoose Bite, which answers a dodge, is used only as often as you dodge - your dodge
  chance against an enemy swinging at you every two seconds (Classic's usual boss, an assumption) - and
  only where you are the one being hit: in Melee, not in In/out, unless you say otherwise (`/ll tanking
  on | off | auto`).
- **Hit at least** - a chance to hit the set must reach (over the base, as the character sheet says it;
  what your talents give counts). Worth is given up for hit only as far as the wish needs; a wish nothing
  you own can reach gives the set with the most hit, and the window says so.
- **Mana per 5 at least** - for a healing set the same box is the mana per 5 while casting the set must
  reach (`/ll mp5 100`): healing is given up for regen only as far as the wish needs. What consumables
  add is not counted towards it.
- **Spirit while casting** - the share of Spirit's regen that runs on while you cast is the game's own.
  A talent that adds to it for a while after an ability ("When you Stormstrike ... 50% mana regeneration
  while casting spells for 15 sec") counts for the part of a fight it is on in a role that presses that
  ability (melee, Mana regen), and not in a healing set - whether or not the buff was on when the
  window was opened.
- **In** - the place: here, no place, or a biome you are packing for. A bonus "in Snowy areas" counts
  only where the place is Snowy. This part needs **AKForeverBiomes**, which knows the places; without
  it the search still runs and a piece with such a bonus says so.
- **Against** - the kind of monster: Anything (where it starts), Undead, Demons, Beasts, ... A bonus
  that holds only against one kind ("+81 Attack Power when fighting Undead") counts for nothing in a
  set against anything, and in full once that kind is chosen. A piece with such a bonus says so.
- **Equip** puts the picks on - out of combat, on your click. **Right-click a slot** to put on that
  slot's pick alone. A moment later it looks at each slot: a piece that is not there is tried once more,
  and one that still is not on is named in chat ("Did not go on: Head") with what the game said in red.

Hover a slot for the piece's tooltip and what its worth is made of.

**Click a slot** for what you do not have: the pieces that would be better there than the set's pick,
the best first, each with what it gains and where it comes from - a quest, a dungeon or raid boss, a
drop in the world, a vendor, a profession - and "BoE" when it binds on equip. The **Sources** chip at the top says where gear may come from - a tick a source (quests, dungeons,
raids, PvP, vendors, crafted, world drops, named drops) and a tick a way of binding (on pickup, on
equip). What is unticked is left out of every slot's list, of BiS and of "Drops here" alike; the chip
says what is left out ("Sources: no raids, no PvP"). `/ll sources raids off`, `/ll sources all`. Kept
with the character. A piece is weighed exactly as one in your bags would be (role, place, against, your
weights): the game is asked what it gives, so the list fills in over a moment. Only pieces near the
picked piece's item level are asked about (fifteen item levels under it and everything above).

Below what is better comes the set's own pick (shaded), then **sidegrades** (yellow: worth up to a
twentieth of the pick's worth less) and **downgrades** (red), with the pieces you have among them - worn,
in the bags, in the bank. The best thirty you do not have are listed there; a piece worth nothing to the
role is not. "Hide downgrades" leaves only what is better; the choice is kept for each character. With a
two-hander picked, the hands are weighed together: a one-hander counts with the best off hand beside it
and an off hand with the best one-hander - the best of yours, or the best you could go and get now when
that is worth more (no level, standing or rank still to earn, no closed raid). The row names the piece
it is counted with, and says when it is not yours.

The off hand's list, for a class that holds a shield, always shows the best three shields you could get
near its top, also when a held piece is worth more: the number is then red and says how much less the
shield is worth than the pick. "Shields" in "From" lists shields alone, against the best one you have.

A piece only one class can get is listed for that class alone, even where the item itself names no
class: the second dungeon sets (The Five Thunders, Soulforge, ...) and the rewards of a class's own
quests.

Only gear that is in the game is listed: a piece from a raid that is not open yet (Molten Core,
Blackwing Lair, Zul'Gurub, both Ahn'Qiraj raids, Naxxramas) is left out, and so is a piece that needs
such a raid though its quest or recipe is found elsewhere (Fang of Korialstrasz: handed out in Silithus,
for the Scepter of the Shifting Sands). 

A piece that is in the game but that you cannot get yet is listed in **grey**, with what it needs in red:
a standing with a faction, a PvP rank you do not hold, and a PvP rank above the highest one anybody can
reach this week (the game itself tells that limit; the week it opens, the piece is plain again).

Where Wowhead names no source for a piece that is in the game - the Tier 1 class sets (a raid boss drops
a class token, a class quest takes it), some Hyjal Summit drops, the rewards of The Watchers - the source is
the one two other addons both have: the Dungeon Journal by Exehn and AtlasLoot Forever. Thank you to both.
Item levels are the game's own.

While leveling, a piece you can wear within the next five levels is listed in grey too, with the level
it needs - your own pieces as well; nothing higher is listed.

**A max level** (below the highest level only): the **+** chip's "Max level", or `/ll maxlevel 19`, takes the
place of those five levels - nothing that needs more than that level is listed, not even in grey. Set it
to your own level on a character that stays where it is (a twink: nothing overleveled), or to the level
you mean to stop at to plan ahead (what you cannot wear yet is grey). `/ll maxlevel off` takes it back.
Kept with the character.

The same goes for the level it takes to GET a piece. A quest's reward waits for the level its quest
asks (Wowhead's quest list), and anything from inside a dungeon waits for the level asked at its door
(a piece whose source Wowhead names without a place - an urn, a chest, a boss with no zone - is put in
the instance two loot addons find it in: `tools/inside.json`, made by `tools/gen_inside.py`).
The door: what the game's group finder says, where it says anything (Forever's said nothing, 2026-12-23);
else the list's own (`door` in `Data/Places.lua`) - Classic's door for a Classic dungeon (Sunken Temple
35, Shadowfang Keep 14: the community's lists, which do not all agree and are not checked on Forever),
and for one of Forever's new dungeons, where no door is known, the level its range starts at. Within
five levels such a piece is grey - "needs level 35 to enter", "needs level 45 for the quest" - and
further off it is not listed, nor is it in BiS. A raid's door is not told.

The game can know an item before it knows the words of its effects. A piece is therefore looked at
again a few times in its first seconds, and the list fills in.

A slot the number cannot weigh - a shaman's totem, a libram, an idol: their effects are not stats - lists
**every option**, the highest item level first, each with a "?" for its worth; hover one for what it does.
Elsewhere such pieces (worth nothing by the number, but with an effect it leaves out) follow the
downgrades, thirty at most.

## How a piece is weighed

1. Its stats are turned into what they give *this* character, the way the character sheet does it:
   Strength and Agility into attack power and crit at your level, Intellect into mana and spell crit,
   Stamina into health, Spirit into mana every five seconds, ratings into per cents - with your talents
   ("attack power by 100% of your Intellect") and the piece's enchant counted.
2. Those are weighed for the role into one number.

**Melee damage, Ranged damage, Spell damage and Healing are weighed by a model**, in damage or healing
per second (DPS, HPS). It is worked out from formulas - no fight is played out:

- your swings or shots, from the character sheet's own damage and speed;
- your abilities, read from your spellbook's own words (so a spell new to Forever counts by what it
  says): a strike off your weapon, a spell with a cooldown, a spell to fill the time, a heal - each used
  as often as its cooldown, the time and your mana, rage or energy allow, the best for its time first;
- Windfury Weapon and Flurry, from their words;
- Maelstrom Weapon, from the talent's words: a stack from a melee hit that lands (swings of both hands,
  strikes, Windfury Weapon's extra attacks) at its rate a minute, and a Lightning Bolt each time the
  stacks are full - instant, free, and for what the stacks add;
- Stormstrike's charge, from its words: the next Lightning Bolt, Chain Lightning or Earth Shock does
  more - one spell for each Stormstrike that lands;
- a shaman's fire on one enemy: Magma Totem (what its words say every two seconds, for as long as it
  stands, set again as it runs out) and Fire Nova (every cooldown) - each with a third of the spell power,
  as an area spell takes. A totem whose words give no pace (Searing Totem) stays out;
- a shaman's own Windfury Totem, from its words: one more attack on a fifth of the main hand's swings
  and strikes (`/ll ability windfury totem off` leaves it out);
- a piece's **chance on hit** (melee): a weapon's "Chance on hit:" line, a trinket's "Chance to strike
  your melee target ...". What it does is the line's own words - an amount of damage, extra attacks, or a
  stat for a while (counted for the share of a fight it is up: an estimate). How often is WoWSims Forever's
  rate for the item (`Data/Procs.lua`), since no tooltip says it: so many times a minute, or a per cent of
  the hits. It goes off on the hits that land - swings, strikes, Windfury's extra attacks - a weapon's on
  the hits of its own hand. A piece is weighed by it, and `/ll model` names each with its rate and how sure
  the rate is. Not read: what answers a hit you take, what a spell cast sets off, a ranged weapon's, an
  effect on the enemy (less armor, a stun), and "3 times as much damage to" one kind of enemy;
- against a target (below): how often you miss it by its level (the game's own table), what its
  armor stops, what it resists - and, Classic's rules not measured on Forever, how often it dodges and
  a swing glances (a boss: 40% of swings, for 65%), and what a swing's or a shot's crit loses to its
  level (1 / 2 / 3% at 1 / 2 / 3 levels above you, and 1.8% more against a boss); spell power is added
  by cast time over 3.5;
- mana: half of the number is what your mana lets you do over a three-minute fight (a full bar plus
  what comes back while casting), half is what you do flat out with mana no object. So regen counts,
  and so does raw power: a point of mana per 5 comes to about two of healing. Where the mana does not pay
  for everything it goes where it does the most per point (a Stormstrike, its Windfury counted, before a
  shock; a cheap heal before a dear one).
- mana potions: the one that restores the most of those your level can drink is counted as mana to spend
  - what its own "Use:" line restores, once 30 seconds in and then once a cooldown: twice in the three
  minutes. `/ll model` names it; `/ll ability mana potion off` leaves it out. A rune (Dark, Demonic) is
  counted the same way, on its own cooldown (`/ll ability mana rune off`); the health it costs is not.
  Healthstones are not counted.

A point of a stat is worth what the model says it adds to that number at what you wear; a chance to
hit counts up to the boss's cap and not past it. The target's row says the set's number; hover Equip for
the number before and after. `/ll model` lists what the number is made of, what a point is worth, and every
ability left out with its reason (a totem's damage, what hits everything around, what answers a hit
you take); `/ll ability <name> off` leaves one out. **Not counted:** trinkets you press, other totems,
more than one target.

**The number is not a raid log's.** It counts the buffs you have or tick, the debuffs you tick and the
target you pick. A raid log has every buff, the boss's armor sundered and a full kit of consumables:
for an enhancement shaman in the same gear that is more than twice the damage (WoWSims Forever's own
sim: about 1,140 with everything, about 480 with nothing).

### The target

The number is against a target: **vs** in the window, or `/ll target`. It starts on a boss, and each
role keeps its own - PvP chosen for melee does not count your health in a healing set. For Healing the
menu only asks whether your own health counts: **Healing alone (PvE)**, where it starts, weighs healing,
Intellect, crit and mana per 5 and nothing else; the two PvP entries add Stamina and armor.
- **Its level**: a boss (3 levels above you), 2 or 1 levels up, or your level. A swing misses 9 / 5.4 /
  5.2 / 5% of the time, a spell 17 / 6 / 5 / 4% (the game's own table).
- **Its armor**: the box shows the usual for that level (a level 63 boss: 3731, nothing sundered); type
  your own. It stops armor / (armor + 400 + 85 x your level) of physical damage - or what the game's own
  rule says, where the game has one.
- **Its resistance**: type one for every school in the box, or one school's with `/ll target resist
  fire 150`. A spell of that school loses R / (R + 8 x your level + 19) on average, R being the
  resistance left after your **spell penetration** - Forever's own rule, as the WoWSims Forever engine
  fitted it to combat logs. A target's level resists nothing. Penetration PAST the target's resistance
  adds damage by the same rule (ten points against a target with none: about 2% more on a spell that
  is not holy; under 1% adds nothing), so it is worth something against every target; `/ll target`
  says how much.
- **A player (PvP)**: your level, no glancing blows, an armor you should type for who you fight (the
  box starts between cloth and plate). Here your own survival is in the number: your damage (or
  healing) per second is weighed together with your effective health - your health over what your
  armor lets through of the half of incoming damage taken as physical. Health counts **half as much
  as what you do**: 1% more effective health is worth 0.5% more damage, so a healing or damage piece
  with Stamina on it beats a piece of Stamina alone. **A player, survival first** is the full measure,
  **what you do before you die**: 1% more effective health is worth 1% more damage there. Equip's
  tooltip says damage, effective health and what the two come to.
  Dodge, parry, block and your resistances are not in it. Half is a guess: mark the fight (below) and
  it is all of it, or none.
- **Your target**: the last entry of the menu (`/ll target mine`) reads the enemy you have targeted,
  out of combat: its level, and its armor and resistances where the game tells them for an enemy (where
  it does not, the usual for its level and no resistance - and it says which).
- **How long the fight lasts**: the **fight** box, in minutes, or `/ll fight 5` (`/ll fight 90s`,
  `/ll fight off`). Three minutes where nothing is typed. It decides how far the mana bar goes (all of
  it is spent over the fight), how many potions there is room for, and how often an ability on a long
  cooldown comes round - it is used at once and then each time it is back, so a two-minute cooldown is
  used once in a fight of one minute. A one-minute kill and a five-minute kill are different sets for
  anyone who runs out of mana.
- **A boss**: the menu lists the bosses of the raids that are open, each raid a branch of its own
  (`/ll target wild king` picks one by a part of its name). A boss is a target three levels up whose
  armor, resistance and fight length are the ones you typed for IT: they are kept for that boss, for
  every role of the character, and come back when you pick it again. Nothing is known about a boss
  until you type it - the addon ships no armor or resistance of any of them.
- **The top of the window** is laid out like the RuneLite plugin's panel: the target is one row with the
  set's number on it (click it for another target); under it a chip for each thing you have set - the
  fight's length, the target's armor and resistance, the hit (a healer: the mana per 5), a resistance or
  defense to reach, the kind of monster, the place - and nothing else. **+** adds one; type in a chip's
  own box; its x (or a right click) takes it back. A red chip: the set does not reach it. Under the gear
  a **tab for each role** of your class with the number of its best set - the role shown at once, the
  others a moment later (worked out one at a time, never in a fight).
- **One target for every tab**: the target on the row - and the armor, resistance, fight length and
  minimums typed for it - is the same on every tab, so each tab's number is against it. (To a healer an
  enemy of some level is "healing alone"; players are players.)
- **What a fight asks of the set**: a resistance to a school, and for a tank's set a defense skill, as a
  number the set must reach (`/ll need fire 150`, `/ll need defense 440`, `/ll need fire off`, or the **+**
  chip). The set reaches it with the pieces that cost the role's number least, and says in red when
  nothing you have does. What your sheet says you have now (buffs and all) counts. Kept with the boss
  when the target is one - for every role - else with the role. Nothing is shipped for any boss: you type
  it. Resistance is still worth nothing where none is asked, and the upgrade lists do not rank by it.
- **A tank's set** (Tank, Bear) is measured in **effective health**: how much has to be thrown at you
  before you die. Where the sheet tells your dodge, a point of health, armor, dodge, parry, block, block
  value or defense is worth what it adds to that number where you stand, by Classic's attack table - one
  roll a swing shared by miss, dodge, parry, block, crit, crushing blow and plain hit:
  - the attacker's skill is 5 a level; a point your defense is over it is 0.04% more misses and 0.04%
    fewer crits (5% each at par), and the sheet's dodge, parry and block are 0.2% less a level it is
    above you;
  - a boss three levels up crushes 15% of the time for half as much again; a crit lands twice;
  - a block stops your block value of a hit (the shield's, the lines that raise it, a twentieth of a
    point for Strength) - and only with a shield in the set;
  - armor stops armor / (armor + 400 + 85 x the attacker's level).
  **None of it is measured on Forever**, and what a boss hits for before armor is a guess (40 a level:
  2520 for a level 63 boss) - it only decides what a block is worth. Attack power, hit and the weapon
  (threat) keep the share they had beside health. `/ll model` says the table and what a point is worth.
  Where the sheet does not tell its dodge, the set is weighed by the starting weights as before.
- **Physical or magic**: a fight can be marked by what it hits with - the **+** chip's "The fight hits
  with", or `/ll hits physical | magic | off`. Kept with the boss when the target is one, else with the
  role's target. It counts where survival is in the number: a tank's set (not marked: all physical) and
  any set against a player (not marked: half of each). On a magic fight armor, dodge, parry, block and
  defense stop nothing: health alone counts, and a resistance is yours to ask for (`/ll need`). What is
  in between - a boss that hits and casts - is not there: it is one or the other.
- **Kill times**: when you kill a boss on that list, how long the fight took is kept for that boss
  (the client says when a boss fight begins and ends; a wipe is not kept, nor a fight you joined after
  it began). The last five kills are kept, and the middle one of them is that boss's fight length -
  until you type your own, which wins (`/ll fight off` goes back to your kills). `/ll fight` lists
  the kills of the boss in use, `/ll fight forget` forgets them. Kept per character.
- **A whole raid**: "The whole raid", the first line of the raid's own branch in the target's menu
  (Raids > Barrow Deeps), or `/ll target barrow deeps`. The gear is yours - what you wear, carry and bank - against that raid.
  Every boss is then worked out as its own target - with the fight length, armor, resistance, mark and
  minimums kept for IT - and the number on the target's row is the raid's: each boss's own, weighed by
  the length of its fight. **One set** is worn for all of them; a piece a single boss wants in its place
  is a **swap** you carry, and the **Swaps** chip (`/ll swaps <number>`; no limit, shown as an infinity sign, until you type one) says
  how many pieces you carry for that. What a boss must reach comes before what the others gain: with too
  little room the set itself takes the resistance, and the others pay for it. A slot's line names its
  swaps ("swap for Chillhowl: ..."), **a tab for each boss hangs off the window's left edge** with the
  pictures of its swap pieces beside it (click one: its swaps are lit on their slots, the target's row
  shows that boss's own number, a line says what its fight asks, and Equip reads **Swap in** and puts
  that boss's set on; `All` is the one set again), the pieces to carry are a strip of pictures under the
  window. A boss has **its own place**: the biomes you stood in when its fight began are kept for it
  (with AKForeverBiomes), and a drop-down under its tab sets it by hand - so a snowy wing counts a Snowy
  bonus and an underground one does not count the forest's.
  `/ll raid` has every
  boss with its number and swaps; in red, a boss that goes without something it asks. A boss's own
  numbers are typed with that boss picked. Fights of nearly one length (within about an eighth) are
  worked out as one fight of their middle length. The set to wear is the best of each fight's own best
  set and the set that reaches all that is asked at once - not every set there could be.

- **The place of a raid**: with a raid, or a boss of one, as the target, "Here" is where the raid is -
  not the ground you stand on: a bonus "in Forest areas" does not count in Barrow Deeps, a cavern. The
  place's chip then reads "The target's: Barrow Deeps (Cavern)". AKForeverBiomes tells a raid's place
  (its `Area`, in the version after 0.1.1); with an older one no place's bonus counts for a raid. A biome
  you pick yourself stands, whatever the target.

- **Onyxia and the dungeons**: the target's menu has two branches, **Raids** and **Dungeons**; each place
  opens "The whole raid" / "The whole dungeon" and then its bosses (a dungeon says its levels, and is grey
  where it is not for yours). `/ll target <a part of a boss's or a place's name>` picks one too. A boss
  of theirs is counted at ITS level against yours (0 to 3 above you: what the model knows), its fight is
  a minute where you typed none and no kill was timed (my figure), its place is the dungeon's, and **its
  kind is what the set is against** unless you chose one - against an Undead boss a bonus "against
  Undead" counts, and the chip reads "vs Undead (the target's)". A dungeon whole is the same sum as a raid
  whole: one set, and swaps for the bosses of another kind. Where a kind comes from: the game's own
  creature cache where it proved it on the author's machine (47 bosses), else Classic's well-known kind,
  NOT checked on Forever (119); 49 new bosses have none and count as "Anything". A kind the game says as
  a boss fight begins is kept and goes before the list's. `/ll target <name>` says which it is.
  Which bosses a dungeon has, their levels and their fight ids are facts from the Dungeon Journal by
  Exehn (`tools/gen_places.py`). Left out: rares, and bosses with no fight id of their own.

- **Drops here**: with a raid, a dungeon or a boss of one as the target, a green **Drops here** button
  stands before the chips. It opens one list of what THAT PLACE has that beats your set - every slot
  together, the biggest gain first, each with its slot and its boss; in grey what you cannot get yet.
  `/ll drops` prints it. Your set stays your own gear: this is what the place can add to it. For a wing
  (Dire Maul: North), the drops of the other wings' bosses are left out; what no boss is named for
  (trash, quests) is listed for every wing.

- **Natural buffs**: the **Natural buffs** chip (also under **+**) - buffs from players on you
  (Fortitude, the blessings, Battle Shout, totems ...) and debuffs on the enemy (Sunder Armor, Faerie
  Fire, curses, Judgement of Wisdom - mana back from half of your hits that land - and Hunter's Mark).
  Ticked as you have them; a tick against that is a what-if. They count against a raid
  too. A buff comes at the rank your level can receive, with the caster's talent (Classic's per cents,
  unchecked on Forever); the amount is the game's own text where it gives it. `/ll buffs all` ticks a
  full group's buffs.
- **What the number is**: made to show relative improvements between gear. Yours may be lower or
  higher on any given fight; on average it comes out to this with an optimal rotation (the target
  row's tooltip and `/ll model` say so).
- **Against the best logged kill**: with a raid boss as the target, the row sets your number against
  the best kill of that boss by your tab's spec in Forever's public logs - "870 DPS · 74% of best
  logged 1171". The tooltip and `/ll model` add the 10th, 50th and 100th best and how long the usual
  kill took; `/ll model` also says what those kills cast a minute. A logged kill is a raid's - every
  buff, consumables, the raid's debuffs on the boss - so tick what you raid with to compare. A
  hunter's tabs go by the spec you are in. Healing and tanking have no logs here.
- **Enemies in reach**: the number is against one enemy unless more are in reach. `+` > Enemies in
  reach lists the choices - as the logs show, 1, 2, 3, 4 - and `/ll enemies <1-4 | logs>` does the
  same. With more than one, a spell or strike whose own words reach several (Chain Lightning, Cleave,
  Whirlwind, Multi-Shot, a fire totem's pulse) lands on as many as its words allow, each jump as much
  weaker as they say; what hits everything around (Arcane Explosion, Hellfire, Blizzard) is cast
  then, with a third of the spell power. "As the logs show" is one enemy except on a boss whose top
  logged kills have more (2026-12-31: Bandalar, Umbrinoth, Nythus, The Wild King), where it is their
  count; a whole raid gives such a boss a sum of its own. What words count ("up to 4 enemies",
  "3 total targets") is cast on one enemy too. Not counted: a damage over time put on each enemy in
  turn, Sweeping Strikes, Blade Flurry. `/ll model` says what reaches them.
- **Luck**: the number is the average fight - every crit and proc at its own rate. A real fight has
  only so many rolls. The row's tooltip and `/ll model` say the range one fight in ten falls outside
  of either way (from the swings, casts and chances on hit a fight of the target's length has), and
  the biggest gambles with their share in an unlucky and a lucky fight. Counted as luck: crits and
  what goes off by chance (Windfury, Maelstrom Weapon, a piece's chance on hit); a miss, a dodge and a
  glancing blow stay at their average, and a pet's crits are not in it. Against a logged raid boss
  the row sets your LUCKIEST fight against the best logged kill ("luckiest 982 = 84% of best logged
  1171"): a best kill is a lucky kill. How lucky "luckiest" is comes from the logs - how far above
  the usual the crit share of the luckiest kill read of your spec stood. Gear is picked by the
  average, never by luck.
- **World buffs**: the **World buffs** chip (always there for a role with a number; also under **+**)
  has a tick for each - Rallying Cry of the Dragonslayer, Warchief's Blessing, Songflower Serenade, Dire
  Maul's three, Sayge's fortunes (one at a time). The ticks are what you HAVE: a buff that is on you is
  ticked without your doing, and is in your character sheet - so in the number - already. A tick against
  that is a what-if: on for a buff you do not have adds it ("Buffs: Ony, +Rend"), off for one you have
  takes it out ("no Ony"); the chip is lit while any what-if stands, and `/ll buffs off` goes back to
  what you have. Each buff says what it is worth to the set shown ("+3.6 DPS"), in the menu and in
  `/ll buffs`.
  **Not against a raid or a raid's boss**: the game's own text says "No effect while in a raid instance";
  there a buff that is on you is taken OUT of the number (unless you stand in a raid, where the game has
  done that itself).
  What a buff gives is its own text, asked of the game; until the game has answered, Classic's amounts
  stand in and `/ll buffs` says so ("Classic's numbers, not read yet") - Forever worded these buffs
  anew, so Classic's amounts may be off. Not counted: a per cent of armor, resistances.

### Mine / BiS

Three buttons at the top right. **With me** is the best set of what you wear and carry; **+ Bank**
(where the window opens) the best of that and your bank ("What it searches"). `/ll mine` is whichever of
the two was last in use.
**BiS** is the best set of what you have AND everything in the list you could go and get now - for the
role, the target, the place and the kind of monster in use, at your level. A piece that is not yours
says where it comes from ("get: Dungeon: Withermaw, Blackmaw Hold"); one that is, "yours". The target's
row reads "BiS 312 DPS (yours 252)". Equip is off in this view. `/ll bis`, `/ll mine`.

BiS goes as far as the enchants: every piece of the set is counted with the best enchant for it. The
slot's row names it ("enchant: +25 Agility"), its square shows its picture with a light blue edge, and
what the enchants add is in the BiS number (a piece to get is first counted with your own enchant of
that slot; the best one adds what it has over that). Where nothing beats the enchant a piece is counted
with, the row names that one. `/ll bis`, typed while BiS is up, prints the set slot by slot: the piece,
where it is to be had, its enchant.

The first time in a session the BiS button asks before it starts: the game's list has to be read, which
can take up to a minute and slows the game down while it goes on - a thing to start somewhere safe, out
of combat. (Once the list is read, BiS is there in a moment and nothing is asked.) `/ll bis` says the
same words and starts.

The list is read in the background: a pass of it a frame (150 pieces at most, 10 ms at most), where the
last pass stopped. Meanwhile the slots show your own set and the target's row says how far it is ("BiS:
read 640 of 1,480 pieces"). The search over the whole list is made once, when the list is whole - not
at every answer of the game. A piece the game does not tell within four seconds is left for later: the
set is shown without it, and it comes in when it is told.

A fight stops all of it at once - nothing is read, nothing searched, and BiS is not started in one
("BiS: paused in combat") - and so does closing the window. It goes on where it stopped when the fight
is over or the window is open again. Another role's tab is always your own set's number, never a search
of the whole list.

Left out of BiS: what a level, a standing, a PvP rank or a profession still stands before; other
classes' and the other side's gear; raids that are not open. Of each kind of piece the 120 of the
highest item level are looked at.

A piece of random enchantments ("of the Monkey") is in BiS in its suffixes - but a green rolls two dozen
of them, so only three are read from the game: the three whose stats are worth most to the role, by the
game's own table of what each suffix raises (`shapes` in the gear list) and the model's weights at what
you wear. What the piece then gives is the game's own answer. A suffix you hold is yours, not one to get.
The suffixes are read 120 a moment, like a slot's list.

### The rotation

The model has no script of casts: every second it uses the first ability of a list as often as its
cooldown and your mana allow, then the next, until the second is spent. **Rotation** (beside Report, or
`/ll rotation`) shows that list - casts a minute, share of the number, mana a minute - and lets you change
it: a tick leaves an ability out, `^` / `v` move it (from the first move on the order is yours), the box
says "at most so many a minute". The gear is weighed with what you set. It is kept per tab;
**Model's own** takes it back. By word: `/ll rotation first <name>`, `up` / `down <name>`,
`most <name> <a minute | off>`, `reset`.

**The five-second rule.** For five seconds after a spell that costs mana only the share of your
regeneration that "continues while casting" runs. Flat out you never leave the rule; short of mana you
cast less often, and the model counts the time between casts beyond those five seconds (casts evenly
spread - the least there can be) with all of your regeneration.

**Lower ranks of a heal.** The spellbook gives a spell's highest rank. For the healing spells the ranks
under it are asked of the game by their ids (`Data\Ranks.lua`, made by `tools/gen_ranks.py`) and go by
"Healing Wave (Rank 5)". A lower rank takes less of your healing - Forever's own rule, as the WoWSims
Forever engine fitted it to combat logs of a priest's and a druid's heals: a rank keeps (31 + the level
its next rank is trained at - your level) / 20 of it, a tenth at least. At 60, Healing Wave (Rank 7)
keeps 95%, (Rank 6) 55%, (Rank 5) 15%, and a rank whose next is trained at 31 or under a tenth. A
**shaman's** heals follow it too (a field report: Healing Wave (Rank 5) with healing gear on landed for
its base alone); a **paladin's** are taken to, unmeasured.
Flat out a healer casts the best heal for its time. Short of mana it casts the mix of two heals that
spends all of a second's time and all of its mana - found with a price on mana - unless you gave the
rotation an order of your own. The number assumes there is always someone to heal: it is the most you
could heal, not what a fight asks for.

### What a piece does to spells it names

A totem, an idol, a libram - or any piece with such a line: "Increases healing done by Lesser Healing
Wave by up to 80", "Reduces the mana cost of Chain Heal by 20", a shorter cast, a shorter cooldown, more
crit on a spell. The model applies it to the spell of that name in your spellbook and the piece is worth
what the number gains; a spell the model does not cast moves nothing. Read off the English tooltip - a
wording it does not know shows as "an effect not counted".

### A tank's set: Mitigation or Damage

On a tank's tab (a bear's too) two buttons stand side by side in the chips' row. **Mitigation** is the set
that takes the most to kill - effective health, as the attack table has it. **Damage** is the set that does
the most damage while its effective health stays at least 85% of the mitigation set's; the row says both
("412 DPS · 21,300 effective health (87% of the mitigation set's 24,500)"). `/ll tank floor <per cent>`
sets the share it keeps (50 to 100); `/ll tank damage | mitigation` is the buttons by command. How it is
found: the damage's weights are blended with the health's at seven strengths, each set found is measured
whole (its damage by the model, its effective health by the attack table), and of those above the floor the
one that does the most is the set - the mitigation set is always one of them. Damage, not threat: what a
Sunder or a Revenge adds in threat alone is not counted. The shield you tank with stays in hand.

### Stats under the gear

Between the gear and the tabs: the set's stats for the tab (attack power, crit, hit, mana ... - a
healer's: healing, crit, mana, mana per 5) with the change from what you wear in brackets, and under them
each set the gear holds pieces of, its count and the bonuses that are on. Hover the sets for all of it.
A melee tab whose number spells move (an enhancement shaman's shocks and bolts) says its spell damage
too, after attack power - of the schools it casts - and its spell crit and spell hit beside the melee
ones. The stats are spread over the two lines by their length, so neither is cut.
A class that spends energy or rage is not told of mana. A **tank's tab** shows what its set is measured by:
health, armor and the share of a hit it stops ("Reduction"), and of a hundred swings of the fight's enemy how
many are dodged, parried and blocked - and how many land as a crit ("Crit taken") or as a crushing blow
("Crush taken"), said even at none; fewer of those is the change in green.

### Set bonuses

A piece of a set says on its tooltip which set, and each bonus with the pieces it takes. A bonus whose
words the addon reads (the same words it reads on a piece) counts for the set that holds enough pieces:
it is in the set's worth and in the DPS / HPS number, pieces that are worth less alone stay on - or come
on - where the bonus is worth more than they cost, and a slot's list counts the bonus that would go with
the piece it replaces. `/ll sets` lists every set of your gear, each bonus, and whether it is counted.
A bonus that is on does not say how many pieces it takes: that is remembered from the time its numbered
line was seen, and until then taken to be two, four ... (a "?" in `/ll sets`). Not counted: a bonus whose
words are not read (a proc, a change to a spell), and a same-set piece in a slot's list gets no credit
for keeping the bonus.

### Consumables

Under the slots, **With**: the food, flask, elixirs, scrolls and weapon oil or stone that add the most
on top of the set, the best first, and the set's number with them all on (`/ll consumes` lists them).

- They are picked from **the game's consumables**, not only yours: the list is made from Wowhead's
  Forever pages. One you do not carry is shown faded, and its tooltip says where it comes from.
- What each gives is the item's own "Use:" line, asked from the game once and kept until the game's
  build changes - so the first time, the strip fills in over a moment.
- **A rogue's poisons**: one for each weapon, Instant or Deadly - the highest rank your level can use,
  whichever pairing adds most to the number. Counted as that weapon's chance on a hit: never a crit; a
  poison that stacks is worth its stacks for as long as your hits keep it up (an estimate), and the same
  one on both weapons is one poison on the enemy. A poison sits where a stone would: a rogue is offered
  no stones. Not counted: Wound Poison's own effect, what a talent adds to a poison.
- One food, one flask, one oil or stone, one of Blasted Lands' five (Gizzard Gum, R.O.I.D.S.). Of
  elixirs no two that raise the same stat; the same among scrolls, and among the rest (a rum, a Juju).
  An elixir, a scroll and a drink of the same stat go together. An oil or stone takes Windfury
  Weapon's place, so it is picked only where it adds more.
- Only what is in the game: nothing from a raid that is not open, and nothing whose recipe needs one
  (the Zandalar Tribe's: Brilliant Mana Oil, Brilliant Wizard Oil, Mageblood Elixir, Major Troll's
  Blood Elixir, Greater Dreamless Sleep Potion). They come back the day the raid leaves the closed list.
- What is on you already is in your numbers: it is named and counted for nothing more; while you are
  Well Fed no food is proposed.
- **A healing potion** stands last in the strip: the one that restores the most health of those your
  level can drink (Minor to Major). It is something to carry - it adds nothing to the number and is not
  counted in it. Not the battlegrounds' own draughts, not the "Discolored" ones.
- Left out: what lasts under five minutes (a potion drunk in a fight - but a mana potion is in the model
  itself, see above), and a "Use:" line this addon
  cannot read (those are written to the report, so the wording can be taught).

### A hunter's ammunition and quiver

A hunter's set has two more slots, on a line of their own under the weapons: **Ammo** and **Quiver**.

- **Ammo** is the game's ammo slot. An arrow or a bullet adds its "Adds 17.5 damage per second" to every
  shot, beside the weapon's own damage - Auto Shot and every shot that hits with the weapon.
- **Quiver** is the quiver or ammo pouch that hangs in a bag's place. Its "Increases ranged attack speed
  by 15%" makes Auto Shot come faster, on top of your haste (1.20 x 1.15, not 1.35). The game does not
  put it in the sheet's ranged haste - it is only in the time between two shots - so it is read from
  there: until 2026-12-23 the quiver you wear was not in the number at all.
- They **follow the ranged weapon**: a bow or a crossbow shoots arrows out of a quiver, a gun bullets out
  of a pouch. The weapon is chosen together with the best ammunition and quiver of its kind; a weapon you
  carry nothing to shoot from is passed over.
- A click on either slot lists the game's ammunition or quivers of that kind, by what each adds, like
  any slot's list; BiS and "Drops here" count them too. Sources, max level and the level a dungeon's
  door asks apply as to any piece.
- **Equip** puts the ammunition on. The quiver it leaves to you: it is a bag, and what is in the bag it
  would replace has to go somewhere.
- Not counted: how much ammunition you carry or what it costs to shoot; a quiver's size.
- Unverified on Forever: that the client answers for the ammo slot (0) and a bag's place the way the
  game's own character sheet reads them; that Equip's pick-up-and-drop works for ammunition.

### Enchants

- **The enchant on a piece counts** - its line on the tooltip is read like any other.
- **In the list of a slot, a piece with no enchant is weighed as if it carried the one on the set's
  pick**, where that enchant would go on it (a one-hander's goes on any melee weapon, a two-hander's only
  on a two-hander, a chest's on a robe). So a bare piece is not marked down for the enchant alone. Its row
  says so ("Counted with your enchant on it: +15 Agility"). The set itself is what you have, as it is.
- **The best enchant for each slot**: the slot's enchant square has a green edge where a better one
  exists; a slot's tooltip names its best one and what it adds over yours; `/ll enchants` lists them
  all with what they add together
- **The enchant square on each slot**: a small square on the corner of a slot's picture - the picture of
  the enchant that is on (empty: none), a green edge where a better one exists. Hover: what is on, the
  best one and where it comes from. Click: that slot's enchants as a ladder. (No square where nothing in
  the list goes on the slot.)
- **A slot's enchants as a ladder**: click the slot's enchant square (or "Enchants" at the top of its panel) - every
  enchant, kit or scope that goes on the pick, by what it adds over the one that is on: the better ones
  in green, yours shaded, sidegrades in yellow (the piece with it is within a twentieth of the piece as
  it is), downgrades in red, the ones the number cannot weigh last with "?". "Hide downgrades" hides
  from yours down; "Pieces" goes back to the gear
  with the profession, the skill and where the recipe comes from. The list (`Data/Enchants.lua`, 216 rows)
  is an enchanter's enchants, armor kits, scopes and counterweights, from AKForeverRecipes' recipe data
  (`tools/enchants_dump.lua`, `tools/gen_enchants.py`). Nothing whose recipe lies in a raid that is not
  open.
- **A helm, legs and shoulders**: what no profession makes is in the list too (`tools/extra_enchants.json`,
  kept by hand from Wowhead's Forever list of permanent item enhancements and the items' own Use: lines):
  the twelve arcanums of the libram quests for a helm or legs (Voracity's +8 to one stat, Constitution's
  150 health, Rumination's 150 mana, Tenacity's 125 armor, Focus' +8 healing and spell damage, Rapidity's
  1% haste, Protection's 1% dodge, Resilience's fire resistance) and the Argent Dawn's six mantles for
  shoulders (resistance: not weighed, so they come last with "?"). The standing a mantle needs is Classic's
  (Revered; the chromatic one Exalted), not checked on Forever.
- **Weighed since 2026-12-19**: one spell school's damage ("Shadow Damage +20"), for the schools your
  spells are of.
- **Not weighed**, and so never proposed: resistances, skills, speed, threat, and
  the effects that go off by chance - save two, the usual picks for a melee weapon, counted by **Classic's
  rates, not measured on Forever**: Crusader (about once a minute: its 100 Strength for the 22% of a fight
  it is up) and Fiery Weapon (about six times a minute: 4 damage a second). A row that rests on one says
  "an estimate".
- Not in the list: Zul'Gurub's head, leg and shoulder enchants and Naxxramas' shoulder enchants (raids
  that are not open), and Arcanum of Binding (a quest's step with no stats of its own).

Cat and Mana regen - a tank's set where the sheet does not tell its dodge, and any role when the game did
not tell the numbers the model needs - are weighed in the role's own unit (health, attack power, mana per
5 sec) by weights that are
**starting values, not measured on Forever**: 1% of melee crit, hit or haste counts as 1% of your white
damage; a weapon's own damage per second counts as 14 attack power a point in the main hand. `/ll
weights` shows them; `/ll weight <output> <number>` sets your own (`reset` brings the starting one back).

**Materials.** An enchant's tooltip - on a slot's enchant square and on every row of its ladder - lists
what one takes (an enchanter's reagents; for an armor kit or a scope, what its maker needs for one, and
how many of the item itself you have) with what you have of each: green where it is enough, grey where
you have none. The bags are counted as they are; the bank as it was when you last opened it (never,
until you have opened it once with this version). `/ll enchants` names them in chat. The lists are
AKForeverRecipes' recipe data, by way of `tools/enchants_dump.lua`; a quest's arcanum and the Argent
Dawn's mantles name none.

## What it searches

What you wear, what is in your bags and - with **+ Bank**, where the window starts - what is in your bank,
as it was when you last opened it. A piece of the set that lies in the bank says "in your bank" first on
its line, in gold, and has "bank" across its picture. Equip puts on what is with you and leaves the bank's
pieces until the bank stands open.

**With me** (the button beside it; `/ll bank off`) leaves the bank out: the set is what you wear and carry,
all of which Equip can put on, and a slot whose piece the bank beats says so in gold - "in the bank: Helm
of the Deep (+6.1)". The button alone decides: an open bank changes nothing. Kept with the character. BiS
counts the bank either way.

Left out, and counted under the rows: a piece you cannot wear, and a piece that would bind to you when
put on.

Damage of one spell school ("Increases damage done by Shadow spells and effects by up to 13") counts
for that school alone: a point is worth what your spells of that school make of it, and nothing where
you cast none. Where the model cannot speak for a role it is not counted.

Talents: what a talent always gives to a stat is counted, and so is one that raises the spells it
names for each of your effects on the target (an affliction warlock's drains). A talent's plain raise
of a spell is taken to be in the spellbook's own numbers. Not counted: threat, and what a talent gives
by chance.

Life Tap (a warlock's spell damage role): the mana the fight's own mana does not pay for is tapped, and
a tap is a global cooldown in which nothing else is cast - so mana short is time short, not casts
lost. Mana and mana per 5 are worth the taps they save; Spirit is worth the mana it adds to a tap
("Spirit increases the amount converted", a point for a point - not measured in game). The health a
tap takes is not counted against you. `/ll ability life tap off` leaves it out.

Not counted yet: "Use:" effects, and a chance that goes off on a spell cast or on a hit you take.

## The list of gear

`Data/Gear.lua` is generated (`tools/gen_gear.py`) from the item lists of Wowhead's Forever pages: for
every piece of uncommon quality and up that a source is named for, its id, slot, level needed, item
level and source. Nothing else is taken from there - stats, binding and pictures are the game's own.
A piece of random enchantments ("of the Bear", "of Shadow Wrath") is in it once, with the tree it rolls
from; the tree's suffixes are from the game's own tables (`tools/db2`, wago.tools' CSV of the installed
build). In game a suffix is a bonus id on the item's link, and the game itself says what the piece then
gives. A slot's list shows such a piece as one row - the suffix worth most to you - and its tooltip
names the next three. A suffix you already hold is not offered again; the others are.

A hunter's ammunition and quivers are not on Wowhead's armor and weapon lists. `tools/ammo.json` names the 48
that are in the game: every one the ItemTree addon (v1.4.6) has as seen in Forever by its players, and
the crafted ones AKForeverRecipes has a recipe for. Left out as not seen in Forever: Small Ammo Pouch,
Medium Shot Pouch, and Ancient Sinew Wrapped Lamina (its quest needs Molten Core). What an arrow or a
quiver gives is the game's own words, as for any piece.

Not in it: a piece no source is named for, a
piece Wowhead marks unconfirmed (Season of Discovery leftovers in the game's files), and the old PvP rank
sets (the "Premier" ones took their place - concluded from three sources, not seen at the vendor), and the
old second dungeon set, which Forever replaced with its own. What a
Premier piece costs and the rank it needs are from Blizzard's PvP article and a PvP gear guide
(`tools/gen_gear.py` names both). The
lists are read in a browser, one page every five minutes (`tools/next.py` says which, `tools/receive.py`
saves them); they hold what Wowhead knows on the day they were read.

### After a game update

1. `python tools/audit.py` - reads the game's own item table (the client's hotfix cache; read only) and
   says what is new, gone or changed since the last build, what the game has that the list does not and
   why, and which Wowhead pages hold ids the saved pages have never seen. It keeps a snapshot of the build
   under `tools/snapshots`.
2. Read the pages it names again (`tools/next.py`, `tools/receive.py`), one every five minutes. The
   quest pages (`tools/pages/quests_<from>_<to>.json`, from
   `wowhead.com/forever/quests?filter=30:30;2:4;<from>:<to>`, listview `quests`) say the level, class
   and side a quest asks; `gen_gear.py` prints how many quest rewards it found no quest row for.
3. A new piece Wowhead names no source for: look it up in game or in another addon's loot tables, and
   add it to `tools/extra_sources.json` only where two sources agree.
4. The random enchantments: fetch `ItemBonusTreeNode`, `ItemBonus` and `ItemNameDescription` of the new
   build into `tools/db2` (`https://wago.tools/db2/<Table>/csv?build=<build>`; about 100 KB in all).
5. `python tools/gen_gear.py`, then `lua tests/run.lua`.
6. How often a chance on hit goes off: `python tools/gen_procs.py <db.json> <tooltips.json>` with the two
   files of WoWSims Forever's `assets/database` (about 3.6 MB and 3.2 MB) writes `Data/Procs.lua`.
7. Enchants no profession makes: load `wowhead.com/forever/items/consumables/item-enhancements-permanent`
   (its Changes column says Updated / New), hover what changed for its Use: line, edit
   `tools/extra_enchants.json`, then `python tools/gen_enchants.py`.
8. The dungeons' bosses: `lua tools/dj_dump.lua "<...>/AddOns/ForeverDungeonJournal/Data" > dj.tsv`, then
   `python -I tools/gen_places.py dj.tsv "<...>/_forever_/Cache/WDB/enUS/creaturecache.wdb"`. It prints how
   many bosses have a kind the game proves, Classic's (`tools/boss_types.json`), or none.
9. What crafted things are made of: in the AKForeverRecipes folder, `lua <...>/tools/crafts_dump.lua >
   <...>/tools/crafts.tsv`, then `python tools/gen_crafts.py` (it also names the crafted pieces that wait for
   a closed raid's material: `CLOSED_MATS` in it is kept by hand).

The game's table says a piece is in the game's files - not that it can be had. Season of Discovery
leftovers and the loot of raids that are not open are rows there too.

## Commands

| | |
|---|---|
| `/ll` | the window (`/loadout`, `/loadouts` too) |
| `/ll role <name>` | the role the set is for |
| `/ll talents` | the talents the set is worked out with: `mine`, `other` (your other spec), the name of a build saved in AKForeverTalents, or a talent loadout string - a what-if, nothing is bought |
| `/ll spend` | a budget in gold: the Best buys list marks the pieces and enchants that gain the most within it - `/ll spend 150`, `/ll spend off`; alone: the buys in chat |
| `/ll supplies` | what the consumables under the gear may cost an hour - `/ll supplies 20`, `/ll supplies off`; alone: what each costs |
| `/ll prices` | whose prices: `/ll prices auctionator` (first) or `/ll prices ahledger` |
| `/ll pin` | always wear a piece of yours in a slot, whatever it adds - `/ll pin waist spider belt` (a part of its name, or its item id), `/ll pin waist off`, `/ll pin off`; `/ll pin place trinket 2 voodoo`: only where the piece's place bonus counts; alone: the pins of this tab |
| `/ll pvp` | `/ll pvp trinket off`: against a player, do not hold a trinket slot for a trinket that breaks control (`on` holds it again) |
| `/ll as` | yourself as another class at a level - a built character, BiS only: `/ll as rogue 29`, `/ll as rogue 29 night elf`, `/ll as target` (the player you have targeted), `/ll as me` (yourself again), `/ll as check rogue 29` (only asks what the game tells of that class's spells) |
| `/ll place here \| none \| <biome>` | the place the set is for |
| `/ll hit <per cent> \| off` | the chance to hit the set must reach |
| `/ll mp5 <number> \| off` | the mana per 5 while casting a healing set must reach |
| `/ll against anything \| undead \| demon \| ...` | the kind of monster the set is for |
| `/ll upgrades <slot>` | what would be better in a slot, and what comes next below it |
| `/ll model` | what the DPS or HPS number is made of, and what it leaves out |
| `/ll consumes` | the food, flask, elixirs and weapon oil or stone that add the most to the number |
| `/ll enchants` | the enchant, armor kit or scope that adds the most in each slot of the set |
| `/ll target` | the target the number is against: `boss`, `+2`, `+1`, `same`, `pvp`, `survival`, `mine`; `armor <n>`; `resist <n>` or `resist <school> <n>` |
| `/ll ability <name> off` | leave an ability out of the model (`on`: back in) |
| `/ll weights` | what each output is worth for the role in use |
| `/ll weight <output> <number>` | your own weight |
| `/ll need <school or defense> <number>` | a resistance (fire, nature, frost, shadow, arcane, holy) or, for a tank, a defense the set must reach; `off` takes it back |
| `/ll hits physical \| magic \| off` | what the fight hits with: a tank's set, and any set against a player, count it |
| `/ll target <a raid's name>` | the whole raid as the target: one set, and the swaps to carry |
| `/ll raid` | a whole raid or dungeon: every boss's number in the one set, and its swaps |
| `/ll boss <name>` / `/ll boss all` | with a whole raid as the target: show that boss's swaps on the slots (Equip then reads Swap in), or the one set again |
| `/ll drops` | what the target's raid or dungeon has that beats your set |
| `/ll buffs [<name> [on\|off]] \| all \| off` | the world buffs and natural buffs (players' buffs, the enemy's debuffs; `all` = a full group's buffs); the world buffs counted in the number (not against a raid): as you have them; a name ticks or unticks one (a what-if), `off` goes back to what you have |
| `/ll bis`, `/ll mine` | the best set of everything you could get now / of what you have |
| `/ll bank` | `/ll bank off`: only what you wear and carry is in the set (a slot names what the bank has that is better); `/ll bank on`: your bank's pieces too, where it starts |
| `/ll maxlevel <level> \| off` | below the highest level: list nothing that needs more than this level |
| `/ll sets` | the sets your gear belongs to: which bonuses the number counts, and what each is worth |
| `/ll swaps <number> \| off` | how many pieces you carry to swap in for single bosses of a whole raid (off: no limit) |
| `/ll fight <minutes>` | how long the fight lasts (`90s` for seconds, `off` for your kills of the boss or the usual three minutes, `forget` to forget a boss's kill times) |
| `/ll report [<number you saw>] [<note>]` | the sim is off: text to copy and send (`/ll report whole`: nothing left out) |
| `/ll diag` | save a report of what was read and picked (then `/reload`) |

## Secret values

The Forever client keeps some numbers from addons, mostly in a fight. This addon never works anything out
from one: the character sheet's numbers are asked out of combat and remembered, and while they were never
told the window says so instead of guessing.

## When the number is wrong

The **Report** button (or `/ll report 198 boss fight, four minutes`) opens a window with text to copy:
click it, press Ctrl+C, and paste it in #feedback on the AK Addons Discord. An addon cannot send
anything itself. The text is a few lines anybody can read - class, level, race, build ("Enhancement
5/41/5"), role, target, the sim's number, the number you saw and your note - and one line of details that
starts with `LLF1!`: what the number is made of, the abilities as they were read, what the model started
from, the pieces (item, enchant and bonus ids), the weights. No character name and no realm is in it.

It is kept under 1,900 characters so that it fits one Discord message: the sections are added the most
telling first, and the ones that did not fit are named at the end (`cut=`). `/ll report whole` leaves
nothing out; Discord then offers to send it as a file.

`python tools/read_report.py report.txt` (or paste into it) prints a report as a readable breakdown;
`--json` gives the details to another script. `Feedback.lua`'s head describes the line.

## Where the rules come from

Your own numbers are read from the game. The rules of a fight are the game client's own where it tells
them (how often you miss, by level), and otherwise - marked above - either Classic's or the ones the
open-source [WoWSims Forever](https://github.com/wowsims/forever) engine measured from Forever's combat
logs and wrote up in its evidence notes: resistance and spell penetration, the lower ranks of a
priest's and a druid's heals, what a pet takes from its owner, and that Faerie Fire and Curse of
Recklessness do not add up on a target. How often a piece's chance on hit goes off is its item data's
rate (`Data/Procs.lua`). Thanks to its authors.

## A what-if talent tree

The number is worked out with your talents as the game has them. Under "+" > "Talents (what-if)" (or
`/ll talents`) it can be worked out with another tree instead: your other spec, a build saved in
AKForeverTalents, or one of the game's talent loadout strings pasted in. Nothing is bought or placed:
the client tells a talent's words for any rank, and the build's talents are read from those. A what-if
is a lit chip, kept for the character until you pick "Mine" again.

What a what-if changes is what the talents give, taken as the DIFFERENCE between the two trees to the
numbers your character sheet shows: a stat raised by a per cent, attack power, spell damage or healing
from a share of a stat, mana and health by a per cent, an always-on chance to hit or to crit, the regen
that runs on while casting, and whatever else the model reads from talent words (Flurry, Maelstrom
Weapon, Seal Fate, "increases the damage of"). What it cannot change: your spells' own tooltips - their
damage, cast time, cooldown and cost come from the game with your real talents in them - and a spell
the build would teach that you do not know, which is named and left out of the number. A tank's survival
is not moved either. So a what-if is approximate: good for "what would these talents be worth with this
gear", not a full respec.

## Yourself as another class

"+" > "View as (what-if)", or `/ll as <class> <level> [race]`, works the window out for a character
that is not you: any class, at any level from 1 to 60, as a race that class can be - or as the player
you have targeted (`/ll as target`: its class, race and level - and what it wears, see below; its name is
never read). A lit chip says who it is; the chip's box is the level, and its x - or `/ll as me` -
makes you yourself again.

It is a **built character**, not a real one:

- **Stats**: the class's row at the level plus the race's points. Level 60 is what WoWSims Forever
  measured on Forever; under 60 the rows are Classic's (as the cmangos project records them) and are
  not checked on Forever. Classic's level 60 equals Forever's for seven classes of nine.
- **The sheet**: attack power, crit, dodge, health and mana are worked out of those stats by the
  class's rules - Classic's formulas, the game's own crit tables (WoWSims), and what a point of Stamina
  or a rating gives on your own character.
- **Spells**: the highest rank of every spell that class has trained by that level, read from the game
  by its id, the way your own spellbook is read. A spell the game does not tell is left out.
- **Nothing else**: no talents, no pet or demon, no buffs, and nothing owned. So the view is **BiS
  only** - the best set that class could get at that level - and nothing can be put on.
- **Gear**: by what that class can hold and wear, not by what your tooltip paints red: its weapon
  kinds, mail and plate from level 40, two weapons from the level they open at (Classic's rules).

**Your target's own gear.** `/ll as target` asks the game to inspect the player (the game's own
inspecting: out of a fight, within inspect range) and reads the link of what each slot holds. The built
character then wears those pieces - their stats are added to its sheet the way any piece's are - so
Mine shows their own set with its number, and BiS the best they could get with what each piece gains
over theirs. The game tells neither their talents nor their buffs, so the number is lower than their
real one. If the inspect is refused or not answered within three seconds, it says why and shows the
class's best in slot alone. Choosing another level, class or race afterwards makes a plain built
character again.

The target, the place, the kill times and the Sources ticks stay yours; every other setting (the role,
the rotation, the buffs ticked) is the built class's own for the session. It is approximate: good for
comparing gear and planning a character, not for a parse.

## In the background

The game runs an addon on the same thread that draws the screen, so a sum that takes half a second is
half a second of frozen game. Loadout Lab Forever cuts its long sums into slices (`Job.lua`): a few
milliseconds of a frame, then the frame goes back to the game, and the sum goes on in the next one.
The set shown, each role tab's number, "Drops here", Best buys and BiS's reading all run so. While a
sum is under way the window says "working..." beside its name; one that takes longer than a fifth of a
second puts a veil over the gear - what is under it is the last answer, not the one asked for - that says
"Working it out", with how far a raid's sums are ("fight 3 of 6", then the swaps), and the number's place
says "working..." too. A tab or a view's button you click is lit at once, with "..." for its number until
its set is there. A
change starts the sum again, a closed window drops it, and no slice runs in a fight. A slash command
still gets its answer at once, worked out whole.

The bags' own event (it fires for every arrow shot) starts a new sum only when a thing in them moved,
came or went. `/ll diag` saves how many slices the sums took and how long the longest one was.

## What your gold buys

Loadout Lab Forever reads no auction house itself. It asks the price addon you have - Auctionator
first, AHledger with `/ll prices ahledger` - what one of an item costs, and knows what every crafted
item is made of (`Data/Crafts.lua`, out of AKForeverRecipes' recipe data). A made thing costs the
cheaper of its auction price and its materials. What you hold of a material - bags, and the bank as it
was last seen - is not bought again.

**Best buys.** Type a budget ("+" > "Max spend (best buys)", or `/ll spend 150`). The side panel lists
everything gold can get that improves the set shown: a bind-on-equip or crafted piece from a slot's own
list of upgrades, a better enchant from a slot's ladder (its reagents; a kit or a scope bought or made).
It marks the buys that together gain the most within the budget - one buy a slot: a new piece, or an
enchant on the piece that is there. Below the marked ones: what else fits (the most gained per gold
first), what is over the budget, and what has no price. The set, BiS and the slots' lists stay as they
are: nothing is ever picked by its price.

- A gain is each buy's own, on the set as it stands. Two together can come to a little more or less.
- The Sources ticks hold here too. A piece you cannot get yet (a standing, a skill, a piece that binds
  to a maker you are not) is not a buy.
- An enchant nobody makes of materials (a quest's arcanum, a standing's mantle) is not for gold.
- A green "of the ..." is priced as the piece: the price addon does not tell the suffixes apart.

**Consumables by the hour.** "+" > "Consumables: gold an hour", or `/ll supplies 20`. A consumable costs
its price times how often it is used up in an hour of fights: an hour's elixir once, a quarter of an
hour's food four times, an oil or a stone twice. Under a cap the row under the gear takes only what
fits together: while the picks cost more, the one that gains least per gold is left out and the rest
chosen again. One without a price is left out while a cap stands. Potions and runes are not under the
cap - the model drinks them by their cooldown - but `/ll supplies` says what each costs.

Not known: a vendor's price (a thing only a vendor sells has no price unless somebody lists it), a
crafter's tip, the auction house's cut, and whether as many as you need are listed at that price.

## Against a player: what breaks you out

A trinket that frees you from a stun or a fear, a belt that breaks a root, a potion that makes you immune
for half a minute: none of it is damage, healing or health, so the number cannot weigh it - and a set chosen
by the number alone would take every one of them off. Against a player ("A player (PvP)", "A player,
survival first") Loadout Lab Forever does three things instead, none of them a guess at what such an effect
is worth:

- **A trinket slot is held for a trinket that breaks control** - one whose "Use:" line removes "all effects
  which cause loss of control" (the PvP trinket). Its slot says "held for PvP: breaks control (5 min)"; the
  other trinket slot takes the best of the rest. Of several, the one you wear, then one in your bags, then
  the bank's; BiS holds one you could get. `/ll pvp trinket off` (or the tick under "+" > "Always wear
  (pins)") lets it go.
- **Pieces with a press-to-use effect are named "PvP utility"** with what they do - "breaks a root (30
  min)", "run speed", "stuns an enemy", "reflects spells", "absorbs damage", "removes a bleed" - on their
  slot, in the pin menu, and in a slot's list, where they are listed even when they add less than your
  pick. They are read from the piece's own tooltip, by its words. They are never picked on their own.
- **A "Carry (PvP)" bar hangs under the window:** the potions that break you out or get you away (Free
  Action, Living Action, Restorative, Limited Invulnerability, Swiftness, Purification) for your level, the
  ones you carry first with their count, the rest stepped back; and a healthstone, a sapper charge, a grenade
  or a bandage when you carry one. Hover one for the game's own words. They are not in the number and not
  under the gold-an-hour cap.

**A pin** is how you decide for yourself, against players or anything else: "+" > "Always wear (pins)" lists,
for every slot you have a choice in, your pieces for it; the one you tick is in the set whatever it adds,
the rest is built around it, and its slot says "pinned". `/ll pin waist spider belt`, `/ll pin waist off`,
`/ll pin off`; a right click on a row of a slot's list pins that piece (one that is not yours is held only
in BiS - Mine says the pinned piece is not among your gear). A pinned two-hander means no off hand; a pinned
off hand means a pair. Pins are kept per character and per tab, and apart for players and for everything
else: a belt pinned against players is not in your raid set.

**A pin for a place**: a piece with a bonus of a place can be pinned "only where its place bonus counts"
(the second line under its name in the pins menu, Shift-right-click on a list row, or
`/ll pin place <slot> <piece>`). Where the bonus counts it is in the set whatever it adds; anywhere else
the slot is free. In a whole raid it becomes a swap for the bosses whose fight is in such a place.

## What the number leaves out

[docs/SIM_GAPS.md](docs/SIM_GAPS.md) keeps track of where the number differs from the top kills of
Forever's public logs and from other sims: spec by spec, what the logged kills are made of, every known
gap with its size and whether it is open, built or not yet checked, and measured rows - a real set's
number against the best logged kill, casts a minute spell by spell. The page is built by
`python tools/gen_gaps.py` from `tools/gaps.json` (kept by hand, in the round that changes the model) and
`tools/measured.json`; `python tools/gen_gaps.py measure <the saved variables file>` adds a row from a
saved report (`/ll diag` on a damage tab with a raid boss as the target, then `/reload`). A row names a
spec and a level, never a character. Each spec also has the KIT of its top kills - consumables, what is on the
weapon, raid buffs, debuffs on the boss, enchants, with the share of the kills that had each - and a thing
the addon's own lists do not hold is in bold (`tools/logged_kit.json`, made by
`python tools/gen_gaps.py kit <the folder the logs were read into>`; `tools/kit_map.json` says which logged
buff is which consumable).

## Tests

`lua tests/run.lua` (Lua 5.4; the addon's files are loaded without the 5.2+ library calls the game's Lua
5.1 lacks). `python tests/test_gen_gaps.py` checks the gaps page's script and that the
page is in step.

## License

MIT
