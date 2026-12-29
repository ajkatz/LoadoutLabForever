-- Rates: what one point of a stat gives THIS character - asked the way the character sheet asks
-- (wow-ui-source forever, Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua), and kept with the
-- character so that a session that begins in a fight still has them. The same sources as
-- AKForeverTooltip's stat block (copied here so this addon stands alone):
--   Intellect  mana: 15 a point past the first 20; spell crit: GetSpellCritChanceFromStat(4, value)
--   Stamina    health: UnitHPPerStamina a point past the first 20
--   Agility    crit: GetCritChanceFromStat(2, value); attack power: Get[Ranged]AttackPowerForStat;
--              armor 2 a point; dodge: GetDodgeChanceFromAttribute over the Agility you have
--   Strength   attack power: GetAttackPowerForStat(1, value)
--   a rating   GetCombatRatingBonusForCombatRatingValue(index, points), else what your own rating gives
--   Spirit     GetManaRegenFromSpirit() answers for the Spirit you HAVE; what one more point gives is the
--              rule that fits every reading kept (Rates.SpiritRule), else regen over Spirit
-- The calls that take a value are asked at what you have and at ten points more: the difference is what
-- a point adds on top of your gear. Every one of them is SecretWhenUnitStatsRestricted (secret in a
-- fight): a secret answer leaves what was known.
local _, ns = ...

local Rates = {}
ns.Rates = Rates

local STEP = 10            -- the "ten points more" a value-taking call is asked at
local SAMPLES_MOST = 30
local FIT = 0.015          -- a rule fits a reading when it lands within 1.5% of it
local CLASSIC_FIT = 0.005  -- ... a Classic line within half a per cent: it is exact or it is not the rule

local STAT_INDEX = { str = 1, agi = 2, sta = 3, int = 4, spi = 5 } -- LE_UNIT_STAT_*
Rates.STAT_INDEX = STAT_INDEX

-- the per cents a rating feeds, and the rating's index (CR_* in Camelot/PaperDollFrame.lua)
local RATINGS = {
    dodge = { "CR_DODGE", 3 }, parry = { "CR_PARRY", 4 }, block = { "CR_BLOCK", 5 },
    meleeHit = { "CR_HIT_MELEE", 6 }, rangedHit = { "CR_HIT_RANGED", 7 }, spellHit = { "CR_HIT_SPELL", 8 },
    meleeCrit = { "CR_CRIT_MELEE", 9 }, rangedCrit = { "CR_CRIT_RANGED", 10 }, spellCrit = { "CR_CRIT_SPELL", 11 },
    meleeHaste = { "CR_HASTE_MELEE", 18 }, rangedHaste = { "CR_HASTE_RANGED", 19 }, spellHaste = { "CR_HASTE_SPELL", 20 },
}

-- Classic's mana from Spirit, each two-second tick: c + Spirit / d. The class's own first.
local CLASSIC_LINES = {
    PRIEST = { { 12.5, 4 } }, MAGE = { { 12.5, 4 } },
    WARLOCK = { { 8, 4 }, { 15, 5 } },
}
local CLASSIC_OTHERS = { { 15, 5 } }

------------------------------------------------------------------------
-- The sums. Plain numbers in, plain numbers out.
------------------------------------------------------------------------

-- What `points` more of a stat add where the first `first` points count one each and every later point
-- `each` (mana from Intellect, health from Stamina), on top of the `have` you already have.
function Rates.Stepped(points, have, first, each)
    local function total(value)
        return math.min(first, value) + math.max(0, value - first) * each
    end
    return total(have + points) - total(have)
end

local function within(actual, expected, tolerance)
    return math.abs(actual - expected) <= tolerance * math.abs(expected)
end

local function same(readings, number)
    local first = number(readings[1])
    for index = 2, #readings do
        if not within(number(readings[index]), first, FIT) then
            return false
        end
    end
    return true
end

