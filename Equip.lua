-- Equip: puts the picked pieces on - on your click, out of combat, your own items onto your own
-- character. Nothing else in this addon changes anything in the game.
--
-- How a piece goes on: it is picked up from its bag slot (C_Container.PickupContainerItem) and put on
-- the slot it is meant for (PickupInventoryItem) - the very thing a drag does, so the right one of two
-- like pieces goes on and a ring lands on the finger chosen for it. A client without those two gets
-- C_Item.EquipItemByName(link, slot). Before each piece the bag slot is looked at again: a piece that
-- is no longer where the search saw it is skipped.
--
-- Not done, on purpose: nothing in a fight (the game refuses gear swaps there); nothing while the cursor
-- holds something of yours; no piece from the bank while the bank is closed; a two-hander is not put on
-- over an off hand when no bag slot is free to take it; a quiver or ammo pouch (it hangs in a bag's place,
-- and what is in the bag it replaces would have to go somewhere) - that swap is yours.
-- A hunter's ammunition goes on like a piece: picked up from its stack and put on the ammo slot (0).
--
-- UNPROVEN on Forever until '/ll diag' says otherwise (equip.route, equip.results, blockedActions):
-- that these calls are open to an addon on a click.
--
-- IT CHECKS ITSELF (the user, 2026-12-29: "it just failed to equip my gear" - and nothing was left to read
-- it from). An empty cursor after a put is no proof the piece is on, so:
--   * a moment later (Equip.CHECK_AFTER) every piece it tried is LOOKED AT on its slot: result.landed;
--   * a piece that is not there, and still lies in its bag slot, is tried ONCE more (result.again), and
--     looked at again; never in a fight, never a second time, never for an older run;
--   * what the game said in red meanwhile (UI_ERROR_MESSAGE) is kept with the run: run.game;
--   * the last runs (Equip.KEEP) are kept in the character's saved settings (equipRuns), so that a /reload
--     does not wipe them - the report's `equipRuns`.
-- WHY the game refused a piece that day is NOT known; this finds it out the next time.
local _, ns = ...

local Equip = {}
ns.Equip = Equip
Equip.stats = { runs = 0, moved = 0, skipped = 0 }
Equip.last = nil -- the last run, for the report
Equip.KEEP = 5 -- runs kept in the saved file
Equip.CHECK_AFTER = 0.5 -- seconds until a run's pieces are looked at
Equip.LOOKS_MOST = 4 -- looks put off while a piece is still on its way (locked)
Equip.WORDS_MOST = 5 -- of the game's red lines kept with a run

local hearing -- the run the game's red words are kept for
local watched -- the run being looked at: { run, tries = { { result, to, slot }, ... }, looks, retried }

local function cursorBusy()
    if type(_G.GetCursorInfo) == "function" then
        return ns.First(_G.GetCursorInfo) ~= nil
    end
    if type(C_Cursor) == "table" and type(C_Cursor.GetCursorItem) == "function" then
        return ns.First(C_Cursor.GetCursorItem) ~= nil
    end
    return false
end

