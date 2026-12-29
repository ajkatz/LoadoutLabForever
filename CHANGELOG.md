# Changelog

## 0.2.0

- **Spell damage, spell crit and spell hit under the gear on a melee tab** wherever a point of them moves
  the number (an enhancement shaman's): spell damage after attack power, of the schools the tab casts;
  spell crit and spell hit beside the melee ones. The two lines of stats are now split by their length.
- **Less to work out.** What you wear and carry is read once and kept until something moves (it was read
  again for every boss of a raid and every role tab). Consumables are picked once, for the set shown -
  not for each boss's sum, and not for a role tab's number.
- **Your bank's pieces are in the set, bank open or closed** - as the bank was when you last opened it. A
  piece of the set that lies there has "bank" across its picture and "in your bank" first on its line, in
  gold. Equip puts on what is with you and leaves the bank's pieces until the bank stands open (it used to
  leave a closed bank out of the set and only name a better piece there).
- **No more freezing while it works.** The set, each role tab's number, "Drops here" and Best buys are
  now worked out in the background: a few milliseconds a frame, with "working..." beside the window's
  name until the answer is painted. The window keeps showing what it showed meanwhile. A change under way
  starts the sum again; a closed window drops it; nothing is worked out in a fight.
- **The bags no longer set off a new sum by themselves.** An arrow shot, a potion drunk or a stack that
  grew used to have the whole set - and every role tab - worked out again while the window was open.
  Now only a thing that moves, comes or goes does.
- **What your gold buys.** "+" > "Max spend (best buys)", or `/ll spend 150`: a budget in gold. The
  Best buys list (a click on the Spend chip) holds everything gold can get that improves the set shown -
  bind-on-equip and crafted pieces, and better enchants by their materials - with its price, and marks
  the buys that together gain the most within the budget, one a slot. Prices are Auctionator's
  (`/ll prices ahledger` for AHledger's); a made thing costs the cheaper of its auction price and its
  materials, and what you hold of a material is not bought again. Nothing in the set or in BiS changes.
- **Consumables with a cap by the hour.** "+" > "Consumables: gold an hour", or `/ll supplies 20`: the
  row under the gear takes only what fits together, the most gained per gold first. A consumable's
  tooltip says what it costs an hour; `/ll supplies` lists them all. Potions and runes are not under the
  cap.
- **A quest's reward that takes a raid drop counts as the raid's.** The rings for Onyxia's head and
  Quel'Serrar say so on their source, and are left out with Raids unticked as well as with Quests.
- **A crafted piece is left out while a material of it comes only from a raid that is not open.** The
  Sulfuron Hammer and 63 other pieces (Molten Core's cores and leather, Zul'Gurub's bloodvine, the frozen
  runes...). Where those materials drop is Classic's knowledge, not checked on Forever.
- **The window opens at once.** It used to work the whole set out again at every opening, and once more
  for each other role's tab. Now it opens on what it last showed, and works the set out again only when
  something it depends on has changed since: your gear, a choice, talents, spells, consumables, a fight,
  your sheet's numbers, the buffs on you, your pet, an open bank - or five minutes gone by. When it does
  have to, the window is up first and the set follows a frame later. `/ll diag` now also saves how long
  each part of the working-out takes.
- **Set bonuses read plainly.** Under the stats a set now says "The Five Thunders, 3 of 8 pieces: +40
  Attack Power (next bonus at 5)" or "Defias Enforcer's Garb, 1 of 5 pieces: no bonus yet (first at 2)"
  in place of "3/8". And the count is right: on Forever the number after the slash in a set's tooltip is
  not the set's size (it showed "2/0" and "1/1"), so the size is taken from the pieces the tooltip
  names and the pieces the last bonus takes.
- **Yourself as another class, at a level you choose.** Under "+" > "View as (what-if)": yourself, the
  player you have targeted (its class, race and level), or any class - each class opens on the races it
  can be. A lit chip says who ("As: Orc Rogue, level 29"); its box is the level, its x makes you yourself
  again. Typed: `/ll as rogue 29`, `/ll as rogue 29 night elf`, `/ll as target`, `/ll as me`. It is a
  BUILT character: its stats come from a table (level 60 as measured on Forever; under 60 Classic's,
  not checked on Forever), attack power, crit, health and mana from those by its class's rules, its
  spells are the ranks that class has trained by that level - read from the game by their ids - and it
  has no talents, no pet, no buffs and owns nothing. So the view is BiS only: the best set that class
  could get at that level, by what IT can hold and wear (a rogue trains swords whatever your tooltip
  paints red; mail and plate from level 40). Approximate - good for comparing gear and planning a
  character, not for a parse. `/ll model` says so with the number. `/ll as check rogue 29` only asks
  what the game tells of that class's spells and saves it for the report.
  **As your target, in their gear:** `/ll as target` (or "The player I have targeted" in the menu) also
  asks the game to inspect that player and reads what each slot holds - out of a fight, in inspect
  range. The built character then wears their pieces: Mine shows their own set and its number, BiS the
  best they could get and what it gains over theirs. Their name is never read; their talents and buffs
  the game does not tell, so the number is lower than their real one. Where the inspect is refused or
  not answered, it says why and shows the class's best in slot alone.
- **A what-if talent tree.** The number can be worked out with talents that are not yours: your other
  spec, a build saved in AKForeverTalents, or one of the game's talent loadout strings (the talent
  window's Export, a site's) - under "+" > "Talents (what-if)", or `/ll talents <name or string>`;
  `/ll talents mine` takes it back. Nothing is bought: the client tells a talent's words for any rank.
  A what-if is a lit chip, and `/ll model` says it with the number. What changes is what the talents
  GIVE - a stat by a per cent, attack power or spell damage from a stat, mana, a chance to hit or crit,
  the procs the model knows, "increases the damage of" - as the difference between the two trees. What
  does not: your spells' own tooltips (your real talents made them), and a spell the build would teach
  that you do not know - it is named and left out. So it is approximate, and says so.
