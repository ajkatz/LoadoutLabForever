-- Enchants: what can be put on a piece for good - an enchanter's enchants, armor kits, scopes,
-- counterweights (Data\Enchants.lua, built from AKForeverRecipes' recipe data), and what no profession
-- makes: a quest's arcanum for a helm or legs, the Argent Dawn's mantle for shoulders (the user,
-- 2026-12-21: "missing head/shoulder options for arcanums and argent dawn") - in the sums.
-- (The user, 2026-12-19: "i think enchants should also be considred in the sims"; asked which he meant -
-- the best enchant for each slot, or upgrades compared as if they carried his current one - "Both".)
--
--   1. Enchants.Carry(piece, from): a piece with no enchant of its own, counted as if it carried the one
--      on `from` (the set's pick in that slot). Upgrades.lua weighs every piece of the ladder that way, so
--      a bare piece is not marked down against an enchanted one for the enchant alone.
--
--   2. Enchants.Suggest(view): for every slot of the set, the enchant that adds the most to the role's
--      number, and what it adds over the one that is on.
--
-- What an enchant adds is read from its words by Items.ReadAdds, the same reading as an enchant line on a
-- tooltip. Not weighed, and said so: resistances, skills, speed, threat, and the effects that go off by
-- chance - save two, the usual picks for a melee weapon, counted by Classic's rates (the data's `proc`;
-- WoWSims Forever's item data lists the same two as measured on Forever: once and six times a minute):
--   Crusader      about once a minute: its Strength for the share of a fight it is up, 1 - e^(-15/60) = 22%
--   Fiery Weapon  about six times a minute: 40 damage each = 4 damage a second (hit and resistance left out)
-- Only the role the model weighs in damage a second (melee) counts Fiery Weapon's damage.
--
-- Left out like the gear of a closed raid: an enchant whose recipe lies in one (Upgrades.CLOSED).
local _, ns = ...

local Enchants = {}
ns.Enchants = Enchants
Enchants.stats = { suggests = 0, carried = 0, named = 0 }

local NOTHING = 0.005
local HAND = { [16] = "main", [17] = "off", [18] = "ranged" }

-- which pieces a row's slot fits: [slot] = { [equipLoc] = true }
local FITS = {
    chest = { INVTYPE_CHEST = true, INVTYPE_ROBE = true },
    wrist = { INVTYPE_WRIST = true }, cloak = { INVTYPE_CLOAK = true }, feet = { INVTYPE_FEET = true },
    hands = { INVTYPE_HAND = true }, neck = { INVTYPE_NECK = true }, shield = { INVTYPE_SHIELD = true },
    offhand = { INVTYPE_HOLDABLE = true },
    weapon = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_2HWEAPON = true },
    twohand = { INVTYPE_2HWEAPON = true },
    kit = { INVTYPE_CHEST = true, INVTYPE_ROBE = true, INVTYPE_LEGS = true, INVTYPE_HAND = true, INVTYPE_FEET = true },
    headlegs = { INVTYPE_HEAD = true, INVTYPE_LEGS = true }, -- an arcanum
    shoulder = { INVTYPE_SHOULDER = true }, -- a mantle of the Dawn
}
-- weapons (item class 2) by subclass: a scope goes on bows, guns and crossbows; a counterweight on
-- two-handed axes, maces, polearms and swords
local SCOPED = { [2] = true, [3] = true, [18] = true }
local WEIGHTED = { [1] = true, [5] = true, [6] = true, [8] = true }
local ONE_HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true }

local function takesScope(piece)
    if not piece.ranged then
        return false
    end
    if type(piece.subclassID) == "number" and piece.classID == 2 then
        return SCOPED[piece.subclassID] == true
    end
    return piece.equipLoc == "INVTYPE_RANGED" -- the subclass was not told: a bow's slot
end

function Enchants.Rows()
    return type(ns.EnchantData) == "table" and type(ns.EnchantData.rows) == "table" and ns.EnchantData.rows or {}
end