-- Mana a second that ONE MORE point of Spirit gives, from the readings kept with the character (each
-- { spirit, intellect, regen a second }, the present one among them): the amount, whether a rule fits
-- (false: a guess, regen over Spirit), and the rule's name.
function Rates.SpiritRule(readings, class, spirit, regen)
    for _, line in ipairs(CLASSIC_LINES[class] or CLASSIC_OTHERS) do
        local fits = #readings > 0
        for _, reading in ipairs(readings) do
            if not within((line[1] + reading[1] / line[2]) / 2, reading[3], CLASSIC_FIT) then
                fits = false
                break
            end
        end
        if fits then
            return 1 / (2 * line[2]), true, "Classic: " .. line[1] .. " + Spirit / " .. line[2] .. " a tick"
        end
    end
    local low, high
    for _, reading in ipairs(readings) do
        if not low or reading[1] < low[1] then low = reading end
        if not high or reading[1] > high[1] then high = reading end
    end
    if low and high[1] > low[1] then
        if same(readings, function(r) return r[3] / r[1] end) then
            return regen / spirit, true, "in step with Spirit"
        end
        if same(readings, function(r) return r[3] / (r[1] * math.sqrt(math.max(r[2], 1))) end) then
            return regen / spirit, true, "in step with Spirit x the root of Intellect"
        end
        local rise = (high[3] - low[3]) / (high[1] - low[1])
        if rise > 0 and #readings >= 3 then
            local onLine = true
            for _, reading in ipairs(readings) do
                if not within(low[3] + (reading[1] - low[1]) * rise, reading[3], FIT) then
                    onLine = false
                    break
                end
            end
            if onLine then
                return rise, true, "a straight line through the readings"
            end
        end
    end
    return regen / spirit, false, "a guess: regen over Spirit"
end

-- The share of Spirit's regen that runs on while casting, IN A FIGHT - from the share the sheet gave at
-- one moment (the user, 2026-12-19, of the Mana regen goal: "the mana regen sim seems to completely
-- discount spirit". His saved files: 0.58 one day, 0.08 the next - his talent "When you Stormstrike, you
-- have a 100% chance to gain 50% mana regeneration while casting spells for 15 sec" was on at the first
-- reading and not at the second, and the addon took whichever it saw).
--   reading   the sheet's share at that moment (casting / idle)
--   talents   Talents.Effects: casting (the always-on per cent), castingFor (the for-a-while kind)
--   every     function(ability's name, lower case) -> the seconds between two uses of it in the role the
--             set is for, nil when the role does not press it
-- A for-a-while share is taken OUT of the reading when it was on (the reading can hold it: what is left
-- is still at least what the always-on talents give), and put back for the part of a fight it is on:
-- its chance x its seconds over the ability's cooldown, the whole at most. So the answer is the same
-- whichever moment the sheet was read at.
function Rates.FightShare(reading, talents, every)
    if type(reading) ~= "number" then
        return nil
    end
    local always = type(talents) == "table" and type(talents.casting) == "number" and talents.casting / 100 or 0
    local share = reading
    local timed = type(talents) == "table" and type(talents.castingFor) == "table" and talents.castingFor or {}
    for _, effect in ipairs(timed) do
        local part = effect.percent / 100
        if share - part >= always - 0.02 then
            share = share - part -- it was on when the sheet was read
        end
    end
    for _, effect in ipairs(timed) do
        local wait = type(every) == "function" and every(effect.by) or nil
        if type(wait) == "number" then
            local on = math.min(1, (effect.chance or 100) / 100 * effect.seconds / math.max(wait, 1.5))
            share = share + effect.percent / 100 * on
        end
    end
    return math.max(0, math.min(1, share))
end

------------------------------------------------------------------------
-- What the client tells
------------------------------------------------------------------------

-- The rates as last told. Bound to the character's profile once it is in place (plain numbers and
-- short lists: safe to save).
local known = {}
Rates.known = known

ns:Listen("DB_READY", function()
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return
    end
    if type(cdb.rates) ~= "table" then
        cdb.rates = known
    end
    known = cdb.rates
    Rates.known = known
end)

local number = ns.Number

-- The stat with gear and buffs in it, as the character sheet shows it.
local function effective(index)
    local answer = ns.Readable(_G.UnitStat, "player", index)
    local value = answer and answer[2]
    return type(value) == "number" and value or nil
end

-- What one more point gives, by a call that takes a value: asked at what you have and STEP points on.
local function perPoint(fn, index, have, scale)
    local here, there = number(fn, index, have), number(fn, index, have + STEP)
    if not here or not there then
        return nil
    end
    return (there - here) / STEP * (scale or 1)
end

-- Per cent for one point of a rating: by the client's own conversion, else by what your rating gives you.
local function ratingRate(index)
    local hundred = number(_G.GetCombatRatingBonusForCombatRatingValue, index, 100)
    if hundred and hundred > 0 then
        return hundred / 100
    end
    local points, bonus = number(_G.GetCombatRating, index), number(_G.GetCombatRatingBonus, index)
    if points and bonus and points > 0 and bonus > 0 then
        return bonus / points
    end
    return nil
