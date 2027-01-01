-- Logs: what the top kills of Forever's public logs show for your spec - the best logged damage a second
-- on a raid boss, and what the players behind those kills cast. The data is Data/Logs.lua (generated:
-- tools/gen_logs.py); this file only looks things up in it.
--
-- THE USER'S ASKS (2026-12-27): "deep trawl through the warcraft forever public logs available for dps
-- specs and really tailor our rotations, consumes, buffs, etc. to what is actually being used", and
-- "would be cool to show the 100 parse in a fight is this much dps and set that as like the max
-- percentile".
--
-- WHAT A LOGGED NUMBER IS: a raid kill, fully buffed, with consumables, the raid's debuffs on the boss and
-- often more than one enemy in reach. It is the top of what the spec does there - not what a set does in a
-- dungeon or alone. Your number is set against it as a share ("74% of the best logged"); a place among
-- all players cannot be said, since only the hundred best kills of a boss were read.
local _, ns = ...

local Logs = {}
ns.Logs = Logs

-- The logs' spec a tab stands for: [class] = { [role key] = spec }. A tab that is a spec of its own is
-- that spec; a tab that is a way of fighting (a hunter's Ranged) goes by the spec you are in (BY_SPEC).
Logs.TABS = {
    SHAMAN = { melee = "Enhancement", caster = "Elemental" },
    DRUID = { caster = "Balance", cat = "Feral" },
    MAGE = { frost = "Frost", fire = "Fire", arcane = "Arcane" },
    WARLOCK = { affliction = "Affliction", demonology = "Demonology", destruction = "Destruction" },
    PRIEST = { shadow = "Shadow" },
    ROGUE = { combat = "Combat", assassination = "Assassination", subtlety = "Subtlety" },
    WARRIOR = { arms = "Arms", fury = "Fury" },
    PALADIN = { melee = "Retribution" },
}
-- a hunter's tabs are ways of fighting: the spec is the one you are in (its name as the game gives it)
Logs.BY_SPEC = {
    HUNTER = { ["beast mastery"] = "BeastMastery", marksmanship = "Marksmanship", survival = "Survival" },
}
Logs.BY_SPEC_ROLES = { HUNTER = { ranged = true, weave = true, melee = true } }

local function data()
    local held = ns.LogData
    return type(held) == "table" and type(held.specs) == "table" and held or nil
end

-- The key of the logs' spec for this class, tab and (a hunter's) spec in use: "SHAMAN/Enhancement" - nil
-- where the logs have none (a healer, a tank, a tab that is no spec of the logs').
function Logs.SpecKey(class, roleKey, specName)
    if type(class) ~= "string" or type(roleKey) ~= "string" then
        return nil
    end
    local spec = Logs.TABS[class] and Logs.TABS[class][roleKey] or nil
    if not spec and Logs.BY_SPEC[class] and Logs.BY_SPEC_ROLES[class][roleKey] then
        spec = type(specName) == "string" and Logs.BY_SPEC[class][string.lower(specName)] or nil
    end
    return spec and (class .. "/" .. spec) or nil
end

-- What the logs hold for a spec: { key, name ("Enhancement"), kills, ranks, parses, casts } - nil: none
function Logs.Spec(class, roleKey, specName)
    local key, held = Logs.SpecKey(class, roleKey, specName), data()
    local spec = key and held and held.specs[key] or nil
    if type(spec) ~= "table" then
        return nil
    end
    return { key = key, name = string.match(key, "/(.+)$"), kills = spec.kills or 0, ranks = spec.ranks or 0,
        luck = type(spec.luck) == "number" and spec.luck > 0 and spec.luck or nil,
        parses = type(spec.parses) == "table" and spec.parses or {}, casts = type(spec.casts) == "table" and spec.casts or {} }
end

-- The best logged kills of a boss by this spec: { best, tenth, fiftieth, hundredth (damage a second),
-- seconds (the median kill's length), boss (its name), spec, read (the day the logs were read), luck (how
-- many spreads out the luckiest kill read of this spec was: below), others (the per cent of the damage that
-- landed on other enemies than the one most hit, in the kills read of it - nil under a tenth), enemies (how
-- many enemies took a twentieth or more of it in those kills - nil for one) } - nil
-- where the logs have no such boss for the spec. encounter: the fight's id (a target's "enc:<id>").
function Logs.Parse(class, roleKey, encounter, specName)
    local spec = Logs.Spec(class, roleKey, specName)
    local row = spec and type(encounter) == "number" and spec.parses[encounter] or nil
    if type(row) ~= "table" or type(row[1]) ~= "number" or row[1] <= 0 then
        return nil
    end
    local held = data()
    return { best = row[1], tenth = row[2], fiftieth = row[3], hundredth = row[4], seconds = row[5],
        others = type(row[6]) == "number" and row[6] > 0 and row[6] or nil,
        enemies = type(row[7]) == "number" and row[7] >= 2 and row[7] or nil,
        boss = type(held.bosses) == "table" and held.bosses[encounter] or nil, spec = spec.name, read = held.read, luck = spec.luck }
