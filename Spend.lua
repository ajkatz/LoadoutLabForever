-- Spend: what your gold buys (the user, 2026-12-28: "can we build a max spend on reagants/upgrade type of
-- feature?"; asked how, his picks: a "Best buys" list for a budget he types - not a cap inside BiS; what
-- counts: enchant materials, bind-on-equip gear, crafted gear's materials, consumables; consumables with a
-- cap of their own, per hour).
--
-- BEST BUYS. With a budget (the Spend chip, '/ll spend 150'), the side panel lists everything gold can get
-- that improves the set shown - a bind-on-equip or crafted piece from a slot's own list of upgrades, a better
-- enchant from a slot's ladder - with its price (Prices.lua: the auction house, or its materials), and
-- marks the buys that together gain the most within the budget. One buy a slot: a new piece, or an enchant
-- on the piece that is there. What you hold of a material is taken off once for everything bought
-- together. The set, the BiS view and the lists themselves stay as they are: nothing is picked by price.
--   * a gain is each buy's own, on the set as it stands: two together can come to a little more or less;
--   * the Sources ticks hold here too; a piece you cannot get yet (a standing, a skill) is not a buy;
--   * an enchant nobody makes of materials (a quest's arcanum, a standing's mantle) is not for gold.
--
-- CONSUMABLES have a cap of their own, by the hour (the Consumables chip, '/ll supplies 20'): what a
-- consumable costs for an hour of fights - its price times how often it is used up in an hour (an hour's
-- elixir once, half an hour's oil twice) - and the row under the gear takes only what fits together, the
-- most gained per gold first. One without a price is left out while a cap stands. Potions and runes are
-- not under the cap: the model drinks them by their cooldown whatever they cost (their price an hour is
-- said, '/ll supplies').
local _, ns = ...

local Spend = { stats = { lists = 0, picks = 0 } }
ns.Spend = Spend

Spend.STEPS = 2000   -- the budget is weighed in this many steps (a price rounds UP to a step: never over)
Spend.UNPRICED = 2   -- a slot's buys without a price that are listed, the best first
Spend.DEEP = 3       -- buys that share what you hold: how many are left aside in turn to find what fits
Spend.SOLVES = 24    -- and how many times the buys are worked out for it at most
Spend.MOST_GOLD = 99999
local NOTHING = 0.0001

------------------------------------------------------------------------
-- The two budgets (kept with the character, in gold)
------------------------------------------------------------------------
local function kept(key)
    local value = type(ns.cdb) == "table" and ns.cdb[key] or nil
    return type(value) == "number" and value > 0 and value or nil
end

local function keep(key, gold, message)
    if type(ns.cdb) ~= "table" then
        return false
    end
    gold = type(gold) == "number" and gold > 0 and math.min(gold, Spend.MOST_GOLD) or nil
    if ns.cdb[key] == gold then
        return false
    end
    ns.cdb[key] = gold
    ns:Fire(message)
    return true
end

-- the budget for one-time buys, in copper; nil: none
function Spend.Budget()
    local gold = kept("spend")
    return gold and math.floor(gold * 10000 + 0.5) or nil
end

-- the two as typed, in gold (a chip's box): "150", "12.5"; "" for none
function Spend.Typed(key)
    local gold = kept(key == "supplies" and "suppliesCap" or "spend")
    return gold and string.format("%.10g", gold) or ""
end

-- gold: a number, or nil for none. True when it changed.
function Spend.SetBudget(gold)
    return keep("spend", gold, "SPEND_CHANGED")
end

-- what consumables may cost an hour, in copper; nil: no cap
function Spend.SuppliesCap()
    local gold = kept("suppliesCap")
    return gold and math.floor(gold * 10000 + 0.5) or nil
end

function Spend.SetSuppliesCap(gold)
    return keep("suppliesCap", gold, "CHOICE_CHANGED") -- (the row under the gear is picked again)
end

------------------------------------------------------------------------
-- Best buys
------------------------------------------------------------------------
-- What a row of a slot's list costs: row.buy = { need, how, cost (alone, what you hold taken off), have
-- (nothing to buy), unknown = { names without a price }, profession }.
local function price(row, id, mats)
    local need, how, unknown, profession = ns.Prices.Way(id, mats)
    local buy = { need = need, how = how, unknown = unknown, profession = profession }
    if need then
        buy.cost = ns.Prices.Cost({ need })
        buy.have = buy.cost ~= nil and buy.cost <= NOTHING or nil
    end
    row.buy = buy
    return buy
end

-- Everything gold could get for the set shown: { rows = { a slot's list row or ladder row, with row.buy,
-- row.slot, row.slotName, row.group }, waiting (pieces the game has not told yet), unsold (enchants that are
-- not made of materials) }.
function Spend.Options(view)
    local out = { rows = {}, waiting = 0, unsold = 0 }
    local last, seen = ns.Upgrades.last, {}
    for _, slot in ipairs(ns.Pool.Slots()) do
        ns.Job.Breathe() -- (a job: a slot's list, then its ladder, are pieces of the sum)
        local list = ns.Upgrades.List(view, slot.id, nil, false)
        out.waiting = out.waiting + (list.waiting or 0)
        for _, row in ipairs(list.rows) do
            local made = row.entry and row.entry.kind == "c"
            if row.piece and not row.own and not row.pick and not row.loses and not row.unweighed and not row.locked
                and (row.gain or 0) > NOTHING and (row.boe or made) then
                local key = tostring(row.entry.id) .. ":" .. tostring(row.bonus or "")
                local had = seen[key]
                if not had then
                    row.slot, row.slotName, row.group = slot.id, slot.name, slot.id
                    -- (a piece that binds when picked up is its maker's: nobody sells it)
                    price(row, row.entry.id)
                    seen[key] = row
                    out.rows[#out.rows + 1] = row
                elseif row.gain > had.gain + NOTHING then -- a ring's other finger, where it is worth more
                    had.gain, had.score, had.parts = row.gain, row.score, row.parts
                    had.slot, had.slotName, had.group = slot.id, slot.name, slot.id
                end
            end
        end
        if ns.Enchants then
            ns.Job.Breathe()
            local ladder = ns.Enchants.Ladder(view, slot.id, false)
            for _, row in ipairs(ladder.rows or {}) do
                local data = row.enchant
                if data and not row.pick and not row.unweighed and (row.gain or 0) > NOTHING then
                    local mats = type(data.mats) == "table" and #data.mats > 0 and data.mats or nil
                    if mats or type(data.item) == "number" then
                        row.slot, row.slotName, row.group = slot.id, slot.name, slot.id
                        price(row, type(data.item) == "number" and data.item or nil, mats)
                        out.rows[#out.rows + 1] = row
                    else
                        out.unsold = out.unsold + 1
                    end
                end
            end
        end
    end
    ns.Upgrades.last = last -- (the slots' own record is the last list a slot asked for, not these)
    return out
end

-- Of a slot's buys, the ones worth showing: none that another of the same slot beats on both gain and
-- price, and of those without a price the best Spend.UNPRICED.
function Spend.Trim(rows)
    local groups, order = {}, {}
    for _, row in ipairs(rows) do
        if not groups[row.group] then
            groups[row.group] = {}
            order[#order + 1] = row.group
        end
        table.insert(groups[row.group], row)
    end
    local out = {}
    for _, group in ipairs(order) do
        local priced, bare = {}, {}
        for _, row in ipairs(groups[group]) do
            table.insert(row.buy.cost and priced or bare, row)
        end
        table.sort(priced, function(a, b)
            if a.buy.cost ~= b.buy.cost then
                return a.buy.cost < b.buy.cost
            end
            return a.gain > b.gain
        end)
        local top = 0
        for _, row in ipairs(priced) do -- (cheapest first: one that gains no more than a cheaper one goes)
            if row.gain > top + NOTHING then
                top = row.gain
                out[#out + 1] = row
            end
        end
        table.sort(bare, function(a, b)
            return a.gain > b.gain
        end)
        for index = 1, math.min(#bare, Spend.UNPRICED) do
            out[#out + 1] = bare[index]
        end
    end
    return out
end

-- The buys that together gain the most within a budget (copper): one a slot at most; row.buy.picked on
-- each. A price counts in steps of the budget, rounded up. What you hold is taken off once for all of them
-- (Prices.Cost): should the buys that share a material then come to more than the budget, the one that
-- gains least per gold goes. -> { rows = the picked, cost, gain, shopping = what is still to buy }.
function Spend.Pick(rows, budget)
    Spend.stats.picks = Spend.stats.picks + 1
    local unit = math.max(1, math.ceil(budget / Spend.STEPS))
    local cap = math.floor(budget / unit)
    local function weight(row)
        return math.ceil(row.buy.cost / unit - 1e-9)
    end
    -- the best buys by each one's own price, one a slot (the budget in steps; `out`: rows left aside)
    local function solve(out)
        local groups, order = {}, {}
        for _, row in ipairs(rows) do
            if row.buy.cost and row.buy.cost <= budget and not out[row] then
                if not groups[row.group] then
                    groups[row.group] = {}
                    order[#order + 1] = row.group
                end
                table.insert(groups[row.group], row)
            end
        end
        local best, took = {}, {}
        for b = 0, cap do
            best[b] = 0
        end
        for g, group in ipairs(order) do
            local after, chosen = {}, {}
            for b = 0, cap do
                local top, pick = best[b], nil
                for index, row in ipairs(groups[group]) do
                    local w = weight(row)
                    if w <= b then
                        local value = best[b - w] + row.gain
                        if value > top + 1e-9 then
                            top, pick = value, index
                        end
                    end
                end
                after[b], chosen[b] = top, pick
            end
            best, took[g] = after, chosen
        end
        local picked, b = {}, cap
        for g = #order, 1, -1 do
            local index = took[g][b]
            if index then
                local row = groups[order[g]][index]
                table.insert(picked, 1, row)
                b = b - weight(row)
            end
        end
        return picked
    end
    -- Together the buys can come to more than their own prices say: two of them counted the same materials
    -- you hold. Then one of them is left aside and the rest worked out again - each of them in turn, a few
    -- steps deep (Spend.DEEP, Spend.SOLVES sums at most; past that only the one that gains least per gold) -
    -- and the best answer that fits is kept.
    local found, solves = nil, 0
    local function consider(out, depth)
        solves = solves + 1
        local picked = solve(out)
        local needs, gain = {}, 0
        for _, row in ipairs(picked) do
            needs[#needs + 1] = row.buy.need
            gain = gain + row.gain
        end
        local cost, shopping = ns.Prices.Cost(needs)
        if not cost or cost <= budget + NOTHING then
            if not found or gain > found.gain + NOTHING then
                found = { rows = picked, cost = cost or 0, gain = gain, shopping = shopping or {} }
            end
            return
        end
        local order = {}
        for _, row in ipairs(picked) do
            order[#order + 1] = row
        end
        local function rate(row) -- (what costs nothing by itself goes last: it is not what made the sum too dear)
            return row.buy.cost > NOTHING and row.gain / row.buy.cost or math.huge
        end
        table.sort(order, function(x, y)
            if rate(x) ~= rate(y) then
                return rate(x) < rate(y)
            end
            return x.gain < y.gain
        end)
        for index, row in ipairs(order) do
            if index == 1 or (depth < Spend.DEEP and solves < Spend.SOLVES) then
                local wider = {}
                for each in pairs(out) do
                    wider[each] = true
                end
                wider[row] = true
                consider(wider, depth + 1)
            end
        end
    end
    consider({}, 0)
    found = found or { rows = {}, cost = 0, gain = 0, shopping = {} }
    for _, row in ipairs(rows) do
        row.buy.picked = nil
    end
    for _, row in ipairs(found.rows) do
        row.buy.picked = true
    end
    found.solves = solves
    return found
end

-- The list the panel shows: { buys = true, rows, budget, cost, gain, picked, waiting, unsold, source,
-- unit, why }. The picked first (the most gained first), then what else fits the budget by itself (the
-- most gained per gold first), then what is over it, then what has no price.
function Spend.List(view)
    Spend.stats.lists = Spend.stats.lists + 1
    ns.Prices.Forget()
    local out = { buys = true, rows = {}, budget = Spend.Budget(), cost = 0, gain = 0, picked = 0, waiting = 0, unsold = 0,
        source = ns.Prices.Source(), unit = type(view) == "table" and view.role and view.role.unit or "" }
    Spend.last = out
    if type(view) ~= "table" or not view.ready or type(view.worth) ~= "function" then
        out.why = "The set has not been worked out yet."
        return out
    end
    if not out.source then
        out.why = ns.Prices.NO_SOURCE
        return out
    end
    local options = Spend.Options(view)
    out.waiting, out.unsold = options.waiting, options.unsold
    local rows = Spend.Trim(options.rows)
    if out.budget then
        local pick = Spend.Pick(rows, out.budget)
        out.cost, out.gain, out.picked, out.shopping = pick.cost, pick.gain, #pick.rows, pick.shopping
    end
    for index, row in ipairs(rows) do
        local buy = row.buy
        row.order = index
        buy.over = out.budget ~= nil and buy.cost ~= nil and buy.cost > out.budget + NOTHING or nil
        buy.rate = buy.cost and buy.cost > NOTHING and row.gain / (buy.cost / 10000) or nil
        buy.rank = buy.picked and 1 or (not buy.cost and 4 or (buy.over and 3 or 2))
        out.rows[#out.rows + 1] = row
    end
    table.sort(out.rows, function(a, b)
        if a.buy.rank ~= b.buy.rank then
            return a.buy.rank < b.buy.rank
        end
        if a.buy.rank == 2 and (a.buy.rate or math.huge) ~= (b.buy.rate or math.huge) then
            return (a.buy.rate or math.huge) > (b.buy.rate or math.huge) -- (what you hold the materials of: first)
        end
        if a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return a.order < b.order
    end)
    return out
end

-- gain per gold, as it is said: "166", "30.6", "2.94"
function Spend.Rate(rate)
    if rate >= 100 then
        return string.format("%.0f", rate)
    elseif rate >= 10 then
        return string.format("%.1f", rate)
    end
    return string.format("%.2f", rate)
end

-- What a buy's second line says of its price (plain words; the panel colours them):
-- "52g, materials", "9g, auction", "free: you have the materials", "310g, over your budget",
-- "no price: Essence of Air".
function Spend.PriceWords(row)
    local buy = type(row) == "table" and row.buy or nil
    if not buy then
        return ""
    end
    if not buy.cost then
        local names = buy.unknown and #buy.unknown > 0 and table.concat(buy.unknown, ", ", 1, math.min(2, #buy.unknown)) or nil
        if names and #buy.unknown > 2 then
            names = names .. " +" .. (#buy.unknown - 2)
        end
        return "no price" .. (names and (": " .. names) or (row.piece and ": nobody lists it" or ""))
    end
    if buy.have then
        return "free: you have " .. (buy.how == "auction" and "it" or "the materials")
    end
    local words = ns.Prices.Gold(buy.cost) .. ", " .. (buy.how == "auction" and "auction" or "materials")
    if row.bonus and buy.how == "auction" then
        words = words .. " (any suffix)" -- the price addon knows the piece, not which "of the ..." it is
    end
    if buy.over then
        return words .. ", over your budget"
    end
    return words
end

-- The line under the list.
function Spend.Status(list)
    if list.why then
        return list.why
    end
    local unit = list.unit ~= "" and (" " .. list.unit) or ""
    local words
    if #list.rows == 0 then
        words = "Nothing gold can get would improve this set."
    elseif not list.budget then
        words = #list.rows .. " to buy. Type a budget on the Spend chip to have the best of them marked."
    elseif list.picked == 0 then
        words = "Nothing fits " .. ns.Prices.Gold(list.budget) .. "."
    else
        words = "Marked: +" .. ns.Window.Number(list.gain) .. unit .. " for " .. ns.Prices.Gold(list.cost) .. " of "
            .. ns.Prices.Gold(list.budget) .. " (each gain counted alone)."
    end
    if list.waiting > 0 then
        words = words .. " Reading " .. list.waiting .. " more pieces."
    end
    return words .. " Prices: " .. tostring(ns.Prices.SOURCES[list.source] or "?") .. "."
end

-- for chat ('/ll spend'): the marked buys - or, without a budget, the best ten by gain per gold
function Spend.Lines(list)
    local lines = { Spend.Status(list) }
    local count = 0
    for _, row in ipairs(list.rows) do
        if (list.budget and row.buy.picked) or (not list.budget and count < 10) then
            count = count + 1
            local name = row.piece and tostring(row.piece.name) or tostring(row.name)
            lines[#lines + 1] = "  +" .. ns.Window.Number(row.gain) .. "  " .. name .. " (" .. tostring(row.slotName) .. "): " .. Spend.PriceWords(row)
        end
    end
    for _, item in ipairs(list.budget and list.shopping or {}) do
        local id = item.id
        local name = ns.Prices.Name(id) or (type(C_Item) == "table" and type(C_Item.GetItemNameByID) == "function"
            and ns.ReadableString(ns.First(C_Item.GetItemNameByID, id))) or ("item " .. tostring(id))
        lines[#lines + 1] = "    buy " .. (math.ceil(item.count - NOTHING)) .. "x " .. tostring(name) .. ": " .. ns.Prices.Gold(item.cost)
    end
    return lines
end

------------------------------------------------------------------------
-- Consumables by the hour
------------------------------------------------------------------------
Spend.WEAPON_MINUTES = 30 -- an oil or a stone whose length the reading did not keep

-- How often a consumable is used up in an hour of fights: 60 over the minutes it lasts.
function Spend.UsesAnHour(parsed)
    local minutes = type(parsed) == "table" and tonumber(parsed.minutes) or nil
    if not minutes or minutes <= 0 then
        minutes = type(parsed) == "table" and parsed.kind == "weapon" and Spend.WEAPON_MINUTES or 60
    end
    return 60 / minutes
end

-- What a consumable costs an hour, in copper: one of it (the auction house, or its materials) times how
-- often it is used up. nil where it has no price.
function Spend.AnHour(id, parsed)
    local one = ns.Prices.Unit(id)
    if not one then
        return nil
    end
    return one * Spend.UsesAnHour(parsed), one
end

-- Consumes.Pick's candidates under the cap: choose(candidates) -> the picks as the kinds allow (Consumes.
-- Choose). While the picks that are not on you already cost more an hour than the cap, the one that gains
-- least per gold is left out and the rest chosen again (a cheaper one of its kind can step in). One with no
-- price is left out from the start. Each candidate gets .anHour. -> picks, { cap, anHour (the picks'),
-- left = { names left out for the cap }, unpriced = { names } }; with no cap: the picks priced, nothing left out.
function Spend.Supplies(candidates, choose)
    ns.Prices.Forget()
    local cap = Spend.SuppliesCap()
    local about = { cap = cap, anHour = 0, left = {}, unpriced = {}, source = ns.Prices.Source() }
    if not cap or not about.source then
        -- no cap (or nobody to ask): the picks as ever - priced, where there is a price, for what they say
        local picks = choose(candidates)
        for _, pick in ipairs(picks) do
            if about.source then
                pick.anHour, pick.each = Spend.AnHour(pick.id, pick.parsed)
            end
            if not pick.on and pick.anHour then
                about.anHour = about.anHour + pick.anHour
            end
        end
        return picks, about
    end
    local pool = {}
    for _, candidate in ipairs(candidates) do
        candidate.anHour, candidate.each = Spend.AnHour(candidate.id, candidate.parsed)
        if not candidate.anHour and not candidate.on then
            if candidate.gain > NOTHING then
                about.unpriced[#about.unpriced + 1] = candidate.name
            end
        else
            pool[#pool + 1] = candidate
        end
    end
    local picks
    while true do
        picks = choose(pool)
        local sum, worst = 0, nil
        for _, pick in ipairs(picks) do
            if not pick.on and pick.anHour then
                sum = sum + pick.anHour
                if pick.anHour > NOTHING and (not worst or pick.gain / pick.anHour < worst.gain / worst.anHour) then
                    worst = pick
                end
            end
        end
        about.anHour = sum
        if sum <= cap + NOTHING or not worst then
            break
        end
        about.left[#about.left + 1] = worst.name
        local fewer = {}
        for _, candidate in ipairs(pool) do
            if candidate ~= worst then
                fewer[#fewer + 1] = candidate
            end
        end
        pool = fewer
    end
    return picks, about
end

-- for chat ('/ll supplies'): each consumable of the row with what it costs an hour, and the sum
function Spend.SupplyLines(consumes)
    local about = type(consumes) == "table" and consumes.spend or nil
    if not about then
        return { "No consumables are picked for this set." }
    end
    if not about.source then
        return { ns.Prices.NO_SOURCE }
    end
    local lines = {}
    for _, pick in ipairs(consumes.picks or {}) do
        local words
        if pick.supply or pick.kind == "potion" or pick.kind == "rune" or pick.kind == "healing" then
            local one = ns.Prices.Unit(pick.id)
            words = one and (ns.Prices.Gold(one) .. " each, not under the cap") or "no price"
        elseif pick.on then
            words = "on you already"
        elseif pick.anHour then
            words = ns.Prices.Gold(pick.anHour) .. " an hour (" .. ns.Prices.Gold(pick.each) .. " each)"
        else
            words = "no price"
        end
        lines[#lines + 1] = "  " .. tostring(pick.name) .. ": " .. words
    end
    table.insert(lines, 1, "Consumables: " .. ns.Prices.Gold(about.anHour) .. " an hour"
        .. (about.cap and (" of " .. ns.Prices.Gold(about.cap)) or " (no cap: '/ll supplies <gold an hour>')")
        .. ". Prices: " .. tostring(ns.Prices.SOURCES[about.source]) .. ".")
    if #about.left > 0 then
        lines[#lines + 1] = "  Left out for the cap: " .. table.concat(about.left, ", ") .. "."
    end
    if #about.unpriced > 0 then
        lines[#lines + 1] = "  Left out, no price: " .. table.concat(about.unpriced, ", ") .. "."
    end
    return lines
end

-- for '/ll diag'
function Spend.Report(view)
    local out = { budget = kept("spend"), suppliesCap = kept("suppliesCap"), prices = ns.Prices.Report(), stats = {} }
    for key, value in pairs(Spend.stats) do
        out.stats[key] = value
    end
    local last = Spend.last
    if type(last) == "table" then
        out.list = { rows = #last.rows, picked = last.picked, cost = last.cost, gain = last.gain, waiting = last.waiting,
            unsold = last.unsold, why = last.why, buys = {} }
        for index, row in ipairs(last.rows) do
            if index > 25 then
                break
            end
            out.list.buys[index] = { name = row.piece and row.piece.name or row.name, slot = row.slot, gain = row.gain,
                cost = row.buy.cost, how = row.buy.how, picked = row.buy.picked, over = row.buy.over, unknown = row.buy.unknown }
        end
    end
    local consumes = type(view) == "table" and view.consumes or nil
    if type(consumes) == "table" and type(consumes.spend) == "table" then
        out.supplies = { anHour = consumes.spend.anHour, cap = consumes.spend.cap, left = consumes.spend.left,
            unpriced = consumes.spend.unpriced }
    end
    return out
end
