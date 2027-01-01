-- Pool: the gear this character has - what it wears, what is in its bags, and what was in its bank the
-- last time the bank was open (kept with the character: the bank cannot be read from afar).
--
-- A candidate = { piece (Items.lua), source = "worn" | "bags" | "bank", invSlot (worn), bag + slot (bags,
-- and the bank while it is open), key, wouldBind }.
--   wouldBind: a piece in the bags that is not bound to you yet and binds when equipped. It is left out
--   of the search - putting it on would bind it, and a piece like that is usually for sale.
local _, ns = ...

local Pool = {}
ns.Pool = Pool
Pool.stats = { gathers = 0, worn = 0, bags = 0, bank = 0, bankScans = 0, notGear = 0, looksAgain = 0, filledIn = 0 }
Pool.bankOpen = false

-- the slots a set is made of (the shirt and the tabard are not gear), each where the character sheet
-- has it: side = the column down the left, the column down the right, or the weapons at the bottom;
-- row = how far down that column (the left one skips 6 and 7: the shirt's and the tabard's places),
-- for the weapons the place from the left. token: the slot's name for GetInventorySlotInfo (its
-- empty-slot picture).
Pool.SLOTS = {
    { id = 1, name = "Head", token = "HEADSLOT", side = "left", row = 1 },
    { id = 2, name = "Neck", token = "NECKSLOT", side = "left", row = 2 },
    { id = 3, name = "Shoulder", token = "SHOULDERSLOT", side = "left", row = 3 },
    { id = 15, name = "Back", token = "BACKSLOT", side = "left", row = 4 },
    { id = 5, name = "Chest", token = "CHESTSLOT", side = "left", row = 5 },
    { id = 9, name = "Wrist", token = "WRISTSLOT", side = "left", row = 8 },
    { id = 10, name = "Hands", token = "HANDSSLOT", side = "right", row = 1 },
    { id = 6, name = "Waist", token = "WAISTSLOT", side = "right", row = 2 },
    { id = 7, name = "Legs", token = "LEGSSLOT", side = "right", row = 3 },
    { id = 8, name = "Feet", token = "FEETSLOT", side = "right", row = 4 },
    { id = 11, name = "Ring 1", token = "FINGER0SLOT", side = "right", row = 5 },
    { id = 12, name = "Ring 2", token = "FINGER1SLOT", side = "right", row = 6 },
    { id = 13, name = "Trinket 1", token = "TRINKET0SLOT", side = "right", row = 7 },
    { id = 14, name = "Trinket 2", token = "TRINKET1SLOT", side = "right", row = 8 },
    { id = 16, name = "Main hand", token = "MAINHANDSLOT", side = "bottom", row = 1 },
    { id = 17, name = "Off hand", token = "SECONDARYHANDSLOT", side = "bottom", row = 2 },
    { id = 18, name = "Ranged", token = "RANGEDSLOT", side = "bottom", row = 3 },
}
-- the two places of the left column that hold no gear: shown as on the character sheet, left alone
Pool.OTHER_SLOTS = {
    { id = 4, name = "Shirt", token = "SHIRTSLOT", side = "left", row = 6 },
    { id = 19, name = "Tabard", token = "TABARDSLOT", side = "left", row = 7 },
}
-- A HUNTER'S TWO MORE (the user, 2026-12-23: "is LL modeling the ammo slot for hunters?" - "Add both"): the
-- ammunition (the game's slot 0) and the quiver or ammo pouch - which is no slot of the character but a
-- bag's place, so its id here (20) is the set's own and never asked of the game. They stand on a line of
-- their own under the weapons.
Pool.AMMO, Pool.QUIVER = 0, 20
Pool.HUNTER_SLOTS = {
    { id = 0, name = "Ammo", token = "AMMOSLOT", side = "below", row = 1 },
    { id = 20, name = "Quiver", token = "BAG0SLOT", side = "below", row = 2, bag = true },
}
Pool.SLOT_NAMES = {}
for _, slot in ipairs(Pool.SLOTS) do
    Pool.SLOT_NAMES[slot.id] = slot.name
end
for _, slot in ipairs(Pool.HUNTER_SLOTS) do
    Pool.SLOT_NAMES[slot.id] = slot.name
end

-- the slots of this character's set: a hunter's with the two above
local slotsOf = {}
function Pool.Slots()
    local class = ns.class or ""
    if not slotsOf[class] then
        local list = {}
        for _, slot in ipairs(Pool.SLOTS) do
            list[#list + 1] = slot
        end
        if class == "HUNTER" then
            for _, slot in ipairs(Pool.HUNTER_SLOTS) do
                list[#list + 1] = slot
            end
        end
        slotsOf[class] = list
    end
    return slotsOf[class]
end

local BIND_ON_EQUIP = 2
local ammoOn -- (below)
local LEGACY_BANK_BAGS = 7

local function lastBag()
    if type(NUM_TOTAL_EQUIPPED_BAG_SLOTS) == "number" then
        return NUM_TOTAL_EQUIPPED_BAG_SLOTS -- the backpack's four bags + the reagent bag
    end
    return 4
end

local function linesOf(fn, ...)
    local shown = type(C_TooltipInfo) == "table" and ns.First(fn and C_TooltipInfo[fn], ...) or nil
    local lines = type(shown) == "table" and shown.lines or nil
    if ns.IsSecret(lines) or type(lines) ~= "table" then
        return nil
    end
    return lines
end

-- A piece is the same for as long as its link is: read once, kept until you gain a level (a "Requires
-- Level" line stops being red).
local pieces = {}

-- The client can know an item before it knows the words of its effects: a tooltip read at that moment
-- has no "Equip:" line at all, and the piece is set down as doing nothing (2026-12-15: 437 of 474
-- consumables read that way; 2026-12-19, the user: "it says there are only 3 totems in the game?" - a
-- totem is nothing but such a line). So a piece read from its link alone (the upgrade list's, the closed
-- bank's - not what is on you or in your bags, which the client has whole) is looked at again, LOOKS times
-- EVERY seconds apart: when its tooltip has grown, the piece is read anew and the set worked out again.
--
-- BiS reads over a thousand pieces at once: looked at again all in one frame, four times over, that was a
-- frozen screen every second and a half (the user, 2026-12-23). So a round of looks goes LOOK_SHARE pieces
-- a LOOK_TICK, tells of what grew once, at its end - and rests in a fight and while the window is closed.
local LOOKS, EVERY = 4, 1.5
local LOOK_SHARE, LOOK_TICK = 40, 0.1
Pool.LOOK_SHARE, Pool.LOOK_TICK = LOOK_SHARE, LOOK_TICK
local fresh, timing = {}, false -- [link] = { size, looks }
local round                     -- the round of looks under way: { links, at, grown }
local grown = {}                -- [link] = true: read anew since it was last taken (Pool.TakeGrown)

local function sizeOf(lines)
    local size = 0
    for _, line in ipairs(type(lines) == "table" and not ns.IsSecret(lines) and lines or {}) do
        local left = type(line) == "table" and not ns.IsSecret(line) and ns.ReadableString(line.leftText) or nil
        size = size + 1000 + (left and #left or 0)
    end
    return size
end

local lookAgain

local function later(delay)
    if timing or (next(fresh) == nil and not round) or type(C_Timer) ~= "table" or type(C_Timer.After) ~= "function" then
        return
    end
    timing = true
    C_Timer.After(delay or EVERY, function()
        timing = false
        ns.SafeCall(lookAgain)
    end)
end

-- nothing is looked at in a fight, nor while the window is closed
local function resting()
    if ns.inCombat == true then
        return true
    end
    return type(ns.Window) == "table" and type(ns.Window.IsShown) == "function" and not ns.Window.IsShown()
end

lookAgain = function()
    if resting() then
        later() -- (another look when it may be over)
        return
    end
    if not round then
        round = { links = {}, at = 1, grown = false }
        for link in pairs(fresh) do
            round.links[#round.links + 1] = link
        end
        table.sort(round.links)
    end
    local looked = 0
    while round.at <= #round.links and looked < LOOK_SHARE do
        local link = round.links[round.at]
        round.at = round.at + 1
        local seen = fresh[link]
        if seen then
            looked = looked + 1
            Pool.stats.looksAgain = Pool.stats.looksAgain + 1
            local shown = type(C_TooltipInfo) == "table" and ns.First(C_TooltipInfo.GetHyperlink, link) or nil
            seen.looks = seen.looks + 1
            if sizeOf(type(shown) == "table" and shown.lines or nil) > seen.size then
                pieces[link], fresh[link], round.grown = nil, nil, true -- read anew the next time it is asked for
                grown[link] = true
                Pool.stats.filledIn = Pool.stats.filledIn + 1
            elseif seen.looks >= LOOKS then
                fresh[link] = nil
            end
        end
    end
    if round.at <= #round.links then
        later(LOOK_TICK) -- the round goes on
        return
    end
    local any = round.grown
    round = nil
    later()
    if any then
        ns:Fire("GEAR_CHANGED")
    end
end

-- the links read anew since this was last asked (BiS's job makes their pieces again)
function Pool.TakeGrown()
    local taken = grown
    grown = {}
    return taken
end

function Pool.Piece(link, lines)
    local piece = pieces[link]
    if piece == nil then
        local unknown = ns.Items.stats.noInfo
        piece = ns.Items.Read(link, lines) or false
        if ns.Items.stats.noInfo > unknown then
            Pool.pending = true -- the client does not know the item yet: asked again when it does
            return nil
        end
        pieces[link] = piece
        if piece and lines == nil then
            fresh[link] = { size = sizeOf(piece.lines), looks = 0 }
            later()
        end
    end
    return piece or nil
end

-- The ammunition that is on. Its slot is the game's 0 - or whatever number the game names for it - and
-- the game is asked three ways (the link, the item's id, the tooltip), since which of them answers has
-- not been seen. Returns the piece (nil where nothing told) and what each way said, for the saved report.
local function kindOf(value)
    if ns.IsSecret(value) then
        return "secret"
    end
    return value == nil and "nil" or (value == "" and "empty" or type(value))
end

function ammoOn()
    local named = ns.Number(_G.GetInventorySlotInfo, "AMMOSLOT")
    local raw = ns.First(_G.GetInventoryItemLink, "player", Pool.AMMO)
    local said = {
        named = named or false, link = kindOf(raw), id = ns.Number(_G.GetInventoryItemID, "player", Pool.AMMO) or false,
        count = ns.Number(_G.GetInventoryItemCount, "player", Pool.AMMO) or false,
        uses = ns.First(_G.UnitUsesAmmo, "player"), by = false, slot = false,
    }
    if ns.IsSecret(said.uses) or type(said.uses) ~= "boolean" then
        said.uses = kindOf(said.uses)
    end
    local slots = { Pool.AMMO }
    if named and named ~= Pool.AMMO then
        slots[2] = named
    end
    for _, slot in ipairs(slots) do
        local shown = type(C_TooltipInfo) == "table" and ns.First(C_TooltipInfo.GetInventoryItem, "player", slot) or nil
        shown = not ns.IsSecret(shown) and type(shown) == "table" and shown or {}
        local id = ns.Number(_G.GetInventoryItemID, "player", slot)
        local ways = {
            { "link", ns.ReadableString(ns.First(_G.GetInventoryItemLink, "player", slot)) },
            { "id", id and id > 0 and ("item:" .. id) or nil },
            { "tooltip", ns.ReadableString(shown.hyperlink)
                or (not ns.IsSecret(shown.id) and type(shown.id) == "number" and shown.id > 0 and ("item:" .. shown.id)) or nil },
        }
        for _, way in ipairs(ways) do
            local piece = way[2] and Pool.Piece(way[2], function()
                return linesOf("GetInventoryItem", "player", slot)
            end) or nil
            if piece and piece.equipLoc == "INVTYPE_AMMO" then -- (what stands in another slot is no ammunition)
                said.by, said.slot = way[1], slot
                return piece, said
            end
        end
    end
    return nil, said
end

function Pool.Forget()
    pieces, fresh, round, grown = {}, {}, nil, {}
    Pool.forgets = (Pool.forgets or 0) + 1
end

-- has a link been read already (asking for its piece again then costs nothing)?
function Pool.Has(link)
    return pieces[link] ~= nil
end

-- does putting this bag item on bind it? (not bound yet, and it binds when equipped)
local function wouldBind(bag, slot, link)
    local info = ns.First(C_Container.GetContainerItemInfo, bag, slot)
    local bound = type(info) == "table" and info.isBound
    if ns.IsSecret(bound) or bound ~= false then
        return false
    end
    local ok, bind = pcall(function()
        return (select(14, C_Item.GetItemInfo(link)))
    end)
    return ok and not ns.IsSecret(bind) and bind == BIND_ON_EQUIP
end

local function readContainers(bags, source, into)
    local api = type(C_Container) == "table" and C_Container or nil
    if not api then
        return
    end
    for _, bag in ipairs(bags) do
        local slots = ns.Number(api.GetContainerNumSlots, bag) or 0
        for slot = 1, slots do
            local link = ns.ReadableString(ns.First(api.GetContainerItemLink, bag, slot))
            if link then
                local piece = Pool.Piece(link, function()
                    return linesOf("GetBagItem", bag, slot)
                end)
                if piece then
                    into[#into + 1] = {
                        piece = piece, source = source, bag = bag, slot = slot,
                        key = source .. ":" .. bag .. ":" .. slot,
                        wouldBind = wouldBind(bag, slot, link) or nil,
                    }
                else
                    Pool.stats.notGear = Pool.stats.notGear + 1
                end
            end
        end
    end
end

-- the bank's containers: Forever's bank is tabs; an older one is the bank's own slots and its bags
local function bankBags()
    if type(C_Bank) == "table" and type(C_Bank.FetchPurchasedBankTabIDs) == "function" and type(Enum) == "table" and Enum.BankType then
        local ids = ns.First(C_Bank.FetchPurchasedBankTabIDs, Enum.BankType.Character)
        if type(ids) == "table" then
            local list = {}
            for _, id in ipairs(ids) do
                if not ns.IsSecret(id) and type(id) == "number" then
                    list[#list + 1] = id
                end
            end
            return list
        end
    end
    local list = { type(BANK_CONTAINER) == "number" and BANK_CONTAINER or -1 }
    for i = 1, LEGACY_BANK_BAGS do
        list[#list + 1] = lastBag() + i
    end
    return list
end

-- While the bank is open: its gear, read and kept with the character as links.
function Pool.ScanBank()
    if not Pool.bankOpen or type(ns.cdb) ~= "table" then
        return
    end
    local found = {}
    readContainers(bankBags(), "bank", found)
    local links = {}
    for _, candidate in ipairs(found) do
        links[#links + 1] = candidate.piece.link
    end
    -- how many of every item lies there, whatever it is: an enchant's materials are counted with the bank
    -- as it was when you last stood at it (Pool.Count)
    local counts = {}
    local api = type(C_Container) == "table" and C_Container or nil
    for _, bag in ipairs(api and bankBags() or {}) do
        for slot = 1, ns.Number(api.GetContainerNumSlots, bag) or 0 do
            local info = ns.First(api.GetContainerItemInfo, bag, slot)
            if not ns.IsSecret(info) and type(info) == "table" then
                local id, stack = info.itemID, info.stackCount
                if not ns.IsSecret(id) and type(id) == "number" and not ns.IsSecret(stack) and type(stack) == "number" then
                    counts[id] = (counts[id] or 0) + stack
                end
            end
        end
    end
    ns.cdb.bank = { links = links, counts = counts, at = type(time) == "function" and time() or nil }
    Pool.bankNow = found
    Pool.stats.bankScans = Pool.stats.bankScans + 1
end

-- How many of an item you have: in the bags (the game's own count, as they are now), in the bank (as it
-- was when it was last open - kept with the character), and whether the bank has been counted at all.
function Pool.Count(id)
    if ns.IsSecret(id) or type(id) ~= "number" then
        return 0, 0, false
    end
    local api = type(C_Item) == "table" and C_Item or nil
    local bags = (api and type(api.GetItemCount) == "function" and ns.Number(api.GetItemCount, id))
        or (type(_G.GetItemCount) == "function" and ns.Number(_G.GetItemCount, id)) or 0
    local kept = type(ns.cdb) == "table" and type(ns.cdb.bank) == "table" and ns.cdb.bank.counts or nil
    if type(kept) ~= "table" then
        return bags, 0, false
    end
    return bags, type(kept[id]) == "number" and kept[id] or 0, true
end

-- Everything this character could put on: { candidates }, in the order worn, bags, bank.
local function gatherAll()
    local list = {}
    Pool.stats.gathers = Pool.stats.gathers + 1
    if ns.as then
        -- a built character (Built.lua) owns nothing - and wears what the player it was read off wears, if any
        return ns.Built and ns.Built.Worn() or list
    end
    for _, slot in ipairs(Pool.SLOTS) do
        local link = ns.ReadableString(ns.First(_G.GetInventoryItemLink, "player", slot.id))
        if link then
            local piece = Pool.Piece(link, function()
                return linesOf("GetInventoryItem", "player", slot.id)
            end)
            if piece then
                list[#list + 1] = { piece = piece, source = "worn", invSlot = slot.id, key = "worn:" .. slot.id }
            end
        end
    end
    -- a hunter's: the ammunition that is on (slot 0) and the quiver or pouch in a bag's place - the one of
    -- the most speed, where two hang there (only one counts)
    if ns.class == "HUNTER" then
        local piece, said = ammoOn()
        Pool.stats.ammoSlot = said
        if piece then
            list[#list + 1] = { piece = piece, source = "worn", invSlot = Pool.AMMO, key = "worn:" .. Pool.AMMO }
        end
        Pool.stats.ammoOn = piece and piece.equipLoc or false
        Pool.stats.ammoName, Pool.stats.ammoShoots = piece and piece.name or false, piece and piece.shoots or false
        -- the quiver: whichever of the bag places it hangs in. What each place answered is kept for the
        -- saved report (Pool.stats.places), since none of this has been seen in the game.
        local api = type(C_Container) == "table" and C_Container or nil
        local hung
        local places = {}
        for bag = 1, api and lastBag() or 0 do
            -- the place's inventory id: by the container call, else by the place's own slot name
            local at, by = ns.Number(api.ContainerIDToInventoryID, bag), "container"
            if not at and bag <= 4 then
                at, by = ns.Number(_G.GetInventorySlotInfo, "BAG" .. (bag - 1) .. "SLOT"), "slot name"
            end
            local bagLink = at and ns.ReadableString(ns.First(_G.GetInventoryItemLink, "player", at)) or nil
            local quiver = bagLink and Pool.Piece(bagLink, function()
                return linesOf("GetInventoryItem", "player", at)
            end) or nil
            local isQuiver = quiver ~= nil and quiver.equipLoc == "INVTYPE_QUIVER"
            local told = bagLink and type(C_Item) == "table" and ns.Readable(C_Item.GetItemInfoInstant, bagLink) or {}
            local shootsOf = nil -- false = it is a quiver, and what it holds was not told
            if isQuiver then
                shootsOf = quiver.shoots or false
            end
            places[bag] = {
                at = at or false, by = at and by or nil, empty = bagLink == nil, loc = told[4], class = told[6],
                word = told[3], quiver = isQuiver, name = isQuiver and quiver.name or nil,
                sub = isQuiver and quiver.subclassID or nil, shoots = shootsOf,
                haste = isQuiver and quiver.flat.quiverHaste or nil, unread = isQuiver and quiver.unread or nil,
            }
            if isQuiver and (not hung or (quiver.flat.quiverHaste or 0) > (hung.piece.flat.quiverHaste or 0)) then
                hung = { piece = quiver, source = "worn", invSlot = Pool.QUIVER, inBag = bag, key = "worn:" .. Pool.QUIVER }
            end
        end
        Pool.stats.places = places
        list[#list + 1] = hung
    end
    local worn = #list
    local bags = {}
    for bag = 0, lastBag() do
        bags[#bags + 1] = bag
    end
    readContainers(bags, "bags", list)
    -- ammunition lies in the bags in stacks, the one that is on among them: one candidate a kind of it, and
    -- none for what is on already
    do
        local seen, kept = {}, {}
        for index, candidate in ipairs(list) do
            local id = candidate.piece.id or 0
            if index <= worn or candidate.piece.equipLoc ~= "INVTYPE_AMMO" or not seen[id] then
                kept[#kept + 1] = candidate
                if candidate.piece.equipLoc == "INVTYPE_AMMO" then
                    seen[id] = true
                end
            end
        end
        list = kept
    end
    -- the game said nothing of the ammunition that is on (the user's client, 2026-12-23: the slot's link
    -- was nil with arrows on): where one kind is carried that the bow or gun in hand shoots, that is the
    -- one. Unknown, it would stand as "put these on" and be counted a second time - it is in the sheet.
    if ns.class == "HUNTER" and Pool.stats.ammoSlot and not Pool.stats.ammoSlot.by then
        local kind, only, many
        for index = 1, worn do
            if list[index].invSlot == 18 then
                kind = list[index].piece.shoots
            end
        end
        for index = worn + 1, #list do
            local candidate = list[index]
            local its = candidate.piece.shoots
            if candidate.piece.equipLoc == "INVTYPE_AMMO" and kind ~= false and (not kind or not its or its == kind) then
                many = only ~= nil
                only = candidate
            end
        end
        if only and not many then
            only.source, only.invSlot, only.key, only.guessed = "worn", Pool.AMMO, "worn:" .. Pool.AMMO, true
            Pool.stats.ammoSlot.by = "the one kind carried"
            Pool.stats.ammoOn, Pool.stats.ammoName = only.piece.equipLoc, only.piece.name
            Pool.stats.ammoShoots = only.piece.shoots or false
        end
    end
    local carried = #list
    if Pool.bankOpen then
        Pool.ScanBank()
        for _, candidate in ipairs(Pool.bankNow or {}) do
            list[#list + 1] = candidate
        end
    else
        local kept = type(ns.cdb) == "table" and type(ns.cdb.bank) == "table" and ns.cdb.bank.links or nil
        for index, link in ipairs(type(kept) == "table" and kept or {}) do
            local piece = type(link) == "string" and Pool.Piece(link) or nil
            if piece then
                list[#list + 1] = { piece = piece, source = "bank", key = "bank:" .. index }
            end
        end
    end
    Pool.stats.worn, Pool.stats.bags, Pool.stats.bank = worn, carried - worn, #list - carried
    return list
end

-- THE GATHERING IS KEPT (the user, 2026-12-28: "can we do some caching" - his saved timings: 48 ms a
-- gathering, and a whole dungeon's set asks for it once per boss and once more per role tab). What is worn
-- and what lies where in the bags, as one line; the bank as it was kept; whether it stands open: while all
-- of that is the same - and nothing is still being asked of the game - the last gathering is handed out
-- again, each candidate a copy of its own (a sum may write on it).
function Pool.Line()
    local parts = { tostring(ns.class), Pool.bankOpen and "open" or "closed" }
    for _, slot in ipairs(Pool.SLOTS) do
        parts[#parts + 1] = ns.ReadableString(ns.First(_G.GetInventoryItemLink, "player", slot.id)) or "-"
    end
    if ns.class == "HUNTER" then
        -- the ammunition that is on, and what hangs in the bag places (a quiver is one of them)
        parts[#parts + 1] = ns.ReadableString(ns.First(_G.GetInventoryItemLink, "player", Pool.AMMO)) or "-"
        local api = type(C_Container) == "table" and C_Container or nil
        for bag = 1, api and lastBag() or 0 do
            local at = ns.Number(api.ContainerIDToInventoryID, bag)
            if not at and bag <= 4 then
                at = ns.Number(_G.GetInventorySlotInfo, "BAG" .. (bag - 1) .. "SLOT")
            end
            parts[#parts + 1] = at and ns.ReadableString(ns.First(_G.GetInventoryItemLink, "player", at)) or "-"
        end
    end
    parts[#parts + 1] = Pool.BagsLine() or "?"
    local kept = type(ns.cdb) == "table" and type(ns.cdb.bank) == "table" and ns.cdb.bank.links or nil
    parts[#parts + 1] = tostring(kept) .. ":" .. (type(kept) == "table" and #kept or 0) .. ":" .. tostring(Pool.bankNow)
    return table.concat(parts, "|")
end

local gathered -- { line, list, forgot }: the last gathering and what it was made of

-- THE LINE IS READ ONCE A REFRESH. Reading it asks the game for every bag slot's link, and a refresh makes
-- four sums and more (one a tab, one a kind of boss in a raid): each asked again, for the same answer (the
-- user, 2026-12-31: "a deep pass on lag/choppiness"). The line read is handed out again to a caller
-- that says the refresh under way has read it already (Pool.Gather's `kept`: Loadout's sums). Anybody else
-- has the game asked.
local lineKept

-- the gathering is made anew the next time it is asked for (the tests, where the game answers differently)
function Pool.Dirty()
    gathered, lineKept = nil, nil
end
local forgets = 0 -- how often what was read was thrown away (Pool.Forget): a gathering before it is no good

function Pool.Gather(kept)
    if ns.as then
        return gatherAll() -- (a built character: nothing of yours)
    end
    local line
    if kept and lineKept then
        line = lineKept
        Pool.stats.linesKept = (Pool.stats.linesKept or 0) + 1
    else
        line = Pool.Line()
        lineKept = line
        Pool.stats.lines = (Pool.stats.lines or 0) + 1
    end
    local list
    forgets = Pool.forgets or 0
    if gathered and gathered.line == line and gathered.forgot == forgets and not Pool.pending and not gathered.pending then
        Pool.stats.kept = (Pool.stats.kept or 0) + 1
        list = gathered.list
    else
        list = gatherAll()
        gathered = { line = line, list = list, forgot = forgets, pending = Pool.pending and true or false }
    end
    local out = {}
    for index, candidate in ipairs(list) do
        local copy = {}
        for key, value in pairs(candidate) do
            copy[key] = value
        end
        out[index] = copy
    end
    return out
end

-- how many bag slots are free (a two-hander that pushes the off hand out needs one)
function Pool.FreeSlots()
    local api = type(C_Container) == "table" and C_Container or nil
    local free = 0
    for bag = 0, 4 do
        free = free + (api and ns.Number(api.GetContainerNumFreeSlots, bag) or 0)
    end
    return free
end

------------------------------------------------------------------------
-- Wiring: say when the gear changed; the window works it out again only while it is open
------------------------------------------------------------------------
local function changed()
    ns:Fire("GEAR_CHANGED")
end

-- The bags tell of every change in them - an arrow shot, a potion drunk, a stack that grew: none of those
-- changes what a set can be made of, and each used to have the whole set worked out again while the window
-- was open (the user, 2026-12-28: "there's just so much lag"). What lies where, as one line (a link says
-- the item, not how many): while the line stays the same, nothing is said.
function Pool.BagsLine()
    local api = type(C_Container) == "table" and C_Container or nil
    if not api then
        return nil
    end
    local parts = {}
    for bag = 0, lastBag() do
        for slot = 1, ns.Number(api.GetContainerNumSlots, bag) or 0 do
            local link = ns.ReadableString(ns.First(api.GetContainerItemLink, bag, slot))
            if link then
                parts[#parts + 1] = bag .. ":" .. slot .. "=" .. link
            end
        end
    end
    return table.concat(parts, ";")
end

local bagsLine
ns:On("BAG_UPDATE_DELAYED", function()
    local line = Pool.BagsLine()
    if line ~= nil and line == bagsLine then
        Pool.stats.quiet = (Pool.stats.quiet or 0) + 1
        return
    end
    bagsLine = line
    changed()
end)
ns:On("PLAYER_EQUIPMENT_CHANGED", changed)
ns:On("GET_ITEM_INFO_RECEIVED", function()
    if Pool.pending then
        Pool.pending = false
        changed()
    end
end)
ns:On("PLAYER_LEVEL_UP", function()
    Pool.Forget()
    changed()
end)

local function isBanker(kind)
    local types = type(Enum) == "table" and Enum.PlayerInteractionType
    return type(types) == "table" and not ns.IsSecret(kind) and kind ~= nil and kind == types.Banker
end

local function bankOpened()
    Pool.bankOpen = true
    Pool.ScanBank()
    changed()
end

local function bankClosed()
    Pool.bankOpen = false
    Pool.bankNow = nil
    changed()
end

ns:On("BANKFRAME_OPENED", bankOpened)
ns:On("BANKFRAME_CLOSED", bankClosed)
ns:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
    if isBanker(kind) then bankOpened() end
end)
ns:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    if isBanker(kind) then bankClosed() end
end)