end

-- Your number against the best logged: the share of it, 0 to 1 and above (nil without both).
function Logs.Share(number, parse)
    if type(number) ~= "number" or type(parse) ~= "table" or type(parse.best) ~= "number" or parse.best <= 0 then
        return nil
    end
    return number / parse.best
end

-- What the top kills cast: { { name, perMinute (0: not something cast - swings, a proc), share (per cent
-- of the damage) }, ... } the biggest share first, and by name in small letters - nil: none for the spec
function Logs.Casts(class, roleKey, specName)
    local spec = Logs.Spec(class, roleKey, specName)
    if not spec or #spec.casts == 0 then
        return nil
    end
    local list, byName = {}, {}
    for _, row in ipairs(spec.casts) do
        if type(row) == "table" and type(row[1]) == "string" then
            local entry = { name = row[1], perMinute = tonumber(row[2]) or 0, share = tonumber(row[3]) or 0 }
            list[#list + 1] = entry
            byName[string.lower(entry.name)] = entry
        end
    end
    return list, byName, spec
end

------------------------------------------------------------------------
-- For the window: the target's row, its tooltip, '/ll model', the saved report
------------------------------------------------------------------------
local DOT = "\194\183" -- the dot between your number and its share of the best logged

local function number(value)
    return ns.Window and ns.Window.Number and ns.Window.Number(value) or tostring(math.floor(value + 0.5))
end

local function specInUse()
    local specs = ns.Talents and ns.Talents.Specs() or nil
    local spec = type(specs) == "table" and specs[specs.active] or nil
    return type(spec) == "table" and type(spec.name) == "string" and spec.name or nil
end

-- the fight ids a target stands for: a single boss ("enc:<id>", and its other ids) - none for anything else
local function encountersOf(key)
    local id = type(key) == "string" and tonumber(string.match(key, "^enc:(%d+)$")) or nil
    if not id then
        return {}
    end
    local list = { id }
    for _, choice in ipairs(ns.Loadout and ns.Loadout.Bosses and ns.Loadout.Bosses() or {}) do
        if choice.id == id and type(choice.ids) == "table" then
            for _, other in ipairs(choice.ids) do
                list[#list + 1] = other
            end
        end
    end
    return list
end

-- The best logged kills of the boss a view's set is against, by the spec its tab stands for: Logs.Parse's
-- - nil unless the number is damage a second and the target a raid boss the logs hold for that spec.
-- key: another target's than the one in use (a whole raid's picked boss: "enc:<id>")
function Logs.Of(view, key)
    if type(view) ~= "table" or not view.ready or type(view.role) ~= "table" or view.role.unit ~= "DPS" or not ns.Loadout then
        return nil
    end
    local spec = specInUse()
    for _, encounter in ipairs(encountersOf(key or ns.Loadout.TargetKey())) do
        local parse = Logs.Parse(ns.class, view.roleKey, encounter, spec)
        if parse then
            return parse
        end
    end
    return nil
end

-- How many enemies the top kills of a boss show in reach, for the spec a tab stands for: 2 to
-- Logs.ENEMIES_MOST - nil for a boss that stands alone, a target that is no boss, a spec the logs do not
-- hold. (Loadout.Enemies: the count in use until you pick your own.) key: the target's ("enc:<id>")
Logs.ENEMIES_MOST = 4
function Logs.Enemies(class, roleKey, key)
    if not data() or type(key) ~= "string" or not string.find(key, "^enc:") then
        return nil
    end
    local spec = specInUse()
    for _, encounter in ipairs(encountersOf(key)) do
        local parse = Logs.Parse(class, roleKey, encounter, spec)
        if parse then
            return parse.enemies and math.min(Logs.ENEMIES_MOST, math.floor(parse.enemies + 0.5)) or nil
        end
    end
    return nil
end

-- "74% of best logged 1171" - what stands beside the set's number on the target's row (his pick,
-- 2026-12-27: "On the target row"). Nil without a number or a parse.
--
-- THE LUCKIEST FIGHT. A best logged kill is a lucky kill, so where the set's luck is known (Loadout.Luck) it
-- is your LUCKIEST fight that is set against it - "luckiest 982 = 84% of best logged 1171" (his picks,
-- 2026-12-27: "Row compares your lucky kill"; "sim to 50th percentile of luck but also be able to achieve
-- 100th (based on data not 100% crit rate)"). How lucky "luckiest" is comes from the logs themselves
-- (a spec's `luck`, tools/gen_logs.py): how many spreads above the usual the crit share of the luckiest kill
-- read of the spec stood. luckiest: that number of yours (the average plus so many spreads of its luck).
function Logs.RowWords(value, parse, luckiest)
    if type(luckiest) == "number" and Logs.Share(luckiest, parse) then
        return "luckiest " .. number(luckiest) .. " = " .. math.floor(Logs.Share(luckiest, parse) * 100 + 0.5) .. "% of best logged " .. number(parse.best)
    end
    local share = Logs.Share(value, parse)
    if not share then
        return nil
    end
    return math.floor(share * 100 + 0.5) .. "% of best logged " .. number(parse.best)
end
Logs.DOT = DOT

-- What that is, for the row's tooltip and '/ll model'. enemies: how many your number counts in reach
function Logs.Lines(parse, enemies)
    if type(parse) ~= "table" then
        return {}
    end
    local seconds = type(parse.seconds) == "number" and parse.seconds or 0
    local lines = {
        "Best logged kill of " .. tostring(parse.boss or "this boss") .. " by " .. tostring(parse.spec) .. ": " .. number(parse.best)
            .. " DPS (10th best " .. number(parse.tenth) .. ", 50th " .. number(parse.fiftieth) .. ", 100th " .. number(parse.hundredth)
            .. "; the usual kill took " .. math.floor(seconds / 60) .. ":" .. string.format("%02d", seconds % 60) .. ").",
        "A logged kill is a raid's: every buff, consumables, the raid's debuffs on the boss, often more than one enemy in reach. "
            .. "Tick the buffs and debuffs you raid with to set your number against it. Public logs read " .. tostring(parse.read) .. ".",
    }
    -- a fight with more than one enemy (the weekly round of 2026-12-31: up to 46% of a spec's logged damage on
    -- Bandalar, 43% on Umbrinoth is on other enemies): said, because a set's number is against one
    if type(parse.others) == "number" and parse.others > 0 then
        table.insert(lines, 2, "In the kills read of it " .. number(parse.others)
            .. "% of the damage landed on other enemies than the one most hit; your number "
            .. (type(enemies) == "number" and enemies >= 2 and ("counts " .. enemies .. " enemies in reach.")
                or "is against one enemy ('/ll enemies')."))
    end
    return lines
end

-- "Stormstrike 7.1, Fire Nova 6.8, ..." - what the top kills cast a minute (what is not cast is left out)
function Logs.CastWords(class, roleKey, specName)
    local list, _, spec = Logs.Casts(class, roleKey, specName)
    if not list then
        return nil
    end
    local said = {}
    for _, row in ipairs(list) do
        if row.perMinute > 0 then
            said[#said + 1] = row.name .. " " .. string.format("%.1f", row.perMinute)
        end
    end
    if #said == 0 then
        return nil
    end
    return "What the top logged kills of " .. spec.name .. " cast, a minute: " .. table.concat(said, ", ") .. "."
end

-- For the saved report: the model's uses a minute beside the logs', spell by spell, and the parse - so the
-- two can be set side by side from a saved file.
function Logs.Report(view)
    if type(view) ~= "table" or not view.ready then
        return nil
    end
    local spec = specInUse()
    local list, byName, held = Logs.Casts(ns.class, view.roleKey, spec)
    local parse = Logs.Of(view)
    if not list and not parse then
        return nil
    end
    local out = { spec = held and held.key or nil, parse = parse, set = type(view.model) == "table" and view.model.set or nil, rows = {} }
    -- your luckiest fight as the target's row sets it against the best kill, and your level: what
    -- tools/gen_gaps.py makes a measured row of (docs/SIM_GAPS.md)
    local luck = parse and type(parse.luck) == "number" and type(out.set) == "number" and ns.Loadout and ns.Loadout.Luck(view) or nil
    out.luckiest = luck and type(luck.sd) == "number" and out.set + parse.luck * luck.sd or nil
    out.level = ns.Level()
    local seen = {}
    for _, part in ipairs(type(view.model) == "table" and type(view.model.parts) == "table" and view.model.parts or {}) do
        if type(part.name) == "string" then
            local logged = byName and byName[string.lower(part.name)] or nil
            seen[string.lower(part.name)] = true
            out.rows[#out.rows + 1] = { name = part.name, perMinute = type(part.uses) == "number" and part.uses * 60 or nil,
                share = type(out.set) == "number" and out.set > 0 and type(part.amount) == "number" and part.amount / out.set * 100 or nil,
                loggedPerMinute = logged and logged.perMinute or nil, loggedShare = logged and logged.share or nil }
        end
    end
    for _, row in ipairs(list or {}) do
        if not seen[string.lower(row.name)] then
            out.rows[#out.rows + 1] = { name = row.name, loggedPerMinute = row.perMinute, loggedShare = row.share, notInModel = true }
        end
    end
    return out
end

------------------------------------------------------------------------
-- WHAT THE LOGS SHOW AND NOBODY EXPLAINS (the weekly logs round, 2026-12-30: "focus on blind spots").
-- A buff, a debuff on the boss or a spell that is in the top kills and that nothing we have read says
-- anything about is listed in Data/Logs.lua by its spell id (`learn`: id -> the name the logs give it).
-- THE GAME KNOWS what each does: its own description is read here and goes into the saved report
-- (`learn`), so the next round can say what the thing is. Read only - nothing is counted from it.
--   { told, waiting, spells = { [id] = { name, text } } }      nil: no list, or a client without the call
------------------------------------------------------------------------
local askedFor = {}
function Logs.Learn()
    local held = type(ns.LogData) == "table" and ns.LogData.learn or nil
    if type(held) ~= "table" or type(C_Spell) ~= "table" or type(C_Spell.GetSpellDescription) ~= "function" then
        return nil
    end
    local out = { told = 0, waiting = 0, spells = {} }
    for id, name in pairs(held) do
        local text = ns.ReadableString(ns.First(C_Spell.GetSpellDescription, id))
        if text and text ~= "" then
            out.spells[id] = { name = name, text = text }
            out.told = out.told + 1
        else
            out.spells[id] = { name = name }
            out.waiting = out.waiting + 1
            -- the client sends a spell's words when asked: once a session
            if not askedFor[id] and type(C_Spell.RequestLoadSpellData) == "function" then
                askedFor[id] = true
                pcall(C_Spell.RequestLoadSpellData, id)
            end
        end
    end
    return out
end
-- asked early, so the words are there by the time a report is taken
ns:On("PLAYER_ENTERING_WORLD", function()
    Logs.Learn()
end)
