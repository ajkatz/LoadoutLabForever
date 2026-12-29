-- Talents: what your talents do, ALWAYS ON, to what a piece's stats give you - read from their words.
--
-- The same reading as AKForeverTooltip's stat block (its Stats.ParseTalent and Spell.Specs, copied here
-- so this addon stands alone; a fix in one belongs in the other):
--   { kind = "stat", stat = "int", percent = 10 }       "Increases your Intellect by 10%."
--   { kind = "ap" | "rap" | "spell" | "heal" | "armor", stat = "int", each = 1 }
--                                                       "... your Attack Power by 100% of your Intellect"
--   { kind = "health" | "mana", percent = 4 }           "increases your maximum health by 4%"
--   { kind = "casting", percent = 15 }                  "Allows 15% of your Mana regeneration to continue
--                                                        while casting."
--   { kind = "castingFor", percent = 50, seconds = 15,  "When you Stormstrike, you have a 100% chance to gain
--     chance = 100, by = "stormstrike" }                 50% mana regeneration while casting spells for 15
--                                                        sec" - on for a while after an ability it NAMES
--                                                        (Rates.FightShare makes a fight's share of it)
-- The wording was checked against every talent of the nine classes in the client's tables (build
-- 1.60.1.71309). NOT counted, on purpose: whatever a sentence gives by chance, for a while, per stack or
-- in a form - it is not always on.
--
-- Two specs: Talents.Specs() reads the spec in use and, with dual spec, the other one
-- (wow-ui-source forever, Blizzard_PlayerSpells/Camelot/ClassTalents: GetNumSpecGroups() > 1,
-- C_SpecializationInfo.GetActiveSpecGroup(), C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group)).
local _, ns = ...

local Talents = {}
ns.Talents = Talents

local STAT_WORDS = { strength = "str", agility = "agi", stamina = "sta", intellect = "int", spirit = "spi" }
local STAT_ORDER = { "str", "agi", "int", "sta", "spi" }
Talents.STAT_WORDS, Talents.STAT_ORDER = STAT_WORDS, STAT_ORDER

local CONDITIONS = { "chance", "while in ", " form", "for the duration", "killing", "afflicting", "each time", "stacks", "stacking" }
local MOST = { total = true, maximum = true, max = true }
local POOLS = { health = "health", mana = "mana" }

local function alwaysOn(sentence)
    if string.find(sentence, "for [%d%.]+ sec") or string.find(sentence, "for [%d%.]+ min") or string.find(sentence, "for [%d%.]+ hour") then
        return false
    end
    for _, word in ipairs(CONDITIONS) do
        if string.find(sentence, word, 1, true) then
            return false
        end
    end
    return true
end