-- Does a row of the data go on this piece?
function Enchants.Fits(row, piece)
    if type(row) ~= "table" or type(piece) ~= "table" then
        return false
    end
    if row.minItem and (piece.level or 0) < row.minItem then
        return false
    end
    if row.slot == "scope" then
        return takesScope(piece)
    elseif row.slot == "counterweight" then
        return piece.equipLoc == "INVTYPE_2HWEAPON" and (piece.subclassID == nil or piece.classID ~= 2 or WEIGHTED[piece.subclassID] == true)
    end
    local fits = FITS[row.slot or ""]
    return fits ~= nil and fits[piece.equipLoc or ""] == true
end

-- Is it in the game for this character? Not when its recipe lies in a closed raid, nor when only the
-- other faction learns it. side = "A" | "H" | nil.
function Enchants.Open(row, side)
    if row.zone and ns.Upgrades and ns.Upgrades.CLOSED[row.zone] then
        return false
    end
    return not (row.side and side and row.side ~= side)
end

-- What a row adds: { flat, rating, percent, estimate } - nil when the number cannot weigh it.
function Enchants.AddsOf(row)
    if row.read == nil then
        local adds = type(row.adds) == "string" and row.adds ~= "" and ns.Items.ReadAdds(row.adds) or nil
        local proc = row.proc
        if not adds and type(proc) == "table" then
            adds = { flat = {}, rating = {}, percent = {}, estimate = true }
            if proc.stat and proc.amount and proc.seconds then
                -- up for a share of the fight: going off `perMinute` times a minute, each for `seconds`
                adds.flat[proc.stat] = proc.amount * (1 - math.exp(-proc.seconds * (proc.perMinute or 1) / 60))
            elseif proc.damage then
                adds.flat.procDps = proc.damage * (proc.perMinute or 1) / 60
            end
        end
        row.read = adds or false
    end
    return row.read or nil
end

-- the name an enchant has on a tooltip's line: "Enchant Weapon - Crusader" -> "crusader"
local function shortOf(row)
    return string.lower(string.match(row.name or "", " %- (.+)$") or row.name or "")
end

-- An enchant line Items.ReadAdds found no number in ("Crusader", "Fiery Weapon"): what it adds, by the
-- data's rule - nil for any other.
function Enchants.Named(text)
    if ns.IsSecret(text) or type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    lower = string.gsub(lower, "|c%x%x%x%x%x%x%x%x", "")
    lower = string.gsub(lower, "|r", "")
    lower = string.gsub(lower, "^%s*enchanted:%s*", "")
    lower = string.gsub(string.gsub(lower, "^%s+", ""), "%s+$", "")
    for _, row in ipairs(Enchants.Rows()) do
        if shortOf(row) == lower then
            local adds = Enchants.AddsOf(row)
            if adds then
                Enchants.stats.named = Enchants.stats.named + 1
                return adds, row
            end
        end
    end
    return nil
end