-- Why nothing can be put on right now; nil when it can.
function Equip.Blocked()
    if ns.as then
        return "you are viewing a built character: nothing of it can be put on ('/ll as me')"
    end
    if ns.inCombat or (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        return "not in a fight"
    end
    if cursorBusy() then
        return "the cursor holds something - put it down first"
    end
    return nil
end

-- The changes that can be made now: { { change, why = nil | "words" }, ... } in the order they are made.
function Equip.Plan(view)
    local plan = {}
    local free = ns.Pool.FreeSlots()
    for _, change in ipairs(type(view) == "table" and view.changes or {}) do
        local to = change.to
        local why
        if to.source == "bis" then
            why = "not yours yet" -- a piece of the BiS set: still to get
        elseif change.slot == ns.Pool.QUIVER then
            why = "a bag's place: swap it yourself"
        elseif to.source == "bank" and not (ns.Pool.bankOpen and to.bag and to.slot) then
            why = "in the bank"
        elseif change.slot == 16 and view.result and view.result.twoHanded and view.result.current[17] and free < 1 then
            why = "no free bag slot for the off hand"
        end
        plan[#plan + 1] = { change = change, why = why }
    end
    return plan
end

-- One piece onto its slot. Returns ok, why. `at`: where the worn pieces of this pass went.
local function put(route, to, slot, at)
    if to.source == "worn" then
        -- a piece that is on another slot (a weapon changing hands)
        local from = at[to.invSlot] or to.invSlot
        if from ~= slot then -- (else an earlier swap already brought it here)
            if route ~= "pickup" then
                return false, "cannot move a worn piece on this client"
            end
            _G.PickupInventoryItem(from)
            _G.PickupInventoryItem(slot)
            at[slot], at[to.invSlot] = from, slot
        end
    else
        local link = ns.ReadableString(ns.First(C_Container.GetContainerItemLink, to.bag, to.slot))
        if link ~= to.piece.link then
            return false, "no longer where it was"
        elseif route == "pickup" then
            C_Container.PickupContainerItem(to.bag, to.slot)
            _G.PickupInventoryItem(slot)
        else
            C_Item.EquipItemByName(link, slot)
        end
    end
    if cursorBusy() then
        -- the swap did not take: what is on the cursor goes back
        if type(_G.ClearCursor) == "function" then
            _G.ClearCursor()
        end
        return false, "the game did not take it"
    end
    return true
end

-- Is the piece on the slot? true / false; nil where the slot does not answer (the ammunition's, on some clients).
local function wornIs(slot, piece)
    local link = ns.ReadableString(ns.First(_G.GetInventoryItemLink, "player", slot))
    if not link then
        if slot == ns.Pool.AMMO then
            return nil
        end
        return false
    end
    if link == piece.link then
        return true
    end
    local id = tonumber(link:match("item:(%d+)"))
    return id ~= nil and id == piece.id
end

-- Still on its way: the game holds the slot or the bag slot locked until the swap is answered.
local function onItsWay(try)
    if ns.First(_G.IsInventoryItemLocked, try.slot) == true then
        return true
    end
    local to = try.to
    if to.bag and to.slot and type(C_Container) == "table" then
        local info = ns.First(C_Container.GetContainerItemInfo, to.bag, to.slot)
        if type(info) == "table" and not ns.IsSecret(info.isLocked) and info.isLocked == true then
            return true
        end
    end
    return false
end

local look
local function later(mine)
    C_Timer.After(Equip.CHECK_AFTER, function()
        ns.SafeCall(look, mine)
    end)
end

look = function(mine)
    if watched ~= mine then
        return -- a newer run has taken over
    end
    local run = mine.run
    mine.looks = mine.looks + 1
    if mine.looks < Equip.LOOKS_MOST then
        for _, try in ipairs(mine.tries) do
            if onItsWay(try) then
                return later(mine)
            end
        end
    end
    local missing = {}
    for _, try in ipairs(mine.tries) do
        local landed = wornIs(try.slot, try.to.piece)
        try.result.landed = landed
        if landed == false then
            missing[#missing + 1] = try
        end
    end
    if #missing > 0 and not mine.retried and not Equip.Blocked() then
        mine.retried = true
        local tried, at = 0, {}
        for _, try in ipairs(missing) do
            if try.to.source ~= "worn" then -- (a weapon that changed hands is not chased: its place has moved)
                ns.lastAct = "putting " .. tostring(try.result.name) .. " on slot " .. try.slot .. " again"
                local _, why = put(run.route, try.to, try.slot, at)
                ns.lastAct = nil
                if why ~= "no longer where it was" then
                    try.result.again = true
                    tried = tried + 1
                end
            end
        end
        if tried > 0 then
            run.retried = tried
            return later(mine)
        end
    end
    run.checked = true
    watched, hearing = nil, nil
    ns:Log("equip checked", { retried = run.retried, missing = #missing })
    ns:Fire("EQUIP_CHECKED", run)
end

-- the game's own red words while a run is made and looked at
ns:On("UI_ERROR_MESSAGE", function(_, _, message)
    local run = hearing
    local words = run and ns.ReadableString(message)
    if not words then
        return
    end
    run.game = run.game or {}
    for _, said in ipairs(run.game) do
        if said == words then
            return
        end
    end
    if #run.game < Equip.WORDS_MOST then
        run.game[#run.game + 1] = words
    end
end)

-- the run goes into the character's saved settings: the last Equip.KEEP of them
local function keep(run)
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return
    end
    if type(cdb.equipRuns) ~= "table" then
        cdb.equipRuns = {}
    end
    local kept = cdb.equipRuns
    kept[#kept + 1] = run
    while #kept > Equip.KEEP do
        table.remove(kept, 1)
    end
end

local function pickupRoute()
    local container = type(C_Container) == "table" and C_Container.PickupContainerItem
    if type(container) == "function" and type(_G.PickupInventoryItem) == "function" then
        return "pickup"
    end
    if type(C_Item) == "table" and type(C_Item.EquipItemByName) == "function" then
        return "by name"
    end
    return nil
end

-- Put the view's picks on - all of them, or (onlySlot) the one slot's alone (the user, 2026-12-14: "i
-- should be able to click to equip"). Returns { route, done, results = { { slot, name, ok, why }, ... } }.
function Equip.Run(view, onlySlot)
    local run = { done = 0, results = {}, route = pickupRoute(), only = onlySlot,
        at = type(date) == "function" and date("%Y-%m-%d %H:%M:%S") or nil }
    Equip.stats.runs = Equip.stats.runs + 1
    Equip.last = run
    keep(run)
    local blocked = Equip.Blocked()
    if blocked or not run.route then
        run.refused = blocked or "this client has no call to put a piece on"
        return run
    end
    hearing = run
    local tries = {}
    local at = {} -- where a worn piece is now, after the swaps made so far: [its first slot] = slot
    for _, step in ipairs(Equip.Plan(view)) do
        local change, why, ok = step.change, step.why, false
        local to = change.to
        local name = to.piece.name
        if onlySlot and change.slot ~= onlySlot then
            why = "another slot's" -- not asked for: left as it is, and not counted
        elseif not why then
            ns.lastAct = "putting " .. tostring(name) .. " on slot " .. change.slot
            ok, why = put(run.route, to, change.slot, at)
            ns.lastAct = nil
        end
        if not (onlySlot and change.slot ~= onlySlot) then
            if ok then
                run.done = run.done + 1
                Equip.stats.moved = Equip.stats.moved + 1
            else
                Equip.stats.skipped = Equip.stats.skipped + 1
            end
            local result = { slot = change.slot, name = name, ok = ok, why = why }
            run.results[#run.results + 1] = result
            if ok or why == "the game did not take it" then
                tries[#tries + 1] = { result = result, to = to, slot = change.slot } -- what the look looks at
            end
        end
    end
    ns:Log("equip", { route = run.route, done = run.done, of = #run.results })
    if #tries > 0 and type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        watched = { run = run, tries = tries, looks = 0 }
        later(watched)
    else
        hearing = nil
    end
    return run
end
