-- A BUILT CHARACTER: yourself as another class at a level you choose.
-- (The user, 2026-12-28: "can i make it so i can view myself as another class at a desired level?" - his
-- picks: "A built character" - base stats from a table, the spells that class trains by that level read
-- from the game by their ids, no talents at first, all of it marked approximate - and "BiS only".)
--
-- STEP ONE, what this file does today: THE PROBE (and the stats a built character starts from, below). Every number of the addon comes from the character you
-- are logged in on (its sheet, its spellbook's words). Whether the game also tells the words, the cast
-- time, the cost and the cooldown of a spell of ANOTHER class - asked by its id - was never seen. So
-- '/ll as <class> <level>' asks exactly that, for the highest rank of every spell the class has trained by
-- the level (Data\ClassSpells.lua), and keeps what the game told in the saved file (cdb.built, and
-- report.built with '/ll diag'). The view itself is built on what this shows.
--
-- Getters only: nothing is set, bought, cast or shown. The talent tree's part of the record (`api`) asks
-- how many specs and tree nodes the game names for the class and never opens a view loadout.
local _, ns = ...
local Built = {}
ns.Built = Built

Built.CLASSES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
Built.ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
-- the game's class ids
Built.CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
Built.WAIT = 2 -- seconds until the second look: the game sends a spell's words a moment after it is asked
Built.TEXT_MOST = 240 -- of a spell's words in the saved file
Built.NAMES_MOST = 8 -- names in one chat line
Built.stats = { probes = 0 }

local round = 0

-- "rogue", " Rogue " -> "ROGUE"; nil for what is no class (no guessing from a part of a name)
function Built.Class(word)
    if type(word) ~= "string" then
        return nil
    end
    local key = string.upper(string.match(word, "^%s*(.-)%s*$"))
    return Built.CLASSES[key] and key or nil
end

-- The spells a class has trained by a level: of each the highest rank, in the table's order.
-- { { name, tab, flags, rank, id, level }, ... }, or nil and why.
function Built.Ranks(class, level)
    if type(class) ~= "string" or not Built.CLASSES[class] then
        return nil, "no class '" .. tostring(class) .. "'"
    end
    if type(level) ~= "number" or level < 1 or level > 60 or level % 1 ~= 0 then
        return nil, "a level from 1 to 60"
    end
    local spells = type(ns.ClassSpells) == "table" and ns.ClassSpells[class] or nil
    if type(spells) ~= "table" then
        return nil, "no spell list for the class"
    end
    local list = {}
    for _, spell in ipairs(spells) do
        local ranks, best = spell[4], nil
        for at = 1, #ranks - 2, 3 do
            if ranks[at + 2] <= level and (not best or ranks[at] > ranks[best]) then
                best = at
            end
        end
        if best then
            list[#list + 1] = { name = spell[1], tab = spell[2], flags = spell[3], rank = ranks[best], id = ranks[best + 1], level = ranks[best + 2] }
        end
    end
    return list
end

------------------------------------------------------------------------
-- WHAT IT STARTS FROM: the class's row at the level, plus what the race adds (Data\ClassStats.lua).
-- Level 60 is what WoWSims Forever measured on Forever; under it the rows are Classic's (the user,
-- 2026-12-28: "Read the table") and NOT CHECKED ON FOREVER - `classic` says which a row is.
------------------------------------------------------------------------
local STAT_KEYS = { "str", "agi", "sta", "int", "spi", "health", "mana" }
local rowsOf = {} -- [the table's string of a class] = its sixty rows, split once

local function statsTable()
    local data = ns.ClassStats
    if type(data) ~= "table" or type(data.levels) ~= "table" or type(data.races) ~= "table" or type(data.canBe) ~= "table" then
        return nil
    end
    return data
end

-- "night elf", "NIGHTELF", " Orc " -> the race's key; nil for what is no race
function Built.Race(word)
    local data = statsTable()
    if not data or type(word) ~= "string" then
        return nil
    end
    local want = string.lower(string.gsub(word, "%s+", ""))
    for key, race in pairs(data.races) do
        if string.lower(key) == want or string.lower(string.gsub(race.name or "", "%s+", "")) == want then
            return key
        end
    end
    return nil
end

-- the races the class can be on Forever: { { key, name }, ... } in the table's order
function Built.Races(class)
    local data = statsTable()
    local keys = data and data.canBe[class or ""] or nil
    if type(keys) ~= "table" then
        return nil
    end
    local out = {}
    for index, key in ipairs(keys) do
        out[index] = { key = key, name = data.races[key] and data.races[key].name or key }
    end
    return out
end

-- { class, race, level, str, agi, sta, int, spi (the race's points in, its per cents not), health and mana
--   (the class's base, before Stamina and Intellect), percent = { [stat] = the racials' per cent }, classic }
-- or nil and why.
function Built.Stats(class, race, level)
    if type(class) ~= "string" or not Built.CLASSES[class] then
        return nil, "no class '" .. tostring(class) .. "'"
    end
    if type(level) ~= "number" or level < 1 or level > 60 or level % 1 ~= 0 then
        return nil, "a level from 1 to 60"
    end
    local data = statsTable()
    if not data then
        return nil, "no stats table"
    end
    local raceRow = type(race) == "string" and data.races[race] or nil
    if type(raceRow) ~= "table" then
        return nil, "no race '" .. tostring(race) .. "'"
    end
    local can = false
    for _, key in ipairs(data.canBe[class] or {}) do
        can = can or key == race
    end
    if not can then
        return nil, "a " .. (raceRow.name or race) .. " cannot be a " .. Built.CLASSES[class]
    end
    local text = data.levels[class]
    if type(text) ~= "string" then
        return nil, "no stats for the class"
    end
    local rows = rowsOf[text]
    if not rows then
        rows = {}
        for row in string.gmatch(text, "[^;]+") do
            local numbers = {}
            for number in string.gmatch(row, "[^,]+") do
                numbers[#numbers + 1] = tonumber(number)
            end
            rows[#rows + 1] = numbers
        end
        rowsOf[text] = rows
    end
    local row = rows[level]
    if not row or #row < #STAT_KEYS then
        return nil, "no stats for the level"
    end
    local out = { class = class, race = race, level = level, classic = level < 60, percent = {}, points = {},
        side = raceRow.side, raceName = raceRow.name or race }
    for chance, points in pairs(type(raceRow.points) == "table" and raceRow.points or {}) do
        out.points[chance] = points
    end
    for index, key in ipairs(STAT_KEYS) do
        out[key] = row[index] + (index <= 5 and type(raceRow.add) == "table" and raceRow.add[index] or 0)
    end
    for stat, percent in pairs(type(raceRow.percent) == "table" and raceRow.percent or {}) do
        -- (a gnome's Expansive Mind is mana for some classes only)
        if not (race == "Gnome" and stat == "mana" and not (type(data.gnomeMana) == "table" and data.gnomeMana[class])) then
            out.percent[stat] = percent
        end
    end
    return out
end

------------------------------------------------------------------------
-- ITS SHEET: what Rates.lua would have read off the character sheet, worked out of the stats by the class's
-- rules (Data\ClassStats.lua, `rules`) - naked, no talents, no buffs. The same table as Rates.known.
--   attack power    a level * a + b + Strength * c + Agility * d (Classic's formulas)
--   crit            the class's base + Agility * what a point gives at the level (+ a race's point)
--   health          the class's base + the first 20 Stamina + what a point gives for the rest (yours: 15 on
--                   Forever, both characters of the user's), + a race's per cent
--   mana            the class's base + the first 20 Intellect + 15 a point for the rest
--   Spirit          mana while not casting only (no talents: nothing of it runs on in a fight). What a point
--                   gives falls with the level on Forever: 1.25 mana per 5 s at 21, 0.625 at 60 (the user's two
--                   characters, 2026-12-27) - a straight line between them here. A guess.
-- `mine`: your own rates - what is the same for every class is taken from them (a rating's per cent, health
-- a point of Stamina).
------------------------------------------------------------------------
Built.HP_PER_STA = 15
Built.FIST_SPEED = 2
Built.POWER_PER_DPS = 14 -- attack power for one damage a second
Built.CRIT_FLOOR = 0.25 -- under level 25: never fewer points for a per cent than this share of level 25's
Built.SPIRIT = { { 21, 1.25 }, { 60, 0.625 } }
Built.RATING = { meleeCrit = 1 / 14, rangedCrit = 1 / 14, spellCrit = 1 / 14, meleeHit = 0.1, rangedHit = 0.1, spellHit = 0.1,
    meleeHaste = 0.1, rangedHaste = 0.1, spellHaste = 0.1, dodge = 1 / 12, parry = 1 / 15, block = 0.2 }
local SCHOOLS = { "holy", "fire", "nature", "frost", "shadow", "arcane" }

-- per cent for one point of a stat at a level: the POINTS FOR A PER CENT run in a straight line between two
-- levels of the table, and under the first the first line runs on (down to a floor)
function Built.Rate(list, levels, level)
    if type(list) ~= "table" or type(levels) ~= "table" or #levels < 2 or (list[1] or 0) <= 0 then
        return 0
    end
    if level >= levels[#levels] then
        return list[#levels]
    end
    local at = 1
    while at < #levels - 1 and level > levels[at + 1] do
        at = at + 1
    end
    local low, high = 1 / list[at], 1 / list[at + 1]
    local points = low + (high - low) * (level - levels[at]) / (levels[at + 1] - levels[at])
    return 1 / math.max(points, Built.CRIT_FLOOR / list[1])
end

function Built.SpiritMp5(level)
    local low, high = Built.SPIRIT[1], Built.SPIRIT[2]
    local share = math.max(0, math.min(1, (level - low[1]) / (high[1] - low[1])))
    return low[2] + (high[2] - low[2]) * share
end

function Built.Known(class, race, level, mine)
    local stats, why = Built.Stats(class, race, level)
    if not stats then
        return nil, why
    end
    local data = statsTable()
    local rule = type(data.rules) == "table" and data.rules[class] or nil
    if type(rule) ~= "table" or type(rule.ap) ~= "table" then
        return nil, "no rules for the class"
    end
    mine = type(mine) == "table" and mine or {}
    local function shown(stat)
        return math.floor(stats[stat] * (1 + (stats.percent[stat] or 0) / 100))
    end
    local str, agi, sta, int, spi = shown("str"), shown("agi"), shown("sta"), shown("int"), shown("spi")
    local hpPerSta = type(mine.hpPerSta) == "number" and mine.hpPerSta > 0 and mine.hpPerSta or Built.HP_PER_STA
    local critPerAgi = Built.Rate(rule.critAgi, data.critLevels, level)
    local spellCritPerInt = Built.Rate(rule.critInt, data.critLevels, level)
    local dodgePerAgi = critPerAgi * (rule.dodgeTwice and 2 or 1)
    local ap = level * rule.ap[1] + rule.ap[2] + str * rule.ap[3] + agi * rule.ap[4]
    local rap = rule.rap and (level * rule.rap[1] + rule.rap[2] + agi * rule.rap[3]) or 0
    local crit = (rule.crit or 0) + agi * critPerAgi + (stats.points.crit or 0)
    local spellCrit = (rule.spellCrit or 0) + int * spellCritPerInt + (stats.points.crit or 0)
    local health = math.floor((stats.health + math.min(sta, 20) + hpPerSta * math.max(0, sta - 20)) * (1 + (stats.percent.health or 0) / 100))
    local mana = 0
    if rule.power == "mana" then
        mana = math.floor((stats.mana + math.min(int, 20) + 15 * math.max(0, int - 20)) * (1 + (stats.percent.mana or 0) / 100))
    end
    local perSpirit = mana > 0 and Built.SpiritMp5(level) or 0
    local armor = agi * 2
    local fist = ap / Built.POWER_PER_DPS * Built.FIST_SPEED
    local shot = rap / Built.POWER_PER_DPS * Built.FIST_SPEED
    local rating = {}
    for kind, rate in pairs(Built.RATING) do
        local own = type(mine.rating) == "table" and mine.rating[kind] or nil
        rating[kind] = type(own) == "number" and own > 0 and own or rate
    end
    local power = {}
    for _, school in ipairs(SCHOOLS) do
        power[school] = 0
    end
    return {
        built = true, told = true, level = level, str = str, agi = agi, sta = sta, int = int, spi = spi,
        hpPerSta = hpPerSta, critPerAgi = critPerAgi, spellCritPerInt = spellCritPerInt, dodgePerAgi = dodgePerAgi,
        apPerStr = rule.ap[3], apPerAgi = rule.ap[4], rapPerAgi = rule.rap and rule.rap[3] or 0, apPerInt = 0, rapPerInt = 0,
        mp5PerSpirit = perSpirit, spiritRule = "a built character's: between two readings of the user's", castingShare = 0,
        spiritRegen = spi * perSpirit / 5,
        swingDps = fist / Built.FIST_SPEED, weaponSpeed = Built.FIST_SPEED,
        rangedDps = rule.rap and shot / Built.FIST_SPEED or nil, rangedSpeed = rule.rap and Built.FIST_SPEED or nil,
        rating = rating, hit = { meleeHit = 0, rangedHit = 0, spellHit = 0 },
        sheet = { told = true, ap = ap, crit = crit, haste = 0, mod = 1,
            -- (bare hands, worth what the attack power alone lands: the set's weapon comes on top - Model.Apply)
            main = { low = fist, high = fist, speed = Built.FIST_SPEED },
            rap = rap, rangedCrit = crit, rangedHaste = 0,
            shot = rule.rap and { low = shot, high = shot, speed = Built.FIST_SPEED } or nil,
            spellPower = power, healing = 0, spellCrit = spellCrit, spellPen = 0, expertise = 0,
            health = health, armor = armor, manaMax = mana, mp5Casting = 0, mp5Idle = spi * perSpirit, power = rule.power },
        guard = { health = health, armor = armor, dodge = (rule.dodge or 0) + agi * dodgePerAgi + (stats.points.dodge or 0),
            parry = rule.parry or 0, block = rule.block or 0, blockValue = 0, defense = level * 5 },
    }
end

------------------------------------------------------------------------
-- THE SWITCH. While a built character is chosen (ns.as), the three things every module reads "you" from
-- are ITS: ns.class, ns.cdb (settings of its own, kept for the session - a few are yours all the same:
-- the target, the place, the kill times, the Sources ticks) and Rates.known (its sheet). Nothing is owned
-- (Pool), no talents (Talents), no pet, no buff is "on you", the spells are that class's by their ids
-- (Spells.Known) - each of those modules asks ns.as. Built.Leave() puts yours back.
------------------------------------------------------------------------
local SHARED = { target = true, targets = true, place = true, against = true, encounters = true, bosses = true,
    sourcesOff = true, swaps = true, built = true, as = true }
local held -- your own: { class, cdb } while a built character is chosen
local profiles = {} -- [class] = its settings, for the session

local spellAsks -- (Built.Spells) { since, [spell id] = true }: what the game was asked to tell, and since when
local function forget()
    spellAsks = nil
    if ns.Spells then ns.Spells.Forget() end
    if ns.Pool then ns.Pool.Forget() end
    if ns.Upgrades then
        ns.Upgrades.ForgetBis()
        ns.Upgrades.ForgetJob()
    end
    if ns.WorldBuffs then ns.WorldBuffs.Forget() end
    if ns.Talents then ns.Talents.Forget() end -- (fires TALENTS_CHANGED: the views are worked out again)
    ns:Fire("CHOICE_CHANGED")
end

function Built.Active()
    return type(ns.as) == "table" and ns.as or nil
end

-- your own settings, whoever the set is worked out for
function Built.Own()
    return held and held.cdb or ns.cdb
end

-- the race a class is built as where none is named: your own where it can be that class, else its first
function Built.DefaultRace(class)
    local races = Built.Races(class)
    if not races then
        return nil
    end
    local own = ns.Readable(_G.UnitRace, held and "player" or "player")
    local token = own and ns.ReadableString(own[2]) or nil
    local data = statsTable()
    for _, race in ipairs(races) do
        local row = data.races[race.key]
        if token and (race.key == token or (type(row) == "table" and row.token == token)) then
            return race.key
        end
    end
    return races[1].key
end

function Built.Leave()
    if not held then
        return false
    end
    ns.class, ns.cdb, ns.as = held.class, held.cdb, nil
    held = nil
    ns.Rates.Use(nil)
    if ns.Loadout then
        ns.Loadout.SetMode("mine")
    end
    forget()
    return true
end

-- View as a built character. True, or nil and why (and whoever was chosen stays).
-- gear: { [inventory slot] = item link } - what it wears (a player you inspected: Built.Inspect); without
-- it the character owns nothing and the view is BiS only.
function Built.Enter(class, race, level, gear)
    local ownRates = held and held.rates or ns.Rates.known
    local known, why = Built.Known(class, race, level, ownRates)
    if not known then
        return nil, why
    end
    if not held then
        held = { class = ns.class, cdb = ns.cdb, rates = ns.Rates.known }
    end
    local own = held.cdb
    local profile = profiles[class]
    if not profile then
        profile = setmetatable({}, {
            __index = function(_, key)
                if SHARED[key] and type(held) == "table" and type(held.cdb) == "table" then
                    return held.cdb[key]
                end
            end,
            __newindex = function(self, key, value)
                if SHARED[key] and type(held) == "table" and type(held.cdb) == "table" then
                    held.cdb[key] = value
                else
                    rawset(self, key, value)
                end
            end,
        })
        profiles[class] = profile
    end
    local stats = Built.Stats(class, race, level)
    ns.as = { class = class, race = race, level = level, side = stats.side, raceName = stats.raceName,
        className = Built.CLASSES[class], classic = stats.classic, naked = known,
        gear = type(gear) == "table" and next(gear) ~= nil and gear or nil }
    ns.class, ns.cdb = class, profile
    ns.Rates.Use(nil)
    ns.Rates.Use(known)
    if type(own) == "table" then
        own.as = { class = class, race = race, level = level } -- (the last one chosen: where the menu starts)
    end
    -- (the game's list has to be read once for BiS: Built.Say gives the window's warning with it)
    Built.firstRead = ns.Upgrades and not ns.Upgrades.BisWhole() or false
    if ns.Loadout then
        -- nothing owned: the best there is to get. In a player's own gear: their set first, BiS a click away
        ns.Loadout.SetMode(ns.as.gear and "mine" or "bis")
    end
    forget()
    return true
end

-- who it is, in words: "a level 29 Orc Rogue"
function Built.Words(as)
    as = as or ns.as
    if type(as) ~= "table" then
        return nil
    end
    return "a level " .. tostring(as.level) .. " " .. tostring(as.raceName or as.race) .. " " .. tostring(as.className or as.class)
end

Built.NOTE = "A built character: its stats from a table (under level 60 Classic's, not checked on Forever), that class's spells as the"
    .. " game tells them, no talents, no pet, nothing owned. Approximate - good for comparing gear, not for a parse."
Built.NOTE_GEAR = "A built character in a player's gear: its stats from a table (under level 60 Classic's, not checked on Forever) plus what"
    .. " it wears, that class's spells as the game tells them - and no talents, no pet, no buffs, which the game does not tell of"
    .. " another player. Approximate, and lower than their real number."

-- YOUR TARGET (the user, 2026-12-28: "also to be able to sim 'as target'"): the class, race and level of the
-- player you have targeted - { class, race, level, guessed } or nil and why. Its name is never kept.
function Built.FromTarget()
    if ns.First(_G.UnitExists, "target") ~= true then
        return nil, "you have no target"
    end
    if ns.First(_G.UnitIsPlayer, "target") ~= true then
        return nil, "your target is not a player"
    end
    local told = ns.Readable(_G.UnitClass, "target")
    local class = told and ns.ReadableString(told[2]) or nil
    if not class or not Built.CLASSES[class] then
        return nil, "the game did not tell your target's class"
    end
    local level = ns.Number(_G.UnitLevel, "target")
    if not level or level < 1 then
        return nil, "the game did not tell your target's level"
    end
    local data = statsTable()
    if not data then
        return nil, "no stats table"
    end
    local raceTold = ns.Readable(_G.UnitRace, "target")
    local name, token = raceTold and ns.ReadableString(raceTold[1]) or nil, raceTold and ns.ReadableString(raceTold[2]) or nil
    local race
    for key, row in pairs(data.races) do
        if token and (key == token or row.token == token) then
            race = key
        end
    end
    race = race or (name and Built.Race(name)) or nil
    local can = false
    for _, each in ipairs(Built.Races(class) or {}) do
        can = can or each.key == race
    end
    local guessed
    if not can then
        race, guessed = Built.DefaultRace(class), true
    end
    return { class = class, race = race, level = math.min(60, math.floor(level)), guessed = guessed }
end

------------------------------------------------------------------------
-- A PLAYER'S OWN GEAR (the user, 2026-12-28: "Read their gear"). '/ll as target' asks the game to inspect
-- the player (NotifyInspect - the game's own inspecting, out of a fight) and reads the link of what each
-- slot holds. Their name is never asked for; talents and buffs the game does not tell of another player.
--   Built.Inspect(done)   done(gear) or done(nil, why); true when the game was asked and the answer is awaited
--   Built.Worn()          what the built character wears, as the pieces the search knows ("worn")
--   Built.Dress()         its sheet WITH what it wears: the naked sheet (Built.Known) plus every worn piece's
--                         outputs (Worth.Outputs, as for any piece) - made again when a piece is read later
------------------------------------------------------------------------
Built.INSPECT_WAIT = 3 -- seconds the game has to answer
Built.INSPECT_SETTLE = 0.5 -- seconds from its answer to the reading: the links fill in a moment after
local asking -- { guid, done }: the inspect that is awaited

-- WHAT THE GAME TELLS OF AN INSPECTED PLAYER'S TALENTS (the user, 2026-12-30: "when i ll 'as' someone like a
-- target i expect it to have their gear and spec"). Forever's own inspect window has no talents page
-- (Blizzard_InspectUI, Camelot: character, PvP, guild), so whether the client tells them at all is not
-- known: this asks the three ways another client tells them and keeps only WHETHER each answered - for the
-- record of the run (Built.KeepRun), never a name.
local function inspectTalents()
    local out = {}
    local generate = type(C_Traits) == "table" and C_Traits.GenerateInspectImportString or nil
    if type(generate) == "function" then
        local told = ns.ReadableString(ns.First(generate, "target"))
        out.import = told and #told or false -- (how long the build's string is; false: none told)
    end
    if type(_G.GetInspectSpecialization) == "function" then
        out.spec = ns.Number(_G.GetInspectSpecialization, "target") or false
    end
    local id = type(Constants) == "table" and type(Constants.TraitConsts) == "table" and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or nil
    if type(id) == "number" and type(C_Traits) == "table" and type(C_Traits.GetConfigInfo) == "function" then
        local info = ns.First(C_Traits.GetConfigInfo, id)
        out.config = type(info) == "table" and (type(info.treeIDs) == "table" and #info.treeIDs or 0) or false
    end
    return out
end

local function readGear(pending)
    local gear, count = {}, 0
    for _, slot in ipairs(ns.Pool.SLOTS) do
        local link = ns.ReadableString(ns.First(_G.GetInventoryItemLink, "target", slot.id))
        if link then
            gear[slot.id], count = link, count + 1
        end
    end
    local talents = inspectTalents()
    -- (the game keeps an inspected player in mind until told otherwise: let go of it, unless its own
    -- inspect window is up)
    local shown = type(_G.InspectFrame) == "table" and type(_G.InspectFrame.IsShown) == "function" and ns.First(_G.InspectFrame.IsShown, _G.InspectFrame)
    if not shown and type(_G.ClearInspectPlayer) == "function" then
        pcall(_G.ClearInspectPlayer)
    end
    if count == 0 then
        pending.done(nil, "the game told none of your target's pieces", talents)
    else
        pending.done(gear, nil, talents)
    end
end

-- THE LAST RUNS OF '/ll as target', kept with the account (asRuns; the report's `asRuns`): what was asked for
-- and what came of it - class, race, level, how many pieces were read, why none were, the role and the view
-- it opened on, what the game told of their talents. Never a name, never a GUID.
Built.RUNS_KEPT = 5
function Built.KeepRun(who, gear, problem, talents)
    if type(ns.db) ~= "table" or type(who) ~= "table" then
        return
    end
    local runs = type(ns.db.asRuns) == "table" and ns.db.asRuns or {}
    ns.db.asRuns = runs
    local pieces = 0
    for _ in pairs(type(gear) == "table" and gear or {}) do
        pieces = pieces + 1
    end
    runs[#runs + 1] = {
        at = type(date) == "function" and date("%Y-%m-%d %H:%M:%S") or nil,
        class = who.class, race = who.race, level = who.level, guessed = who.guessed and true or nil,
        pieces = pieces, problem = problem,
        entered = ns.as ~= nil and ns.as.class == who.class, -- (false: the view stayed what it was)
        role = ns.Loadout and ns.Loadout.RoleKey() or nil, mode = ns.Loadout and ns.Loadout.Mode() or nil,
        talents = type(talents) == "table" and next(talents) ~= nil and talents or nil,
    }
    while #runs > Built.RUNS_KEPT do
        table.remove(runs, 1)
    end
end

function Built.Inspect(done)
    if ns.inCombat or (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        done(nil, "not in a fight")
        return false
    end
    if type(_G.NotifyInspect) ~= "function" then
        done(nil, "this client has no inspecting")
        return false
    end
    if type(_G.CanInspect) == "function" and ns.First(_G.CanInspect, "target") ~= true then
        done(nil, "the game does not let you inspect your target (too far away?)")
        return false
    end
    local pending = { guid = ns.ReadableString(ns.First(_G.UnitGUID, "target")), done = done }
    asking = pending
    if not pcall(_G.NotifyInspect, "target") then
        asking = nil
        done(nil, "the game refused the inspect")
        return false
    end
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(Built.INSPECT_WAIT, function()
            ns.SafeCall(function()
                if asking == pending then
                    asking = nil
                    pending.done(nil, "the game did not answer the inspect")
                end
            end)
        end)
    end
    return true
end

ns:On("INSPECT_READY", function(_, guid)
    local pending = asking
    if not pending then
        return
    end
    -- (another addon's inspect answers here too: where both are told, it has to be the player asked about)
    local told = ns.ReadableString(guid)
    if pending.guid and told and told ~= pending.guid then
        return
    end
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(Built.INSPECT_SETTLE, function()
            ns.SafeCall(function()
                if asking == pending then
                    asking = nil
                    readGear(pending)
                end
            end)
        end)
    else
        asking = nil
        readGear(pending)
    end
end)

function Built.Worn()
    local as, list = Built.Active(), {}
    for _, slot in ipairs(as and as.gear and ns.Pool.SLOTS or {}) do
        local link = as.gear[slot.id]
        local piece = link and ns.Pool.Piece(link) or nil
        if piece then
            list[#list + 1] = { piece = piece, source = "worn", invSlot = slot.id, key = "worn:" .. slot.id, link = link }
        end
    end
    return list
end

local HANDS = { [16] = "main", [17] = "off", [18] = "ranged" }
local STATS = { "str", "agi", "sta", "int", "spi" }

-- the naked sheet with pieces on: every piece's outputs added (as the search adds a piece's), the weapons'
-- own damage in the hands' swings, the pieces' stat points in the five stats
function Built.Dressed(naked, worn)
    local delta, weapons, points = {}, {}, {}
    for _, candidate in ipairs(worn) do
        local piece = candidate.piece
        for output, amount in pairs(ns.Worth.Outputs(piece, naked, ns.Talents.NONE)) do
            if type(amount) == "number" then
                delta[output] = (delta[output] or 0) + amount
            end
        end
        for _, stat in ipairs(STATS) do
            local amount = type(piece.flat) == "table" and piece.flat[stat] or nil
            points[stat] = (points[stat] or 0) + (type(amount) == "number" and amount or 0)
        end
        local hand = HANDS[candidate.invSlot or 0]
        local dps = hand and type(piece.flat) == "table" and piece.flat.dps or nil
        if hand and type(dps) == "number" and dps > 0 then
            weapons[hand] = { dps = dps, speed = piece.speed }
        end
    end
    local after = ns.Model.Apply(ns.Model.StateOf(naked.sheet, naked, {}), delta, weapons)
    local known = {}
    for key, value in pairs(naked) do
        known[key] = value
    end
    local sheet = {}
    for key, value in pairs(naked.sheet) do
        sheet[key] = value
    end
    known.sheet, known.dressed = sheet, true
    for _, stat in ipairs(STATS) do
        known[stat] = naked[stat] + points[stat]
    end
    sheet.ap, sheet.crit, sheet.haste = after.ap, after.crit, after.haste
    sheet.rap, sheet.rangedCrit, sheet.rangedHaste = after.rap, after.rangedCrit, after.rangedHaste
    sheet.healing, sheet.spellCrit, sheet.spellPen, sheet.expertise = after.healing, after.spellCrit, after.spellPen, after.expertise
    sheet.manaMax, sheet.mp5Casting, sheet.mp5Idle = after.manaMax, after.mp5Casting, after.mp5Idle
    sheet.health, sheet.armor = after.health, after.armor
    sheet.spellPower = {}
    for school, amount in pairs(after.spellPower) do
        sheet.spellPower[school] = amount
    end
    known.hit = { meleeHit = after.hit, rangedHit = after.rangedHit, spellHit = after.spellHit }
    -- a hand's swing as a sheet shows it: the weapon's own damage and the attack power's, over its speed
    local function swing(hand, power, half)
        local told = after[hand]
        if type(told) ~= "table" or not weapons[hand] then
            return nil
        end
        local each = (told.dps + told.extra + power / Built.POWER_PER_DPS) * told.speed * told.mod * half
        return { low = each, high = each, speed = told.speed }
    end
    sheet.main = swing("main", after.ap, 1) or naked.sheet.main
    sheet.off = swing("off", after.ap, 0.5)
    sheet.shot = swing("ranged", after.rap, 1) or naked.sheet.shot
    known.swingDps, known.weaponSpeed = (sheet.main.low + sheet.main.high) / 2 / sheet.main.speed, sheet.main.speed
    if sheet.shot then
        known.rangedDps, known.rangedSpeed = (sheet.shot.low + sheet.shot.high) / 2 / sheet.shot.speed, sheet.shot.speed
    end
    local guard = naked.guard
    known.guard = { health = after.health, armor = after.armor, dodge = guard.dodge + (delta.dodge or 0),
        parry = guard.parry + (delta.parry or 0), block = guard.block + (delta.block or 0),
        blockValue = guard.blockValue + (delta.blockValue or 0), defense = guard.defense + (delta.defense or 0) }
    return known
end

-- Its sheet for what it wears now: made again when the pieces that could be read have changed (the game
-- tells an item it does not know yet a moment later). Asked for by Rates.Refresh, before every sum.
local dressing = false
function Built.Dress()
    local as = Built.Active()
    if not as or not as.gear or not as.naked or dressing then
        return
    end
    dressing = true
    local worn = Built.Worn()
    local parts = {}
    for index, candidate in ipairs(worn) do
        parts[index] = candidate.invSlot .. "=" .. candidate.link
    end
    local key = table.concat(parts, ";")
    if as.dressedKey ~= key then
        as.dressedKey, as.worn = key, #worn
        local known = Built.Dressed(as.naked, worn)
        ns.Rates.Use(nil)
        ns.Rates.Use(known)
    end
    dressing = false
end

-- The spells it has: the highest rank of each the class has trained by its level, read by id as your own
-- spellbook's are (Spells.ReadOne). `pending`: the game had no words yet for some - asked for, read again.
-- A spell is asked for ONCE, and waited for Built.SPELL_WAIT seconds from the first reading: a spell the game
-- never tells (one that is not in this game, one with no words) must not keep the list open for ever - it
-- was read anew at every sum, and asked for anew each time (2026-12-29: "stuck in a 'workign it out' loop").
Built.SPELL_WAIT = 5
function Built.Spells()
    local as = Built.Active()
    local rows = as and Built.Ranks(as.class, as.level) or nil
    local list, pending = {}, false
    if not rows or type(C_Spell) ~= "table" or type(C_Spell.GetSpellDescription) ~= "function" then
        return list, pending
    end
    local now = ns.Number(_G.GetTime) or 0
    if not spellAsks or now < spellAsks.since then
        spellAsks = { since = now }
    end
    local waiting = now - spellAsks.since < Built.SPELL_WAIT
    for _, row in ipairs(rows) do
        local info = ns.First(C_Spell.GetSpellInfo, row.id)
        local named = ns.ReadableString(ns.First(C_Spell.GetSpellName, row.id)) or (type(info) == "table" and ns.ReadableString(info.name)) or nil
        if named and named ~= row.name then
            Built.stats.other = (Built.stats.other or 0) + 1 -- the id is another spell here: left out
        else
            local spell = ns.Spells.ReadOne(row.id, row.name)
            if spell then
                spell.line, spell.rank, spell.level = row.tab, row.rank, row.level
                list[#list + 1] = spell
            else
                pending = waiting
                Built.stats.untold = (Built.stats.untold or 0) + 1
                if not spellAsks[row.id] then
                    spellAsks[row.id] = true
                    if type(C_Spell.RequestLoadSpellData) == "function" then
                        pcall(C_Spell.RequestLoadSpellData, row.id)
                    end
                end
            end
        end
    end
    return list, pending
end

-- Can it hold this kind of weapon (the game's item subclass)? Does it wear this kind of armor yet?
function Built.CanWield(class, sub)
    local data = statsTable()
    local rule = data and type(data.rules) == "table" and data.rules[class] or nil
    return type(rule) == "table" and type(rule.weapons) == "table" and rule.weapons[sub] == true
end

function Built.ArmorFrom(class, sub)
    local data = statsTable()
    local from = data and type(data.armorFrom) == "table" and data.armorFrom[sub] or nil
    return type(from) == "table" and from[class] or nil
end

-- the level two weapons open at for the class; nil where they never do
function Built.DualFrom(class)
    local data = statsTable()
    local rule = data and type(data.rules) == "table" and data.rules[class] or nil
    return type(rule) == "table" and rule.dual or nil
end

-- what the game says of one spell: its words, and what the model's own reader makes of them
local function look(row)
    local info = ns.First(C_Spell.GetSpellInfo, row.id)
    local named = ns.ReadableString(ns.First(C_Spell.GetSpellName, row.id))
        or (type(info) == "table" and ns.ReadableString(info.name)) or nil
    if named and named ~= row.name then
        -- the id is another spell to this client: its words are not this spell's
        row.told, row.namedAs = false, named
        return
    end
    local spell = ns.Spells.ReadOne(row.id, row.name, true)
    if not spell then
        row.told = false
        return
    end
    row.told = true
    row.text = string.sub(spell.text, 1, Built.TEXT_MOST)
    local parsed = type(spell.parsed) == "table" and spell.parsed or {}
    local function amount(part)
        if type(part) ~= "table" then
            return nil
        end
        local sum = (type(part.flat) == "number" and part.flat or 0) + (type(part.over) == "number" and part.over or 0)
        return sum > 0 and sum or nil
    end
    row.damage, row.heal = amount(parsed.damage), amount(parsed.heal)
    row.weapon = type(parsed.weapon) == "number" and parsed.weapon > 0 and parsed.weapon or nil
    row.finisher = ns.Spells.Finisher and ns.Spells.Finisher(spell.text) and true or nil
    row.cast, row.cooldown, row.cost, row.power = spell.cast, spell.cooldown, spell.cost, spell.power
    row.read = (row.damage or row.heal or row.weapon) and true or false
end

local function count(record)
    local told, read, late, other, untold = 0, 0, 0, 0, {}
    for _, row in ipairs(record.rows) do
        if row.told then
            told = told + 1
            read = read + (row.read and 1 or 0)
            late = late + (row.late and 1 or 0)
        elseif row.namedAs then
            other = other + 1
        else
            untold[#untold + 1] = row.name
        end
    end
    record.told, record.read, record.late, record.other, record.untold = told, read, late, other, untold
end

-- Would the game show another class's talent tree? Getters only (a view loadout is never opened here).
local function api(class)
    local out = {}
    local talents = type(C_ClassTalents) == "table" and C_ClassTalents or {}
    out.viewLoadout = type(talents.InitializeViewLoadout) == "function"
    local consts = type(Constants) == "table" and type(Constants.TraitConsts) == "table" and Constants.TraitConsts or {}
    out.viewConfig = ns.ReadableNumber(consts.VIEW_TRAIT_CONFIG_ID)
    local id = Built.CLASS_IDS[class]
    local info = type(C_SpecializationInfo) == "table" and C_SpecializationInfo or {}
    out.specs = ns.Number(info.GetNumSpecializationsForClassID, id) or ns.Number(_G.GetNumSpecializationsForClassID, id)
    out.spec = ns.Number(info.GetSpecializationInfoForClassID, id, 1) or ns.Number(_G.GetSpecializationInfoForClassID, id, 1)
    if out.spec then
        out.tree = ns.Number(talents.GetTraitTreeForSpec, out.spec)
    end
    if out.tree and type(C_Traits) == "table" then
        local nodes = ns.First(C_Traits.GetTreeNodes, out.tree)
        out.nodes = type(nodes) == "table" and #nodes or nil
    end
    return out
end

-- Ask the game for the spells of a class at a level. The record (kept in cdb.built) comes back at once;
-- `done(record)` is called when it is whole: after a second look where some spell had no words yet.
-- nil and why for what cannot be asked.
function Built.Probe(class, level, done)
    local rows, why = Built.Ranks(class, level)
    if not rows then
        return nil, why
    end
    if type(C_Spell) ~= "table" or type(C_Spell.GetSpellDescription) ~= "function" or not (ns.Spells and ns.Spells.ReadOne) then
        return nil, "the game has no spell API here"
    end
    round = round + 1
    local mine = round
    Built.stats.probes = Built.stats.probes + 1
    local record = { class = class, level = level, own = ns.class, ownLevel = ns.Number(_G.UnitLevel, "player"),
        at = ns.Number(_G.time), version = ns.version, asked = #rows, rows = rows, api = api(class) }
    if type(C_Spell.RequestLoadSpellData) == "function" then
        for _, row in ipairs(rows) do
            pcall(C_Spell.RequestLoadSpellData, row.id)
        end
    end
    for _, row in ipairs(rows) do
        look(row)
    end
    count(record)
    local waits = #record.untold > 0 and type(C_Timer) == "table" and type(C_Timer.After) == "function"
    record.waiting = waits and true or false
    local own = Built.Own()
    if type(own) == "table" then
        own.built = record
    end
    if waits then
        C_Timer.After(Built.WAIT, function()
            ns.SafeCall(function()
                if mine ~= round then
                    return -- a newer probe took its place
                end
                for _, row in ipairs(rows) do
                    if not row.told and not row.namedAs then
                        look(row)
                        row.late = row.told and true or nil
                    end
                end
                count(record)
                record.waiting = false
                if done then
                    done(record)
                end
            end)
        end)
    elseif done then
        done(record)
    end
    return record
end

------------------------------------------------------------------------
-- WOULD THE GAME TELL ANOTHER CLASS'S TALENTS? ('/ll as check talents <class>') A built character has no
-- talents, and its number is far below a real one's (the user, 2026-12-29: "theres no way a top geared sub
-- rogue would be doing 206 dps"); his pick: "A standard build per spec". Step one, as for its spells: ask
-- the game, keep what it said (cdb.builtTalents, in the report). The class's tree is read three ways, each
-- kept apart:
--   own     with YOUR talents' config
--   view    with the game's view config as it stands
--   opened  with a view loadout opened for that class at 60 - what the game does to show a talent link:
--           nothing of yours is changed. Not in a fight.
------------------------------------------------------------------------
Built.TALENT_SAMPLES = 8 -- talents kept whole in the record, to look at
local function told(value)
    if ns.IsSecret(value) then
        return nil
    end
    return value
end

function Built.TalentProbe(class)
    if not Built.CLASS_IDS[class or ""] then
        return nil, "no class"
    end
    if type(C_Traits) ~= "table" or type(C_ClassTalents) ~= "table" then
        return nil, "the game has no talent API here"
    end
    local record = { class = class, own = ns.class, at = ns.Number(_G.time), version = ns.version, api = api(class), ways = {} }
    local tree = record.api.tree
    local nodes = tree and ns.First(C_Traits.GetTreeNodes, tree) or nil
    if type(nodes) ~= "table" or ns.IsSecret(nodes) then
        return nil, "the game named no talent tree for the class"
    end
    record.tree, record.count, record.groups = tree, #nodes, {}
    local shown = ns.First(C_Traits.GetGroupDisplayInfoByTreeID, tree)
    for _, group in ipairs(type(shown) == "table" and shown or {}) do
        record.groups[#record.groups + 1] = type(group) == "table" and ns.ReadableString(group.name) or "?"
    end
    local function read(config, label)
        local way = { config = config, nodes = 0, entries = 0, texts = 0, spells = 0, samples = {} }
        for _, nodeID in ipairs(nodes) do
            local node = ns.First(C_Traits.GetNodeInfo, config, nodeID)
            local id = type(node) == "table" and told(node.ID) or nil
            if type(id) == "number" and id ~= 0 then
                way.nodes = way.nodes + 1
                local entry = type(node.entryIDs) == "table" and told(node.entryIDs[1]) or nil
                if entry then
                    way.entries = way.entries + 1
                    local text = ns.ReadableString(ns.First(C_Traits.GetTraitDescription, entry, 1))
                    if text and text ~= "" then
                        way.texts = way.texts + 1
                    end
                    local info = ns.First(C_Traits.GetEntryInfo, config, entry)
                    local definition = type(info) == "table" and told(info.definitionID) or nil
                    local said = definition and ns.First(C_Traits.GetDefinitionInfo, definition) or nil
                    local spell = type(said) == "table" and told(said.spellID) or nil
                    if spell then
                        way.spells = way.spells + 1
                    end
                    if #way.samples < Built.TALENT_SAMPLES then
                        way.samples[#way.samples + 1] = { node = nodeID, entry = entry, spell = spell, max = told(node.maxRanks),
                            name = spell and type(C_Spell) == "table" and ns.ReadableString(ns.First(C_Spell.GetSpellName, spell)) or nil,
                            text = text and string.sub(text, 1, 160) or nil }
                    end
                end
            end
        end
        record.ways[label] = way
    end
    local own = told(ns.First(C_ClassTalents.GetActiveConfigID))
    if own then
        read(own, "own")
    end
    local view = record.api.viewConfig
    if view then
        read(view, "view")
    end
    if not view or not record.api.viewLoadout or not record.api.spec then
        record.notOpened = "the game has no view loadout here"
    elseif ns.inCombat or ns.First(_G.InCombatLockdown) == true then
        record.notOpened = "in a fight"
    else
        record.opened = pcall(C_ClassTalents.InitializeViewLoadout, record.api.spec, 60) or nil
        if record.opened then
            read(view, "opened")
        else
            record.notOpened = "the game refused it"
        end
    end
    local kept = Built.Own()
    if type(kept) == "table" then
        kept.builtTalents = record
    end
    return record
end

function Built.TalentLines(record)
    local lines = { Built.CLASSES[record.class] .. " talents: a tree of " .. record.count .. " (" .. table.concat(record.groups, ", ") .. ")." }
    local function say(label, words)
        local way = record.ways[label]
        if way then
            lines[#lines + 1] = words .. ": " .. way.nodes .. " read, " .. way.texts .. " with words, " .. way.spells .. " with a spell."
        end
    end
    say("own", "With your own talents' config")
    say("view", "With the view as it stands")
    say("opened", "With a view opened for the class")
    if record.notOpened then
        lines[#lines + 1] = "no view was opened: " .. record.notOpened .. "."
    end
    lines[#lines + 1] = "/reload saves what the game told, for the report."
    return lines
end

local function names(list)
    local out = {}
    for index = 1, math.min(#list, Built.NAMES_MOST) do
        out[index] = list[index]
    end
    local text = table.concat(out, ", ")
    if #list > Built.NAMES_MOST then
        text = text .. " and " .. (#list - Built.NAMES_MOST) .. " more"
    end
    return text
end

-- the record in chat lines
function Built.Lines(record)
    local lines = { "As a " .. Built.CLASSES[record.class] .. " of level " .. record.level .. ": the game told " .. record.told .. " of "
        .. record.asked .. " spells, " .. record.read .. " with an amount the model can read." }
    if #record.untold > 0 then
        lines[#lines + 1] = "Not told: " .. names(record.untold)
    end
    if record.other > 0 then
        local others = {}
        for _, row in ipairs(record.rows) do
            if row.namedAs then
                others[#others + 1] = row.name
            end
        end
        lines[#lines + 1] = "Another spell under the id: " .. names(others)
    end
    lines[#lines + 1] = "/reload saves what the game told, for the report."
    return lines
end

-- '/ll as rogue 29 [race]', '/ll as target', '/ll as me', '/ll as check rogue 29' (the probe alone)
function Built.Say()
    local as = Built.Active()
    if not as then
        return
    end
    if as.gear then
        local pieces = 0
        for _ in pairs(as.gear) do
            pieces = pieces + 1
        end
        ns:Print("Viewing as " .. Built.Words(as) .. " in the " .. pieces .. (pieces == 1 and " piece" or " pieces") .. " it wears. "
            .. Built.NOTE_GEAR .. " Mine is their set, BiS the best they could get. '/ll as me' brings you back.")
    else
        ns:Print("Viewing as " .. Built.Words(as) .. ". " .. Built.NOTE .. " BiS only. '/ll as me' brings you back.")
    end
    if Built.firstRead and ns.Window and ns.Window.BIS_WARNING then
        ns:Print(ns.Window.BIS_WARNING)
        Built.firstRead = false
    end
end

local function usage()
    local classes = {}
    for index, class in ipairs(Built.ORDER) do
        classes[index] = Built.CLASSES[class]
    end
    ns:Print("/ll as <class> <level> [race] - for example '/ll as rogue 29' or '/ll as rogue 29 night elf'; '/ll as target' for the"
        .. " player you have targeted; '/ll as me' to be yourself again. Classes: " .. table.concat(classes, ", ") .. ".")
end

function Built.Command(rest)
    local text = string.match(rest or "", "^%s*(.-)%s*$")
    local low = string.lower(text)
    if low == "" then
        if Built.Active() then
            Built.Say()
        end
        usage()
        return
    end
    if low == "me" or low == "off" or low == "mine" or low == "myself" or low == "reset" then
        if Built.Leave() then
            ns:Print("You are yourself again.")
        else
            ns:Print("You are yourself already.")
        end
        return
    end
    if low == "target" then
        local who, why = Built.FromTarget()
        if not who then
            ns:Print("'/ll as target': " .. tostring(why) .. ".")
            return
        end
        -- what they wear is asked of the game first (the user, 2026-12-28: "Read their gear"); the view comes
        -- when it has answered - without their gear where it does not
        local function enter(gear, problem, talents)
            local ok, refused = Built.Enter(who.class, who.race, who.level, gear)
            if not ok then
                Built.KeepRun(who, gear, tostring(refused), talents)
                ns:Print("'/ll as target': " .. tostring(refused) .. ".")
                return
            end
            Built.KeepRun(who, gear, problem, talents)
            if who.guessed then
                ns:Print("(the game did not tell a race this class can be: taken as " .. tostring(ns.as.raceName) .. ")")
            end
            if not gear then
                ns:Print("Their gear was not read: " .. tostring(problem) .. ". This is the class's best in slot alone.")
            end
            Built.Say()
        end
        if Built.Inspect(enter) then
            ns:Print("Reading what your target wears: a moment.")
        end
        return
    end
    local talentsOf = string.match(low, "^check%s+talents%s+(%a+)$")
    if talentsOf then
        local class = Built.Class(talentsOf)
        if not class then
            ns:Print("no class '" .. talentsOf .. "'.")
            return
        end
        local record, why = Built.TalentProbe(class)
        if not record then
            ns:Print("'/ll as check talents': " .. tostring(why) .. ".")
            return
        end
        for _, line in ipairs(Built.TalentLines(record)) do
            ns:Print(line)
        end
        return
    end
    local check, word, number, raceWords = string.match(low, "^(check%s+)(%a+)%s+(%d+)%s*(.-)$")
    if not check then
        word, number, raceWords = string.match(low, "^(%a+)%s+(%d+)%s*(.-)$")
    end
    if not word then
        local only = string.match(low, "^(%a+)$")
        if only and not Built.Class(only) then
            ns:Print("no class '" .. only .. "'.")
        end
        usage()
        return
    end
    local class = Built.Class(word)
    if not class then
        ns:Print("no class '" .. word .. "'.")
        return
    end
    local level = tonumber(number)
    if check then
        local function say(record)
            for _, line in ipairs(Built.Lines(record)) do
                ns:Print(line)
            end
        end
        local record, why = Built.Probe(class, level, say)
        if not record then
            ns:Print("'/ll as check': " .. tostring(why) .. ".")
        elseif record.waiting then
            ns:Print("asking the game for " .. record.asked .. " " .. Built.CLASSES[class] .. " spells: a moment.")
        end
        return
    end
    local race
    if raceWords ~= "" then
        race = Built.Race(raceWords)
        if not race then
            ns:Print("no race '" .. raceWords .. "'.")
            return
        end
    else
        race = Built.DefaultRace(class)
    end
    local ok, why = Built.Enter(class, race, level)
    if not ok then
        ns:Print("'/ll as': " .. tostring(why) .. ".")
        return
    end
    Built.Say()
end

ns:RegisterCommand("as", "yourself as another class at a level - a built character, BiS only: '/ll as rogue 29', '/ll as rogue 29 night elf', '/ll as target' (the player you have targeted), '/ll as me' (yourself again)", Built.Command)
