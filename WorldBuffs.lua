-- WorldBuffs: the world buffs you choose to have counted in the model's number (the user, 2026-12-22: "can
-- you specify with specific world buffs too, for dps calcualtions (works in dungeons not raids)" - asked
-- how: a tick per buff; the numbers read in game, Classic's until then).
--
-- WHICH: Onyxia's Rallying Cry, Rend's Warchief's Blessing, Songflower Serenade, Dire Maul's three, and
-- Sayge's fortunes (one of them at a time). Kept with the character (cdb.worldBuffs).
--
-- WHAT EACH GIVES is the game's own text of the buff (C_Spell.GetSpellDescription of its spell), read
-- when it is first needed. Forever's wording is not Classic's - the hotfix cache of build 71542 has
-- "Increases critical chance of spells and attacks by $s1%, increases Attack Power by $s2, and increases
-- spell damage and healing by up to $s4" for Rallying Cry - so until the game has answered, Classic's
-- amounts stand in, and the buff says so ("Classic's numbers, not read yet").
--
-- WHERE THEY COUNT: not against a raid or a boss of one - the game's own words: "No effect while in a raid
-- instance". And the other way about: a world buff that is ON you is in your sheet's numbers already, so
--   * a buff that is on you is never added a second time;
--   * against a raid, a buff that is on you is TAKEN OUT of the number (you will not have it in there) -
--     unless you stand in a raid instance, where the game has taken it out of the sheet itself.
-- A buff that is on you counts against any other target whether you ticked it or not: it is on you.
--
-- Not counted: a per cent of armor, resistances, movement speed.
--
-- NATURAL BUFFS (the user, 2026-12-23: "can we also use non-world buffs like priest, pally, other buffs,
-- warlock buffs" - "maybe a section for world buffs, and another for natural buffs"; asked which: the
-- buffs on you AND the debuffs on the enemy; asked how strong: the rank your level can receive, the
-- caster's talents included). Buffs.NATURAL, a section of its own:
--   * a buff on you (Fortitude, the blessings, Battle Shout, the totems ...) follows what you have like a
--     world buff does, and a tick against that is a what-if - but it counts against a raid too;
--   * a debuff on the enemy (Sunder Armor, Faerie Fire, the curses) is never read off a target: a tick
--     is the whole of it. It lowers the target's armor or resistance, or raises what it takes (Buffs.Enemy).
-- THE RANK is Classic's rule: a buff can be put on someone up to ten levels under the rank's own level
-- (Buffs.REACH); a debuff is the rank a caster of your own level has. Ranks, spells and levels are
-- AKForeverTraining's (Forever's trainers). THE AMOUNT is the game's text of that rank's spell, as for a
-- world buff; Classic's stands in until it answers - and where Classic has none (a rank new in Forever),
-- the buff is named and not counted. THE TALENT (Improved Fortitude and its like, full points) is
-- Classic's per cent on top: not checked on Forever.
-- Left out, on what Forever's own text says: Shadow Weaving and Winter's Chill help their caster alone
-- there; Curse of Shadow is not on Forever's trainers; Improved Scorch could not be checked; Windfury Totem
-- is a proc.
local _, ns = ...

local Buffs = {}
ns.WorldBuffs = Buffs
Buffs.stats = { asked = 0, read = 0 }

local STAT_INDEX = { str = 1, agi = 2, sta = 3, int = 4, spi = 5 }
Buffs.STAT_INDEX = STAT_INDEX
local STAT_WORD = { strength = "str", agility = "agi", stamina = "sta", intellect = "int", intelligence = "int", spirit = "spi" }
local STAT_KEYS = { "str", "agi", "sta", "int", "spi" }
local N = "(%d[%d,%.]*)"

local function fortune(word, stat, spell)
    return { key = "sayge-" .. string.lower(word), short = "Sayge " .. string.lower(word), name = "Sayge's Dark Fortune of " .. word,
        spell = spell, group = "sayge", classic = { of = { [stat] = 10 } } }