-- A CHANCE TO HIT OR TO CRIT that is always on and names no spell: "Increases your chance to get a critical
-- strike with melee weapons by 5%", "Increases your chance to hit with all spells and attacks by 3%" ->
-- { kind = "chance", output = "meleeCrit" (as Worth.OUTPUTS names it), percent }. Your own talents' are in
-- the character sheet already and are never added again: these count only as the DIFFERENCE between your
-- tree and a what-if one (Loadout.Rebase). One spell's ("the critical strike chance of your Shadow Bolt")
-- is not in these words; one that is on for a while or after something is not read.
local WITH = {
    ["melee weapons"] = { "melee" }, ["melee attacks"] = { "melee" }, ["weapon attacks"] = { "melee" }, ["your weapon attacks"] = { "melee" },
    ["ranged weapons"] = { "ranged" }, ["ranged attacks"] = { "ranged" },
    ["spells"] = { "spell" }, ["all spells"] = { "spell" },
    ["all attacks"] = { "melee", "ranged" },
    ["all spells and attacks"] = { "melee", "ranged", "spell" }, ["all attacks and spells"] = { "melee", "ranged", "spell" },
    ["all"] = { "melee", "ranged", "spell" },
}
function Talents.Chances(sentence, effects)
    if string.find(sentence, "for [%d%.]+ sec") or string.find(sentence, " after ", 1, true) or string.find(sentence, "while ", 1, true)
        or string.find(sentence, "when ", 1, true) or string.find(sentence, "stack", 1, true) then
        return
    end
    local what = "Hit"
    local with, amount = string.match(sentence, "your chance to hit with ([%a ]-) by ([%d%.]+)%%")
    if not amount then
        amount = string.match(sentence, "your chance to hit by ([%d%.]+)%%")
        with = amount and "all"
    end
    if not amount then
        what = "Crit"
        with, amount = string.match(sentence, "your chance to get a critical strike with ([%a ]-) by ([%d%.]+)%%")
        if not amount then
            with, amount = string.match(sentence, "your critical strike chance with ([%a ]-) by ([%d%.]+)%%")
        end
        if not amount then
            amount = string.match(sentence, "your critical strike chance by ([%d%.]+)%%")
            with = amount and "all"
        end
    end
    amount = tonumber(amount)
    for _, kind in ipairs(amount and amount > 0 and WITH[with or ""] or {}) do
        effects[#effects + 1] = { kind = "chance", output = kind .. what, percent = amount }
    end
end

function Talents.Parse(text)
    local effects = {}
    if ns.IsSecret(text) or type(text) ~= "string" then
        return effects
    end
    local lower = string.gsub(string.lower(text), "%.%s+", "\n")
    local function raised(word, amount, sentence, after)
        amount = tonumber(amount)
        if not amount or amount <= 0 or string.sub(sentence, after, after + 7) == " of your" then
            return
        end
        if STAT_WORDS[word] then
            effects[#effects + 1] = { kind = "stat", stat = STAT_WORDS[word], percent = amount }
        elseif word == "stats" then
            for _, stat in ipairs(STAT_ORDER) do
                effects[#effects + 1] = { kind = "stat", stat = stat, percent = amount }
            end
        elseif POOLS[word] then
            effects[#effects + 1] = { kind = POOLS[word], percent = amount }
        end
    end
    for sentence in string.gmatch(lower, "[^\n]+") do
        Talents.Chances(sentence, effects)
        -- regen that runs on while casting (always: a talent that gives it for a while is not counted)
        if string.find(sentence, "while casting", 1, true) and alwaysOn(sentence) then
            local casting = tonumber((string.match(sentence, "([%d%.]+)%% of your mana regeneration")
                or string.match(sentence, "([%d%.]+)%% of normal mana regeneration")
                or string.match(sentence, "([%d%.]+)%% mana regeneration")))
            if casting and casting > 0 then
                effects[#effects + 1] = { kind = "casting", percent = casting }
            end
        end
        -- ... and the kind that is on for a while after an ability: only where the ability is named
        if string.find(sentence, "while casting", 1, true) and not alwaysOn(sentence) then
            local by = string.match(sentence, "^when you ([%a' ]-), you ")
            local share = tonumber((string.match(sentence, "([%d%.]+)%% of your mana regeneration")
                or string.match(sentence, "([%d%.]+)%% mana regeneration")))
            local seconds = tonumber((string.match(sentence, "while casting[%a ]- for ([%d%.]+) sec")))
            if by and share and share > 0 and seconds and seconds > 0 then
                effects[#effects + 1] = { kind = "castingFor", percent = share, seconds = seconds, by = by,
                    chance = tonumber((string.match(sentence, "([%d%.]+)%% chance to gain"))) or 100 }
            end
        end
        if alwaysOn(sentence) then
            -- a share of a stat; what it goes to is named BEFORE the share
            local at = 1
            while true do
                local from, to, share = string.find(sentence, "([%d%.]+)%% of your ", at)
                if not from then
                    break
                end
                local rest = string.sub(sentence, to + 1)
                local object = string.match(rest, "^total %a+") or string.match(rest, "^attack power") or string.match(rest, "^spell power")
                    or string.match(rest, "^%a+") or ""
                local stat = STAT_WORDS[string.match(object, "(%a+)$") or ""]
                share = tonumber(share)
                if stat and share and share > 0 then
                    local before = string.sub(sentence, at, from - 1)
                    local plain = string.gsub(string.gsub(before, "ranged attack power", ""), "melee attack power", "")
                    local both = string.find(plain, "attack power", 1, true) ~= nil
                    local power = string.find(before, "spell power", 1, true) ~= nil
                    local function add(kind)
                        effects[#effects + 1] = { kind = kind, stat = stat, each = share / 100 }
                    end
                    if both or string.find(before, "melee attack power", 1, true) then
                        add("ap")
                    end
                    if both or string.find(before, "ranged attack power", 1, true) then
                        add("rap")
                    end
                    if power or string.find(before, "spell damage", 1, true) then
                        add("spell")
                    end
                    if power or string.find(before, "healing", 1, true) then
                        add("heal")
                    end
                    if string.find(before, "armor", 1, true) then
                        add("armor")
                    end
                end
                at = to + 1 + #object
            end
            -- a stat, health or mana by a per cent: "your intellect by 10%", "your maximum health by 4%"
            for first, second, amount, after in string.gmatch(sentence, "your (%a+) (%a+) by ([%d%.]+)%%()") do
                if MOST[first] then
                    raised(second, amount, sentence, after)
                end
            end
            for word, amount, after in string.gmatch(sentence, "your (%a+) by ([%d%.]+)%%()") do
                raised(word, amount, sentence, after)
            end
        end
    end
    return effects
end

-- The talents of one spec, added up: { stat = { int = 1.1 } (x), ap / rap / spell / heal / armor =
-- { int = 1 } (a point's worth), health = 1.04, mana = 1 (x), casting = 15 (per cent), said = { the
-- talents that were counted, and the ones that speak of a stat and were not - for the report } }.
local SAID_MOST = 16
local SPEAKS = { "strength", "agility", "stamina", "intellect", "spirit", "attack power", "mana regeneration", "maximum", "total health" }

function Talents.Effects(words)
    local sum = { stat = {}, ap = {}, rap = {}, spell = {}, heal = {}, armor = {}, health = 1, mana = 1, casting = 0, castingFor = {},
        chance = {}, said = {} }
    for _, talent in ipairs(type(words) == "table" and words or {}) do
        local read = {}
        for _, effect in ipairs(Talents.Parse(talent.text)) do
            if effect.kind == "stat" then
                sum.stat[effect.stat] = (sum.stat[effect.stat] or 1) * (1 + effect.percent / 100)
                read[#read + 1] = effect.stat .. " +" .. string.format("%g", effect.percent) .. "%"
            elseif effect.kind == "health" or effect.kind == "mana" then
                sum[effect.kind] = sum[effect.kind] * (1 + effect.percent / 100)
                read[#read + 1] = effect.kind .. " +" .. string.format("%g", effect.percent) .. "%"
            elseif effect.kind == "casting" then
                sum.casting = sum.casting + effect.percent
                read[#read + 1] = "casting " .. string.format("%g", effect.percent) .. "%"
            elseif effect.kind == "chance" then
                sum.chance[effect.output] = (sum.chance[effect.output] or 0) + effect.percent
                read[#read + 1] = effect.output .. " +" .. string.format("%g", effect.percent) .. "%"
            elseif effect.kind == "castingFor" then
                sum.castingFor[#sum.castingFor + 1] = effect
                read[#read + 1] = string.format("%g%% while casting for %g sec after %s", effect.percent, effect.seconds, effect.by)
            else
                sum[effect.kind][effect.stat] = (sum[effect.kind][effect.stat] or 0) + effect.each
                read[#read + 1] = effect.kind .. " " .. string.format("%g", effect.each) .. " x " .. effect.stat
            end
        end
        local speaks = #read > 0
        if not speaks and type(talent.text) == "string" then
            local lower = string.lower(talent.text)
            for _, word in ipairs(SPEAKS) do
                speaks = speaks or string.find(lower, word, 1, true) ~= nil
            end
        end
        if speaks and #sum.said < SAID_MOST then
            sum.said[#sum.said + 1] = { text = string.sub(talent.text, 1, 200), rank = talent.rank, read = #read > 0 and table.concat(read, ", ") or nil }
        end
    end
    return sum
end

Talents.NONE = Talents.Effects({})

------------------------------------------------------------------------
-- Reading the trees
------------------------------------------------------------------------
local function field(value)
    if ns.IsSecret(value) then
        return nil
    end
    return value
end

-- Every talent bought in a config: { { node, rank, text }, ... } (only the ones whose words the client
-- told) and the tree's id; nil when the tree cannot be read.
local function bought(config)
    local info = config and ns.First(C_Traits.GetConfigInfo, config)
    local tree = type(info) == "table" and type(info.treeIDs) == "table" and field(info.treeIDs[1])
    local nodes = tree and ns.First(C_Traits.GetTreeNodes, tree)
    if type(nodes) ~= "table" then
        return nil
    end
    local list = {}
    for _, nodeID in ipairs(nodes) do
        local node = ns.First(C_Traits.GetNodeInfo, config, nodeID)
        local rank = type(node) == "table" and (field(node.ranksPurchased) or field(node.activeRank)) or 0
        if type(rank) == "number" and rank > 0 then
            local entry = (type(node.activeEntry) == "table" and field(node.activeEntry.entryID))
                or (type(node.entryIDs) == "table" and field(node.entryIDs[1]))
            local text = entry and ns.First(C_Traits.GetTraitDescription, entry, rank)
            if type(text) == "string" then
                list[#list + 1] = { node = nodeID, rank = rank, text = text }
            end
        end
    end
    return list, tree
end

-- The name of a spec: the tree of the three with the most points in it ("Enhancement"), and the points
-- in each ("0/31/20"). Nil where the client does not tell.
local function specName(config, tree)
    if type(C_Traits.GetGroupDisplayInfoByTreeID) ~= "function" or type(C_Traits.GetGroupCurrencyInfo) ~= "function" then
        return nil
    end
    local shown = tree and ns.First(C_Traits.GetGroupDisplayInfoByTreeID, tree)
    if type(shown) ~= "table" then
        return nil
    end
    local ids, names = {}, {}
    for _, group in ipairs(shown) do
        local id, name = type(group) == "table" and field(group.groupID), type(group) == "table" and field(group.displayName)
        if type(id) == "number" and type(name) == "string" then
            ids[#ids + 1] = id
            names[id] = name
        end
    end
    local spent = #ids > 0 and ns.First(C_Traits.GetGroupCurrencyInfo, config, ids)
    if type(spent) ~= "table" then
        return nil
    end
    local points = {}
    for _, group in ipairs(spent) do
        local id = type(group) == "table" and field(group.traitNodeGroupID)
        local currency = type(group) == "table" and type(group.currencyInfos) == "table" and group.currencyInfos[1]
        local count = type(currency) == "table" and field(currency.spent)
        if id and type(count) == "number" then
            points[id] = count
        end
    end
    local best, most, split = nil, 0, {}
    for _, id in ipairs(ids) do
        split[#split + 1] = tostring(points[id] or 0)
        if (points[id] or 0) > most then
            best, most = names[id], points[id]
        end
    end
    return best, table.concat(split, "/")
end

-- Your specs: { active = 1 | 2, count = 1 | 2, [1] = { name, points, effects }, [2] = ... }. A spec is
-- there only when its talents were read. Read once, until the talents change. Talents.report says how
-- the client told it, for /ll diag.
Talents.report = { read = false }
local cache

function Talents.Specs()
    if ns.as then
        return { active = 1, count = 1, built = true } -- a built character (Built.lua) has no talents
    end
    if cache then
        return cache
    end
    local specs, report = { active = 1, count = 1 }, { read = false }
    Talents.report = report
    if type(C_ClassTalents) ~= "table" or type(C_Traits) ~= "table" then
        report.why = "no talent API"
        return specs
    end
    local info = type(C_SpecializationInfo) == "table" and C_SpecializationInfo or {}
    local active = field(ns.First(info.GetActiveSpecGroup))
    if active == 1 or active == 2 then
        specs.active = active
    end
    local count = field(ns.First(_G.GetNumSpecGroups))
    if type(count) == "number" and count > 1 then
        specs.count = 2
    end
    report.active, report.count = specs.active, specs.count
    local config = field(ns.First(C_ClassTalents.GetActiveConfigID))
    local list, tree = bought(config)
    if not list then
        report.why = "no talent tree"
        return specs
    end
    report.read = true
    local name, points = specName(config, tree)
    local function textsOf(talents)
        local texts = {}
        for _, talent in ipairs(talents) do
            texts[#texts + 1] = talent.text
        end
        return texts
    end
    specs[specs.active] = { name = name, points = points, effects = Talents.Effects(list), texts = textsOf(list) }
    report[specs.active] = { talents = #list, name = name, points = points, config = config }
    if specs.count > 1 and type(info.GetCombatConfigIDForSpecGroup) == "function" then
        local other = 3 - specs.active
        local otherConfig = field(ns.First(info.GetCombatConfigIDForSpecGroup, other))
        report[other] = { config = otherConfig }
        if type(otherConfig) == "number" and otherConfig ~= config then
            local otherList, otherTree = bought(otherConfig)
            if otherList then
                local otherName, otherPoints = specName(otherConfig, otherTree)
                specs[other] = { name = otherName, points = otherPoints, effects = Talents.Effects(otherList), texts = textsOf(otherList) }
                report[other] = { talents = #otherList, name = otherName, points = otherPoints, config = otherConfig }
            else
                report[other].why = "its talents were not told"
            end
        else
            report[other].why = otherConfig == nil and "no config for it" or "the same config as the spec in use"
        end
    end
    cache = specs
    return specs
end

------------------------------------------------------------------------
-- A WHAT-IF TREE (the user, 2026-12-27: "you should be able to set your talent tree, and hypothetical talent
-- tree to sim with" - his picks: pick a saved build or paste a string; the talents' effects change, the
-- spells stay as you know them)
------------------------------------------------------------------------
-- The client tells a talent's words for ANY rank, bought or not (C_Traits.GetTraitDescription(entry,
-- rank)), so a build is only { [node] = rank }: one saved in AKForeverTalents (read from its saved table
-- where that addon is loaded), your other spec, or one of the game's own loadout strings. Nothing is bought
-- or placed anywhere: the trees are only read.
--
-- WHAT A WHAT-IF CHANGES: Talents.Of() and Talents.Texts() answer with the build's talents, so everything
-- read from talent words follows it - a stat raised by a per cent, attack power or spell damage from a
-- stat, the regen that runs on while casting, Flurry, Maelstrom Weapon, Seal Fate, "increases the damage of
-- X". The sheet and the spellbook come from the game with your REAL talents in them: Loadout.Rebase takes
-- the difference of the two trees' always-on effects (and of a chance to hit or crit) to the sheet's
-- numbers. NOT changed: what your talents did to a spell's own tooltip (damage, cast, cooldown, cost), and
-- a spell the build would teach that you do not know - those are named (`gives`). So: approximate.
local treeCache, whatCache

-- your class's tree: { config, tree, order = { node, ... } (the order of a loadout string), nodes =
-- { [node] = { entry, max, group (1-3), have (ranks you bought) } }, groups = { { id, name }, ... } }
function Talents.Tree()
    if treeCache ~= nil then
        return treeCache or nil
    end
    treeCache = false
    if type(C_ClassTalents) ~= "table" or type(C_Traits) ~= "table" then
        return nil
    end
    local config = field(ns.First(C_ClassTalents.GetActiveConfigID))
    local info = config and ns.First(C_Traits.GetConfigInfo, config)
    local tree = type(info) == "table" and type(info.treeIDs) == "table" and field(info.treeIDs[1])
    local ids = tree and ns.First(C_Traits.GetTreeNodes, tree)
    if type(ids) ~= "table" or #ids == 0 then
        return nil
    end
    local shown = ns.First(C_Traits.GetGroupDisplayInfoByTreeID, tree)
    local groups, index = {}, {}
    for _, group in ipairs(type(shown) == "table" and shown or {}) do
        local id, name = type(group) == "table" and field(group.groupID), type(group) == "table" and field(group.displayName)
        if type(id) == "number" and type(name) == "string" then
            groups[#groups + 1] = { id = id, name = name }
            index[id] = #groups
        end
    end
    local model = { config = config, tree = tree, order = {}, nodes = {}, groups = groups }
    for _, nodeID in ipairs(ids) do
        nodeID = field(nodeID)
        if type(nodeID) == "number" then
            model.order[#model.order + 1] = nodeID
            local node = ns.First(C_Traits.GetNodeInfo, config, nodeID)
            if type(node) == "table" then
                local group
                for _, id in ipairs(type(node.groupIDs) == "table" and node.groupIDs or {}) do
                    id = field(id)
                    if id and index[id] then
                        group = index[id]
                    end
                end
                local x = field(node.posX)
                if not group and type(x) == "number" and #groups > 0 then
                    group = math.max(1, math.min(#groups, math.floor(x / 4000) + 1)) -- the bands the client lays the trees out in
                end
                local rank = field(node.ranksPurchased) or field(node.activeRank)
                model.nodes[nodeID] = {
                    entry = (type(node.entryIDs) == "table" and field(node.entryIDs[1]))
                        or (type(node.activeEntry) == "table" and field(node.activeEntry.entryID)) or nil,
                    max = type(field(node.maxRanks)) == "number" and node.maxRanks or 1, group = group,
                    have = type(rank) == "number" and rank or 0,
                }
            end
        end
    end
    treeCache = model
    return model
end

-- One of the game's talent loadout strings (the talent window's Export, the sites') -> { ranks =
-- { [node] = rank }, points }, or nil and why. The format is Blizzard_ClassTalentImportExport's, version 2
-- (as AKForeverTalents' Strings.lua reads it): six bits a character, values least significant bit first -
-- a header (version 8 bits, spec 16, tree hash 16 x 8), then for each node in the tree's own order:
-- selected (1); if so purchased (1); if so partially ranked (1); if so ranks (6); choice (1); if so which (2).
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local HEADER_BITS = 8 + 16 + 16 * 8
function Talents.ReadString(text)
    local model = Talents.Tree()
    if not model then
        return nil, "the talent trees were not told"
    end
    text = type(text) == "string" and string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "") or ""
    if text == "" then
        return nil, "nothing to read"
    end
    local values = {}
    for i = 1, #text do
        local at = string.find(ALPHABET, string.sub(text, i, i), 1, true)
        if not at then
            return nil, "not a talent string: '" .. string.sub(text, i, i) .. "' is no character of one"
        end
        values[i] = at - 1
    end
    if #values * 6 < HEADER_BITS then
        return nil, "not a talent string: too short"
    end
    local at, used = 1, 0
    local function take(bits)
        if #values * 6 - ((at - 1) * 6 + used) < bits then
            return nil
        end
        local value, got = 0, 0
        while bits > 0 do
            local count = math.min(6 - used, bits)
            value = value + (math.floor(values[at] / (2 ^ used)) % (2 ^ count)) * (2 ^ got)
            got, bits, used = got + count, bits - count, used + count
            if used == 6 then
                at, used = at + 1, 0
            end
        end
        return math.floor(value)
    end
    take(8) -- the version of the format
    local spec = take(16)
    for _ = 1, 16 do
        take(8) -- the tree's hash: the nodes below are checked against the tree itself
    end
    local own = type(C_SpecializationInfo) == "table" and ns.First(C_SpecializationInfo.GetSpecializationInfo, 1) or nil
    if type(own) == "number" and own > 0 and spec ~= own then
        return nil, "a build of another class"
    end
    local ranks, points = {}, 0
    for _, nodeID in ipairs(model.order) do
        local selected = take(1)
        if selected == nil then
            return nil, "not a talent string: it ends before the last talent"
        end
        if selected == 1 then
            local node = model.nodes[nodeID]
            local have = 1 -- (granted, not bought: one rank)
            if take(1) == 1 then
                have = node and node.max or 1
                if take(1) == 1 then
                    have = take(6) or 0
                end
                if take(1) == 1 then
                    take(2)
                end
            end
            if have > (node and node.max or 1) then
                return nil, "not a build of this tree: a talent with more ranks than it has"
            end
            if have > 0 then
                ranks[nodeID] = have
                points = points + have
            end
        end
    end
    if points == 0 then
        return nil, "a build with no talent in it"
    end
    return { ranks = ranks, points = points }
end

-- A build as a spec: { name (the tree with the most points), points ("0/31/20"), total, effects, texts,
-- count (talents whose words were told), gives = { the spells it would teach that you have not } }
function Talents.Build(ranks)
    local model = Talents.Tree()
    if not model or type(ranks) ~= "table" then
        return nil
    end
    local list, split, total, gives = {}, {}, 0, {}
    for index = 1, #model.groups do
        split[index] = 0
    end
    for _, nodeID in ipairs(model.order) do
        local node, rank = model.nodes[nodeID], ranks[nodeID]
        if node and type(rank) == "number" and rank > 0 then
            rank = math.min(math.floor(rank), node.max)
            total = total + rank
            if node.group and split[node.group] then
                split[node.group] = split[node.group] + rank
            end
            local text = node.entry and ns.First(C_Traits.GetTraitDescription, node.entry, rank)
            if type(text) == "string" then
                list[#list + 1] = { node = nodeID, rank = rank, text = text }
            end
            -- a talent that teaches a spell you have not: the number cannot press it
            if node.have == 0 and node.entry then
                local entry = ns.First(C_Traits.GetEntryInfo, model.config, node.entry)
                local definition = type(entry) == "table" and field(entry.definitionID) and ns.First(C_Traits.GetDefinitionInfo, entry.definitionID)
                local spell = type(definition) == "table" and field(definition.spellID)
                if type(spell) == "number" and ns.First(_G.IsPassiveSpell, spell) == false then
                    local name = type(C_Spell) == "table" and ns.First(C_Spell.GetSpellName, spell)
                    gives[#gives + 1] = type(name) == "string" and name or ("spell " .. spell)
                end
            end
        end
    end
    local best, most = nil, 0
    for index, points in ipairs(split) do
        split[index] = tostring(points)
        if tonumber(points) > most then
            best, most = model.groups[index].name, tonumber(points)
        end
    end
    local texts = {}
    for _, talent in ipairs(list) do
        texts[#texts + 1] = talent.text
    end
    return { name = best, points = #split > 0 and table.concat(split, "/") or tostring(total), total = total,
        effects = Talents.Effects(list), texts = texts, count = #list, gives = gives }
end

-- your real talents, whatever is chosen to be worked out with
function Talents.Real()
    local specs = Talents.Specs()
    local spec = specs[specs.active]
    return type(spec) == "table" and spec.effects or Talents.NONE
end

-- the builds saved in AKForeverTalents for this class: { { name, ranks }, ... } (none without that addon)
function Talents.Saved()
    local out = {}
    local db = _G.AKForeverTalentsDB
    local builds = type(db) == "table" and type(db.builds) == "table" and db.builds[ns.class or ""] or nil
    for _, build in ipairs(type(builds) == "table" and builds or {}) do
        if type(build) == "table" and type(build.name) == "string" and type(build.ranks) == "table" then
            out[#out + 1] = { name = build.name, ranks = build.ranks }
        end
    end
    table.sort(out, function(a, b)
        return string.lower(a.name) < string.lower(b.name)
    end)
    return out
end

local function chosen()
    local held = type(ns.cdb) == "table" and type(ns.cdb.talents) == "table" and ns.cdb.talents or nil
    return held and type(held.key) == "string" and held.key or "mine", held and held.text or nil
end

-- What the set can be worked out with: { { key, label, picked }, ... } - "mine", "other" (your other
-- spec), "saved:<name>" (AKForeverTalents), "string" (the loadout string you pasted last).
function Talents.Choices()
    local specs = Talents.Specs()
    local key, text = chosen()
    local mine = specs[specs.active]
    local list = { { key = "mine", label = "Mine" .. (type(mine) == "table" and mine.points and (" (" .. mine.points .. ")") or "") } }
    local other = specs[3 - specs.active]
    if type(other) == "table" then
        list[#list + 1] = { key = "other", label = "Other spec" .. (other.points and (" (" .. other.points .. ")") or "") }
    end
    for _, build in ipairs(Talents.Saved()) do
        list[#list + 1] = { key = "saved:" .. build.name, label = build.name }
    end
    if type(text) == "string" and text ~= "" then
        list[#list + 1] = { key = "string", label = "Pasted build" }
    end
    for _, choice in ipairs(list) do
        choice.picked = choice.key == key
    end
    return list
end

-- the build a choice stands for: a spec as Talents.Build makes it (+ label), or nil and why
local function specOf(key, text)
    if key == "other" then
        local specs = Talents.Specs()
        local other = specs[3 - specs.active]
        if type(other) ~= "table" then
            return nil, "your other spec's talents were not told"
        end
        return { label = "Other spec", name = other.name, points = other.points, effects = other.effects, texts = other.texts or {},
            count = #(other.texts or {}), gives = {} }
    elseif key == "string" then
        local read, why = Talents.ReadString(text)
        if not read then
            return nil, why
        end
        local build = Talents.Build(read.ranks)
        if build then
            build.label = "Pasted build"
        end
        return build, not build and "the talent trees were not told" or nil
    elseif type(key) == "string" and string.sub(key, 1, 6) == "saved:" then
        for _, saved in ipairs(Talents.Saved()) do
            if saved.name == string.sub(key, 7) then
                local build = Talents.Build(saved.ranks)
                if build then
                    build.label = saved.name
                end
                return build, not build and "the talent trees were not told" or nil
            end
        end
        return nil, "no such build in AKForeverTalents"
    end
    return nil, "no such choice"
end

-- Choose what the set is worked out with: "mine", "other", "saved:<name>", or "string" with the text.
-- False and why where it cannot be read (the choice stays as it was).
function Talents.Choose(key, text)
    if type(ns.cdb) ~= "table" then
        return false, "the character's settings are not there yet"
    end
    local kept = type(ns.cdb.talents) == "table" and ns.cdb.talents.text or nil
    if key ~= "mine" then
        local build, why = specOf(key, key == "string" and (text or kept) or nil)
        if not build then
            return false, why
        end
    end
    ns.cdb.talents = { key = key, text = key == "string" and (text or kept) or kept }
    Talents.Forget()
    return true
end

-- The what-if the set is worked out with ({ key, label, name, points, total, effects, texts, count, gives }),
-- or nil: your own talents. Talents.whatIfWhy: why a chosen one could not be read (then it is your own).
function Talents.WhatIf()
    if ns.as then
        return nil -- (a what-if tree is of YOUR class)
    end
    if whatCache ~= nil then
        return whatCache or nil
    end
    whatCache, Talents.whatIfWhy = false, nil
    local key, text = chosen()
    if key == "mine" then
        return nil
    end
    local build, why = specOf(key, text)
    if not build then
        Talents.whatIfWhy = why
        return nil
    end
    build.key = key
    whatCache = build
    return build
end

-- The talents a set is worked out with: of spec `group` (nil: the what-if where one is chosen, else the
-- spec in use); no talents read: none.
function Talents.Of(group)
    local what = group == nil and Talents.WhatIf() or nil
    if what then
        return what.effects
    end
    local specs = Talents.Specs()
    local spec = specs[group or specs.active]
    return type(spec) == "table" and spec.effects or Talents.NONE
end

-- The words of the talents bought, of spec `group` (nil: the one in use) - for what is not always on
-- and so not among the effects (Flurry: Spells.Procs).
function Talents.Texts(group)
    local what = group == nil and Talents.WhatIf() or nil
    if what then
        return what.texts
    end
    local specs = Talents.Specs()
    local spec = specs[group or specs.active]
    return type(spec) == "table" and type(spec.texts) == "table" and spec.texts or {}
end

function Talents.Forget()
    cache, treeCache, whatCache = nil, nil, nil
    ns:Fire("TALENTS_CHANGED")
end

for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "TRAIT_NODE_CHANGED" }) do
    ns:On(event, Talents.Forget)
end
-- another weapon in the main hand: a talent whose words hold a chance "based on weapon speed" (Maelstrom
-- Weapon) reads differently - the words are read again the next time they are asked for
ns:On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
    if slot == 16 or ns.IsSecret(slot) then
        cache = nil
    end
end)
