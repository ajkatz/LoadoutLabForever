-- Upgrades: for one slot, the pieces you do NOT have that would beat what the set picks there, and
-- where each comes from (the user, 2026-12-12: "show improvements per slot (quests, drops, boe, raids,
-- dungeons)").
--
-- Which pieces exist and where they come from is Data/Gear.lua (generated from Wowhead's Forever item
-- lists: id, slot, level needed, item level, source). What a piece GIVES is asked from the game, the
-- same way as for a piece you own - so a piece here is worth exactly what it would be worth in your
-- bags: your role, your place, your "against", your weights.
--
-- The game knows an item only once it has been asked about it; the answer comes a moment later
-- (GET_ITEM_INFO_RECEIVED). So a list fills in: Upgrades.List says how many pieces it still waits for
-- and "UPGRADES_CHANGED" is fired when an answer came. To keep that small, only the pieces near the
-- picked piece's item level are asked about (WINDOW item levels below it and everything above), the
-- highest first, at most MOST of them, PER_PASS unknown ones at a time.
--
-- A piece of random enchantments ("of the Bear") is one row: the suffix that is worth most to you (see
-- "Random enchantments" below). Not listed: a piece
-- above your level, of the other faction, of another class, of an armor your class never wears, and a
-- piece whose tooltip paints a requirement red - unless it is one you can still earn (a standing with a
-- faction, a PvP rank): that piece is listed, and its row says what it needs.
local _, ns = ...

local Upgrades = {}
ns.Upgrades = Upgrades
Upgrades.stats = { lists = 0, parsed = 0, asked = 0, answers = 0, missing = 0, suffixes = 0, suffixNone = 0 }
Upgrades.last = nil -- the last list, for the report

local WINDOW, MOST, PER_PASS = 15, 150, 40
Upgrades.WINDOW, Upgrades.MOST, Upgrades.PER_PASS = WINDOW, MOST, PER_PASS

-- a slot of the set -> the game's inventory types that go there
local FITS = {
    [1] = { 1 }, [2] = { 2 }, [3] = { 3 }, [15] = { 16 }, [5] = { 5, 20 }, [9] = { 9 }, [10] = { 10 },
    [6] = { 6 }, [7] = { 7 }, [8] = { 8 }, [11] = { 11 }, [12] = { 11 }, [13] = { 12 }, [14] = { 12 },
    [16] = { 13, 21, 17 }, [17] = { 13, 22, 14, 23 }, [18] = { 15, 26, 25, 28 },
    [0] = { 24 }, [20] = { 27 }, -- a hunter's ammunition and quiver (tools/ammo.json)
}
local AMMO, QUIVER = 24, 27
local SHOT = { [2] = "arrow", [3] = "bullet" } -- an ammunition's or a quiver's subclass -> what it is, or holds
local TWO_HAND, ONE_HAND, THROWN = 17, 13, 25
local TWIN = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }
local HAND = { [16] = "main", [17] = "off", [18] = "ranged" }

-- where a piece comes from: the letter in the data -> the tag on the row
Upgrades.KINDS = {
    q = "Quest", d = "Dungeon", r = "Raid", m = "Drop", w = "World drop", v = "Vendor", c = "Crafted",
    p = "PvP", e = "Event", f = "Fished",
}
-- what a slot's list can be narrowed to besides the sources (the off hand's Shields, below)
Upgrades.FILTERS = {
    { key = "all", text = "Anything" },
}