end
-- classic: Classic's amounts, in the words of Buffs.Parse's result
Buffs.LIST = {
    { key = "ony", short = "Ony", name = "Rallying Cry of the Dragonslayer", spell = 22888,
        classic = { flat = { ap = 140 }, percent = { physCrit = 5, spellCrit = 10 } } },
    { key = "rend", short = "Rend", name = "Warchief's Blessing", spell = 16609,
        classic = { flat = { health = 300, mp5 = 10 }, percent = { physHaste = 15 } } },
    { key = "songflower", short = "Songflower", name = "Songflower Serenade", spell = 15366,
        classic = { flat = { str = 15, agi = 15, sta = 15, int = 15, spi = 15 }, percent = { physCrit = 5, spellCrit = 5 } } },
    { key = "fengus", short = "Fengus", name = "Fengus' Ferocity", spell = 22817, classic = { flat = { ap = 200 } } },
    { key = "moldar", short = "Mol'dar", name = "Mol'dar's Moxie", spell = 22818, classic = { of = { sta = 15 } } },
    { key = "slipkik", short = "Slip'kik", name = "Slip'kik's Savvy", spell = 22820, classic = { percent = { spellCrit = 3 } } },
    { key = "sayge-damage", short = "Sayge damage", name = "Sayge's Dark Fortune of Damage", spell = 23768, group = "sayge",
        classic = { damage = 10 } },
    fortune("Agility", "agi", 23736), fortune("Intelligence", "int", 23766), fortune("Spirit", "spi", 23738),
    fortune("Stamina", "sta", 23737), fortune("Strength", "str", 23735),
}
local BY_KEY = {}
for _, buff in ipairs(Buffs.LIST) do
    BY_KEY[buff.key] = buff
    buff.classic.flat, buff.classic.percent = buff.classic.flat or {}, buff.classic.percent or {}
    buff.classic.of, buff.classic.damage = buff.classic.of or {}, buff.classic.damage or 0
end

local function number(text)
    return tonumber((string.gsub(text or "", ",", "")))
end

------------------------------------------------------------------------
-- Natural buffs: the list
------------------------------------------------------------------------
Buffs.REACH = 10 -- a buff's rank can be put on someone this many levels under the rank's own
local function rank(level, spell, classic)
    return { level = level, spell = spell, classic = classic }
end
local function gives(key, amount)
    return { flat = { [key] = amount } }
end
local function wild(armor, stats)
    return { flat = { armor = armor, str = stats, agi = stats, sta = stats, int = stats, spi = stats } }
end
local function armor(points)
    return { armor = points }