end

local function keep(field, value)
    if value ~= nil then
        known[field] = value
    end
end

-- A reading of Spirit, Intellect and the regen they give, kept for the rule (this level's only).
local function sample(level, spirit, intellect, regen)
    local kept = known.spiritReadings
    if type(kept) ~= "table" or kept.level ~= level or type(kept.list) ~= "table" then
        kept = { level = level, list = {} }
        known.spiritReadings = kept
    end
    for _, reading in ipairs(kept.list) do
        if reading[1] == spirit and reading[2] == intellect then
            reading[3] = regen
            return kept.list
        end
    end
    kept.list[#kept.list + 1] = { spirit, intellect, regen }
    while #kept.list > SAMPLES_MOST do
        table.remove(kept.list, 1)
    end
    return kept.list
end

-- your white damage a second, melee and ranged (the sheet's swing, your attack power in it, over its
-- speed): what 1% more hits, crits or swings is 1% OF
local function swings()
    local damage, speed = ns.Readable(_G.UnitDamage, "player"), number(_G.UnitAttackSpeed, "player")
    local low, high = damage and damage[1], damage and damage[2]
    if type(low) == "number" and type(high) == "number" and high > 0 and speed and speed > 0 then
        known.swingDps, known.weaponSpeed = (low + high) / 2 / speed, speed
    end
    local ranged = ns.Readable(_G.UnitRangedDamage, "player") -- speed, low, high
    if ranged and type(ranged[1]) == "number" and type(ranged[2]) == "number" and type(ranged[3]) == "number" then
        local shoots = ranged[1] > 0 and ranged[3] > 0
        known.rangedDps = shoots and (ranged[2] + ranged[3]) / 2 / ranged[1] or nil -- nil: nothing to shoot with
        known.rangedSpeed = shoots and ranged[1] or nil
    end
end

-- The sheet's own numbers the model (Model.lua) starts from, kept with the character like the rates:
--   known.sheet = { ap, crit, haste, main = { low, high, speed }, off = ..., mod, rap, rangedCrit,
--     rangedHaste, shot = { low, high, speed }, spellPower = { [school] = n }, healing, spellCrit,
--     manaMax, mp5Casting, power }
-- (wow-ui-source forever, Camelot/PaperDollFrame.lua and PaperDollFrameStats.lua: UnitAttackPower,
-- GetCritChance, GetMeleeHaste, UnitDamage's seven answers, UnitAttackSpeed, UnitRangedAttackPower,
-- GetRangedCritChance, GetRangedHaste, GetSpellBonusDamage(2..7), GetSpellBonusHealing,
-- GetSpellCritChance, UnitPowerMax(unit, 0), GetManaRegen.) A number the client keeps to itself leaves
-- what was known; `sheet.told` only once the ones every role needs were told.
local SPELL_SCHOOLS = { holy = 2, fire = 3, nature = 4, frost = 5, shadow = 6, arcane = 7 }
local POWER_NAMES = { [0] = "mana", [1] = "rage", [3] = "energy" }

local function readSheet()
    local sheet = type(known.sheet) == "table" and known.sheet or {}
    known.sheet = sheet
    local function sum(fn)
        local answer = ns.Readable(fn, "player")
        if answer and type(answer[1]) == "number" then
            return answer[1] + (type(answer[2]) == "number" and answer[2] or 0) + (type(answer[3]) == "number" and answer[3] or 0)
        end
        return nil
    end
    local ap, crit = sum(_G.UnitAttackPower), number(_G.GetCritChance)
    -- UnitDamage answers seven: low, high, the off hand's low and high, two bonuses, and what the swing
    -- is multiplied by (ns.Readable keeps six)
    local damage
    if type(_G.UnitDamage) == "function" then
        local ok, low, high, offLow, offHigh, _, _, percent = pcall(_G.UnitDamage, "player")
        if ok and not ns.AnySecret(low, high, offLow, offHigh, percent) then
            damage = { low, high, offLow, offHigh, nil, nil, percent }
        end
    end
    local speeds = ns.Readable(_G.UnitAttackSpeed, "player")
    if not ap or not crit or not damage or not speeds or type(damage[1]) ~= "number" or type(damage[2]) ~= "number"
        or type(speeds[1]) ~= "number" or speeds[1] <= 0 then
        return false
    end
    sheet.ap, sheet.crit = ap, crit
    sheet.haste = number(_G.GetMeleeHaste) or 0
    sheet.main = { low = damage[1], high = damage[2], speed = speeds[1] }
    if type(damage[3]) == "number" and type(damage[4]) == "number" and damage[4] > 0 and type(speeds[2]) == "number" and speeds[2] > 0 then
        sheet.off = { low = damage[3], high = damage[4], speed = speeds[2] }
    else
        sheet.off = nil
    end
    sheet.mod = type(damage[7]) == "number" and damage[7] > 0 and damage[7] or 1
    sheet.rap = sum(_G.UnitRangedAttackPower) or sheet.rap
    sheet.rangedCrit = number(_G.GetRangedCritChance) or sheet.rangedCrit
    sheet.rangedHaste = number(_G.GetRangedHaste) or sheet.rangedHaste or 0
    local shot = ns.Readable(_G.UnitRangedDamage, "player") -- speed, low, high
    if shot and type(shot[1]) == "number" and type(shot[2]) == "number" and type(shot[3]) == "number" then
        sheet.shot = shot[1] > 0 and shot[3] > 0 and { low = shot[2], high = shot[3], speed = shot[1] } or nil
    end
    local power = {}
    for school, index in pairs(SPELL_SCHOOLS) do
        power[school] = number(_G.GetSpellBonusDamage, index)
    end
    if power.nature then
        sheet.spellPower = power
    end
    sheet.healing = number(_G.GetSpellBonusHealing) or sheet.healing
    sheet.spellCrit = number(_G.GetSpellCritChance) or sheet.spellCrit
    sheet.spellPen = number(_G.GetSpellPenetration) or sheet.spellPen or 0
    sheet.expertise = number(_G.GetExpertise) or sheet.expertise or 0 -- per cent, as the sheet shows it
    -- your own health and armor: what survival is measured by against a player
    sheet.health = number(_G.UnitHealthMax, "player") or sheet.health
    local armor = ns.Readable(_G.UnitArmor, "player") -- base, effective, ...
    if armor and type(armor[2]) == "number" then
        sheet.armor = armor[2]
    end
    sheet.manaMax = number(_G.UnitPowerMax, "player", 0) or sheet.manaMax
    local regen = ns.Readable(_G.GetManaRegen)
    if regen and type(regen[2]) == "number" then
        sheet.mp5Casting = regen[2] * 5
        -- and while NOT casting: what runs between casts more than five seconds apart (Model: the rule)
        sheet.mp5Idle = type(regen[1]) == "number" and regen[1] * 5 or nil
    end
    local kind = number(_G.UnitPowerType, "player")
    sheet.power = POWER_NAMES[kind or -1] or sheet.power
    sheet.told = true
    return true
end

-- What stands between you and a hit, as the sheet shows it - a tank's survival starts from it
-- (Model.TankTable):
--   known.guard = { health, armor, dodge, parry, block (per cents), blockValue, defense }
-- Nothing where the sheet kept its health or its dodge to itself: the set is then weighed by the
-- starting weights.
local function readGuard()
    local health, dodge = number(_G.UnitHealthMax, "player"), number(_G.GetDodgeChance)
    if not health or health <= 0 or not dodge then
        known.guard = nil
        return
    end
    local armor = ns.Readable(_G.UnitArmor, "player") -- base, effective, ...
    local defense = ns.Readable(_G.UnitDefense, "player") -- your own, what gear adds
    known.guard = {
        health = health, dodge = dodge,
        armor = armor and type(armor[2]) == "number" and armor[2] or 0,
        parry = number(_G.GetParryChance) or 0, block = number(_G.GetBlockChance) or 0,
        blockValue = number(_G.GetShieldBlock) or 0,
        defense = defense and type(defense[1]) == "number" and (defense[1] + (type(defense[2]) == "number" and defense[2] or 0)) or nil,
    }
end

Rates.stats = { asked = 0, answered = 0 }

-- ANOTHER SHEET IN PLACE OF YOURS (a built character, Built.lua): while one is in use nothing is asked of
-- the game and nothing of yours is written over. Rates.Use(nil) puts your own back.
local own
function Rates.Use(other)
    if type(other) == "table" then
        own = own or known
        known = other
    elseif own then
        known, own = own, nil
    end
    Rates.known = known
    return known
end

function Rates.Borrowed()
    return own ~= nil
end

-- Ask the client for everything again. True when the sheet answered; false when it kept its numbers to
-- itself and the rates stand as they were.
function Rates.Refresh()
    if own then
        if ns.Built then
            ns.Built.Dress() -- (a built character in a player's gear: its sheet with the pieces that are read by now)
        end
        return true -- (a built character's sheet: nothing of it is asked of the game)
    end
    Rates.stats.asked = Rates.stats.asked + 1
    local have = {}
    for name, index in pairs(STAT_INDEX) do
        have[name] = effective(index)
        if not have[name] then
            return false
        end
    end
    for name, value in pairs(have) do
        known[name] = value
    end
    local level = number(UnitLevel, "player")
    keep("level", level)
    keep("hpPerSta", number(_G.UnitHPPerStamina, "player"))
    keep("spellCritPerInt", perPoint(_G.GetSpellCritChanceFromStat, STAT_INDEX.int, have.int, 100))
    keep("critPerAgi", perPoint(_G.GetCritChanceFromStat, STAT_INDEX.agi, have.agi, 100))
    keep("apPerStr", perPoint(_G.GetAttackPowerForStat, STAT_INDEX.str, have.str))
    keep("apPerAgi", perPoint(_G.GetAttackPowerForStat, STAT_INDEX.agi, have.agi))
    keep("rapPerAgi", perPoint(_G.GetRangedAttackPowerForStat, STAT_INDEX.agi, have.agi))
    -- Intellect: nothing for most; where the sheet counts a talent here, its number stands before the
    -- talent's words
    keep("apPerInt", perPoint(_G.GetAttackPowerForStat, STAT_INDEX.int, have.int))
    keep("rapPerInt", perPoint(_G.GetRangedAttackPowerForStat, STAT_INDEX.int, have.int))
    swings()
    readSheet()
    readGuard()
    local dodge = number(_G.GetDodgeChanceFromAttribute)
    if dodge and have.agi > 0 then
        known.dodgePerAgi = dodge * 100 / have.agi
    end
    if type(known.rating) ~= "table" then
        known.rating = {}
    end
    for kind, source in pairs(RATINGS) do
        local constant = _G[source[1]]
        local rate = ratingRate(type(constant) == "number" and constant or source[2])
        if rate then
            known.rating[kind] = rate
        end
    end
    -- Spirit: mana a second, not casting and casting, for the Spirit you have
    local regen = ns.Readable(_G.GetManaRegenFromSpirit)
    local idle, casting = regen and regen[1], regen and regen[2]
    if type(idle) == "number" and idle > 0 and have.spi > 0 and level then
        local readings = sample(level, have.spi, have.int, idle)
        local each, fits, rule = Rates.SpiritRule(readings, ns.class, have.spi, idle)
        known.mp5PerSpirit, known.spiritFits, known.spiritRule = each * 5, fits, rule
        if type(casting) == "number" then
            -- as the sheet has it NOW: a buff of the moment may be in it (Rates.FightShare)
            known.castingShare, known.spiritRegen = casting / idle, idle
        end
    end
    -- your chance to hit over the base, as the sheet adds it up (Camelot's PaperDollFrame: the rating's
    -- per cent + the hit modifier - talents and gear are both in it): known.hit = { meleeHit, ... }
    if type(known.hit) ~= "table" then
        known.hit = {}
    end
    for kind, source in pairs({
        meleeHit = { "CR_HIT_MELEE", 6, _G.GetHitModifier }, rangedHit = { "CR_HIT_RANGED", 7, _G.GetRangedHitModifier or _G.GetHitModifier },
        spellHit = { "CR_HIT_SPELL", 8, _G.GetSpellHitModifier },
    }) do
        local constant = _G[source[1]]
        local rated = number(_G.GetCombatRatingBonus, type(constant) == "number" and constant or source[2])
        local flat = number(source[3])
        if type(_G.GetCombatRatingBonus) ~= "function" then
            rated = 0
        end
        if type(source[3]) ~= "function" then
            flat = 0
        end
        if rated and flat then
            known.hit[kind] = rated + flat
        end
    end
    known.told = true
    Rates.stats.answered = Rates.stats.answered + 1
    return true
end

-- Were the sheet's numbers ever told for this character? Without them nothing can be weighed.
function Rates.Ready()
    return known.told == true
end
