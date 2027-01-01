-- Search: the best set out of the pieces you have. Plain data in, plain data out - no client call.
--
-- A piece's worth does not depend on the other pieces (a stat score adds up), so nearly every slot is
-- simply its best piece. What is not that simple:
--   * two rings, two trinkets: the best two - and a piece marked Unique-Equipped only once, nor two of
--     one Unique-Equipped family or name (Search.Clash);
--   * the hands: a two-hander against the best main hand + off hand pair; a one-hander in the off hand
--     only for a character that can dual wield, and worth what the role gives the OFF hand;
--   * a piece you already wear stays where it is when it is as good as the best - no swap for nothing -
--     and a ring or trinket of the best two that is already on keeps its slot.
--   * a hunter's ammunition (slot 0) and quiver (slot 20, a bag's place) follow the ranged weapon: a bow or
--     a crossbow shoots arrows out of a quiver, a gun bullets out of a pouch (piece.shoots). The weapon is
--     chosen together with the best ammunition and quiver of its kind; where any ammunition is known, a
--     weapon there is none for is passed over - it would not shoot.
-- Not counted (said in the window): set bonuses, the hit cap.
--
-- candidates: { { piece, source, invSlot, key, ... }, ... }      (Pool.lua)
-- scoreOf(candidate, hand): its worth; hand = "main" | "off" | "ranged" | nil
-- options: { dualWield = bool, held = { [candidate] = an inventory slot | true } }
--   held: a piece that is in the set whatever its worth - pinned to a slot by you, or (true: either slot of
--   its pair) a break-out trinket against a player. It goes before every piece that is not held; a held
--   weapon decides whether the hands hold a two-hander or a pair.
-- Returns { slots = { [invSlot] = { candidate, score } }, current = { [invSlot] = { candidate, score } },
--           changes = { { slot, from, to, gain }, ... }, total, currentTotal }
local _, ns = ...

local Search = {}
ns.Search = Search

local EPSILON = 0.0001

local SINGLE = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
    INVTYPE_CLOAK = 15,
    INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18,
    INVTYPE_AMMO = 0, INVTYPE_QUIVER = 20,
}
local RANGED, AMMO, QUIVER = 18, 0, 20
Search.AMMO, Search.QUIVER = AMMO, QUIVER
local PAIRS = { INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 } }
local MAIN, OFF = 16, 17
local HANDS = {
    INVTYPE_2HWEAPON = "two", INVTYPE_WEAPONMAINHAND = "main", INVTYPE_WEAPON = "either",
    INVTYPE_WEAPONOFFHAND = "off", INVTYPE_SHIELD = "off", INVTYPE_HOLDABLE = "off",
}
Search.SINGLE, Search.PAIRS, Search.HANDS = SINGLE, PAIRS, HANDS

-- the order slots are swapped in: the main hand before the off hand
local ORDER = { 16, 17, 18, 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 0, 20 }
Search.ORDER = ORDER