end
-- auras: the buff's other names on you; talent: the caster's improving talent, per cent (Classic's);
-- enemy: a debuff on the target; group: one of the group stands at a time; shares: the debuffs of one
-- such word do not add up - the larger counts (Faerie Fire beside Curse of Recklessness: both stay on
-- the target and its armor drops as under one of them - WoWSims Forever's evidence note EV-0256, which
-- also read 505 armor for the top rank of each)
Buffs.NATURAL = {
    { key = "fort", short = "Fort", name = "Power Word: Fortitude", auras = { "Prayer of Fortitude" }, talent = 30,
        ranks = { rank(1, 1243, gives("sta", 3)), rank(12, 1244, gives("sta", 8)), rank(24, 1245, gives("sta", 20)),
            rank(36, 2791, gives("sta", 32)), rank(48, 10937, gives("sta", 43)), rank(60, 10938, gives("sta", 54)) } },
    { key = "spirit", short = "Spirit", name = "Divine Spirit", auras = { "Prayer of Spirit" },
        ranks = { rank(30, 14752, gives("spi", 17)), rank(40, 14818, gives("spi", 23)), rank(50, 14819, gives("spi", 33)),
            rank(60, 27841, gives("spi", 40)) } },
    { key = "might", short = "Might", name = "Blessing of Might", auras = { "Greater Blessing of Might" }, talent = 20,
        ranks = { rank(4, 19740, gives("ap", 20)), rank(12, 19834, gives("ap", 35)), rank(22, 19835, gives("ap", 55)),
            rank(32, 19836, gives("ap", 85)), rank(42, 19837, gives("ap", 115)), rank(52, 19838, gives("ap", 155)) } },
    { key = "wisdom", short = "Wisdom", name = "Blessing of Wisdom", auras = { "Greater Blessing of Wisdom" }, talent = 20,
        ranks = { rank(14, 19742, gives("mp5", 10)), rank(24, 19850, gives("mp5", 15)), rank(34, 19852, gives("mp5", 20)),
            rank(44, 19853, gives("mp5", 25)), rank(54, 19854, gives("mp5", 30)) } },
    { key = "kings", short = "Kings", name = "Blessing of Kings", auras = { "Greater Blessing of Kings" },
        ranks = { rank(20, 20217, { of = { str = 10, agi = 10, sta = 10, int = 10, spi = 10 } }) } },
    { key = "motw", short = "Mark", name = "Mark of the Wild", auras = { "Gift of the Wild" }, talent = 35,
        ranks = { rank(1, 1126, wild(25)), rank(10, 5232, wild(65, 2)), rank(20, 6756, wild(105, 4)), rank(30, 5234, wild(150, 6)),
            rank(40, 8907, wild(195, 8)), rank(50, 9884, wild(240, 10)), rank(60, 9885, wild(285, 12)) } },
    { key = "lotp", short = "Pack", name = "Leader of the Pack", ranks = { rank(40, 24932, { percent = { physCrit = 3 } }) } },
    { key = "moonkin", short = "Moonkin", name = "Moonkin Aura", ranks = { rank(40, 24907, { percent = { spellCrit = 3 } }) } },
    { key = "ai", short = "Intellect", name = "Arcane Intellect", auras = { "Arcane Brilliance" },
        ranks = { rank(1, 1459, gives("int", 2)), rank(14, 1460, gives("int", 7)), rank(28, 1461, gives("int", 15)),
            rank(42, 10156, gives("int", 22)), rank(56, 10157, gives("int", 31)) } },
    { key = "shout", short = "Shout", name = "Battle Shout", talent = 25,
        ranks = { rank(1, 6673, gives("ap", 15)), rank(12, 5242, gives("ap", 35)), rank(22, 6192, gives("ap", 55)),
            rank(32, 11549, gives("ap", 85)), rank(42, 11550, gives("ap", 130)), rank(52, 11551, gives("ap", 185)) } },
    -- (its rank of level 32 is new in Forever: Classic has no amount for it)
    { key = "trueshot", short = "Trueshot", name = "Trueshot Aura",
        ranks = { rank(32, 1299348), rank(40, 19506, gives("ap", 50)), rank(50, 20905, gives("ap", 75)), rank(60, 20906, gives("ap", 100)) } },
    { key = "soe", short = "Strength", name = "Strength of Earth Totem", auras = { "Strength of Earth" }, talent = 15,
        ranks = { rank(10, 8075, gives("str", 10)), rank(24, 8160, gives("str", 20)), rank(38, 8161, gives("str", 36)),
            rank(52, 10442, gives("str", 61)) } },
    { key = "goa", short = "Grace", name = "Grace of Air Totem", auras = { "Grace of Air" }, talent = 15,
        ranks = { rank(42, 8835, gives("agi", 43)), rank(56, 10627, gives("agi", 67)) } },
    { key = "spring", short = "Mana Spring", name = "Mana Spring Totem", auras = { "Mana Spring" }, talent = 25,
        ranks = { rank(26, 5675, gives("mp5", 10)), rank(36, 10495, gives("mp5", 15)), rank(46, 10496, gives("mp5", 20)),
            rank(56, 10497, gives("mp5", 25)) } },
    -- (the imp's: only its last rank's amount is known for sure - the others wait for the game's words)
    { key = "pact", short = "Blood Pact", name = "Blood Pact", talent = 30,
        ranks = { rank(4, 6307), rank(14, 7804), rank(26, 7805), rank(38, 11766), rank(50, 11767, gives("sta", 42)) } },
    -- on the enemy (Sunder Armor at its five)
    { key = "sunder", short = "Sunder", name = "Sunder Armor", enemy = true, group = "armor",
        ranks = { rank(10, 7386, armor(450)), rank(22, 7405, armor(900)), rank(34, 8380, armor(1350)), rank(46, 11596, armor(1800)),
            rank(58, 11597, armor(2250)) } },
    { key = "expose", short = "Expose", name = "Expose Armor", enemy = true, group = "armor",
        ranks = { rank(14, 8647, armor(400)), rank(26, 8649, armor(725)), rank(36, 8650, armor(1050)), rank(46, 11197, armor(1375)),
            rank(56, 11198, armor(1700)) } },
    { key = "ff", short = "Faerie Fire", name = "Faerie Fire", enemy = true, shares = "lesserArmor",
        ranks = { rank(18, 770, armor(175)), rank(30, 778, armor(285)), rank(42, 9749, armor(395)), rank(54, 9907, armor(505)) } },
    { key = "reck", short = "Recklessness", name = "Curse of Recklessness", enemy = true, shares = "lesserArmor",
        ranks = { rank(14, 704, armor(140)), rank(28, 7658, armor(290)), rank(42, 7659, armor(465)), rank(56, 11717, armor(505)) } },
    -- (new spells in Forever: Classic's amounts are another spell's - the game's words or nothing)
    { key = "elements", short = "Elements", name = "Curse of the Elements", enemy = true,
        ranks = { rank(20, 440892), rank(30, 1311676), rank(40, 1311677), rank(50, 1311680) } },
    -- What the top kills of Forever's public logs have on the boss beside those (472 kills of eight specs,
    -- 2026-12-27): Judgement of Wisdom in 96% of them, Hunter's Mark in 90%. Classic's amounts by rank.
    -- (Judgement of Wisdom: the mana a hit that lands may bring - Buffs.HIT_MANA_CHANCE; the model's
    -- state.hitMana. Hunter's Mark: ranged attack power for whoever shoots at the target.)
    { key = "jow", short = "Wisdom judgement", name = "Judgement of Wisdom", enemy = true,
        ranks = { rank(38, 20186, { mana = 33 }), rank(48, 20354, { mana = 46 }), rank(58, 20355, { mana = 59 }) } },
    { key = "hmark", short = "Hunter's Mark", name = "Hunter's Mark", enemy = true,
        ranks = { rank(6, 1130, { rap = 20 }), rank(22, 14323, { rap = 45 }), rank(40, 14324, { rap = 75 }), rank(58, 14325, { rap = 110 }) } },
    -- A raid's marks on the boss that raise ONE SCHOOL's damage (the logs round of 2026-12-30: on the boss in
    -- the top kills of all twenty damage specs and no tick here). Shadow Weaving in 67% of the kills, up 99%
    -- of the fight; Fire Vulnerability (Improved Scorch) in 28%, up 96%; Shadow Vulnerability (Improved
    -- Shadow Bolt) in 69%, up 13%. stacks: the mark builds to so many applications and its words name one
    -- (oneAtMost: words that say more than that already say the whole). uptime: the share of the fight the
    -- logs show it up - what it gives counts for that share. Classic's amounts; NOT SEEN on Forever.
    { key = "weaving", short = "Weaving", name = "Shadow Weaving", enemy = true, stacks = 5, oneAtMost = 5,
        ranks = { rank(40, 15258, { taken = { shadow = 3 } }) } },
    { key = "isb", short = "Imp. Shadow Bolt", name = "Shadow Vulnerability", enemy = true, uptime = 0.13,
        ranks = { rank(30, 17794, { taken = { shadow = 20 } }) } },
    { key = "scorch", short = "Imp. Scorch", name = "Fire Vulnerability", enemy = true, stacks = 5, oneAtMost = 5, uptime = 0.96,
        ranks = { rank(35, 22959, { taken = { fire = 3 } }) } },
}
-- Half the hits that land on a judged target bring the mana (WoWSims Forever's evidence note EV-0212: 51.2%
-- of 9,141 swings at rank 3, 51.0% at rank 2 - a flat chance, not a rate a minute)
Buffs.HIT_MANA_CHANCE = 0.5
-- every buff there is: the world's, then the natural ones
local ALL = {}
for _, buff in ipairs(Buffs.LIST) do
    buff.section = "world"
    ALL[#ALL + 1] = buff
end
for _, buff in ipairs(Buffs.NATURAL) do
    buff.section = "natural"
    BY_KEY[buff.key] = buff
    ALL[#ALL + 1] = buff
    for _, one in ipairs(buff.ranks) do
        local classic = one.classic
        if classic and buff.enemy then
            classic.armor, classic.resist, classic.taken = classic.armor or 0, classic.resist or {}, classic.taken or {}
        elseif classic then
            classic.flat, classic.percent, classic.of, classic.damage = classic.flat or {}, classic.percent or {}, classic.of or {}, classic.damage or 0
        end
    end
end
Buffs.ALL = ALL

-- your level (a rank is chosen by it)
function Buffs.Level()
    local level = ns.Level()
    return level and level > 0 and level or 60
end

-- The rank of a buff a character of this level gets: { level, spell, classic } - nil where even its first
-- rank is out of reach. A world buff has no ranks: it is its own.
function Buffs.RankOf(buff, level)
    if not buff.ranks then
        return buff
    end
    level = type(level) == "number" and level or Buffs.Level()
    local reach = buff.enemy and 0 or Buffs.REACH
    local best
    for _, one in ipairs(buff.ranks) do
        if one.level - reach <= level then
            best = one
        end
    end
    return best
end

-- A debuff's text -> { armor = points off the target's armor, resist = { [school] = points off },
-- taken = { [school | "all"] = per cent more damage taken } }. Nil: nothing read - or it helps its caster alone.
local SCHOOLS = { "fire", "frost", "nature", "shadow", "arcane", "holy" }
function Buffs.ParseEnemy(text)
    if ns.IsSecret(text) or type(text) ~= "string" or text == "" then
        return nil
    end
    local body = string.lower(text)
    local out, found = { armor = 0, resist = {}, taken = {} }, false
    local times = number(string.match(body, "up to (%d+) times")) or 1
    for sentence in string.gmatch(body, "[^%.]+") do
        if not string.find(sentence, "from the caster", 1, true) then
            local schools = {}
            for _, school in ipairs(SCHOOLS) do
                if string.find(sentence, school, 1, true) then
                    schools[#schools + 1] = school
                end
            end
            if #schools == 0 then
                schools = { "all" }
            end
            local function into(list)
                return function(amount)
                    amount = number(amount)
                    if not amount then
                        return nil
                    end
                    for _, school in ipairs(schools) do
                        list[school] = (list[school] or 0) + amount
                    end
                    found = true
                    return " # "
                end
            end
            sentence = string.gsub(sentence, "resistances? by " .. N, into(out.resist))
            sentence = string.gsub(sentence, "damage taken[^%%#]- by " .. N .. "%%", into(out.taken))
            sentence = string.gsub(sentence, "taking " .. N .. "%% increased", into(out.taken))
            -- "... have a chance of restoring 59 mana to the attacker" (a judgement); not "to the caster"
            local mana = not string.find(sentence, "to the caster", 1, true) and number(string.match(sentence, "restor%a* " .. N .. " mana"))
            if mana then
                out.mana, found = math.max(out.mana or 0, mana), true
            end
            -- "increasing the ranged attack power of all attackers against that target by 110"
            local shots = number(string.match(sentence, "ranged attack power of all attackers.- by " .. N))
            if shots then
                out.rap, found = (out.rap or 0) + shots, true
            end
            local points = number(string.match(sentence, "armor.- by " .. N))
            if points then
                out.armor, found = out.armor + points * times, true
            end
        end
    end
    return found and out or nil
end

-- A buff's text -> { flat = { ap, health, mp5, spellPower, str ... }, percent = { physCrit, spellCrit,
-- physHaste, spellHaste }, of = { [stat] = per cent of that stat }, damage = per cent more damage } - the
-- keys a consumable's line is read into (Consumes.Parse), so the same sums take them. Nil: nothing read.
function Buffs.Parse(text)
    if ns.IsSecret(text) or type(text) ~= "string" or text == "" then
        return nil
    end
    local body = string.lower(text)
    body = string.gsub(body, "|4([^:;|]*):[^;|]*;", "%1")
    local out, found = { flat = {}, percent = {}, of = {}, damage = 0 }, false
    local function take(pattern, into)
        body = string.gsub(body, pattern, function(first, second)
            if into(first, second) ~= false then
                found = true
                return " # "
            end
        end)
    end
    local function flat(...)
        local keys = { ... }
        return function(amount)
            amount = number(amount)
            if not amount then
                return false
            end
            for _, key in ipairs(keys) do
                out.flat[key] = (out.flat[key] or 0) + amount
            end
        end
    end
    local function percent(...)
        local keys = { ... }
        return function(amount)
            amount = number(amount)
            if not amount then
                return false
            end
            for _, key in ipairs(keys) do
                out.percent[key] = (out.percent[key] or 0) + amount
            end
        end
    end
    take("critical chance of all spells and attacks by " .. N .. "%%", percent("physCrit", "spellCrit"))
    take("critical chance of spells and attacks by " .. N .. "%%", percent("physCrit", "spellCrit"))
    take("melee, ranged,? or spell critical by " .. N .. "%%", percent("physCrit", "spellCrit"))
    take("critical hit with all spells and attacks increased by " .. N .. "%%", percent("physCrit", "spellCrit"))
    take("critical hit with a spell increased by " .. N .. "%%", percent("spellCrit"))
    take("critical hit with spells increased by " .. N .. "%%", percent("spellCrit"))
    take("melee and ranged critical strike chance by " .. N .. "%%", percent("physCrit"))
    take("melee critical strike chance by " .. N .. "%%", percent("physCrit"))
    take("spell critical strike chance by " .. N .. "%%", percent("spellCrit"))
    take("critical strike chance[^%.]- by " .. N .. "%%", percent("physCrit", "spellCrit"))
    take("spell damage and healing by up to " .. N, flat("spellPower"))
    take("attack power by " .. N, flat("ap"))
    take("attack power increased by " .. N, flat("ap"))
    take("hitpoints by " .. N, flat("health"))
    take("maximum health by " .. N, flat("health"))
    take(N .. "%% haste to all spells and attacks", percent("physHaste", "spellHaste"))
    take("melee attack speed by " .. N .. "%%", percent("physHaste"))
    take("attack speed by " .. N .. "%%", percent("physHaste"))
    take(N .. " mana regen every 5 sec", flat("mp5"))
    take(N .. " mana every 5 sec", flat("mp5"))
    take(N .. " mana every 2 sec", function(amount) -- (a totem's tick)
        out.flat.mp5 = (out.flat.mp5 or 0) + (number(amount) or 0) * 2.5
    end)
    -- a per cent of every stat, then the five by a number, then one stat's per cent, then damage
    local function everyStat(amount)
        for _, key in ipairs(STAT_KEYS) do
            out.of[key] = (out.of[key] or 0) + (number(amount) or 0)
        end
    end
    take("all stats by " .. N .. "%%", everyStat)
    take("total stats by " .. N .. "%%", everyStat)
    take("all attributes by " .. N, flat("str", "agi", "sta", "int", "spi"))
    take("all stats by " .. N, flat("str", "agi", "sta", "int", "spi"))
    take("(%a+) by " .. N .. "%%", function(word, amount)
        if not STAT_WORD[word] then
            return false
        end
        out.of[STAT_WORD[word]] = (out.of[STAT_WORD[word]] or 0) + (number(amount) or 0)
    end)
    take("(%a+) increased by " .. N .. "%%", function(word, amount)
        if not STAT_WORD[word] then
            return false
        end
        out.of[STAT_WORD[word]] = (out.of[STAT_WORD[word]] or 0) + (number(amount) or 0)
    end)
    take("increases damage by " .. N .. "%%", function(amount)
        out.damage = out.damage + (number(amount) or 0)
    end)
    -- a player's buff: a stat by a number ("increasing their Stamina by 54", "the strength of party members
    -- within 20 yards by 61"), attack power said at a distance, armor
    -- (a number with a per cent sign after it is no number of points)
    local function points(key)
        local add = flat(key)
        return function(amount, sign)
            if sign == "%" then
                return false
            end
            return add(amount)
        end
    end
    for word, key in pairs(STAT_WORD) do
        take(word .. "[^%.]- by " .. N .. "(%%?)", points(key))
    end
    take("attack power[^%.]- by " .. N .. "(%%?)", points("ap"))
    take("armor by " .. N .. "(%%?)", points("armor"))
    return found and out or nil
end

------------------------------------------------------------------------
-- What the game says of each
------------------------------------------------------------------------
local read, asked = {}, {}

-- { effects, from = "game" | "classic", text } - the game's own words where it gave them and they could be
-- read; Classic's amounts until then (and the game is asked to load the spell: it is read again after)
-- A natural buff comes at its rank for your level (.level says which), with the caster's talent on top;
-- { from = "none" } with no effects: no rank for your level, or a rank neither the game nor Classic tells.
local function talented(buff, effects)
    if not effects or buff.enemy or (buff.talent or 0) == 0 then
        return effects
    end
    local more = { flat = {}, percent = effects.percent, of = effects.of, damage = effects.damage }
    for key, amount in pairs(effects.flat) do
        more.flat[key] = amount * (1 + buff.talent / 100)
    end
    return more
end
function Buffs.Known(buff)
    local one = Buffs.RankOf(buff)
    if not one then
        return { from = "none" }
    end
    local spell = one.spell
    local had = read[spell]
    if had and had.from == "game" then
        return had
    end
    local text = type(C_Spell) == "table" and ns.ReadableString(ns.First(C_Spell.GetSpellDescription, spell)) or nil
    local effects
    if text and buff.enemy then
        effects = Buffs.ParseEnemy(text)
    elseif text then
        effects = Buffs.Parse(text)
    end
    if effects then
        Buffs.stats.read = Buffs.stats.read + 1
        read[spell] = { effects = talented(buff, effects), from = "game", text = text, level = buff.ranks and one.level or nil }
    else
        if not asked[spell] and type(C_Spell) == "table" and type(C_Spell.RequestLoadSpellData) == "function" then
            asked[spell] = true
            Buffs.stats.asked = Buffs.stats.asked + 1
            pcall(C_Spell.RequestLoadSpellData, spell)
        end
        read[spell] = { effects = talented(buff, one.classic), from = one.classic and "classic" or "none", text = text,
            level = buff.ranks and one.level or nil }
    end
    return read[spell]
end

-- is it one a character of your level can have (or one that is on you)
function Buffs.Available(buff)
    return Buffs.RankOf(buff) ~= nil
end

function Buffs.Forget()
    read, asked = {}, {}
end

ns:On("SPELL_DATA_LOAD_RESULT", function(_, spell)
    if ns.AnySecret(spell) or type(spell) ~= "number" or asked[spell] ~= true then
        return
    end
    asked[spell] = "told" -- (once: read again, and whatever it says now stands)
    ns:Fire("CHOICE_CHANGED")
end)

------------------------------------------------------------------------
-- Yours
------------------------------------------------------------------------
-- The ticks follow what you have (the user, 2026-12-23: "by default can the world buffs just be
-- checked/unchecked based on waht you have, if the user clicks Off a buff they have or on a buff they dont
-- have only then it goes into a hypothetical"). Kept with the character is only what you set AGAINST what
-- is so: cdb.worldBuffs = { [key] = true (counted though it is not on you) | false (left out though it is) }.
-- A choice that says what is so anyway is no choice, and is dropped.
function Buffs.Choices()
    local kept = type(ns.cdb) == "table" and type(ns.cdb.worldBuffs) == "table" and ns.cdb.worldBuffs or {}
    local on = Buffs.On()
    local choices = {}
    for key, choice in pairs(kept) do
        if BY_KEY[key] and (choice == true or choice == false) and choice ~= (on[key] == true) then
            choices[key] = choice
        end
    end
    return choices
end

-- the buffs the number counts: { [key] = true } - the ones on you, but for what you chose otherwise
function Buffs.Picked()
    local picked = Buffs.On()
    for key, choice in pairs(Buffs.Choices()) do
        picked[key] = choice or nil
    end
    return picked
end

-- count one, or leave it out; of a group (Sayge's fortunes) one stands at a time. False: no such buff.
function Buffs.Set(key, on)
    local buff = BY_KEY[key]
    if not buff or type(ns.cdb) ~= "table" then
        return false
    end
    local have = Buffs.On()
    local kept = {}
    for other, choice in pairs(Buffs.Choices()) do
        kept[other] = choice
    end
    local function set(which, to)
        if to == (have[which] == true) then
            kept[which] = nil -- as it is: no choice of yours
        else
            kept[which] = to
        end
    end
    if on and buff.group then
        for _, other in ipairs(ALL) do
            if other.group == buff.group and other.key ~= key then
                set(other.key, false)
            end
        end
    end
    set(key, on and true or false)
    ns.cdb.worldBuffs = next(kept) ~= nil and kept or nil
    ns:Fire("CHOICE_CHANGED")
    return true
end

-- back to what you have - in one section ("world" | "natural"), or in both
function Buffs.Clear(section)
    if type(ns.cdb) ~= "table" then
        return
    end
    local kept = {}
    if section then
        for key, choice in pairs(Buffs.Choices()) do
            if BY_KEY[key].section ~= section then
                kept[key] = choice
            end
        end
    end
    ns.cdb.worldBuffs = next(kept) ~= nil and kept or nil
    ns:Fire("CHOICE_CHANGED")
end

-- a full group's buffs: every natural buff on you that your level can have, ticked (the enemy's debuffs
-- are not a group's buffs: they stay as they are)
function Buffs.SetAll()
    if type(ns.cdb) ~= "table" then
        return
    end
    local have = Buffs.On()
    local kept = {}
    for key, choice in pairs(Buffs.Choices()) do
        kept[key] = choice
    end
    for _, buff in ipairs(Buffs.NATURAL) do
        if not buff.enemy and Buffs.Available(buff) then
            kept[buff.key] = (not have[buff.key]) and true or nil
        end
    end
    ns.cdb.worldBuffs = next(kept) ~= nil and kept or nil
    ns:Fire("CHOICE_CHANGED")
end

-- a buff by its key, or by a part of its short or full name
function Buffs.Find(word)
    word = string.lower(tostring(word or ""))
    if word == "" then
        return nil
    end
    if BY_KEY[word] then
        return BY_KEY[word]
    end
    for _, buff in ipairs(ALL) do
        if string.find(string.lower(buff.short), word, 1, true) or string.find(string.lower(buff.name), word, 1, true) then
            return buff
        end
    end
    for _, buff in ipairs(ALL) do
        for _, aura in ipairs(buff.auras or {}) do
            if string.find(string.lower(aura), word, 1, true) then
                return buff
            end
        end
    end
    return nil
end

-- the ones that are on you now: { [key] = true } (by the buff's name)
function Buffs.On()
    local names = ns.Consumes and ns.Consumes.Buffs() or {}
    local on = {}
    for _, buff in ipairs(ALL) do
        if not buff.enemy then
            if names[string.lower(buff.name)] then
                on[buff.key] = true
            end
            for _, aura in ipairs(buff.auras or {}) do
                if names[string.lower(aura)] then
                    on[buff.key] = true
                end
            end
        end
    end
    return on
end

-- do you stand in a raid instance (where the game itself has taken the world buffs out of your numbers)
function Buffs.InRaid()
    if type(_G.IsInInstance) ~= "function" then
        return false
    end
    local ok, inside, kind = pcall(_G.IsInInstance)
    if not ok or ns.AnySecret(inside, kind) then
        return false
    end
    return inside == true and kind == "raid"
end

------------------------------------------------------------------------
-- Into the number
------------------------------------------------------------------------
-- context = { rates, talents, against, raid (the target is a raid or a boss of one) }
-- -> { rows = { { key, short, name, picked, on, sign (+1 added, -1 taken out, 0 as the sheet has it), from,
--      partly (a per cent of a stat the sheet did not tell) } }, outputs (Worth.Outputs' - nil: nothing
--      changes), damage (per cent more damage), counted, removed, raid }
function Buffs.Adjust(context)
    local picked, on, inRaid, choices = Buffs.Picked(), Buffs.On(), Buffs.InRaid(), Buffs.Choices()
    local out = { rows = {}, damage = 0, counted = 0, removed = 0, raid = context.raid and true or false }
    local flat, percent, any = {}, {}, false
    for _, buff in ipairs(ALL) do
        if not buff.enemy and (picked[buff.key] or on[buff.key]) then
            -- a natural buff knows no raid: it is in your sheet in there, and it counts in there
            local natural = buff.section == "natural"
            local inSheet = on[buff.key] == true and (natural or not inRaid)
            -- counted (ticked: as you have it, or as you chose) and not against a raid: in the number; in the
            -- sheet already: taken out of what is added - so a buff on you that you unticked comes off
            local sign = ((picked[buff.key] and (natural or not out.raid)) and 1 or 0) - (inSheet and 1 or 0)
            local known = Buffs.Known(buff)
            local unread = sign ~= 0 and not known.effects -- (neither the game nor Classic tells what it gives)
            if unread then
                sign = 0
            end
            local row = { key = buff.key, short = buff.short, name = buff.name, picked = picked[buff.key] or false, on = on[buff.key] or false,
                sign = sign, from = known.from, effects = known.effects, -- (effects: what it was read as, for the report)
                section = buff.section, level = known.level, unread = unread or nil,
                text = known.from ~= "game" and known.text or nil, -- (words the game gave that were not understood: for the report)
                chosen = choices[buff.key] } -- true / false: your choice against what is so; nil: as you have it
            if sign ~= 0 then
                any = true
                local effects = known.effects
                for key, amount in pairs(effects.flat) do
                    flat[key] = (flat[key] or 0) + sign * amount
                end
                for key, amount in pairs(effects.percent) do
                    percent[key] = (percent[key] or 0) + sign * amount
                end
                for stat, share in pairs(effects.of) do
                    -- a per cent of a stat: of what the sheet shows - which holds the buff where it is taken out
                    local have = ns.Number(_G.UnitStat, "player", STAT_INDEX[stat])
                    if have then
                        flat[stat] = (flat[stat] or 0) + (sign > 0 and have * share / 100 or -have * share / (100 + share))
                    else
                        row.partly = true
                    end
                end
                if (effects.damage or 0) ~= 0 then
                    out.damage = out.damage + (sign > 0 and effects.damage or -100 * effects.damage / (100 + effects.damage))
                end
                out.counted = out.counted + (sign > 0 and 1 or 0)
                out.removed = out.removed + (sign < 0 and 1 or 0)
            end
            out.rows[#out.rows + 1] = row
        end
    end
    if any then
        out.outputs = ns.Worth.Outputs({ flat = flat, rating = {}, textPercent = percent, enchantPercent = {} },
            context.rates, context.talents, false, context.against)
    end
    return out
end

-- What a mark that BUILDS, or is up for only a share of the fight, gives over the fight: its words (one
-- application) times its applications, times the share of the fight it is up. (buff.stacks / .oneAtMost /
-- .uptime; only what the target TAKES more of is scaled.)
function Buffs.Built(buff, effects)
    if not effects or not (buff.stacks or buff.uptime) or type(effects.taken) ~= "table" then
        return effects
    end
    local copy = {}
    for key, value in pairs(effects) do
        copy[key] = value
    end
    copy.taken = {}
    for school, share in pairs(effects.taken) do
        local times = (buff.stacks and share <= (buff.oneAtMost or 0)) and buff.stacks or 1
        copy.taken[school] = share * times * (buff.uptime or 1)
    end
    return copy
end

-- The debuffs ticked for the enemy: { armor = points off its armor, resist = { [school | "all"] = points
-- off }, taken = { [school | "all"] = per cent more }, rows = { { key, short, name, from, effects, unread } } }
function Buffs.Enemy()
    local picked = Buffs.Picked()
    local out = { armor = 0, resist = {}, taken = {}, mana = 0, rap = 0, rows = {} }
    local shared = {}
    for _, buff in ipairs(Buffs.NATURAL) do
        if buff.enemy and picked[buff.key] then
            local known = Buffs.Known(buff)
            local effects = Buffs.Built(buff, known.effects)
            if effects then
                local armor = effects.armor or 0
                if buff.shares then
                    -- (the larger of the ones that share: what this one adds over the one counted so far)
                    armor, shared[buff.shares] = math.max(0, armor - (shared[buff.shares] or 0)), math.max(armor, shared[buff.shares] or 0)
                end
                out.armor = out.armor + armor
                for school, points in pairs(effects.resist or {}) do
                    out.resist[school] = (out.resist[school] or 0) + points
                end
                for school, share in pairs(effects.taken or {}) do
                    out.taken[school] = (out.taken[school] or 0) + share
                end
                out.mana = math.max(out.mana, effects.mana or 0) -- (one judgement pays at a time: the larger)
                out.rap = out.rap + (effects.rap or 0)
            end
            out.rows[#out.rows + 1] = { key = buff.key, short = buff.short, name = buff.name, from = known.from, effects = effects,
                level = known.level, unread = (not effects) or nil, text = known.from ~= "game" and known.text or nil }
        end
    end
    return out
end
