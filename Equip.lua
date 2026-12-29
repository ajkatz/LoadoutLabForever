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
local _, ns = ...

local Equip = {}
ns.Equip = Equip
Equip.stats = { runs = 0, moved = 0, skipped = 0 }
Equip.last = nil -- the last run, for the report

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
    local run = { done = 0, results = {}, route = pickupRoute() }
    Equip.stats.runs = Equip.stats.runs + 1
    Equip.last = run
    local blocked = Equip.Blocked()
    if blocked or not run.route then
        run.refused = blocked or "this client has no call to put a piece on"
        return run
    end
    local at = {} -- where a worn piece is now, after the swaps made so far: [its first slot] = slot
    for _, step in ipairs(Equip.Plan(view)) do
        local change, why, ok = step.change, step.why, false
        local to = change.to
        local name = to.piece.name
        if onlySlot and change.slot ~= onlySlot then
            why = "another slot's" -- not asked for: left as it is, and not counted
        elseif not why then
            ns.lastAct = "putting " .. tostring(name) .. " on slot " .. change.slot
            if to.source == "worn" then
                -- a piece that is on another slot (a weapon changing hands)
                local from = at[to.invSlot] or to.invSlot
                if from == change.slot then
                    ok = true -- an earlier swap already brought it here
                elseif run.route == "pickup" then
                    _G.PickupInventoryItem(from)
                    _G.PickupInventoryItem(change.slot)
                    at[change.slot], at[to.invSlot] = from, change.slot
                    ok = true
                else
                    why = "cannot move a worn piece on this client"
                end
            else
                local link = ns.ReadableString(ns.First(C_Container.GetContainerItemLink, to.bag, to.slot))
                if link ~= to.piece.link then
                    why = "no longer where it was"
                elseif run.route == "pickup" then
                    C_Container.PickupContainerItem(to.bag, to.slot)
                    _G.PickupInventoryItem(change.slot)
                    ok = true
                else
                    C_Item.EquipItemByName(link, change.slot)
                    ok = true
                end
            end
            if ok and cursorBusy() then
                -- the swap did not take: what is on the cursor goes back
                if type(_G.ClearCursor) == "function" then
                    _G.ClearCursor()
                end
                ok, why = false, "the game did not take it"
            end
            ns.lastAct = nil
        end
        if not (onlySlot and change.slot ~= onlySlot) then
            if ok then
                run.done = run.done + 1
                Equip.stats.moved = Equip.stats.moved + 1
            else
                Equip.stats.skipped = Equip.stats.skipped + 1
            end
            run.results[#run.results + 1] = { slot = change.slot, name = name, ok = ok, why = why }
        end
    end
    ns:Log("equip", { route = run.route, done = run.done, of = #run.results })
    return run
end