- **BiS view: where a piece comes from is readable.** The line under a piece is its gain and its source,
  short and first ("Withermaw, Blackmaw Hold"; "Sonya Darkhallow, Barrow Deeps"). The enchant is on its
  square on the picture; the tooltip has the enchant and the source in full.
- **A Destruction warlock casts a Bane.** The Destruction tab left out Bane of Doom and Bane of Agony as
  Affliction's; the top Destruction kills of Forever's logs keep one up (Bane of Doom in 86% of them). Both
  are in now. On every warlock tab only ONE Bane is counted, the one that does more in a fight of the
  target's length: a Bane landing takes the other off the enemy. Bane of Doom lands a minute after the
  cast, so it counts only the casts that land before the fight ends - under a minute it is Bane of Agony.
  Put a Bane first in the Rotation panel to keep that one.
- **The rest of Barrow Deeps' loot.** The gear list was older than Wowhead's word on four of the raid's
  bosses: Umbrinoth (Umbrinoth's Heart and 20 more), Sonya Darkhallow's Cache of the Warden, Del'lynar
  Songwood's effects and Darlissa are in now - 53 pieces, with a few elsewhere 62. A raid chest is named
  with its boss, and a Hyjal Summit piece with its fight ("The Wild King (Valdrus Blackthorne)"). Four
  Darkspear honor pieces the game took out are gone from the list.
- **What the top kills of Forever's public logs use** (read through Warcraft Logs' own API: the best kills
  of every raid boss, spec by spec). Three things nearly every one of them has, and the number lacked:
  - **Judgement of Wisdom** on the boss (96% of the kills) is a tick under Natural buffs: half of your
    hits that land bring mana back, so a raid fight is no longer the dry fight the mana bar alone makes it.
    A swing or a shot brings it whatever you cast; a spell or strike that lands pays that much of its own
    cost.
  - **Hunter's Mark** on the boss (90%) is a tick too: ranged attack power for your shots.
  - **Dark and Demonic Runes** (4 kills in 10) are counted like mana potions, on their own cooldown:
    `/ll model` names the rune, `/ll ability mana rune off` leaves it out. The health a rune costs is not
    counted.
  Juju Power and Juju Might, which Wowhead's list of consumables does not carry, are now among the
  consumables the game is asked about.
