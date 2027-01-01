-- Consumes: the food, flask, elixirs, scrolls and weapon oil or stone that add the most to the model's
-- number (the user, 2026-12-14: "can you include consumes in the kit for max hps/dps"; asked which,
-- first "the ones I own", then: "no actually it should be the ones in the game").
--
-- WHICH ONES: Data\Consumes.lua, a list of the game's consumables made from Wowhead's Forever lists
-- (tools/gen_consumes.py) - their ids and where each comes from, nothing more.
-- WHAT EACH GIVES is asked from the game: the item's own "Use:" line ("Use: Increases Agility by 25 and
-- chance to get a critical hit by 2% for 1 hour."), read once and kept with the settings
-- (LoadoutLabForeverDB.consumes) until the game's build changes. A line this file cannot read counts
-- for nothing - never a guess - and is kept for '/ll diag' (consumes.unread).
--
-- WHAT IS PICKED, each weighed by what it adds to the number with the set on (Model.Measure):
--   * one food ("well fed"), one flask, one oil or stone on the weapon, one of Blasted Lands' five
--     ("... when consumed": R.O.I.D.S., Gizzard Gum - Classic's rule, one at a time);
--   * elixirs: the best first, and none that raises a stat one already taken raises (two Agility
--     elixirs do not stack); scrolls the same among themselves; and so the rest among themselves - a
--     rum, a Juju, firewater ("other"). An elixir, a scroll and a drink of the same stat go together
--     (the user, 2026-12-19: "there is a 44 healing food, spirit drink/alchohol, +healing elixirs and
--     such, +25 spirit + 2% crit");
--   * an oil or stone takes the place of Windfury Weapon: it is picked only if it adds more;
--   * what is on you already (a buff of the item's name) is in your sheet's numbers: it is named, and
--     counted for nothing more; while you are "Well Fed" no food is proposed.
--   * a healing potion (the user, 2026-12-23: "can we also include appropriate level healing potions in
--     supplies"): the one that restores the most health of those your level can drink stands last in the
--     strip - something to carry. It adds nothing to the number, and is not counted in it.
-- Not known to this file: which elixirs the game lets you stack beyond that rule; what lasts under
-- five minutes (a potion you drink in a fight) is left out.
local _, ns = ...

local Consumes = {}
ns.Consumes = Consumes
Consumes.stats = { asked = 0, answers = 0, read = 0, unreadable = 0, picks = 0 }
Consumes.unread = {}
local UNREAD_MOST = 80
local PER_PASS = 30   -- unknown items asked of the game in one go
local MINUTES_LEAST = 5

------------------------------------------------------------------------
-- The words (plain strings in, plain tables out)
------------------------------------------------------------------------
local STATS = { strength = "str", agility = "agi", stamina = "sta", intellect = "int", intelligence = "int", spirit = "spi" }
local STAT_KEYS = { "str", "agi", "sta", "int", "spi" }
local N = "(%d[%d,%.]*)"

local function number(text)
    return tonumber((string.gsub(text or "", ",", "")))
end

-- each: { pattern, what the captures are } - tried in this order, and what one has read the next do
-- not see again
local RULES = {
    { "damage and healing by up to " .. N, { "spellPower" } }, -- Forever's wizard oils
    { "damage and healing done by magical spells and effects by up to " .. N, { "spellPower" } },
    { "healing done by up to " .. N .. " and damage done by up to " .. N .. " for all magical spells", { "healing", "spellDamage" } },
    { "damage done by magical spells and effects by up to " .. N, { "spellDamage" } },
    { "spell damage by up to " .. N, { "spellDamage" } },
    { "spell damage by " .. N, { "spellDamage" } },
    { "healing done by spells and effects by up to " .. N, { "healing" } },
    { "effect of healing spells by up to " .. N, { "healing" } },
    { "healing by up to " .. N, { "healing" } },
    -- Forever's own words: a meal's "gain 44 Healing Power", "22 Spell Damage", "20 Attack Power"
    { "healing power by " .. N, { "healing" } },
    { N .. " healing power", { "healing" } },
    { "spell power by " .. N, { "spellPower" } },
    { N .. " spell power", { "spellPower" } },
    { N .. " spell damage", { "spellDamage" } },
    { N .. " mana per 5 sec", { "mp5" } },
    { N .. " mana every 5 sec", { "mp5" } },
    { N .. " mana to the caster every 5 sec", { "mp5" } },
    { "maximum mana by " .. N, { "mana" } },
    { "maximum health by " .. N, { "health" } },
    { "critical strike with spells by " .. N .. "%%", { "%spellCrit" } },
    { "spell critical strike by " .. N .. "%%", { "%spellCrit" } },
    { "spell critical strike chance by " .. N .. "%%", { "%spellCrit" } },
    { "critical chance on a melee weapon by " .. N .. "%%", { "%physCrit" } },
    { "critical hit by " .. N .. "%%", { "%physCrit" } },
    { "critical strike chance by " .. N .. "%%", { "%physCrit" } },
    { "critical strike by " .. N .. "%%", { "%physCrit" } },
    { "chance to hit with spells by " .. N .. "%%", { "%spellHit" } },
    { "chance to hit by " .. N .. "%%", { "%physHit" } },
    { "attack speed by " .. N .. "%%", { "%physHaste" } },
    { "attack power by " .. N, { "ap" } },
    { N .. " attack power", { "ap" } },
    { "weapon damage by " .. N, { "weaponDamage" } },
    { "damage of a blunt weapon by " .. N, { "weaponDamage" } },
    { "damage of a sharp weapon by " .. N, { "weaponDamage" } },
    { "armor by " .. N, { "armor" } },
}

-- damage of one school alone ("Increases spell shadow damage by up to 40"): before the plain rules, so
-- that "shadow spell damage by up to 40" is not read as damage of every school
do
    local own = {}
    for school, field in pairs(ns.Items.SCHOOL_FIELD) do
        own[#own + 1] = { "spell " .. school .. " damage by up to " .. N, { field } }
        own[#own + 1] = { school .. " spell damage by up to " .. N, { field } }
        own[#own + 1] = { "damage done by " .. school .. " spells and effects by up to " .. N, { field } }
    end
    table.sort(own, function(a, b)
        return a[1] < b[1]
    end)
    for index, rule in ipairs(own) do
        table.insert(RULES, index, rule)
    end
end

-- What a consumable's "Use:" line gives, for as long as it lasts:
--   { kind = "food" | "flask" | "weapon" | "scroll" | "elixir" | "blasted" | "other", flat = {},
--     percent = {}, minutes, text }
-- name = the item's; lines = its tooltip's own lines (strings); subclass = Wowhead's, a hint (5 food and
-- drink, 3 flask, 9 oil or stone, 4 scroll, 2 elixir). Nil and why: "no use" (no "Use:" line), "short"
-- (nothing in it lasts five minutes), "nothing" (it lasts, and this file reads nothing in it).
--
-- THE CLIENT'S WORDS ARE NOT THE SCREEN'S (2026-12-19, his saved file: every elixir and flask down as
-- giving nothing, so none could be picked). A tooltip asked of the game comes with its grammar marks
-- still in it: an hour is "for 1 |4hour:hrs;", a cooldown "(6 |4Min:Min; Cooldown)". The marks are
-- put into plain words first, and a cooldown in brackets is taken out - it is not how long it lasts.
function Consumes.Parse(name, lines, subclass)
    local use
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        if type(line) == "string" and string.find(line, "^Use: ") then
            use = (use and (use .. " ") or "") .. string.sub(line, 6)
        end
    end
    if not use then
        return nil, "no use"
    end
    use = string.gsub(use, "|4([^:;|]*):[^;|]*;", "%1")
    local text = string.lower(use)
    text = string.gsub(text, "%s*%(%d[%d%.]* %a+ cooldown%)", "")
    local lowerName = string.lower(type(name) == "string" and name or "")
    -- A POISON ("Each strike has a 20% chance of poisoning the enemy which instantly inflicts 112 to 148 Nature
    -- damage." / "... for 108 Nature damage over 12 sec. Stacks up to 5 times on a single target."): its chance
    -- a strike and what it lands. One that deals nothing (it slows, it dulls) is not read as one.
    local chance = string.match(text, "each strike has an? " .. N .. "%% chance of poisoning the enemy")
    if chance and number(chance) then
        local low, high, school = string.match(text, "instantly inflicts " .. N .. " to " .. N .. " (%a+) damage")
        local over, overSchool, seconds = string.match(text, "for " .. N .. " (%a+) damage over " .. N .. " sec")
        local stacks = string.match(text, "stacks up to (%d+) times")
        local poison
        if low and number(low) and number(high) then
            poison = { chance = number(chance), hit = (number(low) + number(high)) / 2, school = school }
        elseif over and number(over) and number(seconds) and number(seconds) > 0 then
            poison = { chance = number(chance), over = number(over), seconds = number(seconds), stacks = tonumber(stacks) or 1, school = overSchool }
        end
        if poison then
            local minutes = string.match(text, "lasts for " .. N .. " min")
            return { kind = "poison", poison = poison, flat = {}, percent = {}, minutes = number(minutes) or 30, text = use }
        end
    end
    -- A rune: mana paid for in health, on a cooldown of its own beside the potions' ("Restores 900 to 1500
    -- mana at the cost of 600 to 1000 life."). A Dark or a Demonic Rune was used in 4 of 10 top kills of
    -- Forever's public logs (2026-12-27): the model counts the best one like a potion (Consumes.ManaRune).
    if string.find(text, "at the cost", 1, true) and not string.find(text, " mana over ", 1, true) then
        local low, high = string.match(text, "restores " .. N .. " to " .. N .. " mana")
        if not low then
            low = string.match(text, "restores " .. N .. " mana")
            high = low
        end
        local least, most = string.match(text, "at the cost of " .. N .. " to " .. N)
        if not least then
            least = string.match(text, "at the cost of " .. N)
            most = least
        end
        if low and number(low) and number(high) then
            local wait, unit = string.match(string.lower(use), "%((%d[%d%.]*) (%a+) cooldown%)")
            local seconds = tonumber(wait) and (string.sub(unit, 1, 3) == "min" and tonumber(wait) * 60 or tonumber(wait)) or 120
            return { kind = "rune", mana = (number(low) + number(high)) / 2, health = least and number(least) and (number(least) + number(most)) / 2 or 0,
                cooldown = seconds, flat = {}, percent = {}, minutes = 0, text = use }
        end
    end
    -- A mana potion: drunk in the fight, as often as its cooldown lets you - the model counts it
    -- (Loadout.Model; the user, 2026-12-19: "Count mana potions"). Not water (mana over a while), not a
    -- rune paid for in health (a cooldown of its own: above).
    if not string.find(text, " mana over ", 1, true) and not string.find(text, "at the cost", 1, true) then
        local low, high = string.match(text, "restores " .. N .. " to " .. N .. " mana")
        if not low then
            low = string.match(text, "restores " .. N .. " mana%.") -- (an oil's "restores 12 mana to the caster every 5 seconds" is none)
            high = low
        end
        if low and number(low) and number(high) then
            local wait, unit = string.match(string.lower(use), "%((%d[%d%.]*) (%a+) cooldown%)")
            local seconds = tonumber(wait) and (string.sub(unit, 1, 3) == "min" and tonumber(wait) * 60 or tonumber(wait)) or 120
            return { kind = "potion", mana = (number(low) + number(high)) / 2, cooldown = seconds, flat = {}, percent = {}, minutes = 0,
                text = use }
        end
    end
    -- A healing potion: health at once, nothing else ("Restores 1050 to 1750 health."). Not one that gives
    -- it over a while, not one that restores mana too (a rejuvenation potion shares the cooldown and is
    -- weaker at either), not a stone paid for in something, not a meal ("Restores 1 health. If you spend
    -- at least 10 seconds eating you will become well fed").
    if not string.find(text, " over ", 1, true) and not string.find(text, "mana", 1, true) and not string.find(text, "at the cost", 1, true)
        and not string.find(text, "well fed", 1, true) and not string.find(text, "eating", 1, true) then
        local low, high = string.match(text, "restores " .. N .. " to " .. N .. " health")
        if not low then
            low = string.match(text, "restores " .. N .. " health%.")
            high = low
        end
        if low and number(low) and number(high) then
            local wait, unit = string.match(string.lower(use), "%((%d[%d%.]*) (%a+) cooldown%)")
            local seconds = tonumber(wait) and (string.sub(unit, 1, 3) == "min" and tonumber(wait) * 60 or tonumber(wait)) or 120
            return { kind = "healing", health = (number(low) + number(high)) / 2, cooldown = seconds, flat = {}, percent = {}, minutes = 0,
                text = use }
        end
    end
    -- a meal says so, or restores something; a drink of the food list that does neither (a rum) is no meal
    local meal = string.find(text, "well fed", 1, true) or string.find(text, "eating", 1, true)
        or (subclass == 5 and string.find(text, "restores", 1, true))
    local kind = "other"
    if meal then
        kind = "food"
    elseif string.find(lowerName, "^flask") or string.find(text, "one flask", 1, true) or subclass == 3 then
        kind = "flask"
    elseif subclass == 9 or string.find(text, "applied to", 1, true) or string.find(text, "sharp weapon", 1, true)
        or string.find(text, "blunt weapon", 1, true) or string.find(text, "melee weapon", 1, true) then
        kind = "weapon"
    elseif string.find(lowerName, "^scroll") or subclass == 4 then
        kind = "scroll"
    elseif string.find(text, "when consumed", 1, true) then
        kind = "blasted"
    elseif subclass == 2 or string.find(lowerName, "elixir", 1, true) then
        kind = "elixir"
    end
    -- how long: the last length the line names ("... over 30 sec ... for 15 min" is 15 minutes)
    local minutes
    for amount, unit in string.gmatch(text, "(%d[%d%.]*) (%a+)") do
        local count = tonumber(amount)
        if count and (unit == "hour" or unit == "hours" or unit == "hr" or unit == "hrs") then
            minutes = count * 60
        elseif count and (unit == "min" or unit == "mins" or unit == "minute" or unit == "minutes") then
            minutes = count
        end
    end
    if not minutes or minutes < MINUTES_LEAST then
        return nil, "short"
    end
    -- food: only what being well fed gives ("Restores 2148 health over 30 sec" is the meal, not the
    -- buff); a food that words its bonus some other way is read whole
    local body = text
    if kind == "food" then
        local from = string.find(text, "well fed", 1, true) or string.find(text, " gain ", 1, true)
        body = from and string.sub(text, from) or text
    end
    local flat, percent, found = {}, {}, false
    local function add(key, amount)
        amount = number(amount)
        if not amount or amount <= 0 then
            return
        end
        found = true
        if string.sub(key, 1, 1) == "%" then
            key = string.sub(key, 2)
            percent[key] = (percent[key] or 0) + amount
        else
            flat[key] = (flat[key] or 0) + amount
        end
    end
    for _, rule in ipairs(RULES) do
        body = string.gsub(body, rule[1], function(first, second)
            add(rule[2][1], first)
            if rule[2][2] then
                add(rule[2][2], second)
            end
            return " # "
        end)
    end
    -- a stat it lowers ("... but decreases Intelligence by 5"): taken off, and never read as a gain
    for _, word in ipairs({ "decreases", "reduces", "lowers" }) do
        body = string.gsub(body, word .. " (%a+) by " .. N, function(one, amount)
            amount = number(amount)
            if STATS[one] and amount then
                flat[STATS[one]] = (flat[STATS[one]] or 0) - amount
            end
            return " # "
        end)
    end
    -- the five stats: "all stats by 10", "12 stamina and spirit", "strength and stamina by 20",
    -- "agility by 25", "20 strength"
    body = string.gsub(body, "all stats by " .. N, function(amount)
        for _, key in ipairs(STAT_KEYS) do add(key, amount) end
        return " # "
    end)
    body = string.gsub(body, N .. " (%a+) and (%a+)", function(amount, one, two)
        if STATS[one] and STATS[two] then
            add(STATS[one], amount)
            add(STATS[two], amount)
            return " # "
        end
    end)
    body = string.gsub(body, "(%a+) and (%a+) by " .. N, function(one, two, amount)
        if STATS[one] and STATS[two] then
            add(STATS[one], amount)
            add(STATS[two], amount)
            return " # "
        end
    end)
    body = string.gsub(body, "(%a+) by " .. N, function(one, amount)
        if STATS[one] then
            add(STATS[one], amount)
            return " # "
        end
    end)
    string.gsub(body, N .. " (%a+)", function(amount, one)
        if STATS[one] then
            add(STATS[one], amount)
        end
    end)
    if not found then
        return nil, "nothing"
    end
    return { kind = kind, flat = flat, percent = percent, minutes = minutes, text = use }
end

-- the stats a consumable raises, as one word list: two of a kind that share one do not stack
local function raises(parsed)
    local keys = {}
    for key, amount in pairs(parsed.flat) do
        if amount > 0 then keys[#keys + 1] = key end
    end
    for key in pairs(parsed.percent) do keys[#keys + 1] = "%" .. key end
    table.sort(keys)
    return keys
end

-- Of the candidates { { id, parsed, gain, ... }, ... } the ones to use together: one food, one flask,
-- one weapon buff, one of Blasted Lands' (each the best, if it adds anything), and of elixirs, of
-- scrolls and of the rest ("other": drinks, Jujus) the best first, none sharing a stat it RAISES with
-- one of its own kind already taken. The best first.
function Consumes.Choose(candidates)
    local sorted = {}
    for _, candidate in ipairs(candidates) do
        if candidate.gain > 0.0001 or candidate.on then
            sorted[#sorted + 1] = candidate
        end
    end
    table.sort(sorted, function(a, b)
        if (a.on and true or false) ~= (b.on and true or false) then
            return a.on and true or false -- what is on already is not to be replaced by this list
        end
        if a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return a.id < b.id
    end)
    local picked, single, taken = {}, {}, { elixir = {}, scroll = {}, other = {} }
    for _, candidate in ipairs(sorted) do
        local kind = candidate.parsed.kind
        if taken[kind] then
            local clash = false
            for _, key in ipairs(raises(candidate.parsed)) do
                clash = clash or taken[kind][key]
            end
            if not clash then
                for _, key in ipairs(raises(candidate.parsed)) do
                    taken[kind][key] = true
                end
                picked[#picked + 1] = candidate
            end
        elseif not single[kind] then
            single[kind] = true
            picked[#picked + 1] = candidate
        end
    end
    table.sort(picked, function(a, b)
        if a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return a.id < b.id
    end)
    return picked
end

------------------------------------------------------------------------
-- The list (Data\Consumes.lua)
------------------------------------------------------------------------
local parsedData

-- { { id, sub, need, side, classes, kind, name, zone }, ... }
function Consumes.Entries()
    if parsedData then
        return parsedData
    end
    local list = {}
    local data = type(ns.ConsumeData) == "table" and ns.ConsumeData or nil
    if data and type(data.items) == "string" then
        for entry in string.gmatch(data.items, "[^;]+") do
            local id, sub, need, side, classes, kind, name, zone = string.match(entry, "^(%d+),(%d+),(%d+),(%d+),(%d+),(%a),(%d+),(%d+)$")
            if id then
                list[#list + 1] = { id = tonumber(id), sub = tonumber(sub), need = tonumber(need), side = tonumber(side),
                    classes = tonumber(classes), kind = kind, name = tonumber(name), zone = tonumber(zone) }
            end
        end
    end
    parsedData = list
    return list
end

function Consumes.Forget()
    parsedData = nil
end

-- where one comes from, in words ("Crafted: Alchemy", "Vendor: Dirge Quikcleave, Tanaris")
function Consumes.Source(entry)
    local data = type(ns.ConsumeData) == "table" and ns.ConsumeData or {}
    local name = type(data.names) == "table" and data.names[entry.name] or nil
    local zone = type(data.zones) == "table" and data.zones[entry.zone] or nil
    local tag = ns.Upgrades and ns.Upgrades.KINDS[entry.kind] or "Other"
    local words = (name and zone and (name .. ", " .. zone)) or name or zone
    return words and (tag .. ": " .. words) or tag
end

------------------------------------------------------------------------
-- What each gives: asked of the game once, kept
------------------------------------------------------------------------
local FORMAT = 5              -- of the kept readings: a new one throws the old away (4: 2026-12-19, mana potions; 5: 2026-12-23, healing potions)
local TRIES = 6               -- how often an item whose "Use:" line is not there yet is looked at in a session
local waiting, tries, spells = {}, {}, {}

local function store()
    local db = ns.db
    if type(db) ~= "table" then
        return { items = {} }
    end
    -- "1.60.1 71309": a new build may have changed a consumable
    local told = ns.Readable(_G.GetBuildInfo)
    local build = told and (tostring(told[1]) .. " " .. tostring(told[2])) or "?"
    if type(db.consumes) ~= "table" or db.consumes.build ~= build or db.consumes.format ~= FORMAT or type(db.consumes.items) ~= "table" then
        db.consumes = { build = build, format = FORMAT, items = {}, unread = {} }
    end
    return db.consumes
end

local function textsOf(shown)
    local lines = type(shown) == "table" and shown.lines or nil
    local out = {}
    if ns.IsSecret(lines) or type(lines) ~= "table" then
        return out
    end
    for _, line in ipairs(lines) do
        local words = type(line) == "table" and line.leftText or nil
        if not ns.IsSecret(words) and type(words) == "string" and words ~= "" then
            out[#out + 1] = words
        end
    end
    return out
end

-- What the game says a consumable gives: the kept reading ({ kind, flat, percent, minutes, name, icon }),
-- false (nothing this file reads, or no such item), or nil while the game has not answered - `ask`
-- false: do not ask now.
function Consumes.Known(entry, ask)
    local kept = store().items
    local id = entry.id
    if kept[id] ~= nil then
        return kept[id]
    end
    if type(C_Item) ~= "table" then
        return false
    end
    local info = ns.Readable(C_Item.GetItemInfoInstant, id)
    if not info or info[1] == nil then
        kept[id] = false -- the game has no such item
        return false
    end
    if ask == false and not waiting[id] and not ns.First(C_Item.IsItemDataCachedByID, id) then
        return nil
    end
    local told = ns.Readable(C_Item.GetItemInfo, id)
    local name = told and ns.ReadableString(told[1])
    if not name then
        if not waiting[id] then
            waiting[id] = true
            Consumes.stats.asked = Consumes.stats.asked + 1
        end
        return nil
    end
    local lines = textsOf(type(C_TooltipInfo) == "table" and ns.First(C_TooltipInfo.GetHyperlink, "item:" .. id) or nil)
    -- The item is known before the words of its spell are: its tooltip then has no "Use:" line at all.
    -- That is "not told yet", never "gives nothing" (2026-12-15: his saved file had 437 of 474 down as
    -- giving nothing, Scroll of Stamina III beside a Stamina IV that had been read). The spell is asked
    -- for (C_Spell.RequestLoadSpellData) and the item looked at again when it has come.
    local spoken = false
    for _, line in ipairs(lines) do
        spoken = spoken or string.find(line, "^Use: ") ~= nil
    end
    if not spoken then
        tries[id] = (tries[id] or 0) + 1
        if tries[id] > TRIES then
            waiting[id] = nil
            return false -- for this session; not kept
        end
        waiting[id] = true
        local use = ns.Readable(C_Item.GetItemSpell, id)
        local spell = use and use[2]
        if type(spell) == "number" and type(C_Spell) == "table" and type(C_Spell.RequestLoadSpellData) == "function" and not spells[spell] then
            spells[spell] = true
            pcall(C_Spell.RequestLoadSpellData, spell)
        end
        return nil
    end
    waiting[id] = nil
    local parsed, why = Consumes.Parse(name, lines, entry.sub)
    if parsed then
        Consumes.stats.read = Consumes.stats.read + 1
        kept[id] = { kind = parsed.kind, flat = parsed.flat, percent = parsed.percent, minutes = parsed.minutes, name = name,
            mana = parsed.mana, health = parsed.health, cooldown = parsed.cooldown, poison = parsed.poison,
            minLevel = type(told[5]) == "number" and told[5] or nil,
            icon = (type(told[10]) == "number" or type(told[10]) == "string") and told[10] or info[5] }
    else
        Consumes.stats.unreadable = Consumes.stats.unreadable + 1
        kept[id] = false
        -- a "Use:" line that lasts and that nothing was read from: how this file learns Forever's wording
        -- (not what no role's number could use: a fishing lure, a tracker)
        for _, line in ipairs(lines) do
            local plain = string.lower(line)
            local beside = string.find(plain, "fishing", 1, true) or string.find(plain, "minimap", 1, true)
                or string.find(plain, "stealth", 1, true) or string.find(plain, "breathe", 1, true) or string.find(plain, "invisib", 1, true)
            if why == "nothing" and string.find(line, "^Use: ") and not beside and #Consumes.unread < UNREAD_MOST then
                local seen = { id = id, name = name, text = string.sub(line, 1, 220) }
                Consumes.unread[#Consumes.unread + 1] = seen
                local shelf = store()
                if type(shelf.unread) == "table" and #shelf.unread < UNREAD_MOST then
                    shelf.unread[#shelf.unread + 1] = seen -- kept, so that the saved file shows the wording
                end
            end
        end
    end
    return kept[id]
end

function Consumes.Waiting()
    local count = 0
    for _ in pairs(waiting) do
        count = count + 1
    end
    return count
end

local function settle()
    -- the answers come one by one, thirty to a round: the kit is worked out again once they have come,
    -- not for each (half a second after the first of a round)
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        if not Consumes.settling then
            Consumes.settling = true
            C_Timer.After(0.5, function()
                Consumes.settling = false
                ns.SafeCall(function()
                    ns:Fire("CONSUMES_CHANGED")
                end)
            end)
        end
    else
        ns:Fire("CONSUMES_CHANGED")
    end
end

ns:On("GET_ITEM_INFO_RECEIVED", function(_, id, success)
    if ns.AnySecret(id, success) or type(id) ~= "number" or not waiting[id] then
        return
    end
    Consumes.stats.answers = Consumes.stats.answers + 1
    if success == false then
        waiting[id] = nil
        store().items[id] = false
    end
    settle()
end)
ns:On("SPELL_DATA_LOAD_RESULT", function(_, spell)
    if ns.AnySecret(spell) or type(spell) ~= "number" or not spells[spell] then
        return
    end
    spells[spell] = nil
    settle()
end)

------------------------------------------------------------------------
-- What you have, what is on you
------------------------------------------------------------------------
-- how many of each item are in your bags: { [id] = count }
local function carried()
    local have = {}
    if ns.as then
        return have -- (a built character carries nothing)
    end
    local api = type(C_Container) == "table" and C_Container or nil
    if not api then
        return have
    end
    local last = type(NUM_TOTAL_EQUIPPED_BAG_SLOTS) == "number" and NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4
    for bag = 0, last do
        for slot = 1, ns.Number(api.GetContainerNumSlots, bag) or 0 do
            local info = ns.First(api.GetContainerItemInfo, bag, slot)
            local id, count = type(info) == "table" and info.itemID, type(info) == "table" and info.stackCount
            if not ns.AnySecret(id, count) and type(id) == "number" then
                have[id] = (have[id] or 0) + (type(count) == "number" and count or 1)
            end
        end
    end
    return have
end

-- (asked of the game once for the refresh under way - ns.Kept; nobody writes on what it hands out)
function Consumes.Carried()
    return ns.Kept("carried", carried)
end

-- the names of the buffs on you (lower case), where the client tells them: { [name] = true }
local function buffsOn()
    local names = {}
    if ns.as then
        return names -- (the buffs on YOU are in your sheet, not in a built character's)
    end
    local api = type(C_UnitAuras) == "table" and C_UnitAuras.GetAuraDataByIndex or nil
    if type(api) ~= "function" then
        return names
    end
    for index = 1, 40 do
        local aura = ns.First(api, "player", index, "HELPFUL")
        if type(aura) ~= "table" then
            break
        end
        local name = ns.ReadableString(aura.name)
        if name then
            names[string.lower(name)] = true
        end
    end
    return names
end

function Consumes.Buffs()
    return ns.Kept("buffs", buffsOn)
end

------------------------------------------------------------------------
-- POISONS (the user, 2026-12-29: "theres no way a top geared sub rogue would be doing 206 dps" - asked,
-- his pick: "Model them"). In the top kills of Forever's logs Deadly and Instant Poison are 14 to 16% of a
-- Combat or Assassination rogue's damage, 5 to 7% of a Subtlety rogue's. A poison sits on a weapon
-- beside its enchant (where a sharpening stone would sit: so who has poisons is not offered stones) and
-- is that weapon's chance on a hit - the model counts it like a piece's (state.itemProcs, by hand; never a
-- crit). Which ones: kept by hand (Classic's item ids), of each family the highest rank the level can use
-- - and only what the game tells under the family's name. What one does is its own tooltip's to say.
------------------------------------------------------------------------
Consumes.POISONS = {
    { name = "Instant Poison", ids = { 8928, 8927, 8926, 6950, 6949, 6947 } },
    { name = "Deadly Poison", ids = { 20844, 8985, 8984, 2893, 2892 } },
}
Consumes.POISON_CLASSES = { ROGUE = true }
Consumes.POISON_SOURCE = "Made with your Poisons skill."

-- the poisons you can use: { { id, known, family }, ... } - and how many the game has not told of yet
function Consumes.Poisons(level)
    local list, untold = {}, 0
    if not Consumes.POISON_CLASSES[ns.class or ""] then
        return list, untold
    end
    for _, family in ipairs(Consumes.POISONS) do
        for _, id in ipairs(family.ids) do
            local known = Consumes.Known({ id = id, sub = 0 }, true)
            if known == nil then
                untold = untold + 1
            elseif known and known.kind == "poison" and type(known.poison) == "table" and type(known.name) == "string"
                and string.sub(known.name, 1, #family.name) == family.name
                and (type(known.minLevel) ~= "number" or known.minLevel <= (level or 60)) then
                list[#list + 1] = { id = id, known = known, family = family.name }
                break
            end
        end
    end
    return list, untold
end

local function poisonProc(known, hand)
    local poison = known.poison
    return { name = known.name, kind = "chance", rate = poison.chance, flat = poison.hit, over = poison.over, seconds = poison.seconds,
        stacks = poison.stacks, school = poison.school or "nature", hand = hand, noCrit = true }
end

-- the state with a poison on a hand (main, off: an entry of Consumes.Poisons, or nil). The same stacking
-- poison on both is ONE poison on the enemy, kept up by the hits of both hands.
function Consumes.WithPoisons(state, main, off)
    local after = ns.Model.Copy(state)
    local procs = {}
    for _, proc in ipairs(type(state.itemProcs) == "table" and state.itemProcs or {}) do
        procs[#procs + 1] = proc
    end
    if main and off and main.id == off.id and main.known.poison.stacks then
        procs[#procs + 1] = poisonProc(main.known, nil)
    else
        if main then
            procs[#procs + 1] = poisonProc(main.known, "main")
        end
        if off then
            procs[#procs + 1] = poisonProc(off.known, "off")
        end
    end
    after.itemProcs = procs
    return after
end

------------------------------------------------------------------------
-- The pick
------------------------------------------------------------------------
-- Can this character use it, and is it in the game (nothing from a raid that is not open yet -
-- Upgrades.CLOSED)? context = { level, side (1 | 2 | nil), classBit }
local function inReach(entry, context)
    return entry.need <= (context.level or 60) and not (ns.Upgrades and ns.Upgrades.Closed(entry))
        and not ((entry.side == 1 or entry.side == 2) and context.side and entry.side ~= context.side)
        and not (entry.classes > 0 and context.classBit and math.floor(entry.classes / 2 ^ (context.classBit - 1)) % 2 ~= 1)
end

-- The mana potion that restores the most of those you can drink: { id, name, icon, mana, cooldown } - nil
-- when the list has none, or the game has not said yet (then it is asked, and the set worked out again).
-- A potion is an entry of Wowhead's subclass 1.
function Consumes.ManaPotion(context)
    local best, asked = nil, 0
    for _, entry in ipairs(Consumes.Entries()) do
        if entry.sub == 1 and inReach(entry, context) then
            local known = Consumes.Known(entry, asked < PER_PASS)
            if known == nil then
                asked = asked + 1
            elseif known and known.kind == "potion" and (not best or known.mana > best.mana) then
                best = { id = entry.id, name = known.name, icon = known.icon, mana = known.mana, cooldown = known.cooldown }
            end
        end
    end
    return best
end

-- The rune that restores the most mana of those you can use: { id, name, icon, mana, health, cooldown } - nil
-- when the list has none or the game has not said yet (then it is asked). Of two alike, the first.
function Consumes.ManaRune(context)
    local best, asked = nil, 0
    for _, entry in ipairs(Consumes.Entries()) do
        if entry.sub == 1 and inReach(entry, context) then
            local known = Consumes.Known(entry, asked < PER_PASS)
            if known == nil then
                asked = asked + 1
            elseif known and known.kind == "rune" and (not best or known.mana > best.mana) then
                best = { id = entry.id, name = known.name, icon = known.icon, mana = known.mana, health = known.health, cooldown = known.cooldown }
            end
        end
    end
    return best
end

-- The healing potion that restores the most of those you can drink: the entry and what the game said of
-- it ({ kind = "healing", name, icon, health, cooldown }) - nil when the list has none or the game has not
-- said yet (then it is asked).
function Consumes.HealingPotion(context)
    local best, bestEntry, asked = nil, nil, 0
    for _, entry in ipairs(Consumes.Entries()) do
        if entry.sub == 1 and inReach(entry, context) then
            local known = Consumes.Known(entry, asked < PER_PASS)
            if known == nil then
                asked = asked + 1
            elseif known and known.kind == "healing" and type(known.health) == "number" and (not best or known.health > best.health) then
                best, bestEntry = known, entry
            end
        end
    end
    return bestEntry, best
end

-- context = { roleKey, state (the model's, with the set on), abilities, survival, rates, talents, against,
-- level, side (1 | 2 | nil), classBit }
-- -> { picks = { { id, name, icon, kind, gain, have, source, on }, ... }, total (the role's number with
--      them all), measureGain (PvP: the share more done before you die), waiting, looked }
function Consumes.Pick(context)
    Consumes.stats.picks = Consumes.stats.picks + 1
    local result = { picks = {}, waiting = 0, looked = 0 }
    local base = ns.Model.Measure(context.roleKey, context.state, context.abilities, context.survival)
    if not base or base.measure <= 0 then
        return result
    end
    local function with(state, parsed)
        local piece = { flat = parsed.flat, rating = {}, textPercent = parsed.percent, enchantPercent = {} }
        local out = ns.Worth.Outputs(piece, context.rates, context.talents, false, context.against)
        local after = ns.Model.Apply(state, out)
        if parsed.kind == "weapon" and type(state.procs) == "table" and state.procs.windfury then
            -- an oil or a stone goes where Windfury Weapon was: the imbue's attacks go, the rest stays
            after.procs = {}
            for key, value in pairs(state.procs) do
                if key ~= "windfury" then
                    after.procs[key] = value
                end
            end
        end
        return after
    end
    local have, buffs = Consumes.Carried(), Consumes.Buffs()
    local candidates, asked = {}, 0
    local poisons, untold = Consumes.Poisons(context.level)
    result.waiting = result.waiting + untold
    for _, entry in ipairs(Consumes.Entries()) do
        if inReach(entry, context) then
            if ns.Loadout and ns.Loadout.Breathe then
                ns.Loadout.Breathe("consumable") -- (a job: each consumable is a whole sum of the model - the frame may come first)
            end
            local known = Consumes.Known(entry, asked < PER_PASS)
            if known == nil then
                asked = asked + 1
                result.waiting = result.waiting + 1
            elseif known and known.kind == "weapon" and #poisons > 0 then
                result.looked = result.looked + 1 -- (a stone or an oil would sit where your poison sits)
            elseif known and known.kind == "food" and buffs["well fed"] then
                -- you have eaten: whichever meal it was is in your numbers, and no other food can be added
                result.looked, result.fed = result.looked + 1, true
            elseif known then
                result.looked = result.looked + 1
                local on = buffs[string.lower(known.name)] or false
                local after = ns.Model.Measure(context.roleKey, with(context.state, known), context.abilities, context.survival)
                candidates[#candidates + 1] = {
                    id = entry.id, entry = entry, parsed = known, name = known.name, icon = known.icon, kind = known.kind,
                    gain = on and 0 or (after.measure / base.measure - 1) * base.total, on = on or nil, have = have[entry.id],
                }
            end
        end
    end
    -- what they cost an hour, and the cap on it where you set one (Spend.lua)
    local chosen
    if ns.Spend then
        chosen, result.spend = ns.Spend.Supplies(candidates, Consumes.Choose)
    else
        chosen = Consumes.Choose(candidates)
    end
    local state = context.state
    for _, pick in ipairs(chosen) do
        pick.source = Consumes.Source(pick.entry)
        result.picks[#result.picks + 1] = pick
        if not pick.on then
            state = with(state, pick.parsed)
        end
    end
    -- a poison for each weapon: every pairing is tried, the one that adds most stays
    local hands = {}
    if #poisons > 0 and type(state.main) == "table" then
        hands[#hands + 1] = "main"
        if type(state.off) == "table" then
            hands[#hands + 1] = "off"
        end
    end
    if #hands > 0 then
        local now = ns.Model.Measure(context.roleKey, state, context.abilities, context.survival)
        local function gainOf(after)
            return now.measure > 0 and (after.measure / now.measure - 1) * now.total or 0
        end
        local best
        for main = 0, #poisons do
            for off = 0, (#hands > 1 and #poisons or 0) do
                if main + off > 0 then
                    local with = Consumes.WithPoisons(state, poisons[main], poisons[off])
                    local gain = gainOf(ns.Model.Measure(context.roleKey, with, context.abilities, context.survival))
                    if gain > 0 and (not best or gain > best.gain) then
                        best = { gain = gain, main = poisons[main], off = poisons[off], state = with }
                    end
                end
            end
        end
        if best then
            local alone = best.main and best.off
                and gainOf(ns.Model.Measure(context.roleKey, Consumes.WithPoisons(state, best.main, nil), context.abilities, context.survival))
                or best.gain
            for _, hand in ipairs(hands) do
                local poison = best[hand]
                if poison then
                    result.picks[#result.picks + 1] = {
                        id = poison.id, entry = { id = poison.id }, parsed = poison.known, name = poison.known.name, icon = poison.known.icon,
                        kind = "poison", hand = hand, gain = (hand == "main") and alone or (best.main and best.gain - alone or best.gain),
                        have = have[poison.id], source = Consumes.POISON_SOURCE,
                    }
                end
            end
            state = best.state
        end
    end
    -- the healing potion for your level: to carry - last in the strip, and nothing in the number
    local entry, heal = Consumes.HealingPotion(context)
    if entry then
        result.picks[#result.picks + 1] = {
            id = entry.id, entry = entry, parsed = heal, name = heal.name, icon = heal.icon, kind = "healing", gain = 0,
            supply = true, health = heal.health, cooldown = heal.cooldown, have = have[entry.id], source = Consumes.Source(entry),
        }
    end
    local all = ns.Model.Measure(context.roleKey, state, context.abilities, context.survival)
    result.total, result.base = all.total, base.total
    result.measureGain = all.measure / base.measure - 1
    result.ehp = all.ehp
    return result
end

------------------------------------------------------------------------
-- WHAT TO CARRY AGAINST A PLAYER (the user, 2026-12-29: "are there other break-out abilities being missed in
-- pvp gear and consumes"; his pick: "A 'carry' group in the supplies row"). What breaks you out of a stun, a
-- root or a debuff, gets you away, or is thrown - nothing the number can count, so none of it is a pick of
-- the row above: a list of its own, kept by hand (the ids are Wowhead's Forever list's; where an item has
-- an old id and a new one, the one you carry, else the first the game knows).
--   owned = true: listed only when you carry it (a warlock's stone, an engineer's charge, a bandage)
-- Consumes.Carry(level) -> { { id, name, icon, have, bank, minLevel }, ... }: yours first, then what the
-- game has that your level can use. What an item DOES is its own tooltip's to say.
------------------------------------------------------------------------
Consumes.CARRY = {
    { name = "Free Action Potion", ids = { 5634, 287976 } },
    { name = "Living Action Potion", ids = { 20008 } },
    { name = "Restorative Potion", ids = { 9030 } },
    { name = "Limited Invulnerability Potion", ids = { 3387 } },
    { name = "Swiftness Potion", ids = { 2459, 287975 } },
    { name = "Purification Potion", ids = { 13462, 223912 } },
    { name = "Healthstone", owned = true, ids = { 9421, 19012, 19013, 5510, 19010, 19011, 5509, 19008, 19009, 5511, 19006, 19007, 5512, 19004, 19005 } },
    { name = "Goblin Sapper Charge", owned = true, ids = { 10646 } },
    { name = "Grenade", owned = true, ids = { 260816, 15993, 260803, 4390 } },
    { name = "Bandage", owned = true, ids = { 14530, 14529, 8545, 8544, 6451, 6450, 3531, 3530, 2581, 1251 } },
}
Consumes.CARRY_MOST = 10

function Consumes.Carry(level)
    local mine, others = {}, {}
    if type(C_Item) ~= "table" then
        return mine
    end
    level = type(level) == "number" and level or 60
    local function told(id, fallback)
        local instant = ns.Readable(C_Item.GetItemInfoInstant, id)
        if not instant or instant[1] == nil then
            return nil -- the game has no such item
        end
        local info = ns.Readable(C_Item.GetItemInfo, id) -- (asking is what makes the game fetch it)
        local name = info and ns.ReadableString(info[1]) or nil
        local need = info and not ns.IsSecret(info[5]) and type(info[5]) == "number" and info[5] or 0
        local icon = not ns.IsSecret(instant[5]) and instant[5] or nil
        return { id = id, name = name or fallback, icon = icon, minLevel = need, have = 0, bank = 0 }
    end
    for _, entry in ipairs(Consumes.CARRY) do
        local row
        for _, id in ipairs(entry.ids) do -- one you carry: in the bags before the bank
            local bags, bank = ns.Pool.Count(id)
            if bags > 0 or (bank > 0 and not row) then
                local found = told(id, entry.name)
                if found and (bags > 0 or not row) then
                    found.have, found.bank = bags, bank
                    row = found
                    if bags > 0 then
                        break
                    end
                end
            end
        end
        if row then
            mine[#mine + 1] = row
        elseif not entry.owned then
            for _, id in ipairs(entry.ids) do
                local found = told(id, entry.name)
                if found then
                    if found.minLevel <= level then
                        others[#others + 1] = found
                    end
                    break
                end
            end
        end
    end
    for _, row in ipairs(others) do
        mine[#mine + 1] = row
    end
    for index = #mine, Consumes.CARRY_MOST + 1, -1 do
        mine[index] = nil
    end
    return mine
end

-- for '/ll diag'
function Consumes.Report(last)
    local out = { entries = #Consumes.Entries(), waiting = Consumes.Waiting(), stats = {}, unread = Consumes.unread, picks = {} }
    for key, value in pairs(Consumes.stats) do
        out.stats[key] = value
    end
    for index, pick in ipairs(type(last) == "table" and last.picks or {}) do
        out.picks[index] = { id = pick.id, name = pick.name, kind = pick.kind, gain = pick.gain, have = pick.have, on = pick.on,
            flat = pick.parsed.flat, percent = pick.parsed.percent, source = pick.source }
    end
    if type(last) == "table" then
        out.total, out.base, out.looked = last.total, last.base, last.looked
    end
    return out
end
