# Changelog

## 0.2.1

- **Opening waits for you.** Where something changed since the set was last worked out (gear, your numbers, a buff, five minutes gone by), opening the window used to start the whole sum again for whatever target it had last. Now it opens on what it last showed and works nothing out: a gold tag off the window's top edge says "As it was at 14:02 - click to work it out again". Click it for the same set again, or pick a target, a tab or an option and only that is worked out. News and a fight start nothing while it waits.
- **A choice shows at once.** Pick another target, tab or option and the row names it, and its chip is there (or gone), before the sum is made; the number says "working..." instead of the old choice's number.
- **The spellbook is kept between sums.** One spell that never tells its description kept the list of spells from being kept at all: every sum read the whole spellbook again, once or twice (941 times in one session, about 40 ms each - two fifths of all the work, and the longest freezes). It is read again a few times, then the list stands.
- **Enemies in reach.** The number was always against one enemy; the logs show four raid bosses where 10 to 46% of the damage lands on others. `+` > Enemies in reach (or `/ll enemies <1-4 | logs>`) sets how many are in reach: a spell or strike whose words reach several - Chain Lightning, Cleave, Whirlwind, Multi-Shot, a fire totem - counts on each, as its words say, and what hits everything around (Arcane Explosion, Hellfire, Blizzard) is cast then. Left on "as the logs show" it is one enemy, except on a boss whose top logged kills have more; a chip says the count once it is not one. A spell whose words count its targets ("up to 4 enemies") is now cast on one enemy too - it was left out as "hits everything around".
- **The logs, a week on.** The best logged kills on the target's row are this week's (read 2026-12-31). Where a boss is not one enemy the row's tooltip and `/ll model` now say so: "In the kills read of it 35% of the damage landed on other enemies than the one most hit; your number is against one enemy." (Bandalar, Umbrinoth, Nythus, The Wild King: 10 to 46% by spec.)
- **Smoother.** A redraw no longer makes every drop-down's whole list (the target's row with every boss of every dungeon, the pins, the buffs): the game makes a menu when it opens, and making them all on each redraw held the game for 65 to 155 ms in one piece. One refresh - the set's sum, the other tabs' sums, the redraw - now asks the game for your character sheet, your bags, the buffs on you and what you carry once, not once for each of them. A floor's price (hit at least, a resistance) is found in nine searches of the set instead of fourteen. The saved report times each part of a redraw.
- **A raid's swaps, shown.** With a whole raid or dungeon as the target, a tab for each boss hangs off the window's left edge, one under another, `All` on top - every tab one width, with no box: each fades out away from the window, the list fades in as it appears, and a tab that is not the picked one steps back until the mouse is over it; beside a boss's tab are the pictures of the pieces to swap in for it. Click a boss: its swaps are lit on their slots, the rest steps back, the target's row shows THAT boss's number (the whole raid's after it, small), and a line under the tabs names the swaps and what its fight asks. The **Equip** button then reads **Swap in** and puts that boss's set on; with `All` it puts the one set back. The pieces to carry for swaps are a strip of pictures under the window (one in your bank is faded and says so). `/ll boss <name>` and `/ll boss all` do the same from chat.
- **Every boss has its own place.** The game's tables give a raid one place (Hyjal Summit: Forest and Mountainous), but its wings differ. When a boss fight begins, the biomes AKForeverBiomes shows where you stand are kept for that boss, and from then on its set and swaps count a bonus of a place only if the fight is there. Until a boss is learned - or where that is wrong - a drop-down under its tab sets its place: what was learned, the raid's, any biome, none. Not yet seen in the game.
- **A pin for a place.** A piece with a bonus of a place (15 mana per 5 sec in a forest, say) can be pinned "only where its place bonus counts": there it is in the set whatever it adds, anywhere else the slot is free, and in a whole raid it is a swap for the bosses that stand in such a place. Under `+` > Always wear (pins), with Shift-right-click on a row of a slot's list, or `/ll pin place trinket 2 <a part of its name>`.
- **Far less work at a time, and less of it.** The set is worked out in much smaller pieces (a piece used to hold the game for 30 ms and more; it takes 4 ms of a frame now, another role's number 2 ms), the game repeating "the spellbook changed" with nothing changed no longer has anything read or worked out again, and after a sum the next one made for news alone (gear put on, the game telling of pieces) waits as long as that sum took - 1.5 to 8 seconds. A choice of yours never waits. The saved report names the longest pieces of work, so anything still too long can be found.
- `/ll as target` keeps a record of its last five runs in the saved report (class, race, level, how many pieces were read, the role it opened on, what the game told of their talents) - never a name.
- The saved report now carries the words of every rank of every talent of your class (bought or not), so talent moves can come to weigh the talents that change a spell's own numbers.
- **Talent moves.** The Talents menu (under `+`, or the Talents chip) has a **Talent moves** line: the side panel lists the moves of ONE talent point that gain the most on the tab you are on - one point out of a talent, one into another, the tree's rules kept (five points a row, prerequisites) - and, with a point unspent, where it is worth most. A click tries a move as a what-if: the whole window is worked out with it, and nothing is ever spent or reset (`/ll talents mine` goes back). `/ll talents moves` says the same in chat. Only talents whose words the model reads are moved; the rest (what a talent does inside a spell's own damage, cast, cooldown or cost) are named as not weighed.
- **Raid healing.** A healer's tab has two buttons, **One target** and **Raid**. With Raid on, a drop-down beside them sets how many players are hurt at once (2 to 5; 3 to begin with), and a heal that lands on several players - Chain Heal, Prayer of Healing, Wild Growth - counts once for each of them it reaches, as its own words say (Chain Heal on three: 100%, 50%, 25%). The set, the upgrades and the number follow. It starts on One target, as before. `/ll heal raid`, `/ll hurt 4`; `/ll model` says which heals reach them. A healing totem is not counted.
- **Elemental Devastation is counted** (shaman): the melee crit a spell crit gives, for the share of the fight it is up - worked out from how often your spells are cast and crit. The public logs show it on every top enhancement kill, up 44% of the fight. `/ll model` names it; `/ll ability elemental devastation off` leaves it out.
- **"Drops here" after a slot's enchants** showed the enchants' rows under "Working it out". It now leaves the enchants view, clears the old rows while it works, and is no longer begun again by every piece of news.
- **Sources: a tick for each colour of gear.** Green, blue and purple, in the Sources menu and `/ll sources green off`. A colour unticked is left out of BiS and every list; what you own never is.
- **A dungeon's or raid's own line in the target menu can be clicked**: it picks the place whole, the same as its "The whole dungeon" line.
- **Raid debuffs on the boss that raise shadow or fire damage** are Natural-buff ticks now: Shadow Weaving, Improved Shadow Bolt, Improved Scorch. Each counts for the share of the fight the top logged kills show it up.
- The saved report now carries the game's own description of spells the public logs show and nothing explains, so the next logs round can say what they are.
- A "+1% Critical Strike" enchant now counts for spells and heals too, not only for melee and ranged. On a healer or caster tab it was worth 0.
- **No more endless "Working it out".** Whatever changed used to throw the sum under way away and start it
  again, so while the game kept telling of pieces and spells (a class whose gear it had never shown you:
  `/ll as rogue 60`) nothing was ever shown. Now only a choice of yours starts the sum anew; news lets it
  finish, shows it, and has it worked out once more. The veil is for a choice only: for news the set stays in
  view with "working..." beside the name. `/ll diag` counts what started each sum.