- **Your number against the best logged kill.** With a raid boss as the target, the target row sets
  your luckiest fight against the best kill of that boss by your spec in the public logs: "870 DPS ·
  luckiest 982 = 84% of best logged 1171". The row's tooltip and `/ll model` say the 10th, 50th and 100th
  best too, and `/ll model` lists what those kills cast a minute.
- **Luck.** The number is the average fight. The target row's tooltip and `/ll model` now say how far
  luck moves it: the number one fight in ten falls under and one in ten goes over, worked out from how
  many swings, casts and chances on hit a fight of the target's length has (a short fight swings
  wider), and which gambles are the biggest - crits, Windfury, Maelstrom Weapon, a piece's chance on
  hit. "Luckiest" is as lucky as the luckiest logged kill of your spec really was, measured from the
  logs' own crit counts. Gear is still picked by the average.
- **Rogues and cats: stealth openers, combo points and finishing moves** are in the number and in the
  Rotation panel. An opener is used once a fight; builders make the points; a finishing move takes
  five and is read at its five-point line; Slice and Dice is kept up where it pays. Premeditation,
  Relentless Strikes, Ruthlessness, Seal Fate and Initiative count. Not counted: Vanish to open again,
  poisons, powershifting.
- **Bleeds count** (Rake, Garrote, Rend ...): physical damage over time was worth nothing before; it
  now lands in full, past armor, without a crit. A cat's strikes ("200% damage plus 80") are read.
- **Forever's own rules, where they have been measured** (from the open-source WoWSims Forever engine's
  evidence notes): resistance is R / (R + 8 x your level + 19) and a target's level resists nothing;
  spell penetration past the target's resistance adds damage, so it is worth something everywhere; a
  lower heal rank keeps less of your healing (measured for priest and druid, seen on a shaman, taken
  for a paladin); a hunter's pet starts at a tenth of
  your higher attack power and a demon at 17% / 10% of your spell damage (until the game has shown its
  own); Faerie Fire and Curse of Recklessness no longer add up. And two of Classic's rules set right: a
  glancing blow on a boss lands for 65% (not 70), and a swing's or shot's crit loses 4.8% to a boss.
- **Maelstrom Weapon and Stormstrike's charge** (enhancement shaman). A melee set now casts Lightning
  Bolt each time Maelstrom Weapon's stacks are full: instant, free, and for what the stacks add. The
  stacks come from the hits that land - swings of both hands, strikes, Windfury Weapon's extra attacks -
  at the rate a minute the talent's own words give. And each Stormstrike that lands raises the next
  Lightning Bolt, Chain Lightning or Earth Shock, as its words say. `/ll model` lists both.
- **A shaman's fire totem, Fire Nova and Windfury Totem** are in the number: Magma Totem's pulses for as
  long as it stands, Fire Nova every cooldown (each with a third of the spell power, as an area spell
  takes), and your own Windfury Totem's extra attack on a fifth of the main hand's swings and strikes.
  All three can be left out (`/ll ability <name> off`, or the Rotation panel). A weapon stone weighed in
  Windfury Weapon's place no longer drops Maelstrom Weapon and Stormstrike's charge with it.
- **A piece's chance on hit counts** (melee): the damage a weapon or trinket lands by chance, extra
  attacks (Hand of Justice, Flurry Axe), and a stat it gives for a while. What it does is read from the
  item's own line; how often is WoWSims Forever's rate for the item, since no tooltip says it. A piece is
  weighed by it in the set, in the slot lists and in BiS, and `/ll model` names each with its rate. Not
  read yet: what a spell cast sets off, what answers a hit you take, a ranged weapon's.
