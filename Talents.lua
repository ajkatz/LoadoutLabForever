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
        said = {} }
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

-- The talents a set is worked out with: of spec `group` (nil: the one in use); no talents read: none.
function Talents.Of(group)
    local specs = Talents.Specs()
    local spec = specs[group or specs.active]
    return type(spec) == "table" and spec.effects or Talents.NONE
end

-- The words of the talents bought, of spec `group` (nil: the one in use) - for what is not always on
-- and so not among the effects (Flurry: Spells.Procs).
function Talents.Texts(group)
    local specs = Talents.Specs()
    local spec = specs[group or specs.active]
    return type(spec) == "table" and type(spec.texts) == "table" and spec.texts or {}
end

function Talents.Forget()
    cache = nil
    ns:Fire("TALENTS_CHANGED")
end

for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "TRAIT_NODE_CHANGED" }) do
    ns:On(event, Talents.Forget)
end
