-- Reads the enchants out of AKForeverRecipes' own data (its test harness loads the addon) and prints one
-- line per enchant, tab-separated - the input of tools/gen_enchants.py:
--   spell, name, skill, state for the Alliance, state for the Horde, kinds, where, stats (" | " between),
--   the recipe item's name, the made item's id (a kit, a scope: 0 for an enchanter's enchant), profession,
--   the materials ("item id:count:name" with ";" between)
-- state: "open", "none" (no source for that side), or the closed place(s) every way to it lies in.
-- Besides Enchanting's enchants: what the other professions make that is attached to a piece for good
-- (armor kits, scopes, counterweights).
-- Run it from the AKForeverRecipes folder:   lua <this file> > enchants.tsv
package.path = "tests/?.lua;" .. package.path
local Mock = require("wowmock")
local ns = Mock.install()
Mock.login()
local L = ns.Lookup
local out = {}
local function state(s)
    return s.unreleased or (s.any and "open") or "none"
end
local function where(s, prof)
    if s.trainer or s.auto then
        return "any " .. prof .. " trainer"
    end
    local rep = s.rep and (" (" .. L.RepWords(s.rep) .. ")") or ""
    if s.vendors[1] then
        local first = s.vendors[1]
        return "sold by " .. tostring(first.npc) .. (first.zone and (", " .. first.zone) or "") .. rep
    elseif s.quests[1] then
        local first = s.quests[1]
        return "quest: " .. tostring(first.name) .. (first.zone and (", " .. first.zone) or "")
    elseif s.drops[1] then
        local first = s.drops[1]
        return "drops from " .. tostring(first.npc) .. (first.zone and (", " .. first.zone) or "")
    elseif s.taught then
        return "taught by " .. tostring(s.taught.npc) .. (s.taught.zone and (", " .. s.taught.zone) or "")
    elseif s.world then
        return "a world drop"
    end
    return ""
end
for _, prof in ipairs(L.Professions()) do
    local key = type(prof) == "table" and prof.key or prof
    local profName = type(prof) == "table" and prof.name or tostring(prof)
    for _, recipe in ipairs(L.Recipes(key) or {}) do
        local words = table.concat(recipe.stats or {}, " | ")
        local enchant = key == "enchanting" and not recipe.item and type(recipe.name) == "string" and string.find(recipe.name, "^Enchant ")
        local attached = key ~= "enchanting" and recipe.item and (string.find(words, "^Attaches ") or string.find(words, "^Permanently "))
        if enchant or attached then
            local a, h = L.Sources(recipe, "A"), L.Sources(recipe, "H")
            local best = a.any and a or h
            local mats = {}
            for _, reagent in ipairs(L.Reagents(recipe)) do
                mats[#mats + 1] = reagent.id .. ":" .. reagent.count .. ":" .. tostring(reagent.name)
            end
            out[#out + 1] = table.concat({
                recipe.spell, recipe.name, recipe.learn or 0, state(a), state(h), table.concat(L.Kinds(best), ","),
                where(best, profName), words, recipe.recipe and recipe.recipe.name or "", recipe.item or 0, profName,
                table.concat(mats, ";"),
            }, "\t")
        end
    end
end
Mock.realPrint(table.concat(out, "\n"))