- **Rotation** (the new button beside Report, or `/ll rotation`): the abilities the number is made with, in
  the order they are used, each with its casts a minute, its share and its mana. Leave one out, move it
  up or down, or say "at most so many a minute" - the gear is then weighed with your rotation. Kept per
  tab; **Model's own** takes it back.
- **Stats and set bonuses under the gear:** the set's stats for the tab with their change from what you
  wear, and every set your gear holds pieces of with the bonuses that are on.
- **The totem slot is weighed** (idols and librams too): what a piece does to spells it names - more
  healing or damage on them, a lower cost, a shorter cast or cooldown, more crit - and "allows N% of your
  Mana regeneration to continue while casting".
- **The five-second rule:** short of mana you cast less often, and between casts more than five seconds
  apart all of your regeneration runs. Spirit and mana per 5 count for that - a Spirit drink is no longer
  worth nothing.
- **Lower ranks of your heals:** a healer short of mana casts the mix of ranks that spends all the time
  and all the mana, in place of the top rank until the bar is empty. The ranks under the one in your
  spellbook are read from the game; one trained under level 20 takes less of your healing (Classic's
  rule). The Rotation panel names the ranks cast.
- **One of a kind:** two pieces of one Unique-Equipped family (the Argent Dawn's trinkets), or two
  versions of one Unique-Equipped piece (Defiler's Talisman), are no longer put on together.
- The saved report says how the hands were decided: the best two-handers, main hands and off hands with
  their worth.
- **Against a player, health counts half as much as what you do:** a healing or damage piece with
  Stamina on it now beats a piece of Stamina alone. "A player, survival first" is the full measure (what
  you do before you die), which was the plain choice before.
- **A spell's cost the game does not tell is the last one it told:** where casting is free for a while
  (a battleground before the gates open) every spell came back as costing nothing, mana was worth nothing
  and a healer's set went to Stamina. `/ll model` says when costs were not told.

## 0.1.0

The first version. `/ll` opens the window.

- **Your best set, slot by slot**, from what you own (worn, bags, bank), laid out like the character
  sheet; a slot that changes says what it gains; **Equip** puts the set on.
- **The set is weighed as a number** - DPS, HPS, a tank's effective health, or mana back while casting -
  by a model of your own character: your spellbook at the ranks you know, your talents, your pet or
  demon, mana, potions, Life Tap. `/ll model` shows what it is made of.
- **Roles and specs as tabs:** the roles your class has; a tab per spec for warlock, mage, priest, rogue
  and warrior; Ranged, Melee and In/out for a hunter, with ammunition and quiver as slots.
- **Targets:** a boss above your level, an enemy of your level, a player - or a raid, a dungeon or one
  boss of them, with its level, kind, place and fight length (your own kill times once you have some).
  A whole raid or dungeon: one set, and the pieces to carry for single bosses.
- **Upgrades per slot** from the game's gear (build 1.60.1.71542), with their sources; sidegrades and
  downgrades on request; grey for what a level, reputation, rank, profession or dungeon door holds back.
  **Drops here** for the target's raid or dungeon. A **Sources** tick list for all of it.
- **Mine / BiS:** the best of what you have, or of everything you could get now - enchants included. The
  BiS search runs a little each frame, pauses in combat and stops with the window.
- **Enchants** as a square on each slot with its own ladder - each with the materials it takes and how
  many of them you have (bags, and the bank as it was last open); **consumables** as a strip under the gear.
- **Minimums:** hit, mana per 5 while casting, a resistance per boss, a tank's defense.
- **Counted where they apply:** set bonuses, bonuses against a kind of monster, place bonuses (with
  AKForeverBiomes), world buffs, a group's buffs and the enemy's debuffs.
- **Levelling and twinks:** nothing above your level but the next five in grey; `/ll maxlevel`.
- **Report** button: text to send when the number looks wrong - no character name in it.
