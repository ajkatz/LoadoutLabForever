-- Prices: what a thing costs in gold (the user, 2026-12-28: "can we build a max spend on reagants/upgrade
-- type of feature?"). Loadout Lab Forever reads no auction house itself: it asks the price addon you have -
-- Auctionator (its public API, Source/API/v1: GetAuctionPriceByItemID(callerID, itemID) -> the lowest unit
-- price it last saw, in copper; GetAuctionAgeByItemID -> whole days since) or AHledger (AHledgerAPI.GetPrice
-- (itemID) -> { minBuyout, median, updated }) - and nothing else of either. Auctionator first, as in
-- AKForeverEnchanter since 2026-12-26; '/ll prices ahledger' for the other (kept with the account).
--
-- A thing that is MADE (Data\Crafts.lua: every recipe that makes an item, out of AKForeverRecipes' data)
-- also costs what it is made of: the cheaper of the two is its price, and it is said which. What you hold
-- of a material - the bags, and the bank as it was last seen (Pool.Count) - is not bought again.
--
-- Not known here: a vendor's price (a thing only a vendor sells has no price unless somebody lists it), a
-- crafter's tip, the auction house's cut, and whether as many as you need are listed at that price.
local _, ns = ...

local Prices = { stats = { asked = 0 } }
ns.Prices = Prices

Prices.SOURCES = { auctionator = "Auctionator", ahledger = "AHledger" }
Prices.NO_SOURCE = "No prices: neither Auctionator nor AHledger is loaded."
Prices.DEPTH = 2 -- a material that has no price and is itself made: its own materials, this many steps down
local CALLER = "LoadoutLabForever"

local function auctionator()
    local a = rawget(_G, "Auctionator")
    local v1 = type(a) == "table" and type(a.API) == "table" and a.API.v1 or nil
    if type(v1) == "table" and type(v1.GetAuctionPriceByItemID) == "function" then
        return v1
    end
    return nil
end

local function ahledger()
    local a = rawget(_G, "AHledgerAPI")
    if type(a) == "table" and type(a.GetPrice) == "function" then
        return a
    end
    return nil
end

-- The addon you would rather ask: "auctionator" until you say otherwise.
function Prices.Preferred()
    return type(ns.db) == "table" and ns.db.prices == "ahledger" and "ahledger" or "auctionator"
end

function Prices.SetPreferred(word)
    word = type(word) == "string" and string.lower(word) or ""
    if not Prices.SOURCES[word] or type(ns.db) ~= "table" then
        return false
    end
    ns.db.prices = word ~= "auctionator" and word or nil
    Prices.Forget()
    ns:Fire("SPEND_CHANGED")
    return true
end

function Prices.Loaded(source)
    if source == "auctionator" then
        return auctionator() ~= nil
    end
    return source == "ahledger" and ahledger() ~= nil
end

-- Whose prices are used: the preferred addon when it is loaded, else the other, else nil. One for all.
function Prices.Source()
    local want = Prices.Preferred()
    if Prices.Loaded(want) then
        return want
    end
    local other = want == "auctionator" and "ahledger" or "auctionator"
    return Prices.Loaded(other) and other or nil
end

-- what was asked already, for as long as one list is being built (Prices.Forget empties it)
local memo = {}
local names -- [material] = its name, out of the recipes' data

function Prices.Forget()
    memo = {}
end

-- the recipes' data changed (the tests): read it again
function Prices.Reset()
    memo, names = {}, nil
    Prices.recipes = nil
end

-- One of an item on the auction house, in copper - nil where the price addon has none - and, from
-- Auctionator, the days since it saw the item.
function Prices.Auction(id)
    if type(id) ~= "number" then
        return nil
    end
    local had = memo[id]
    if had ~= nil then
        return had and had[1] or nil, had and had[2] or nil
    end
    Prices.stats.asked = Prices.stats.asked + 1
    local source, found = Prices.Source(), false
    if source == "auctionator" then
        local v1 = auctionator()
        local ok, price = pcall(v1.GetAuctionPriceByItemID, CALLER, id)
        price = ok and tonumber(price) or nil
        if price and price > 0 then
            local age
            if type(v1.GetAuctionAgeByItemID) == "function" then
                local fine, days = pcall(v1.GetAuctionAgeByItemID, CALLER, id)
                age = fine and tonumber(days) or nil
            end
            found = { price, age }
        end
    elseif source == "ahledger" then
        local ok, answer = pcall(ahledger().GetPrice, id)
        if ok and type(answer) == "table" then
            local low, median = tonumber(answer.minBuyout), tonumber(answer.median)
            local price = (low and low > 0 and low) or (median and median > 0 and median) or nil
            if price then
                found = { price }
            end
        end
    end
    memo[id] = found
    return found and found[1] or nil, found and found[2] or nil
end

------------------------------------------------------------------------
-- What a thing is made of (Data\Crafts.lua)
------------------------------------------------------------------------
-- [made item] = { { item, profession (its name), skill, makes, mats = { { id, count }, ... } }, ... }
local function recipes()
    if Prices.recipes then
        return Prices.recipes
    end
    local out = {}
    local data = type(ns.CraftData) == "table" and ns.CraftData or nil
    if data and type(data.recipes) == "string" then
        local professions = type(data.professions) == "table" and data.professions or {}
        for row in string.gmatch(data.recipes, "[^;]+") do
            local item, profession, skill, makes, rest = string.match(row, "^(%d+),(%d+),(%d+),(%d+),(.+)$")
            if item then
                local recipe = { item = tonumber(item), profession = professions[tonumber(profession)], skill = tonumber(skill),
                    makes = math.max(1, tonumber(makes) or 1), mats = {} }
                for mat, count in string.gmatch(rest, "(%d+):(%d+)") do
                    recipe.mats[#recipe.mats + 1] = { tonumber(mat), tonumber(count) }
                end
                if #recipe.mats > 0 then
                    out[recipe.item] = out[recipe.item] or {}
                    table.insert(out[recipe.item], recipe)
                end
            end
        end
    end
    Prices.recipes = out
    return out
end

-- the recipes that make an item; nil where none does
function Prices.Recipes(id)
    return recipes()[id]
end

-- a material's name as the recipes know it; nil for any other item
function Prices.Name(id)
    if not names then
        names = {}
        local data = type(ns.CraftData) == "table" and ns.CraftData or nil
        for item, name in string.gmatch(data and type(data.names) == "string" and data.names or "", "(%d+)=([^;]+)") do
            names[tonumber(item)] = name
        end
    end
    return names[id]
end

-- One of an item, however it is cheapest to come by: copper and "auction" | "materials"; nil where neither
-- is known. Made: one craft's materials at their own prices, shared by what it makes; a material without a
-- price that is itself made is priced the same way, Prices.DEPTH steps down. (What you hold is NOT taken
-- off here: Prices.Cost does that, once, for everything bought together.)
function Prices.Unit(id, depth)
    depth = depth or 0
    local auction = Prices.Auction(id)
    local made
    if depth < Prices.DEPTH then
        for _, recipe in ipairs(Prices.Recipes(id) or {}) do
            local sum = 0
            for _, mat in ipairs(recipe.mats) do
                local one = sum and Prices.Unit(mat[1], depth + 1) or nil
                sum = one and (sum + one * mat[2]) or nil
            end
            if sum and (not made or sum / recipe.makes < made) then
                made = sum / recipe.makes
            end
        end
    end
    if auction and (not made or auction <= made) then
        return auction, "auction"
    elseif made then
        return made, "materials"
    end
    return nil
end

-- What to get for ONE of a thing, by the cheaper way: { [item id] = count } - the thing itself (bought), or
-- its materials (made: the cheapest recipe with every price known) - and "auction" | "materials"; nil and
-- the names without a price where no way is priced. mats: materials named elsewhere (an enchant's
-- reagents, Enchants' row.mats = { { id, count, name }, ... }) - then the thing itself is `id` or nothing.
function Prices.Way(id, mats)
    local ways = {}
    if type(id) == "number" then
        local auction = Prices.Auction(id)
        if auction then
            ways[#ways + 1] = { need = { [id] = 1 }, cost = auction, how = "auction" }
        end
    end
    local lists = {}
    if type(mats) == "table" and #mats > 0 then
        lists[1] = { mats = mats, makes = 1 }
    elseif type(id) == "number" then
        lists = Prices.Recipes(id) or {}
    end
    local unpriced
    for _, recipe in ipairs(lists) do
        local need, sum, missing = {}, 0, {}
        for _, mat in ipairs(recipe.mats) do
            local count = mat[2] or 1
            if recipe.makes > 1 then
                count = count / recipe.makes
            end
            need[mat[1]] = (need[mat[1]] or 0) + count
            local one = Prices.Unit(mat[1], 1)
            if one then
                sum = sum + one * count
            else
                missing[#missing + 1] = mat[3] or Prices.Name(mat[1]) or ("item " .. tostring(mat[1]))
            end
        end
        if #missing == 0 then
            ways[#ways + 1] = { need = need, cost = sum, how = "materials", profession = recipe.profession }
        elseif not unpriced or #missing < #unpriced then
            unpriced = missing
        end
    end
    local best
    for _, way in ipairs(ways) do
        if not best or way.cost < best.cost then
            best = way
        end
    end
    if not best then
        return nil, nil, unpriced
    end
    return best.need, best.how, nil, best.profession
end

-- What a shopping list costs with what you hold taken off ONCE: needs = { { [item id] = count }, ... } of
-- everything bought together. -> copper (nil where a price is missing), and what is still to buy:
-- { { id, count, cost }, ... }.
function Prices.Cost(needs)
    local total = {}
    for _, need in ipairs(needs) do
        for id, count in pairs(need) do
            total[id] = (total[id] or 0) + count
        end
    end
    local ids = {}
    for id in pairs(total) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    local sum, buy = 0, {}
    for _, id in ipairs(ids) do
        local bags, bank = ns.Pool.Count(id)
        local short = total[id] - (bags or 0) - (bank or 0)
        if short > 0.0001 then
            local one = Prices.Unit(id, 1)
            if not one then
                return nil, buy
            end
            sum = sum + one * short
            buy[#buy + 1] = { id = id, count = short, cost = one * short }
        end
    end
    return sum, buy
end

------------------------------------------------------------------------
-- Gold, said and read
------------------------------------------------------------------------
-- Copper in words: "310g", "12g 40s", "85s", "40c". From a hundred gold on, whole gold alone.
function Prices.Gold(copper)
    if type(copper) ~= "number" then
        return "?"
    end
    copper = math.floor(copper + 0.5)
    if copper <= 0 then
        return "0g"
    end
    local gold, silver = math.floor(copper / 10000), math.floor(copper % 10000 / 100)
    if gold >= 100 then
        return math.floor(copper / 10000 + 0.5) .. "g"
    elseif gold > 0 then
        return gold .. "g" .. (silver > 0 and (" " .. silver .. "s") or "")
    elseif silver > 0 then
        return silver .. "s"
    end
    return copper .. "c"
end

-- A budget as typed, in gold: "150", "150g", "12.5", "20g 50s" -> copper; nil for anything else or nothing.
function Prices.Parse(words)
    if type(words) == "number" then
        return words > 0 and math.floor(words * 10000 + 0.5) or nil
    end
    words = string.lower(string.gsub(tostring(words or ""), "%s+", ""))
    local plain = tonumber(words)
    if plain then
        return plain > 0 and math.floor(plain * 10000 + 0.5) or nil
    end
    local gold, rest = string.match(words, "^([%d%.]+)g(.*)$")
    gold = tonumber(gold)
    if not gold then
        return nil
    end
    local silver = rest == "" and 0 or tonumber(string.match(rest, "^(%d+)s$"))
    if not silver then
        return nil
    end
    local copper = math.floor(gold * 10000 + silver * 100 + 0.5)
    return copper > 0 and copper or nil
end

-- for '/ll diag'
function Prices.Report()
    local count = 0
    for _ in pairs(recipes()) do
        count = count + 1
    end
    return { source = Prices.Source(), preferred = Prices.Preferred(), auctionator = Prices.Loaded("auctionator"),
        ahledger = Prices.Loaded("ahledger"), made = count, asked = Prices.stats.asked }
end