- **A built character's spell the game never tells** is asked for once and waited for five seconds, then the
  list stands without it - it used to be read and asked for again at every sum.
- **A tank's stats under the gear**: health, armor and the share it stops, dodge, parry, block, and how often a
  crit or a crushing blow lands on you against the fight's enemy - each with its change from what you wear.
- **A set bonus that restores energy counts** ("Chance on melee attack to restore 35 energy"): energy coming
  in, at the 0.8 a minute WoWSims Forever counted in logs for the rogue dungeon sets (a druid's: 1). An estimate.
- A class with no mana (energy, rage) no longer shows Mana and mp5 in its stats.
- **A tank's set: Mitigation or Damage.** Two buttons on a tank's tab. Mitigation is the set as before: the
  most effective health. Damage is the set that does the most damage while its effective health stays at
  least 85% of the mitigation set's (`/ll tank floor <per cent>`, 50 to 100); the row says both: "412 DPS ·
  21,300 effective health (87% of the mitigation set's 24,500)". Damage, not threat; your shield stays in
  hand. `/ll tank damage | mitigation`.
- **Poisons.** A rogue's supplies hold a poison for each weapon - Instant or Deadly, the highest rank your
  level can use, whichever pairing adds most - counted as that weapon's chance on a hit (never a crit; a
  stacking poison is worth its stacks while your hits keep it up, and is one poison on the enemy even on both
  weapons). A poison sits where a sharpening stone would, so a rogue is no longer offered stones.
- `/ll as check talents <class>` asks the game whether it tells another class's talents (for a built
  character's talents, to come): it prints what it found; `/reload` saves it.
- **With me / + Bank / BiS.** The Mine button is two: **+ Bank** (as before: your bank's pieces are in the
  set) and **With me** - only what you wear and carry, all of which Equip can put on. With me, a slot whose
  piece the bank beats says so in gold: "in the bank: Helm of the Deep (+6.1)". `/ll bank on | off`.
- **Equip checks itself.** A moment after it puts your pieces on, it looks at each slot. A piece that is not
  there is tried once more; if it still is not on, the chat says "Did not go on: Head" with what the game
  said in red. The last five Equip runs are kept in the saved file, so a `/reload` no longer wipes them.
- **Clearer while it works.** A tab or a view's button is lit the moment you click it, with "..." for its
  number until its set is there. A sum that takes longer than a fifth of a second puts a veil over the gear
  that says "Working it out" - for a raid with how far it is - and the number's place says "working...".
- **Against a player a trinket slot is held for a trinket that breaks control** (the PvP trinket: "removes
  all movement impairing effects and all effects which cause loss of control"). It adds no damage, healing
  or health, so the number alone always swapped it out. Now the slot says "held for PvP: breaks control (5
  min)" and the other slot takes the best of the rest. BiS holds one you could get. `/ll pvp trinket off`,
  or the tick under "+" > "Always wear (pins)", lets it go.
- **Pins: "always wear this".** Any slot can hold a piece of yours whatever it adds; the rest of the set is
  built around it and the slot says "pinned". "+" > "Always wear (pins)" lists each slot's pieces of yours;
  `/ll pin waist spider belt`, `/ll pin waist off`, `/ll pin off`; a right click on a row of a slot's list
  pins that piece. Pins are kept per character and tab, and apart for players and for everything else.
- **"PvP utility" labels.** Against a player, a piece whose press-to-use effect breaks a root, makes you run,
  stuns, reflects a spell, absorbs damage or removes a bleed or poison says what it does - on its slot, in the
  slot's list (where it is now listed even when it adds less than your pick) and in the pin menu. The number
  counts none of it; such a piece is never picked on its own.
- **A "Carry (PvP)" bar under the window, against a player:** Free Action, Living Action, Restorative, Limited
  Invulnerability, Swiftness and Purification potions for your level - the ones you carry first, with their
  count, the rest stepped back - and a healthstone, a sapper charge, a grenade or a bandage when you carry
  one. Not in the number, not under the gold-an-hour cap.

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
