-- Place: where a bonus "in Snowy areas" counts. This addon keeps no list of places of its own: it asks
-- AKForeverBiomes (its public table AKForeverBiomesAPI), which reads them from the game's tables. Without
-- that addon the search still runs - every piece counts for what it always gives - and a piece with a
-- bonus of a place says so on its row.
--
-- A choice is "here" (the place you stand in), "none" (no place: what the pieces always give) or a
-- biome's key ("snowy": anywhere Snowy - for packing before you travel).
local _, ns = ...

local Place = {}
ns.Place = Place
Place.stats = { asked = 0, boosted = 0, unread = 0 }

local function api()
    local found = _G.AKForeverBiomesAPI
    if type(found) == "table" and type(found.version) == "number" and found.version >= 1
        and type(found.Here) == "function" and type(found.Item) == "function" and type(found.Counts) == "function" then
        return found
    end
    return nil
end

function Place.Available()
    return api() ~= nil
end

-- the biomes that have a place in the game: { { key, name, short }, ... }
function Place.Biomes()
    local biomes = api() and type(api().Biomes) == "function" and ns.First(api().Biomes) or nil
    return type(biomes) == "table" and biomes or {}
end

local function namesOf(place)
    local names = {}
    for _, biome in ipairs(Place.Biomes()) do
        if type(biome) == "table" and place.biomes[biome.key] then
            names[#names + 1] = biome.short or biome.name or biome.key
        end
    end
    return table.concat(names, ", ")
end

-- The place a choice stands for: { biomes = { key = true }, zones = { id = true }, text } - nil for
-- "none", for a biome the other addon does not know, and without the other addon.
function Place.Of(choice)
    local biomes = api()
    if not biomes or choice == "none" or choice == nil then
        return nil
    end
    if choice == "here" then
        local here = ns.First(biomes.Here)
        if type(here) ~= "table" or type(here.biomes) ~= "table" then
            return nil
        end
        local place = { biomes = here.biomes, zones = type(here.zones) == "table" and here.zones or {} }
        place.text = namesOf(place)
        return place
    end
    for _, biome in ipairs(Place.Biomes()) do
        if type(biome) == "table" and biome.key == choice then
            return { biomes = { [choice] = true }, zones = {}, text = biome.short or biome.name or choice }
        end
    end
    return nil
end

-- The place an AREA is (a raid's, a dungeon's - the id the game's tables and the list of gear know it by):
-- { biomes, zones, text, area = true } as the other addon tells it (its Area, since its 0.1.2). Nil where
-- it does not know the area - and `false` where it is too old to be asked.
function Place.OfArea(area)
    local biomes = api()
    if not biomes or type(area) ~= "number" then
        return nil
    end
    if type(biomes.Area) ~= "function" then
        return false
    end
    local told = ns.First(biomes.Area, area)
    if type(told) ~= "table" or type(told.biomes) ~= "table" then
        return nil
    end
    local place = { biomes = told.biomes, zones = type(told.zones) == "table" and told.zones or {}, area = true }
    place.text = namesOf(place)
    return place
end

-- a place from what was kept of it - lists of biome keys and of zone-list ids (a boss's, learned at its
-- pull: Loadout.BossPlace). Nil without the other addon.
function Place.From(keys, zones)
    if not api() then
        return nil
    end
    local place = { biomes = {}, zones = {} }
    for _, key in ipairs(type(keys) == "table" and keys or {}) do
        if type(key) == "string" then
            place.biomes[key] = true
        end
    end
    for _, zone in ipairs(type(zones) == "table" and zones or {}) do
        if type(zone) == "number" then
            place.zones[zone] = true
        end
    end
    place.text = namesOf(place)
    return place
end

-- has the piece a bonus of its own that depends on the place (a set's does not count)?
function Place.Has(piece)
    local biomes = api()
    if not biomes or type(piece) ~= "table" then
        return false
    end
    local parts = ns.First(biomes.Item, piece.id, piece.lines)
    for _, part in ipairs(type(parts) == "table" and parts or {}) do
        if type(part) == "table" and type(part.where) == "table" and type(part.set) ~= "table" then
            return true
        end
    end
    return false
end

-- what the window's menu offers: { { key, text }, ... }
function Place.Choices()
    local choices = {}
    if not api() then
        return choices
    end
    local here = Place.Of("here")
    choices[#choices + 1] = { key = "here", text = "Here" .. ((here and here.text ~= "") and (" (" .. here.text .. ")") or "") }
    choices[#choices + 1] = { key = "none", text = "No place" }
    for _, biome in ipairs(Place.Biomes()) do
        if type(biome) == "table" and type(biome.key) == "string" then
            choices[#choices + 1] = { key = biome.key, text = biome.name or biome.key }
        end
    end
    return choices
end

-- Does the piece's bonus of a place count in `place`? Returns
--   boosted  true: its own bonus counts there (Worth.Outputs adds piece.boosts)
--   note     words for the row when something about a place is NOT in the number
function Place.Check(piece, place)
    local has = type(piece.boosts) == "table" and #piece.boosts > 0
    local biomes = api()
    if not biomes then
        return false, has and "has a bonus in some places (AKForeverBiomes tells where)" or nil
    end
    Place.stats.asked = Place.stats.asked + 1
    local parts = ns.First(biomes.Item, piece.id, piece.lines)
    if type(parts) ~= "table" or not place then
        return false, nil
    end
    local boosted, note = false, nil
    for _, part in ipairs(parts) do
        if type(part) == "table" and type(part.where) == "table" and ns.First(biomes.Counts, part.where, place) == true then
            if type(part.set) == "table" then
                note = "set bonus " .. (place.area and "there" or "here") .. " with " .. tostring(part.set.need) .. " pieces - not counted"
            else
                boosted = true
            end
        end
    end
    if boosted then
        Place.stats.boosted = Place.stats.boosted + 1
        local read = false
        for _, boost in ipairs(piece.boosts or {}) do
            read = read or type(boost.adds) == "table"
        end
        if not read then
            Place.stats.unread = Place.stats.unread + 1
            note = "boosted " .. (place.area and "there" or "here") .. " - a bonus the number does not count"
        end
    end
    return boosted, note
end

-- tell `fn` when the place you stand in changed
function Place.OnChange(fn)
    local biomes = api()
    if biomes and type(biomes.OnChange) == "function" then
        pcall(biomes.OnChange, fn)
    end
end