-- Can two pieces not be worn at once? A Unique-Equipped piece beside itself; two of one Unique-Equipped
-- family that takes one ("Unique-Equipped: Argent Dawn Trinket (1)"); and two Unique-Equipped pieces of
-- one name - the versions of one piece for other levels (the user, 2026-12-24: "it's double-equipping
-- unique equipped items like defilers talisman").
function Search.Clash(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    if a.family and a.family == b.family and (a.familyMost or 1) <= 1 then
        return true
    end
    if not (a.unique and b.unique) then
        return false
    end
    return (a.id ~= nil and a.id == b.id) or (type(a.name) == "string" and a.name ~= "" and a.name == b.name)
end

-- better: what is held (options.held) before what is not; then a higher score; equal: the one already
-- worn; then a steady order
local function better(a, b)
    if (a.held and true or false) ~= (b.held and true or false) then
        return a.held and true or false
    end
    if math.abs(a.score - b.score) > EPSILON then
        return a.score > b.score
    end
    local aWorn, bWorn = a.candidate.source == "worn", b.candidate.source == "worn"
    if aWorn ~= bWorn then
        return aWorn
    end
    -- then what you have before what you would have to go and get (BiS: the game's pieces)
    local aGet, bGet = a.candidate.source == "bis", b.candidate.source == "bis"
    if aGet ~= bGet then
        return bGet
    end
    return a.candidate.key < b.candidate.key
end

function Search.Best(candidates, scoreOf, options)
    options = options or {}
    local result = { slots = {}, current = {}, changes = {}, total = 0, currentTotal = 0 }
    local singles, pairsOf, hands = {}, {}, { two = {}, main = {}, off = {} }
    local heldAt = type(options.held) == "table" and options.held or {}
    -- held for this slot (a pair's: either of its two; true: anywhere it goes)
    local function held(candidate, slot, other)
        local at = heldAt[candidate]
        return (at == true or (at ~= nil and (at == slot or at == other))) and at or nil
    end

    for _, candidate in ipairs(candidates) do
        local loc = candidate.piece.equipLoc
        if candidate.source == "worn" and candidate.invSlot then
            local hand = (candidate.invSlot == MAIN and "main") or (candidate.invSlot == OFF and "off")
                or (candidate.invSlot == 18 and "ranged") or nil
            result.current[candidate.invSlot] = { candidate = candidate, score = scoreOf(candidate, hand) }
        end
        if SINGLE[loc] then
            local slot = SINGLE[loc]
            singles[slot] = singles[slot] or {}
            table.insert(singles[slot], { candidate = candidate, score = scoreOf(candidate, slot == 18 and "ranged" or nil), held = held(candidate, slot) })
        elseif PAIRS[loc] then
            pairsOf[loc] = pairsOf[loc] or {}
            table.insert(pairsOf[loc], { candidate = candidate, score = scoreOf(candidate, nil), held = held(candidate, PAIRS[loc][1], PAIRS[loc][2]) })
        elseif HANDS[loc] then
            local kind = HANDS[loc]
            if kind == "two" then
                table.insert(hands.two, { candidate = candidate, score = scoreOf(candidate, "main"), held = held(candidate, MAIN) })
            end
            if kind == "main" or kind == "either" then
                table.insert(hands.main, { candidate = candidate, score = scoreOf(candidate, "main"), held = held(candidate, MAIN) })
            end
            if kind == "off" or (kind == "either" and options.dualWield) then
                table.insert(hands.off, { candidate = candidate, score = scoreOf(candidate, "off"), held = held(candidate, OFF) })
            end
        end
    end

    -- one slot, its best piece
    for slot, list in pairs(singles) do
        table.sort(list, better)
        result.slots[slot] = list[1]
    end

    -- the ranged weapon with what it shoots, and out of what
    do
        -- the best of a slot for a weapon of this kind. A kind is "arrow" or "bullet"; false = it shoots
        -- nothing (a wand); nil = the game did not say. What is not said rules nothing out, on either
        -- side: a slot is never left empty because a kind could not be read (the user's Medium Quiver,
        -- 2026-12-23).
        local function with(slot, kind)
            if kind == false then
                return nil
            end
            for _, entry in ipairs(singles[slot] or {}) do -- (sorted: the first that fits is the best that fits)
                local its = entry.candidate.piece.shoots
                if kind == nil or not its or its == kind then
                    return entry
                end
            end
            return nil
        end
        result.slots[AMMO], result.slots[QUIVER] = nil, nil
        local knowsAmmo = (singles[AMMO] or {})[1] ~= nil
        local best, bestSum
        local rangedHeld = singles[RANGED] and singles[RANGED][1] and singles[RANGED][1].held -- (sorted: held first)
        for _, entry in ipairs(singles[RANGED] or {}) do
            local kind = entry.candidate.piece.shoots
            local ammo, quiver = with(AMMO, kind), with(QUIVER, kind)
            local sum = entry.score + (ammo and ammo.score or 0) + (quiver and quiver.score or 0)
            if rangedHeld and not entry.held then
                -- (a ranged weapon is held: no other is weighed against it)
            elseif not (kind and knowsAmmo and not ammo) and (not best or sum > bestSum + EPSILON) then
                best, bestSum = entry, sum
            end
        end
        -- (nothing that would shoot: the best of them stays, as it was picked above, with nothing in the two slots)
        if best then
            local kind = best.candidate.piece.shoots
            result.slots[RANGED] = best
            result.slots[AMMO], result.slots[QUIVER] = with(AMMO, kind), with(QUIVER, kind)
        end
    end

    -- two slots, the best two
    for loc, list in pairs(pairsOf) do
        table.sort(list, better)
        local first = list[1]
        local second
        for index = 2, #list do
            local entry = list[index]
            if not Search.Clash(entry.candidate.piece, first.candidate.piece) then
                second = entry
                break
            end
        end
        local slots = PAIRS[loc]
        local chosen, placed = { first, second }, {}
        -- a piece held for one of the two slots goes there
        for index = 1, 2 do
            local entry = chosen[index]
            if entry and (entry.held == slots[1] or entry.held == slots[2]) and not result.slots[entry.held] then
                result.slots[entry.held] = entry
                placed[index] = true
            end
        end
        -- a chosen piece that is already on keeps its slot
        for index = 1, 2 do
            local entry = chosen[index]
            if entry and not placed[index] and not result.slots[entry.candidate.invSlot or -1]
                and entry.candidate.source == "worn" and (entry.candidate.invSlot == slots[1] or entry.candidate.invSlot == slots[2]) then
                result.slots[entry.candidate.invSlot] = entry
                placed[index] = true
            end
        end
        for index = 1, 2 do
            local entry = chosen[index]
            if entry and not placed[index] then
                local slot = (not result.slots[slots[1]]) and slots[1] or slots[2]
                result.slots[slot] = entry
            end
        end
    end

    -- the hands: a two-hander, or the best main + off pair
    do
        table.sort(hands.two, better)
        table.sort(hands.main, better)
        table.sort(hands.off, better)
        local two = hands.two[1]
        local bestMain, bestOff, bestPair
        local mainHeld = hands.main[1] and hands.main[1].held -- (sorted: held first)
        for _, main in ipairs(hands.main) do
            if mainHeld and not main.held then
                break -- a main hand is held: no other is weighed against it
            end
            local off
            for _, entry in ipairs(hands.off) do
                if entry.candidate ~= main.candidate and not Search.Clash(entry.candidate.piece, main.candidate.piece) then
                    off = entry
                    break
                end
            end
            local sum = main.score + (off and off.score or 0)
            if not bestPair or sum > bestPair + EPSILON then
                bestMain, bestOff, bestPair = main, off, sum
            end
        end
        if not bestMain and hands.off[1] then
            bestOff, bestPair = hands.off[1], hands.off[1].score -- an off hand and nothing to hold beside it
        end
        local currentMain, currentOff = result.current[MAIN], result.current[OFF]
        local wearsTwo = currentMain and HANDS[currentMain.candidate.piece.equipLoc] == "two"
        local pickTwo = false
        if two and two.held then
            pickTwo = true -- a two-hander is held
        elseif (bestMain and bestMain.held) or (bestOff and bestOff.held) then
            pickTwo = false -- one of a pair is held
        elseif two and not bestPair then
            pickTwo = true
        elseif two and bestPair then
            if math.abs(two.score - bestPair) <= EPSILON then
                pickTwo = wearsTwo and true or false -- as good: what is in the hands stays
            else
                pickTwo = two.score > bestPair
            end
        end
        if pickTwo then
            result.slots[MAIN], result.slots[OFF] = two, nil
            result.twoHanded = true
        else
            result.slots[MAIN], result.slots[OFF] = bestMain, bestOff
        end
        -- how the hands were decided, for the report (the user, 2026-12-24: a staff over a dagger and a
        -- shield he is sure of): the best three of each kind with their worth, and the pair's sum
        local function top(list)
            local out = {}
            for index = 1, math.min(3, #list) do
                out[index] = { name = list[index].candidate.piece.name, score = list[index].score, source = list[index].candidate.source }
            end
            return out
        end
        result.hands = { two = top(hands.two), main = top(hands.main), off = top(hands.off), pair = bestPair or false,
            picked = pickTwo and "two" or "pair" }
    end

    -- the sums, and what changes
    for _, slot in ipairs(ORDER) do
        local now, pick = result.current[slot], result.slots[slot]
        result.currentTotal = result.currentTotal + (now and now.score or 0)
        result.total = result.total + (pick and pick.score or 0)
        if pick and (not now or now.candidate ~= pick.candidate) then
            result.changes[#result.changes + 1] = {
                slot = slot, from = now and now.candidate or nil, to = pick.candidate,
                gain = pick.score - (now and now.score or 0),
            }
        end
    end
    result.gain = result.total - result.currentTotal
    return result
end
