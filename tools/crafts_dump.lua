-- Reads every recipe that makes an item out of AKForeverRecipes' own data (its test harness loads the
-- addon) and prints one line per recipe, tab-separated - the input of tools/gen_crafts.py:
--   the made item's id, profession key, profession name, the recipe's name, the skill it is learned at,
--   how many one craft gives, the materials ("item id:count:name" with ";" between)
-- Run it from the AKForeverRecipes folder:   lua <this file> > crafts.tsv
package.path = "tests/?.lua;" .. package.path
local Mock = require("wowmock")
local ns = Mock.install()
Mock.login()
local L = ns.Lookup
local out = {}
for _, prof in ipairs(L.Professions()) do
    local key = type(prof) == "table" and prof.key or prof
    local profName = type(prof) == "table" and prof.name or tostring(prof)
    for _, recipe in ipairs(L.Recipes(key) or {}) do
        if recipe.item then
            local mats = {}
            for _, reagent in ipairs(L.Reagents(recipe)) do
                mats[#mats + 1] = reagent.id .. ":" .. reagent.count .. ":" .. tostring(reagent.name)
            end
            if #mats > 0 then
                out[#out + 1] = table.concat({
                    recipe.item, key, profName, tostring(recipe.name), recipe.learn or 0, recipe.makes or 1, table.concat(mats, ";"),
                }, "\t")
            end
        end
    end
end
Mock.realPrint(table.concat(out, "\n"))
