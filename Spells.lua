-- Spells: what your abilities do, read from their own words - the abilities the model (Model.lua) uses.
--
-- Read from the client for YOUR character, so a spell that is new or changed on Forever counts by what
-- it says (wow-ui-source forever, Blizzard_APIDocumentationGenerated: SpellBookDocumentation,
-- SpellDocumentation, TooltipInfoDocumentation):
--   * the spellbook: C_SpellBook.GetNumSpellBookSkillLines / GetSpellBookSkillLineInfo /
--     GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player) - the spells that are not passive and
--     not the other spec's;
--   * what a spell does: C_Spell.GetSpellDescription - "causing 20 to 22 Frost damage", "Heals ... for
--     47 to 58", "... and 12 Fire damage over 12 sec", "Instantly strike for 150% weapon damage". The
--     reading is AKForeverTooltip's (its Spell.Amounts, copied here so this addon stands alone; a fix in
--     one belongs in the other);
--   * how long a cast takes: C_Spell.GetSpellInfo(id).castTime; its cooldown: the tooltip's own
--     "6 sec cooldown" (C_TooltipInfo.GetSpellByID); what it costs: C_Spell.GetSpellPowerCost.
-- The words leave out what your gear adds: the model adds it.
--
-- Not every spell with a number is something to press on a boss. LEFT OUT, each with its reason
-- ('/ll model' lists them): what hits everything around, a totem's or a pet's damage, what answers a
-- hit you take, a number the words do not give. Never a guess.
-- (Two that ARE pressed on one enemy, Spells.OfTotem: a fire totem whose words give its pace - Magma
-- Totem - and Fire Nova, which bursts from the fire totem that stands.)
--
-- Two effects that are not abilities are read too: Windfury Weapon's extra attacks (the imbue's words)
-- and Flurry (the talent's words).
local _, ns = ...

local Spells = {}
ns.Spells = Spells
Spells.stats = { reads = 0, spells = 0, empty = 0 }
Spells.COST_RETRY = 30 -- seconds until a list read with a cost untold is read again

local function number(text)
    return tonumber((string.gsub(text or "", ",", "")))
end

------------------------------------------------------------------------
-- The words (plain strings in, plain tables out)
------------------------------------------------------------------------
local SCHOOL_WORDS = { holy = true, fire = true, nature = true, frost = true, shadow = true, arcane = true, physical = true }

-- after an amount, how many times it lands and for how long: "each second for 3 sec", "every 2 sec for
-- 10 sec", "every 1 sec. Lasts 5 sec" -> times, seconds
-- (before: the words ahead of the amount, lower case - a totem's "for 20 sec that causes 73 Fire damage
-- to creatures within 8 yards every 2 seconds" names its length there, in the same sentence)
local function ticks(after, before)
    -- the pace is this amount's only where no other amount stands between: in "50 to 150 damage and deals
    -- an additional 13 damage every 1 sec for 10 sec" it is the 13's
    local gap = string.match(after, "^([^%.]-)each second") or string.match(after, "^([^%.]-)every ")
    if gap and string.find(string.lower(gap), "damage", 1, true) then
        return 1, nil
    end
    local duration = string.match(after, "^[^%.]-each second for (%d+) sec")
    if duration then
        return tonumber(duration), tonumber(duration)
    end
    local every, rest = string.match(after, "^[^%.]-every (%d+) sec(.*)$")
    if not every then
        rest = string.match(after, "^[^%.]-every second(.*)$")
        every = rest and "1"
    end
    if every then
        local lasts = string.match(rest, "^[^%d]-for (%d+) sec") or string.match(rest, "^[^%d]-[Ll]asts (%d+) sec")
        if not lasts and type(before) == "string" then
            lasts = string.match(before, "for (%d+) sec[^%.]*$")
        end
        if lasts and tonumber(every) > 0 then
            return tonumber(lasts) / tonumber(every), tonumber(lasts)
        end
    end
    return 1, nil
end

local DRAIN_WORDS = { "transfer", "drain", "steal", "siphon", "leech", "from the target", "from your target", "from an enemy" }

-- What a spell's words promise: { damage = { flat, over, duration, school }, heal = { flat, over,
-- duration }, weapon = share of a swing, ranged = true } - nil when they promise no amount.
--   * an amount is a number or "a to b" (the middle) followed by "<school> damage" / "damage" (damage -
--     unless its clause speaks of healing), or after "for" / "of" in a clause that speaks of healing
--     (a heal), or after "another" / "additional" (more of what came before), or "health" taken from
--     the target (damage);
--   * an amount "over N sec", or landing in ticks, is over time;
--   * "150% weapon damage", "weapon damage plus 160" and "68 damage in addition to your normal weapon
--     damage" are a strike off your weapon;
--   * percentages, seconds, yards and what a clause absorbs are no amounts.
function Spells.Parse(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local found, previous, from = {}, nil, 1
    local position = 1
    while true do
        local s, e, low, high = string.find(text, "(%d[%d,]*) to (%d[%d,]*)", position)
        local s1, e1, single = string.find(text, "(%d[%d,]*)", position)
        if not s1 then
            break
        end
        local amount
        if s and s == s1 then
            amount = (number(low) + number(high)) / 2
        else
            s, e, amount = s1, e1, number(single)
        end
        local before = string.lower(string.sub(text, from, s - 1))
        local after = string.sub(text, e + 1, e + 80)
        local afterLower = string.lower(after)
        local kind
        local schoolWord = string.match(afterLower, "^%s+(%a+)%s+damage")
        local damageWords = string.match(afterLower, "^%s+%a+%s+damage") or string.match(afterLower, "^%s+damage")
        local drained = false
        if not damageWords and string.match(afterLower, "^%s+health") then
            local clause = before .. (string.match(afterLower, "^[^%.]*") or "")
            for _, word in ipairs(DRAIN_WORDS) do
                if string.find(clause, word, 1, true) then
                    drained = true
                end
            end
            if drained then
                damageWords = string.match(afterLower, "^%s+health")
            end
        end
        local healClause = string.find((string.gsub(before, "health", "")), "heal", 1, true)
        if string.find(before, "absorb", 1, true) then
            kind = nil
        elseif damageWords then
            kind = (healClause and not drained) and "heal" or "damage"
        elseif healClause and (string.match(before, "for%s*$") or string.match(before, "of%s*$")) then
            kind = "heal"
        elseif previous and (string.match(before, "another%s*$") or string.match(before, "additional%s*$")) then
            kind = previous
        end
        if kind and (string.match(after, "^%%") or string.match(afterLower, "^%s*sec") or string.match(afterLower, "^%s*yard")
            or string.match(afterLower, "^%s*min") or string.match(afterLower, "^%s*hour")) then
            kind = nil
        end
        -- "weapon damage plus 160": the strike's own extra, counted with the strike below
        if string.match(before, "weapon damage plus%s*$") then
            kind = nil
        end
        if kind and amount then
            local stop = e + (damageWords and #damageWords or 0)
            local rest = string.sub(text, stop + 1, stop + 80)
            local times, seconds = ticks(rest, before)
            local over = string.match(string.lower(rest), "^%s*over (%d+) sec")
            local entry = found[kind] or { flat = 0, over = 0 }
            found[kind] = entry
            -- "causing 3200 Shadow damage after 1 min": it lands once, that much later (Bane of Doom)
            local wait, unit = string.match(string.lower(rest), "^%s*after (%d+) (%a+)")
            if kind == "damage" and wait and (unit == "min" or unit == "sec") then
                entry.delay = tonumber(wait) * (unit == "min" and 60 or 1)
            end
            if times > 1 or over then
                entry.over = entry.over + amount * times
                entry.duration = math.max(entry.duration or 0, seconds or tonumber(over) or 0)
            else
                entry.flat = entry.flat + amount
            end
            if kind == "damage" and not entry.school and SCHOOL_WORDS[schoolWord or ""] then
                entry.school = schoolWord
            end
            if kind == "damage" and drained then
                entry.drained = true -- health taken from the target: its words name no school
            end
            previous = kind
            from = stop + 1
        end
        position = e + 1
    end
    local lower = string.lower(text)
    local share = tonumber(string.match(lower, "(%d+)%% weapon damage") or string.match(lower, "(%d+)%% of weapon damage")
        or string.match(lower, "(%d+)%% of your weapon damage"))
    local plus = number(string.match(lower, "weapon damage plus (%d[%d,]*)"))
    if not share and not plus then
        -- a cat's strike names no weapon - its claws are one: "causing 200% damage plus 80 to the target"
        -- (Shred, Ravage), "for 140% normal damage plus 115" (Claw)
        local of, more = string.match(lower, "(%d+)%% damage plus (%d[%d,]*)")
        if not of then
            of, more = string.match(lower, "(%d+)%% normal damage plus (%d[%d,]*)")
        end
        share, plus = tonumber(of), number(more)
    end
    -- "causes 68 damage in addition to your normal weapon damage": the swing, and the amount read above
    local beside = string.find(lower, "in addition to your normal weapon damage", 1, true) or string.find(lower, "in addition to weapon damage", 1, true)
    if share or plus or beside then
        found.weapon = (share or 100) / 100
        found.weaponPlus = plus
        found.ranged = string.find(lower, "ranged", 1, true) ~= nil or string.find(lower, " shot", 1, true) ~= nil or nil
    end
    if found.damage and found.damage.duration == 0 then
        found.damage.duration = nil
    end
    if found.heal and found.heal.duration == 0 then
        found.heal.duration = nil
    end
    if not found.damage and not found.heal and not found.weapon then
        return nil
    end
    return found
end

-- a warlock's Banes (Classic's names beside Forever's): one of them on an enemy at a time
Spells.BANES = { ["Bane of Agony"] = true, ["Bane of Doom"] = true, ["Curse of Agony"] = true, ["Curse of Doom"] = true }
-- from so many seconds on, a hit that comes "after" is one that lands at the end of a long wait
Spells.DELAY_FROM = 15

-- Life Tap's words: "Converts 300 Health into 300 Mana for you. Spirit increases the amount converted."
-- -> { health, mana, spirit = true (its last sentence: a point of Spirit is a point more) } - nil for
-- any other spell.
function Spells.LifeTap(text)
    if type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    local health, mana = string.match(lower, "converts (%d[%d,]*) health into (%d[%d,]*) mana")
    health, mana = number(health), number(mana)
    if not health or not mana or mana <= 0 then
        return nil
    end
    return { health = health, mana = mana, spirit = string.find(lower, "spirit increases", 1, true) and true or nil }
end

-- why a spell with a number is not something to press on one boss; nil when it is
local SKIP = {
    { "totem", "a totem's" },
    { "your pet", "a pet's" }, { "pet's", "a pet's" },
    { "attackers", "it answers a hit you take" }, { "when struck", "it answers a hit you take" },
    { "the attacker", "it answers a hit you take" }, { "hits the caster", "it answers a hit you take" },
    { "attacks you", "it answers a hit you take" }, { "strikes you", "it answers a hit you take" },
    { "all enemies", "it hits everything around" }, { "enemies within", "it hits everything around" },
    { "nearby enemies", "it hits everything around" }, { "all targets", "it hits everything around" },
    { "trap", "a trap" },
}
function Spells.Skip(text)
    local lower = string.lower(text or "")
    for _, rule in ipairs(SKIP) do
        if string.find(lower, rule[1], 1, true) then
            return rule[2]
        end
    end
    return nil
end

-- Is "it hits everything around" the ONLY reason its words give to leave a spell out? A trap that explodes on
-- all enemies is still a trap, a totem that does is a totem's: neither is a spell to press in a crowd
-- (the planted-bug check of 2026-12-31 found the trap).
function Spells.OnlyAround(text)
    local lower = string.lower(text or "")
    local around = false
    for _, rule in ipairs(SKIP) do
        if string.find(lower, rule[1], 1, true) then
            if rule[2] ~= "it hits everything around" then
                return false
            end
            around = true
        end
    end
    return around
end

-- A SHAMAN'S FIRE ON ONE ENEMY (field report 2026-12-26: the best set's DPS read far under what
-- enhancement shamans do; in the open-source WoWSims Forever sim a ninth of a raid shaman's damage is
-- Magma Totem and Fire Nova). Two spells whose words Spells.Skip would leave out are pressed all the same:
--   "totem": a totem its words give a pace for - "for 20 sec that causes 73 Fire damage to creatures
--            within 8 yards every 2 seconds" - lands that as long as it stands, set again as it runs out;
--   "nova":  "Instantly inflicts 232 to 259 fire damage to enemies within 10 yd of your active Fire totem."
-- Both hit an area (ability.area: a third of the spell power - Model.AREA_SHARE). A totem whose words
-- give no pace (Searing Totem "repeatedly attacks") stays out: never a guess. damage = Spells.Parse's.
Spells.TOTEM_GCD = 1 -- seconds: a totem's global cooldown (the game's files; Classic's too)
function Spells.OfTotem(text, damage)
    local lower = string.lower(type(text) == "string" and text or "")
    if type(damage) ~= "table" then
        return nil
    end
    if string.find(lower, "^summons an? [%a' ]-totem") and (damage.over or 0) > 0 and (damage.duration or 0) > 0 then
        return "totem"
    end
    if string.find(lower, "your active fire totem", 1, true) and (damage.flat or 0) > 0 then
        return "nova"
    end
    return nil
end

-- What a spell tooltip's own lines say: { cooldown, cast, instant, channel } - lines = { "left", ... }
function Spells.Facts(lines)
    local facts = {}
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        if type(line) == "string" then
            local value, unit = string.match(line, "(%d+%.?%d*) (%a+) cooldown")
            value = tonumber(value)
            if value and not facts.cooldown then
                facts.cooldown = (unit == "min" and value * 60) or (unit == "hour" and value * 3600) or (unit == "sec" and value) or nil
            end
            local cast = tonumber(string.match(line, "^%s*(%d+%.?%d*) sec cast"))
            if cast and cast > 0 then
                facts.cast = facts.cast or cast
            end
            if line == "Instant" or line == "Instant cast" then
                facts.instant = true
            end
            if line == "Channeled" or line == "Channeled (Interruptible)" then
                facts.channel = true
            end
        end
    end
    return facts
end

local WORD_NUMBERS = { one = 1, two = 2, three = 3, four = 4, an = 1, a = 1 }

-- Windfury Weapon's words: "Each hit has a 20% chance of dealing additional damage equal to two extra
-- attacks with 333 extra attack power." -> { chance, attacks, ap }; nil when a number is missing.
-- Windfury TOTEM's read the same: "Each main hand hit has a 20% chance of granting the attacker 1 extra
-- attack with 315 extra melee attack power."
function Spells.Windfury(text)
    local lower = string.lower(type(text) == "string" and text or "")
    local chance = tonumber(string.match(lower, "(%d+)%% chance"))
    local count = string.match(lower, "(%w+) extra attacks?")
    local attacks = tonumber(count) or WORD_NUMBERS[count or ""]
    local ap = number(string.match(lower, "(%d[%d,]*) extra attack power") or string.match(lower, "(%d[%d,]*) extra melee attack power"))
    if not chance or not attacks or not ap then
        return nil
    end
    return { chance = chance, attacks = attacks, ap = ap }
end

-- Flurry's words: "Increases your attack speed by 30% for your next 3 swings after dealing a critical
-- strike." -> { haste, swings }
function Spells.Flurry(text)
    local lower = string.lower(type(text) == "string" and text or "")
    local haste, swings = string.match(lower, "attack speed by (%d+)%% for your next (%d+) swings")
    if not haste or not string.find(lower, "critical", 1, true) then
        return nil
    end
    return { haste = tonumber(haste), swings = tonumber(swings) }
end

-- A HEAL THAT LANDS ON SEVERAL PLAYERS (the user, 2026-12-30: "Add Raid healing"; the logs of that day:
-- Chain Heal is 68% of a restoration shaman's healing, Prayer of Healing a tenth of a priest's, Wild Growth
-- a sixth of a druid's). Its words say how many: -> { targets, falloff (per cent less a jump) }
--   "... Each jump reduces the effectiveness of the heal by 50%. Heals 3 total targets."   3, 50
--   "Heals up to 5 friendly party or raid members within 15 yards ..."                     5, 0
--   "... jumps to a raid member within 20 yards. Jumps up to 5 times ..."                  6, 0
--   "A powerful prayer heals party members within 30 yards for 997 to 1054."               a party (5), 0
-- Nil for a heal on one player and for any other words: never a guess. (Classic's wordings, and later
-- expansions' for the Forever-only spells: what Forever's own say is read as it comes.)
Spells.PARTY = 5
function Spells.Many(text)
    local lower = string.lower(type(text) == "string" and text or "")
    if not string.find(lower, "heal", 1, true) then
        return nil
    end
    local targets = tonumber((string.match(lower, "(%d+) total targets")))
        or tonumber((string.match(lower, "up to (%d+) [%a ]-members"))) or tonumber((string.match(lower, "up to (%d+) [%a ]-targets")))
        or tonumber((string.match(lower, "up to (%d+) [%a ]-allies"))) or tonumber((string.match(lower, "up to (%d+) [%a ]-players")))
    if not targets then
        local jumps = tonumber((string.match(lower, "jumps? up to (%d+) times")))
        targets = jumps and jumps + 1 or nil
    end
    if not targets and (string.match(lower, "heals? [%a ]-party members") or string.match(lower, "heals? [%a ]-group members")
        or string.match(lower, "heals? [%a ]-raid members")) then
        targets = Spells.PARTY
    end
    if not targets or targets < 2 then
        return nil
    end
    return { targets = targets, falloff = tonumber((string.match(lower, "each jump reduces the effectiveness of the heal by (%d+)%%"))) or 0 }
end

-- A SPELL OR STRIKE THAT LANDS ON SEVERAL ENEMIES (the weekly logs round of 2026-12-31: on four raid bosses 10
-- to 46% of a spec's logged damage lands on other enemies than the one most hit; the user, that day: "Add
-- Enemies in reach"). Its words say how many: -> { targets, falloff (per cent less a jump), counted }
--   "... Each jump reduces the damage by 30%. Affects 3 total targets."       3, 30, counted
--   "... hitting up to 3 targets ..." / "attack up to 4 enemies within 8 yards"  3 / 4, 0, counted
--   "... to the target and his nearest ally."                                  2, 0, counted
--   "... to all targets within 10 yards." / "all nearby enemies" / "the target area"   everything in reach
--     (Spells.ALL_IN_REACH), 0, not counted
-- Counted words hit the enemy you fight: such a spell is pressed on one enemy too. What hits everything
-- around, with no count, is pressed only where more than one enemy is in reach (Spells.For). Nil for a spell
-- on one enemy, for what does no damage, and for any other words: never a guess. (Classic's wordings; what
-- Forever's own say is read as it comes.) A damage over time cast on each enemy in turn is NOT this.
Spells.ALL_IN_REACH = 99
Spells.AROUND = { "all enemies", "enemies within", "nearby enemies", "all targets", "targets within", "creatures within",
    "target area", "area of effect", "enter the area" }
function Spells.Several(text)
    local lower = string.lower(type(text) == "string" and text or "")
    if not (string.find(lower, "damage", 1, true) or string.find(lower, "attack", 1, true)) then
        return nil
    end
    local targets = tonumber((string.match(lower, "(%d+) total targets")))
        or tonumber((string.match(lower, "up to (%d+) [%a ]-targets"))) or tonumber((string.match(lower, "up to (%d+) [%a ]-enemies")))
        or tonumber((string.match(lower, "(%d+) nearby enemies"))) or tonumber((string.match(lower, "(%d+) nearby targets")))
        or tonumber((string.match(lower, "hitting (%d+) targets")))
    if not targets then
        local jumps = tonumber((string.match(lower, "jumps? up to (%d+) times")))
        targets = jumps and jumps + 1 or nil
    end
    if not targets and (string.find(lower, "nearest ally", 1, true) or string.find(lower, "an additional nearby", 1, true)) then
        targets = 2
    end
    if targets then
        if targets < 2 then
            return nil
        end
        return { targets = targets, counted = true, falloff = tonumber((string.match(lower, "each jump reduces the damage by (%d+)%%"))) or 0 }
    end
    for _, words in ipairs(Spells.AROUND) do
        if string.find(lower, words, 1, true) then
            return { targets = Spells.ALL_IN_REACH, falloff = 0 }
        end
    end
    return nil
end

-- ELEMENTAL DEVASTATION's words (Classic's; the logs of 2026-12-30 show its buff on every top enhancement
-- shaman, up 44% of the fight): "Your offensive spell crits will increase your chance to get a critical
-- strike with melee attacks by 9% for 10 sec." -> { crit, lasts }. Nil for a crit that is always on (the
-- sheet has that one) and for any other words: never a guess.
function Spells.Devastation(text)
    local lower = string.lower(type(text) == "string" and text or "")
    local spell = string.find(lower, "spell", 1, true)
    local crit, lasts = string.match(lower, "critical strike with melee attacks by ([%d%.]+)%% for (%d+) sec")
    if not spell or not crit or not string.find(lower, "crit", 1, true) or spell > string.find(lower, "critical strike with melee attacks", 1, true) then
        return nil
    end
    return { crit = tonumber(crit), lasts = tonumber(lasts) }
end

-- the names in "a, b, or c" / "a, b and c", lower case: { [name] = true }
local function listed(list)
    local names = {}
    list = string.gsub(string.gsub(list, ",? and ", ","), ",? or ", ",")
    for name in string.gmatch(list, "[^,]+") do
        name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
        if name ~= "" then
            names[name] = true
        end
    end
    return names
end

-- MAELSTROM WEAPON (the user, 2026-12-25: "i'm not seeing ll model maelstrom weapon and lightning bolt").
-- The talent's words: "... when you deal damage with a melee attack, you have a 50% chance (based on
-- weapon speed) to reduce the cast time and Mana cost of your next Lightning Bolt spell by 20% and to
-- increase its damage by 15%. Stacks up to 5 times. Lasts 30 sec."
--   -> { chance, spell = "lightning bolt", per = 20, damage = 15, stacks = 5, ppm }
-- The chance is the client's sum for the weapon in your main hand: its speed x a rate a minute / 60. So
-- with that weapon's speed (`speed`) the rate a minute is chance x 60 / (100 x speed) - `ppm`, the same
-- for every weapon; without the speed there is no rate, and never a guess. Nil for any other words.
-- (How it works on Forever is the open-source WoWSims Forever engine's reading of combat logs: a stack
-- from any melee hit that lands, Windfury Weapon's extra attacks too, at the rate a minute; the bolt
-- takes all the stacks and keeps their bonus - its evidence notes EV-0009, EV-0180, EV-0264.)
function Spells.Maelstrom(text, speed)
    local lower = string.lower(type(text) == "string" and text or "")
    local chance = tonumber((string.match(lower, "([%d%.]+)%% chance %(based on weapon speed%)")))
    local spell, per = string.match(lower, "cast time and mana cost of your next (.-) spells? by ([%d%.]+)%%")
    per = tonumber(per)
    if not chance or chance <= 0 or not spell or not per or per <= 0 then
        return nil
    end
    local read = { chance = chance, spell = spell, per = per,
        damage = tonumber((string.match(lower, "increase its damage by ([%d%.]+)%%"))) or 0,
        stacks = tonumber((string.match(lower, "stacks up to (%d+) times"))) or 1 }
    if type(speed) == "number" and speed > 0 then
        read.ppm = chance * 60 / (100 * speed)
    end
    return read
end

-- A CHARGE ON THE TARGET (the user, 2026-12-25: "is it getting the stormstrike buff on lightning
-- damage?"). Stormstrike's words on Forever: "... and increase the damage you deal to the target with
-- your next Lightning Bolt, Chain Lightning, or Earth Shock spell by 20% for 12 sec."
--   -> { spells = { ["lightning bolt"] = true, ... }, percent = 20 } - nil for any other words.
-- One charge a strike: the next of those spells to land has it (WoWSims Forever, sim/shaman/stormstrike.go).
function Spells.Next(text)
    local lower = string.lower(type(text) == "string" and text or "")
    local spells, percent = string.match(lower, "increase the damage you deal to the target with your next (.-) spells? by ([%d%.]+)%%")
    percent = tonumber(percent)
    if not spells or not percent or percent <= 0 then
        return nil
    end
    return { spells = listed(spells), percent = percent }
end

------------------------------------------------------------------------
-- STEALTH, COMBO POINTS AND FINISHING MOVES (the user, 2026-12-27: "does it account for stuff like starters
-- out of stealth for rogues and druids and can that be in the rotation" / "and premeditation and stuff").
-- Until then an Ambush was a strike like any other, pressed for as long as there was energy, and a
-- finishing move's five lines were read as five amounts added up.
------------------------------------------------------------------------
-- A finishing move's words at FIVE POINTS (the model takes every finisher to be used at five):
--   "Finishing move that causes damage per combo point ...: ... 5 points: 1005-1125 damage"  -> { flat = 1065 }
--   "... 5 points: 551 damage over 16 secs" / "5 points: 1,071 damage over 12 sec."           -> { over, duration }
--   "Finishing move that increases melee attack speed by 30%. ... 5 points: 21 seconds"      -> { haste = 30, lasts = 21 }
--   "... 5 points: 1700 armor"                                                               -> { flat = 0, over = 0 }: no damage of yours
-- Nil: no finishing move, or one without a five-point line.
function Spells.Finisher(text)
    if type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    if not string.find(lower, "^%s*finishing move") then
        return nil
    end
    local line = string.match(lower, "5 points%s*:%s*([^\r\n]*)")
    if not line then
        return nil
    end
    local read = { flat = 0, over = 0 }
    local amount, seconds = string.match(line, "^(%d[%d,]*) damage over (%d+) sec")
    local low, high = string.match(line, "^(%d[%d,]*)%s*%-%s*(%d[%d,]*) damage")
    if not low then
        low, high = string.match(line, "^(%d[%d,]*) to (%d[%d,]*) damage")
    end
    local single = string.match(line, "^(%d[%d,]*) damage")
    if amount then
        read.over, read.duration = number(amount), tonumber(seconds)
    elseif low then
        read.flat = (number(low) + number(high)) / 2
    elseif single then
        read.flat = number(single)
    end
    local haste = tonumber((string.match(lower, "attack speed by (%d+)%%")))
    local lasts = tonumber((string.match(line, "^([%d%.]+) sec")))
    if haste and lasts and lasts > 0 then
        read.haste, read.lasts = haste, lasts
    end
    return read
end

-- The combo points an ability awards: "Awards 1 combo point." / "Awards 2 combo points." / "Adds 2 Combo
-- Points to your target" (Premeditation). Nil: none - a finishing move spends them.
function Spells.Points(text)
    if type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    if string.find(lower, "^%s*finishing move") then
        return nil
    end
    local points = tonumber((string.match(lower, "awards (%d+) combo point"))) or tonumber((string.match(lower, "adds (%d+) combo point")))
    return points and points > 0 and points or nil
end

-- Is it pressed from stealth alone ("Must be stealthed", a cat's "Must be prowling")? Then it is an
-- OPENER: once a fight, and only one of them - you leave stealth with the first.
function Spells.Opener(text)
    local lower = string.lower(type(text) == "string" and text or "")
    return string.find(lower, "must be stealthed", 1, true) ~= nil or string.find(lower, "must be prowling", 1, true) ~= nil
        or string.find(lower, "requires stealth", 1, true) ~= nil
end
-- Premeditation's words say nothing of stealth and the game's files make it stealth-only: by name. It
-- breaks no stealth, so it goes WITH the opener.
Spells.WITH_OPENER = { ["Premeditation"] = true }

-- ATTACK POWER'S SHARE IN A FINISHER at five points, AND IN A BLEED. The tooltip's lines are the base alone
-- ("increased by Attack Power" is all they say), so the share is the open-source WoWSims Forever engine's,
-- each fitted to combat logs:
--   Eviscerate      0.029 x 1.113 a point, on the hit                 (sim/rogue/eviscerate.go, evidence EV-0086)
--   Rupture         0.03 x 1.175 a tick at five points, eight ticks   (sim/rogue/rupture.go, EV-0086)
--   Garrote         0.0291 x 1.185 a tick, six ticks                  (sim/rogue/garrote.go, EV-0086)
--   Ferocious Bite  0.037 a point, on the hit                         (evidence EV-0036)
--   Rip             0.0114 a tick a point up to FOUR, six ticks       (sim/druid/rip.go, EV-0210)
--   Rake            0.065 on the hit and on each of three ticks       (EV-0036)
--   Pounce          0.025 a tick of its bleed, six ticks              (EV-0036)
-- A finisher that is not here takes none, and '/ll model' says so (ability.noShare): never a guess.
Spells.AP_SHARE = {
    ["eviscerate"] = { flat = 5 * 0.029 * 1.113 },
    ["rupture"] = { over = 8 * 0.03 * 1.175 },
    ["garrote"] = { over = 6 * 0.0291 * 1.185 },
    ["ferocious bite"] = { flat = 5 * 0.037 },
    ["rip"] = { over = 6 * 4 * 0.0114 },
    ["rake"] = { flat = 0.065, over = 3 * 0.065 },
    ["pounce"] = { over = 6 * 0.025 },
}

-- The talents that feed the points, where their words are plain (talentTexts: the words of the talents bought):
--   { relentless = { chance (a point), energy }, ruthless = per cent, sealFate = per cent,
--     initiative = { chance, names = { [an opener's name, lower case] = true } } } - nil when none is there.
--   "Your finishing moves have a 20% chance per Combo Point to restore 25 Energy."             (Relentless Strikes)
--   "Gives your finishing moves a 60% chance to add a Combo Point to your target."             (Ruthlessness)
--   "Your critical strikes from abilities that add Combo Points have a 100% chance to add an additional Combo Point."  (Seal Fate)
--   "Gives you a 75% chance to add an additional combo point to your target when using your Ambush, Garrote, or
--    Cheap Shot ability."                                                                      (Initiative)
function Spells.Combo(talentTexts)
    local combo, any = {}, false
    for _, text in ipairs(type(talentTexts) == "table" and talentTexts or {}) do
        local lower = string.lower(type(text) == "string" and text or "")
        local chance, energy = string.match(lower, "finishing moves have an? ([%d%.]+)%% chance per combo point to restore (%d+) energy")
        if chance and not combo.relentless then
            combo.relentless, any = { chance = tonumber(chance), energy = tonumber(energy) }, true
        end
        local ruthless = tonumber((string.match(lower, "finishing moves an? ([%d%.]+)%% chance to add a combo point")))
        if ruthless and not combo.ruthless then
            combo.ruthless, any = ruthless, true
        end
        -- (a cat's talent says "from Cat Form abilities that add combo points": Classic's wording - WoWSims Forever
        -- reads the same rule off Forever's Blood Frenzy, sim/druid/talents_feral_combat.go)
        local seal = tonumber((string.match(lower, "critical strikes from [%a ]-abilities that add combo points have an? ([%d%.]+)%% chance to add an additional combo point")))
        if seal and not combo.sealFate then
            combo.sealFate, any = seal, true
        end
        local more, names = string.match(lower, "([%d%.]+)%% chance to add an additional combo point to your target when using your (.-) abilit")
        if more and not combo.initiative then
            combo.initiative, any = { chance = tonumber(more), names = listed(names) }, true
        end
    end
    return any and combo or nil
end

-- The effects that are no abilities: { windfury = { chance, attacks, ap }, flurry = { haste, swings },
-- devastation = { crit, lasts } (Spells.Devastation),
-- maelstrom = Spells.Maelstrom's (only with its rate a minute), next = Spells.Next's with `by`, the
-- ability that gives the charge, totemFury = { chance, attacks, ap } - your own Windfury Totem's,
-- combo = Spells.Combo's - the talents that feed the combo points }.
-- spells = the list of Spells.Known(); talentTexts = the words of the talents bought; mainSpeed = the
-- speed of the weapon in your main hand as you stand (what Maelstrom Weapon's chance was summed with).
function Spells.Procs(spells, talentTexts, mainSpeed)
    local procs = {}
    for _, spell in ipairs(type(spells) == "table" and spells or {}) do
        local rule = not procs.next and type(spell.name) == "string" and Spells.Next(spell.text) or nil
        if rule then
            rule.by = spell.name
            procs.next = rule
        end
    end
    for _, text in ipairs(type(talentTexts) == "table" and talentTexts or {}) do
        local read = not procs.maelstrom and Spells.Maelstrom(text, mainSpeed) or nil
        if read and read.ppm then
            procs.maelstrom = read
        end
    end
    for _, spell in ipairs(type(spells) == "table" and spells or {}) do
        if type(spell.name) == "string" and string.find(spell.name, "^Windfury Weapon") then
            local read = Spells.Windfury(spell.text)
            if read and (not procs.windfury or read.ap > procs.windfury.ap) then
                procs.windfury = read
            end
        elseif type(spell.name) == "string" and string.find(spell.name, "^Windfury Totem") then
            -- a shaman's own totem stands beside the imbue: an attack more on a hit of the main hand
            local read = Spells.Windfury(spell.text)
            if read and (not procs.totemFury or read.ap > procs.totemFury.ap) then
                procs.totemFury = read
            end
        end
    end
    for _, text in ipairs(type(talentTexts) == "table" and talentTexts or {}) do
        procs.flurry = procs.flurry or Spells.Flurry(text)
        procs.devastation = procs.devastation or Spells.Devastation(text)
        -- "increases ... your Windfury Weapon effect by 40%"
        local more = procs.windfury and tonumber(string.match(string.lower(text), "windfury weapon effect by (%d+)%%"))
        if more and not procs.windfury.raised then
            procs.windfury.ap, procs.windfury.raised = procs.windfury.ap * (1 + more / 100), more
        end
    end
    procs.combo = Spells.Combo(talentTexts)
    return procs
end

------------------------------------------------------------------------
-- Which of them a role presses
------------------------------------------------------------------------
-- The abilities of a role, in the model's shape, and the ones left out with the reason:
--   spells  { { id, name, text, parsed, cast, cooldown, cost, power }, ... } (Spells.Known)
--   off     { [name] = true } - the ones you switched off ('/ll ability <name> off')
--   talentTexts  the words of the talents bought (optional): a talent that raises spells it names for
--                each of your effects on the target is counted (Spells.PerEffect)
Spells.FULL_LEVEL, Spells.LEVEL_LOSS = 20, 0.0375
-- FOREVER'S RULE for a priest's and a druid's heals, as the open-source WoWSims Forever engine fitted it
-- to combat logs (its evidence notes EV-0243: every priest heal; EV-0274: Regrowth): a rank keeps
-- (31 + the level its NEXT rank is trained at - your level) / 20 of your healing, a tenth at least, all
-- of it at most; the last rank keeps all. A shaman's follow it too - field report 2026-12-24: eight
-- Healing Wave (Rank 5) with healing gear on landed for 389 to 427, the rank's base alone, where Classic's
-- rule would have added 85% of the healing - and a paladin's are taken to (three classes of four seen:
-- nobody has measured a paladin's). Any other class keeps Classic's rule for a rank trained under 20.
Spells.RANK_RULE = { PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true }
Spells.RANK_HEAD, Spells.RANK_SPAN, Spells.RANK_LEAST = 31, 20, 0.1

-- The share of your healing a rank takes: class, your level, the level the rank is trained at, the
-- level its next rank is trained at (nil: it is the last).
function Spells.RankShare(class, level, trained, nextLevel)
    if Spells.RANK_RULE[class or ""] then
        if type(nextLevel) ~= "number" then
            return 1
        end
        return math.max(Spells.RANK_LEAST, math.min(1, (Spells.RANK_HEAD + nextLevel - (level or 60)) / Spells.RANK_SPAN))
    end
    if type(trained) == "number" and trained < Spells.FULL_LEVEL then
        return 1 - (Spells.FULL_LEVEL - trained) * Spells.LEVEL_LOSS
    end
    return 1
end
-- enemies = how many enemies are in reach (2 or more: what hits everything around is pressed too)
function Spells.For(roleKey, spells, off, talentTexts, enemies)
    local used, skipped = {}, {}
    local crowd = type(enemies) == "number" and enemies >= 2
    -- Maelstrom Weapon: the spell its stacks make instant (only where all of them leave no cast)
    local maelstrom
    for _, text in ipairs(type(talentTexts) == "table" and talentTexts or {}) do
        maelstrom = maelstrom or Spells.Maelstrom(text)
    end
    if maelstrom and maelstrom.per * maelstrom.stacks < 100 then
        maelstrom = nil
    end
    -- a spec's way of playing: its base's rules, and only the spells the spec plays (Worth.STYLES)
    local style = roleKey
    roleKey = ns.Worth and ns.Worth.BaseOf(roleKey) or roleKey
    local function skip(spell, why)
        skipped[#skipped + 1] = { name = spell.name, why = why }
    end
    for _, spell in ipairs(type(spells) == "table" and spells or {}) do
        local parsed = spell.parsed
        local wanted = parsed and ((roleKey == "healer" and parsed.heal) or (roleKey ~= "healer" and (parsed.damage or parsed.weapon)))
        -- at arm's length: a finishing move (its five-point line, not the sum of all five), the combo points
        -- an ability awards, and what is pressed from stealth alone (Spells.Finisher, .Points, .Opener)
        local finisher = roleKey == "melee" and Spells.Finisher(spell.text) or nil
        local points = roleKey == "melee" and Spells.Points(spell.text) or nil
        local opens = roleKey == "melee" and (Spells.Opener(spell.text) or (Spells.WITH_OPENER[spell.name or ""] and points ~= nil)) or false
        if finisher or (opens and points and Spells.WITH_OPENER[spell.name or ""]) then
            wanted = true
            parsed = parsed or {}
        end
        if wanted then
            local cast, cooldown, cost = spell.cast or 0, spell.cooldown or 0, spell.cost or 0
            local why = Spells.Skip(spell.text)
            -- a fire totem that pulses, and Fire Nova: pressed on one enemy all the same (Spells.OfTotem)
            local fire = roleKey ~= "healer" and Spells.OfTotem(spell.text, parsed.damage) or nil
            if fire then
                why = nil
            end
            -- what lands on several enemies (Spells.Several): words that count their targets hit the enemy you
            -- fight, so the spell is pressed on one enemy too; what hits everything around, only in a crowd
            local several = roleKey ~= "healer" and Spells.Several(spell.text) or nil
            local around = false
            if why and several and (several.counted or crowd) and Spells.OnlyAround(spell.text) then
                why, around = nil, not several.counted
            end
            local ability = { id = spell.id, name = spell.name, cast = cast, cooldown = cooldown, cost = cost, power = spell.power,
                baseCast = spell.baseCast, spell = spell.spell, rank = spell.rank }
            -- a lower rank: less of your healing goes into it (Spells.RankShare)
            if type(spell.level) == "number" then
                local share = Spells.RankShare(ns.class, ns.Level() or 60, spell.level, spell.next)
                if share < 1 then
                    ability.coef = share
                end
            end
            -- a shaman's shocks share one cooldown: one of them every six seconds, not one of each
            if type(spell.name) == "string" and string.find(spell.name, "^%a+ Shock$") then
                ability.group = "shock"
            end
            -- a warlock's Banes hold one place on the enemy: a Bane landing takes the others off it
            -- (WoWSims Forever, sim/warlock/warlock.go) - Model keeps the one that does more
            if Spells.BANES[spell.name or ""] then
                ability.slot = "bane"
            end
            if roleKey == "healer" then
                ability.kind, ability.flat, ability.over, ability.duration = "heal", parsed.heal.flat, parsed.heal.over, parsed.heal.duration
                ability.many = Spells.Many(spell.text) -- (the players it lands on: counted in raid healing - Model.Many)
            else
                local damage = parsed.damage or { flat = 0, over = 0 }
                ability.kind, ability.flat, ability.over, ability.duration = "damage", damage.flat, damage.over, damage.duration
                -- the enemies it lands on (counted where more than one is in reach - Model.Several); what hits
                -- an area takes a third of the spell power (Model.AREA_SHARE)
                ability.several = several
                if around then
                    ability.area = true
                end
                -- health drained from the target (Drain Life, Siphon Life) is a spell, and a shadow one:
                -- it was left out as "a strike, not a spell" (his warlock's saved file, 2026-12-19)
                ability.school = damage.school or (damage.drained and "shadow") or "physical"
                -- one hit, a long while after the cast (Bane of Doom: "after 1 min"): the game's own tables
                -- have it as what lands over time with one tick at its end (WoWSims Forever, sim/warlock/
                -- doom.go), so spell power goes by its length, and it is cast again once it has landed.
                -- It lands only where the fight lasts that long (Model's ceiling).
                if (damage.delay or 0) >= Spells.DELAY_FROM and (damage.over or 0) <= 0 and (damage.flat or 0) > 0 then
                    ability.flat, ability.over, ability.duration, ability.delay = 0, damage.flat, damage.delay, damage.delay
                end
                if parsed.weapon then
                    ability.school, ability.weapon, ability.ranged = "physical", parsed.weapon, parsed.ranged
                    ability.flat = ability.flat + (parsed.weaponPlus or 0)
                end
                if finisher then
                    -- its five-point line stands for the words; attack power's share where it was measured
                    ability.finisher, ability.school, ability.weapon, ability.ranged = true, "physical", nil, nil
                    ability.flat, ability.over, ability.duration = finisher.flat, finisher.over, finisher.duration
                    ability.haste, ability.lasts = finisher.haste, finisher.lasts
                    if finisher.flat + finisher.over > 0 and not Spells.AP_SHARE[string.lower(tostring(spell.name))] then
                        ability.noShare = true
                    end
                    if finisher.flat + finisher.over <= 0 and not finisher.haste then
                        why = "a finishing move that does no damage"
                    end
                else
                    ability.points = points
                end
                -- attack power's share where it was measured: a finisher's at five points, a bleed's (Spells.AP_SHARE)
                local share = roleKey == "melee" and Spells.AP_SHARE[string.lower(tostring(spell.name))] or nil
                if share then
                    ability.apShare, ability.apOver = share.flat, share.over
                end
                if opens then
                    ability.opener = true
                    ability.withOpener = Spells.WITH_OPENER[spell.name or ""] and true or nil
                end
            end
            local paced = cooldown > 0 or (cost > 0 and (spell.power == "rage" or spell.power == "energy")) or ability.opener == true
            if fire then
                ability.area = true
                if fire == "totem" then
                    -- its length paces it: set again when it has run out
                    ability.totem, ability.gcd, paced = true, Spells.TOTEM_GCD, true
                end
            end
            -- at arm's length Maelstrom Weapon's spell is cast when the stacks are full: no cast, no cost,
            -- and what the stacks add; the stacks pace it (Model's melee). Spell power goes by its own
            -- cast - the longest the client ever told, for the stacks you hold shorten what it tells.
            if roleKey == "melee" and maelstrom and not parsed.weapon and string.lower(tostring(spell.name)) == maelstrom.spell then
                ability.maelstrom = { stacks = maelstrom.stacks }
                ability.baseCast = math.max(spell.fullCast or 0, spell.baseCast or 0, cast)
                ability.cast, ability.cost = 0, 0
                ability.more = 1 + maelstrom.damage * maelstrom.stacks / 100
                cast, cost, paced = 0, 0, true
            end
            -- a hunter's two kinds: a shot (never from arm's length: Classic's minimum range, the user's word
            -- for Forever, 2026-12-23), and a strike that needs the enemy at arm's length - its words say
            -- "melee", or that it answers a dodge (Mongoose Bite: then only as often as you dodge)
            local words = string.lower(type(spell.text) == "string" and spell.text or "")
            local shot = ability.ranged or string.find(tostring(spell.name), "Shot", 1, true) ~= nil
            if roleKey ~= "healer" then
                ability.afterDodge = string.find(words, "after you dodge", 1, true) ~= nil or nil
                -- (Backstab, Ambush: "must be behind the target" - not for who the enemy faces: Loadout.Model)
                ability.behind = string.find(words, "behind the target", 1, true) ~= nil or nil
                ability.melee = (ability.school == "physical" and not shot
                    and (string.find(words, "melee", 1, true) ~= nil or ability.afterDodge == true)) or nil
            end
            if type(off) == "table" and off[spell.name] then
                why = "you switched it off"
            elseif why then -- the words' own reason stands
            elseif roleKey == "melee" then
                if shot then
                    why = "a shot"
                elseif cast > 0 then
                    why = "a cast stops your swings"
                elseif not paced then
                    why = "nothing paces it: no cooldown, no rage or energy cost"
                elseif (ability.over or 0) > 0 and (ability.flat or 0) <= 0 and not ability.weapon and not ability.duration then
                    why = "its length is not in the words"
                end
            elseif roleKey == "ranged" then
                -- a strike that needs the enemy at arm's length is no part of a ranged number (his level 16
                -- hunter's 55 DPS, 2026-12-23, was 24 of Raptor Strike and Mongoose Bite)
                if ability.melee then
                    why = "a melee strike: not from range"
                elseif not paced then
                    why = "nothing paces it: no cooldown"
                end
            elseif roleKey == "weave" then
                -- in and out: the shots, and the strikes of a trip into melee
                if not paced then
                    why = "nothing paces it: no cooldown"
                end
            elseif roleKey == "caster" then
                if ability.school == "physical" then
                    why = "a strike, not a spell"
                elseif cast <= 0 and cooldown <= 0 and (ability.over or 0) <= 0 and not (several and crowd) then
                    -- (in a crowd an instant that lands on several is pressed as fast as the global cooldown lets it)
                    why = "nothing paces it: an instant without a cooldown"
                end
            end
            if not why and style ~= roleKey then
                local allowed, whyNot = ns.Worth.StyleAllows(style, spell, ability.school)
                if not allowed then
                    why = whyNot
                end
            end
            if (ability.over or 0) > 0 and not ability.duration and not why then
                ability.duration = 15 -- "over time" with no length in the words: Classic's usual
            end
            if why then
                skip(spell, why)
            else
                used[#used + 1] = ability
            end
        end
    end
    if roleKey ~= "healer" then
        Spells.Raise(used, talentTexts)
    end
    return used, skipped
end

-- A talent that raises the spells it names for each of your effects on the target:
--   "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by 12%
--    per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a
--    maximum increase of 36%."
--   -> { spells = { ["drain life"] = true, ... }, percent = 12, effects = { ["corruption"] = true, ... }, most = 36 }
-- Nil for any other sentence. A PLAIN raise ("... by your Shadow Bolt spell by 10%") is not read, on
-- purpose: the spellbook's own numbers have it; this one hangs on the target, so they cannot.
-- (The user, 2026-12-19: "it should be simming for my char, my spec" - an affliction warlock, whose
-- drains this talent makes.)
local function namesOf(list)
    local names = {}
    list = string.gsub(list, ",? and ", ",")
    for name in string.gmatch(list, "[^,]+") do
        name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
        if name ~= "" then
            names[name] = true
        end
    end
    return names
end

function Spells.PerEffect(text)
    if type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    local spells, percent, effects, rest = string.match(lower,
        "damage done[^%.]- by your (.-) spells? by ([%d%.]+)%% per each of your (.-) effects? active on the target(.*)$")
    percent = tonumber(percent)
    if not spells or not percent or percent <= 0 then
        return nil
    end
    return { spells = namesOf(spells), percent = percent, effects = namesOf(effects),
        most = tonumber((string.match(rest, "^[^%.]-up to a maximum [%a ]-of ([%d%.]+)%%"))) }
end

-- The abilities (Spells.For's) with such talents counted: an effect is on the target when it is among
-- what you cast. Each raised ability says by how much (`boost`).
function Spells.Raise(abilities, talentTexts)
    local have, seen = {}, {}
    for _, ability in ipairs(abilities) do
        if type(ability.name) == "string" then
            have[string.lower(ability.name)] = true
        end
    end
    for _, text in ipairs(type(talentTexts) == "table" and talentTexts or {}) do
        local rule = not seen[text] and Spells.PerEffect(text) or nil
        seen[text] = true
        if rule then
            local on = 0
            for name in pairs(rule.effects) do
                if have[name] then
                    on = on + 1
                end
            end
            local more = math.min(rule.most or math.huge, rule.percent * on)
            if more > 0 then
                for _, ability in ipairs(abilities) do
                    if type(ability.name) == "string" and rule.spells[string.lower(ability.name)] then
                        local by = 1 + more / 100
                        ability.flat, ability.over = (ability.flat or 0) * by, (ability.over or 0) * by
                        ability.boost = (ability.boost or 1) * by
                    end
                end
            end
        end
    end
    return abilities
end

------------------------------------------------------------------------
-- Reading the spellbook
------------------------------------------------------------------------
local POWER_NAMES = { [0] = "mana", [1] = "rage", [2] = "focus", [3] = "energy" }
local RETRIES_MOST = 5
local cache
local retries = 0
-- A SPELL THAT NEVER TELLS ITS WORDS (the user, 2026-12-31: "when i open ll it is seemingly doing a lot of
-- work"; his saved file: the whole spellbook read 941 times in one session, 40 ms each, once or twice for
-- every sum). One spell of his answers "" for its words, always. The list was kept only once nothing was
-- waited for, and that spell was waited for for ever: so it was never kept, and every sum read every spell
-- again. Now the list is kept, waiting or not; while something is waited for it is read again after
-- WAIT_RETRY seconds, WAIT_MOST times - then a spell with no words has none, and the list stands until the
-- spellbook changes (the client's own word that the words came - SPELL_TEXT_UPDATE - still reads at once).
Spells.WAIT_RETRY, Spells.WAIT_MOST = 5, 3
local waits = 0

local function textsOf(shown)
    local lines = type(shown) == "table" and shown.lines or nil
    local out = {}
    if ns.IsSecret(lines) or type(lines) ~= "table" then
        return out
    end
    for _, line in ipairs(lines) do
        if type(line) == "table" then
            for _, key in ipairs({ "leftText", "rightText" }) do
                local words = line[key]
                if not ns.IsSecret(words) and type(words) == "string" and words ~= "" then
                    out[#out + 1] = words
                end
            end
        end
    end
    return out
end

-- THE COST THE GAME DOES NOT TELL (field report 2026-12-25: a healer's set against a player went to
-- Stamina - every spell's cost had come back as nothing, so healing was free and mana worth nothing).
-- The client says a spell costs nothing where casting is free for a while (a battleground before its
-- gates open), and may hide the number. A spell that once told a cost keeps the last one it told, with
-- the character (cdb.spellCosts[id] = { cost, power }); the list is then read again a little later.
local untold = { kept = 0, told = 0 }
local function keptCosts()
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return {}
    end
    if type(cdb.spellCosts) ~= "table" then
        cdb.spellCosts = {}
    end
    return cdb.spellCosts
end

-- The longest cast (haste taken out) the client told of each spell, kept with the character: what it tells
-- is shorter while a buff shortens it (Maelstrom Weapon's stacks), and the model wants the spell's own.
-- Kept for one set of talents: other talents, other casts.
local function keptCasts()
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return {}
    end
    local specs = ns.Talents and ns.Talents.Specs() or nil
    local spec = type(specs) == "table" and specs[specs.active] or nil
    local key = tostring(type(spec) == "table" and spec.points or "")
    if type(cdb.spellCasts) ~= "table" or cdb.spellCasts.key ~= key then
        cdb.spellCasts = { key = key }
    end
    return cdb.spellCasts
end

-- `bare`: a spell that is not your character's (another class's, for a built character - Built.lua):
-- read the same way, but nothing of it is kept with your own casts and costs, nor counted as yours.
local function readOne(id, name, bare)
    local text = ns.First(C_Spell.GetSpellDescription, id)
    if type(text) ~= "string" or text == "" then
        if not bare then
            Spells.stats.empty = Spells.stats.empty + 1
        end
        return nil
    end
    local spell = { id = id, name = name, text = text, parsed = Spells.Parse(text) }
    local info = ns.First(C_Spell.GetSpellInfo, id)
    local castTime = type(info) == "table" and info.castTime
    local facts = Spells.Facts(textsOf(type(C_TooltipInfo) == "table" and ns.First(C_TooltipInfo.GetSpellByID, id) or nil))
    if not ns.IsSecret(castTime) and type(castTime) == "number" and castTime > 0 then
        spell.cast = castTime / 1000
    else
        spell.cast = facts.cast or 0
    end
    -- the cast the client tells is what haste has made of it; spell power's share goes by its own length
    local haste = ns.Number(_G.UnitSpellHaste, "player")
    spell.baseCast = spell.cast * (1 + math.max(0, haste or 0) / 100)
    if bare then
        spell.fullCast = spell.baseCast
    else
        local casts = keptCasts()
        if spell.baseCast > (type(casts[id]) == "number" and casts[id] or 0) then
            casts[id] = spell.baseCast
        end
        spell.fullCast = type(casts[id]) == "number" and casts[id] or spell.baseCast
    end
    if facts.channel then
        -- a channel takes as long as its words say it lasts
        local parsed = spell.parsed
        local length = parsed and ((parsed.damage and parsed.damage.duration) or (parsed.heal and parsed.heal.duration))
        spell.cast = length or spell.cast
    end
    spell.cooldown = facts.cooldown or 0
    local costs = ns.First(C_Spell.GetSpellPowerCost, id)
    if type(costs) == "table" then
        for _, entry in ipairs(costs) do
            local kind, cost = type(entry) == "table" and entry.type, type(entry) == "table" and entry.cost
            if not ns.AnySecret(kind, cost) and POWER_NAMES[kind or -1] and type(cost) == "number" and cost > 0 then
                spell.cost, spell.power = cost, POWER_NAMES[kind]
                break
            end
        end
    end
    if bare then
        return spell
    end
    local kept = keptCosts()
    if spell.cost then
        kept[id] = { spell.cost, spell.power }
        untold.told = untold.told + 1
    else
        local was = kept[id]
        if type(was) == "table" and type(was[1]) == "number" and was[1] > 0 and type(was[2]) == "string" then
            spell.cost, spell.power, spell.costKept = was[1], was[2], true
            untold.kept = untold.kept + 1
        end
    end
    return spell
end

Spells.ReadOne = readOne -- (a pet's spells are read the same way: Pet.lua)

-- Your spells: { { id, name, text, parsed, cast, cooldown, cost, power }, ... } - of each name the rank
-- that promises the most. Read once, until the spellbook or the talents change. An empty list when the
-- client does not tell (then the model has no abilities, and says so).
local cacheUntil -- set where a cost was not told: the list is read again after it
function Spells.Known()
    if cache and cacheUntil and (ns.Number(_G.GetTime) or 0) >= cacheUntil then
        cache = nil
    end
    if cache then
        return cache
    end
    Spells.stats.reads = Spells.stats.reads + 1
    untold.kept, untold.told = 0, 0
    local list = {}
    if type(C_SpellBook) ~= "table" or type(C_Spell) ~= "table" or type(C_Spell.GetSpellDescription) ~= "function" then
        Spells.why = "no spellbook API"
        return list
    end
    local bank = type(Enum) == "table" and type(Enum.SpellBookSpellBank) == "table" and Enum.SpellBookSpellBank.Player or 0
    local isSpell = type(Enum) == "table" and type(Enum.SpellBookItemType) == "table" and Enum.SpellBookItemType.Spell or 1
    local lines = ns.Number(C_SpellBook.GetNumSpellBookSkillLines) or 0
    local byName, pending = {}, false
    -- A BUILT CHARACTER (Built.lua): not your spellbook - the spells its class has trained by its level
    if ns.as and ns.Built then
        local spells, waiting = ns.Built.Spells()
        pending = waiting
        for _, spell in ipairs(spells) do
            byName[spell.name] = spell
            list[#list + 1] = spell
        end
        lines = 0
    end
    for index = 1, lines do
        local line = ns.First(C_SpellBook.GetSpellBookSkillLineInfo, index)
        local first, count = type(line) == "table" and line.itemIndexOffset, type(line) == "table" and line.numSpellBookItems
        if not ns.AnySecret(first, count) and type(first) == "number" and type(count) == "number"
            and not (type(line.offSpecID) == "number") then
            for slot = first + 1, first + count do
                local item = ns.First(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                if type(item) == "table" and not ns.AnySecret(item.itemType, item.spellID, item.name, item.isPassive, item.isOffSpec)
                    and item.itemType == isSpell and type(item.spellID) == "number" and type(item.name) == "string"
                    and not item.isPassive and not item.isOffSpec then
                    local spell = readOne(item.spellID, item.name)
                    if spell then
                        spell.line = ns.ReadableString(line.name) -- the spellbook's tab: the tree it is of
                    end
                    if not spell then
                        pending = true
                    else
                        local function promise(entry)
                            local parsed, sum = entry.parsed, 0
                            for _, kind in ipairs({ "damage", "heal" }) do
                                if parsed and parsed[kind] then
                                    sum = sum + parsed[kind].flat + parsed[kind].over
                                end
                            end
                            local tap = Spells.LifeTap(entry.text)
                            -- (a finishing move: its five-point line, or how long it lasts - Slice and Dice has no amount)
                            local finisher = Spells.Finisher(entry.text)
                            if finisher then
                                sum = finisher.flat + finisher.over + (finisher.lasts or 0)
                            end
                            return sum + (parsed and parsed.weapon or 0) + (tap and tap.mana or 0)
                        end
                        local was = byName[item.name]
                        if not was then
                            byName[item.name] = spell
                            list[#list + 1] = spell
                        elseif promise(spell) > promise(was) then
                            for key in pairs(was) do was[key] = nil end
                            for key, value in pairs(spell) do was[key] = value end
                        end
                    end
                end
            end
        end
    end
    -- THE LOWER RANKS OF A HEAL (the user, 2026-12-24: "Add lower ranks"). The spellbook gives a spell's
    -- highest rank; a healer short of mana casts a lower one. The ranks under yours are asked of the game
    -- by their ids (Data\Ranks.lua): a rank is taken when the game names that id as the spell and has
    -- its words. It goes by "Healing Wave (Rank 5)", with the spell's own name as `spell`.
    local data = type(ns.RankData) == "table" and ns.RankData[ns.class or ""] or nil
    local stats = { asked = 0, read = 0, other = 0 }
    Spells.stats.ranks = stats
    for index = 1, data and #list or 0 do
        local top = list[index]
        local ranks = data[top.name]
        if type(ranks) == "table" and top.parsed and top.parsed.heal then
            for at = 1, #ranks, 3 do
                if ranks[at + 1] == top.id then
                    top.rank, top.level, top.next = ranks[at], ranks[at + 2], ranks[at + 5]
                end
            end
            if not top.rank and type(C_Spell.GetSpellSubtext) == "function" then
                -- a rank the list does not hold (one from a book): its tooltip's "Rank 10"
                top.rank = tonumber((string.match(ns.ReadableString(ns.First(C_Spell.GetSpellSubtext, top.id)) or "", "(%d+)")))
            end
            for at = 1, top.rank and #ranks or 0, 3 do
                local rank, id, level = ranks[at], ranks[at + 1], ranks[at + 2]
                if rank < top.rank then
                    stats.asked = stats.asked + 1
                    local info = ns.First(C_Spell.GetSpellInfo, id)
                    local told = type(C_Spell.GetSpellName) == "function" and ns.ReadableString(ns.First(C_Spell.GetSpellName, id))
                        or (type(info) == "table" and ns.ReadableString(info.name)) or nil
                    local lower = told == top.name and readOne(id, top.name .. " (Rank " .. rank .. ")") or nil
                    if lower and lower.parsed and lower.parsed.heal then
                        lower.rank, lower.spell, lower.level, lower.next, lower.line = rank, top.name, level, ranks[at + 5], top.line
                        list[#list + 1] = lower
                        stats.read = stats.read + 1
                    else
                        stats.other = stats.other + 1 -- another spell's id, or no words for it
                    end
                end
            end
        end
    end
    Spells.stats.spells = #list
    Spells.why = #list == 0 and "the spellbook told no spell" or nil
    -- a spell whose words were not loaded yet: read again when the client says they are (SPELL_TEXT_UPDATE),
    -- a few times at most - then the list stands as it is
    -- (a built character's spells have their own few seconds of waiting - Built.lua - and are read each time within it)
    local own = not ns.as
    Spells.pending = pending and retries < RETRIES_MOST and (not own or waits < Spells.WAIT_MOST)
    -- costs: how many stand on the last one told, and whether none was ever told
    Spells.stats.costs = { kept = untold.kept, told = untold.told, none = #list > 0 and untold.kept == 0 and untold.told == 0 }
    local again = Spells.stats.costs.kept > 0 or Spells.stats.costs.none
    cacheUntil = again and ((ns.Number(_G.GetTime) or 0) + Spells.COST_RETRY) or nil
    if Spells.pending and own then -- (waited for: read again in a while, so many times at most)
        waits = waits + 1
        cacheUntil = math.min(cacheUntil or math.huge, (ns.Number(_G.GetTime) or 0) + Spells.WAIT_RETRY)
    end
    if #list > 0 and (own or not Spells.pending) then
        cache = list
    end
    return list
end

-- For '/ll model': what to know about the costs, when the game did not tell them all.
function Spells.CostLines()
    local told = Spells.stats.costs
    if type(told) ~= "table" then
        return {}
    end
    if told.none then
        return { "Costs: the game told no spell's cost, so every spell is taken as free and mana counts for nothing. "
            .. "It does that where casting is free (a battleground before the gates open): open the window again afterwards." }
    end
    if told.kept > 0 then
        return { "Costs: the game told no cost for " .. told.kept .. (told.kept == 1 and " spell" or " spells")
            .. " just now - the last " .. (told.kept == 1 and "one" or "ones") .. " it told " .. (told.kept == 1 and "is" or "are") .. " used." }
    end
    return {}
end

function Spells.Forget()
    cache, retries, waits = nil, 0, 0
    ns:Fire("SPELLS_CHANGED")
end

-- THE GAME SAYS "THE SPELLBOOK CHANGED" FAR MORE OFTEN THAN IT CHANGES (the user, 2026-12-30: "it's still using
-- up a lot of brainpower and sending the game into a slow loop" - 15 times in the session his saved file
-- held, each one the whole spellbook read again and every set and tab worked out again). The spellbook as
-- one line - of every spell you can press its id, its cast time and its own words: while that line is what
-- it was when the spells were read, nothing is forgotten and nothing is said. Nil where the client does not
-- tell (then it is forgotten, as ever).
function Spells.Line()
    if type(C_SpellBook) ~= "table" or type(C_Spell) ~= "table" or type(C_Spell.GetSpellDescription) ~= "function" then
        return nil
    end
    local bank = type(Enum) == "table" and type(Enum.SpellBookSpellBank) == "table" and Enum.SpellBookSpellBank.Player or 0
    local parts = {}
    for index = 1, ns.Number(C_SpellBook.GetNumSpellBookSkillLines) or 0 do
        local line = ns.First(C_SpellBook.GetSpellBookSkillLineInfo, index)
        local first, count = type(line) == "table" and line.itemIndexOffset, type(line) == "table" and line.numSpellBookItems
        if ns.AnySecret(first, count) then
            return nil
        end
        if type(first) == "number" and type(count) == "number" then
            for slot = first + 1, first + count do
                local item = ns.First(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                if type(item) == "table" then
                    if ns.AnySecret(item.spellID, item.isPassive) then
                        return nil
                    end
                    if type(item.spellID) == "number" and not item.isPassive then
                        local info = ns.First(C_Spell.GetSpellInfo, item.spellID)
                        local cast = type(info) == "table" and ns.ReadableNumber(info.castTime) or nil
                        local text = ns.ReadableString(ns.First(C_Spell.GetSpellDescription, item.spellID))
                        parts[#parts + 1] = item.spellID .. ":" .. tostring(cast) .. ":" .. tostring(text)
                    end
                end
            end
        end
    end
    return table.concat(parts, "\n")
end

local lineRead -- the spellbook's line when the spells were last forgotten for the game's word
for _, event in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP" }) do
    ns:On(event, function()
        local line = not ns.as and Spells.Line() or nil -- (a built character's spells are not your spellbook's)
        if cache and line ~= nil and line == lineRead then
            Spells.stats.quiet = (Spells.stats.quiet or 0) + 1
            return
        end
        lineRead = line
        Spells.Forget()
    end)
end
ns:On("SPELL_TEXT_UPDATE", function()
    if Spells.pending then
        Spells.pending = false
        retries = retries + 1
        cache = nil
        ns:Fire("SPELLS_CHANGED")
    end
end)
ns:Listen("TALENTS_CHANGED", function()
    cache = nil
end)

-- the names you switched off, kept with the character
function Spells.Off()
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return {}
    end
    if type(cdb.abilityOff) ~= "table" then
        cdb.abilityOff = {}
    end
    return cdb.abilityOff
end

-- for '/ll diag': every spell read, with what its words gave
function Spells.Report()
    local out = { why = Spells.why, reads = Spells.stats.reads, empty = Spells.stats.empty, spells = {}, ranks = Spells.stats.ranks,
        costs = Spells.stats.costs }
    for index, spell in ipairs(cache or {}) do
        if index > 80 then
            break
        end
        local parsed = spell.parsed
        if parsed or string.find(spell.name, "Weapon", 1, true) then
            out.spells[#out.spells + 1] = {
                id = spell.id, name = spell.name, rank = spell.rank, level = spell.level, next = spell.next,
                text = string.sub(spell.text, 1, 300), cast = spell.cast, cooldown = spell.cooldown,
                cost = spell.cost, power = spell.power, skip = Spells.Skip(spell.text),
                damage = parsed and parsed.damage or nil, heal = parsed and parsed.heal or nil, weapon = parsed and parsed.weapon or nil,
                weaponPlus = parsed and parsed.weaponPlus or nil,
            }
        end
    end
    return out
end