-- THE SOURCES YOU TICK (the user, 2026-12-23: "lets have an ability allow to select sources - BoE, BoP,
-- dungeon, raid, pvp, etc as filterable in bis and regular results"; his picks: one tick list for
-- everything - BiS, every slot's list, "Drops here" - in place of each list's "From"; the eight kinds the
-- lists had). A source unticked is left out everywhere; so is a way of binding. Kept with the character:
-- cdb.sourcesOff = { [key] = true }. What you have is never left out.
Upgrades.SOURCES = {
    { key = "quest", text = "Quests", short = "quests", kinds = { q = true } },
    { key = "dungeon", text = "Dungeons", short = "dungeons", kinds = { d = true } },
    { key = "raid", text = "Raids", short = "raids", kinds = { r = true } },
    { key = "pvp", text = "PvP", short = "PvP", kinds = { p = true } },
    { key = "vendor", text = "Vendors", short = "vendors", kinds = { v = true } },
    { key = "crafted", text = "Crafted", short = "crafted", kinds = { c = true } },
    { key = "world", text = "World drops", short = "world drops", kinds = { w = true, e = true, f = true } },
    { key = "named", text = "Named drops", short = "named drops", kinds = { m = true } },
}
Upgrades.BINDS = {
    { key = "bop", text = "Bind on pickup", short = "BoP", bind = 1 },
    { key = "boe", text = "Bind on equip", short = "BoE", bind = 2 },
}
-- ... and a tick for each COLOUR of gear (the user, 2026-12-30: "for sources could we also have a checkbox
-- style for green/blue/purple gear"). The same ticks, the same lists; a colour with no tick (white, orange)
-- is never left out, and neither is what you have.
Upgrades.QUALITIES = {
    { key = "green", text = "Green (uncommon)", short = "greens", quality = 2 },
    { key = "blue", text = "Blue (rare)", short = "blues", quality = 3 },
    { key = "purple", text = "Purple (epic)", short = "purples", quality = 4 },
}
local SOURCE_OF, BIND_OF, SOURCE_KEYS = {}, {}, {}
local QUALITY_OF = {}
for _, quality in ipairs(Upgrades.QUALITIES) do
    SOURCE_KEYS[quality.key] = quality
    QUALITY_OF[quality.quality] = quality.key
end
for _, source in ipairs(Upgrades.SOURCES) do
    SOURCE_KEYS[source.key] = source
    for kind in pairs(source.kinds) do
        SOURCE_OF[kind] = source.key
    end
end
for _, bind in ipairs(Upgrades.BINDS) do
    SOURCE_KEYS[bind.key] = bind
    BIND_OF[bind.bind] = bind.key
end

function Upgrades.SourcesOff()
    local off = type(ns.cdb) == "table" and ns.cdb.sourcesOff or nil
    return type(off) == "table" and off or {}
end

function Upgrades.SourcesAll()
    return next(Upgrades.SourcesOff()) == nil
end

-- tick (on) or untick a source or a way of binding, by its key; false for a key there is none of
function Upgrades.SetSource(key, on)
    if not SOURCE_KEYS[key or ""] or type(ns.cdb) ~= "table" then
        return false
    end
    local off = type(ns.cdb.sourcesOff) == "table" and ns.cdb.sourcesOff or {}
    if (off[key] == true) == (not on) then
        return true
    end
    off[key] = (not on) and true or nil
    ns.cdb.sourcesOff = off
    ns:Fire("CHOICE_CHANGED")
    return true
end

function Upgrades.SetSourcesAll()
    if type(ns.cdb) == "table" and not Upgrades.SourcesAll() then
        ns.cdb.sourcesOff = nil
        ns:Fire("CHOICE_CHANGED")
    end
end

-- may a piece of the list be shown: its source is ticked, and its way of binding (a piece that binds in
-- no way the list knows goes by its source alone)
function Upgrades.SourceAllowed(entry, piece)
    local off = Upgrades.SourcesOff()
    if next(off) == nil then
        return true
    end
    local source = SOURCE_OF[type(entry) == "table" and entry.kind or ""]
    if source and off[source] then
        return false
    end
    if off.raid and Upgrades.Through(entry) then
        return false -- a quest's reward that takes a raid drop goes with the raids as well as with the quests
    end
    local colour = QUALITY_OF[type(entry) == "table" and entry.quality or 0]
    if colour and off[colour] then
        return false
    end
    local bind = BIND_OF[type(piece) == "table" and piece.bind or 0]
    return not (bind and off[bind])
end

-- the ticks in a few words, for the chip: nil with everything ticked; "no raids, no PvP"; where more is
-- unticked than ticked, "only dungeons, quests" (and "no BoE" after it)
function Upgrades.SourcesWords()
    local off = Upgrades.SourcesOff()
    if next(off) == nil then
        return nil
    end
    local without, with, binds = {}, {}, {}
    for _, source in ipairs(Upgrades.SOURCES) do
        if off[source.key] then
            without[#without + 1] = "no " .. source.short
        else
            with[#with + 1] = source.short
        end
    end
    for _, list in ipairs({ Upgrades.BINDS, Upgrades.QUALITIES }) do
        for _, bind in ipairs(list) do
            if off[bind.key] then
                binds[#binds + 1] = "no " .. bind.short
            end
        end
    end
    local words
    if #with == 0 then
        words = "none"
    elseif #without > #with then
        words = "only " .. table.concat(with, ", ")
    else
        words = table.concat(without, ", ")
    end
    if #binds > 0 then
        words = words .. (words ~= "" and ", " or "") .. table.concat(binds, ", ")
    end
    return words
end
-- For the off hand of a class that holds one: shields on their own, each against the best shield you
-- have. (The user, 2026-12-15: "for off hand i'm only seeing held in offhand, not shield on a shaman":
-- healing alone, a shield's armor is worth nothing, so every shield lost to a tome and none was listed.)
local SHIELDS = { key = "shield", text = "Shields", shield = true }
local OFF_HAND, SHIELD = 17, 14
-- And in every other list of the off hand the best shields are there too, worth less than the pick or not
-- (the user, the same day: "it's just that there is the option to use a shield and it was only showing
-- offhand"): BEST_SHIELDS of them that beat your own best one, after at most AHEAD other pieces.
local BEST_SHIELDS, AHEAD = 3, 3
local BIND_ON_EQUIP = 2
local BIND_ON_PICKUP = 1
-- the professions a red line may name ("Requires Blacksmithing (250)"): a skill you can still train
local PROFESSIONS = { alchemy = true, blacksmithing = true, enchanting = true, engineering = true, herbalism = true,
    leatherworking = true, mining = true, skinning = true, tailoring = true }
local professions -- { [name in small letters] = true }: the ones you have, once the client said
-- Below the pick (the user, 2026-12-16: "it should also show the downgrades / sidegrades (show hide
-- option)"): a piece worth up to SIDE of the pick's worth less is a sidegrade, one worth less than that a
-- downgrade. LOWER_MOST of what you do not have, the best of them; your own pieces all of them. A piece
-- that is worth nothing to the role is neither.
local SIDE, LOWER_MOST = 0.05, 30
local NOTHING = 0.0001
-- Leveling (the user, 2026-12-19: "for leveling, it should show stuff only available at your level and
-- shade grey things that are within 5 levels"): a piece of up to LEVELS_AHEAD levels above yours is listed
-- in grey with the level it needs; one further up is not listed. Never past the highest level there is.
local LEVELS_AHEAD, HIGHEST = 5, 60

-- A piece the number cannot weigh: worth nothing by it, yet with an effect it leaves out (a totem's
-- "Increases the damage of your shocks": the user, 2026-12-19: "it just needs to be able to show all item
-- options for something like a shaman totem"). Where the slot's pick is worth nothing either, every such
-- piece is listed, the highest item level first; elsewhere LOWER_MOST of them follow the downgrades.
-- A relic - totem, libram, idol - is such a piece whatever was read off it: all it has is its effect.
local function unweighed(piece, score)
    return score <= NOTHING and (piece.equipLoc == "INVTYPE_RELIC" or (type(piece.uncounted) == "table" and #piece.uncounted > 0))
end

-- Raids the game does not hold yet. A piece whose source lies in one of them - a boss's drop, or a
-- quest of the place - is LEFT OUT of the list (the user, 2026-12-14, after a day of seeing them greyed:
-- "also seeing stuff from like bwl and mc that isn't out - only have gear that is in the game
-- modeled"; his first answer, 2026-12-13, had been "Grey, not open yet"). The game is not even asked
-- about such a piece. One list, to be shortened as the raids open; the same five AKForeverRecipes greys.
--   [zone id in the gear data] = true
Upgrades.CLOSED = {
    [2717] = true,  -- Molten Core
    [2677] = true,  -- Blackwing Lair
    [1977] = true,  -- Zul'Gurub
    [3429] = true,  -- Ruins of Ahn'Qiraj
    [3428] = true,  -- Ahn'Qiraj
    [16076] = true, -- Temple of Ahn'Qiraj
    [3456] = true,  -- Naxxramas
}

-- The PvP season's rank points: the faction the game's own rank window reads (PVPRankFrame). A rank opens
-- week by week, for everybody at once; a piece of a higher rank than this week's limit is in the game but
-- nobody can have it yet (the user, 2026-12-16: "it is also showing the high warlord weapon as available
-- which is techincally true but it is time locked"). First left out; since 2026-12-19 listed in GREY like
-- every piece behind a rank or a standing you do not have (the user: "it needs to ... "grey out" things
-- that are potentially available like behind rep/pvp/time unlocks too"), plain the week the rank opens.
-- A closed raid's pieces are not in the game at all and stay out.
local RANK_POINTS = 2800

-- armor (item class 4) by its subclass: the classes that ever wear it. Cloth, cloaks, rings and the
-- like are everyone's. (Mail and plate before the level they open at: the tooltip's red line says no.)
local ARMOR = {
    [2] = { ROGUE = true, DRUID = true, HUNTER = true, SHAMAN = true, WARRIOR = true, PALADIN = true },
    [3] = { HUNTER = true, SHAMAN = true, WARRIOR = true, PALADIN = true },
    [4] = { WARRIOR = true, PALADIN = true },
    [6] = { WARRIOR = true, PALADIN = true, SHAMAN = true },
    [7] = { PALADIN = true }, [8] = { DRUID = true }, [9] = { SHAMAN = true },
}
local CLASS_BIT = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11,
}

------------------------------------------------------------------------
-- The data
------------------------------------------------------------------------
local parsed = {}
local through -- [item id] = the raid's zone: pieces that are not a raid's loot and still take one (data.through)
local behind -- [item id] = the closed raid's zone: pieces whose source names another place (data.behind)

local function waitsFor(id)
    if not behind then
        behind = {}
        -- gear's, and the consumables' (a recipe sold for a standing a closed raid alone gives)
        -- and the recipes' (Data\Crafts.lua): a crafted piece one of whose materials only a closed raid gives - the
        -- user, 2026-12-28: "sulfuron hammer is my bis in game although there are materials to craft it not
        -- currently available afaik"
        for _, data in ipairs({ ns.GearData or false, ns.ConsumeData or false, ns.CraftData or false }) do
            for zone, ids in pairs(type(data) == "table" and type(data.behind) == "table" and data.behind or {}) do
                for item in string.gmatch(ids, "%d+") do
                    behind[tonumber(item)] = zone
                end
            end
        end
    end
    return behind[id]
end

function Upgrades.Pieces()
    local data = ns.GearData
    return type(data) == "table" and type(data.pieces) == "number" and data.pieces or 0
end

-- the entries of one inventory type, cut up on first use:
-- { id, class, sub, need, level, quality, side, classes, kind, name, zone, new, updated, boss, get, tree }
-- (`get`: the level it takes to get the piece - its quest's - where the list knows one, else 0; `tree`:
-- the tree of random enchantments it rolls from, else 0)
function Upgrades.Entries(invType)
    local list = parsed[invType]
    if list then
        return list
    end
    list = {}
    local data = ns.GearData
    local text = type(data) == "table" and type(data.slots) == "table" and data.slots[invType] or nil
    if type(text) == "string" then
        for entry in string.gmatch(text, "[^;]+") do
            local id, class, sub, need, level, quality, side, classes, kind, name, zone, marks, rest =
                string.match(entry, "^(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%a),(%d+),(%d+),(%a*)(.*)$")
            local get, tree
            if id and rest ~= "" then
                get, tree = string.match(rest, "^,(%d+)$"), nil
                if not get then
                    get, tree = string.match(rest, "^,(%d+),(%d+)$")
                end
                if not get then
                    id = nil
                end
            end
            if id then
                list[#list + 1] = {
                    id = tonumber(id), class = tonumber(class), sub = tonumber(sub), need = tonumber(need),
                    level = tonumber(level), quality = tonumber(quality), side = tonumber(side),
                    classes = tonumber(classes), kind = kind, name = tonumber(name), zone = tonumber(zone),
                    new = string.find(marks, "n", 1, true) ~= nil, updated = string.find(marks, "u", 1, true) ~= nil,
                    boss = string.find(marks, "b", 1, true) ~= nil, invType = invType, get = tonumber(get) or 0,
                    tree = tonumber(tree) or 0,
                }
            else
                Upgrades.stats.unread = (Upgrades.stats.unread or 0) + 1
            end
        end
    end
    Upgrades.stats.parsed = Upgrades.stats.parsed + #list
    parsed[invType] = list
    return list
end

local rolls = {}    -- [tree id] = { bonus ids } or false
local variants = {} -- [item id] = { base = the plain piece, [bonus id] = the piece with that suffix, or false }
local shapes = {}   -- [bonus id] = { [stat] = its share } or false
local doors         -- [area id] = { level, from }: the level a dungeon's door asks (Upgrades.Doors)

-- The professions you have, by their names in small letters ({ leatherworking = true, ... }) - nil while
-- the client has not said (no such call, a secret, a book that names nothing): then nothing is claimed.
-- Read once; asked again when the skills change.
function Upgrades.Professions()
    if professions then
        return professions
    end
    local slots = ns.Readable(_G.GetProfessions)
    if not slots or type(_G.GetProfessionInfo) ~= "function" then
        return nil
    end
    local found = {}
    for index = 1, 6 do
        local slot = ns.ReadableNumber(slots[index])
        local told = slot and ns.Readable(_G.GetProfessionInfo, slot) or nil
        local name = told and ns.ReadableString(told[1]) or nil
        if name then
            found[string.lower(name)] = true
        end
    end
    professions = next(found) and found or nil
    return professions
end

ns:On("SKILL_LINES_CHANGED", function()
    professions = nil
    ns:Fire("UPGRADES_CHANGED")
end)

function Upgrades.Forget()
    parsed, behind, professions, through = {}, nil, nil, nil
    Upgrades.places = nil
    rolls, variants, shapes = {}, {}, {}
    doors = nil
    if Upgrades.ForgetBis then
        Upgrades.ForgetBis()
    end
    if Upgrades.ForgetJob then
        Upgrades.ForgetJob()
    end
end

-- The level each instance asks at its door, by its name in small letters: what the group finder's own
-- table says (C_LFGList activities: `minLevel`, the level the game requires - never the suggested one). An
-- instance of several wings opens with its first. Empty on a client that tells none. Kept once it holds
-- anything: the finder's table may not be there yet at login.
function Upgrades.PlaceLevels()
    if Upgrades.places then
        return Upgrades.places
    end
    local found, any = {}, false
    local list = type(C_LFGList) == "table" and C_LFGList or nil
    local categories = list and ns.First(list.GetAvailableCategories)
    for _, category in ipairs(type(categories) == "table" and categories or {}) do
        local ids = ns.First(list.GetAvailableActivities, category)
        for _, id in ipairs(type(ids) == "table" and ids or {}) do
            local info = ns.First(list.GetActivityInfoTable, id)
            if type(info) == "table" and ns.First(function() return info.isPvpActivity end) ~= true then
                local level = ns.ReadableNumber(info.minLevel)
                if level and level > 1 then
                    local map = ns.ReadableNumber(info.mapID)
                    local names = { ns.ReadableString(info.fullName), map and ns.ReadableString(ns.First(_G.GetRealZoneText, map)) or nil }
                    for index = 1, 2 do
                        local name = names[index] and string.lower(names[index])
                        if name and (not found[name] or level < found[name]) then
                            found[name], any = level, true
                        end
                    end
                end
            end
        end
    end
    if any then
        Upgrades.places = found
    end
    return found
end

-- The level each dungeon asks at its door, by the id of its area: { level, from } - the list's own
-- (Data/Places.lua), for a client whose finder tells none (Forever's told none, 2026-12-23). from "classic":
-- Classic's door, not checked on Forever; "range": no door is known, so where the dungeon's level range
-- starts. A dungeon of several wings opens with its first. Raids are not told.
function Upgrades.Doors()
    if doors then
        return doors
    end
    doors = {}
    local data = type(ns.PlaceData) == "table" and type(ns.PlaceData.places) == "table" and ns.PlaceData.places or {}
    for _, place in ipairs(data) do
        if type(place) == "table" and place.kind == "dungeon" then
            local level, from = place.door, "classic"
            if type(level) ~= "number" then
                level, from = type(place.levels) == "table" and place.levels[1] or nil, "range"
            end
            if type(level) == "number" and level > 1 then
                local areas = { place.zone }
                for _, zone in ipairs(type(place.zones) == "table" and place.zones or {}) do
                    areas[#areas + 1] = zone
                end
                for _, zone in ipairs(areas) do
                    if type(zone) == "number" and (not doors[zone] or level < doors[zone].level) then
                        doors[zone] = { level = level, from = from, name = place.name }
                    end
                end
            end
        end
    end
    return doors
end

-- The level it takes to GET a piece, and why ("for the quest", "to enter"): its quest's level
-- or its place's door, whichever is higher. 0 when the list and the game know of none. The door: what the
-- game's finder says, else the list's own (Upgrades.Doors).
function Upgrades.GetLevel(entry)
    if type(entry) ~= "table" then
        return 0
    end
    local level, why = entry.get or 0, "for the quest"
    local data = type(ns.GearData) == "table" and ns.GearData or {}
    local zone = type(data.zones) == "table" and data.zones[entry.zone or 0] or nil
    local door = type(zone) == "string" and Upgrades.PlaceLevels()[string.lower(zone)] or nil
    if not door then
        local own = Upgrades.Doors()[entry.zone or 0]
        door = own and own.level or nil
    end
    if door and door > level then
        level, why = door, "to enter" -- the row names the place already
    end
    return level, why
end

-- An entry's source, in words: the tag ("Dungeon") and what follows it ("Scarlet Commander Mograine,
-- Scarlet Monastery").
function Upgrades.Source(entry)
    local data = type(ns.GearData) == "table" and ns.GearData or {}
    local name = type(data.names) == "table" and data.names[entry.name] or nil
    local zone = type(data.zones) == "table" and data.zones[entry.zone] or nil
    local words
    if name and zone then
        words = name .. ", " .. zone
    else
        words = name or zone or ""
    end
    local raid, raidName = Upgrades.Through(entry)
    if raid and raid == entry.zone then
        words = words .. " (takes the raid)"
    elseif raid then
        words = (words ~= "" and (words .. "; ") or "") .. "takes a raid drop: " .. raidName
    end
    return Upgrades.KINDS[entry.kind] or "Other", words
end

-- THROUGH A RAID (the user, 2026-12-28: "when i exclude raid gear im seeing the ony head ring reward: this is
-- a quest reward but the drop comes from raid. i want that nuance recorded"). A piece that is not a raid's
-- own loot and cannot be had without one - the ring for Onyxia's head, the blade forged in her breath: the
-- gear data's `through` table (tools/gen_gear.py), [the raid's zone] = its pieces. Its source says so, and
-- it is left out with Raids unticked (Upgrades.SourceAllowed) as well as with its own kind.
-- -> the raid's zone id and its name; nil for any other piece.
function Upgrades.Through(entry)
    if type(entry) ~= "table" then
        return nil
    end
    local data = type(ns.GearData) == "table" and ns.GearData or {}
    if not through then
        through = {}
        for zone, ids in pairs(type(data.through) == "table" and data.through or {}) do
            for item in string.gmatch(ids, "%d+") do
                through[tonumber(item)] = zone
            end
        end
    end
    local zone = through[entry.id]
    if not zone then
        return nil
    end
    return zone, type(data.zones) == "table" and data.zones[zone] or "a raid"
end

-- The place's name when an entry's source lies in a raid that is not open yet, or needs one; nil otherwise.
function Upgrades.Closed(entry)
    if type(entry) ~= "table" then
        return nil
    end
    local zone = Upgrades.CLOSED[entry.zone] and entry.zone or waitsFor(entry.id)
    if not zone or not Upgrades.CLOSED[zone] then
        return nil
    end
    for _, data in ipairs({ ns.GearData or false, ns.ConsumeData or false }) do
        local name = type(data) == "table" and type(data.zones) == "table" and data.zones[zone]
        if name then
            return name
        end
    end
    return "A raid"
end

-- The highest PvP rank anybody can have this week - or yours, when that is higher; nil when there is no
-- limit or the game does not tell.
function Upgrades.RankCap()
    local api = type(C_MajorFactions) == "table" and C_MajorFactions or nil
    local info = api and ns.First(api.GetMajorFactionProgressionInfo, RANK_POINTS)
    if type(info) ~= "table" then
        return nil
    end
    local cap = ns.ReadableNumber(info.currentWeekProgressiveMaxLevel)
    if not cap or cap <= 0 then
        return nil
    end
    return math.max(cap, ns.ReadableNumber(info.renownLevel) or 0)
end

-- The rank a PvP piece needs when nobody can have it yet this week; nil otherwise. (`cap`: what RankCap said.)
function Upgrades.RankLocked(entry, cap)
    if type(entry) ~= "table" or entry.kind ~= "p" then
        return nil
    end
    local _, words = Upgrades.Source(entry)
    local rank = tonumber(string.match(words, "^Rank (%d+)"))
    cap = cap or (rank and Upgrades.RankCap())
    return rank and cap and rank > cap and rank or nil
end

------------------------------------------------------------------------
-- Asking the game
------------------------------------------------------------------------
local waiting = {}  -- [item id] = true: asked, no answer yet
local missing = {}  -- [item id] = true: the game does not have it

-- The piece of an id: the piece, false (not gear, or the game does not have it), or nil while the game
-- has not answered (asking is what makes it answer). mayRead (a function, asked only for a piece not read
-- yet) says false: the piece is left unread (nil, true) - reading is the work, and a pass does only its
-- share of it. Third: true when it was read now.
local function pieceOf(id, mayRead)
    if missing[id] then
        return false
    end
    local api = type(C_Item) == "table" and C_Item or nil
    if not api then
        return false
    end
    if not waiting[id] then
        -- an id the game has never heard of answers nothing here, at once
        local instant = ns.Readable(api.GetItemInfoInstant, id)
        if not instant or instant[1] == nil then
            missing[id] = true
            Upgrades.stats.missing = Upgrades.stats.missing + 1
            return false
        end
    end
    local answer = ns.Readable(api.GetItemInfo, id)
    local link = answer and ns.ReadableString(answer[2]) or nil
    if not link then
        if not waiting[id] then
            waiting[id] = true
            Upgrades.stats.asked = Upgrades.stats.asked + 1
        end
        return nil
    end
    waiting[id] = nil
    local known = ns.Pool.Has(link)
    if not known and mayRead ~= nil and not mayRead() then
        return nil, true
    end
    return ns.Pool.Piece(link) or false, false, not known
end

-- does the game hold the item already (asking about it then costs nothing)?
local function cached(id)
    local api = type(C_Item) == "table" and C_Item or nil
    return api ~= nil and ns.First(api.IsItemDataCachedByID, id) == true
end

function Upgrades.Waiting()
    local count = 0
    for _ in pairs(waiting) do
        count = count + 1
    end
    return count
end

ns:On("GET_ITEM_INFO_RECEIVED", function(_, id, success)
    if ns.AnySecret(id, success) or type(id) ~= "number" or not waiting[id] then
        return
    end
    Upgrades.stats.answers = Upgrades.stats.answers + 1
    if Upgrades.Answered then
        Upgrades.Answered(id)
    end
    if success == false then
        waiting[id] = nil
        missing[id] = true
        Upgrades.stats.missing = Upgrades.stats.missing + 1
    end
    ns:Fire("UPGRADES_CHANGED")
end)

------------------------------------------------------------------------
-- Random enchantments
------------------------------------------------------------------------
-- A green "of the Eagle" is its item with a bonus id on the link (as the auction house writes it:
-- "item:10097::::::::60:1489::1:1:12719"). Which ids a piece can roll is its tree's list (GearData.trees,
-- from the game's own tables); what the piece then gives is asked from the game like any other piece's.
-- A share of them a moment (SUFFIXES_PER_PASS of them at one reading of the clock), the rest SUFFIX_WAIT
-- seconds later: thirty suffixes of fifty greens read in one frame would be felt.
local SUFFIXES_PER_PASS, SUFFIX_WAIT = 120, 0.05
Upgrades.SUFFIXES_PER_PASS, Upgrades.SUFFIX_WAIT = SUFFIXES_PER_PASS, SUFFIX_WAIT
local OTHER_SUFFIXES = 3 -- how many more suffixes a row names
local share, again, stamp = SUFFIXES_PER_PASS, false, nil

local function canWait()
    return type(C_Timer) == "table" and type(C_Timer.After) == "function"
end

-- what a pass left unread is read on the next: one timer brings it ("UPGRADES_CHANGED")
local function soon()
    if not again then
        again = true
        C_Timer.After(SUFFIX_WAIT, function()
            again = false
            ns.SafeCall(function()
                ns:Fire("UPGRADES_CHANGED")
            end)
        end)
    end
end

-- the bonus ids an entry can roll; nil when it rolls none (or the list does not know its tree)
function Upgrades.Suffixes(entry)
    local tree = type(entry) == "table" and entry.tree or 0
    if type(tree) ~= "number" then
        return nil
    end
    if rolls[tree] == nil then
        local data = ns.GearData
        local text = type(data) == "table" and type(data.trees) == "table" and data.trees[tree] or nil
        local list = {}
        for bonus in string.gmatch(type(text) == "string" and text or "", "[^,]+") do
            list[#list + 1] = tonumber(bonus)
        end
        rolls[tree] = #list > 0 and list or false
    end
    return rolls[tree] or nil
end

-- Which stats a suffix raises, and in what shares of the piece's budget ({ str = 6666, agi = 6666 }: "of the
-- Tiger") - the game's own table of the suffixes, in the list. Nil where the list does not say. The shares
-- tell which suffixes are worth reading for a role; the amounts are the game's own, read from the piece.
function Upgrades.SuffixShape(bonus)
    if shapes[bonus] == nil then
        local data = ns.GearData
        local text = type(data) == "table" and type(data.shapes) == "table" and data.shapes[bonus] or nil
        local shape = false
        if type(text) == "string" then
            shape = {}
            for field, share in string.gmatch(text, "(%a+):(%d+)") do
                shape[field] = (shape[field] or 0) + tonumber(share)
            end
            if next(shape) == nil then
                shape = false
            end
        end
        shapes[bonus] = shape
    end
    return shapes[bonus] or nil
end

function Upgrades.SuffixLink(id, bonus, level)
    return "item:" .. id .. "::::::::" .. (level or "") .. "::::1:" .. bonus
end

-- An entry's piece with one suffix: the piece, false (the game makes nothing of it), nil when this pass
-- has read its share (it is read on the next one, which a timer brings).
local function variantOf(entry, base, bonus, level, free)
    local kept = variants[entry.id]
    if not kept or kept.base ~= base then
        kept = { base = base } -- the plain piece was read anew: so are its suffixes
        variants[entry.id] = kept
    end
    local piece = kept[bonus]
    if piece == nil then
        local now = ns.Number(_G.GetTime)
        if now ~= stamp then
            stamp, share = now, SUFFIXES_PER_PASS
        end
        if not free then -- (free: the caller keeps count of its own readings - BiS's job)
            if share <= 0 and canWait() then
                soon()
                return nil
            end
            share = share - 1
        end
        piece = ns.Items.Read(Upgrades.SuffixLink(entry.id, bonus, level)) or false
        Upgrades.stats.suffixes = Upgrades.stats.suffixes + 1
        if not piece then
            Upgrades.stats.suffixNone = Upgrades.stats.suffixNone + 1
        elseif not Upgrades.stats.suffixSample then
            -- the first suffix read, for the report: does this client name it, and does it add anything?
            local adds, mine, plain = 0, piece.flat or {}, base.flat or {}
            for field, amount in pairs(mine) do
                if amount ~= (plain[field] or 0) then
                    adds = adds + 1
                end
            end
            for field in pairs(plain) do
                if mine[field] == nil then
                    adds = adds + 1
                end
            end
            Upgrades.stats.suffixSample = { link = piece.link, name = piece.name, plain = base.name, adds = adds }
        end
        if piece then
            local data = ns.GearData
            local words = type(data) == "table" and type(data.suffixes) == "table" and data.suffixes[bonus] or nil
            piece.suffix, piece.suffixName = bonus, type(words) == "string" and words or nil
            if piece.suffixName and piece.name == base.name then
                piece.name = base.name .. " " .. piece.suffixName -- a client that names the bare item
            end
        end
        kept[bonus] = piece
    end
    return piece
end

-- A green's suffixes weighed for a hand, the best first: { piece, with, worth, bonus } each. False while
-- a share of them is unread; nil when the entry rolls none. The suffix you already hold is not among them.
-- `lend`: what a bare piece is lent before it is weighed (the enchant of the piece to beat), or nil.
local function suffixesOf(view, entry, base, hand, level, lend)
    local list = Upgrades.Suffixes(entry)
    if not list then
        return nil
    end
    local held = type(view.ownedSuffix) == "table" and view.ownedSuffix[entry.id] or nil
    local options = {}
    for _, bonus in ipairs(list) do
        local piece = variantOf(entry, base, bonus, level)
        if piece == nil then
            return false
        elseif piece and not (held and held[bonus]) then
            local with = lend and lend(piece) or nil
            options[#options + 1] = { piece = piece, with = with, bonus = bonus,
                worth = view.worth({ piece = with or piece, source = "upgrade",
                    key = "upgrade:" .. entry.id .. ":" .. bonus .. (with and (":" .. with.carried) or "") }, hand) }
        end
    end
    if #options == 0 then
        return nil
    end
    table.sort(options, function(a, b)
        if a.worth.score ~= b.worth.score then
            return a.worth.score > b.worth.score
        end
        return a.bonus < b.bonus
    end)
    return options
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
Upgrades.CLASS_BIT = CLASS_BIT

local function who(view)
    local side = ns.Faction()
    local level = type(view.level) == "number" and view.level or 60
    local highest = ns.Number(_G.GetMaxPlayerLevel) or HIGHEST
    return {
        level = level,
        -- the highest level a listed piece may need: your max level where you set one (Loadout.MaxLevel),
        -- else five levels on
        reach = math.max(level, math.min(ns.Loadout and ns.Loadout.MaxLevel() or (level + LEVELS_AHEAD), highest)),
        class = ns.class,
        built = ns.as and ns.Built or nil, -- a built character: what it can hold and wear is by its class's rules
        shoots = view.shoots, -- what the set's ranged weapon shoots, once the set is worked out
        bit = CLASS_BIT[ns.class or ""],
        side = side == "Alliance" and 1 or (side == "Horde" and 2 or nil),
    }
end

local function fits(entry, me)
    if entry.need > me.reach or Upgrades.GetLevel(entry) > me.reach then
        return false
    end
    if (entry.side == 1 or entry.side == 2) and me.side and entry.side ~= me.side then
        return false
    end
    if entry.classes > 0 and me.bit and math.floor(entry.classes / 2 ^ (me.bit - 1)) % 2 ~= 1 then
        return false
    end
    if entry.class == 4 and ARMOR[entry.sub] and not ARMOR[entry.sub][me.class or ""] then
        return false
    end
    -- A BUILT CHARACTER (Built.lua): no tooltip is red for it, so what it can hold is by its class's rules -
    -- the kinds of weapon it can train, and mail or plate only from the level it opens at
    if me.built then
        if entry.class == 2 and not me.built.CanWield(me.class or "", entry.sub) then
            return false
        end
        local from = entry.class == 4 and me.built.ArmorFrom(me.class or "", entry.sub) or nil
        if from and me.level < from then
            return false
        end
    end
    -- a hunter can hold a thrown weapon, and it fires no Auto Shot: not one to offer
    if me.class == "HUNTER" and entry.invType == THROWN then
        return false
    end
    -- ammunition and quivers: a hunter's, and of the kind the set's ranged weapon shoots (arrows are
    -- nothing to a gun)
    if entry.invType == AMMO or entry.invType == QUIVER then
        if me.class ~= "HUNTER" or (me.shoots and SHOT[entry.sub] ~= me.shoots) then
            return false
        end
    end
    return true
end

local function rowOf(view, slotId)
    for _, row in ipairs(view.rows) do
        if row.slot == slotId then
            return row
        end
    end
    return nil
end

-- the words of a red line you can still do something about, without its "Requires"; nil for any other
local STANDINGS = { "friendly", "honored", "revered", "exalted" }
local function earnable(words, entry)
    local need = string.match(words, "^Requires (.+)$")
    if not need then
        return nil -- "Plate", "Classes: Priest"
    end
    local lower = string.lower(need)
    for _, standing in ipairs(STANDINGS) do
        if string.find(lower, "%- " .. standing .. "$") then
            return need
        end
    end
    -- a profession's skill ("Blacksmithing (250)"): one you can train
    local craft = string.match(lower, "^(%a+) %(%d+%)$")
    if craft and PROFESSIONS[craft] then
        return need
    end
    -- a PvP piece: what is left is the rank - not a level, nor a skill ("Blacksmithing (300)")
    if entry.kind == "p" and not string.find(lower, "^level %d") and not string.find(lower, "%(%d+%)$") then
        return need
    end
    return nil
end

-- What a piece's red lines ask for: "" when there is none, words when all of it can be earned, nil when
-- you can never wear it as you are. `reach`: a level up to this one is no obstacle (and not among the
-- words: Upgrades.Level says it).
function Upgrades.Needs(piece, entry, reach)
    local needs = {}
    for _, words in ipairs(piece.red or {}) do
        local level = tonumber(string.match(words, "^Requires Level (%d+)$"))
        if not (level and reach and level <= reach) then
            local need = earnable(words, entry)
            if need then
                needs[#needs + 1] = need
            elseif level or not ns.as then
                return nil
            end
            -- (a built character: a line that is red because of what YOU are - "Plate", "Classes: Rogue",
            -- a weapon skill - says nothing of it; the list's own class and kind rules decided: fits)
        end
    end
    return table.concat(needs, ", ")
end

-- The level a piece needs: the game's word for it, or the list's where that is higher.
function Upgrades.Level(piece, entry)
    return math.max(type(piece.minLevel) == "number" and piece.minLevel or 0, type(entry) == "table" and entry.need or 0)
end

-- All a piece still needs, in words: its level when that is above yours, then the red lines'. Nil when
-- you can never wear it as you are, or not within the levels listed.
-- A crafted piece that binds when it is made is its maker's alone (the user, 2026-12-21: "it's showing me
-- BoP leatherworking patterns although i'm not a leatherworker. i'd expect for professions i dont have
-- this would be grey"): the profession you would need, where the client said which ones you have and
-- this is not among them.
local function makerOf(piece, entry)
    if entry.kind ~= "c" or piece.bind ~= BIND_ON_PICKUP then
        return nil
    end
    local names = type(ns.GearData) == "table" and ns.GearData.names or nil
    local name = type(names) == "table" and names[entry.name] or nil
    local have = Upgrades.Professions()
    if type(name) ~= "string" or name == "" or not have or have[string.lower(name)] then
        return nil
    end
    return name
end

local function needsOf(piece, entry, me)
    local needs, level = Upgrades.Needs(piece, entry, me.reach), Upgrades.Level(piece, entry)
    local get, why = Upgrades.GetLevel(entry)
    local maker = needs and makerOf(piece, entry) or nil
    if maker and not string.find(needs, maker, 1, true) then -- (a red line that names the skill says it already)
        needs = (needs ~= "" and (needs .. ", ") or "") .. maker .. " (it binds to its maker)"
    end
    if not needs or level > me.reach then
        return nil
    elseif get > me.level and get > level then -- (one out of reach was never looked at: fits)
        return "level " .. get .. " " .. why .. (needs ~= "" and (", " .. needs) or "")
    elseif level > me.level then
        return "level " .. level .. (needs ~= "" and (", " .. needs) or "")
    end
    return needs
end

-- what the list of a slot can be narrowed to
function Upgrades.Choices(slotId)
    local choices = {}
    for _, filter in ipairs(Upgrades.FILTERS) do
        choices[#choices + 1] = filter
    end
    if slotId == OFF_HAND and ARMOR[6][ns.class or ""] then
        choices[#choices + 1] = SHIELDS
    end
    return choices
end

function Upgrades.Filter(key, slotId)
    for _, filter in ipairs(Upgrades.Choices(slotId)) do
        if filter.key == key then
            return filter
        end
    end
    return Upgrades.FILTERS[1]
end

-- the best shield you have and can wear, and its score in the off hand; nil, 0 without one
local function ownShield(view)
    local best, most = nil, 0
    for _, candidate in ipairs(view.usable or {}) do
        if candidate.piece.equipLoc == "INVTYPE_SHIELD" then
            local score = view.worth(candidate, HAND[OFF_HAND]).score
            if not best or score > most then
                best, most = candidate, score
            end
        end
    end
    return best, most
end

-- Sorted rows of the off hand -> the same with the best shields within sight of the top, and without the
-- other shields that do not beat the pick; how many of the rows do not beat it; and those other shields.
local function withShields(rows)
    local best, rest, others = {}, {}, {}
    for _, row in ipairs(rows) do
        if row.entry.invType == SHIELD and #best < BEST_SHIELDS then
            best[#best + 1] = row
        elseif not row.loses then
            rest[#rest + 1] = row
        else
            others[#others + 1] = row
        end
    end
    local out, losing, nextShield = {}, 0, 1
    local function shieldsWhile(test)
        while best[nextShield] and test(best[nextShield]) do
            out[#out + 1] = best[nextShield]
            losing = losing + (best[nextShield].loses and 1 or 0)
            nextShield = nextShield + 1
        end
    end
    for index, row in ipairs(rest) do
        shieldsWhile(function(shield)
            return index > AHEAD or shield.gain > row.gain
        end)
        out[#out + 1] = row
    end
    shieldsWhile(function()
        return true
    end)
    return out, losing, others
end

local function byLevel(a, b)
    if (a.entry.level or 0) ~= (b.entry.level or 0) then
        return (a.entry.level or 0) > (b.entry.level or 0)
    end
    return a.entry.id < b.entry.id
end

local function byGain(a, b)
    if a.gain ~= b.gain then
        return a.gain > b.gain
    end
    return a.entry.id < b.entry.id
end

-- does a piece go in this slot of the set (by its inventory type)?
local function goesIn(piece, slotId, dualWield)
    local loc = piece.equipLoc or ""
    local hand, two = ns.Search.HANDS[loc], ns.Search.PAIRS[loc]
    if slotId == 16 then
        return hand == "two" or hand == "main" or hand == "either"
    elseif slotId == OFF_HAND then
        return hand == "off" or (hand == "either" and dualWield == true)
    elseif two then
        return two[1] == slotId or two[2] == slotId
    end
    return ns.Search.SINGLE[loc] == slotId
end

-- The hands are weighed together (the user, 2026-12-19: "a 1h gets an offhand or shield with it and should
-- be weighing those weapon slots together just like in loadout lab osrs"). With a two-hander picked, a
-- one-hander is counted with the best off hand beside it, and an off hand with the best one-hander: the
-- best of yours, or - when it is worth more - the best you could go and get now.

-- your best piece for a hand - never a two-hander - `except` a candidate, and its score; nil, 0 when none
-- is worth anything
local function bestOwn(view, slotId, except)
    local best, most = nil, 0
    for _, candidate in ipairs(view.usable or {}) do
        if candidate ~= except and candidate.piece.equipLoc ~= "INVTYPE_2HWEAPON" and goesIn(candidate.piece, slotId, view.dualWield) then
            local score = view.worth(candidate, HAND[slotId]).score
            if score > most then
                best, most = candidate, score
            end
        end
    end
    return best, most
end

-- The two best pieces for a hand out of what you do not have and could get NOW - no level, standing or
-- rank still to earn, no raid that is not open - as { entry, piece, score } (the second is for a row that
-- is the first itself), and how many pieces the game has not answered about. `floor`: the lowest item
-- level looked at. Kept on the view once the game has answered about all of them.
local function bestToGet(view, slotId, me, floor)
    local kept = type(view.beside) == "table" and view.beside[slotId] or nil
    if kept then
        return kept[1], kept[2], 0
    end
    local owned = type(view.owned) == "table" and view.owned or {}
    local found = {}
    for _, invType in ipairs(FITS[slotId]) do
        if invType ~= TWO_HAND and not (slotId == OFF_HAND and invType == ONE_HAND and not view.dualWield) then
            for _, entry in ipairs(Upgrades.Entries(invType)) do
                if (not owned[entry.id] or entry.tree > 0) and entry.need <= me.level and entry.level >= floor and fits(entry, me) and not Upgrades.Closed(entry) then
                    found[#found + 1] = entry
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.level ~= b.level then
            return a.level > b.level
        end
        return a.id < b.id
    end)
    local cap = Upgrades.RankCap()
    local first, second, unknown = nil, nil, 0
    for index, entry in ipairs(found) do
        if index > MOST then
            break
        end
        local piece
        if unknown < PER_PASS or missing[entry.id] or cached(entry.id) then
            piece = pieceOf(entry.id)
        end
        local open = piece and needsOf(piece, entry, me) == "" and not (cap and Upgrades.RankLocked(entry, cap))
        local options
        if open then
            options = suffixesOf(view, entry, piece, HAND[slotId], me.level) -- (false: a share of them unread)
        end
        if piece == nil or (open and options == false) then
            unknown = unknown + 1
        elseif open then
            local got = options and { entry = entry, piece = options[1].piece, score = options[1].worth.score }
                or { entry = entry, piece = piece,
                    score = view.worth({ piece = piece, source = "upgrade", key = "upgrade:" .. entry.id }, HAND[slotId]).score }
            if not first or got.score > first.score then
                first, second = got, first
            elseif not second or got.score > second.score then
                second = got
            end
        end
    end
    if unknown == 0 then
        view.beside = type(view.beside) == "table" and view.beside or {}
        view.beside[slotId] = { first or false, second or false }
    end
    return first, second, unknown
end

local function whereIs(candidate)
    if candidate.source == "worn" then
        return "on you"
    end
    return (candidate.source == "bank" and "in the bank" or "in your bags") .. (candidate.wouldBind and ", would bind to you" or "")
end

-- one of your own pieces as a row of the ladder
local function ownRow(view, slotId, candidate, gain, tag)
    local worth = view.worth(candidate, HAND[slotId])
    return {
        entry = { id = candidate.piece.id or 0, level = candidate.piece.level, kind = "own" }, piece = candidate.piece,
        own = true, source = candidate.source, gain = gain or 0, score = worth.score, note = worth.note, parts = worth.parts,
        tag = tag or "Yours", words = whereIs(candidate),
    }
end

-- BIS (Loadout.Mode): the pieces of the game's list you do not have and could go and get NOW, as candidates
-- for the set's search - { piece, source = "bis", key, bis = { entry, tag, words } } - and how many the game
-- has not answered about yet (asking is what makes it answer: "UPGRADES_CHANGED" when it has), and how many
-- were looked at. Left out: what a level, a standing, a PvP rank or a profession still stands before; what
-- another class or side wears; a raid that is not open. Of each kind of piece only the BIS_MOST of the
-- highest item level are looked at - the list has thousands, and the best set is not made of the low ones.
-- A piece of random enchantments comes in its suffixes, each a candidate of its own (key "all:<id>:<bonus>")
-- - but a green rolls two dozen of them, so only the BIS_SUFFIXES are read that `rank` says do the most:
-- rank(shape) = what a suffix's stats (Upgrades.SuffixShape) are worth to the role. The suffix you hold is
-- not among them. With no `rank`, or a list that does not tell the suffixes' stats, such pieces are left out.
--
-- Reading a piece (its tooltip) is the work, and there are over a thousand: a pass reads BIS_PER_PASS of
-- them at most and stops when BIS_MILLIS of its frame are spent (the user, 2026-12-23: "the bis calculation
-- took a long time and locked my screen"); what it leaves is counted as not known yet, and a timer brings
-- the next pass. Upgrades.BisSettled says when the list is whole - the search waits for that.
local BIS_MOST, BIS_PER_PASS, BIS_SUFFIXES, BIS_MILLIS, BIS_GIVE_UP = 120, 150, 3, 10, 4
local BIS_AT_LEAST = 10 -- readings a pass makes whatever the clock says: every pass gets somewhere
Upgrades.BIS_MOST, Upgrades.BIS_SUFFIXES, Upgrades.BIS_PER_PASS = BIS_MOST, BIS_SUFFIXES, BIS_PER_PASS
Upgrades.BIS_MILLIS, Upgrades.BIS_GIVE_UP = BIS_MILLIS, BIS_GIVE_UP
local bisSeen       -- { unknown, at }: when the count of pieces not known yet last fell
local settledOnce = false -- the list was whole once, or given up waiting for: the set stays up from then on

-- Is BiS's list whole: every piece known - or none has come for BIS_GIVE_UP seconds (a piece the game never
-- tells must not hold the set back for ever; it comes in when it is told after all).
function Upgrades.BisSettled(unknown)
    if unknown == 0 then
        bisSeen, settledOnce = nil, true
        return true
    end
    if settledOnce then
        return true -- (a straggler comes in: the set is not taken down for it)
    end
    local now = ns.Number(_G.GetTime) or 0
    if not bisSeen or unknown < bisSeen.unknown or now < bisSeen.at then
        bisSeen = { unknown = unknown, at = now }
    end
    settledOnce = now - bisSeen.at >= BIS_GIVE_UP
    return settledOnce
end

function Upgrades.ForgetBis()
    bisSeen, settledOnce = nil, false
end
-- (a fight is no part of the wait: the clock of "none has come" starts again when it is over)
ns:Listen("COMBAT_END", function()
    bisSeen = nil
end)

function Upgrades.ForgetJob()
end -- (set below, where the job is)

-- THE JOB. Which pieces of the list fit you is sorted out once (the long part: the whole list is gone over),
-- and every piece is read once; a pass goes on where the last one stopped, and costs little more than the
-- readings it makes. (2026-12-23: a pass used to go over the whole list again and came with a whole
-- working-out of the set - "expected to take 30-60 seconds, most of the computing power".)
--   job = { key, order = { entry, ... }, todo = { index of an entry not done, ... }, made = { [index] = candidates } }
local job
local answered = {} -- [item id] = true: the game told about it since it was asked (GET_ITEM_INFO_RECEIVED)

local function jobKey(view, me, cap, ranked)
    local count, sum = 0, 0
    for id in pairs(type(view.owned) == "table" and view.owned or {}) do
        count, sum = count + 1, sum + (type(id) == "number" and id or 0)
    end
    return table.concat({ tostring(ns.GearData), tostring(me.level), tostring(me.reach), tostring(me.class), tostring(me.side),
        tostring(cap), tostring(ranked), count, sum }, "|")
end

local function startJob(view, me, cap, ranked, key)
    local owned = type(view.owned) == "table" and view.owned or {}
    local types, seen = {}, {}
    for _, fitting in pairs(FITS) do
        for _, invType in ipairs(fitting) do
            if not seen[invType] then
                seen[invType] = true
                types[#types + 1] = invType
            end
        end
    end
    table.sort(types)
    local order, todo = {}, {}
    for _, invType in ipairs(types) do
        local fitting = {}
        for _, entry in ipairs(Upgrades.Entries(invType)) do
            local wanted
            if entry.tree == 0 then
                wanted = not owned[entry.id]
            else
                wanted = ranked and Upgrades.Suffixes(entry) and true or false
            end
            if wanted and entry.need <= me.level and Upgrades.GetLevel(entry) <= me.level
                and fits(entry, me) and not Upgrades.Closed(entry) and not (cap and Upgrades.RankLocked(entry, cap)) then
                fitting[#fitting + 1] = entry
            end
        end
        table.sort(fitting, function(a, b)
            if a.level ~= b.level then
                return a.level > b.level
            end
            return a.id < b.id
        end)
        for index = 1, math.min(BIS_MOST, #fitting) do
            order[#order + 1] = fitting[index]
            todo[#todo + 1] = #order
        end
    end
    job = { key = key, order = order, todo = todo, made = {}, at = {} }
    bisSeen, settledOnce = nil, false
    Upgrades.stats.bisJobs = (Upgrades.stats.bisJobs or 0) + 1
end

function Upgrades.ForgetJob()
    job, answered = nil, {}
end
function Upgrades.Answered(id)
    answered[id] = true
end

-- A piece whose tooltip has grown since it was read (the client had not loaded its words: Pool.lua) is read
-- anew: its entry is to do again.
local function regrow()
    for link in pairs(ns.Pool.TakeGrown()) do
        local index = job.at[link]
        if index and job.made[index] then
            job.made[index], job.at[link] = nil, nil
            job.todo[#job.todo + 1] = index
        end
    end
end

-- One pass of the job: the entries not done yet, in their order, as far as the pass's share of readings
-- and of the clock goes (the clock runs from the pass's first reading).
local function pass()
    local me, view, rank = job.me, job.view, job.rank
    local reads, began, unknown = 0, nil, 0
    local function room()
        if reads < BIS_AT_LEAST then
            return true
        end
        return reads < BIS_PER_PASS and (not began or (ns.Number(_G.debugprofilestop) or began) - began < BIS_MILLIS)
    end
    local function readOne()
        reads = reads + 1
        if reads == 1 then
            began = ns.Number(_G.debugprofilestop)
        end
    end
    local left = {}
    for _, index in ipairs(job.todo) do
        local entry = job.order[index]
        local id = entry.id
        local done
        if waiting[id] and not answered[id] then
            unknown = unknown + 1 -- asked, and the game has not told yet: nothing to do
        elseif unknown < BIS_PER_PASS or missing[id] or cached(id) then
            answered[id] = nil
            local piece, _, read = pieceOf(id, room)
            if read then
                readOne()
            end
            if piece == nil then
                unknown = unknown + 1
            elseif not piece or needsOf(piece, entry, me) ~= "" then
                done = {}
            else
                local tag, words = Upgrades.Source(entry)
                if entry.tree == 0 then
                    -- (its key sorts before what is yours: that yours wins a tie is Search's own rule, not the keys' luck)
                    done = { { piece = piece, source = "bis", key = "all:" .. entry.id, bis = { entry = entry, tag = tag, words = words } } }
                else
                    local held = type(view.ownedSuffix) == "table" and view.ownedSuffix[entry.id] or nil
                    local ranks = {}
                    for _, bonus in ipairs(Upgrades.Suffixes(entry) or {}) do
                        local shape = not (held and held[bonus]) and Upgrades.SuffixShape(bonus) or nil
                        local worth = shape and type(rank) == "function" and rank(shape) or 0
                        if type(worth) == "number" and worth > 0 then
                            ranks[#ranks + 1] = { bonus = bonus, worth = worth }
                        end
                    end
                    table.sort(ranks, function(a, b)
                        if a.worth ~= b.worth then
                            return a.worth > b.worth
                        end
                        return a.bonus < b.bonus
                    end)
                    local made, whole = {}, true
                    for at = 1, math.min(BIS_SUFFIXES, #ranks) do
                        local bonus = ranks[at].bonus
                        if not room() then
                            whole = false -- the pass's share is spent: the rest of them on the next
                            break
                        end
                        local before = Upgrades.stats.suffixes
                        local variant = variantOf(entry, piece, bonus, me.level, true)
                        if Upgrades.stats.suffixes > before then
                            readOne()
                        end
                        if variant then
                            made[#made + 1] = { piece = variant, source = "bis", key = "all:" .. entry.id .. ":" .. bonus,
                                bis = { entry = entry, tag = tag, words = words, bonus = bonus } }
                        end
                    end
                    if whole then
                        done = made
                    else
                        unknown = unknown + 1
                    end
                end
            end
        else
            unknown = unknown + 1
        end
        if done then
            job.made[index] = done
            -- (should its tooltip grow later - Pool looks again - the piece is made anew: regrow)
            local link = done[1] and done[1].bis.entry.tree == 0 and done[1].piece.link or nil
            if link then
                job.at[link] = index
            end
        else
            left[#left + 1] = index
        end
    end
    job.todo = left
end

-- the job's candidates (fresh tables: the set's search lends a candidate an enchant), how many pieces are
-- not known yet, how many are looked at
local function outcome()
    local found = {}
    for index = 1, #job.order do
        for _, candidate in ipairs(job.made[index] or {}) do
            -- (the sources you ticked are applied here, not to the job: a tick is no reason to read anything anew)
            if Upgrades.SourceAllowed(candidate.bis.entry, candidate.piece) then
                found[#found + 1] = { piece = candidate.piece, source = candidate.source, key = candidate.key, bis = candidate.bis }
            end
        end
    end
    return found, #job.todo, #job.order
end

function Upgrades.Bis(view, rank)
    if type(view) ~= "table" or Upgrades.Pieces() == 0 then
        return {}, 0, 0
    end
    local me, cap = who(view), Upgrades.RankCap()
    local ranked = type(rank) == "function" and type(ns.GearData) == "table" and type(ns.GearData.shapes) == "table"
    local key = jobKey(view, me, cap, ranked)
    if not job or job.key ~= key then
        startJob(view, me, cap, ranked, key)
    end
    job.me, job.view, job.rank = me, view, rank
    regrow()
    pass()
    return outcome()
end

-- One more pass of the job in hand, without the set being worked out (the window's loader, a frame at a
-- time): how many pieces are not known yet, how many are looked at. 0, 0 with no job.
function Upgrades.BisStep()
    if not job then
        return 0, 0
    end
    regrow()
    if #job.todo > 0 then
        pass()
    end
    return #job.todo, #job.order
end

-- where the job stands, with nothing done: not known yet, looked at
function Upgrades.BisProgress()
    if not job then
        return 0, 0
    end
    return #job.todo, #job.order
end

-- has the game's list been read whole for the job in hand (asking for BiS again then costs a moment)?
function Upgrades.BisWhole()
    return job ~= nil and #job.todo == 0
end

-- is a piece one of a place's: listed under one of its areas, and not dropped by a boss of another place
-- in the same area (the other wings of the dungeon)
local function isHere(entry, only)
    if not only.zones[entry.zone] then
        return false
    end
    local data = type(ns.GearData) == "table" and ns.GearData or {}
    local name = type(data.names) == "table" and data.names[entry.name] or nil
    return not (type(name) == "string" and only.others[string.lower(name)])
end

-- The pieces you do not have that beat the set's pick in a slot, the best first:
--   rows     { { entry, piece, gain, score, note, tag, words, boe, loses, side, own, pick }, ... }
--            loses: worth no more than the pick; side: and not much less - a sidegrade
--            own: a piece you have; pick: the one the others are measured against (its gain is 0)
--   losing   how many of the rows are shields shown near the top though they lose
--   lower    how many rows of what you do not have are below the pick; `lowerCut`: how many more there are
--   sides, downs   of the rows below the pick: sidegrades, downgrades (your own pieces among them)
--   unweighed      rows the number cannot weigh (row.unweighed), last; `looseCut`: how many more there are
--   bare     true: the pick is worth nothing by the number, so every option of the slot is listed
--   locked   rows you cannot get yet (row.locked, drawn grey): a standing, a PvP rank - yours, or one the
--            week's limit (`rankCap`) keeps from everybody; row.needs says which
--   closed   pieces left out unlooked-at: they come from a raid that is not open yet
--   waiting  pieces the game has not answered about yet (the list is not final)
--   looked   pieces asked about            below   pieces left unasked: too far under the pick's item level
--   floor    the lowest item level looked at
--   hidden   better pieces the filter leaves out
--   shields  true: the rows are shields, against `shield` (your best one's name; nil: you have none)
--   noShield true: you could hold one, and none beats the pick
--   why      words when there is nothing to list at all
-- withLower: the ladder goes on below the pick - the pick itself, sidegrades, downgrades, your own pieces.
-- `only` (Loadout.Here): nothing but what a place has - see Upgrades.Here.
function Upgrades.List(view, slotId, filterKey, withLower, only)
    Upgrades.stats.lists = Upgrades.stats.lists + 1
    local list = { slot = slotId, rows = {}, waiting = 0, looked = 0, below = 0, floor = 0, hidden = 0, closed = 0, losing = 0, locked = 0,
        better = 0, lower = 0, lowerCut = 0, sides = 0, downs = 0, unweighed = 0, looseCut = 0 }
    Upgrades.last = list
    local filter = Upgrades.Filter(filterKey, slotId)
    list.filter = filter.key
    -- a ring or a trinket that cannot be worn beside the pick of the pair's other slot (Search.Clash: one
    -- Unique-Equipped family, one name) is no upgrade for this one
    local function clashes(piece)
        local other = TWIN[slotId] and type(view) == "table" and type(view.result) == "table" and view.result.slots[TWIN[slotId]] or nil
        return other ~= nil and ns.Search.Clash(piece, other.candidate.piece)
    end
    if not view or not view.ready or type(view.worth) ~= "function" then
        list.why = "The set has not been worked out yet."
        return list
    end
    if Upgrades.Pieces() == 0 or not FITS[slotId] then
        list.why = "This build has no list of gear."
        return list
    end
    local row = rowOf(view, slotId)
    if not row then
        list.why = "No such slot."
        return list
    end
    local twoHanded = type(view.result) == "table" and view.result.twoHanded == true
    -- a two-hander picked: a piece for one hand is counted with the best piece for the other beside it
    local paired = twoHanded and not filter.shield and (slotId == 16 or slotId == OFF_HAND)
    local other = slotId == 16 and OFF_HAND or 16

    -- what a new piece has to beat: the slot's pick - and the set bonus that goes when the pick leaves its
    -- set (Loadout: row.setLoss); of two rings or trinkets, the lesser one
    local base = (row.pickScore or 0) + (row.setLoss or 0)
    list.setLoss = row.setLoss
    local mark, markTag, markSlot = row.pick, "The set's pick", slotId -- the piece to beat
    local pickLevel = row.pick and row.pick.piece.level or 0
    if paired and slotId == OFF_HAND then
        local main = rowOf(view, 16) -- nothing is in the off hand: the two-hander is what a pair has to beat
        base, pickLevel = main and main.pickScore or 0, main and main.pick and main.pick.piece.level or 0
        mark, markTag, markSlot = main and main.pick or nil, "The set's two-hander", 16
        list.paired = "one-hander"
    elseif paired then
        list.paired = "off hand"
    end
    local twin = TWIN[slotId] and rowOf(view, TWIN[slotId]) or nil
    if twin then
        if (twin.pickScore or 0) < base then
            base, pickLevel, mark = twin.pickScore or 0, twin.pick and twin.pick.piece.level or 0, twin.pick
        end
    end
    local mixed, shieldBase = false, 0 -- mixed: the best shields are listed whatever the pick is worth
    if slotId == OFF_HAND and Upgrades.Filter(SHIELDS.key, slotId) == SHIELDS then
        local mine, score = ownShield(view)
        if filter.shield then
            -- shields among themselves: the one to beat is the best you have, whatever the set holds there
            base, pickLevel, list.shields = score, mine and mine.piece.level or 0, true
            list.shield = mine and mine.piece.name or nil
            mark, markTag = mine, "Your best shield"
        else
            mixed, shieldBase = true, score
        end
    end
    -- a piece with no enchant of its own is weighed as if it carried the one on the piece to beat
    -- (Enchants.Carry: the user, 2026-12-19, "Both")
    local function lent(piece)
        return ns.Enchants and mark and ns.Enchants.Carry(piece, mark.piece) or nil
    end
    local function noted(note, with)
        if not with then
            return note
        end
        list.carried = list.carried or with.carried
        return (note and (note .. " ") or "") .. "Counted with your enchant on it: " .. with.carried .. "."
    end
    -- a two-hander takes both hands: it has to beat both picks together
    local offRow = slotId == 16 and rowOf(view, 17) or nil
    local bothHands = base + ((offRow and not offRow.comesOff and offRow.pickScore) or 0)
    list.base, list.pickLevel = base, pickLevel
    -- and with a two-hander picked, a piece for one hand comes with the best piece for the other beside it:
    -- yours, or one you could get now when that is worth more. Returns what the row has to beat, the words
    -- about what is beside it, and { name, own } of it.
    local me = who(view)
    local getFirst, getSecond
    if paired then
        local unknown
        getFirst, getSecond, unknown = bestToGet(view, other, me, math.max(0, pickLevel - WINDOW))
        list.waiting = list.waiting + unknown
    end
    local where = other == OFF_HAND and "off hand" or "main hand"
    local function toBeat(isTwo, except, exceptId)
        if isTwo then
            return bothHands
        elseif paired then
            local own, score = bestOwn(view, other, except)
            local get = getFirst
            if get and get.entry.id == exceptId then
                get = getSecond
            end
            if get and get.score > score + NOTHING then
                local tag = Upgrades.Source(get.entry)
                return base - get.score,
                    "With " .. tostring(get.piece.name) .. " in the " .. where .. ", which you do not have (" .. tostring(tag) .. ").",
                    { name = get.piece.name, own = false, id = get.entry.id }
            elseif own then
                return base - score, "With your " .. tostring(own.piece.name) .. " in the " .. where .. ".",
                    { name = own.piece.name, own = true, id = own.piece.id }
            end
        end
        return base
    end
    local function place(made, reference)
        made.loses = made.gain <= NOTHING or nil
        made.side = made.loses and made.gain >= -SIDE * reference or nil
        return made
    end
    local lower = {} -- what you do not have and is worth less than the pick
    local loose = {} -- what the number cannot weigh
    local pvp = ns.Loadout.Target().player == true -- (a piece's press-to-use effects are named against a player)
    local bare = base <= NOTHING
    list.bare = bare or nil
    local function finish()
        for _, made in ipairs(list.rows) do
            list.locked = list.locked + (made.locked and 1 or 0)
        end
        return list
    end

    local owned = type(view.owned) == "table" and view.owned or {}
    -- (BiS: a pick that is the game's is the pick already - it is not offered a second time)
    local inBis = type(view.bis) == "table" and type(view.bis.picked) == "table" and view.bis.picked or {}
    local found = {}
    list.rankCap = Upgrades.RankCap()
    for _, invType in ipairs(FITS[slotId]) do
        if not (slotId == 17 and invType == ONE_HAND and not view.dualWield) and (not filter.shield or invType == SHIELD) then
            for _, entry in ipairs(Upgrades.Entries(invType)) do
                if (not owned[entry.id] or entry.tree > 0) and fits(entry, me) and (not only or isHere(entry, only)) and not inBis[entry.id] then
                    if Upgrades.Closed(entry) then
                        list.closed = list.closed + 1 -- not in the game yet: not modeled
                    else
                        found[#found + 1] = entry
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.level ~= b.level then
            return a.level > b.level
        end
        return a.id < b.id
    end)
    list.floor = bare and 0 or math.max(0, pickLevel - WINDOW)

    local unknown = 0
    for index, entry in ipairs(found) do
        if entry.level < list.floor or index > MOST then
            list.below = #found - index + 1
            break
        end
        list.looked = list.looked + 1
        local piece
        if unknown < PER_PASS or missing[entry.id] or cached(entry.id) then
            piece = pieceOf(entry.id) -- past the forty: only what the game says it already holds
        end
        -- a green of random enchantments is its best suffix for you (his pick, 2026-12-20: "Best suffix per item")
        local with, worth
        local options
        if piece and needsOf(piece, entry, me) then
            options = suffixesOf(view, entry, piece, HAND[slotId], me.level, lent) -- (false: a share of them unread)
        end
        if options then
            piece, with, worth = options[1].piece, options[1].with, options[1].worth
        end
        if piece == nil then
            unknown = unknown + 1
            list.waiting = list.waiting + 1
        elseif options == false then
            list.waiting = list.waiting + 1 -- its suffixes are read on the next pass
        elseif piece and clashes(piece) then
            list.clash = (list.clash or 0) + 1 -- one of its family is in the other slot of the pair
        elseif piece and needsOf(piece, entry, me) then
            if not worth then
                with = lent(piece)
                worth = view.worth({ piece = with or piece, source = "upgrade",
                    key = "upgrade:" .. entry.id .. (with and (":" .. with.carried) or "") }, HAND[slotId])
            end
            local isTwo = entry.invType == TWO_HAND
            local beat, beside, pair = toBeat(isTwo, nil, entry.id)
            local gain = worth.score - beat
            local loses = gain <= NOTHING
            local shown = not loses or (mixed and entry.invType == SHIELD and worth.score - shieldBase > NOTHING)
            -- against a player: a piece worn for what it does when pressed is listed whatever it adds
            local utility = pvp and ns.Loadout.UtilityWords(piece) or nil
            local odd = not shown and ((unweighed(piece, worth.score) and (withLower or bare)) or (utility ~= nil and worth.score <= base + NOTHING))
            if shown or odd or (withLower and worth.score > NOTHING) then
                local boe = piece.bind == BIND_ON_EQUIP
                if Upgrades.SourceAllowed(entry, piece) then
                    local tag, words = Upgrades.Source(entry)
                    local needs = needsOf(piece, entry, me)
                    local rank = list.rankCap and Upgrades.RankLocked(entry, list.rankCap)
                    if rank then
                        needs = (needs ~= "" and needs or ("Rank " .. rank)) .. " (nobody can reach it yet: this week's limit is rank "
                            .. list.rankCap .. ")"
                    end
                    local into = shown and list.rows or (odd and loose or lower)
                    local made = place({
                        entry = entry, piece = piece, gain = gain, score = worth.score, note = noted(worth.note or beside, with),
                        parts = worth.parts, tag = tag, words = words, boe = boe, needs = needs, locked = needs ~= "" or nil,
                        carried = with and with.carried or nil, beside = pair,
                    }, isTwo and bothHands or base)
                    made.utility = utility
                    if odd then
                        made.unweighed, made.side = true, nil
                    end
                    if options then
                        made.bonus, made.suffixes = piece.suffix, {}
                        for _, option in ipairs(options) do
                            if option.piece ~= piece and #made.suffixes < OTHER_SUFFIXES and option.worth.score > NOTHING then
                                made.suffixes[#made.suffixes + 1] = {
                                    name = option.piece.suffixName or option.piece.name, gain = option.worth.score - beat,
                                }
                            end
                        end
                    end
                    into[#into + 1] = made
                elseif not loses then
                    list.hidden = list.hidden + 1
                end
            end
        end
    end
    table.sort(list.rows, byGain)
    if mixed then
        local others
        list.rows, list.losing, others = withShields(list.rows)
        for _, other in ipairs(others) do
            lower[#lower + 1] = other
        end
        list.noShield = true
        for _, found in ipairs(list.rows) do
            if found.entry.invType == SHIELD and not found.loses then
                list.noShield = nil
            end
        end
    end
    list.better = #list.rows - list.losing
    if not withLower then
        if not bare then
            -- (what is below the pick is hidden - but not what is worn against a player for what it does)
            table.sort(loose, byLevel)
            for _, made in ipairs(loose) do
                if made.utility and list.unweighed < LOWER_MOST then
                    list.rows[#list.rows + 1] = made
                    list.unweighed = list.unweighed + 1
                end
            end
            return finish()
        end
        lower = {}
    end

    -- the ladder below: the best of what you do not have, then your own pieces between them
    table.sort(lower, byGain)
    list.lowerCut = math.max(0, #lower - LOWER_MOST)
    for index = #lower, LOWER_MOST + 1, -1 do
        lower[index] = nil
    end
    list.lower = #lower
    local above = {}
    if (filter.key == "all" and Upgrades.SourcesAll()) or filter.shield then
        local seen, worn = {}, {} -- [link], [id]: in the set already, or listed
        for _, pick in pairs(type(view.result) == "table" and view.result.slots or {}) do
            seen[pick.candidate.piece.link or ""] = true
            worn[pick.candidate.piece.id or 0] = true
        end
        if mark then
            seen[mark.piece.link or ""] = true
        end
        for _, from in ipairs({ view.usable or {}, view.aside or {}, view.ahead or {} }) do
            for _, candidate in ipairs(from) do
                local piece = candidate.piece
                -- of what you cannot wear: only what a few levels more will let you
                local needs
                if from == view.ahead then
                    needs = needsOf(piece, { kind = "own" }, me) or false
                end
                if needs ~= false and goesIn(piece, slotId, view.dualWield) and not seen[piece.link or ""] and not (piece.unique and worn[piece.id or 0])
                    and not clashes(piece)
                    and (not filter.shield or piece.equipLoc == "INVTYPE_SHIELD") then
                    local isTwo = piece.equipLoc == "INVTYPE_2HWEAPON"
                    local plain = view.worth(candidate, HAND[slotId]).score
                    -- one of yours with no enchant: with the pick's on, like the pieces you do not have
                    local with, shown = lent(piece), candidate
                    if with then
                        shown = {}
                        for key, value in pairs(candidate) do
                            shown[key] = value
                        end
                        shown.piece, shown.key = with, tostring(candidate.key) .. ":" .. with.carried
                    end
                    local score = with and view.worth(shown, HAND[slotId]).score or plain
                    if unweighed(piece, plain) then
                        seen[piece.link or ""] = true
                        local made = ownRow(view, slotId, candidate, score - base)
                        made.loses, made.unweighed = true, true
                        made.needs, made.locked = needs, needs and needs ~= "" or nil
                        loose[#loose + 1] = made
                    elseif score > NOTHING and withLower then
                        seen[piece.link or ""] = true
                        local beat, beside, pair = toBeat(isTwo, candidate, piece.id)
                        local made = place(ownRow(view, slotId, shown, score - beat), isTwo and bothHands or base)
                        made.beside = pair
                        -- (what you cannot wear yet says so itself; so does what needs a piece you do not have)
                        if not made.loses and from == view.usable and not (pair and not pair.own) then
                            beside = (with and plain - beat <= NOTHING) and "Worth more than the pick once it has the same enchant."
                                or "Worth more than the pick, but the set needs the pick's hit."
                        end
                        made.note = noted(made.note or beside, with)
                        made.carried = with and with.carried or nil
                        made.needs, made.locked = needs, needs and needs ~= "" or nil
                        local into = made.loses and lower or above
                        into[#into + 1] = made
                    end
                end
            end
        end
        table.sort(lower, byGain)
    end
    for _, made in ipairs(above) do -- worth more than the pick, yet not in the set: unbound, in the bank, or short of hit
        local at = 1
        while list.rows[at] and not list.rows[at].loses and list.rows[at].gain >= made.gain do
            at = at + 1
        end
        table.insert(list.rows, at, made)
    end
    -- what the number cannot weigh: all of it where the pick is such a piece too, else the highest in item level
    table.sort(loose, byLevel)
    if not bare then
        local kept, others = {}, 0
        for _, made in ipairs(loose) do
            if made.own or others < LOWER_MOST then
                kept[#kept + 1] = made
                others = others + (made.own and 0 or 1)
            else
                list.looseCut = list.looseCut + 1
            end
        end
        loose = kept
    end
    list.unweighed = #loose
    if mark and (withLower or #loose > 0) then
        local made = ownRow(view, markSlot, mark, 0, markTag)
        made.pick = true
        list.rows[#list.rows + 1] = made
    end
    for _, made in ipairs(lower) do
        list.rows[#list.rows + 1] = made
        list.sides = list.sides + (made.side and 1 or 0)
        list.downs = list.downs + (made.side and 0 or 1)
    end
    for _, made in ipairs(loose) do
        list.rows[#list.rows + 1] = made
    end
    return finish()
end

-- for '/ll diag': the data, the asking, and the last list
function Upgrades.Report()
    local have = {}
    for name in pairs(Upgrades.Professions() or {}) do
        have[#have + 1] = name
    end
    table.sort(have)
    local report = {
        pieces = Upgrades.Pieces(), waiting = Upgrades.Waiting(),
        asked = Upgrades.stats.asked, answers = Upgrades.stats.answers, missing = Upgrades.stats.missing,
        rankCap = Upgrades.RankCap(), lists = Upgrades.stats.lists, parsed = Upgrades.stats.parsed, unread = Upgrades.stats.unread,
        places = Upgrades.PlaceLevels(), -- the level each instance asks at its door, as the group finder tells it
        professions = #have > 0 and table.concat(have, ", ") or false, -- the professions the client said you have (false: it did not say)
        -- random enchantments: how many suffixes were read, how many the game made nothing of, and the first one
        suffixes = Upgrades.stats.suffixes, suffixNone = Upgrades.stats.suffixNone, suffixSample = Upgrades.stats.suffixSample,
    }
    local last = Upgrades.last
    if last then
        report.last = {
            slot = last.slot, filter = last.filter, why = last.why, waiting = last.waiting, looked = last.looked,
            below = last.below, floor = last.floor, hidden = last.hidden, base = last.base, pickLevel = last.pickLevel,
            closed = last.closed, locked = last.locked, rankCap = last.rankCap, shield = last.shield, shields = last.shields, noShield = last.noShield, losing = last.losing,
            bare = last.bare, unweighed = last.unweighed, looseCut = last.looseCut, better = last.better, lower = last.lower, lowerCut = last.lowerCut, sides = last.sides, downs = last.downs,
            rows = {},
        }
        for index, row in ipairs(last.rows) do
            if index > 10 then
                break
            end
            report.last.rows[index] = {
                id = row.entry.id, name = row.piece.name, gain = row.gain, kind = row.entry.kind, tag = row.tag,
                words = row.words, needs = row.needs, bind = row.piece.bind, level = row.entry.level, bonus = row.bonus,
            }
        end
    end
    return report
end

-- the words under a list
-- WHAT A PLACE HAS THAT BEATS YOUR SET, every slot together (the user, 2026-12-22 - his pick: one list, the
-- biggest gain first). `here`: Loadout.Here(). Made of the slots' own lists, narrowed to the place - so a
-- piece is measured as it is there (beside your enchant, against the lesser of two rings, with the set bonus
-- its slot would lose). { rows = { a slot's row + slot, slotName }, better (yours to get now), locked (grey:
-- a level, a standing, a rank first), waiting, here, why }. A piece that fits two slots is listed once.
function Upgrades.Here(view, here)
    local out = { rows = {}, better = 0, locked = 0, waiting = 0, here = here }
    if not view or not view.ready or type(view.worth) ~= "function" then
        out.why = "The set has not been worked out yet."
        return out
    end
    if Upgrades.Pieces() == 0 then
        out.why = "This build has no list of gear."
        return out
    end
    if type(here) ~= "table" then
        out.why = "No raid or dungeon is the target."
        return out
    end
    local last, seen = Upgrades.last, {}
    for _, slot in ipairs(ns.Pool.Slots()) do
        if FITS[slot.id] then
            ns.Job.Breathe() -- (a job: a slot's list is a piece of the sum)
            local list = Upgrades.List(view, slot.id, nil, false, here)
            out.waiting = out.waiting + list.waiting
            for _, row in ipairs(list.rows) do
                if row.piece and not row.own and not row.pick and not row.loses and not row.unweighed then
                    local key = tostring(row.entry.id) .. ":" .. tostring(row.bonus or "")
                    local had = seen[key]
                    if not had then
                        row.slot, row.slotName = slot.id, slot.name
                        seen[key] = row
                        out.rows[#out.rows + 1] = row
                    elseif row.gain > had.gain + NOTHING then -- (the other hand, where it is worth more)
                        had.gain, had.score, had.note, had.parts, had.beside = row.gain, row.score, row.note, row.parts, row.beside
                        had.slot, had.slotName = slot.id, slot.name
                    end
                end
            end
        end
    end
    Upgrades.last = last -- (the slots' own record is the last list a slot asked for, not these)
    for index, row in ipairs(out.rows) do
        row.order = index
        out.locked = out.locked + (row.locked and 1 or 0)
        out.better = out.better + (row.locked and 0 or 1)
    end
    table.sort(out.rows, function(a, b)
        if a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return a.order < b.order
    end)
    return out
end

function Upgrades.HereStatus(list, unit)
    if list.why then
        return list.why
    end
    local name = tostring(list.here and list.here.name or "this place")
    local parts = {}
    if list.waiting > 0 then
        parts[#parts + 1] = "Asking the game about " .. list.waiting .. " more " .. (list.waiting == 1 and "piece" or "pieces") .. "..."
    end
    if list.better == 0 and list.waiting == 0 then
        parts[#parts + 1] = "Nothing that drops in " .. name .. " beats your set."
    elseif list.better > 0 then
        parts[#parts + 1] = list.better .. (list.better == 1 and " upgrade drops in " or " upgrades drop in ") .. name
            .. (unit and (", in " .. unit) or "") .. "."
    end
    if list.locked > 0 then
        parts[#parts + 1] = list.locked .. " more in grey: not yours to get yet."
    end
    return table.concat(parts, " ")
end

function Upgrades.Status(list, unit)
    if list.why then
        return list.why
    end
    local parts = {}
    if list.waiting > 0 then
        parts[#parts + 1] = "Asking the game about " .. list.waiting .. " more " .. (list.waiting == 1 and "piece" or "pieces") .. "..."
    end
    local better = list.better
    local every = list.bare and better == 0 and list.unweighed > 0
    if every and list.waiting == 0 then
        parts[#parts + 1] = "The number cannot weigh this slot: every option is listed (" .. list.unweighed .. "), the highest item level first."
    elseif better == 0 and list.waiting == 0 then
        parts[#parts + 1] = list.hidden > 0 and ("Nothing of this kind beats the pick (" .. list.hidden .. " of other kinds do).")
            or ("Nothing listed beats " .. (list.shield and ("your " .. list.shield) or "what the set picks here") .. ".")
    elseif list.shields and better > 0 then
        parts[#parts + 1] = better .. (better == 1 and " shield" or " shields") .. (list.shield and (" better than your " .. list.shield) or "")
            .. (unit and (", in " .. unit) or "") .. (list.shield and "." or " (you have none).")
    elseif better > 0 then
        parts[#parts + 1] = better .. (better == 1 and " better piece" or " better pieces") .. (unit and (", in " .. unit) or "") .. "."
    end
    if list.noShield and list.waiting == 0 then
        parts[#parts + 1] = list.losing == 0 and "No shield beats the pick: \"Shields\" compares them with your best shield."
            or ("No shield beats the pick; the best " .. (list.losing == 1 and "one is" or (list.losing .. " are")) .. " listed too.")
    end
    if list.sides + list.downs > 0 then
        local below = {}
        if list.sides > 0 then
            below[#below + 1] = list.sides .. (list.sides == 1 and " sidegrade" or " sidegrades")
        end
        if list.downs > 0 then
            below[#below + 1] = list.downs .. (list.downs == 1 and " downgrade" or " downgrades")
        end
        parts[#parts + 1] = "Below the pick: " .. table.concat(below, ", ")
            .. (list.lowerCut > 0 and (" (" .. list.lowerCut .. " more " .. (list.lowerCut == 1 and "is" or "are") .. " worse still)") or "") .. "."
    end
    if list.unweighed > 0 and not every then
        parts[#parts + 1] = "Not weighed: " .. list.unweighed .. " with an effect the number leaves out"
            .. (list.looseCut > 0 and (" (" .. list.looseCut .. " more of a lower item level)") or "") .. "."
    end
    if list.locked > 0 then
        parts[#parts + 1] = "In grey: " .. list.locked .. " you cannot get yet."
    end
    if list.carried then
        parts[#parts + 1] = "Pieces without an enchant are counted with yours (" .. list.carried .. ")."
    end
    if list.paired == "off hand" then
        parts[#parts + 1] = "One-handers are counted with the best off hand beside them."
    elseif list.paired then
        parts[#parts + 1] = "A two-hander is picked: each piece is counted with the best one-hander beside it."
    end
    if list.below > 0 then
        parts[#parts + 1] = "Looked at item level " .. list.floor .. " and up."
    end
    return table.concat(parts, " ")
end