-- the words of the enchant on a piece, as its tooltip has them, without "Enchanted:"
function Enchants.WordsOn(piece)
    local lines = {}
    for _, line in ipairs(type(piece) == "table" and type(piece.enchant) == "table" and piece.enchant or {}) do
        lines[#lines + 1] = (string.gsub(tostring(line), "^%s*[Ee]nchanted:%s*", ""))
    end
    return #lines > 0 and table.concat(lines, ", ") or nil
end

-- Would the enchant on `from` go on `to`? The same kind of piece; a one-hander's goes on any melee
-- weapon, a two-hander's only on a two-hander (it may be one of the two-handed enchants).
function Enchants.SameKind(from, to)
    local a, b = from.equipLoc or "", to.equipLoc or ""
    if from.ranged or to.ranged then
        if not (from.ranged and to.ranged) then
            return false
        end
        return (takesScope(from) and takesScope(to)) or (a == b and from.subclassID == to.subclassID)
    end
    if ONE_HAND[a] then
        return ONE_HAND[b] == true or b == "INVTYPE_2HWEAPON"
    end
    if a == "INVTYPE_CHEST" or a == "INVTYPE_ROBE" then
        return b == "INVTYPE_CHEST" or b == "INVTYPE_ROBE"
    end
    return a ~= "" and a == b
end

local function sum(a, b)
    local out = {}
    for key, amount in pairs(type(a) == "table" and a or {}) do
        out[key] = amount
    end
    for key, amount in pairs(type(b) == "table" and b or {}) do
        out[key] = (out[key] or 0) + amount
    end
    return out
end

-- `piece` as if it carried the enchant on `from`: a copy with the enchant's adds on and `carried` = the
-- enchant's words. Nil when `from` has no enchant the number reads, the piece has one of its own, or the
-- enchant would not go on it.
function Enchants.Carry(piece, from)
    if type(piece) ~= "table" or type(from) ~= "table" or piece == from then
        return nil
    end
    local adds = from.enchantAdds
    if type(adds) ~= "table" or piece.enchant or piece.enchantUnread or not Enchants.SameKind(from, piece) then
        return nil
    end
    local copy = {}
    for key, value in pairs(piece) do
        copy[key] = value
    end
    copy.flat, copy.rating = sum(piece.flat, adds.flat), sum(piece.rating, adds.rating)
    copy.enchantPercent = sum(piece.enchantPercent, adds.percent)
    copy.carried = Enchants.WordsOn(from) or "your enchant"
    copy.carriedAdds = adds -- (what it is counted with: the mark of its ladder, and what a better one is measured over)
    Enchants.stats.carried = Enchants.stats.carried + 1
    return copy
end

-- the adds of the enchant a piece is counted with: its own, or the one it was lent (Enchants.Carry)
local function onOf(piece)
    if type(piece.enchantAdds) == "table" then
        return piece.enchantAdds
    end
    return type(piece.carriedAdds) == "table" and piece.carriedAdds or nil
end

-- For every slot of the set: the enchant that adds the most to the role's number.
--   { rows = { { slot, slotName, piece, best (the data's row), words, worth, now (the words of the one that
--              is on), nowWorth, gain, estimate, unread (the one that is on is not weighed) }, ... } - the
--              biggest gain first, only where something adds more than what is on;
--     total (the gains together), kept (slots whose enchant is the best already), bare (slots a weighed
--     enchant fits that have none on), unit }
-- Worked out once for a view (view.enchants).
function Enchants.Suggest(view)
    if type(view) ~= "table" or not view.ready or type(view.addsWorth) ~= "function" then
        return nil
    end
    if view.enchants then
        return view.enchants
    end
    Enchants.stats.suggests = Enchants.stats.suggests + 1
    local faction = ns.Faction()
    local side = faction == "Alliance" and "A" or (faction == "Horde" and "H" or nil)
    local out = { rows = {}, total = 0, kept = 0, bare = 0, unit = view.role and view.role.unit or "" }
    for _, row in ipairs(view.rows or {}) do
        local piece = row.pick and row.pick.piece
        if piece then
            local hand = HAND[row.slot]
            local nowWorth = onOf(piece) and view.addsWorth(onOf(piece), piece, hand) or 0
            local best, bestWorth, fitting = nil, 0, 0
            for _, entry in ipairs(Enchants.Rows()) do
                if Enchants.Fits(entry, piece) and Enchants.Open(entry, side) then
                    local adds = Enchants.AddsOf(entry)
                    if adds then
                        fitting = fitting + 1
                        local worth = view.addsWorth(adds, piece, hand)
                        if worth > bestWorth + 1e-9 then
                            best, bestWorth = entry, worth
                        end
                    end
                end
            end
            local now = Enchants.WordsOn(piece) or (piece.carriedAdds and piece.carried) or nil
            if best and bestWorth - nowWorth > NOTHING then
                out.rows[#out.rows + 1] = {
                    slot = row.slot, slotName = row.slotName, piece = piece, best = best,
                    words = best.adds ~= "" and best.adds or best.says or "", worth = bestWorth,
                    now = now or (piece.enchantUnread and (string.gsub(piece.enchantUnread, "^%s*[Ee]nchanted:%s*", ""))) or nil,
                    nowWorth = nowWorth, gain = bestWorth - nowWorth, estimate = Enchants.AddsOf(best).estimate or nil,
                    unread = piece.enchantUnread and nowWorth == 0 or nil,
                }
                out.total = out.total + (bestWorth - nowWorth)
                if not now and not piece.enchantUnread then
                    out.bare = out.bare + 1
                end
            elseif fitting > 0 and nowWorth > 0 then
                out.kept = out.kept + 1
            end
        end
    end
    table.sort(out.rows, function(a, b)
        if a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return a.slot < b.slot
    end)
    view.enchants = out
    return out
end

-- what an enchant adds, as one string: two enchants that add the same are the same for the ladder
local function keyOf(adds)
    local parts = {}
    for _, group in ipairs({ "flat", "rating", "percent" }) do
        for field, amount in pairs(type(adds[group]) == "table" and adds[group] or {}) do
            if type(amount) == "number" and amount ~= 0 then
                parts[#parts + 1] = group .. "." .. tostring(field) .. "=" .. string.format("%.3f", amount)
            end
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- A slot's enchants as a ladder, like its pieces (the user, 2026-12-20: "i feel like we should see the
-- ladder of dps impact on enchants just like gear"): every enchant of the list that goes on the set's
-- pick in that slot and is in the game, by what it adds over the one that is on.
--   { rows, better, sides, downs, unweighed, nothing, unit, piece, why }
--   rows: the better ones (the biggest gain first), then - with `withLower` - the one that is on (pick),
--   what is worth less (side: the piece with it is within a twentieth of the piece as it is; loses: it
--   is worth less), and last the ones the number cannot weigh (unweighed).
--   a row: { enchant (the data's row; nil for one the list does not know), name, words, how, says,
--            worth, gain, pick, side, loses, unweighed, unread, none, estimate }
--   nothing: how many weighed ones add nothing for this role (left out; `left` names them, for the saved
--   report); why: the reason for no rows.
local SIDE = 0.05
function Enchants.Ladder(view, slotId, withLower)
    local out = { rows = {}, left = {}, better = 0, sides = 0, downs = 0, unweighed = 0, nothing = 0, enchants = true,
        unit = type(view) == "table" and view.role and view.role.unit or "" }
    if type(view) ~= "table" or not view.ready or type(view.addsWorth) ~= "function" then
        out.why = "The set has not been worked out yet."
        return out
    end
    local slotRow
    for _, row in ipairs(view.rows or {}) do
        if row.slot == slotId then
            slotRow = row
        end
    end
    local piece = slotRow and slotRow.pick and slotRow.pick.piece
    if not piece then
        out.why = "Nothing is picked for this slot."
        return out
    end
    out.piece = piece
    local hand = HAND[slotId]
    local faction = ns.Faction()
    local side = faction == "Alliance" and "A" or (faction == "Horde" and "H" or nil)
    local nowWorth = onOf(piece) and view.addsWorth(onOf(piece), piece, hand) or 0
    local nowKey = onOf(piece) and keyOf(onOf(piece)) or nil
    local unreadWords = piece.enchantUnread and (string.gsub(tostring(piece.enchantUnread), "^%s*[Ee]nchanted:%s*", "")) or nil
    local nowWords = Enchants.WordsOn(piece) or (piece.carriedAdds and piece.carried) or unreadWords
    local whole = type(slotRow.pickScore) == "number" and slotRow.pickScore or 0
    local above, below, odd, mark, fitting = {}, {}, {}, nil, 0
    for _, entry in ipairs(Enchants.Rows()) do
        if Enchants.Fits(entry, piece) and Enchants.Open(entry, side) then
            fitting = fitting + 1
            local adds = Enchants.AddsOf(entry)
            local short = string.match(tostring(entry.name), " %- (.+)$") or tostring(entry.name)
            local row = { enchant = entry, name = entry.name, words = entry.adds ~= "" and entry.adds or short, how = entry.how,
                says = entry.says, estimate = adds and adds.estimate or nil }
            if not adds then
                if not mark and unreadWords and not nowKey and string.lower(unreadWords) == string.lower(short) then
                    row.pick, row.unread, row.gain, row.worth = true, true, 0, 0
                    mark = row
                else
                    row.unweighed = true
                    odd[#odd + 1] = row
                end
            else
                row.worth = view.addsWorth(adds, piece, hand)
                row.gain = row.worth - nowWorth
                if not mark and nowKey and keyOf(adds) == nowKey then
                    row.pick, row.gain = true, 0
                    mark = row
                elseif row.worth <= NOTHING then
                    out.nothing = out.nothing + 1
                    out.left[#out.left + 1] = row
                elseif row.gain > NOTHING then
                    above[#above + 1] = row
                else
                    row.side = row.gain >= -SIDE * whole or nil
                    row.loses = row.gain < -NOTHING or nil
                    below[#below + 1] = row
                end
            end
        end
    end
    if fitting == 0 and not nowWords then
        out.why = "No enchant in the list goes on this slot."
        return out
    end
    mark = mark or { name = nowWords or "No enchant", words = nowWords or "No enchant", pick = true, gain = 0, worth = nowWorth,
        none = not nowWords or nil, unread = (piece.enchantUnread and nowWorth == 0) and true or nil }
    local function byGain(a, b)
        if a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return tostring(a.name) < tostring(b.name)
    end
    table.sort(above, byGain)
    table.sort(below, byGain)
    table.sort(odd, function(a, b)
        return tostring(a.name) < tostring(b.name)
    end)
    out.better, out.unweighed = #above, #odd
    for _, row in ipairs(below) do
        if row.side then
            out.sides = out.sides + 1
        else
            out.downs = out.downs + 1
        end
    end
    for _, row in ipairs(above) do
        out.rows[#out.rows + 1] = row
    end
    if withLower then
        out.rows[#out.rows + 1] = mark
        for _, row in ipairs(below) do
            out.rows[#out.rows + 1] = row
        end
        for _, row in ipairs(odd) do
            out.rows[#out.rows + 1] = row
        end
    end
    return out
end

-- What an enchant takes (the user, 2026-12-23: "can we show the materials it takes for enchants?"): the
-- data's row.mats = { { item id, count, name }, ... } - an enchanter's reagents, or what a kit's or a
-- scope's maker needs for one - with what you have of each (Pool.Count: the bags, and the bank as it was
-- last seen). Returns nil where none are named (a quest's arcanum); else the list
-- { id, count, name, bags, bank, have, enough } and { bankKnown, all, item = the kit's own item, itemHave }.
function Enchants.Mats(row)
    if type(row) ~= "table" or type(row.mats) ~= "table" or #row.mats == 0 then
        return nil
    end
    local list, about = {}, { bankKnown = true, all = true, item = row.item }
    for _, mat in ipairs(row.mats) do
        local bags, bank, known = ns.Pool.Count(mat[1])
        about.bankKnown = about.bankKnown and known
        local entry = { id = mat[1], count = mat[2] or 1, name = mat[3] or ("item " .. tostring(mat[1])), bags = bags, bank = bank,
            have = bags + bank }
        entry.enough = entry.have >= entry.count
        about.all = about.all and entry.enough
        list[#list + 1] = entry
    end
    if row.item then
        local bags, bank = ns.Pool.Count(row.item)
        about.itemHave = bags + bank
    end
    return list, about
end

-- The picture of an enchant: the kit's own, the enchant spell's, else the enchanter's mark.
-- row = a ladder's row (row.enchant = the data's row; none for an enchant the list does not know).
Enchants.ICON = "Interface\\Icons\\Trade_Engraving"
function Enchants.Icon(row)
    local entry = type(row) == "table" and row.enchant or nil
    local picture
    if entry and entry.item and type(C_Item) == "table" then
        picture = ns.First(C_Item.GetItemIconByID, entry.item)
    elseif entry and entry.spell and type(C_Spell) == "table" then
        picture = ns.First(C_Spell.GetSpellTexture, entry.spell)
    end
    return (type(picture) == "number" or type(picture) == "string") and picture or Enchants.ICON
end

-- What a slot's enchant square shows (the user, 2026-12-20: "i want the enchatns to be more connected to
-- the slot" - his pick: a small enchant square on each slot):
--   { shown (something of the list goes on the pick, or something is on it), on (the words of the enchant
--     that is on; nil: bare), mark (the ladder's row for it), better (how many of the list beat it),
--     best (the ladder's first row, when one does), piece }
-- Worked out once for a view.
function Enchants.SlotState(view, slotId)
    if type(view) ~= "table" then
        return { shown = false, better = 0 }
    end
    view.enchantStates = view.enchantStates or {}
    local state = view.enchantStates[slotId]
    if state then
        return state
    end
    local ladder = Enchants.Ladder(view, slotId, true)
    state = { shown = ladder.why == nil, better = ladder.better, piece = ladder.piece }
    if state.shown then
        for _, row in ipairs(ladder.rows) do
            if row.pick then
                state.mark = row
            end
        end
        state.on = state.mark and not state.mark.none and state.mark.words or nil
        state.best = ladder.better > 0 and ladder.rows[1] or nil
    end
    view.enchantStates[slotId] = state
    return state
end

-- the ladder's own line under the rows
function Enchants.LadderStatus(list)
    if list.why then
        return list.why
    end
    local parts = {}
    if list.better > 0 then
        parts[#parts + 1] = list.better .. (list.better == 1 and " better enchant" or " better enchants") .. (list.unit ~= "" and (", in " .. list.unit) or "") .. "."
    else
        parts[#parts + 1] = "No enchant in the list beats what is on."
    end
    if list.sides + list.downs > 0 then
        local below = {}
        if list.sides > 0 then
            below[#below + 1] = list.sides .. (list.sides == 1 and " sidegrade" or " sidegrades")
        end
        if list.downs > 0 then
            below[#below + 1] = list.downs .. (list.downs == 1 and " downgrade" or " downgrades")
        end
        parts[#parts + 1] = "Below yours: " .. table.concat(below, ", ") .. "."
    end
    if list.unweighed > 0 then
        parts[#parts + 1] = list.unweighed .. " the number cannot weigh, last."
    end
    if list.nothing > 0 then
        parts[#parts + 1] = list.nothing .. (list.nothing == 1 and " adds" or " add") .. " nothing for this role."
    end
    return table.concat(parts, " ")
end

-- one slot's suggestion out of a view's; nil when nothing beats what is on
function Enchants.ForSlot(view, slotId)
    local found = Enchants.Suggest(view)
    for _, row in ipairs(found and found.rows or {}) do
        if row.slot == slotId then
            return row
        end
    end
    return nil
end

-- for '/ll diag'
function Enchants.Report(view)
    local out = { rows = #Enchants.Rows(), stats = {}, suggested = {} }
    for key, value in pairs(Enchants.stats) do
        out.stats[key] = value
    end
    local found = Enchants.Suggest(view)
    if found then
        out.total, out.kept, out.bare = found.total, found.kept, found.bare
        for index, row in ipairs(found.rows) do
            out.suggested[index] = { slot = row.slotName, piece = row.piece.name, best = row.best.name, words = row.words, gain = row.gain,
                now = row.now, nowWorth = row.nowWorth, unread = row.unread, estimate = row.estimate }
        end
    end
    -- what every enchant of a slot was weighed at, the best first - the ones its ladder leaves out as adding
    -- nothing too (the user, 2026-12-26: "i'm not seeing rapidity as an option for my healing set": this
    -- says whether it was weighed at nothing, or not weighed at all)
    out.weighed = {}
    for _, slotRow in ipairs(type(view) == "table" and view.ready and view.rows or {}) do
        local ladder = Enchants.Ladder(view, slotRow.slot, true)
        local rows = {}
        for _, row in ipairs(ladder.rows) do
            if row.enchant and not row.unweighed and not row.unread then
                rows[#rows + 1] = { name = row.name, words = row.words, worth = row.worth, on = row.pick or nil }
            end
        end
        for _, row in ipairs(ladder.left) do
            rows[#rows + 1] = { name = row.name, words = row.words, worth = row.worth, left = true }
        end
        if #rows > 0 then
            table.sort(rows, function(a, b)
                if a.worth ~= b.worth then
                    return a.worth > b.worth
                end
                return tostring(a.name) < tostring(b.name)
            end)
            local on = ladder.piece and onOf(ladder.piece)
            out.weighed[slotRow.slotName or tostring(slotRow.slot)] = { piece = ladder.piece and ladder.piece.name or nil, rows = rows,
                now = on and view.addsWorth(on, ladder.piece, HAND[slotRow.slot]) or 0 }
        end
    end
    return out
end
