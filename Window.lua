-- Window: '/ll' - your gear slots, laid out as on the character sheet (the user, 2026-12-12: "show the
-- actual slots instead of text rows"; 2026-12-13: "arrange the gear more in the orientation of the
-- character screen"): every slot where the sheet has it - eight down the left with the shirt and the
-- tabard in their places (not gear: shown faded, left alone), eight down the right, the three weapons
-- side by side in the middle of the bottom. In every slot the piece picked for it; a slot that changes has
-- a green edge, the piece's name and what it gains beside it; a slot that stays is dimmed. Above them the
-- target's row and the chips of what you set; under them a tab a role, the consumables, and two buttons:
-- Report and Equip. Nothing stands under those.
--
-- The window is a frame of its own; nothing of Blizzard's is touched. It works the set out again only
-- while it is open, and at most once a frame: a change of gear, of talents, of place or of a choice
-- marks it stale and the next frame draws it afresh.
local _, ns = ...

local Window = {}
ns.Window = Window
Window.stats = { draws = 0, opens = 0, causes = {} }
Window.asked = true -- a choice of yours since the set shown was worked out: what is shown is not what was asked for (the veil)
Window.waiting = false -- the window opened on what it last showed and works nothing out until you ask (Window.Opened)

local WIDTH, PAD = 590, 12
local ICON, STEP = 36, 42
local TOP = -PAD - 106                         -- where the slots begin: under the target's row and two lines of chips
local SIDE_ROWS = 8                            -- a column, as on the character sheet
local TEXT_W = WIDTH / 2 - PAD - ICON - 14     -- the words beside a slot of a column
local HAND_GAP = 6                             -- between two weapon slots
local HANDS_W = 3 * ICON + 2 * HAND_GAP        -- the three weapon slots, side by side
local HANDS_X = (WIDTH - HANDS_W) / 2          -- where the first of them begins: they sit in the middle
local HANDS_Y = TOP - SIDE_ROWS * STEP - 6
local HAND_TEXT_W = HANDS_X - PAD - 6          -- the words beside the main hand (to its left) and the ranged slot (to its right)
local UNDER_H = 30                             -- the off hand's words: under it
local BELOW_Y = HANDS_Y - ICON - UNDER_H - 6   -- a hunter's ammo and quiver: a line of their own under the weapons
local CONSUME, CONSUMES_MOST, CONSUME_H = 22, 9, 28 -- the strip of consumables: a picture's size, how many, its height
local BACKDROP = {
    bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local GREY, GREEN, RED, GOLD = "|cff808080", "|cff40e060", "|cffff6060", "|cffffd100"
local BLUE = "|cff99ccff" -- a BiS set's enchants
local INFINITY = "\226\136\158" -- the sign for "no limit" (the Swaps chip)
local BUTTONS_W = 100 + 6 + 64 + 6 + 70 + 8    -- Equip, Report and Rotation, at the right of the consumables' row
local STAT_LINE, STAT_LINES, SET_LINES = 13, 2, 2 -- the block under the gear: the set's stats, then its set bonuses
local STATS_H = (STAT_LINES + SET_LINES) * STAT_LINE + 6
local ENCHANT_SQUARE = 15                      -- a slot's enchant square, on the corner of its picture

local frame, slots, others, w = nil, {}, {}, {}
Window.w = w
local view

local function number(value)
    if math.abs(value) >= 100 then
        return string.format("%d", math.floor(value + 0.5))
    end
    return (string.gsub(string.gsub(string.format("%.1f", value), "0+$", ""), "%.$", ""))
end
Window.Number = number

local function coloured(piece)
    local colors = _G.ITEM_QUALITY_COLORS
    local color = type(colors) == "table" and colors[piece.quality or 1] or nil
    local hex = type(color) == "table" and type(color.hex) == "string" and color.hex or "|cffffffff"
    return hex .. tostring(piece.name) .. "|r"
end

------------------------------------------------------------------------
-- THE BLOCK UNDER THE GEAR (the user, 2026-12-24: "can we display set bonuses earned, stats - like in
-- osrs"; his pick: a compact block under the gear). The set's stats that matter for the tab, each with its
-- change from what you wear now, on two lines; under them every set the gear holds pieces of, with the
-- bonuses that are on. Plain strings: the tests read these.
------------------------------------------------------------------------
-- a tab's stats: { the model's field, the word, "%" for a per cent, only where the model weighs this output };
-- "spell": the school you have most of - of the schools the tab casts, where the model says which
-- (the user, 2026-12-28: "the output for enh shaman heavily depends on spell power but that is not a stat
-- elected to be shown": a melee tab says its spell damage wherever a point of it moves the number)
local STAT_ROWS = {
    melee = { { "ap", "AP" }, { "spell", "Spell dmg", nil, "spellDamage" }, { "crit", "Crit", "%" }, { "spellCrit", "Spell crit", "%", "spellCrit" },
        { "hit", "Hit", "%" }, { "spellHit", "Spell hit", "%", "spellHit" }, { "expertise", "Expertise", "%" }, { "haste", "Haste", "%" },
        { "manaMax", "Mana" }, { "mp5Casting", "mp5" }, { "health", "Health" } },
    ranged = { { "rap", "Ranged AP" }, { "rangedCrit", "Crit", "%" }, { "rangedHit", "Hit", "%" }, { "rangedHaste", "Haste", "%" },
        { "manaMax", "Mana" }, { "mp5Casting", "mp5" }, { "health", "Health" } },
    weave = { { "rap", "Ranged AP" }, { "rangedCrit", "Crit", "%" }, { "rangedHit", "Hit", "%" }, { "ap", "AP" }, { "crit", "Melee crit", "%" },
        { "manaMax", "Mana" }, { "health", "Health" } },
    caster = { { "spell", "Spell dmg" }, { "spellCrit", "Crit", "%" }, { "spellHit", "Hit", "%" }, { "manaMax", "Mana" },
        { "mp5Casting", "mp5 casting" }, { "mp5Idle", "mp5 resting" }, { "health", "Health" } },
    healer = { { "healing", "Healing" }, { "spellCrit", "Crit", "%" }, { "manaMax", "Mana" }, { "mp5Casting", "mp5 casting" },
        { "mp5Idle", "mp5 resting" }, { "health", "Health" } },
}
-- 1214 -> "1,214"
local function thousands(value)
    local whole = string.format("%d", math.floor(math.abs(value) + 0.5))
    local out = string.gsub(string.reverse(string.gsub(string.reverse(whole), "(%d%d%d)", "%1,")), "^,", "")
    return (value < -0.5 and "-" or "") .. out
end
local function statOf(state, field, weights)
    if field == "spell" then
        -- the schools the tab casts (the model weighs each on its own: "natureDamage"); all of them where it names none
        local cast
        for output, school in pairs(type(weights) == "table" and ns.Model.SCHOOL_OF or {}) do
            if (weights[output] or 0) > 0 then
                cast = cast or {}
                cast[school] = true
            end
        end
        local most = 0
        for school, amount in pairs(type(state.spellPower) == "table" and state.spellPower or {}) do
            if not cast or cast[school] then
                most = math.max(most, type(amount) == "number" and amount or 0)
            end
        end
        return most
    end
    return type(state[field]) == "number" and state[field] or 0
end
local MANA_ROWS = { manaMax = true, mp5Casting = true, mp5Idle = true }
-- one stat in words: "Crit 24.1% (+1.2)" - the change green where it is for the better (fewer: less is better)
local function statWord(label, was, is, percent, fewer)
    local value = percent and (string.format("%.1f", is) .. "%") or thousands(is)
    local change = is - was
    local words = GREY .. label .. "|r " .. value
    if math.abs(change) >= (percent and 0.05 or 0.5) then
        local amount = percent and string.format("%.1f", math.abs(change)) or thousands(math.abs(change))
        local better = (change > 0) ~= (fewer == true)
        words = words .. " " .. (better and GREEN or RED) .. (change > 0 and "(+" or "(-") .. amount .. ")|r"
    end
    return words
end
-- onto the lines by their length, not their count, so that no line is far longer than another (a line
-- that is too long is cut): a line is closed once it holds its share of the letters
local function onLines(said)
    local lengths, total = {}, 0
    for index, words in ipairs(said) do
        lengths[index] = #(string.gsub(string.gsub(words, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")) + 3
        total = total + lengths[index]
    end
    local lines, line, held = {}, 1, 0
    for index, words in ipairs(said) do
        if line < STAT_LINES and lines[line] and held + lengths[index] / 2 > total * line / STAT_LINES then
            line = line + 1
        end
        lines[line] = (lines[line] and (lines[line] .. "   ") or "") .. words
        held = held + lengths[index]
    end
    return lines
end

-- A TANK'S STATS (the user, 2026-12-29: "tank stats are weird i'm not seeing the stuff i'd expect to see like
-- health armor, reduction, crit chance, block chance, crush chance"). A tank's tab has no damage model - the
-- block showed nothing of what its set is measured by. Its numbers are the tank's own (health, armor) and the
-- attack table's against the fight's enemy (Model.TankTable): the share armor stops, and of a hundred swings
-- how many are dodged, parried, blocked - and how many land as a crit or as a crushing blow.
-- { "state" (the tank) | "table" (the attack table), field, the word, "%", fewer is better, said even at 0, times }
local TANK_ROWS = {
    { "state", "health", "Health" }, { "state", "armor", "Armor" }, { "table", "armor", "Reduction", "%", false, false, 100 },
    { "table", "dodge", "Dodge", "%" }, { "table", "parry", "Parry", "%" }, { "table", "block", "Block", "%" },
    { "table", "crit", "Crit taken", "%", true, true }, { "table", "crush", "Crush taken", "%", true, true },
}
function Window.TankStatWords(tank)
    local now = { state = tank.start, table = tank.nowTable }
    local set = { state = tank.state, table = tank.table }
    if type(now.state) ~= "table" or type(now.table) ~= "table" or type(set.state) ~= "table" or type(set.table) ~= "table" then
        return {}
    end
    local said = {}
    for _, row in ipairs(TANK_ROWS) do
        local times = row[7] or 1
        local was, is = statOf(now[row[1]], row[2]) * times, statOf(set[row[1]], row[2]) * times
        if row[6] or math.abs(was) > 0.005 or math.abs(is) > 0.005 then
            said[#said + 1] = statWord(row[3], was, is, row[4] == "%", row[5])
        end
    end
    return onLines(said)
end

-- { line, line }: at most STAT_LINES of them; {} where the tab has neither a model nor a tank's table
function Window.StatWords(current)
    if type(current) == "table" and type(current.tank) == "table" then
        return Window.TankStatWords(current.tank)
    end
    local model = type(current) == "table" and current.model or nil
    local now, set = model and model.state, model and model.setState
    if type(now) ~= "table" or type(set) ~= "table" then
        return {}
    end
    local style = ns.Worth.STYLES[current.roleKey or ""]
    local rows = STAT_ROWS[style and style.base or current.roleKey or ""]
    if not rows then
        return {}
    end
    local said = {}
    local weights = type(model.weights) == "table" and model.weights or {}
    local noMana = set.power == "energy" or set.power == "rage"
    for _, row in ipairs(rows) do
        local was, is = statOf(now, row[1], weights), statOf(set, row[1], weights)
        local counts = not row[4] or (weights[row[4]] or 0) > 0
        if noMana and MANA_ROWS[row[1]] then
            counts = false -- (energy or rage: Intellect on the gear makes no mana)
        end
        if counts and (math.abs(was) > 0.005 or math.abs(is) > 0.005) then
            said[#said + 1] = statWord(row[2], was, is, row[3] == "%")
        end
    end
    return onLines(said)
end

-- how many pieces of a set are in the set shown, in words: "4 of 8 pieces", "1 of 5 pieces", "2 pieces" where
-- nothing says how many the set has
function Window.SetCount(set)
    local count = set.count or 0
    if type(set.total) == "number" and set.total >= count then
        return count .. " of " .. set.total .. " pieces"
    end
    return count .. (count == 1 and " piece" or " pieces")
end

-- The sets the picked gear holds pieces of, one after the other; "" with none (the user, 2026-12-28: "the
-- legibility of set bonuses and stuff - seeing 2/0 set bonus (what does that mean) and 1/1 for a set of 5"):
--   "Battlegear of Might, 3 of 8 pieces: +40 Attack Power (next bonus at 4)"
--   "Defias Enforcer's Garb, 1 of 5 pieces: no bonus yet (first at 2)"
function Window.SetWords(current)
    local said = {}
    for _, set in ipairs(type(current) == "table" and current.sets or {}) do
        if (set.count or 0) > 0 then
            local on, next
            for _, bonus in ipairs(set.bonuses) do
                if bonus.on then
                    on = (on and (on .. " + ") or "") .. (string.gsub(tostring(bonus.text), "%.%s*$", ""))
                elseif not next or bonus.need < next then
                    next = bonus.need
                end
            end
            said[#said + 1] = GOLD .. set.name .. "|r, " .. Window.SetCount(set) .. ": "
                .. (on and (GREEN .. on .. "|r") or (GREY .. "no bonus yet|r"))
                .. (next and (GREY .. " (" .. (on and "next bonus" or "first") .. " at " .. next .. ")|r") or "")
        end
    end
    return table.concat(said, "   ")
end

------------------------------------------------------------------------
-- What a row says (plain strings: the tests read these)
------------------------------------------------------------------------
-- Where a piece to get is to be had, short enough for a slot's line: a boss and its place for a dungeon or
-- raid ("Sonya Darkhallow, Barrow Deeps" - the chest it lies in and a place's "The" left to the tooltip),
-- anything else with its kind ("Quest: The Lost Tablets"). bis = a BiS candidate's { tag, words }.
function Window.ShortSource(bis)
    if type(bis) ~= "table" or type(bis.tag) ~= "string" then
        return nil
    end
    local words = type(bis.words) == "string" and bis.words or ""
    if words == "" then
        return bis.tag
    end
    if bis.tag == "Dungeon" or bis.tag == "Raid" then
        words = string.gsub(string.gsub(words, " %b()", ""), ", The ", ", ")
        return (string.gsub(words, "^The ", ""))
    end
    return bis.tag .. ": " .. words
end

-- item, gain, note - for one row of the view. The note is the slot's line: a BiS piece's source short and
-- first, and no enchant (its square on the picture has it) - the user, 2026-12-27: "in BIS view it is hard
-- to see the source - it gets cut off a lot". whole: the note as the tooltip says it - the enchant, the
-- source in full.
function Window.RowText(row, whole)
    local item, gain, notes = GREY .. "-|r", "", {}
    if row.comesOff then
        item = GREY .. "comes off (a two-hander is picked)|r"
    elseif row.pick and row.changed then
        item = coloured(row.pick.piece)
        gain = (row.gain >= 0 and (GREEN .. "+") or RED) .. number(row.gain) .. "|r"
    elseif row.pick then
        item = GREY .. tostring(row.pick.piece.name) .. "|r"
    end
    -- THE BANK, said first and in gold (the user, 2026-12-28: "can it be sure to show if something is in the
    -- bank when selected"): the set's piece lies in your bank - as the bank was when you last stood at it.
    -- (Mine uses the bank's pieces with the bank closed too, his pick; Equip leaves them until it is open.)
    if row.pick and row.pick.source == "bank" then
        notes[#notes + 1] = GOLD .. "in your bank|r" .. GREY
    elseif row.bank then -- ("With me": the bank is out of the set, and has something better for this slot)
        notes[#notes + 1] = GOLD .. "in the bank: " .. tostring(row.bank.name) .. " (+" .. number(row.bank.gain) .. ")|r" .. GREY
    end
    -- A PIN (Loadout: "always wear this"): said in gold, so that a piece the number would not pick explains itself
    if row.pinned then
        notes[#notes + 1] = GOLD .. (row.pinPlace and "pinned for its place" or "pinned") .. "|r" .. GREY
    elseif row.pinMissing then
        notes[#notes + 1] = GOLD .. "your pinned piece is not among your gear|r" .. GREY
    end
    if row.bisEnchant and whole then -- (BiS: the best enchant for the piece)
        notes[#notes + 1] = BLUE .. "enchant: " .. tostring(row.bisEnchant.words ~= "" and row.bisEnchant.words or row.bisEnchant.name) .. "|r" .. GREY
    end
    local note = row.note
    local short = not whole and row.pick and Window.ShortSource(row.pick.bis) or nil
    if short then
        -- the note's own first words are the source in full (Loadout's noteOf): the short one stands for them
        local bis = row.pick.bis
        local full = "get: " .. bis.tag .. ((bis.words or "") ~= "" and (": " .. bis.words) or "")
        if type(note) == "string" and string.sub(note, 1, #full) == full then
            note = string.gsub(string.sub(note, #full + 1), "^; ", "")
            note = note ~= "" and note or nil
        end
        notes[#notes + 1] = short
    end
    if note then
        notes[#notes + 1] = note
    end
    if row.yours then -- (BiS: a pick that is yours already)
        notes[#notes + 1] = "yours"
    end
    -- a whole raid: what a boss has here in place of the set's piece
    for _, swap in ipairs(row.swaps or {}) do
        notes[#notes + 1] = "swap for " .. Window.Names(swap.names) .. ": " .. (swap.to and tostring(swap.to.piece.name) or "nothing")
            .. (swap.to and swap.to.source == "bank" and " (in your bank)" or "")
    end
    return item, gain, table.concat(notes, "; ")
end

-- some names in a row: all of up to three, else the first two and how many more
function Window.Names(names)
    if #names <= 3 then
        return table.concat(names, ", ")
    end
    return names[1] .. ", " .. names[2] .. " +" .. (#names - 2)
end

-- a whole raid: the line of each boss ('/ll raid'), and what a boss goes without
function Window.ShortWords(name, need, never)
    local what = ns.Loadout.NEED_NAMES[need.kind] or tostring(need.kind)
    return (name and (name .. ": ") or "") .. what .. " " .. number(need.have) .. " - " .. number(need.want)
        .. (never and " cannot be reached with what you have." or " is not reached with the swaps you carry.")
end

function Window.RaidLines(raid)
    local lines = { raid.name .. ", the whole " .. (raid.kind or "raid") .. ": " .. GOLD .. number(raid.number) .. "|r " .. tostring(raid.unit) .. " over its " .. #raid.bosses
        .. " bosses (" .. number(raid.now) .. " as you stand, " .. number(raid.ideal) .. " with every boss in its own best set). "
        .. (raid.typed and (raid.used .. " of " .. raid.budget .. (raid.budget == 1 and " swap" or " swaps") .. " carried: '/ll swaps <number>'.")
            or (raid.used .. (raid.used == 1 and " swap" or " swaps") .. " carried (no limit: '/ll swaps <number>' sets one).")) }
    for _, boss in ipairs(raid.bosses) do
        local line = boss.name .. ", " .. Window.Minutes(boss.fight) .. ": " .. number(boss.number) .. " " .. tostring(raid.unit)
        for _, swap in ipairs(boss.swaps) do
            line = line .. " - swap " .. (ns.Pool.SLOT_NAMES[swap.slot] or "?") .. ": " .. (swap.to and tostring(swap.to.piece.name) or "nothing")
        end
        for _, need in ipairs(boss.needs) do
            if need.short then
                line = line .. " - " .. RED .. (ns.Loadout.NEED_NAMES[need.kind] or tostring(need.kind)) .. " " .. number(need.have) .. " - "
                    .. number(need.want) .. " not reached|r"
            end
        end
        lines[#lines + 1] = line
    end
    return lines
end

-- beside the consumables: what the set does with them all on
function Window.ConsumeNote(current)
    local consumes, model = current.consumes, current.model
    if not consumes or not model then
        return ""
    end
    if #consumes.picks == 0 then
        return consumes.waiting > 0 and ("asking the game about " .. consumes.waiting .. " consumables...") or "no consumable adds to this"
    end
    local words
    if model.survival then
        words = GREEN .. "+" .. number(consumes.measureGain * 100) .. "%|r " .. Window.SurvivalWords(model.survival.power)
    else
        words = number(consumes.total) .. " " .. model.unit .. " (" .. GREEN .. "+" .. number(consumes.total - consumes.base) .. "|r)"
    end
    return words .. (consumes.waiting > 0 and (GREY .. "  (asking about " .. consumes.waiting .. " more)|r") or "")
end

-- one consumable of the strip: the item, what it adds, whether you carry it, where it comes from
-- what a consumable of the row costs, in words: "About 4g 20s an hour (2g 10s each)."; nil without a price
function Window.ConsumePrice(pick)
    if type(pick) ~= "table" or not ns.Prices or not pick.anHour or pick.on or pick.supply then
        return nil
    end
    return "About " .. ns.Prices.Gold(pick.anHour) .. " an hour (" .. ns.Prices.Gold(pick.each) .. " each)."
end

-- THE CARRY BAR (against a player): Consumes.Carry's rows on the bar under the window; hidden against
-- anything else, and where there is nothing to carry
function Window.DrawCarry(current)
    if not w.carry then
        return
    end
    local rows = {}
    -- a whole raid: the pieces to carry for swaps (his pick: "A strip of pictures"), each once
    local raid = type(current) == "table" and current.ready and current.raid or nil
    local banked = 0
    if raid and #raid.bag > 0 then
        for _, carried in ipairs(raid.bag) do
            local inBank = carried.candidate.source == "bank"
            banked = banked + (inBank and 1 or 0)
            rows[#rows + 1] = { raid = true, candidate = carried.candidate, bosses = carried.bosses, icon = carried.candidate.piece.icon,
                have = inBank and 0 or 1 }
        end
    elseif ns.Consumes and type(current) == "table" and current.ready and ns.Loadout.Target().player then
        rows = ns.Consumes.Carry(ns.Level and ns.Level() or nil)
    end
    if w.carryLabel and w.carryNote then
        if raid and #rows > 0 then
            local more = #rows - #Window.carry
            w.carryLabel:SetText("Carry (" .. #rows .. ")")
            w.carryNote:SetText("to swap in for single bosses" .. (banked > 0 and (" - " .. banked .. " in your bank") or "")
                .. (more > 0 and (" - " .. more .. " more: '/ll raid'") or ""))
        else
            w.carryLabel:SetText("Carry (PvP)")
            w.carryNote:SetText("to carry against a player - not in the number")
        end
    end
    -- (under the window itself: the bosses' tabs are at its side)
    w.carry:ClearAllPoints()
    w.carry:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 2)
    w.carry:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, 2)
    for index, button in ipairs(Window.carry) do
        local row = rows[index]
        button.row = row
        if row then
            if type(row.icon) == "number" or type(row.icon) == "string" then
                button.icon:SetTexture(row.icon)
            end
            button.icon:SetAlpha(row.have > 0 and 1 or 0.45) -- one you do not carry steps back
            button.count:SetText(row.have > 1 and tostring(row.have) or "")
            button:Show()
        else
            button:Hide()
        end
    end
    w.carry:SetShown(#rows > 0)
end

-- what the bar says of one of its consumables, under the item's own tooltip
function Window.CarryWords(row)
    local have
    if row.have > 0 then
        have = "You carry " .. row.have .. (row.bank > 0 and (", and " .. row.bank .. " in the bank") or "") .. "."
    elseif row.bank > 0 then
        have = "You carry none; " .. row.bank .. " in your bank."
    else
        have = "You carry none."
        local _, _, _, profession = ns.Prices and ns.Prices.Way(row.id)
        if type(profession) == "string" and profession ~= "" then
            have = have .. " Made by " .. profession .. "."
        end
    end
    return have .. " To carry against a player - not in the number."
end

-- a raid's piece to carry: whom it is for, and where it lies
function Window.RaidCarryWords(row)
    return "To swap in for " .. table.concat(row.bosses or {}, ", ") .. "."
        .. (row.candidate and row.candidate.source == "bank" and " In your bank: take it out before the raid." or "")
end

function Window.CarryTooltip(self)
    local row = self.row
    if not row or type(GameTooltip) ~= "table" then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if row.raid then
        local piece = row.candidate.piece
        local link = ns.ReadableString(piece.link) or (type(piece.id) == "number" and ("item:" .. piece.id)) or nil
        if link then
            GameTooltip:SetHyperlink(link)
            GameTooltip:AddLine(" ")
        else
            GameTooltip:AddLine(tostring(piece.name), 1, 1, 1)
        end
        GameTooltip:AddLine(Window.RaidCarryWords(row), 1, 0.82, 0, true)
        GameTooltip:Show()
        return
    end
    GameTooltip:SetHyperlink("item:" .. row.id)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(Window.CarryWords(row), 1, 0.82, 0, true)
    GameTooltip:Show()
end

function Window.ConsumeTooltip(self)
    local pick = self.pick
    if not pick or type(GameTooltip) ~= "table" then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetHyperlink("item:" .. pick.id)
    GameTooltip:AddLine(" ")
    local unit = view and view.model and view.model.unit or ""
    if pick.supply then
        -- a healing potion: something to carry, not a part of the number
        GameTooltip:AddLine("Restores " .. number(pick.health) .. " health: the strongest healing potion your level can drink.", 1, 0.82, 0, true)
        GameTooltip:AddLine("To carry - it is not counted in the " .. (unit ~= "" and unit or "number") .. ".", 0.6, 0.6, 0.6, true)
    elseif pick.on then
        GameTooltip:AddLine("On you already: it is in your numbers.", 0.6, 0.8, 1, true)
    else
        GameTooltip:AddLine("Adds " .. number(pick.gain) .. " " .. unit .. (view and view.model and view.model.survival and " (survival counted)" or ""), 1, 0.82, 0)
    end
    if pick.kind == "poison" then
        GameTooltip:AddLine("For your " .. (pick.hand == "off" and "off hand" or "main hand") .. ": a poison sits on a weapon beside its enchant.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:AddLine(pick.have and ("You carry " .. pick.have .. ".") or ("You carry none. " .. tostring(pick.source)), 0.8, 0.8, 0.8, true)
    local price = Window.ConsumePrice(pick)
    if price then
        GameTooltip:AddLine(price, 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end

-- one slot's best enchant in words: "Best enchant: Enchant Weapon - Agility (+15 Agility): +2.1 DPS over +7 Agility"
function Window.EnchantWords(found, unit)
    local best = found.best
    local what = tostring(best.name) .. (best.adds ~= "" and (" (" .. best.adds .. ")") or "")
    local over = ""
    if found.unread then
        over = " (yours, " .. tostring(found.now) .. ", is not weighed)"
    elseif found.now then
        over = " over " .. found.now
    end
    return "Best enchant: " .. what .. ": +" .. number(found.gain) .. " " .. unit .. over .. (found.estimate and " - an estimate" or "")
end

-- An enchant's materials as tooltip lines: { text, r, g, b, enough }. Green: you have enough of it (bags
-- and bank); white: some; grey: none. Nothing for an enchant that names none.
function Window.MatsLines(row)
    local mats, about = ns.Enchants.Mats(row)
    local lines = {}
    if not mats then
        return lines
    end
    if about.item and (about.itemHave or 0) > 0 then
        lines[#lines + 1] = { text = "You have " .. about.itemHave .. " of it.", r = 0.1, g = 1, b = 0.1 }
    end
    lines[#lines + 1] = { text = about.item and "Materials to make one:" or "Materials:", r = 1, g = 0.82, b = 0 }
    for _, mat in ipairs(mats) do
        local have = mat.have > 0 and ("you have " .. mat.have .. (mat.bank > 0 and (" (" .. mat.bank .. " in the bank)") or "")) or "you have none"
        local line = { text = "  " .. mat.count .. "x " .. tostring(mat.name) .. " - " .. have, enough = mat.enough, r = 1, g = 1, b = 1 }
        if mat.enough then
            line.r, line.g, line.b = 0.1, 1, 0.1
        elseif mat.have == 0 then
            line.r, line.g, line.b = 0.6, 0.6, 0.6
        end
        lines[#lines + 1] = line
    end
    if about.all then
        lines[#lines + 1] = { text = "You have all of them.", r = 0.1, g = 1, b = 0.1 }
    elseif not about.bankKnown then
        lines[#lines + 1] = { text = "The bank is not counted until you have opened it once.", r = 0.5, g = 0.5, b = 0.5 }
    end
    return lines
end

function Window.AddMats(tooltip, row)
    for _, line in ipairs(Window.MatsLines(row)) do
        tooltip:AddLine(line.text, line.r, line.g, line.b, true)
    end
end

-- ... and in one line, for chat: "needs: 10x Large Brilliant Shard (have 4), ..."
function Window.MatsWords(row)
    local mats = ns.Enchants.Mats(row)
    if not mats then
        return nil
    end
    local parts = {}
    for _, mat in ipairs(mats) do
        parts[#parts + 1] = mat.count .. "x " .. tostring(mat.name) .. " (have " .. mat.have .. ")"
    end
    return "needs: " .. table.concat(parts, ", ")
end

-- a slot's enchant square, hovered: what is on, the best one and what it adds, where it comes from
function Window.EnchantSquareTooltip(self)
    local state = self.state
    if not state or not state.shown or not view or type(GameTooltip) ~= "table" then
        return
    end
    local on = state.piece and tostring(state.piece.name) or "the piece"
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Enchant: " .. tostring(ns.Pool.SLOT_NAMES[self.slotId] or "?"), 1, 0.82, 0)
    if self.bis then
        GameTooltip:AddLine("The BiS set's enchant for this slot is the best one below.", 0.6, 0.8, 1, true)
    end
    if state.on then
        GameTooltip:AddLine("On " .. on .. ": " .. tostring(state.on) .. (state.mark and state.mark.unread and " (not weighed)" or ""), 1, 1, 1, true)
    else
        GameTooltip:AddLine("Nothing on " .. on .. ".", 0.8, 0.8, 0.8, true)
    end
    local found = ns.Enchants.ForSlot(view, self.slotId)
    if found then
        GameTooltip:AddLine(Window.EnchantWords(found, view.role and view.role.unit or ""), 0.6, 0.8, 1, true)
        GameTooltip:AddLine("  " .. tostring(found.best.how), 0.5, 0.5, 0.5, true)
        Window.AddMats(GameTooltip, found.best)
    elseif state.on then
        GameTooltip:AddLine("No enchant in the list beats it.", 0.6, 0.8, 1, true)
    else
        GameTooltip:AddLine("No enchant in the list adds to this here.", 0.6, 0.8, 1, true)
    end
    GameTooltip:AddLine("Click: every enchant for this slot.", 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

-- '/ll enchants', as lines: every slot where an enchant adds more than what is on, the biggest gain first
function Window.EnchantLines(current)
    local found = ns.Enchants and ns.Enchants.Suggest(current) or nil
    if not found then
        return { "The set has not been worked out yet." }
    end
    local unit = found.unit
    if #found.rows == 0 then
        return { found.kept > 0 and ("Every enchant on the set is the best there is for " .. current.role.name .. " (" .. found.kept .. ").")
            or ("No enchant in the list adds to " .. current.role.name .. " here.") }
    end
    local lines = { "Enchants that would add the most for " .. current.role.name .. ": " .. GREEN .. "+" .. number(found.total) .. "|r " .. unit
        .. " together." }
    for _, row in ipairs(found.rows) do
        local over = row.unread and (" - yours (" .. tostring(row.now) .. ") is not weighed") or (row.now and (" - now " .. row.now) or "")
        lines[#lines + 1] = "   " .. GOLD .. "+" .. number(row.gain) .. "|r  " .. tostring(row.slotName) .. ": " .. tostring(row.best.name)
            .. (row.best.adds ~= "" and (" (" .. row.best.adds .. ")") or "") .. (row.estimate and " (estimate)" or "") .. over
            .. GREY .. " - " .. tostring(row.best.how) .. "|r"
        local needs = Window.MatsWords(row.best)
        if needs then
            lines[#lines + 1] = "         " .. GREY .. needs .. "|r"
        end
    end
    lines[#lines + 1] = GREY .. "Not weighed: resistances, skills, speed, and enchants that go off by chance (Crusader and Fiery Weapon are, by Classic's rates).|r"
    return lines
end

-- What the number is (the user, 2026-12-23: "can we have a disclaimer on the dps amount shown - this is
-- generated to show relative improvements between gear and your dps may be lower or higher on any given
-- fight, on average it will come out to this with an optimal rotation"). Said where the number is: the
-- target row's tooltip, and '/ll model'.
function Window.Disclaimer(unit)
    return "This " .. tostring(unit or "DPS") .. " number is made to show relative improvements between gear. Yours may be lower or higher on any given fight; "
        .. "on average it will come out to this with an optimal rotation."
end

-- LUCK in words (Model.Luck, Loadout.Luck; the user, 2026-12-27: "sim to 50th percentile of luck but also be
-- able to achieve 100th (based on data not 100% crit rate)"): the range one fight in ten falls outside of
-- either way, what chance decides in it - the three biggest gambles, each with its share in a fight as
-- unlucky and as lucky - and, against a boss the logs hold, the fight as lucky as the luckiest logged
-- kill of the spec was. For the target row's tooltip and '/ll model'. {} where there is no luck to tell.
function Window.LuckLines(current)
    local luck = ns.Loadout.Luck(current)
    if not luck then
        return {}
    end
    local unit = type(current.role) == "table" and current.role.unit or "DPS"
    local function percent(share)
        return math.floor(math.max(0, math.min(1, share)) * 100 + 0.5) .. "%"
    end
    local lines = {
        "Luck, in a fight of " .. math.floor(luck.fight / 60) .. ":" .. string.format("%02d", luck.fight % 60) .. ": one fight in ten comes out under "
            .. number(luck.low) .. " " .. unit .. ", one in ten over " .. number(luck.high) .. ". The number shown is the average.",
    }
    local said = {}
    for index, source in ipairs(luck.sources) do
        if index > 3 then
            break
        end
        local one = ns.Model.ONE_IN_TEN * source.spread
        said[#said + 1] = source.name .. " (" .. percent(source.chance) .. " of " .. math.floor(source.trials + 0.5) .. " rolls: "
            .. percent(source.chance - one) .. " to " .. percent(source.chance + one) .. ")"
    end
    if #said > 0 then
        lines[#lines + 1] = "What chance decides: " .. table.concat(said, ", ") .. "."
    end
    local parse = ns.Logs and ns.Logs.Of(current) or nil
    if parse and type(parse.luck) == "number" then
        lines[#lines + 1] = "As lucky as the luckiest logged kill of " .. tostring(parse.spec) .. " was (" .. number(parse.luck) .. " spreads out): "
            .. number(luck.average + parse.luck * luck.sd) .. " " .. unit .. " - the number the row sets against the best logged kill."
    end
    return lines
end

-- WORLD BUFFS in words (WorldBuffs.lua). What a buff gives: "+140 attack power, 5% crit, 10% spell crit".
local BUFF_FLAT = { { "ap", "attack power" }, { "spellPower", "spell damage and healing" }, { "health", "health" }, { "mp5", "mana per 5" },
    { "armor", "armor" },
    { "str", "Strength" }, { "agi", "Agility" }, { "sta", "Stamina" }, { "int", "Intellect" }, { "spi", "Spirit" } }
local BUFF_PERCENT = { { "physCrit", "crit" }, { "spellCrit", "spell crit" }, { "physHaste", "attack speed" }, { "spellHaste", "spell haste" } }
local SCHOOL_ORDER = { "all", "fire", "frost", "nature", "shadow", "arcane", "holy" }
function Window.BuffEffects(effects)
    if type(effects) ~= "table" then
        return "not read yet - the game has not told what it does"
    end
    local said = {}
    if not effects.flat then
        -- a debuff on the enemy: "-2250 armor, -75 fire resistance, 10% more fire damage taken"
        if (effects.armor or 0) ~= 0 then
            said[#said + 1] = "-" .. number(effects.armor) .. " armor"
        end
        for _, school in ipairs(SCHOOL_ORDER) do
            if effects.resist[school] then
                said[#said + 1] = "-" .. number(effects.resist[school]) .. (school == "all" and "" or (" " .. school)) .. " resistance"
            end
        end
        for _, school in ipairs(SCHOOL_ORDER) do
            if effects.taken[school] then
                said[#said + 1] = number(effects.taken[school]) .. "% more " .. (school == "all" and "magic" or school) .. " damage taken"
            end
        end
        if (effects.mana or 0) > 0 then
            said[#said + 1] = number(effects.mana) .. " mana back from half of your hits"
        end
        if (effects.rap or 0) > 0 then
            said[#said + 1] = "+" .. number(effects.rap) .. " ranged attack power"
        end
        return table.concat(said, ", ")
    end
    local stats = effects.flat.str and effects.flat.str == effects.flat.agi and effects.flat.str == effects.flat.sta
        and effects.flat.str == effects.flat.int and effects.flat.str == effects.flat.spi
    for _, pair in ipairs(BUFF_FLAT) do
        local amount = effects.flat[pair[1]]
        if amount and not (stats and #pair[1] == 3) then
            said[#said + 1] = "+" .. number(amount) .. " " .. pair[2]
        end
    end
    if stats then
        said[#said + 1] = "+" .. number(effects.flat.str) .. " all stats"
    end
    for _, pair in ipairs(BUFF_PERCENT) do
        if effects.percent[pair[1]] then
            said[#said + 1] = number(effects.percent[pair[1]]) .. "% " .. pair[2]
        end
    end
    for _, pair in ipairs(BUFF_FLAT) do
        if effects.of[pair[1]] then
            said[#said + 1] = number(effects.of[pair[1]]) .. "% more " .. pair[2]
        end
    end
    if (effects.damage or 0) ~= 0 then
        said[#said + 1] = number(effects.damage) .. "% more damage"
    end
    return table.concat(said, ", ")
end

-- is the target a raid or a boss of one: there a world buff has no effect
local function raidTarget()
    local spec = ns.Loadout.Target()
    return spec.zone ~= nil and not spec.dungeon
end

-- the chip: "Buffs: Ony, Rend" - nil where none is ticked
function Window.BuffWords(section)
    local B = ns.WorldBuffs
    if section == "natural" then
        if not B or not (view and view.ready and view.model) then
            return nil
        end
        -- only what you chose against what is so is named: "+Might" (counted, not on you), "no Fort" (left
        -- out though it is), "+Sunder" (on the enemy). What is simply on you is a count.
        local picked, choices = B.Picked(), B.Choices()
        local parts, have = {}, 0
        for _, buff in ipairs(B.NATURAL) do
            if choices[buff.key] == false then
                parts[#parts + 1] = "no " .. buff.short
            elseif choices[buff.key] == true then
                parts[#parts + 1] = "+" .. buff.short
            elseif picked[buff.key] then
                have = have + 1
            end
        end
        if #parts == 0 then
            return have > 0 and ("Natural buffs: " .. have .. " on you") or "Natural buffs", nil
        end
        local more = #parts - 3
        return "Natural: " .. table.concat(parts, ", ", 1, math.min(3, #parts)) .. (more > 0 and (" +" .. more .. " more") or ""), "lit"
    end
    -- the chip is there for a role the model speaks for - the way in must be seen (the user, 2026-12-23:
    -- "also not seeing the world buff section")
    if not B or not (view and view.ready and view.model) then
        return nil
    end
    if raidTarget() then
        return "World buffs: none in a raid", nil
    end
    -- the ticks are what you have; what you chose against that is a what-if, marked ("+Rend": counted
    -- though it is not on you; "no Ony": left out though it is) - and lights the chip
    local picked, choices = B.Picked(), B.Choices()
    local parts, whatIf = {}, false
    for _, buff in ipairs(B.LIST) do
        if choices[buff.key] == false then
            parts[#parts + 1], whatIf = "no " .. buff.short, true
        elseif picked[buff.key] then
            parts[#parts + 1] = (choices[buff.key] and "+" or "") .. buff.short
            whatIf = whatIf or choices[buff.key] == true
        end
    end
    if #parts == 0 then
        return "World buffs", nil
    end
    return "World: " .. table.concat(parts, ", "), whatIf and "lit" or nil
end

-- what the number did with them, in a line or two ('/ll model', the report): nil where nothing was done
function Window.BuffLines(buffs)
    if type(buffs) ~= "table" then
        return nil
    end
    local counted, removed, classic, unticked = {}, {}, {}, {}
    local natural, naturalOff, enemy, unread = {}, {}, {}, {}
    for _, row in ipairs(buffs.rows) do
        local mine = row.section == "natural"
        if row.unread then
            unread[#unread + 1] = row.short
        elseif row.sign > 0 then
            local into = mine and natural or counted
            into[#into + 1] = row.short
        elseif row.sign < 0 and row.chosen == false then
            local into = mine and naturalOff or unticked
            into[#into + 1] = row.short
        elseif row.sign < 0 then
            removed[#removed + 1] = row.short
        end
        if row.sign ~= 0 and row.from == "classic" then
            classic[#classic + 1] = row.short
        end
    end
    for _, row in ipairs(type(buffs.enemy) == "table" and buffs.enemy.rows or {}) do
        if row.unread then
            unread[#unread + 1] = row.short
        else
            enemy[#enemy + 1] = row.name .. " (" .. Window.BuffEffects(row.effects) .. ")"
            if row.from == "classic" then
                classic[#classic + 1] = row.short
            end
        end
    end
    local lines = {}
    if #natural > 0 then
        lines[#lines + 1] = "Natural buffs counted: " .. table.concat(natural, ", ") .. "."
    end
    if #naturalOff > 0 then
        lines[#lines + 1] = "Natural buffs taken out (on you now, and unticked: a what-if): " .. table.concat(naturalOff, ", ") .. "."
    end
    if #enemy > 0 then
        lines[#lines + 1] = "On the enemy: " .. table.concat(enemy, ", ") .. "."
    end
    if #unread > 0 then
        lines[#lines + 1] = "Not counted - the game has not told what it does yet: " .. table.concat(unread, ", ") .. "."
    end
    if #counted > 0 then
        lines[#lines + 1] = "World buffs counted: " .. table.concat(counted, ", ") .. "."
    end
    if #removed > 0 then
        lines[#lines + 1] = "World buffs taken out (on you now, and of no effect in a raid): " .. table.concat(removed, ", ") .. "."
    end
    if #unticked > 0 then
        lines[#lines + 1] = "World buffs taken out (on you now, and unticked: a what-if): " .. table.concat(unticked, ", ") .. "."
    end
    if #classic > 0 then
        lines[#lines + 1] = "By Classic's numbers - the game has not given its own words yet: " .. table.concat(classic, ", ") .. "."
    end
    return #lines > 0 and lines or nil
end

-- What a world buff is worth to the set shown, in the role's unit - by the weights the set was found with,
-- like a piece's gain; a per cent more damage is of the number itself. Nil for a role without a number.
function Window.BuffWorth(effects)
    if not (view and view.ready and view.model and type(view.addsWorth) == "function") or type(effects) ~= "table" then
        return nil
    end
    local flat = {}
    for key, amount in pairs(effects.flat or {}) do
        flat[key] = amount
    end
    for stat, share in pairs(effects.of or {}) do
        local have = ns.Number(_G.UnitStat, "player", ns.WorldBuffs.STAT_INDEX[stat])
        if have then
            flat[stat] = (flat[stat] or 0) + have * share / 100
        end
    end
    local worth = view.addsWorth({ flat = flat, percent = effects.percent or {} }, {}, nil)
    local value = ns.Loadout.NumberOf(view)
    if (effects.damage or 0) ~= 0 and type(value) == "number" then
        worth = worth + value * effects.damage / 100
    end
    return worth
end

-- the ticks of a menu: one a buff, with what it would add - or, for one that is on you, that the number
-- has it already (the user, 2026-12-23, had Dragonslayer on, ticked it and Warchief's, and read the 4 DPS
-- of the one as the worth of both)
local function buffMenu(root, section)
    local B = ns.WorldBuffs
    local on = B.On()
    local unit = view and view.model and tostring(view.model.unit) or ""
    local tickOf = type(root.CreateCheckbox) == "function" and root.CreateCheckbox or root.CreateRadio
    if section == "natural" then
        root:CreateButton("Tick all: a full group's buffs", function()
            ns.SafeCall(B.SetAll)
        end)
        root:CreateButton("Back to what you have", function()
            ns.SafeCall(B.Clear, "natural")
        end)
        -- the enemy's debuffs after the buffs on you, and said to be: what each does, not a worth (it is the
        -- target that changes)
        for _, buff in ipairs(B.NATURAL) do
            if buff.enemy and B.Available(buff) then
                local known = B.Known(buff)
                tickOf(root, buff.name .. " (on the enemy): " .. (known.effects and Window.BuffEffects(known.effects) or "not read yet"), function()
                    return B.Picked()[buff.key] == true
                end, function()
                    ns.SafeCall(B.Set, buff.key, not B.Picked()[buff.key])
                end)
            end
        end
    end
    for _, buff in ipairs(section == "natural" and B.NATURAL or B.LIST) do
        if not buff.enemy and (B.Available(buff) or on[buff.key]) then
        local worth = Window.BuffWorth(B.Known(buff).effects)
        local gain = worth and ("+" .. number(worth) .. " " .. unit) or nil
        local words = buff.name
        local ticked = B.Picked()[buff.key] == true
        if on[buff.key] and ticked then
            words = words .. " (on you" .. (gain and (": " .. gain .. ", in the number already") or "") .. ")"
        elseif on[buff.key] then
            words = words .. " (on you, left out" .. (gain and (": that " .. gain .. " is taken off") or "") .. ")"
        elseif gain then
            words = words .. ": " .. gain .. (ticked and " (what if: not on you)" or "")
        end
        if not gain and not on[buff.key] and not B.Known(buff).effects then
            words = words .. ": not read yet"
        end
        tickOf(root, words, function()
            return B.Picked()[buff.key] == true
        end, function()
            ns.SafeCall(B.Set, buff.key, not B.Picked()[buff.key])
        end)
        end
    end
end

-- What a per cent against a player is a per cent of: the full measure is what you do before you die;
-- the plain one counts your health half as much (Loadout.TARGETS).
-- For '/ll model': Maelstrom Weapon's numbers, and the charge an ability leaves on the target (Stormstrike's)
-- with the spells of yours it raises.
function Window.ChargeLines(model)
    local lines = {}
    local procs = type(model) == "table" and type(model.procs) == "table" and model.procs or {}
    local maelstrom = procs.maelstrom
    if type(maelstrom) == "table" and type(maelstrom.ppm) == "number" then
        local name = string.gsub(" " .. tostring(maelstrom.spell), "%s%l", string.upper)
        lines[#lines + 1] = "Maelstrom Weapon: " .. number(maelstrom.ppm) .. " stacks a minute a weapon; at " .. maelstrom.stacks
            .. string.gsub(name, "^%s", " ") .. " is instant, costs nothing and does " .. number(maelstrom.damage * maelstrom.stacks) .. "% more."
    end
    local charge = procs.next
    if type(charge) == "table" and type(charge.spells) == "table" then
        local yours = {}
        for _, part in ipairs(type(model.parts) == "table" and model.parts or {}) do
            if type(part.name) == "string" and charge.spells[string.lower(part.name)] then
                yours[#yours + 1] = part.name
            end
        end
        table.sort(yours)
        if #yours > 0 then
            lines[#lines + 1] = tostring(charge.by) .. ": your next " .. table.concat(yours, " or ") .. " does " .. number(charge.percent)
                .. "% more - one spell a " .. tostring(charge.by) .. " that lands."
        else
            lines[#lines + 1] = tostring(charge.by) .. ": the next spell it names does " .. number(charge.percent) .. "% more - none of them is in your number."
        end
    end
    return lines
end

-- For '/ll model': combo points, finishing moves and openers (the user, 2026-12-27: "does it account for stuff
-- like starters out of stealth for rogues and druids and can that be in the rotation" / "and premeditation
-- and stuff") - what is made and spent a minute, the talents that feed the points, what is assumed and what
-- is not counted. Nothing for a class without combo points.
function Window.ComboLines(model)
    local lines = {}
    if type(model) ~= "table" then
        return lines
    end
    local any, bare = false, {}
    for _, ability in ipairs(type(model.abilities) == "table" and model.abilities or {}) do
        if ability.finisher or ability.opener or (ability.points or 0) > 0 then
            any = true
        end
        if ability.noShare and type(ability.name) == "string" then
            bare[#bare + 1] = ability.name
        end
    end
    if not any then
        return lines
    end
    local made, spent, openers = 0, 0, {}
    for _, part in ipairs(type(model.parts) == "table" and model.parts or {}) do
        made, spent = made + (part.points or 0), spent + (part.spends or 0)
        if part.opens and type(part.name) == "string" then
            openers[#openers + 1] = part.name
        end
    end
    lines[#lines + 1] = "Combo points: " .. number(made * 60) .. " made a minute, " .. number(spent * 60)
        .. " spent - a finishing move is taken to be used at five points, with the strikes that make them."
    if #openers > 0 then
        table.sort(openers)
        lines[#lines + 1] = "From stealth: " .. table.concat(openers, " and ") .. " - once, to open: no time and no energy of the fight's, and "
            .. "the points start the first finishing move."
    end
    local combo = type(model.procs) == "table" and type(model.procs.combo) == "table" and model.procs.combo or nil
    if combo then
        local fed = {}
        if combo.sealFate then
            fed[#fed + 1] = "Seal Fate " .. number(combo.sealFate) .. "% (a point more on a crit)"
        end
        if combo.ruthless then
            fed[#fed + 1] = "Ruthlessness " .. number(combo.ruthless) .. "% (a point back on a finisher)"
        end
        if type(combo.relentless) == "table" then
            fed[#fed + 1] = "Relentless Strikes " .. number(combo.relentless.chance) .. "% a point (" .. number(combo.relentless.energy) .. " energy back)"
        end
        if type(combo.initiative) == "table" then
            fed[#fed + 1] = "Initiative " .. number(combo.initiative.chance) .. "% (a point more on the opener)"
        end
        if #fed > 0 then
            lines[#lines + 1] = "Talents that feed the points: " .. table.concat(fed, ", ") .. "."
        end
    end
    if #bare > 0 then
        table.sort(bare)
        lines[#lines + 1] = table.concat(bare, ", ") .. ": attack power's share is not known here - its words alone."
    end
    lines[#lines + 1] = "Not counted: Vanish to open again, poisons, energy from shifting forms or Tiger's Fury, what Expose Armor is worth to others, "
        .. "a finishing move at fewer than five points."
    return lines
end

-- For '/ll model': the chances on hit of what you wear, each with its rate and how sure the rate is
-- (WoWSims Forever's: measured in logs, read from the game's files, observed, or an older version's).
local SURE = { "measured", "from the game's files", "observed", "an older version's", "an older version's" }
function Window.ProcLines(model)
    local lines = {}
    local state = type(model) == "table" and type(model.state) == "table" and model.state or {}
    for _, proc in ipairs(type(state.itemProcs) == "table" and state.itemProcs or {}) do
        -- (a rate to its second decimal: 1.95 a minute is not 2)
        local function exact(value)
            return (string.gsub(string.gsub(string.format("%.2f", value or 0), "0+$", ""), "%.$", ""))
        end
        local pace = proc.kind == "ppm" and (exact(proc.rate) .. " a minute") or (exact(proc.rate) .. "% of the hits")
        if (proc.icd or 0) > 0 then
            pace = pace .. ", " .. exact(proc.icd) .. " sec apart at least"
        end
        lines[#lines + 1] = "a chance on hit: " .. tostring(proc.name) .. " " .. pace
            .. " (WoWSims Forever's rate" .. (SURE[proc.sure or 0] and (", " .. SURE[proc.sure]) or "") .. ")."
    end
    return lines
end

function Window.SurvivalWords(power, after)
    if type(power) == "number" and power < 1 then
        return after and ", health counted half" or "with health counted half"
    end
    return after and " before you die" or "before you die"
end

-- Your pet in words ('/ll model'): what it was read as, whether it is out, what it takes of your stat and
-- where that share comes from - or why there is none.
local OWNER_WORDS = { power = "higher attack power", rap = "ranged attack power", ap = "attack power", spell = "spell damage" }
function Window.PetLines(model)
    local pet = type(model) == "table" and model.pet or nil
    if type(pet) ~= "table" then
        if type(model) == "table" and model.petWhy and (ns.class == "HUNTER" or ns.class == "WARLOCK") then
            return { "Pet: not in the number (" .. tostring(model.petWhy) .. ")." }
        end
        return {}
    end
    local shares = pet.shares or {}
    local stat = OWNER_WORDS[shares.owner or ""] or "stat"
    local lines = { "Pet: " .. tostring(pet.family or pet.name or "your pet") .. (pet.out and "" or " (not out: as it was last seen)")
        .. " - a swing of " .. number((pet.low + pet.high) / 2) .. " every " .. number(pet.speed) .. " s"
        .. (#pet.spells > 0 and (", " .. #pet.spells .. (#pet.spells == 1 and " ability" or " abilities")) or "") .. "." }
    lines[#lines + 1] = "It takes " .. number((shares.ap or 0) * 100) .. "% of your " .. stat .. " as attack power"
        .. ((shares.spell or 0) > 0 and (" and " .. number(shares.spell * 100) .. "% on a cast of its own") or "")
        .. " - " .. tostring(shares.from) .. (shares.learned and "" or (" (not measured yet: " .. (shares.looks or 0)
            .. (shares.looks == 1 and " look" or " looks") .. "; change a piece with the pet out)")) .. "."
    lines[#lines + 1] = "'/ll ability pet off' leaves the pet out."
    return lines
end

-- the Sources chip's menu: a tick a source, then the ways of binding, then the colours, then "Everything"
-- how many players are hurt at once in raid healing: every choice listed (Loadout.Hurt)
-- how many enemies are in reach: every choice listed (Loadout.Enemies) - the logs' own count first
function Window.EnemiesMenu(root)
    local L = ns.Loadout
    root:CreateRadio("As the logs show for the boss (else 1)", function()
        return L.EnemiesPick() == nil
    end, function()
        ns.SafeCall(L.SetEnemies, nil)
    end)
    for count = 1, L.ENEMIES_MOST do
        root:CreateRadio(count == 1 and "1 enemy" or (count .. " enemies in reach"), function()
            return L.EnemiesPick() == count
        end, function()
            ns.SafeCall(L.SetEnemies, count)
        end)
    end
end

function Window.HurtMenu(root)
    local L = ns.Loadout
    for count = L.HURT_LEAST, L.HURT_MOST do
        root:CreateRadio(count .. " hurt at once", function()
            return L.Hurt() == count
        end, function()
            ns.SafeCall(L.SetHurt, count)
        end)
    end
end

function Window.SourcesMenu(root)
    local U = ns.Upgrades
    local tick = type(root.CreateCheckbox) == "function" and root.CreateCheckbox or root.CreateRadio
    local function ticks(list)
        for _, source in ipairs(list) do
            tick(root, source.text, function()
                return not U.SourcesOff()[source.key]
            end, function()
                ns.SafeCall(U.SetSource, source.key, U.SourcesOff()[source.key] == true)
            end)
        end
    end
    ticks(U.SOURCES)
    if type(root.CreateDivider) == "function" then
        root:CreateDivider()
    end
    ticks(U.BINDS)
    if type(root.CreateDivider) == "function" then
        root:CreateDivider()
    end
    ticks(U.QUALITIES)
    if type(root.CreateDivider) == "function" then
        root:CreateDivider()
    end
    root:CreateButton("Everything", function()
        ns.SafeCall(U.SetSourcesAll)
    end)
end

-- THE TALENTS THE SET IS WORKED OUT WITH (Talents.lua's what-if; the user, 2026-12-27: "you should be able
-- to set your talent tree, and hypothetical talent tree to sim with" - his pick: a saved build or a pasted
-- string). The chip's menu: every choice side by side, and the box to paste a loadout string into.
-- VIEW AS (the user, 2026-12-28: "can i make it so i can view myself as another class at a desired level?",
-- "also to be able to sim 'as target'"): yourself, the player you have targeted, or a class - each class
-- opens on the races it can be. The level is the chip's own box ("As: Orc Rogue, level [29]").
function Window.ChooseAs(class, race, level)
    local B = ns.Built
    if class == nil then
        B.Command("me")
    elseif class == "target" then
        B.Command("target")
    else
        local last = type(B.Own()) == "table" and type(B.Own().as) == "table" and B.Own().as.level or nil
        level = level or (ns.as and ns.as.level) or last or ns.Number(_G.UnitLevel, "player") or 60
        local ok, why = B.Enter(class, race or B.DefaultRace(class), level)
        if not ok then
            ns:Print("View as: " .. tostring(why) .. ".")
            return false
        end
        B.Say()
    end
    return true
end

function Window.AsMenu(root)
    local B = ns.Built
    root:CreateRadio("Myself", function()
        return B.Active() == nil
    end, function()
        ns.SafeCall(Window.ChooseAs, nil)
    end)
    root:CreateButton("The player I have targeted", function()
        ns.SafeCall(Window.ChooseAs, "target")
    end)
    if type(root.CreateDivider) == "function" then
        root:CreateDivider()
    end
    for _, class in ipairs(B.ORDER) do
        local races = B.Races(class)
        local made = races and root:CreateButton(B.CLASSES[class]) or nil
        local sub = type(made) == "table" and type(made.CreateRadio) == "function" and made or nil
        for _, race in ipairs(sub and races or {}) do
            sub:CreateRadio(race.name, function()
                local as = B.Active()
                return as ~= nil and as.class == class and as.race == race.key
            end, function()
                ns.SafeCall(Window.ChooseAs, class, race.key)
            end)
        end
    end
end

-- "Always wear (pins)" under "+": for every slot you have a choice in, its pieces of yours - the one that
-- adds the most first, with what it does when pressed (against a player) - and "No pin". Against a player
-- the switch of the held break-out trinket comes first. (All choices at once: no click-to-cycle.)
function Window.PinsMenu(root, current)
    local L = ns.Loadout
    local pvp = L.Target().player == true
    local pins = L.Pins()
    local slots = {}
    for _, slot in ipairs(ns.Pool.Slots()) do
        local pieces = L.Pinnable(current, slot.id)
        if #pieces > 1 or pins[slot.id] then
            slots[#slots + 1] = { slot = slot, pieces = pieces }
        end
    end
    if #slots == 0 and not pvp then
        return
    end
    local made = root:CreateButton("Always wear (pins)")
    if type(made) ~= "table" or type(made.CreateRadio) ~= "function" then
        return
    end
    if pvp then
        local tick = type(made.CreateCheckbox) == "function" and made.CreateCheckbox or made.CreateRadio
        tick(made, "Against a player: hold a trinket slot for a break-out trinket", function()
            return L.PvpHold()
        end, function()
            ns.SafeCall(L.SetPvpHold, not L.PvpHold())
        end)
    end
    for _, found in ipairs(slots) do
        local slot = found.slot
        local sub = type(made.CreateButton) == "function" and made:CreateButton(slot.name) or nil
        if type(sub) == "table" and type(sub.CreateRadio) == "function" then
            sub:CreateRadio("No pin", function()
                return L.Pins()[slot.id] == nil
            end, function()
                ns.SafeCall(L.SetPin, slot.id, nil)
            end)
            for index, piece in ipairs(found.pieces) do
                if index > 14 then
                    break
                end
                sub:CreateRadio(piece.name .. ((pvp and piece.words) and (" - " .. piece.words) or ""), function()
                    return L.Pins()[slot.id] == piece.id and not L.PinInPlace(slot.id)
                end, function()
                    ns.SafeCall(L.SetPin, slot.id, piece.id)
                end)
                if piece.place then -- (a bonus of a place: it can be held only where that counts)
                    sub:CreateRadio(piece.name .. " - only where its place bonus counts", function()
                        return L.Pins()[slot.id] == piece.id and L.PinInPlace(slot.id)
                    end, function()
                        ns.SafeCall(L.SetPin, slot.id, piece.id, nil, true)
                    end)
                end
            end
        end
    end
end

function Window.TalentsMenu(root)
    local T = ns.Talents
    for _, choice in ipairs(T.Choices()) do
        root:CreateRadio(choice.label, function()
            return choice.picked
        end, function()
            ns.SafeCall(Window.ChooseTalents, choice.key)
        end)
    end
    if type(root.CreateDivider) == "function" then
        root:CreateDivider()
    end
    root:CreateButton("Paste a loadout string...", function()
        ns.SafeCall(Window.TalentPaste)
    end)
    -- (his pick, 2026-12-30: the talent moves open in the side panel from here)
    root:CreateButton("Talent moves", function()
        ns.SafeCall(ns.UpgradeList.OpenTalents)
    end)
end

-- choose, and say what came of it: the build's name and points, what it would teach that you have not
function Window.ChooseTalents(key, text)
    local T = ns.Talents
    local ok, why = T.Choose(key, text)
    if not ok then
        ns:Print("Talents: " .. tostring(why) .. ".")
        return false
    end
    for _, line in ipairs(Window.TalentLines()) do
        ns:Print(line)
    end
    return true
end

-- what the talents in use are, in words ('/ll talents', and after a choice)
function Window.TalentLines()
    local T = ns.Talents
    local what = T.WhatIf()
    if not what then
        local lines = { "Talents: your own" .. (T.whatIfWhy and (" (the build chosen could not be read: " .. T.whatIfWhy .. ")") or "") .. "." }
        return lines
    end
    local lines = { "Talents: WHAT-IF - " .. tostring(what.label) .. (what.name and (", " .. what.name) or "") .. " " .. tostring(what.points)
        .. ". " .. Window.WHAT_IF_NOTE }
    if #what.gives > 0 then
        lines[#lines + 1] = "It would teach you " .. table.concat(what.gives, ", ") .. ": not in the number - you do not know "
            .. (#what.gives == 1 and "it" or "them") .. "."
    end
    return lines
end
Window.WHAT_IF_NOTE = "Approximate: what the talents give changes (stats, crit and hit, procs, 'increases the damage of'); your spells' own numbers stay as your real talents made them."

-- A tank's number in words: the attack table with the set on, what armor and a block stop, what a
-- point is worth - and what none of it was measured on.
function Window.TankLines(tank)
    local lines = {}
    if tank.physical <= 0 then
        lines[#lines + 1] = "Marked a magic fight: every point of health is one of effective health. Armor, dodge, parry, block and defense stop none of it."
        lines[#lines + 1] = "A resistance is yours to ask for: '/ll need fire 150'. '/ll hits off' takes the mark back."
        return lines
    end
    local t, w = tank.table, tank.weights
    lines[#lines + 1] = "Of 100 swings, with the set: missed " .. number(t.miss) .. ", dodged " .. number(t.dodge) .. ", parried " .. number(t.parry)
        .. ", blocked " .. number(t.block) .. ", crit " .. number(t.crit) .. ", crushing " .. number(t.crush) .. ", plain hits " .. number(t.hit) .. "."
    lines[#lines + 1] = "Armor stops " .. number(t.armor * 100) .. "%; a block stops " .. number(t.blockStops * 100) .. "% of a hit; "
        .. number(t.lands * 100) .. "% of the damage lands."
    lines[#lines + 1] = "A point is worth, in effective health: health " .. number(w.health) .. ", armor " .. number(w.armor) .. ", 1% dodge "
        .. number(w.dodge) .. ", 1% parry " .. number(w.parry) .. ", 1% block " .. number(w.block) .. ", defense " .. number(w.defense) .. "."
    lines[#lines + 1] = "Classic's attack table, not measured on Forever. A boss's hit is taken to be " .. number(ns.Model.TANK.hitPerLevel)
        .. " a level before armor (a guess). Resistances and what the boss casts are not in it: '/ll hits magic' for a fight of spells."
    return lines
end

-- the last line: what the numbers are made of
function Window.Footer(current)
    local model = current and current.model
    if current and current.ready and current.raid then
        local raid = current.raid
        local own = " A boss's own fight length, armor or resistance to reach is typed with that boss picked. /ll raid"
        if raid.used == 0 and #raid.bosses > 0 then
            local swapped = false
            for _, boss in ipairs(raid.bosses) do
                swapped = swapped or #boss.swaps > 0
            end
            if not swapped then
                return "One set does for every boss as their numbers stand." .. own
            end
        end
        local carried = {}
        for _, piece in ipairs(raid.bag) do
            carried[#carried + 1] = tostring(piece.candidate.piece.name) .. " (" .. Window.Names(piece.bosses) .. ")"
        end
        return (#carried > 0 and ("To carry: " .. table.concat(carried, ", ") .. ".") or "Swaps out of the set you wear: nothing more to carry.") .. own
    end
    if current and current.ready and current.tank then
        local tank = current.tank
        if tank.physical <= 0 then
            return "Marked a magic fight: health alone - armor, dodge, parry, block and defense stop no spell. Resistance is yours to ask for: /ll need"
        end
        local t = tank.table
        return "By Classic's attack table (not measured on Forever), against " .. tostring(tank.target.label) .. ": of 100 swings "
            .. number(t.miss) .. " miss, " .. number(t.dodge + t.parry) .. " are dodged or parried, " .. number(t.block) .. " blocked, "
            .. number(t.crit + t.crush) .. " crit or crush. /ll model"
    end
    if model then
        local names = {}
        for index, part in ipairs(model.parts) do
            if index > 4 then
                break
            end
            names[#names + 1] = part.name
        end
        local against = model.target and model.target.label or "a boss"
        local hurt = type(model.state) == "table" and model.state.hurt or nil
        local healing = hurt and ("raid healing, " .. hurt .. " hurt") or "healing alone (PvE)"
        local how = ns.Worth.BaseOf(current.roleKey) == "healer"
            and (model.survival and ("your own health counted (PvP)" .. (hurt and (", " .. healing) or "")) or healing)
            or ("against " .. against .. (type(model.state) == "table" and model.state.enemies and (", " .. model.state.enemies .. " enemies in reach") or ""))
        return "By the model, " .. how .. ": " .. table.concat(names, ", ") .. ". Procs and trinkets are not counted; set bonuses where their words are read (/ll sets). /ll model"
    end
    local why = current and current.ready and ns.Model and ns.Model.UNITS[current.roleKey or ""] and current.noModel
    return "Hover a slot for what its worth is made of. Set bonuses count where their words are read (/ll sets). "
        .. (why and ("No " .. ns.Model.UNITS[current.roleKey] .. " number: " .. why .. ".") or "The weights are starting values: /ll weights")
end

-- the line under the rows
-- BiS while the game's list is read: how far it is - or that it waits for the fight to end
function Window.BisProgress(bis)
    if bis.paused then
        return "BiS: paused in combat"
    end
    return "BiS: read " .. (bis.looked - bis.waiting) .. " of " .. bis.looked .. " pieces"
end

function Window.Summary(current)
    if not current or not current.ready then
        return current and current.why or ""
    end
    local changes = #current.changes
    local unit = current.role.unit
    local model = current.model
    local tank = current.tank
    local raid = current.raid
    local text
    if raid then
        local where = raid.name .. " (" .. #raid.bosses .. " bosses)"
        if changes == 0 then
            text = "You wear the best you have for " .. where .. ".  " .. number(raid.now) .. " " .. tostring(raid.unit) .. " over the " .. (raid.kind or "raid") .. "."
        else
            local gain = raid.number - raid.now
            text = changes .. (changes == 1 and " change: " or " changes: ") .. number(raid.now) .. " -> " .. GREEN .. number(raid.number) .. "|r "
                .. tostring(raid.unit) .. " over " .. where .. " (" .. (gain >= 0 and (GREEN .. "+") or RED) .. number(gain) .. "|r)"
        end
        if raid.used > 0 then
            text = text .. "  " .. raid.used .. (raid.used == 1 and " swap" or " swaps") .. " to carry" .. (raid.typed and (" (of " .. raid.budget .. ")") or "") .. "."
        end
        for index, short in ipairs(raid.short) do
            if index > 3 then
                text = text .. "  " .. RED .. "+" .. (#raid.short - 3) .. " more: /ll raid|r"
                break
            end
            text = text .. "  " .. RED .. Window.ShortWords(short.name, short.need, short.never) .. "|r"
        end
    elseif tank and changes == 0 then
        text = "You wear the best you have for this.  " .. number(tank.now) .. " " .. tank.unit .. "."
    elseif tank then
        -- a tank's set by the attack table: what it takes to kill you, before and after
        local gain = tank.set - tank.now
        text = changes .. (changes == 1 and " change: " or " changes: ") .. number(tank.now) .. " -> " .. GREEN .. number(tank.set) .. "|r "
            .. tank.unit .. " (" .. (gain >= 0 and (GREEN .. "+") or RED) .. number(gain) .. "|r)"
    elseif changes == 0 then
        text = "You wear the best you have for this." .. (model and ("  " .. number(model.now) .. " " .. model.unit
            .. (model.survival and (", effective health " .. number(model.survival.ehpNow)) or "") .. ".") or "")
    elseif model and model.survival then
        -- against a player: damage and effective health, and what the two together come to
        local s = model.survival
        text = changes .. (changes == 1 and " change: " or " changes: ") .. number(model.now) .. " -> " .. number(model.set) .. " " .. model.unit
            .. ", effective health " .. number(s.ehpNow) .. " -> " .. number(s.ehpSet) .. ": " .. (s.gain >= 0 and (GREEN .. "+") or RED)
            .. number(s.gain * 100) .. "%|r " .. (model.unit == "HPS" and "healing" or "damage") .. Window.SurvivalWords(s.power, true)
    elseif model then
        -- by the model: the whole set worked out, before and after
        local gain = model.set - model.now
        text = changes .. (changes == 1 and " change: " or " changes: ") .. number(model.now) .. " -> " .. GREEN .. number(model.set) .. "|r "
            .. model.unit .. " (" .. (gain >= 0 and (GREEN .. "+") or RED) .. number(gain) .. "|r)"
    else
        text = changes .. (changes == 1 and " change" or " changes") .. ", worth " .. GREEN .. "+" .. number(current.gain) .. "|r " .. unit
    end
    if current.hit then
        local mana = current.hit.kind == "mp5Casting"
        local what, sign = mana and "Mana per 5 while casting " or "Hit ", mana and "" or "%"
        local have, want = number(current.hit.have) .. sign, number(current.hit.want) .. sign
        if current.hit.short then
            text = text .. "  " .. RED .. what .. have .. " - " .. want .. " cannot be reached with what you have.|r"
        else
            text = text .. "  " .. what .. have .. " (" .. want .. " wanted)."
        end
    end
    for _, need in ipairs(not raid and current.needs or {}) do -- (a raid: said boss by boss, above)
        local name = ns.Loadout.NEED_NAMES[need.kind] or tostring(need.kind)
        name = string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
        if need.short then
            text = text .. "  " .. RED .. name .. " " .. number(need.have) .. " - " .. number(need.want) .. " cannot be reached with what you have.|r"
        else
            text = text .. "  " .. name .. " " .. number(need.have) .. " (" .. number(need.want) .. " wanted)."
        end
    end
    -- the set bonuses that count in this set, and the ones it gives up
    local counted, gone = {}, {}
    for _, set in ipairs(current.sets or {}) do
        for _, bonus in ipairs(set.bonuses) do
            if bonus.counted and bonus.on then
                counted[#counted + 1] = set.name .. " (" .. bonus.need .. ")"
            elseif bonus.counted and bonus.wasOn then
                gone[#gone + 1] = set.name .. " (" .. bonus.need .. ")"
            end
        end
    end
    if #counted > 0 then
        text = text .. "  " .. (#counted == 1 and "Set bonus counted: " or "Set bonuses counted: ") .. table.concat(counted, ", ") .. "."
    end
    if #gone > 0 then
        text = text .. "  " .. (#gone == 1 and "Set bonus given up: " or "Set bonuses given up: ") .. table.concat(gone, ", ") .. "."
    end
    if current.bis then
        local bis = current.bis
        if bis.paused then
            text = "BiS is not worked out in a fight: your own set is shown until it is over.  " .. text
        elseif bis.loading then
            text = "BiS is being worked out: the game has told " .. (bis.looked - bis.waiting) .. " of " .. bis.looked
                .. " pieces. Your own set is shown until it is done.  " .. text
        else
            text = "BiS: " .. bis.toGet .. (bis.toGet == 1 and " piece" or " pieces") .. " to get, " .. bis.have .. " you already have.  "
                .. ((bis.enchants or 0) > 0 and ("With the best enchant on " .. bis.enchants .. (bis.enchants == 1 and " slot" or " slots") .. " (+"
                    .. number(bis.enchantGain) .. " " .. tostring(unit) .. ", in the number).  ") or "") .. text
        end
        if bis.waiting > 0 and not bis.loading then
            text = text .. "  Still asking the game about " .. bis.waiting .. (bis.waiting == 1 and " piece." or " pieces.")
        end
    end
    local left = {}
    if current.leftOut.bind > 0 then
        left[#left + 1] = current.leftOut.bind .. " would bind when put on"
    end
    if current.leftOut.unusable > 0 then
        left[#left + 1] = current.leftOut.unusable .. " you cannot wear"
    end
    if #left > 0 then
        text = text .. GREY .. "   Left out: " .. table.concat(left, ", ") .. ".|r"
    end
    return text
end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------
local function showTooltip(self)
    local row = view and view.ready and view.rows[self.index]
    if not row or type(GameTooltip) ~= "table" then
        return
    end
    local shown = row.pick or row.current
    if not shown then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(shown.piece.link)
    if row.pick and view.role then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Worth for " .. view.role.name .. ": " .. number(row.pickScore) .. " " .. view.role.unit, 1, 0.82, 0)
        for index, part in ipairs(row.parts or {}) do
            if index > 6 then
                break
            end
            GameTooltip:AddDoubleLine("  " .. number(part.amount) .. " " .. part.label, number(part.worth), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        end
        if row.changed and row.current then
            GameTooltip:AddLine("Now on: " .. tostring(row.current.piece.name) .. " (" .. number(row.currentScore) .. ")", 0.6, 0.6, 0.6)
        end
    end
    local enchant = row.pick and ns.Enchants and ns.Enchants.ForSlot(view, row.slot) or nil
    if enchant then
        GameTooltip:AddLine(Window.EnchantWords(enchant, view.role and view.role.unit or ""), 0.6, 0.8, 1, true)
        GameTooltip:AddLine("  " .. tostring(enchant.best.how), 0.5, 0.5, 0.5, true)
    end
    local _, _, note = Window.RowText(row, true)
    if note ~= "" then
        GameTooltip:AddLine(note, 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine((row.changed and row.pick and "Right-click: put it on.  " or "") .. "Click: what would be better here, and what comes next below it.", 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

local function hideTooltip()
    if type(GameTooltip) == "table" then
        GameTooltip:Hide()
    end
end

local function text(parent, font, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    if width then
        fs:SetWidth(width)
    end
    fs:SetJustifyH(justify or "LEFT")
    if type(fs.SetWordWrap) == "function" then
        fs:SetWordWrap(false)
    end
    return fs
end

-- a menu: Blizzard's own dropdown; a client without it gets a button that walks through the choices
-- (`plain`: no template - a drop-down the window draws itself: the target's row, a chip)
local function menu(name, width, choices, selected, choose, parent, plain, title)
    parent = parent or frame
    local made, dropdown = pcall(CreateFrame, "DropdownButton", name, parent, not plain and "WowStyle1DropdownTemplate" or nil)
    if made and type(dropdown) == "table" and type(dropdown.SetupMenu) == "function" then
        dropdown:SetWidth(width)
        dropdown:SetupMenu(function(_, root)
            -- a choice `under` a name goes into that name's branch; under a list of names, into the branch
            -- of a branch (Raids > Hyjal Summit > its bosses). `dim`: its own branch is drawn grey.
            local branches = {}
            local heading = type(title) == "function" and title() or title
            if heading and type(root.CreateTitle) == "function" then
                root:CreateTitle(heading) -- (what is picked in this menu)
            end
            -- a branch that stands for ONE choice (a dungeon: the dungeon whole - `whole`) answers a click
            -- on its own line with that choice
            local list, wholeOf = choices(), {}
            for _, choice in ipairs(list) do
                if choice.whole and type(choice.under) == "table" then
                    wholeOf["\1" .. table.concat(choice.under, "\1")] = choice.key
                end
            end
            for _, choice in ipairs(list) do
                local into, at = root, ""
                local path = type(choice.under) == "table" and choice.under or (choice.under and { choice.under } or {})
                for depth, name in ipairs(path) do
                    at = at .. "\1" .. name
                    local branch = branches[at]
                    if branch == nil then
                        local key = wholeOf[at]
                        branch = into:CreateButton((choice.dim and depth == #path) and (GREY .. name .. "|r") or name, key and function()
                            ns.SafeCall(choose, key)
                        end or nil)
                        if type(branch) ~= "table" or type(branch.CreateRadio) ~= "function" then
                            branch = false -- a client whose buttons take no choices: the plain list
                        end
                        branches[at] = branch
                    end
                    if not branch then
                        break
                    end
                    into = branch
                end
                into:CreateRadio(choice.text, function()
                    return selected() == choice.key
                end, function()
                    ns.SafeCall(choose, choice.key)
                end)
            end
        end)
        dropdown.isMenu = true
        return dropdown
    end
    local button = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 20)
    button:SetScript("OnClick", function()
        ns.SafeCall(function()
            local list = choices()
            local at = 0
            for index, choice in ipairs(list) do
                if choice.key == selected() then
                    at = index
                end
            end
            local following = list[at % math.max(1, #list) + 1]
            if following then
                choose(following.key)
            end
        end)
    end)
    return button
end

Window.Menu, Window.Text = menu, text

local function roleChoices()
    local list = {}
    for _, key in ipairs(ns.Loadout.Roles()) do
        list[#list + 1] = { key = key, text = ns.Worth.ROLES[key].name }
    end
    return list
end

local function savePlace()
    local point, _, _, x, y = frame:GetPoint(1)
    if type(point) == "string" and type(x) == "number" and type(y) == "number" then
        ns.db.window = { point = point, x = x, y = y }
    end
end

-- where a slot stands, as on the character sheet: the anchor on the window, x, y, and its words - how
-- wide and on which side of the picture ("RIGHT": to its right; "LEFT": to its left; "UNDER": below it)
local function placeOf(slot)
    if slot.side == "left" then
        return "TOPLEFT", PAD, TOP - (slot.row - 1) * STEP, TEXT_W, "RIGHT"
    elseif slot.side == "right" then
        return "TOPRIGHT", -PAD, TOP - (slot.row - 1) * STEP, TEXT_W, "LEFT"
    elseif slot.side == "below" then
        -- a hunter's ammunition (left) and quiver (right), like a slot of each column one line further down
        if slot.row == 1 then
            return "TOPLEFT", PAD, BELOW_Y, TEXT_W, "RIGHT"
        end
        return "TOPRIGHT", -PAD, BELOW_Y, TEXT_W, "LEFT"
    end
    local x = HANDS_X + (slot.row - 1) * (ICON + HAND_GAP)
    if slot.row == 1 then
        return "TOPLEFT", x, HANDS_Y, HAND_TEXT_W, "LEFT"
    elseif slot.row == 2 then
        return "TOPLEFT", x, HANDS_Y, WIDTH - 2 * PAD, "UNDER"
    end
    return "TOPLEFT", x, HANDS_Y, HAND_TEXT_W, "RIGHT"
end
Window.PlaceOf = placeOf

-- one gear slot: the picture, a green edge for a change, the piece's name and its gain beside it
local function slotWidget(index, slot)
    local anchor, x, y, textWidth, wordsAt = placeOf(slot)
    local justify = wordsAt == "LEFT" and "RIGHT" or (wordsAt == "UNDER" and "CENTER" or "LEFT")
    local button = CreateFrame("Button", nil, frame)
    button:SetSize(ICON, ICON)
    button:SetPoint(anchor, frame, anchor, x, y)
    button.index = index
    button.edge = button:CreateTexture(nil, "BACKGROUND")
    button.edge:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    button.edge:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    button.edge:SetColorTexture(0.25, 0.88, 0.38, 1)
    -- the slot's own empty picture, as the character sheet has it
    button.empty = button:CreateTexture(nil, "BORDER")
    button.empty:SetAllPoints(button)
    local art = ns.Readable(_G.GetInventorySlotInfo, slot.token)
    if art and (type(art[2]) == "string" or type(art[2]) == "number") then
        button.empty:SetTexture(art[2])
    else
        button.empty:SetColorTexture(0.12, 0.13, 0.18, 1)
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(button)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.name = text(frame, "GameFontHighlightSmall", textWidth, justify)
    button.gain = text(frame, "GameFontHighlightSmall", textWidth, justify)
    -- "bank" across the picture's foot: the piece shown lies in your bank
    button.bank = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.bank:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 1)
    button.bank:SetText(GOLD .. "bank|r")
    button.bank:Hide()
    button.wordsAt = wordsAt
    if wordsAt == "LEFT" then
        button.name:SetPoint("TOPRIGHT", button, "TOPLEFT", -6, -4)
        button.gain:SetPoint("TOPRIGHT", button.name, "BOTTOMRIGHT", 0, -2)
    elseif wordsAt == "UNDER" then
        button.name:SetPoint("TOP", button, "BOTTOM", 0, -4)
        button.gain:SetPoint("TOP", button.name, "BOTTOM", 0, -2)
    else
        button.name:SetPoint("TOPLEFT", button, "TOPRIGHT", 6, -4)
        button.gain:SetPoint("TOPLEFT", button.name, "BOTTOMLEFT", 0, -2)
    end
    -- the slot's enchant square, on the picture's corner: what is on it (its picture; empty: nothing), a
    -- green edge where a better one exists; a click: the slot's enchants (UpgradeList.lua)
    local square = CreateFrame("Button", nil, button)
    square:SetSize(ENCHANT_SQUARE, ENCHANT_SQUARE)
    square:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 4, -4)
    if type(square.SetFrameLevel) == "function" and type(button.GetFrameLevel) == "function" then
        local level = ns.Number(button.GetFrameLevel, button)
        if level then
            square:SetFrameLevel(level + 2)
        end
    end
    square.slotId = slot.id
    square.edge = square:CreateTexture(nil, "BACKGROUND")
    square.edge:SetPoint("TOPLEFT", square, "TOPLEFT", -1, 1)
    square.edge:SetPoint("BOTTOMRIGHT", square, "BOTTOMRIGHT", 1, -1)
    square.back = square:CreateTexture(nil, "BORDER")
    square.back:SetAllPoints(square)
    square.back:SetColorTexture(0.05, 0.06, 0.09, 1)
    square.icon = square:CreateTexture(nil, "ARTWORK")
    square.icon:SetAllPoints(square)
    square.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    square:SetScript("OnEnter", function(self)
        ns.SafeCall(Window.EnchantSquareTooltip, self)
    end)
    square:SetScript("OnLeave", hideTooltip)
    square:SetScript("OnClick", function()
        ns.SafeCall(function()
            ns:Fire("SLOT_CLICKED", slot.id, "enchants")
        end)
    end)
    square:Hide()
    button.enchant = square
    button:SetScript("OnEnter", function(self)
        ns.SafeCall(showTooltip, self)
    end)
    button:SetScript("OnLeave", hideTooltip)
    -- a click: what you do not have that would be better here (UpgradeList.lua); a right-click: put this
    -- slot's pick on, as a right-click in a bag does
    if type(button.RegisterForClicks) == "function" then
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    button:SetScript("OnClick", function(_, mouse)
        ns.SafeCall(function()
            if mouse == "RightButton" then
                Window.EquipSlot(slot.id)
            else
                ns:Fire("SLOT_CLICKED", slot.id)
            end
        end)
    end)
    return button
end

-- the shirt's and the tabard's places: what is worn there, faded - a set leaves them as they are
local function otherWidget(slot)
    local anchor, x, y = placeOf(slot)
    local button = CreateFrame("Frame", nil, frame)
    button:SetSize(ICON, ICON)
    button:SetPoint(anchor, frame, anchor, x, y)
    button.slot = slot
    button.empty = button:CreateTexture(nil, "BORDER")
    button.empty:SetAllPoints(button)
    local art = ns.Readable(_G.GetInventorySlotInfo, slot.token)
    if art and (type(art[2]) == "string" or type(art[2]) == "number") then
        button.empty:SetTexture(art[2])
    else
        button.empty:SetColorTexture(0.12, 0.13, 0.18, 1)
    end
    button.empty:SetAlpha(0.5)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(button)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.icon:SetAlpha(0.3)
    button:EnableMouse(true)
    button:SetScript("OnEnter", function(self)
        ns.SafeCall(function()
            if type(GameTooltip) ~= "table" then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(slot.name, 1, 1, 1)
            GameTooltip:AddLine("Not gear: a set leaves it as it is.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
    end)
    button:SetScript("OnLeave", hideTooltip)
    return button
end

-- the target's boxes: what is typed counts only when it differs from what the box showed (leaving a
-- box as it was must not turn a preset's armor into "typed")
local function applyArmor(box)
    local wish = tonumber((box:GetText()))
    local target = view and view.model and view.model.target
    if target and wish ~= target.armor then
        ns.Loadout.SetTargetArmor(wish)
    end
end

local function applyResist(box)
    local wish = tonumber((box:GetText()))
    local target = view and view.model and view.model.target
    if target and wish ~= target.typedResist then
        ns.Loadout.SetTargetResist(nil, wish)
    end
end

-- "fight [3] min": how long the fight lasts, in minutes; empty takes the typed one back
local function applyFight(box)
    local minutes = tonumber((box:GetText()))
    local target = view and view.model and view.model.target
    if not target then
        return
    end
    if minutes == tonumber(Window.FightText(target)) then
        return -- left as it stood: nothing typed (a kill time shown as "4.1" is not 246 seconds typed)
    end
    ns.Loadout.SetFight(minutes and minutes > 0 and minutes * 60 or nil)
end

local function numberBox(name, width, letters, apply, parent)
    local box = CreateFrame("EditBox", name, parent or frame, "InputBoxTemplate")
    box:SetSize(width, 18)
    box:SetAutoFocus(false)
    box:SetMaxLetters(letters)
    box:SetScript("OnEnterPressed", function(self)
        ns.SafeCall(apply, self)
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        ns.SafeCall(apply, self)
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return box
end

local function applyHit(box)
    local role = ns.Loadout.RoleKey()
    local wish = tonumber((box:GetText()))
    if wish ~= ns.Loadout.MinHit(role) then
        ns.Loadout.SetMinHit(role, wish)
    end
end

------------------------------------------------------------------------
-- THE TOP OF THE WINDOW, as on the RuneLite plugin (the user, 2026-12-21: "the parameters section is
-- clunky, can we try to make it more like loadout lab in OSRS?" - asked how, his picks):
--   * the target is ONE ROW with the set's number on it; a click picks another;
--   * what you have set is a CHIP under it - the fight's length, the target's armor and resistance, the
--     hit (a healer: the mana per 5) and the resistance or defense the set must reach, the kind of
--     monster, the place - and only that: "+" adds one. A chip holds its own box to type in; its x (or a
--     right click) takes it back. Red: the set does not reach it.
--   * a TAB a role under the gear, each with its number: the role shown at once, the others worked out
--     one at a time a moment after the window was drawn (never in a fight).
-- A client without menus has no "+": every chip the role has is there.
------------------------------------------------------------------------
local CHIP_H, CHIP_GAP = 20, 6
local TARGET_Y, CHIPS_Y = -PAD - 26, -PAD - 56
local TAB_H = 22
local ROLE_SHORT = { melee = "Melee", ranged = "Ranged", caster = "Caster", healer = "Healer", tank = "Tank", cat = "Cat", bear = "Bear",
    regen = "Regen", weave = "In/out" }
for key, style in pairs(ns.Worth.STYLES) do
    ROLE_SHORT[key] = style.short -- a spec's way of playing: its tab says the spec
end
local NEED_SHORT = { fire = "Fire res", nature = "Nature res", frost = "Frost res", shadow = "Shadow res", arcane = "Arcane res",
    holy = "Holy res", defense = "Defense" }
local chips, chipOrder, pinned = {}, {}, {}
local tabs = {}
local top = { target = "", number = "" }

-- A DROP-DOWN'S LIST IS MADE WHEN IT OPENS - the game does that itself (DropdownButtonMixin:OpenMenu always
-- makes it anew). Every redraw used to make every menu's list as well: the target's row with every boss of
-- every dungeon, the pins with the worth of every piece you own, the buffs - all of it each time anything
-- changed, in one piece (the user's saved file, 2026-12-31: 65 to 155 ms a redraw). These drop-downs say
-- their own words (`words`), so a closed one needs nothing made. Only one that stands open is made again,
-- so its ticks follow. A drop-down without words of its own (Blizzard's look) shows its pick from the
-- list: it is made as before.
local function remenu(dropdown)
    if type(dropdown) ~= "table" or type(dropdown.GenerateMenu) ~= "function" then
        return
    end
    if dropdown.words and type(dropdown.IsMenuOpen) == "function" and not dropdown:IsMenuOpen() then
        Window.stats.menusKept = (Window.stats.menusKept or 0) + 1
        return
    end
    Window.stats.menusMade = (Window.stats.menusMade or 0) + 1
    dropdown:GenerateMenu()
end
local focusWanted, worker
local queue, waited = {}, 0
Window.chips, Window.tabs, Window.top = chips, tabs, top
Window.w = w -- the window's other widgets (the tests look at them)
Window.roleNumbers = {}
Window.TAB_WAIT, Window.TAB_STEP = 0.25, 0.1 -- seconds: after a draw before the other roles are begun, and between two of them
Window.TAB_BUDGET = 2 -- milliseconds a frame for another role's number: nobody waits for it, so it takes half the set's share

-- a frame of the window's own around a button: a dark fill and four thin edges
local function framed(button)
    local fill = button:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(button)
    fill:SetColorTexture(0.08, 0.09, 0.14, 0.9)
    button.edges = {}
    for index, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = button:CreateTexture(nil, "BORDER")
        if index <= 2 then
            edge:SetPoint(side .. "LEFT", button, side .. "LEFT", 0, 0)
            edge:SetPoint(side .. "RIGHT", button, side .. "RIGHT", 0, 0)
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side, button, "TOP" .. side, 0, 0)
            edge:SetPoint("BOTTOM" .. side, button, "BOTTOM" .. side, 0, 0)
            edge:SetWidth(1)
        end
        button.edges[index] = edge
    end
end

-- the edges' colour: "lit" (set by you: gold), "kills" (learned: green), "short" (not reached: red), nil (grey)
local function tint(button, state)
    button.tinted = state
    local r, g, b = 0.4, 0.4, 0.45
    if state == "short" then
        r, g, b = 1, 0.38, 0.38
    elseif state == "lit" then
        r, g, b = 1, 0.82, 0
    elseif state == "kills" then
        r, g, b = 0.25, 0.88, 0.38
    end
    for _, edge in ipairs(button.edges or {}) do
        edge:SetColorTexture(r, g, b, 1)
    end
end

-- a texture that is clear at its left end and the given colour at its right (where the client has no
-- gradients: the colour, thinner, all over)
local function fading(texture, r, g, b, alpha)
    if type(texture.SetGradient) == "function" and type(_G.CreateColor) == "function" then
        texture:SetColorTexture(1, 1, 1, 1)
        if pcall(texture.SetGradient, texture, "HORIZONTAL", _G.CreateColor(r, g, b, 0), _G.CreateColor(r, g, b, alpha)) then
            return
        end
    end
    texture:SetColorTexture(r, g, b, alpha * 0.6)
end

-- a boss's tab has no box: a fill that is solid at the window's edge and fades out away from it, a hairline
-- over and under it that fades the same way, and a mark of colour on the window's edge. The user, 2026-12-31:
-- "i like the tabs for bosses but they should ahve some artistic fade effect and be more uniform in width"
local function fadedTab(button)
    button.fade = button:CreateTexture(nil, "BACKGROUND")
    button.fade:SetAllPoints(button)
    button.lines = {}
    for index, side in ipairs({ "TOP", "BOTTOM" }) do
        local line = button:CreateTexture(nil, "BORDER")
        line:SetPoint(side .. "LEFT", button, side .. "LEFT", 0, 0)
        line:SetPoint(side .. "RIGHT", button, side .. "RIGHT", 0, 0)
        line:SetHeight(1)
        button.lines[index] = line
    end
    button.mark = button:CreateTexture(nil, "ARTWORK")
    button.mark:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
    button.mark:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    button.mark:SetWidth(2)
end

local function widthOf(fontString, words)
    local wide = fontString:GetStringWidth()
    return type(wide) == "number" and wide > 0 and wide or (#tostring(words or "") * 6)
end

-- who the window is drawn for: the view's role and target, or the role in use while there is no view
local function context()
    local ready = view ~= nil and view.ready == true
    local c = { roleKey = ready and view.roleKey or ns.Loadout.RoleKey() }
    c.role = ready and view.role or ns.Worth.ROLES[c.roleKey]
    c.model = ready and view.model or nil
    c.target = c.model and c.model.target or nil
    -- a tank's set by the attack table stands against a target too (its level): the row names it
    c.tank = ready and view.tank or nil
    c.raid = ready and view.raid or nil -- a whole raid: what a boss has of its own is not the window's to type
    c.named = c.target or (c.tank and c.tank.target) or c.raid or nil
    c.healer = ns.Worth.BaseOf(c.roleKey) == "healer"
    return c
end

-- A chip with a number to type. def = { key, label, unit, box (its global name), width, letters, apply(box),
-- clear(), state(c) -> set (nil: not this role's), the words in the box, tint, [label], [unit] }
local function valueChip(def)
    local chip = CreateFrame("Button", nil, frame)
    chip:SetHeight(CHIP_H)
    framed(chip)
    chip.def = def
    chip.label = text(chip, "GameFontHighlightSmall")
    chip.label:SetPoint("LEFT", chip, "LEFT", 7, 0)
    chip.box = numberBox(def.box, def.width, def.letters, def.apply, chip)
    chip.box:SetPoint("LEFT", chip.label, "RIGHT", 9, 0)
    chip.unit = text(chip, "GameFontHighlightSmall")
    chip.unit:SetPoint("LEFT", chip.box, "RIGHT", 3, 0)
    chip.clear = CreateFrame("Button", nil, chip)
    chip.clear:SetSize(14, CHIP_H)
    chip.clear:SetPoint("RIGHT", chip, "RIGHT", -2, 0)
    chip.clear.words = text(chip.clear, "GameFontDisableSmall")
    chip.clear.words:SetPoint("CENTER", chip.clear, "CENTER", 0, 0)
    chip.clear.words:SetText("x")
    local function clear()
        ns.SafeCall(function()
            pinned[def.key] = nil
            chip.box:ClearFocus()
            def.clear()
            Window.Refresh()
        end)
    end
    chip.clear:SetScript("OnClick", clear)
    if def.click then -- a chip a left click opens something from (the buys); the right click still takes it back
        chip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        chip:SetScript("OnClick", function(_, button)
            if button == "RightButton" then
                clear()
            else
                ns.SafeCall(def.click)
            end
        end)
    else
        chip:RegisterForClicks("RightButtonUp")
        chip:SetScript("OnClick", clear)
    end
    chip:SetScript("OnEnter", function(self)
        ns.SafeCall(function()
            if type(GameTooltip) ~= "table" then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(def.tip, 1, 1, 1, true)
            GameTooltip:AddLine("Type a number in it. The x, or a right click, takes it back."
                .. (def.clickTip and (" " .. def.clickTip) or ""), 0.5, 0.5, 0.5, true)
            GameTooltip:Show()
        end)
    end)
    chip:SetScript("OnLeave", hideTooltip)
    chips[def.key] = chip
    chipOrder[#chipOrder + 1] = chip
    return chip
end

-- a chip that is a menu (the kind of monster, the place)
local function choiceChip(key, name, choices, selected, choose, state)
    local chip = menu(name, 120, choices, selected, choose, nil, true)
    chip:SetHeight(CHIP_H)
    chip.choices, chip.selected, chip.state = choices, selected, state
    if chip.isMenu then
        framed(chip)
        chip.words = text(chip, "GameFontHighlightSmall")
        chip.words:SetPoint("LEFT", chip, "LEFT", 7, 0)
    end
    chips[key] = chip
    chipOrder[#chipOrder + 1] = chip
    return chip
end

local function pin(key)
    ns.SafeCall(function()
        pinned[key] = true
        focusWanted = key
        Window.Refresh()
    end)
end

local HITS_CHOICES = {
    { key = "physical", text = "Physical hits" }, { key = "magic", text = "Magic hits" }, { key = "off", text = "Not marked" },
}

-- what "+" offers: what this role can set
-- the box a loadout string is pasted into (the talent window's Export, a site's): Enter reads it
local pasteBox
function Window.TalentPaste()
    if not frame then
        return
    end
    if not pasteBox then
        local made, holder = pcall(CreateFrame, "Frame", "LoadoutLabForeverTalentPaste", frame)
        if not made or type(holder) ~= "table" then
            ns:Print("Paste it after '/ll talents '.")
            return
        end
        holder:SetSize(330, 46)
        holder:SetPoint("TOP", frame, "TOP", 0, -PAD - 82) -- under the chips
        if type(holder.SetFrameStrata) == "function" then
            holder:SetFrameStrata("DIALOG")
        end
        framed(holder)
        holder.words = text(holder, "GameFontHighlightSmall")
        holder.words:SetPoint("TOPLEFT", holder, "TOPLEFT", 8, -6)
        holder.words:SetText("Paste a talent loadout string, then Enter (Escape closes):")
        local box = CreateFrame("EditBox", "LoadoutLabForeverTalentString", holder, "InputBoxTemplate")
        box:SetSize(306, 18)
        box:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 12, 6)
        box:SetAutoFocus(false)
        box:SetScript("OnEnterPressed", function(self)
            local typed = self:GetText()
            self:ClearFocus()
            holder:Hide()
            if type(typed) == "string" and string.match(typed, "%S") then
                ns.SafeCall(Window.ChooseTalents, "string", typed)
            end
        end)
        box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            holder:Hide()
        end)
        holder.box = box
        pasteBox = holder
    end
    pasteBox.box:SetText("")
    pasteBox:Show()
    if type(pasteBox.box.SetFocus) == "function" then
        pasteBox.box:SetFocus()
    end
end

local function addMenu(_, root)
    local L = ns.Loadout
    local c = context()
    if c.target and not c.raid then
        root:CreateButton("Fight length", function() pin("fight") end)
        if not c.healer then
            root:CreateButton("Target's armor", function() pin("armor") end)
            root:CreateButton("Target's resistance", function() pin("resist") end)
        end
    end
    if c.role and c.role.hit then
        root:CreateButton("Hit at least", function() pin("hit") end)
    elseif c.role and c.role.atLeast then
        root:CreateButton("Mana per 5 at least", function() pin("hit") end)
    end
    local function branch(words)
        local made = root:CreateButton(words)
        return type(made) == "table" and type(made.CreateRadio) == "function" and made or root
    end
    local resists = not c.raid and branch("Resistance at least") or nil
    for _, kind in ipairs(resists and L.NEED_KINDS or {}) do
        if kind ~= "defense" then
            resists:CreateRadio(string.upper(string.sub(kind, 1, 1)) .. string.sub(kind, 2), function()
                return L.Need(kind) ~= nil or pinned[kind] == true
            end, function()
                pin(kind)
            end)
        end
    end
    if L.TANKS[c.roleKey] and not c.raid then
        root:CreateButton("Defense at least", function() pin("defense") end)
    end
    if L.HitsCount(view) and not c.raid then
        local hits = branch("The fight hits with")
        for _, choice in ipairs({ { "physical", "Physical" }, { "magic", "Magic" } }) do
            hits:CreateRadio(choice[2], function()
                return L.Hits() == choice[1]
            end, function()
                ns.SafeCall(L.SetHits, choice[1])
            end)
        end
    end
    if L.CanCapLevel() then
        root:CreateButton("Max level", function() pin("maxlevel") end)
    end
    if ns.Spend then -- what your gold buys: a budget for the best buys, and what consumables may cost an hour
        root:CreateButton("Max spend (best buys)", function() pin("spend") end)
        if c.model then
            root:CreateButton("Consumables: gold an hour", function() pin("supplies") end)
        end
    end
    -- a role the class does not show by default (a hunter's Mana regen): a tick adds its tab
    for _, extra in ipairs(L.OptionalRoles()) do
        local tick = type(root.CreateCheckbox) == "function" and root.CreateCheckbox or root.CreateRadio
        tick(root, "Role: " .. extra.name, function()
            return extra.on
        end, function()
            ns.SafeCall(L.SetRoleAdded, extra.key, not extra.on)
        end)
    end
    if ns.WorldBuffs and c.model and not raidTarget() then -- (they are the model's, and none of a raid's)
        buffMenu(branch("World buffs"))
    end
    if ns.WorldBuffs and c.model then -- (players' buffs and the enemy's debuffs: against a raid too)
        buffMenu(branch("Natural buffs"), "natural")
    end
    if c.model and ns.Model.UNITS[ns.Worth.BaseOf(L.RoleKey() or "") or ""] == "DPS" then -- how many enemies the number counts
        Window.EnemiesMenu(branch("Enemies in reach"))
    end
    if c.model and not ns.as then -- the talents the number is worked out with: yours, or a what-if build
        Window.TalentsMenu(branch("Talents (what-if)"))
    end
    if ns.Built and ns.Built.Races("WARRIOR") then -- yourself as another class at a level: a built character
        Window.AsMenu(branch("View as (what-if)"))
    end
    Window.PinsMenu(root, view)
    local against = branch("Against")
    for _, choice in ipairs(L.AgainstChoices()) do
        against:CreateRadio(choice.text, function()
            return (L.Against() or "any") == choice.key
        end, function()
            ns.SafeCall(L.SetAgainst, choice.key)
        end)
    end
    if ns.Place.Available() then
        local places = branch("Place")
        for _, choice in ipairs(L.PlaceChoices()) do
            places:CreateRadio(choice.text, function()
                return L.PlaceChoice() == choice.key
            end, function()
                ns.SafeCall(L.SetPlace, choice.key)
            end)
        end
    end
end

local function buildTop()
    local L = ns.Loadout
    -- the target's row
    w.target = menu("LoadoutLabForeverTarget", WIDTH - 2 * PAD, L.TargetChoices, L.TargetKey, L.ChooseTarget, nil, true, function()
        -- a heal lands on a friend: for a healer the pick is the fight, not an enemy
        return ns.Worth.BaseOf(L.RoleKey()) == "healer" and "The fight this set is for" or "Your target: the enemy this set is for"
    end)
    w.target:SetSize(WIDTH - 2 * PAD, 24)
    w.target:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, TARGET_Y)
    if w.target.isMenu then
        framed(w.target)
        tint(w.target, "lit")
        w.target.words = text(w.target, "GameFontNormal")
        w.target.words:SetPoint("LEFT", w.target, "LEFT", 8, 0)
        w.target.number = text(w.target, "GameFontHighlight")
        w.target.number:SetPoint("RIGHT", w.target, "RIGHT", -8, 0)
        -- the name gives way to the number (which may carry its share of the best logged kill): cut short, never under it
        w.target.words:SetPoint("RIGHT", w.target.number, "LEFT", -10, 0)
        if w.target.words.SetJustifyH then
            w.target.words:SetJustifyH("LEFT")
        end
        if w.target.words.SetWordWrap then
            w.target.words:SetWordWrap(false)
        end
    end
    -- the number's row says what the number is
    w.target:SetScript("OnEnter", function(self)
        ns.SafeCall(function()
            if type(GameTooltip) ~= "table" or not (view and view.ready and view.role) then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Click to pick a target", 1, 0.82, 0)
            GameTooltip:AddLine(Window.Disclaimer(view.role.unit), 0.8, 0.8, 0.8, true)
            -- the best logged kill the row sets the number against
            local picked = Window.PickedBoss(view)
            for _, line in ipairs(ns.Logs and ns.Logs.Lines(top.logged, picked and (picked.enemies or 1) or view.enemies) or {}) do
                GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true)
            end
            -- how far luck moves the number
            for _, line in ipairs(Window.LuckLines(view)) do
                GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end)
    end)
    w.target:SetScript("OnLeave", function()
        if type(GameTooltip) == "table" then
            GameTooltip:Hide()
        end
    end)
    -- "Drops here": what the target's place has that beats this set, every slot together - a button of its
    -- own before the chips, there while the target is a raid, a dungeon or a boss of one (UpgradeList.lua)
    w.here = CreateFrame("Button", "LoadoutLabForeverHere", frame)
    w.here:SetHeight(CHIP_H)
    framed(w.here)
    tint(w.here, "kills")
    w.here.words = text(w.here, "GameFontHighlightSmall")
    w.here.words:SetPoint("LEFT", w.here, "LEFT", 7, 0)
    w.here.words:SetText("Drops here")
    w.here:SetScript("OnClick", function()
        ns.SafeCall(function()
            ns:Fire("HERE_CLICKED")
        end)
    end)
    w.here:SetScript("OnEnter", function(self)
        ns.SafeCall(function()
            local here = ns.Loadout.Here()
            if type(GameTooltip) ~= "table" or not here then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("What " .. tostring(here.name) .. " has that beats this set", 1, 1, 1, true)
            GameTooltip:AddLine("Every slot in one list, the biggest gain first. Your set stays your own gear.", 0.5, 0.5, 0.5, true)
            GameTooltip:Show()
        end)
    end)
    w.here:SetScript("OnLeave", hideTooltip)
    w.here:Hide()
    -- the chips, in the order they stand in
    valueChip({ key = "fight", label = "Fight", unit = "min", box = "LoadoutLabForeverFight", width = 30, letters = 4, apply = applyFight,
        tip = "How long the fight lasts, in minutes: the mana bar, the potions and the long cooldowns are counted over it.",
        clear = function() L.SetFight(nil) end,
        state = function(c)
            if not c.target or c.raid then
                return nil
            end
            local from = c.target.fightFrom
            return from ~= "preset", Window.FightText(c.target), from == "kills" and "kills" or (from == "typed" and "lit" or nil)
        end })
    valueChip({ key = "armor", label = "Armor", box = "LoadoutLabForeverArmor", width = 46, letters = 5, apply = applyArmor,
        tip = "The target's armor.",
        clear = function() L.SetTargetArmor(nil) end,
        state = function(c)
            if not c.target or c.healer or c.raid then
                return nil
            end
            local typed = c.target.armorFrom == "typed"
            return typed, number(c.target.armor), typed and "lit" or nil
        end })
    valueChip({ key = "resist", label = "Resists", box = "LoadoutLabForeverResist", width = 36, letters = 4, apply = applyResist,
        tip = "The target's resistance to your spells (every school).",
        clear = function() L.SetTargetResist(nil, nil) end,
        state = function(c)
            if not c.target or c.healer or c.raid then
                return nil
            end
            local typed = c.target.typedResist
            return typed ~= nil, typed and number(typed) or "", typed and "lit" or nil
        end })
    valueChip({ key = "hit", label = "Hit", unit = "%", box = "LoadoutLabForeverHit", width = 34, letters = 4, apply = applyHit,
        tip = "What the set must reach: a chance to hit - for a healing set, the mana per 5 while casting.",
        clear = function() L.SetMinHit(L.RoleKey(), nil) end,
        state = function(c)
            if not (c.role and (c.role.hit or c.role.atLeast)) then
                return nil
            end
            local wish = L.MinHit(c.roleKey)
            local short = view and view.ready and view.hit and view.hit.short
            return wish ~= nil, wish and number(wish) or "", short and "short" or (wish and "lit" or nil),
                c.role.hit and "Hit" or "Mana per 5", c.role.hit and "%" or ""
        end })
    for _, kind in ipairs(L.NEED_KINDS) do
        local name = L.NEED_NAMES[kind]
        valueChip({ key = kind, label = NEED_SHORT[kind], box = "LoadoutLabForeverNeed" .. string.upper(string.sub(kind, 1, 1)) .. string.sub(kind, 2),
            width = 34, letters = 4,
            tip = "What the set must reach: " .. name .. ". Kept with the boss when the target is one.",
            apply = function(box)
                local wish = tonumber((box:GetText()))
                if wish ~= L.Need(kind) then
                    L.SetNeed(kind, wish)
                end
            end,
            clear = function() L.SetNeed(kind, nil) end,
            state = function(c)
                if c.raid or (kind == "defense" and not L.TANKS[c.roleKey]) then
                    return nil
                end
                local want, short = L.Need(kind), false
                for _, need in ipairs(view and view.ready and view.needs or {}) do
                    short = short or (need.kind == kind and need.short)
                end
                return want ~= nil, want and number(want) or "", short and "short" or (want and "lit" or nil)
            end })
    end
    -- what the fight hits with (where survival is in the number: a tank's set, a set against a player)
    w.hits = choiceChip("hits", "LoadoutLabForeverHits", function()
        return HITS_CHOICES
    end, function()
        return L.Hits() or "off"
    end, function(key)
        L.SetHits(key ~= "off" and key or nil)
    end, function()
        if not L.HitsCount(view) or view.raid then
            return nil
        end
        return L.Hits() ~= nil, "", "lit"
    end)
    -- who the set is for, where it is not you: a built character (Built.lua). Its level is the box; the x
    -- makes you yourself again
    valueChip({ key = "aslevel", label = "As", box = "LoadoutLabForeverAsLevel", width = 24, letters = 2,
        tip = ns.Built.NOTE .. " BiS only.",
        apply = function(box)
            local wish, as = tonumber((box:GetText())), ns.as
            if wish and as and wish ~= as.level then
                Window.ChooseAs(as.class, as.race, wish)
            end
        end,
        clear = function() Window.ChooseAs(nil) end,
        state = function()
            local as = ns.as
            if not as then
                return nil
            end
            return true, tostring(as.level), "lit", "As: " .. tostring(as.raceName) .. " " .. tostring(as.className)
                .. (as.gear and " in their gear" or "") .. ", level"
        end })
    -- below the highest level: the level the lists stop at (a twink: your own)
    valueChip({ key = "maxlevel", label = "Max level", box = "LoadoutLabForeverMaxLevel", width = 24, letters = 2,
        tip = "Nothing that needs a higher level is listed: your own level for a character that stays where it is, a higher one to "
            .. "plan ahead. Without it: up to five levels above yours, in grey.",
        apply = function(box)
            local wish = tonumber((box:GetText()))
            if wish ~= L.MaxLevel() then
                L.SetMaxLevel(wish)
            end
        end,
        clear = function() L.SetMaxLevel(nil) end,
        state = function()
            if not L.CanCapLevel() then
                return nil
            end
            local cap = L.MaxLevel()
            return cap ~= nil, cap and tostring(cap) or "", cap and "lit" or nil
        end })
    -- what your gold buys (Spend.lua): a budget, and the side panel marks the best buys within it
    valueChip({ key = "spend", label = "Spend", unit = "g", box = "LoadoutLabForeverSpend", width = 40, letters = 7,
        tip = "A budget in gold. The Best buys list marks what gains the most within it: bind-on-equip and crafted pieces, "
            .. "and enchants by their materials - at your price addon's prices, what you hold taken off. Nothing in the set changes.",
        clickTip = "A click opens the list.",
        click = function() ns:Fire("BUYS_CLICKED") end,
        apply = function(box)
            local wish = tonumber((box:GetText()))
            wish = wish and wish > 0 and wish or nil
            if (wish and string.format("%.10g", wish) or "") ~= ns.Spend.Typed("spend") then
                ns.Spend.SetBudget(wish)
                if wish and ns.UpgradeList and not (ns.UpgradeList.IsShown() and ns.UpgradeList.slot == "buys") then
                    ns.UpgradeList.OpenBuys()
                end
            end
        end,
        clear = function() ns.Spend.SetBudget(nil) end,
        state = function()
            if not ns.Spend then
                return nil
            end
            local typed = ns.Spend.Typed("spend")
            return typed ~= "", typed, typed ~= "" and "lit" or nil
        end })
    -- and what the consumables under the gear may cost for an hour of fights
    valueChip({ key = "supplies", label = "Consumables", unit = "g/h", box = "LoadoutLabForeverSupplies", width = 34, letters = 6,
        tip = "What the consumables under the gear may cost an hour, in gold: each one's price times how often it is used up in an "
            .. "hour. Only what fits together is picked, the most gained per gold first; one without a price is left out. "
            .. "Potions and runes are not under it. '/ll supplies' lists what each costs.",
        apply = function(box)
            local wish = tonumber((box:GetText()))
            wish = wish and wish > 0 and wish or nil
            if (wish and string.format("%.10g", wish) or "") ~= ns.Spend.Typed("supplies") then
                ns.Spend.SetSuppliesCap(wish)
            end
        end,
        clear = function() ns.Spend.SetSuppliesCap(nil) end,
        state = function(c)
            if not ns.Spend or not c.model then
                return nil
            end
            local typed = ns.Spend.Typed("supplies")
            return typed ~= "", typed, typed ~= "" and "lit" or nil
        end })
    -- a whole raid: how many pieces are carried for swaps - always there; red where a boss goes without
    valueChip({ key = "swaps", label = "Swaps", box = "LoadoutLabForeverSwaps", width = 26, letters = 2,
        tip = "A whole raid: how many pieces you carry to swap in for single bosses, beside the one set you wear. No limit ("
            .. INFINITY .. ") until you type one.",
        apply = function(box)
            local wish = tonumber((box:GetText())) -- (the sign, or nothing: no number of your own)
            local count, typed = L.Swaps()
            if wish ~= (typed and count or nil) then
                L.SetSwaps(wish)
            end
        end,
        clear = function() L.SetSwaps(nil) end,
        state = function(c)
            if not c.raid then
                return nil
            end
            return true, c.raid.typed and number(c.raid.budget) or INFINITY, #c.raid.short > 0 and "short" or (c.raid.typed and "lit" or nil)
        end })
    w.against = choiceChip("against", "LoadoutLabForeverAgainst", L.AgainstChoices, function()
        return L.Against() or "any"
    end, L.SetAgainst, function()
        -- yours, or the target's own kind (a boss whose kind is known): lit only where you chose it
        return L.AgainstFor() ~= nil, "vs ", L.Against() ~= nil and "lit" or nil
    end)
    w.place = choiceChip("place", "LoadoutLabForeverPlace", L.PlaceChoices, L.PlaceChoice, L.SetPlace, function()
        if not ns.Place.Available() then
            return nil
        end
        return true, "", L.PlaceChoice() ~= "here" and "lit" or nil
    end)
    -- the world buffs counted: a chip while one is ticked; its own menu ticks and unticks (WorldBuffs.lua)
    local hasBuffs, buffs = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverBuffs", frame)
    if ns.WorldBuffs and hasBuffs and type(buffs) == "table" and type(buffs.SetupMenu) == "function" then
        buffs:SetHeight(CHIP_H)
        framed(buffs)
        buffs.words = text(buffs, "GameFontHighlightSmall")
        buffs.words:SetPoint("LEFT", buffs, "LEFT", 7, 0)
        buffs:SetupMenu(function(_, root)
            buffMenu(root)
        end)
        buffs.isMenu = true
        buffs.custom = function()
            local words, colour = Window.BuffWords()
            return words ~= nil, words, colour
        end
        chips.buffs = buffs
        chipOrder[#chipOrder + 1] = buffs
    end
    -- the natural buffs' section (the user, 2026-12-23: "a section for world buffs, and another for natural
    -- buffs"): players' buffs on you and debuffs on the enemy, a chip and a menu of their own
    local hasNatural, natural = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverNatural", frame)
    if ns.WorldBuffs and hasNatural and type(natural) == "table" and type(natural.SetupMenu) == "function" then
        natural:SetHeight(CHIP_H)
        framed(natural)
        natural.words = text(natural, "GameFontHighlightSmall")
        natural.words:SetPoint("LEFT", natural, "LEFT", 7, 0)
        natural:SetupMenu(function(_, root)
            buffMenu(root, "natural")
        end)
        natural.isMenu = true
        natural.custom = function()
            local words, colour = Window.BuffWords("natural")
            return words ~= nil, words, colour
        end
        chips.natural = natural
        chipOrder[#chipOrder + 1] = natural
    end
    -- Solo or with a tank (Loadout.BeingHit): a chip for a role with a front and a back; its menu has both
    local hasSolo, solo = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverSolo", frame)
    if hasSolo and type(solo) == "table" and type(solo.SetupMenu) == "function" then
        solo:SetHeight(CHIP_H)
        framed(solo)
        solo.words = text(solo, "GameFontHighlightSmall")
        solo.words:SetPoint("LEFT", solo, "LEFT", 7, 0)
        solo:SetupMenu(function(_, root)
            local function said()
                if type(ns.cdb) == "table" then
                    return ns.cdb.tanking
                end
                return nil
            end
            root:CreateRadio("Solo: it faces you (parries; no Backstab)", function() return said() == true end, function()
                ns.SafeCall(L.SetTanking, true)
            end)
            root:CreateRadio("With a tank: you stand behind it", function() return said() == false end, function()
                ns.SafeCall(L.SetTanking, false)
            end)
            root:CreateRadio("As the role has it", function() return said() == nil end, function()
                ns.SafeCall(L.SetTanking, nil)
            end)
        end)
        solo.isMenu = true
        solo.custom = function()
            local key = L.RoleKey()
            if not L.CanSolo(key) then
                return false
            end
            local chosen
            if type(ns.cdb) == "table" then
                chosen = ns.cdb.tanking
            end
            return true, L.BeingHit(key) and "Solo" or "With a tank", chosen ~= nil and "lit" or nil
        end
        chips.solo = solo
        chipOrder[#chipOrder + 1] = solo
    end
    -- A TANK'S TWO BUTTONS (his pick, 2026-12-29: "Buttons on the tank tab"): Mitigation | Damage, side by
    -- side in the chips' row, on a tank's tab only - the one chosen lit (Loadout.TankMode)
    for _, def in ipairs({
        { key = "mitigation", name = "LoadoutLabForeverTankMitigation", words = "Mitigation",
            tip = "The set that takes the most to kill: effective health." },
        { key = "damage", name = "LoadoutLabForeverTankDamage", words = "Damage",
            tip = "The set that does the most damage while keeping a share of the mitigation set's effective health (85%; '/ll tank floor <per cent>'). Damage, not threat. Your shield stays." },
    }) do
        local button = CreateFrame("Button", def.name, frame)
        button:SetHeight(CHIP_H)
        framed(button)
        button.words = text(button, "GameFontHighlightSmall")
        button.words:SetPoint("LEFT", button, "LEFT", 7, 0)
        button:SetScript("OnClick", function()
            ns.SafeCall(L.SetTankMode, def.key)
        end)
        button:SetScript("OnEnter", function(self)
            if type(GameTooltip) == "table" then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(def.words .. " heavy", 1, 0.82, 0)
                GameTooltip:AddLine(def.tip, 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", hideTooltip)
        button.custom = function()
            if not L.TANKS[L.RoleKey() or ""] then
                return false
            end
            return true, def.words, L.TankMode() == def.key and "lit" or nil
        end
        chips["tank" .. def.key] = button
        chipOrder[#chipOrder + 1] = button
    end
    -- A HEALER'S TWO BUTTONS (his pick, 2026-12-30: "Buttons + a number drop-down"): One target | Raid, side
    -- by side on a healer's tab only, the one chosen lit (Loadout.HealMode) - and, with Raid on, how many
    -- players are hurt at once: a drop-down that lists 2 to 5 (Loadout.Hurt; never a click-to-cycle)
    local function healing()
        return ns.Worth.BaseOf(L.RoleKey() or "") == "healer"
    end
    for _, def in ipairs({
        { key = "one", name = "LoadoutLabForeverHealOne", words = "One target", head = "Healing one target",
            tip = "Every heal heals one player: the set for healing a tank, or alone." },
        { key = "raid", name = "LoadoutLabForeverHealRaid", words = "Raid", head = "Raid healing",
            tip = "Several players are hurt at once (the number beside it). A heal that lands on several - Chain Heal, Prayer of Healing, Wild Growth - counts once for each of them it reaches, as its own words say. A heal on one player counts as ever." },
    }) do
        local button = CreateFrame("Button", def.name, frame)
        button:SetHeight(CHIP_H)
        framed(button)
        button.words = text(button, "GameFontHighlightSmall")
        button.words:SetPoint("LEFT", button, "LEFT", 7, 0)
        button:SetScript("OnClick", function()
            ns.SafeCall(L.SetHealMode, def.key)
        end)
        button:SetScript("OnEnter", function(self)
            if type(GameTooltip) == "table" then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(def.head, 1, 0.82, 0)
                GameTooltip:AddLine(def.tip, 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", hideTooltip)
        button.custom = function()
            if not healing() then
                return false
            end
            return true, def.words, L.HealMode() == def.key and "lit" or nil
        end
        chips["heal" .. def.key] = button
        chipOrder[#chipOrder + 1] = button
    end
    local hasHurt, hurt = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverHurt", frame)
    if hasHurt and type(hurt) == "table" and type(hurt.SetupMenu) == "function" then
        hurt:SetHeight(CHIP_H)
        framed(hurt)
        hurt.words = text(hurt, "GameFontHighlightSmall")
        hurt.words:SetPoint("LEFT", hurt, "LEFT", 7, 0)
        hurt:SetupMenu(function(_, root)
            Window.HurtMenu(root)
        end)
        hurt.isMenu = true
        hurt.custom = function()
            return healing() and L.HealMode() == "raid", "Hurt: " .. L.Hurt(), nil
        end
        chips.hurt = hurt
        chipOrder[#chipOrder + 1] = hurt
    end
    -- how many enemies are in reach (Loadout.Enemies; the user, 2026-12-31: "Add Enemies in reach"): a drop-down
    -- that lists every choice - as the logs show, 1, 2, 3, 4 (never a click-to-cycle). Like every chip it is
    -- there once something is set - your own count, or a boss the logs show with more than one enemy; until
    -- then the choice is under '+' ("Enemies in reach")
    local hasEnemies, enemies = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverEnemies", frame)
    if hasEnemies and type(enemies) == "table" and type(enemies.SetupMenu) == "function" then
        enemies:SetHeight(CHIP_H)
        framed(enemies)
        enemies.words = text(enemies, "GameFontHighlightSmall")
        enemies.words:SetPoint("LEFT", enemies, "LEFT", 7, 0)
        enemies:SetupMenu(function(_, root)
            Window.EnemiesMenu(root)
        end)
        enemies.isMenu = true
        enemies.custom = function()
            if ns.Model.UNITS[ns.Worth.BaseOf(L.RoleKey() or "") or ""] ~= "DPS" then
                return false
            end
            local count, from = L.Enemies()
            return from ~= nil, "Enemies: " .. count .. (from == "logs" and " (logs)" or ""), count >= 2 and "lit" or nil
        end
        chips.enemies = enemies
        chipOrder[#chipOrder + 1] = enemies
    end
    -- the sources ticked (Upgrades.SOURCES): a chip that is always there; its menu ticks and unticks
    local hasSources, sources = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverSources", frame)
    if hasSources and type(sources) == "table" and type(sources.SetupMenu) == "function" then
        sources:SetHeight(CHIP_H)
        framed(sources)
        sources.words = text(sources, "GameFontHighlightSmall")
        sources.words:SetPoint("LEFT", sources, "LEFT", 7, 0)
        sources:SetupMenu(function(_, root)
            Window.SourcesMenu(root)
        end)
        sources.isMenu = true
        sources.custom = function()
            local words = ns.Upgrades.SourcesWords()
            return true, words and ("Sources: " .. words) or "Sources", words and "lit" or nil
        end
        chips.sources = sources
        chipOrder[#chipOrder + 1] = sources
    end
    -- the talents the set is worked out with, where they are not yours: a what-if (Window.TalentsMenu), lit
    local hasTalents, talents = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverTalents", frame)
    if hasTalents and type(talents) == "table" and type(talents.SetupMenu) == "function" then
        talents:SetHeight(CHIP_H)
        framed(talents)
        talents.words = text(talents, "GameFontHighlightSmall")
        talents.words:SetPoint("LEFT", talents, "LEFT", 7, 0)
        talents:SetupMenu(function(_, root)
            Window.TalentsMenu(root)
        end)
        talents.isMenu = true
        talents.custom = function()
            -- (a chip is what you have set: with your own talents there is none - "+" has the choices)
            local what = ns.Talents.WhatIf()
            return what ~= nil, what and ("Talents: " .. tostring(what.label) .. " (what-if)") or "", "lit"
        end
        chips.talents = talents
        chipOrder[#chipOrder + 1] = talents
    end
    -- "+"
    local made, add = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverAdd", frame)
    if made and type(add) == "table" and type(add.SetupMenu) == "function" then
        add:SetSize(CHIP_H + 2, CHIP_H)
        framed(add)
        tint(add, nil)
        add.words = text(add, "GameFontNormal")
        add.words:SetPoint("CENTER", add, "CENTER", 0, 0)
        add.words:SetText("+")
        add:SetupMenu(addMenu)
        w.add = add
    end
    -- a tab a role
    for index = 1, 5 do
        local tab = CreateFrame("Button", "LoadoutLabForeverRoleTab" .. index, frame)
        tab:SetHeight(TAB_H)
        framed(tab)
        tab.words = text(tab, "GameFontHighlightSmall")
        tab.words:SetPoint("CENTER", tab, "CENTER", 0, 0)
        tab:SetScript("OnClick", function(self)
            if self.key then
                ns.SafeCall(L.SetRole, self.key)
            end
        end)
        tab:SetScript("OnEnter", function(self)
            ns.SafeCall(function()
                local role = self.key and ns.Worth.ROLES[self.key]
                if not role or type(GameTooltip) ~= "table" then
                    return
                end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(role.name, 1, 0.82, 0)
                local known = self.known
                GameTooltip:AddLine(known and ("Your best set: " .. number(known.number) .. " " .. tostring(known.unit)) or "Its number is being worked out.",
                    1, 1, 1, true)
                GameTooltip:Show()
            end)
        end)
        tab:SetScript("OnLeave", hideTooltip)
        tabs[index] = tab
    end
    -- the other roles' numbers, one at a time
    worker = CreateFrame("Frame", nil, frame)
    worker:Hide()
    worker:SetScript("OnUpdate", function(self, elapsed)
        if ns.inCombat or ns.Job.Running("view") or ns.Job.Running("tab") then
            return -- (one sum at a time: the set shown first, then a role's number after another)
        end
        waited = waited + (type(elapsed) == "number" and elapsed or 0)
        if waited < 0 then
            return
        end
        local key = table.remove(queue, 1)
        if not key then
            self:Hide()
            return
        end
        waited = -Window.TAB_STEP
        ns.SafeCall(function()
            local began = Window.Clock()
            -- a role's number is a whole sum of its own: a job too, a few milliseconds a frame
            ns.Job.Run("tab", function()
                return ns.Loadout.NumberFor(key)
            end, function(ok, value, unit)
                Window.Timed("tab", began, Window.Clock())
                if ok and type(value) == "number" then
                    Window.roleNumbers[key] = { number = value, unit = unit }
                    Window.DrawTabs()
                end
            end, ns.Loadout.Abandon, Window.TAB_BUDGET)
        end)
    end)
end

-- the tabs: the role shown in gold with its number, the others with theirs once it is known
function Window.DrawTabs()
    local roles = ns.Loadout.Roles()
    local c = context()
    local chosen = ns.Loadout.RoleKey()
    local wide = math.min(130, (WIDTH - 2 * PAD - (#roles - 1) * CHIP_GAP) / math.max(1, #roles))
    local mine = view and view.ready and select("#", ns.Loadout.NumberOf(view)) > 0 and { ns.Loadout.NumberOf(view) } or nil
    for index, tab in ipairs(tabs) do
        local key = roles[index]
        tab.key = key
        tab:SetShown(key ~= nil)
        if key then
            -- LIT BY WHAT IS CHOSEN, at once (the user, 2026-12-29: "i'm having trouble clicking the healing tab" -
            -- it was lit only when its set had been worked out): until the set shown is that tab's, "..."
            local lit = key == chosen
            local known = Window.roleNumbers[key]
            if lit then
                known = c.roleKey == key and mine and type(mine[1]) == "number" and { number = mine[1], unit = mine[2] } or nil
            end
            local waits = lit and c.roleKey ~= key
            tab.lit, tab.known = lit, known
            tab.words:SetText((lit and GOLD or "") .. (ROLE_SHORT[key] or key) .. (known and (" " .. number(known.number)) or (waits and " ..." or "")) .. (lit and "|r" or ""))
            tint(tab, lit and "lit" or nil)
            tab:SetWidth(wide)
            tab:ClearAllPoints()
            tab:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + (index - 1) * (wide + CHIP_GAP), PAD + CONSUME + 10)
        end
    end
end

-- the other roles are worked out again: what was drawn has changed
local function queueRoles()
    if view and view.bis then
        Window.DrawTabs() -- (BiS: the other roles' numbers stay your own - working each out of the whole list is not done behind you)
        return
    end
    Window.roleNumbers = {}
    queue, waited = {}, -Window.TAB_WAIT
    local c = context()
    for _, key in ipairs(ns.Loadout.Roles()) do
        if key ~= c.roleKey then
            queue[#queue + 1] = key
        end
    end
    if worker then
        worker:SetShown(#queue > 0)
    end
    Window.DrawTabs()
end

-- three views, side by side: what is with you, that and the bank, the best of everything - lit by what is
-- chosen, at once
function Window.TintModes()
    local L = ns.Loadout
    local showing = L.Mode() == "bis" and "bis" or (L.UseBank() and "bank" or "me")
    for key, button in pairs({ me = w.withMe, bank = w.mine, bis = w.bis }) do
        if button then
            tint(button, showing == key and "lit" or nil)
        end
    end
end

-- WHILE A SUM IS UNDER WAY (the user, 2026-12-29: "maybe some better loading indicators"). A sum that takes
-- longer than a blink (Window.VEIL_AFTER) puts a veil over the gear - what is shown there is the last set,
-- not the one asked for - with how far it is: a raid's fights, then its swaps. The number's place says
-- "working..." too. Clicks pass through the veil.
Window.VEIL_AFTER = 0.2
function Window.WorkingWords(progress)
    if type(progress) == "table" and (progress.of or 0) > 1 then
        if progress.done <= progress.of then
            return "Working it out: fight " .. math.max(1, progress.done) .. " of " .. progress.of .. "..."
        end
        return "Working it out: what to swap for each boss..."
    end
    return "Working it out..."
end

local workedFor = 0
function Window.Busy(elapsed)
    if not w.veil then
        return
    end
    -- (only where what is shown is NOT what was asked for - a choice of yours. News has the same set worked
    -- out again under what is shown: "working..." beside the name says so, and nothing is hidden)
    if Window.working == true and Window.asked and frame and frame:IsShown() then
        workedFor = workedFor + (elapsed or 0)
        if workedFor >= Window.VEIL_AFTER then
            w.veil.words:SetText(Window.WorkingWords(ns.Loadout.progress))
            w.veil:Show()
            if w.target and w.target.isMenu and w.target.number then
                w.target.number:SetText(GOLD .. "working...|r")
            end
        end
    else
        workedFor = 0
        w.veil:Hide()
    end
end

local function drawTop()
    local L = ns.Loadout
    local c = context()
    -- the row: whom the set is against (no target: the role), and the set's number
    -- (a choice of yours whose sum is not made yet - Window.asked: the row is the tab you picked, at once)
    local roleNow = Window.asked and L.RoleKey() or c.roleKey
    top.target, top.number, top.menus = ROLE_SHORT[roleNow] or tostring(roleNow), "", w.add ~= nil
    top.prefix = ""
    if c.named then
        local key = L.TargetKey()
        for _, choice in ipairs(L.TargetChoices()) do
            if choice.key == key then
                top.target = choice.label or choice.text
                -- the row says what it names: the enemy the set is for (a healer's: the fight)
                top.prefix = ns.Worth.BaseOf(roleNow) == "healer" and "Fight: " or "Target: "
            end
        end
    end
    local value, unit = L.NumberOf(view)
    top.logged = nil
    if type(value) == "number" then
        top.number = number(value) .. " " .. tostring(unit)
        -- a tank's set, damage heavy: its damage, and the health it keeps of the mitigation set's
        local heavy = view and view.tankDamage or nil
        if type(heavy) == "table" and type(heavy.set) == "number" and (heavy.mitigation or 0) > 0 then
            top.number = top.number .. " " .. ns.Logs.DOT .. " " .. number(heavy.ehp) .. " effective health ("
                .. math.floor(heavy.ehp / heavy.mitigation * 100 + 0.5) .. "% of the mitigation set's " .. number(heavy.mitigation) .. ")"
        elseif type(heavy) == "table" and heavy.why then
            top.number = top.number .. " (no damage number: " .. tostring(heavy.why) .. ")"
        end
        -- BiS: its number, and beside it your own best's - the one the window last showed for this role
        if view and view.bis and not view.bis.loading then
            local yours = Window.mineNumbers[c.roleKey or ""]
            -- (with the best enchants on: what they add is in the number)
            top.number = "BiS " .. number(value + (view.bis.enchantGain or 0)) .. " " .. tostring(unit) .. (yours and (" (yours " .. number(yours) .. ")") or "")
        elseif c.roleKey then
            Window.mineNumbers[c.roleKey] = value
        end
        -- against a raid boss: the number as a share of the best logged kill of it by this tab's spec
        -- (Logs.lua; the user, 2026-12-27: "show the 100 parse in a fight is this much dps and set that as
        -- like the max percentile" - his pick: on the target row)
        local parse = ns.Logs and ns.Logs.Of(view) or nil
        local shown = value + (view.bis and not view.bis.loading and view.bis.enchantGain or 0)
        -- (a best logged kill is a lucky one: it is your luckiest fight that is set against it - Logs.RowWords)
        local luck = parse and type(parse.luck) == "number" and L.Luck(view) or nil
        local said = parse and ns.Logs.RowWords(shown, parse, luck and (shown + parse.luck * luck.sd) or nil) or nil
        if said then
            top.number, top.logged = top.number .. " " .. ns.Logs.DOT .. " " .. said, parse
        end
    end
    -- a whole raid with a boss picked: the row is that boss's fight - its own number, the raid's the footnote
    -- (the user, 2026-12-31: "when i click individual bosses - the output dps number for the whole raid
    -- continues to show prominently and the output number for the individual fight is a footnote - these
    -- should be swapped in prominence")
    local boss, raid = Window.PickedBoss(view)
    if boss and type(boss.number) == "number" and not Window.asked then
        top.target = tostring(boss.name) .. " - " .. tostring(raid.name)
        top.number = number(boss.number) .. " " .. tostring(raid.unit)
        local parse = ns.Logs and ns.Logs.Of(view, "enc:" .. tostring(boss.id)) or nil
        local said = parse and ns.Logs.RowWords(boss.number, parse) or nil
        top.logged = said and parse or nil
        top.number = top.number .. (said and (" " .. ns.Logs.DOT .. " " .. said) or "") .. " " .. GREY .. ns.Logs.DOT .. " whole "
            .. tostring(raid.kind or "raid") .. " " .. number(raid.number) .. "|r"
    end
    -- BiS while the game's list is still being read: how far it is (the set shown is your own until then)
    if view and view.bis and view.bis.loading then
        top.number = Window.BisProgress(view.bis)
    end
    -- A CHOICE SHOWS AT ONCE (the user, 2026-12-31: "when switching targets or removing/adding options while it
    -- loads it shows that old name/option until it finishes loading"). A choice of yours whose sum is not made
    -- yet (Window.asked): the row names what you picked, the chips are what you set - and the number, which is
    -- the old choice's, is not said
    if Window.asked and view then
        top.number, top.logged = GOLD .. "working...|r", nil
    end
    Window.TintModes()
    if w.target.isMenu then
        w.target.words:SetText(top.prefix .. top.target)
        w.target.number:SetText(top.number)
        remenu(w.target)
    else
        w.target:SetText(top.prefix .. top.target .. (top.number ~= "" and ("   " .. top.number) or ""))
    end
    -- the chips: what is set (or was just added) - on a client without menus, all the role has
    local shown = {}
    top.here = nil
    if L.Here() and ns.Upgrades and ns.Upgrades.Pieces() > 0 then
        top.here = "Drops here"
        w.here.wide = 7 + widthOf(w.here.words, top.here) + 9
        w.here:SetWidth(w.here.wide)
        shown[#shown + 1] = w.here
    end
    w.here:SetShown(top.here ~= nil)
    for _, chip in ipairs(chipOrder) do
        local def = chip.def
        if chip.custom then -- a chip that says its own words (the world buffs)
            local show, words, colour = chip.custom()
            chip:SetShown(show and true or false)
            if show then
                chip.said = words
                chip.words:SetText(words)
                tint(chip, colour)
                chip.wide = 7 + widthOf(chip.words, words) + 9
                chip:SetWidth(chip.wide)
                remenu(chip)
                shown[#shown + 1] = chip
            end
        elseif def then
            local set, words, colour, label, unit = def.state(c)
            local show = set ~= nil and (set or pinned[def.key] or not w.add)
            chip:SetShown(show and true or false)
            chip.box:SetShown(show and true or false)
            -- (the box holds what stands even while its chip is away: it is what a chip added with "+" opens on)
            if set ~= nil and not (type(chip.box.HasFocus) == "function" and chip.box:HasFocus()) then
                chip.box:SetText(words or "")
            end
            if show then
                label, unit = label or def.label, unit or def.unit or ""
                chip.label:SetText(label)
                chip.unit:SetText(unit)
                chip.short = colour == "short" or nil
                tint(chip, colour)
                chip.said = label .. ((words or "") ~= "" and (" " .. words) or "") .. (unit ~= "" and (" " .. unit) or "")
                chip.wide = 7 + widthOf(chip.label, label) + 9 + def.width + (unit ~= "" and (3 + widthOf(chip.unit, unit)) or 0) + 6 + 16
                chip:SetWidth(chip.wide)
                shown[#shown + 1] = chip
            end
        else
            local set, lead, colour = chip.state()
            local show = set ~= nil and (set or not w.add)
            chip:SetShown(show and true or false)
            if show then
                local words = ""
                for _, choice in ipairs(chip.choices()) do
                    if choice.key == chip.selected() then
                        words = (lead or "") .. choice.text
                    end
                end
                chip.said = words
                if chip.isMenu then
                    chip.words:SetText(words)
                    tint(chip, colour)
                    chip.wide = 7 + widthOf(chip.words, words) + 9
                    chip:SetWidth(chip.wide)
                    remenu(chip)
                else
                    chip:SetText(words)
                    chip.wide = 120
                end
                shown[#shown + 1] = chip
            end
        end
    end
    if w.add then
        w.add.wide = CHIP_H + 2
        shown[#shown + 1] = w.add
    end
    local x, y = PAD, CHIPS_Y
    for _, chip in ipairs(shown) do
        if x > PAD and x + chip.wide > WIDTH - PAD then
            x, y = PAD, y - CHIP_H - 4
        end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
        x = x + chip.wide + CHIP_GAP
    end
    local wanted = focusWanted and chips[focusWanted]
    focusWanted = nil
    if wanted and wanted.box and wanted:IsShown() and type(wanted.box.SetFocus) == "function" then
        wanted.box:SetFocus()
    end
end

-- for the tests and the report: the words on the top of the window
function Window.TopWords()
    local out = { target = top.target, prefix = top.prefix, number = top.number, here = top.here, logged = top.logged, chips = {} }
    for _, chip in ipairs(chipOrder) do
        if chip:IsShown() then
            out.chips[#out.chips + 1] = chip.said
        end
    end
    return out
end

local function build()
    frame = CreateFrame("Frame", "LoadoutLabForeverWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    -- (30: the roles' tabs; the window ends at the consumables; a hunter's is a line taller: ammo and quiver)
    local below = #ns.Pool.Slots() > #ns.Pool.SLOTS and STEP or 0
    frame:SetSize(WIDTH, -TOP + SIDE_ROWS * STEP + 6 + STEP + UNDER_H + below + STATS_H + CONSUME_H + 19 + 30)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SafeCall(savePlace)
    end)
    if type(frame.SetBackdrop) == "function" then
        frame:SetBackdrop(BACKDROP)
        frame:SetBackdropColor(0.04, 0.05, 0.10, 0.94)
    end
    local kept = type(ns.db.window) == "table" and ns.db.window or nil
    if kept and type(kept.point) == "string" then
        frame:SetPoint(kept.point, UIParent, kept.point, kept.x or 0, kept.y or 0)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "LoadoutLabForeverWindow") -- Escape closes it
    end
    local close = CreateFrame("Button", "LoadoutLabForeverClose", frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function()
        frame:Hide()
    end)

    -- the Loadout Lab mark (the flask whose legs spell LL), as on the RuneLite plugin
    w.logo = frame:CreateTexture(nil, "ARTWORK")
    w.logo:SetSize(26, 26)
    w.logo:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD - 4, -PAD + 7)
    w.logo:SetTexture("Interface\\AddOns\\LoadoutLabForever\\icon")
    -- Mine | BiS, at the top right (Loadout.Mode)
    Window.mineNumbers = {}
    local function modeButton(name, words, key, x, tip, wide)
        local button = CreateFrame("Button", name, frame)
        button:SetSize(wide or 46, 18)
        button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", x, -PAD + 3)
        framed(button)
        button.words = text(button, "GameFontHighlightSmall", wide or 46, "CENTER")
        button.words:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.words:SetText(words)
        button:SetScript("OnClick", function()
            if key == "bis" then
                ns.SafeCall(Window.AskBis)
            elseif ns.as and not ns.as.gear then
                ns:Print("A built character owns nothing: BiS only. '/ll as me' brings you - and what is yours - back.")
            else
                ns.SafeCall(Window.HideBisWarning)
                ns.SafeCall(ns.Loadout.SetUseBank, key ~= "me")
                ns.SafeCall(ns.Loadout.SetMode, "mine")
            end
        end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            if key == "bis" then
                GameTooltip:AddLine(Window.BIS_WARNING, 1, 0.82, 0, true)
            end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", hideTooltip)
        return button
    end
    w.bis = modeButton("LoadoutLabForeverBis", "BiS", "bis", -30,
        "The best set of everything you could get now - for this role, target, place and kind of monster. What is not yours says where to get it.")
    -- (his picks, 2026-12-29: "Three buttons: With me / + Bank / BiS" - the bank in or out of the set at a click)
    w.mine = modeButton("LoadoutLabForeverMine", "+ Bank", "bank", -30 - 46 - 4,
        "The best set of what you have - your bank's pieces too, as the bank was when you last stood at it. A piece that lies there says so, and Equip leaves it until the bank is open.", 52)
    w.withMe = modeButton("LoadoutLabForeverWithMe", "With me", "me", -30 - 46 - 4 - 52 - 4,
        "The best set of what you wear and carry. Where your bank has something better, the slot names it.", 56)
    -- BiS's loader: while the game's list is read, a pass of the reading a frame (Window.LoadStep). It is the
    -- window's child: a closed window reads nothing.
    w.loader = CreateFrame("Frame", "LoadoutLabForeverLoader", frame)
    w.loader:SetScript("OnUpdate", function()
        ns.SafeCall(Window.LoadStep)
    end)
    w.loader:Hide()
    w.title = text(frame, "GameFontNormal")
    w.title:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + 22, -PAD)
    w.title:SetText("Loadout Lab")
    w.version = text(frame, "GameFontDisableSmall")
    w.version:SetPoint("LEFT", w.title, "RIGHT", 6, 0)
    w.version:SetText("v" .. ns.version)
    -- (a sum running in the background: said beside the name until it is painted)
    w.working = text(frame, "GameFontDisableSmall")
    w.working:SetPoint("LEFT", w.version, "RIGHT", 8, 0)
    w.working:SetText("working...")
    w.working:Hide()
    -- "As it was at 14:02 - click to work it out again": a tag that hangs off the window's top edge while it
    -- waits for you (Window.Opened, Window.Wait)
    w.wait = CreateFrame("Button", "LoadoutLabForeverWait", frame)
    w.wait:SetHeight(20)
    w.wait:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 14, -1)
    framed(w.wait)
    tint(w.wait, "lit")
    w.wait.words = text(w.wait, "GameFontNormalSmall")
    w.wait.words:SetPoint("LEFT", w.wait, "LEFT", 8, 0)
    w.wait:SetScript("OnClick", function()
        ns.SafeCall(Window.Refresh)
    end)
    w.wait:SetScript("OnEnter", function(self)
        if type(GameTooltip) == "table" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Shown as it was last worked out", 1, 0.82, 0)
            GameTooltip:AddLine("Something changed since - your gear, your numbers, your buffs, or time went by. Nothing is worked "
                .. "out until you ask: click here for the same set again, or pick a target, a tab or an option and only that is worked out.",
                0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end
    end)
    w.wait:SetScript("OnLeave", hideTooltip)
    w.wait:Hide()
    Window.wait = w.wait
    -- the veil over the gear while a long sum runs (Window.Busy), and what counts the time for it
    w.veil = CreateFrame("Frame", "LoadoutLabForeverVeil", frame)
    w.veil:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, TOP + 4)
    w.veil:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, PAD + CONSUME + 10 + TAB_H + 6 + STATS_H)
    if type(w.veil.SetFrameLevel) == "function" and type(frame.GetFrameLevel) == "function" then
        w.veil:SetFrameLevel((ns.Number(frame.GetFrameLevel, frame) or 1) + 30)
    end
    if type(w.veil.EnableMouse) == "function" then
        w.veil:EnableMouse(false) -- (what is under it can still be clicked)
    end
    w.veil.fill = w.veil:CreateTexture(nil, "BACKGROUND")
    w.veil.fill:SetAllPoints(w.veil)
    w.veil.fill:SetColorTexture(0.02, 0.03, 0.05, 0.72)
    w.veil.words = text(w.veil, "GameFontNormalLarge", WIDTH - 4 * PAD, "CENTER")
    w.veil.words:SetPoint("CENTER", w.veil, "CENTER", 0, 0)
    w.veil:Hide()
    w.busy = CreateFrame("Frame", nil, frame)
    w.busy:SetScript("OnUpdate", function(_, elapsed)
        ns.SafeCall(Window.Busy, elapsed)
    end)

    buildTop()

    for index, slot in ipairs(ns.Pool.Slots()) do
        slots[index] = slotWidget(index, slot)
    end
    Window.slots = slots
    for index, slot in ipairs(ns.Pool.OTHER_SLOTS) do
        others[index] = otherWidget(slot)
    end
    Window.others = others

    -- the block under the gear, over the roles' tabs: two lines of the set's stats, then its set bonuses
    local blockY = PAD + CONSUME + 10 + TAB_H + 6
    w.stats = {}
    for line = 1, STAT_LINES do
        local words = text(frame, "GameFontHighlightSmall", WIDTH - 2 * PAD)
        words:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, blockY + (SET_LINES + STAT_LINES - line) * STAT_LINE)
        words:SetHeight(STAT_LINE)
        w.stats[line] = words
    end
    w.sets = text(frame, "GameFontHighlightSmall", WIDTH - 2 * PAD)
    w.sets:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, blockY)
    w.sets:SetHeight(SET_LINES * STAT_LINE)
    if type(w.sets.SetWordWrap) == "function" then
        w.sets:SetWordWrap(true)
    end
    if type(w.sets.SetMaxLines) == "function" then
        w.sets:SetMaxLines(SET_LINES)
    end
    -- hovering the sets says all of it: every bonus, which are counted, what each is worth ('/ll sets')
    w.setsOver = CreateFrame("Frame", "LoadoutLabForeverSets", frame)
    w.setsOver:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, blockY)
    w.setsOver:SetSize(WIDTH - 2 * PAD, SET_LINES * STAT_LINE)
    w.setsOver:EnableMouse(true)
    w.setsOver:SetScript("OnEnter", function(self)
        ns.SafeCall(function()
            local lines = view and view.ready and Window.SetLines(view) or {}
            if #lines == 0 then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Set bonuses")
            for _, line in ipairs(lines) do
                GameTooltip:AddLine(line, 0.9, 0.9, 0.9, true)
            end
            GameTooltip:Show()
        end)
    end)
    w.setsOver:SetScript("OnLeave", hideTooltip)

    -- "With:" and the consumables that add the most on top of the set, the best first (Consumes.lua)
    w.consumeLabel = text(frame, "GameFontHighlightSmall")
    w.consumeLabel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, PAD + 5)
    w.consumeLabel:SetText("With")
    w.consumes = {}
    for index = 1, CONSUMES_MOST do
        local button = CreateFrame("Button", nil, frame)
        button:SetSize(CONSUME, CONSUME)
        button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + 34 + (index - 1) * (CONSUME + 4), PAD)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints(button)
        button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        button:SetScript("OnEnter", function(self)
            ns.SafeCall(Window.ConsumeTooltip, self)
        end)
        button:SetScript("OnLeave", hideTooltip)
        w.consumes[index] = button
    end
    Window.consumes = w.consumes
    -- "Carry (PvP)": a bar hanging under the window, against a player only (Consumes.Carry) - what breaks you
    -- out or gets you away, yours first. Under the window, so that nothing in it moves when the bar comes.
    w.carry = CreateFrame("Frame", "LoadoutLabForeverCarry", frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    w.carry:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 2)
    w.carry:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, 2)
    w.carry:SetHeight(CONSUME + 14)
    if type(w.carry.SetBackdrop) == "function" then
        w.carry:SetBackdrop(BACKDROP)
        w.carry:SetBackdropColor(0.04, 0.05, 0.08, 0.94)
        w.carry:SetBackdropBorderColor(0.35, 0.4, 0.5, 1)
    end
    w.carryLabel = text(w.carry, "GameFontHighlightSmall")
    w.carryLabel:SetPoint("LEFT", w.carry, "LEFT", PAD, 0)
    w.carryLabel:SetText("Carry (PvP)")
    Window.carry = {}
    for index = 1, (ns.Consumes and ns.Consumes.CARRY_MOST or 10) do
        local button = CreateFrame("Button", nil, w.carry)
        button:SetSize(CONSUME, CONSUME)
        button:SetPoint("LEFT", w.carry, "LEFT", PAD + 78 + (index - 1) * (CONSUME + 4), 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints(button)
        button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        button.count = text(button, "NumberFontNormalSmall")
        button.count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, 0)
        button:SetScript("OnEnter", function(self)
            ns.SafeCall(Window.CarryTooltip, self)
        end)
        button:SetScript("OnLeave", hideTooltip)
        Window.carry[index] = button
    end
    w.carryNote = text(w.carry, "GameFontDisableSmall")
    w.carryNote:SetPoint("RIGHT", w.carry, "RIGHT", -PAD, 0)
    w.carryNote:SetText("to carry against a player - not in the number")
    w.carry:Hide()
    Window.carryLabel, Window.carryNote = w.carryLabel, w.carryNote
    -- the bosses of a whole raid: tabs that hang off the window's left edge, one under another, with no box
    -- around them (Window.DrawBosses). The user, 2026-12-31: "i was hoping the boss list would be more on the
    -- side, vertically stacked" / "like off the rectangle frame- we need to get out of the mindset that
    -- everything has to be in the rectangle and be more experimental with Ui for both aesthetic and function"
    w.bossBar = CreateFrame("Frame", "LoadoutLabForeverBosses", frame)
    w.bossBar:SetSize(Window.BOSS_WIDE, 60)
    -- the list fades in as it appears (Window.DrawBosses plays it)
    local fadeIn = type(w.bossBar.CreateAnimationGroup) == "function" and w.bossBar:CreateAnimationGroup() or nil
    local rise = fadeIn and type(fadeIn.CreateAnimation) == "function" and fadeIn:CreateAnimation("Alpha") or nil
    if rise then
        rise:SetFromAlpha(0)
        rise:SetToAlpha(1)
        rise:SetDuration(Window.BOSS_FADE_IN)
        rise:SetSmoothing("OUT")
        w.bossBar.fadeIn = fadeIn
    end
    -- the picked boss's line floats under the tabs, on a shade that fades out away from the window
    w.bossShade = w.bossBar:CreateTexture(nil, "BACKGROUND")
    w.bossShade:SetColorTexture(0, 0, 0, 0.5)
    if type(w.bossShade.SetGradient) == "function" and type(_G.CreateColor) == "function" then
        local faded = pcall(function()
            w.bossShade:SetColorTexture(1, 1, 1, 1)
            w.bossShade:SetGradient("HORIZONTAL", _G.CreateColor(0, 0, 0, 0), _G.CreateColor(0, 0, 0, 0.75))
        end)
        if not faded then
            w.bossShade:SetColorTexture(0, 0, 0, 0.5)
        end
    end
    w.bossLine = text(w.bossBar, "GameFontHighlightSmall", Window.BOSS_LINE, "RIGHT")
    if type(w.bossLine.SetWordWrap) == "function" then
        w.bossLine:SetWordWrap(true)
    end
    w.bossShade:SetPoint("TOPLEFT", w.bossLine, "TOPLEFT", -8, 4)
    w.bossShade:SetPoint("BOTTOMRIGHT", w.bossLine, "BOTTOMRIGHT", 5, -4)
    Window.bossLine = w.bossLine
    -- the picked boss's place: a drop-down under the tabs (Window.BossPlaceMenu)
    local hasBossPlace, bossPlace = pcall(CreateFrame, "DropdownButton", "LoadoutLabForeverBossPlace", w.bossBar)
    if hasBossPlace and type(bossPlace) == "table" and type(bossPlace.SetupMenu) == "function" then
        bossPlace:SetHeight(CHIP_H)
        framed(bossPlace)
        bossPlace.words = text(bossPlace, "GameFontHighlightSmall")
        bossPlace.words:SetPoint("RIGHT", bossPlace, "RIGHT", -7, 0)
        bossPlace:SetupMenu(function(_, root)
            ns.SafeCall(Window.BossPlaceMenu, root)
        end)
        bossPlace:SetScript("OnEnter", function(self)
            if type(GameTooltip) == "table" then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:AddLine("Where this fight is", 1, 0.82, 0)
                GameTooltip:AddLine("A bonus of a place counts on this boss only where its fight is. Learned from where you stand as the fight begins; "
                    .. "set it here until then, or where that is wrong.", 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end
        end)
        bossPlace:SetScript("OnLeave", hideTooltip)
        bossPlace:Hide()
        w.bossPlace = bossPlace
    end
    w.bossBar:Hide()
    -- (what they add together: between the strip and the buttons, on two lines where one does not hold it)
    w.consumeNote = text(frame, "GameFontDisableSmall", WIDTH - 2 * PAD - 34 - CONSUMES_MOST * (CONSUME + 4) - 8 - BUTTONS_W)
    w.consumeNote:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + 34 + CONSUMES_MOST * (CONSUME + 4) + 6, PAD - 1)
    w.consumeNote:SetHeight(CONSUME + 2)
    if type(w.consumeNote.SetWordWrap) == "function" then
        w.consumeNote:SetWordWrap(true)
    end
    if type(w.consumeNote.SetMaxLines) == "function" then
        w.consumeNote:SetMaxLines(2)
    end

    -- Nothing stands under the consumables (the user, 2026-12-22: "the enchants text and everything below
    -- the view of the consumes is kinda useless"): the enchants are the slots' squares and '/ll enchants',
    -- the summary and the fine print are Equip's tooltip, what a press did is said in the chat.
    w.equip = CreateFrame("Button", "LoadoutLabForeverEquip", frame, "UIPanelButtonTemplate")
    w.equip:SetSize(100, 22)
    w.equip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, PAD)
    w.equip:SetText("Equip")
    w.equip:SetScript("OnClick", function()
        ns.SafeCall(Window.Equip)
    end)
    if type(w.equip.SetMotionScriptsWhileDisabled) == "function" then
        w.equip:SetMotionScriptsWhileDisabled(true) -- with nothing to put on it still tells where the set stands
    end
    w.equip:SetScript("OnEnter", function(self)
        ns.SafeCall(Window.EquipTooltip, self)
    end)
    w.equip:SetScript("OnLeave", hideTooltip)
    -- "Report": the sim is off - text to copy and send (Feedback.lua; the user, 2026-12-20)
    w.report = CreateFrame("Button", "LoadoutLabForeverReportButton", frame, "UIPanelButtonTemplate")
    w.report:SetSize(64, 22)
    w.report:SetPoint("RIGHT", w.equip, "LEFT", -6, 0)
    w.report:SetText("Report")
    w.report:SetScript("OnClick", function()
        ns.SafeCall(function()
            if ns.Feedback then
                ns.Feedback.Open()
            end
        end)
    end)
    w.report:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Is the sim off?")
        GameTooltip:AddLine("Text to copy and send: your class, level, build and what the number is made of. No name.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    w.report:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    -- "Rotation": what the number casts, and in what order - yours to change (Rotation.lua)
    w.rotation = CreateFrame("Button", "LoadoutLabForeverRotationButton", frame, "UIPanelButtonTemplate")
    w.rotation:SetSize(70, 22)
    w.rotation:SetPoint("RIGHT", w.report, "LEFT", -6, 0)
    w.rotation:SetText("Rotation")
    w.rotation:SetScript("OnClick", function()
        ns.SafeCall(function()
            if ns.Rotation then
                ns.Rotation.Toggle()
            end
        end)
    end)
    w.rotation:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("The rotation the number is made with")
        GameTooltip:AddLine("Each ability with its casts a minute and its share. Leave one out, change the order, or say 'at most so many a minute'.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    w.rotation:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame:SetScript("OnShow", function()
        ns.SafeCall(Window.Opened)
    end)
    frame:Hide()
    frame:SetScript("OnHide", function()
        -- (a closed window works nothing out: what was under way is dropped, and made again when it opens)
        ns.Job.Cancel("view")
        ns.Job.Cancel("tab")
        Window.working = false
        if w.working then
            w.working:Hide()
        end
        ns:Fire("WINDOW_CLOSED")
    end)
end

-- Equip's tooltip: what the set changes and comes to, and what the number is made of - the two lines
-- that stood under the consumables
function Window.EquipTooltip(self)
    if type(GameTooltip) ~= "table" or not view then
        return
    end
    local summary = Window.Summary(view)
    if summary == "" then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local boss = Window.BossSet(view)
    if boss then
        GameTooltip:AddLine(#boss.changes > 0 and ("Puts on " .. tostring(boss.boss.name) .. "'s set: " .. Window.SwapWords(boss.changes) .. ".")
            or ("What you wear is " .. tostring(boss.boss.name) .. "'s set. 'All' and Equip put the one set back on."), 1, 0.82, 0, true)
    end
    GameTooltip:AddLine(summary, 1, 1, 1, true)
    if view.ready then
        GameTooltip:AddLine(Window.Footer(view), 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

-- what the button can do now: its words, and whether it can be pressed
function Window.EquipState(current)
    if not current or not current.ready or current.bis then -- (BiS: a set that is not yours is nothing to put on)
        return "Equip", false
    end
    -- a whole raid with a boss picked: that boss's set goes on ("Swap in"), not the one set
    local boss = Window.BossSet(current)
    local word = boss and "Swap in" or "Equip"
    local can = 0
    for _, step in ipairs(ns.Equip.Plan(boss or current)) do
        if not step.why then
            can = can + 1
        end
    end
    if can == 0 then
        return word, false
    end
    return word .. " " .. can, ns.Equip.Blocked() == nil
end

-- BIS IN THE BACKGROUND. While the game's list is read (view.bis.loading) the window's loader makes a pass of
-- the reading every frame - a few milliseconds of it (Upgrades.BisStep) - and says on the target's row how
-- far it is; the set is worked out once, when the list is whole. Not in a fight, and not while the window
-- is closed (the user, 2026-12-23: "make it so that combat pauses/stops everything so screen lock goes away
-- and closing the window also pauses").
function Window.LoadStep()
    if not frame or not frame:IsShown() or ns.inCombat or not (view and view.bis and view.bis.loading) or view.bis.paused then
        return
    end
    if Window.justDrawn then
        Window.justDrawn = false -- (the frame the set was worked out in has done its share)
        return
    end
    Window.stats.loadSteps = (Window.stats.loadSteps or 0) + 1
    local unknown, looked = ns.Upgrades.BisStep()
    view.bis.waiting, view.bis.looked = unknown, looked
    if ns.Upgrades.BisSettled(unknown) then
        w.loader:Hide()
        Window.Refresh() -- the search, once
    elseif w.target and w.target.number then
        w.target.number:SetText(Window.BisProgress(view.bis))
    end
end

------------------------------------------------------------------------
-- THE BOSSES OF A WHOLE RAID (the user, 2026-12-30: "one thing i want it to work on is swap items for raid
-- like in osrs - to show for a fight you'd swap in these items and show this really easily"). The one set
-- and each boss's swaps were worked out already (Loadout's computeRaid) and said only in words. Now, with a
-- whole raid or dungeon as the target (his three picks):
--   a bar under the window holds a button a boss, side by side, "All" first. A click picks the boss: its
--       swaps are lit on their slots with the piece swapped in, every other slot steps far back, and the
--       bar's line names the swaps and what they do. Nothing is worked out again for a click.
--   the Equip button, with a boss picked, puts that boss's set on ("Swap in 2"); with All, the one set.
--   the pieces to carry for swaps are a strip of pictures (the Carry bar, under this one).
------------------------------------------------------------------------
local bossPick -- the id of the boss whose swaps are shown; nil: "All" - the one set
Window.BOSS_WIDE, Window.BOSS_NARROW = 190, 96 -- every tab is as wide as the longest name, between these
Window.BOSS_H, Window.BOSS_GAP = 22, 3 -- a tab's height, and the gap to the next one under it
Window.BOSS_BACK = 0.78 -- how far a tab that is not the picked one steps back (the mouse over it brings it forward)
Window.BOSS_FADE_IN = 0.25 -- seconds the list takes to fade in as it appears
Window.BOSS_TOP = -46 -- where the first tab hangs, down from the window's top
Window.BOSS_ICONS, Window.BOSS_ICON = 4, 18 -- pictures of a boss's swap pieces beside its tab, and their size
Window.BOSS_LINE = 240 -- the width the picked boss's line wraps at, under the tabs
Window.bossButtons = {}

local function raidOf(current)
    return type(current) == "table" and current.ready and current.raid or nil
end

function Window.BossPick()
    return bossPick
end

-- the boss picked, where it is one of this view's raid: the boss, its raid
function Window.PickedBoss(current)
    local raid = raidOf(current)
    for _, boss in ipairs(bossPick and raid and raid.bosses or {}) do
        if boss.id == bossPick then
            return boss, raid
        end
    end
    return nil
end

-- the picked boss's own set, as the changes from what is on (Loadout.BossChanges); nil for "All"
function Window.BossSet(current)
    if not bossPick then
        return nil
    end
    return ns.Loadout.BossChanges(current, bossPick)
end

-- "Chest: Fire Chest, Off hand: nothing"
function Window.SwapWords(swaps)
    local parts = {}
    for _, swap in ipairs(swaps) do
        parts[#parts + 1] = (ns.Pool.SLOT_NAMES[swap.slot] or "?") .. ": " .. (swap.to and tostring(swap.to.piece.name) or "nothing")
            .. (swap.to and swap.to.source == "bank" and " (in your bank)" or "")
    end
    return table.concat(parts, ", ")
end

-- the bar's line: the raid as a whole, or the picked boss - its swaps, its number with them and in the one
-- set, and what its fight asks
function Window.BossLine(current)
    local raid = raidOf(current)
    if not raid then
        return ""
    end
    local boss
    for _, known in ipairs(raid.bosses) do
        boss = boss or (known.id == bossPick and known)
    end
    if not boss then
        local carried = #raid.bag
        if carried == 0 then
            return raid.name .. ": one set does for every boss. Click a boss for its own number."
        end
        return raid.name .. ": one set, and " .. carried .. (carried == 1 and " piece" or " pieces") .. " to carry for swaps. Click a boss to see its swaps."
    end
    local words
    if #boss.swaps == 0 then
        words = boss.name .. ": the one set does.  " .. GOLD .. number(boss.number) .. "|r " .. tostring(raid.unit)
    else
        words = boss.name .. ": " .. #boss.swaps .. (#boss.swaps == 1 and " swap" or " swaps") .. " - " .. Window.SwapWords(boss.swaps) .. ".  "
            .. GOLD .. number(boss.number) .. "|r " .. tostring(raid.unit)
            .. (type(boss.plain) == "number" and (" (" .. number(boss.plain) .. " in the one set)") or "")
    end
    for _, need in ipairs(boss.needs or {}) do
        local what = tostring(ns.Loadout.NEED_NAMES[need.kind] or need.kind)
        words = words .. "  " .. (need.short and RED or "") .. string.upper(string.sub(what, 1, 1)) .. string.sub(what, 2) .. " " .. number(need.have)
            .. " of " .. number(need.want) .. (need.short and "|r" or "")
    end
    -- how many enemies its number counts in reach, where more than one
    if type(boss.enemies) == "number" and boss.enemies >= 2 then
        words = words .. "  " .. boss.enemies .. " enemies in reach" .. (boss.enemiesFrom == "logs" and " (logs)" or "")
    end
    -- its own place, where it is not simply the raid's
    local place, from = Window.BossPlaceWords(boss.id)
    if place and from ~= "raid" then
        local learned = ns.Loadout.BossPlaceLearned(boss.id)
        words = words .. "  Place: " .. place .. " (" .. (from == "set" and "set by you"
            or (learned and learned.on and "learned at your pull" or "learned at players' pulls")) .. ")"
    end
    return words
end

-- a boss's place in words, and where it is from ("set" / "learned" / "raid") - nil while a place you picked
-- yourself stands for every fight, and without the biomes addon
function Window.BossPlaceWords(id)
    local L = ns.Loadout
    if L.PlaceChoice() ~= "here" or #ns.Place.Biomes() == 0 then
        return nil
    end
    local place, from = L.BossPlace(id)
    if from == "raid" then
        return L.RaidPlaceWords(id), from
    end
    return place and place.text ~= "" and place.text or "none", from
end

-- the drop-down's choices for the picked boss: what was learned, the raid's, every biome, none (all at once)
function Window.BossPlaceMenu(root)
    local L = ns.Loadout
    local boss = Window.PickedBoss(view)
    if not boss or type(root) ~= "table" or type(root.CreateRadio) ~= "function" then
        return
    end
    local id = boss.id
    local learned = L.BossPlaceLearned(id)
    local taught = learned and ns.Place.From(learned.biomes, learned.zones) or nil
    if taught then
        root:CreateRadio((learned.on and "Learned at your pull: " or "Learned at players' pulls: ") .. (taught.text ~= "" and taught.text or "none"), function()
            return L.BossPlacePick(id) == nil
        end, function()
            ns.SafeCall(L.SetBossPlace, id, nil)
        end)
    end
    root:CreateRadio("The raid's: " .. L.RaidPlaceWords(id), function()
        return L.BossPlacePick(id) == "raid" or (L.BossPlacePick(id) == nil and not taught)
    end, function()
        ns.SafeCall(L.SetBossPlace, id, "raid")
    end)
    for _, biome in ipairs(ns.Place.Biomes()) do
        if type(biome) == "table" and type(biome.key) == "string" then
            root:CreateRadio(tostring(biome.name or biome.key), function()
                return L.BossPlacePick(id) == biome.key
            end, function()
                ns.SafeCall(L.SetBossPlace, id, biome.key)
            end)
        end
    end
    root:CreateRadio("No place", function()
        return L.BossPlacePick(id) == "none"
    end, function()
        ns.SafeCall(L.SetBossPlace, id, "none")
    end)
end

function Window.BossTooltip(self)
    local entry = self.entry
    if type(GameTooltip) ~= "table" or not entry or not view then
        return
    end
    local raid = raidOf(view)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if not entry.boss then
        GameTooltip:AddLine("All bosses", 1, 0.82, 0)
        GameTooltip:AddLine("The one set you wear through " .. tostring(raid and raid.name or "it") .. ". The Equip button puts it on.", 0.8, 0.8, 0.8, true)
    else
        local boss = entry.boss
        GameTooltip:AddLine(boss.name, 1, 0.82, 0)
        GameTooltip:AddLine("A fight of " .. Window.Minutes(boss.fight) .. ": " .. number(boss.number) .. " " .. tostring(raid and raid.unit or ""), 1, 1, 1)
        if #boss.swaps > 0 then
            GameTooltip:AddLine("Swap in - " .. Window.SwapWords(boss.swaps) .. ".", 0.8, 0.8, 0.8, true)
        else
            GameTooltip:AddLine("The one set does for this boss.", 0.8, 0.8, 0.8, true)
        end
        for _, need in ipairs(boss.needs or {}) do
            if need.short then
                GameTooltip:AddLine(Window.ShortWords(nil, need, need.never), 1, 0.38, 0.38, true)
            end
        end
        GameTooltip:AddLine("Click: its swaps on the slots. The Equip button then puts its set on.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

-- a tab's look: "lit" (the picked one: gold, the strongest fade), "short" (something its fight asks is not
-- reached: red), nil (grey). A tab that is not the picked one steps back until the mouse is over it.
function Window.BossTabLook(button, state, over)
    over = over == true
    button.tinted, button.over = state, over
    local look = tostring(state) .. (over and "+" or "")
    if button.look ~= look then
        button.look = look
        local r, g, b = 0.45, 0.47, 0.55
        local fillR, fillG, fillB, strength = 0.07, 0.08, 0.13, over and 0.92 or 0.8
        if state == "lit" then
            r, g, b = 1, 0.82, 0
            fillR, fillG, fillB, strength = 0.26, 0.2, 0.04, 0.97
        elseif state == "short" then
            r, g, b = 1, 0.38, 0.38
            fillR, fillG, fillB = 0.2, 0.06, 0.06
        end
        fading(button.fade, fillR, fillG, fillB, strength)
        for _, line in ipairs(button.lines) do
            fading(line, r, g, b, (state == "lit" or over) and 0.9 or 0.45)
        end
        button.mark:SetColorTexture(r, g, b, 1)
    end
    button:SetAlpha((state == "lit" or over) and 1 or Window.BOSS_BACK)
end

local function bossButton(index)
    local button = CreateFrame("Button", nil, w.bossBar)
    button:SetHeight(Window.BOSS_H)
    fadedTab(button)
    button.words = text(button, "GameFontHighlightSmall")
    button.words:SetPoint("RIGHT", button, "RIGHT", -7, 0)
    if type(button.words.SetJustifyH) == "function" then
        button.words:SetJustifyH("RIGHT")
    end
    -- the pictures of its swap pieces: free of the tab, to its left
    button.icons = {}
    for at = 1, Window.BOSS_ICONS do
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(Window.BOSS_ICON, Window.BOSS_ICON)
        icon:SetPoint("RIGHT", button, "LEFT", -4 - (at - 1) * (Window.BOSS_ICON + 2), 0)
        if type(icon.SetTexCoord) == "function" then
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
        icon:Hide()
        button.icons[at] = icon
    end
    button:SetScript("OnClick", function(self)
        ns.SafeCall(Window.PickBoss, self.entry and self.entry.id or nil)
    end)
    button:SetScript("OnEnter", function(self)
        ns.SafeCall(Window.BossTabLook, self, self.tinted, true)
        ns.SafeCall(Window.BossTooltip, self)
    end)
    button:SetScript("OnLeave", function(self)
        ns.SafeCall(Window.BossTabLook, self, self.tinted, false)
        hideTooltip()
    end)
    Window.bossButtons[index] = button
    return button
end

-- where the tabs hang: off the window's left edge - or off the rotation panel's, where that is open there
function Window.PlaceBosses()
    local bar = w.bossBar
    if not bar then
        return
    end
    local host = ns.Rotation and ns.Rotation.IsShown() and ns.Rotation.Panel() or frame
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", host, "TOPLEFT", 1, Window.BOSS_TOP)
end

-- the tabs: shown for a whole raid or dungeon of two bosses or more; a pick that is none of its bosses is dropped
function Window.DrawBosses(current)
    local bar = w.bossBar
    if not bar then
        return
    end
    local raid = raidOf(current)
    if not raid or #raid.bosses < 2 then
        bossPick = nil
        bar:Hide()
        return
    end
    local known = false
    for _, boss in ipairs(raid.bosses) do
        known = known or boss.id == bossPick
    end
    if not known then
        bossPick = nil
    end
    local entries = { { words = "All" } }
    for _, boss in ipairs(raid.bosses) do
        local short = false
        for _, need in ipairs(boss.needs or {}) do
            short = short or need.short == true
        end
        entries[#entries + 1] = { id = boss.id, boss = boss, short = short,
            plain = tostring(boss.name) .. (#boss.swaps > 0 and (" (" .. #boss.swaps .. ")") or ""),
            words = tostring(boss.name) .. (#boss.swaps > 0 and (" " .. GREEN .. "(" .. #boss.swaps .. ")|r") or "") }
    end
    Window.PlaceBosses()
    local was = bar:IsShown()
    local step = Window.BOSS_H + Window.BOSS_GAP
    -- every tab is one width: the longest name's, within bounds (a longer name is cut; its tooltip has it whole)
    local wide = Window.BOSS_NARROW
    for index, entry in ipairs(entries) do
        local button = Window.bossButtons[index] or bossButton(index)
        button.entry = entry
        button.words:SetText(entry.words)
        wide = math.max(wide, widthOf(button.words, entry.plain or entry.words) + 18)
    end
    wide = math.min(Window.BOSS_WIDE, wide)
    for index, entry in ipairs(entries) do
        local button = Window.bossButtons[index]
        local picked = entry.id == bossPick
        button.words:SetWidth(wide - 14)
        button:SetWidth(wide)
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, -(index - 1) * step)
        Window.BossTabLook(button, picked and "lit" or (entry.short and "short" or nil), button.over)
        -- the pieces to swap in for it, as pictures beside its tab (stepped back until it is picked)
        for at, icon in ipairs(button.icons) do
            local swap = entry.boss and entry.boss.swaps[at] or nil
            local picture = swap and swap.to and swap.to.piece.icon or nil
            if type(picture) == "number" or type(picture) == "string" then
                icon:SetTexture(picture)
                icon:SetAlpha(picked and 1 or 0.6)
                icon:Show()
            else
                icon:Hide()
            end
        end
        button:Show()
    end
    for index = #entries + 1, #Window.bossButtons do
        Window.bossButtons[index]:Hide()
    end
    -- the picked boss's place, to set: under the tabs, over the line
    local under = #entries * step + 4
    local drop = w.bossPlace
    if drop then
        local boss = Window.PickedBoss(current)
        local words = boss and Window.BossPlaceWords(boss.id) or nil
        if words then
            drop.words:SetText("Place: " .. words)
            drop:SetWidth(widthOf(drop.words, "Place: " .. words) + 16)
            drop:ClearAllPoints()
            drop:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, -under)
            drop:Show()
            remenu(drop)
            under = under + CHIP_H + 4
        else
            drop:Hide()
        end
    end
    w.bossLine:ClearAllPoints()
    w.bossLine:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -5, -under - 2)
    w.bossLine:SetText(Window.BossLine(current))
    bar:SetHeight(under + 60)
    bar:Show()
    if not was and bar.fadeIn then
        bar.fadeIn:Stop()
        bar.fadeIn:Play()
    end
end

local function drawSlots()
    for index, slot in ipairs(slots) do
        local data = view.ready and view.rows[index] or nil
        local shown = data and (data.pick or (not data.comesOff and data.current)) or nil
        if shown and (type(shown.piece.icon) == "number" or type(shown.piece.icon) == "string") then
            slot.icon:SetTexture(shown.piece.icon)
            slot.icon:Show()
        else
            slot.icon:Hide()
        end
        local changes = data ~= nil and data.changed == true
        slot.edge:SetShown(changes and not data.comesOff)
        slot.icon:SetAlpha(changes and 1 or 0.55) -- a slot that stays as it is steps back
        slot.changes = changes
        -- the enchant square: shown where something of the list goes on the pick, or something is on it
        local state = data and view.ready and ns.Enchants and ns.Enchants.SlotState(view, data.slot) or nil
        local square = slot.enchant
        square.state = state
        square.bis = data ~= nil and data.bisEnchant ~= nil and not data.bisEnchant.kept and state ~= nil and state.shown == true
        if square.bis then
            -- BiS: the square is the enchant of the BiS set - its picture, a light blue edge
            square.better = state.better > 0
            square.edge:SetColorTexture(0.6, 0.8, 1, 1)
            square.icon:SetTexture(ns.Enchants.Icon(state.best or state.mark))
            square.icon:Show()
            square:Show()
        elseif state and state.shown then
            square.better = state.better > 0
            if square.better then
                square.edge:SetColorTexture(0.25, 0.88, 0.38, 1)
            else
                square.edge:SetColorTexture(0.35, 0.4, 0.5, 1)
            end
            if state.on then
                square.icon:SetTexture(ns.Enchants.Icon(state.mark))
                square.icon:Show()
            else
                square.icon:Hide()
            end
            square:Show()
        else
            square.better = false
            square:Hide()
        end
        slot.inBank = data ~= nil and data.pick ~= nil and data.pick.source == "bank"
        slot.bank:SetShown(slot.inBank)
        if data then
            local item, gain, note = Window.RowText(data)
            slot.name:SetText(item)
            if note ~= "" then
                gain = gain .. (gain ~= "" and "  " or "") .. GREY .. note .. "|r"
            end
            slot.gain:SetText(gain)
        else
            slot.name:SetText("")
            slot.gain:SetText("")
        end
    end
    -- a whole raid with a boss picked: its swaps lit on their slots, every other slot far back
    local set = Window.BossSet(view)
    local swapped = {}
    for _, swap in ipairs(set and set.boss.swaps or {}) do
        swapped[swap.slot] = swap
    end
    for index, slot in ipairs(slots) do
        local data = view.ready and view.rows[index] or nil
        local swap = data and swapped[data.slot] or nil
        slot.swapped = swap ~= nil
        if set and #set.boss.swaps > 0 then
            if swap then
                local to = swap.to
                if to and (type(to.piece.icon) == "number" or type(to.piece.icon) == "string") then
                    slot.icon:SetTexture(to.piece.icon)
                    slot.icon:Show()
                else
                    slot.icon:Hide()
                end
                slot.icon:SetAlpha(1)
                slot.edge:SetShown(to ~= nil)
                slot.name:SetText(to and coloured(to.piece) or (GREY .. "nothing|r"))
                slot.gain:SetText(GOLD .. "swap for " .. tostring(set.boss.name) .. "|r"
                    .. (to and to.source == "bank" and (GREY .. "  in your bank|r") or ""))
                slot.enchant:Hide() -- (the square is the one set's piece's)
            else
                slot.icon:SetAlpha(0.3)
                slot.edge:Hide()
            end
        end
    end
end

-- a boss picked (nil: All): the slots, the bar and the Equip button say it at once - no sum is made
function Window.PickBoss(id)
    local raid = raidOf(view)
    local found
    for _, boss in ipairs(raid and raid.bosses or {}) do
        found = found or (boss.id == id and boss)
    end
    bossPick = found and found.id or nil
    if frame and view then
        drawTop()
        drawSlots()
        Window.DrawBosses(view)
        Window.DrawCarry(view)
        local label, enabled = Window.EquipState(view)
        w.equip:SetText(label)
        w.equip:SetEnabled(enabled)
    end
    return bossPick
end

ns:RegisterCommand("boss", "<a boss's name> | all: with a whole raid as the target, show that boss's swaps on the slots (the Equip button then puts its set on)", function(rest)
    local raid = raidOf(view)
    if not raid then
        ns:Print("'/ll boss' is for a whole raid or dungeon as the target, with the window open: pick one in the target's menu ('/ll raid').")
        return
    end
    local wanted = string.lower(tostring(rest or "")):gsub("^%s+", ""):gsub("%s+$", "")
    if wanted == "" or wanted == "all" then
        Window.PickBoss(nil)
        ns:Print(Window.BossLine(view))
        return
    end
    for _, boss in ipairs(raid.bosses) do
        if string.find(string.lower(tostring(boss.name)), wanted, 1, true) then
            Window.PickBoss(boss.id)
            ns:Print(Window.BossLine(view))
            return
        end
    end
    ns:Print("There is no boss '" .. wanted .. "' in " .. tostring(raid.name) .. ". '/ll raid' lists them.")
end)

local dirty = true -- something the set depends on changed since it was drawn (set by `changed`, below)
local drawnFor -- { signature, at }: what the last draw was made for (Window.Reusable)
-- a set has been worked out: the window shows it
local function paint(found, began, computed)
    view = found
    Window.view = view
    ns.reading = true -- (the redraw is of what the sum just read: the game is not asked again - ns.Kept)
    if w.loader then
        w.loader:SetShown(view.bis ~= nil and view.bis.loading == true and not view.bis.paused)
        Window.justDrawn = true
    end
    local at = Window.Clock()
    local function part(name) -- (each piece of a redraw is timed: the saved report's timing.window)
        local now = Window.Clock()
        Window.Timed("draw: " .. name, at, now)
        at = now
    end
    drawSlots()
    part("slots")
    for _, other in ipairs(others) do
        local picture = ns.First(_G.GetInventoryItemTexture, "player", other.slot.id)
        if type(picture) == "number" or type(picture) == "string" then
            other.icon:SetTexture(picture)
            other.icon:Show()
        else
            other.icon:Hide()
        end
    end
    -- the consumables strip: only where the model speaks
    local statLines = Window.StatWords(view)
    for line, words in ipairs(w.stats) do
        words:SetText(statLines[line] or "")
    end
    w.sets:SetText(Window.SetWords(view))
    part("stats")
    local consumes = view.consumes
    w.consumeLabel:SetShown(consumes ~= nil)
    w.consumeNote:SetShown(consumes ~= nil)
    for index, button in ipairs(w.consumes) do
        local pick = consumes and consumes.picks[index]
        button.pick = pick
        if pick then
            if type(pick.icon) == "number" or type(pick.icon) == "string" then
                button.icon:SetTexture(pick.icon)
            end
            button.icon:SetAlpha((pick.on or pick.have) and 1 or 0.6) -- one you do not carry steps back
            button:Show()
        else
            button:Hide()
        end
    end
    w.consumeNote:SetText(consumes and Window.ConsumeNote(view) or "")
    part("consumables")
    Window.DrawBosses(view)
    Window.DrawCarry(view)
    part("bosses")
    local label, enabled = Window.EquipState(view)
    w.equip:SetText(label)
    w.equip:SetEnabled(enabled)
    part("equip")
    drawTop()
    part("top")
    queueRoles()
    part("tabs")
    -- what this was drawn for: while nothing of it changes, opening the window again shows it as it is
    dirty = false
    local signed = Window.Clock()
    local clock = ns.First(_G.date, "%H:%M")
    drawnFor = { signature = Window.Signature(true), at = ns.Number(_G.GetTime) or 0, clock = type(clock) == "string" and clock or nil }
    Window.Timed("compute", began, computed)
    Window.Timed("draw", computed, Window.Clock())
    Window.Timed("draw: signature", signed, Window.Clock())
    ns.reading = nil
    ns:Fire("WINDOW_DRAWN")
end

-- THE SET IS WORKED OUT IN THE BACKGROUND (Job.lua; the user, 2026-12-28: "there's just so much lag" - "we
-- need to urgently learn how to background processes and not have them take up the main ui"). Draw starts
-- the sum as a job - a few milliseconds a frame - and the window goes on showing what it showed, with
-- "working..." beside its name, until the sum is done; then it is painted. A sum that fits one slice is
-- painted before Draw returns (and so is every sum where the game has no clock to cut by: the tests).
-- A closed window drops it.
--
-- A CHOICE STARTS THE SUM ANEW, NEWS DOES NOT (the user, 2026-12-29: "when i did ll as rogue 60 it is stuck in
-- a 'workign it out' loop"). Whatever changed used to throw the sum under way away and start it from the
-- start - and where things kept changing faster than a sum takes (the game telling of pieces and spells one
-- after another, for a class whose gear it had never shown you), no sum ever came to its end: "Working it
-- out..." for as long as the news went on. Now:
--   a choice of yours (a tab, a target, a view, another character - "CHOICE_CHANGED", a fight starting or
--       ending): the sum under way is for what you no longer ask. Dropped; the new one starts at once.
--   news (your gear, the game telling of an item or a spell, talents, consumables, the place): the sum under
--       way goes on to its end and is shown; then the set is worked out once more, with the news in it.
--
-- NEWS RESTS BETWEEN TWO SUMS (the user, 2026-12-30: "it's still using up a lot of brainpower and sending the
-- game into a slow loop"). Where the news keeps coming - fourteen pieces put on one after another, the game
-- telling of a list's pieces for a minute - each sum was followed by the next at once: the game never had
-- its frames back. Every sum is followed by a rest as long as it took (NEWS_REST at least, NEWS_REST_MOST at
-- most) before a sum made for news alone starts; the news that comes meanwhile is one sum, after it.
-- A choice of yours, and opening the window, never wait.
Window.NEWS_REST, Window.NEWS_REST_MOST = 1.5, 8 -- seconds
local fresh = false -- a choice of yours since the sum under way was started
local again = false -- news came while a sum was under way: when it is shown, once more
local hurry = false -- what waits to be drawn was asked by you (a choice, the window opening): no rest first
local restUntil = 0 -- the game's clock before which a sum for news alone does not start
local refresh -- (below)
function Window.Draw()
    if not frame or not frame:IsShown() then
        return
    end
    if Window.waiting then
        Window.Wait(false) -- (a sum is made: nothing is waited for)
    end
    if ns.Job.Running("view") then
        if not fresh then
            again = true
            Window.stats.kept = (Window.stats.kept or 0) + 1
            return
        end
        Window.stats.restarts = (Window.stats.restarts or 0) + 1
    end
    fresh, again, hurry = false, false, false
    Window.stats.draws = Window.stats.draws + 1
    local began = Window.Clock()
    ns.Job.Cancel("tab") -- (the other roles' numbers are worked out after this one, of what it finds)
    Window.working = true
    ns.Job.Run("view", function()
        return ns.Loadout.Compute()
    end, function(ok, found)
        Window.working = false
        if w.working then
            w.working:Hide()
        end
        if not fresh then
            Window.asked = false -- (what is shown now is what was asked for; a choice made meanwhile has its own sum coming)
        end
        Window.Busy(0) -- (done: the veil goes)
        if ok and frame and frame:IsShown() then
            paint(found, began, Window.Clock())
        end
        do -- (the rest: news alone starts no sum before it is over)
            local ended = Window.Clock()
            local took = began and ended and (ended - began) / 1000 or 0
            restUntil = (ns.Number(_G.GetTime) or 0) + math.max(Window.NEWS_REST, math.min(Window.NEWS_REST_MOST, took))
        end
        if again then
            again = false
            refresh()
        end
    end, ns.Loadout.Abandon)
    if w.working then
        w.working:SetShown(Window.working == true)
    end
end

-- stale: draw again on the next frame, once (several events in one frame make one draw)
local stale = false
function refresh()
    if not frame or not frame:IsShown() or stale then
        return
    end
    stale = true
    local counted = false
    frame:SetScript("OnUpdate", function(self)
        if not hurry and (ns.Number(_G.GetTime) or 0) < restUntil then -- (a choice of yours sets hurry: `changed`)
            if not counted then
                counted = true
                Window.stats.rests = (Window.stats.rests or 0) + 1 -- (news alone: it waits the rest out)
            end
            return
        end
        self:SetScript("OnUpdate", nil)
        stale = false
        ns.SafeCall(Window.Draw)
    end)
end
-- something the set depends on changed: what was drawn is out of date, shown or not.
-- news: what it was, where it is no choice of yours (Window.Draw: a sum under way then goes on to its end)
-- message: the message that said so (nil: asked for by a click - Window.Refresh)
local function changed(news, message)
    dirty = true
    local shown = frame ~= nil and frame:IsShown()
    -- a choice of yours: not news, and not a fight that started or ended by itself
    local choice = not news and message ~= "COMBAT_START" and message ~= "COMBAT_END"
    if shown and Window.waiting then
        if not choice then
            return -- (it waits for you: news and a fight start nothing - Window.Opened)
        end
        Window.Wait(false)
    end
    if not news and (choice or shown) then -- (a fight while the window is closed is no choice of yours)
        fresh, hurry, Window.asked = true, true, true
    end
    if shown and message == "CHOICE_CHANGED" and view then
        -- the row and the chips say what you picked at once; the set follows. (What the game is asked for it
        -- is kept for the sum that follows - ns.Kept)
        ns.reading = true
        ns.SafeCall(drawTop)
        ns.reading = nil
    end
    refresh()
end
Window.Refresh = changed

-- THE WINDOW OPENS ON WHAT IT LAST SHOWED (the user, 2026-12-28: "the lag when you open /ll" - every opening
-- worked the whole set out again, and once more for each other role's tab: about 35 sums an opening in his
-- saved file). The set is worked out again only when something it depends on has changed since it was
-- drawn: your gear, a choice, talents, spells, consumables, a fight (all told by a message: `dirty`), or
-- what no message tells - your sheet's numbers, the buffs on you, your pet, the bank standing open (the
-- signature), a BiS list still being read, or five minutes gone by. (A target you read off the game is
-- read when you ask, and kept: it does not change by itself.)
-- And when it has to be worked out, the window is up first: the sum is made on the next frame.
Window.REUSE_FOR = 300

-- kept: the sheet as the refresh under way read it (the end of a draw); else the game is asked - opening
-- the window is how a change no message tells of is found.
function Window.Signature(kept)
    if kept then
        ns.Loadout.Sheet()
    else
        ns.Rates.Refresh()
    end
    local known = ns.Rates.known
    local sheet = type(known.sheet) == "table" and known.sheet or {}
    local parts = { tostring(ns.class), tostring(known.level), tostring(ns.Loadout.RoleKey()), tostring(ns.Loadout.Mode()),
        tostring(ns.Pool.bankOpen), tostring(ns.First(_G.UnitExists, "pet")) }
    for _, key in ipairs({ "str", "agi", "sta", "int", "spi" }) do
        parts[#parts + 1] = tostring(known[key])
    end
    for _, key in ipairs({ "ap", "rap", "crit", "rangedCrit", "spellCrit", "haste", "rangedHaste", "healing", "manaMax", "health", "armor",
        "spellPen", "expertise", "power" }) do
        parts[#parts + 1] = tostring(sheet[key])
    end
    for _, hand in ipairs({ "main", "off", "shot" }) do
        local told = type(sheet[hand]) == "table" and sheet[hand] or {}
        parts[#parts + 1] = tostring(told.low) .. "-" .. tostring(told.high) .. "@" .. tostring(told.speed)
    end
    for _, school in ipairs({ "holy", "fire", "nature", "frost", "shadow", "arcane" }) do
        parts[#parts + 1] = tostring(type(sheet.spellPower) == "table" and sheet.spellPower[school] or nil)
    end
    for _, kind in ipairs({ "meleeHit", "rangedHit", "spellHit" }) do
        parts[#parts + 1] = tostring(type(known.hit) == "table" and known.hit[kind] or nil)
    end
    local buffs = {}
    for name in pairs(ns.Consumes and ns.Consumes.Buffs() or {}) do
        buffs[#buffs + 1] = name
    end
    table.sort(buffs)
    parts[#parts + 1] = table.concat(buffs, ",")
    return table.concat(parts, "|")
end

function Window.Reusable()
    if dirty or not drawnFor or not view or not view.ready then
        return false
    end
    if view.bis and view.bis.loading then
        return false -- (the list is still being read: the draw moves it on)
    end
    if (ns.Number(_G.GetTime) or 0) - drawnFor.at > Window.REUSE_FOR then
        return false
    end
    return Window.Signature() == drawnFor.signature
end

-- the tag off the window's top edge: shown while it waits for you
function Window.Wait(on)
    Window.waiting = on == true
    local tag = w.wait
    if not tag then
        return
    end
    if Window.waiting then
        local words = "As it was" .. (drawnFor and drawnFor.clock and (" at " .. drawnFor.clock) or "") .. " - click to work it out again"
        tag.words:SetText(words)
        tag:SetWidth(widthOf(tag.words, words) + 16)
    end
    tag:SetShown(Window.waiting)
end

-- OPENING WAITS FOR YOU (the user, 2026-12-31: "when i open ll it is seemingly doing a lot of work from
-- something i was doing before. typically when i start LL i'm doing something new and it should be ready,
-- suspended when open and give it something" - his pick: "Wait for me"). Where what it last showed is out
-- of date - your gear, your sheet, your buffs changed, or five minutes went by - the window opens on it all
-- the same and works NOTHING out: a tag off its top edge says so. A click on the tag works the same set out
-- again; a target, a tab or an option you pick works out that, and only that. News and a fight start
-- nothing while it waits. It does not wait where there is nothing to show yet, nor where a choice of yours
-- is still owed its sum (one made while the window was closed, or closed before its sum was done).
function Window.Opened()
    if Window.Reusable() then
        Window.stats.reused = (Window.stats.reused or 0) + 1
        Window.Wait(false)
        return
    end
    if view and view.ready and drawnFor and not Window.asked and not (view.bis and view.bis.loading) then
        Window.stats.waited = (Window.stats.waited or 0) + 1
        Window.Wait(true)
        return
    end
    Window.Wait(false)
    hurry = true -- (you opened it: no rest first)
    refresh() -- (the window is up at once; the sum is made on the next frame)
end

-- the client's clock for timing, in milliseconds; nil where it has none
function Window.Clock()
    return type(_G.debugprofilestop) == "function" and ns.Number(_G.debugprofilestop) or nil
end

-- how long things take: Window.stats.timing[what] = { last, most, sum, count } in milliseconds
function Window.Timed(what, from, to)
    if not from or not to then
        return
    end
    Window.stats.timing = Window.stats.timing or {}
    local timing = Window.stats.timing[what] or { last = 0, most = 0, sum = 0, count = 0 }
    Window.stats.timing[what] = timing
    local took = to - from
    timing.last, timing.most, timing.sum, timing.count = took, math.max(timing.most, took), timing.sum + took, timing.count + 1
end

function Window.Equip()
    if not view or not view.ready then
        return
    end
    local boss = Window.BossSet(view) -- (a whole raid with a boss picked: that boss's set)
    local run = ns.Equip.Run(boss or view)
    local said
    if run.refused then
        said = "Nothing was put on: " .. run.refused .. "."
    else
        local skipped = {}
        for _, result in ipairs(run.results) do
            if not result.ok then
                skipped[#skipped + 1] = (ns.Pool.SLOT_NAMES[result.slot] or "?") .. " (" .. tostring(result.why) .. ")"
            end
        end
        said = (boss and ("For " .. tostring(boss.boss.name) .. ": put on ") or "Put on ") .. run.done .. " of " .. #run.results .. "."
        if #skipped > 0 then
            said = said .. " Skipped: " .. table.concat(skipped, ", ") .. "."
        end
    end
    Window.said = said
    ns:Print(said)
    refresh()
    return run
end

-- A right-click on a slot: its pick goes on, alone.
function Window.EquipSlot(slotId)
    if not view or not view.ready then
        return
    end
    local name = ns.Pool.SLOT_NAMES[slotId] or "?"
    local changes = false
    for _, change in ipairs(view.changes) do
        changes = changes or change.slot == slotId
    end
    local said, run
    if not changes then
        said = name .. ": what is picked is on already."
    else
        run = ns.Equip.Run(view, slotId)
        local result = run.results[1]
        if run.refused then
            said = "Nothing was put on: " .. run.refused .. "."
        elseif result and result.ok then
            said = "Put on " .. tostring(result.name) .. "."
        else
            said = name .. " was not changed: " .. tostring(result and result.why or "nothing to do") .. "."
        end
    end
    Window.said = said
    ns:Print(said)
    refresh()
    return run
end

-- What the look a moment after Equip found (Equip.lua, "IT CHECKS ITSELF"): nothing when every piece is on;
-- else which went on at the second try, which did not go on at all, and what the game said in red.
function Window.EquipChecked(run)
    local second, missed = {}, {}
    for _, result in ipairs(type(run) == "table" and run.results or {}) do
        local name = ns.Pool.SLOT_NAMES[result.slot] or "?"
        if result.landed == false then
            missed[#missed + 1] = name
        elseif result.again and result.landed then
            second[#second + 1] = name
        end
    end
    local parts = {}
    if #second > 0 then
        parts[#parts + 1] = "Second try: " .. table.concat(second, ", ") .. " went on."
    end
    if #missed > 0 then
        local said = "Did not go on: " .. table.concat(missed, ", ") .. "."
        if type(run.game) == "table" and #run.game > 0 then
            said = said .. ' The game said: "' .. table.concat(run.game, '" / "') .. '"'
        end
        parts[#parts + 1] = said
    end
    if #parts == 0 then
        return nil
    end
    local said = table.concat(parts, " ")
    Window.said = said
    ns:Print(said)
    refresh()
    return said
end
ns:Listen("EQUIP_CHECKED", Window.EquipChecked)

function ns.Toggle()
    if not ns.db then
        return
    end
    if not frame then
        build()
    end
    if frame:IsShown() then
        frame:Hide()
    else
        Window.stats.opens = Window.stats.opens + 1
        frame:Show()
    end
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown() and true or false
end

-- (what started the sums is counted while the window is up - Window.stats.causes, in '/ll diag': a set that
-- is worked out over and over names what keeps asking for it)
local NEWS = { GEAR_CHANGED = true, TALENTS_CHANGED = true, SPELLS_CHANGED = true, CONSUMES_CHANGED = true }
local function cause(name)
    if frame and frame:IsShown() then
        Window.stats.causes[name] = (Window.stats.causes[name] or 0) + 1
    end
end
for _, message in ipairs({ "GEAR_CHANGED", "CHOICE_CHANGED", "TALENTS_CHANGED", "SPELLS_CHANGED", "CONSUMES_CHANGED", "COMBAT_START",
    "COMBAT_END" }) do
    ns:Listen(message, function()
        cause(message)
        changed(NEWS[message] and message or nil, message)
    end)
end
-- a choice lights its tab and its view's button at once: the set follows when it is worked out
ns:Listen("CHOICE_CHANGED", function()
    if frame and frame:IsShown() then
        Window.DrawTabs()
        Window.TintModes()
    end
end)
ns:Listen("LOGIN", function()
    ns.Place.OnChange(function()
        ns.SafeCall(function()
            cause("place")
            changed("place")
        end)
    end)
end)

------------------------------------------------------------------------
-- The same choices by command
------------------------------------------------------------------------
ns:RegisterCommand("role", "<name>: the role the set is for ('/ll role' lists yours)", function(rest)
    local word = string.lower(rest or "")
    -- a role your class can add: its name adds it (and takes it), its name and "off" takes it away
    local off = string.match(word, "^(.-)%s+off$")
    local added
    for _, extra in ipairs(ns.Loadout.OptionalRoles()) do
        local want = off or word
        if want ~= "" and (extra.key == want or string.find(string.lower(extra.name), want, 1, true)) then
            if off then
                ns.Loadout.SetRoleAdded(extra.key, false)
                ns:Print(extra.name .. " is off your roles.")
                return
            elseif not extra.on then
                ns.Loadout.SetRoleAdded(extra.key, true)
                added = extra.key
            end
        end
    end
    for _, choice in ipairs(roleChoices()) do
        if word ~= "" and (choice.key == word or string.find(string.lower(choice.text), word, 1, true)) then
            ns.Loadout.SetRole(choice.key)
            ns:Print("best for: " .. choice.text .. (added == choice.key
                and (" - added to your roles ('/ll role " .. choice.key .. " off' takes it away).") or "."))
            return
        end
    end
    local names, more = {}, {}
    for _, choice in ipairs(roleChoices()) do
        names[#names + 1] = choice.key .. " (" .. choice.text .. ")"
    end
    for _, extra in ipairs(ns.Loadout.OptionalRoles()) do
        if not extra.on then
            more[#more + 1] = extra.key .. " (" .. extra.name .. ") - '/ll role " .. extra.key .. "' adds it"
        end
    end
    ns:Print("roles: " .. table.concat(names, ", ") .. ". In use: " .. ns.Loadout.RoleKey() .. "."
        .. (#more > 0 and (" Not shown: " .. table.concat(more, "; ") .. ".") or ""))
end)

ns:RegisterCommand("place", "here | none | <biome>: the place the set is for", function(rest)
    local word = string.lower(rest or "")
    if not ns.Place.Available() then
        ns:Print("places need the addon AKForeverBiomes: it tells where a bonus counts.")
        return
    end
    for _, choice in ipairs(ns.Loadout.PlaceChoices()) do
        if word ~= "" and (choice.key == word or string.find(string.lower(choice.text), word, 1, true)) then
            ns.Loadout.SetPlace(choice.key)
            ns:Print("in: " .. choice.text .. ".")
            return
        end
    end
    local names = {}
    for _, choice in ipairs(ns.Place.Choices()) do
        names[#names + 1] = choice.key
    end
    ns:Print("places: " .. table.concat(names, ", ") .. ". In use: " .. ns.Loadout.PlaceChoice() .. ".")
end)

ns:RegisterCommand("against", "anything | undead | demon | beast | ...: the kind of monster the set is for", function(rest)
    local word = string.lower(rest or "")
    for _, choice in ipairs(ns.Loadout.AgainstChoices()) do
        if word ~= "" and (choice.key == word or string.find(string.lower(choice.text), word, 1, true) == 1) then
            ns.Loadout.SetAgainst(choice.key)
            ns:Print("against: " .. choice.text .. ".")
            return
        end
    end
    local names = {}
    for _, choice in ipairs(ns.Loadout.AgainstChoices()) do
        names[#names + 1] = string.lower(choice.text)
    end
    ns:Print("against: " .. table.concat(names, ", ") .. ". In use: " .. (ns.Loadout.Against() or "anything") .. ".")
end)

ns:RegisterCommand("hit", "<per cent> | off: the chance to hit the set must reach, for the role in use", function(rest)
    local key = ns.Loadout.RoleKey()
    local role = ns.Worth.ROLES[key]
    if not role.hit then
        ns:Print(role.name .. " does not live by hitting: no hit to reach."
            .. (role.atLeast and " For the mana per 5 a healing set must reach: '/ll mp5 100'." or ""))
        return
    end
    local word = string.lower(rest or "")
    local wish = tonumber((string.match(word, "^([%d%.]+)%%?$")))
    if word == "off" or word == "0" then
        ns.Loadout.SetMinHit(key, nil)
    elseif wish then
        ns.Loadout.SetMinHit(key, wish)
    elseif word ~= "" then
        ns:Print("'/ll hit 8' or '/ll hit off'.")
        return
    end
    local now = ns.Loadout.MinHit(key)
    ns:Print(role.name .. ": " .. (now and ("hit at least " .. number(now) .. "%.") or "no hit to reach."))
end)

-- the words beside the "at least" box, for the tests: "hit at least" | "mana per 5 at least"
function Window.AtLeastWords()
    local role = view and view.ready and view.role or nil
    if not role or not (role.hit or role.atLeast) then
        return nil
    end
    return role.hit and "hit at least" or "mana per 5 at least"
end

-- where the fight's length is from, for the end of a sentence: "." | " (your kill)." | ...
local function fightFrom(spec)
    if spec.fightFrom == "kills" then
        return spec.kills == 1 and " (your kill)." or (" (the middle of your " .. spec.kills .. " kills).")
    end
    return spec.fightFrom == "typed" and "." or " (the usual)."
end

-- a whole raid is the target: a boss's own numbers are typed with that boss picked
local function wholeRaid()
    if not ns.Loadout.Raid() then
        return false
    end
    ns:Print("A whole raid is the target: pick the boss it is for first ('/ll target <its name>') - each boss keeps its own numbers.")
    return true
end

ns:RegisterCommand("fight", "<minutes> | <seconds>s | off | forget: how long the fight lasts, for the target in use (a boss keeps its own, and your kill times)", function(rest)
    if wholeRaid() then
        return
    end
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if word == "forget" then
        local spec = ns.Loadout.Target(ns.Rates.known.level)
        if not spec.boss then
            ns:Print("Kill times are kept for the bosses of a raid: pick one with '/ll target <a boss's name>'.")
            return
        end
        local count = ns.Loadout.ForgetKills(spec.boss)
        ns:Print(spec.label .. ": " .. (count == 0 and "no kill times kept." or (count .. (count == 1 and " kill time" or " kill times") .. " forgotten.")))
        return
    end
    local seconds = tonumber((string.match(word, "^([%d%.]+)%s*s[ec]*$")))
    local minutes = tonumber((string.match(word, "^([%d%.]+)%s*m?[in]*$")))
    if word == "off" or word == "reset" then
        ns.Loadout.SetFight(nil)
    elseif seconds and seconds > 0 then
        ns.Loadout.SetFight(seconds)
    elseif minutes and minutes > 0 then
        ns.Loadout.SetFight(minutes * 60)
    elseif word ~= "" then
        ns:Print("'/ll fight 5' (minutes), '/ll fight 90s' or '/ll fight off'.")
        return
    end
    local spec = ns.Loadout.Target(ns.Rates.known.level)
    ns:Print("Against " .. spec.label .. ": a fight of " .. Window.Minutes(spec.fight) .. fightFrom(spec))
    local kills = spec.boss and ns.Loadout.Kills(spec.boss) or {}
    if #kills > 0 then
        for i = 1, #kills do
            kills[i] = Window.Minutes(kills[i])
        end
        ns:Print("Kills, the newest last: " .. table.concat(kills, ", ") .. ".")
    end
end)

ns:RegisterCommand("need", "<fire | nature | frost | shadow | arcane | holy | defense> <number | off>: what the set must reach for the target in use (a boss keeps its own)", function(rest)
    local L = ns.Loadout
    local kind, word = string.match(string.lower(rest or ""), "^%s*(%a*)%s*(.-)%s*$")
    local roleKey = L.RoleKey()
    if wholeRaid() then
        return
    end
    if kind ~= "" then
        local points = tonumber(word)
        if not L.NEED_NAMES[kind] or not (points or word == "off") then
            ns:Print("'/ll need <fire | nature | frost | shadow | arcane | holy | defense> <number | off>'.")
            return
        end
        if kind == "defense" and not L.TANKS[roleKey] then
            ns:Print("A defense to reach is for a tank's set; " .. ns.Worth.ROLES[roleKey].name .. " has none.")
            return
        end
        L.SetNeed(kind, points)
    end
    local said = {}
    for _, need in ipairs(L.Needs(roleKey)) do
        said[#said + 1] = L.NEED_NAMES[need.kind] .. " " .. number(need.want)
    end
    local whom = "Against " .. tostring(L.Target(ns.Rates.known.level).label) .. ", the set must reach"
    if #said == 0 then
        ns:Print(whom .. " nothing. '/ll need fire 150', '/ll need defense 440', '/ll need fire off'.")
    else
        ns:Print(whom .. ": " .. table.concat(said, ", ") .. ".")
    end
end)

ns:RegisterCommand("hits", "physical | magic | off: what the fight hits with - a tank's set, and any set against a player, count it (a boss keeps its own)", function(rest)
    local L = ns.Loadout
    local word = string.match(string.lower(rest or ""), "^%s*(.-)%s*$")
    if wholeRaid() then
        return
    end
    if word ~= "" then
        if word ~= "off" and not L.HITS[word] then
            ns:Print("'/ll hits physical | magic | off'.")
            return
        end
        L.SetHits(word ~= "off" and word or nil)
    end
    local hits = L.Hits()
    local counts = L.HitsCount(L.Compute())
    local said = hits and ("Marked: the fight hits with " .. (hits == "magic" and "magic" or "physical damage") .. ".")
        or "Not marked: a tank is taken to be hit (all physical), a set against a player to take half of each."
    ns:Print(said .. (counts and "" or " Nothing in this set's number counts it: a tank's set and a set against a player do."))
end)

ns:RegisterCommand("mp5", "<number> | off: the mana per 5 while casting a healing set must reach", function(rest)
    local key = ns.Loadout.RoleKey()
    local role = ns.Worth.ROLES[key]
    if not role.atLeast then
        ns:Print("'/ll mp5' is for a healing set; " .. role.name .. " has no mana to reach.")
        return
    end
    local word = string.lower(rest or "")
    local wish = tonumber((string.match(word, "^([%d%.]+)$")))
    if word == "off" or word == "0" then
        ns.Loadout.SetMinHit(key, nil)
    elseif wish then
        ns.Loadout.SetMinHit(key, wish)
    elseif word ~= "" then
        ns:Print("'/ll mp5 100' or '/ll mp5 off'.")
        return
    end
    local now = ns.Loadout.MinHit(key)
    ns:Print(role.name .. ": " .. (now and ("mana per 5 while casting at least " .. number(now) .. ".") or "no mana per 5 to reach."))
end)

-- What the target does to you, in words: its level, its armor, what it resists - and what your spell
-- penetration is worth against it.
-- what the fight box shows: the fight's length in minutes
function Window.FightText(target)
    return number((target.fight or ns.Loadout.FIGHT) / 60)
end

-- seconds as words: "3 min", "1 min 30 sec", "45 sec"
function Window.Minutes(seconds)
    seconds = math.floor((type(seconds) == "number" and seconds or 0) + 0.5)
    local minutes, rest = math.floor(seconds / 60), seconds % 60
    if minutes == 0 then
        return rest .. " sec"
    end
    return minutes .. " min" .. (rest > 0 and (" " .. rest .. " sec") or "")
end

function Window.TargetLines(model)
    local target, state = model.target, model.state
    if type(target) ~= "table" or type(state) ~= "table" or type(state.target) ~= "table" then
        return {}
    end
    local derived = state.target
    local lines = {}
    lines[#lines + 1] = "Target: " .. (target.player and "a player of your level" or target.offset == 0 and "your level"
        or (target.offset .. (target.offset == 1 and " level" or " levels") .. " above you"))
        .. " - " .. number(derived.meleeMiss) .. "% of swings and " .. number(derived.spellMiss) .. "% of spells miss"
        .. (target.player and "; no glancing blows." or ".")
    local from = " (the usual: '/ll fight 5' for five minutes)"
    if target.fightFrom == "typed" then
        from = target.killTime and (" (typed; your kills say " .. Window.Minutes(target.killTime) .. ": '/ll fight off' takes that)") or " (typed)"
    elseif target.fightFrom == "kills" then
        from = (target.kills == 1 and " (your kill" or (" (the middle of your " .. target.kills .. " kills")) .. ": '/ll fight 5' for your own)"
    end
    lines[#lines + 1] = "A fight of " .. Window.Minutes(derived.fight or ns.Loadout.FIGHT) .. from
        .. ": the mana bar, the potions and the long cooldowns are counted over it."
    lines[#lines + 1] = "Armor " .. number(target.armor) .. " (" .. (target.armorFrom == "typed" and "typed" or target.armorFrom == "target" and "told by the client"
        or target.player and "a guess between cloth and plate - type the one you fight" or "the usual for its level") .. "): stops "
        .. number(derived.armor * 100) .. "% of physical damage (" .. tostring(target.armorRule) .. " rule)."
    if model.survival then
        local s = model.survival
        lines[#lines + 1] = "Survival counts " .. (s.power < 1 and "half: the set is measured by what you do, your effective health counted half as much."
            or "in full: the set is measured by what you do before you die.") .. " 1% more effective health is worth "
            .. s.power .. "% more " .. (model.unit == "HPS" and "healing" or "damage") .. "."
        lines[#lines + 1] = "Yours: " .. number(state.health or 0) .. " health, " .. number(state.armor or 0) .. " armor = " .. number(s.ehpNow)
            .. " effective health (half of what hits you taken as physical). A point of health: "
            .. string.format("%.3f", model.weights.health or 0) .. " " .. model.unit .. ", of armor: " .. string.format("%.3f", model.weights.armor or 0) .. "."
    elseif target.player then
        lines[#lines + 1] = "Survival is not counted: the client did not tell your health."
    end
    local own = {}
    for _, school in ipairs(ns.Model.SCHOOLS) do
        if (target.resist[school] or 0) > 0 then
            own[#own + 1] = school .. " " .. number(target.resist[school]) .. " (" .. number(ns.Model.Resisted(state, school) * 100) .. "% of a spell resisted)"
        end
    end
    local pen = state.spellPen or 0
    if #own > 0 then
        lines[#lines + 1] = "Resistance: " .. table.concat(own, ", ") .. ". Your spell penetration: " .. number(pen) .. "."
    else
        lines[#lines + 1] = "No resistance of its own: spell penetration adds damage here"
            .. (pen > 0 and (" (yours: " .. number(pen) .. ", " .. number(-ns.Model.Resisted(state, "fire") * 100) .. "% more on a spell that is not holy)") or "") .. "."
    end
    local worth = model.weights and model.weights.spellPen or 0
    lines[#lines + 1] = worth > 0 and ("A point of spell penetration: " .. string.format("%.3f", worth) .. " " .. model.unit .. ".")
        or "Spell penetration adds nothing: no spell you use takes it (holy, or none at all)."
    return lines
end

-- '/ll enchants': the enchant that adds the most in every slot of the set
ns:RegisterCommand("enchants", "the enchant, armor kit or scope that adds the most in each slot of the set", function()
    local current = ns.Loadout.Compute()
    if not current.ready then
        ns:Print(current.why)
        return
    end
    for index, line in ipairs(Window.EnchantLines(current)) do
        if index == 1 then
            ns:Print(line)
        else
            print(line)
        end
    end
end)

-- '/ll consumes': the consumables that add the most on top of the set
ns:RegisterCommand("consumes", "the food, flask, elixirs and weapon oil or stone that add the most to the number", function()
    local current = ns.Loadout.Compute()
    if not current.ready then
        ns:Print(current.why)
        return
    end
    local consumes = current.consumes
    if not consumes then
        ns:Print("Consumables are weighed by the model, and there is none for " .. current.role.name .. " here (" .. tostring(current.noModel) .. ").")
        return
    end
    if #consumes.picks == 0 then
        ns:Print(consumes.waiting > 0 and ("Asking the game about " .. consumes.waiting .. " consumables - ask again in a moment.")
            or "No consumable in the list adds to this.")
        return
    end
    ns:Print("With these on top of the set: " .. GOLD .. number(consumes.total) .. "|r " .. current.model.unit .. " (" .. GREEN .. "+"
        .. number(consumes.total - consumes.base) .. "|r)" .. (current.model.survival and (", " .. number(consumes.measureGain * 100) .. "% more " .. Window.SurvivalWords(current.model.survival.power)) or "")
        .. (consumes.waiting > 0 and (" - still asking about " .. consumes.waiting) or "") .. ":")
    for _, pick in ipairs(consumes.picks) do
        print("   " .. GOLD .. (pick.on and "on" or ("+" .. number(pick.gain))) .. "|r  " .. tostring(pick.name) .. " (" .. pick.kind .. ") - "
            .. (pick.have and ("you carry " .. pick.have) or tostring(pick.source)))
    end
end)

-- '/ll target': the target the model's number is against
local OFFSET_KEYS = { boss = "boss", ["+3"] = "boss", ["3"] = "boss", ["+2"] = "up2", ["2"] = "up2", ["+1"] = "up1", ["1"] = "up1",
    same = "same", ["+0"] = "same", ["0"] = "same", player = "player", pvp = "player", survival = "player2" }
ns:RegisterCommand("target", "boss | +2 | +1 | same | pvp | survival | mine - and 'armor <n>', 'resist <n>', 'resist <school> <n>' ('reset' takes one back)", function(rest)
    local words = {}
    for word in string.gmatch(string.lower(rest or ""), "%S+") do
        words[#words + 1] = word
    end
    local function amount(word)
        if word == "reset" then
            return nil, true
        end
        local value = tonumber(word)
        return value, value ~= nil and value >= 0
    end
    local first = words[1]
    if OFFSET_KEYS[first or ""] then
        ns.Loadout.SetTargetKey(OFFSET_KEYS[first])
    elseif first == "mine" or first == "read" then
        local ok, read = ns.Loadout.ReadTarget()
        if not ok then
            ns:Print(read)
            return
        end
        ns:Print("Target read: " .. read.label .. ". " .. (read.told.armor and ("Armor " .. number(read.armor) .. ".") or "The client did not tell its armor: the usual for its level is assumed ('/ll target armor <n>' for your own).")
            .. " " .. (read.told.resist and "Its resistances were told." or "The client did not tell its resistances: none assumed ('/ll target resist <n>')."))
    elseif (first == "armor" or first == "resist") and wholeRaid() then
        return
    elseif first == "armor" then
        local value, ok = amount(words[2])
        if not ok then
            ns:Print("'/ll target armor <number>' or '... armor reset'.")
            return
        end
        ns.Loadout.SetTargetArmor(value)
    elseif first == "resist" then
        local school = ns.Loadout.SCHOOL_INDEX[words[2] or ""] and words[2] or nil
        local value, ok = amount(school and words[3] or words[2])
        if not ok then
            ns:Print("'/ll target resist <number>' (every school), '... resist fire <number>', or 'reset' for the number.")
            return
        end
        ns.Loadout.SetTargetResist(school, value)
    elseif first then
        -- a boss by a part of its name: "/ll target wild king"
        local wanted, found = string.lower(string.match(rest or "", "^%s*(.-)%s*$")), nil
        for _, boss in ipairs(ns.Loadout.Bosses()) do
            if string.find(string.lower(boss.name), wanted, 1, true) then
                found = found or boss
            end
        end
        -- no boss of that name: a raid's, whole ("/ll target barrow deeps")
        for _, raid in ipairs(ns.Loadout.Raids()) do
            if not found and string.find(string.lower(raid.name), wanted, 1, true) then
                found = raid
            end
        end
        if not found then
            ns:Print("'/ll target boss | +2 | +1 | same | pvp | survival | mine', '/ll target <a boss's, a raid's or a dungeon's name>', '/ll target armor <n>', '/ll target resist <n>' or '... resist <school> <n>'.")
            return
        end
        ns.Loadout.SetTargetKey(found.key)
    end
    local current = ns.Loadout.Compute()
    if current.ready and current.raid then
        ns:Print("Against " .. current.raid.name .. ", the whole " .. (current.raid.kind or "raid") .. ": " .. GOLD .. number(current.raid.now) .. "|r " .. tostring(current.raid.unit)
            .. " as you stand, over its " .. #current.raid.bosses .. " bosses. '/ll raid' has each of them.")
        return
    end
    -- a boss whose kind is known: what the set is counted against, and how far that is proven
    local function kindLine()
        local spec = ns.Loadout.Target(ns.Rates.known.level)
        if spec.kind and not ns.Loadout.Against() then
            local name = spec.kind
            for _, kind in ipairs(ns.Items.KINDS) do
                name = kind.key == spec.kind and kind.name or name
            end
            print("   Counted as " .. name .. ": " .. (spec.kindFrom == "g" and "the game's own word for it."
                or (spec.kindFrom == "seen" and "the game said so when you fought it."
                or "Classic's kind for it, not checked on Forever.")) .. " ('/ll against' for your own.)")
        end
    end
    if not current.ready or not current.model then
        local spec = ns.Loadout.Target(ns.Rates.known.level)
        ns:Print("Target: " .. spec.label .. ", armor " .. number(spec.armor) .. ". (No model for the role in use: the target changes nothing there.)")
        kindLine()
        return
    end
    ns:Print("Against " .. current.model.target.label .. ": " .. GOLD .. number(current.model.now) .. "|r " .. current.model.unit .. " as you stand.")
    kindLine()
    for _, line in ipairs(Window.TargetLines(current.model)) do
        print("   " .. line)
    end
end)

-- '/ll model': what the number is made of, what it leaves out
-- '/ll drops': what the target's place has that beats the set, as lines (the "Drops here" list)
function Window.HereLines(list, unit)
    local lines = { "Drops in " .. tostring(list.here.name) .. " that beat your set: " .. list.better
        .. (list.locked > 0 and (", and " .. list.locked .. " in grey (not yours to get yet)") or "")
        .. (list.waiting > 0 and (" - still asking the game about " .. list.waiting) or "") .. "." }
    for index, row in ipairs(list.rows) do
        if index > 20 then
            lines[#lines + 1] = GREY .. "... and " .. (#list.rows - 20) .. " more: the 'Drops here' button has them all.|r"
            break
        end
        lines[#lines + 1] = (row.locked and (GREY .. "(grey) ") or (GOLD .. "+" .. number(row.gain) .. "|r  ")) .. tostring(row.piece.name)
            .. " (" .. tostring(row.slotName) .. ") - " .. tostring(row.tag) .. (row.words ~= "" and (": " .. row.words) or "")
            .. ((row.needs or "") ~= "" and (" - needs " .. row.needs) or "") .. (row.locked and "|r" or "")
    end
    return lines
end

ns:RegisterCommand("drops", "with a raid, a dungeon or a boss of one as the target: what drops there that beats your set", function()
    local current = ns.Loadout.Compute()
    local here = ns.Loadout.Here()
    if not here then
        ns:Print("No raid or dungeon is the target: pick one in the target's menu, or '/ll target <its name>'.")
        return
    end
    local list = ns.Upgrades.Here(current, here)
    if list.why then
        ns:Print(list.why)
        return
    end
    for index, line in ipairs(Window.HereLines(list, current.role and current.role.unit)) do
        if index == 1 then
            ns:Print(line)
        else
            print("   " .. line)
        end
    end
end)

-- '/ll sets': the sets your gear belongs to, and what each bonus is to the number
function Window.SetLines(current)
    local lines = {}
    local unit = current.role and current.role.unit or ""
    for _, set in ipairs(current.sets or {}) do
        lines[#lines + 1] = GOLD .. set.name .. "|r: " .. Window.SetCount(set) .. " in the set shown"
            .. (set.was ~= set.count and (" (" .. set.was .. " on now)") or "") .. "."
        for _, bonus in ipairs(set.bonuses) do
            local state = bonus.on and (GREEN .. "on|r") or (bonus.wasOn and (RED .. "given up|r") or (GREY .. "not reached|r"))
            lines[#lines + 1] = "   (" .. bonus.need .. (bonus.guessed and "?" or "") .. ") " .. tostring(bonus.text) .. " - "
                .. (bonus.counted and ("counted, worth " .. number(bonus.score) .. " " .. unit) or "not counted: words the number does not read")
                .. " - " .. state
        end
    end
    return lines
end

ns:RegisterCommand("sets", "the sets your gear belongs to: which bonuses the number counts, and what each is worth", function()
    local current = ns.Loadout.Compute()
    if not current.ready then
        ns:Print(current.why)
        return
    end
    local lines = Window.SetLines(current)
    if #lines == 0 then
        ns:Print("None of your gear belongs to a set.")
        return
    end
    ns:Print("Set bonuses - a bonus counts for the set that holds enough pieces ('?': how many it takes was not told: taken to be that):")
    for _, line in ipairs(lines) do
        print("   " .. line)
    end
end)

ns:RegisterCommand("raid", "a whole raid as the target: every boss's number in the one set, and its swaps", function()
    local current = ns.Loadout.Compute()
    if not current.ready then
        ns:Print(current.why)
        return
    end
    if not current.raid then
        local names = {}
        for _, raid in ipairs(ns.Loadout.Raids()) do
            names[#names + 1] = "'/ll target " .. string.lower(raid.name) .. "'"
        end
        ns:Print("No whole raid or dungeon is the target. Pick one in the target's menu (the first line of its own branch)"
            .. (#names > 0 and (", or " .. table.concat(names, ", ")) or "") .. ".")
        return
    end
    for index, line in ipairs(Window.RaidLines(current.raid)) do
        if index == 1 then
            ns:Print(line)
        else
            print("   " .. line)
        end
    end
end)

-- BEFORE BIS STARTS (the user, 2026-12-23: "can we put some type of warning on bis that this is expected to
-- take 30-60 seconds, most of the computing power, be somewhere out of combat"). The first time in a
-- session the button asks; once the game's list is read, BiS is there in a moment and nothing is asked.
Window.BIS_WARNING = "The first time, BiS reads every piece of gear in the game that you could wear: expect 30 to 60 seconds, "
    .. "with the game using most of your computer and running slowly meanwhile. Start it somewhere safe, out of combat. "
    .. "It pauses in a fight and when this window is closed; your own set is shown until it is done."
Window.BIS_COMBAT = "BiS is not started in a fight: it takes most of the computer for a while. Ask again when the fight is over."
local warning
function Window.HideBisWarning()
    if warning then
        warning:Hide()
    end
end
local function bisWarning()
    if warning or not frame then
        return warning
    end
    warning = CreateFrame("Frame", "LoadoutLabForeverBisWarning", frame)
    warning:SetSize(320, 170)
    warning:SetPoint("TOP", frame, "TOP", 0, -70)
    if type(warning.SetFrameStrata) == "function" then
        warning:SetFrameStrata("DIALOG")
    end
    if type(warning.EnableMouse) == "function" then
        warning:EnableMouse(true) -- (a click on it is not a click on the slot under it)
    end
    framed(warning)
    warning.title = text(warning, "GameFontNormal")
    warning.title:SetPoint("TOP", warning, "TOP", 0, -10)
    warning.title:SetText("BiS takes a while")
    warning.words = text(warning, "GameFontHighlightSmall", 296, "LEFT")
    warning.words:SetPoint("TOPLEFT", warning, "TOPLEFT", 12, -30)
    if type(warning.words.SetWordWrap) == "function" then
        warning.words:SetWordWrap(true)
    end
    warning.words:SetText(Window.BIS_WARNING)
    local function choice(name, words, x, onClick)
        local button = CreateFrame("Button", name, warning)
        button:SetSize(90, 20)
        button:SetPoint("BOTTOM", warning, "BOTTOM", x, 10)
        framed(button)
        button.words = text(button, "GameFontHighlightSmall", 90, "CENTER")
        button.words:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.words:SetText(words)
        button:SetScript("OnClick", function()
            ns.SafeCall(onClick)
        end)
        return button
    end
    warning.start = choice("LoadoutLabForeverBisStart", "Start", -52, function()
        warning:Hide()
        if ns.inCombat then
            ns:Print(Window.BIS_COMBAT)
        else
            ns.Loadout.SetMode("bis")
        end
    end)
    tint(warning.start, "lit")
    warning.cancel = choice("LoadoutLabForeverBisCancel", "Not now", 52, function()
        warning:Hide()
    end)
    warning:Hide()
    return warning
end

-- The BiS button: "on" (it is up already), "combat" (refused: said in chat), "started" (the list is read
-- already: no need to ask), "asked" (the warning is up: Start starts it).
function Window.AskBis()
    if ns.Loadout.Mode() == "bis" then
        return "on"
    end
    if ns.inCombat then
        ns:Print(Window.BIS_COMBAT)
        return "combat"
    end
    if ns.Upgrades.BisWhole() then
        ns.Loadout.SetMode("bis")
        return "started"
    end
    local dialog = bisWarning()
    if not dialog then
        ns.Loadout.SetMode("bis") -- (no window to ask in)
        return "started"
    end
    dialog:Show()
    return "asked"
end

-- the BiS set in words, slot by slot: the piece, where it is to be had (or "yours"), its enchant
function Window.BisLines(current)
    local lines = {}
    for _, row in ipairs(current and current.rows or {}) do
        local pick = row.pick
        if pick and not row.comesOff then
            local from = "yours"
            if pick.bis then
                from = tostring(pick.bis.tag) .. ((pick.bis.words or "") ~= "" and (": " .. pick.bis.words) or "")
            end
            local enchant = row.bisEnchant
            lines[#lines + 1] = "   " .. tostring(row.slotName) .. ": " .. tostring(pick.piece.name) .. GREY .. " - " .. from .. "|r"
                .. (enchant and (" - " .. BLUE .. "enchant: " .. tostring(enchant.name)
                    .. (enchant.kept and " (yours)" or (enchant.words ~= "" and (" (" .. enchant.words .. ")") or "")) .. "|r") or "")
        end
    end
    return lines
end

ns:RegisterCommand("bis", "the best set of everything you could get now, with its enchants, in the slots and (typed again) in chat ('/ll mine' brings your own back)", function()
    if ns.Loadout.Mode() ~= "bis" then
        -- (typed: the words of the warning, and it starts - but not in a fight)
        if ns.inCombat then
            ns:Print(Window.BIS_COMBAT)
            return
        end
        if not ns.Upgrades.BisWhole() then
            ns:Print(Window.BIS_WARNING)
        end
    end
    ns.Loadout.SetMode("bis")
    ns:Print("BiS: the best set of everything you could get now, with the best enchant on each piece - for this role, target, place and kind of monster. '/ll mine' brings your own back.")
    -- (typed while BiS is up - the view in hand is a BiS one: the set in words)
    if view and view.bis and not view.bis.loading then
        for _, line in ipairs(Window.BisLines(view)) do
            print(line)
        end
    elseif view and view.bis then
        ns:Print(Window.BisProgress(view.bis) .. ".")
    end
end)
ns:RegisterCommand("sources", "where gear may come from, in BiS and every list: '<name> on|off' ticks or unticks one (quests, dungeons, raids, pvp, vendors, crafted, world, named, bop, boe, green, blue, purple), 'all' ticks everything", function(rest)
    local U = ns.Upgrades
    local words = {}
    for word in string.gmatch(string.lower(rest or ""), "%S+") do
        words[#words + 1] = word
    end
    local function said()
        local on, off = {}, {}
        for _, list in ipairs({ U.SOURCES, U.BINDS, U.QUALITIES }) do
            for _, source in ipairs(list) do
                local into = U.SourcesOff()[source.key] and off or on
                into[#into + 1] = source.text
            end
        end
        ns:Print("sources ticked: " .. (#on > 0 and table.concat(on, ", ") or "none") .. "."
            .. (#off > 0 and (" Left out: " .. table.concat(off, ", ") .. ".") or ""))
    end
    if #words == 0 then
        said()
        return
    end
    if words[1] == "all" or words[1] == "everything" then
        U.SetSourcesAll()
        said()
        return
    end
    local to = words[#words]
    if to ~= "on" and to ~= "off" then
        ns:Print("'/ll sources <name> on' or '... off' - names: quests, dungeons, raids, pvp, vendors, crafted, world, named, bop, boe, green, blue, purple; '/ll sources all' ticks everything.")
        return
    end
    local name = table.concat(words, " ", 1, #words - 1)
    for _, list in ipairs({ U.SOURCES, U.BINDS, U.QUALITIES }) do
        for _, source in ipairs(list) do
            if name ~= "" and (source.key == name or string.find(string.lower(source.text), name, 1, true) or string.lower(source.short) == name) then
                U.SetSource(source.key, to == "on")
                said()
                return
            end
        end
    end
    ns:Print("no source '" .. name .. "'.")
end)
ns:RegisterCommand("trip", "<seconds> | off: in and out of melee (a hunter), the seconds of shooting one trip in and back costs", function(rest)
    local L = ns.Loadout
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if word == "off" or word == "reset" then
        L.SetWeaveTrip(nil)
    elseif word ~= "" then
        local seconds = tonumber((string.gsub(word, "s$", "")))
        if not seconds or not L.SetWeaveTrip(seconds) then
            ns:Print("'/ll trip 1.5': the seconds of shooting a trip into melee costs you (0 to " .. L.TRIP_MOST .. "); '/ll trip off': " .. number(ns.Model.WEAVE_TRIP) .. ".")
            return
        end
    end
    ns:Print("in and out: a trip into melee and back costs " .. number(L.WeaveTrip()) .. " s of shooting"
        .. (type(ns.cdb.weaveTrip) == "number" and "" or " (the starting figure: '/ll trip <seconds>' says yours)") .. ".")
end)
local function soloCommand(rest)
    local L = ns.Loadout
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if word == "on" or word == "yes" then
        L.SetTanking(true)
    elseif word == "off" or word == "no" then
        L.SetTanking(false)
    elseif word == "auto" or word == "reset" then
        L.SetTanking(nil)
    elseif word ~= "" then
        ns:Print("'/ll solo on', '/ll solo off' or '/ll solo auto'.")
        return
    end
    local said = ns.cdb.tanking
    local solo = L.BeingHit(L.RoleKey())
    ns:Print((solo and "solo: the enemy faces you" or "with a tank: you stand behind the enemy")
        .. (said == nil and " (as the role has it: '/ll solo on' or 'off' says otherwise)" or " (your choice: '/ll solo auto' takes it back)")
        .. (solo and (" - it parries your swings, what must come from behind is out, and what answers a dodge is counted by your dodge chance, an enemy swing every "
            .. number(ns.Model.ENEMY_SWING) .. " s.") or " - no parries, and what answers a dodge of yours is not counted."))
end
ns:RegisterCommand("talents", "the talents the set is worked out with: 'mine', 'other' (your other spec), the name of a build saved in AKForeverTalents, or a talent loadout string pasted after it - a what-if, nothing is bought", function(rest)
    local T = ns.Talents
    local word = string.match(rest or "", "^%s*(.-)%s*$")
    if string.lower(word) == "moves" then
        -- the talent moves, in chat (the side panel's list: UpgradeList.MoveRows)
        local view = Window.view
        local made = ns.UpgradeList.MoveRows(view)
        ns.Talents.Trying(nil)
        for index, row in ipairs(made.rows) do
            if row.move then
                local name, gain = ns.UpgradeList.RowText(row)
                print("   " .. index .. ". " .. gain .. "  " .. name)
            end
        end
        ns:Print(made.status)
        return
    end
    if word ~= "" then
        local low = string.lower(word)
        local key, text
        if low == "mine" or low == "off" or low == "reset" then
            key = "mine"
        elseif low == "other" then
            key = "other"
        else
            for _, build in ipairs(T.Saved()) do
                if string.lower(build.name) == low then
                    key = "saved:" .. build.name
                end
            end
            if not key then
                key, text = "string", word -- anything else: a loadout string
            end
        end
        Window.ChooseTalents(key, text)
        return
    end
    for _, line in ipairs(Window.TalentLines()) do
        ns:Print(line)
    end
    local said = {}
    for _, choice in ipairs(T.Choices()) do
        said[#said + 1] = (choice.picked and GOLD or "") .. choice.label .. (choice.picked and "|r" or "")
    end
    ns:Print("To choose from: " .. table.concat(said, ", ") .. ". '/ll talents <name>', '/ll talents mine', or '/ll talents <a loadout string>'.")
end)
-- '/ll pin': always wear a piece of yours in a slot (Loadout.SetPin)
ns:RegisterCommand("pin", "<slot> <a part of a piece's name, or its item id>: always wear it there, whatever it adds ('place <slot> <piece>': only where its place bonus counts); '<slot> off' or 'off' takes pins back; alone: the pins of this tab", function(rest)
    local L = ns.Loadout
    local words = string.match(rest or "", "^%s*(.-)%s*$")
    local lower = string.lower(words)
    -- 'place <slot> <piece>': a pin that holds only where the piece's bonus of a place counts
    local inPlace = string.sub(lower, 1, 6) == "place "
    if inPlace then
        words = string.match(string.sub(words, 7), "^%s*(.-)%s*$")
        lower = string.lower(words)
    end
    local current = view
    local function nameOf(slot, id)
        for _, piece in ipairs(L.Pinnable(current, slot)) do
            if piece.id == id then
                return piece.name
            end
        end
        return "item " .. tostring(id) .. " (not among your gear)"
    end
    if lower == "" then
        local said = {}
        for _, slot in ipairs(ns.Pool.Slots()) do
            local id = L.Pins()[slot.id]
            if id then
                said[#said + 1] = slot.name .. ": " .. nameOf(slot.id, id) .. (L.PinInPlace(slot.id) and " (where its place bonus counts)" or "")
            end
        end
        if #said == 0 then
            ns:Print("Nothing is pinned on this tab" .. (L.Target().player and " against a player" or "")
                .. ". '/ll pin <slot> <a part of the piece's name>' always wears a piece of yours there; the '+' menu's \"Always wear (pins)\" lists them.")
        else
            ns:Print("Pinned" .. (L.Target().player and " against a player" or "") .. " - " .. table.concat(said, "; ") .. ". '/ll pin <slot> off' or '/ll pin off' takes them back.")
        end
        return
    end
    if lower == "off" or lower == "none" or lower == "clear" then
        L.SetPin(nil)
        ns:Print("No pins on this tab" .. (L.Target().player and " against a player" or "") .. ".")
        return
    end
    -- the slot: the longest of the slots' names the words begin with
    local slot
    for _, known in ipairs(ns.Pool.Slots()) do
        local name = string.lower(known.name)
        if string.sub(lower, 1, #name) == name and (#lower == #name or string.sub(lower, #name + 1, #name + 1) == " ")
            and (not slot or #name > #slot.name) then
            slot = known
        end
    end
    if not slot then
        ns:Print("'/ll pin <slot> <a part of the piece's name>', '/ll pin <slot> off' or '/ll pin off'. The slots: Head, Neck, Shoulder, Back, Chest, Wrist, Hands, Waist, Legs, Feet, Ring 1, Ring 2, Trinket 1, Trinket 2, Main hand, Off hand, Ranged.")
        return
    end
    local what = string.match(string.sub(lower, #slot.name + 1), "^%s*(.-)%s*$")
    if what == "off" or what == "none" then
        L.SetPin(slot.id, nil)
        ns:Print("No pin on " .. slot.name .. ".")
        return
    end
    local found
    for _, piece in ipairs(L.Pinnable(current, slot.id)) do
        if what ~= "" and (tostring(piece.id) == what or string.find(string.lower(piece.name), what, 1, true)) then
            found = found or piece
        end
    end
    if not found then
        ns:Print("No piece of yours for " .. slot.name .. " is called '" .. what .. "'. ('/ll pin " .. string.lower(slot.name) .. " off' takes its pin back.)")
        return
    end
    if inPlace and not found.place then
        ns:Print(found.name .. " has no bonus of a place: '/ll pin " .. string.lower(slot.name) .. " " .. what .. "' pins it everywhere.")
        return
    end
    L.SetPin(slot.id, found.id, nil, inPlace)
    if inPlace then
        ns:Print("Pinned to " .. slot.name .. ": " .. found.name .. " - in the set wherever its place bonus counts, on this tab"
            .. (L.Target().player and " against a player" or "") .. "; anywhere else the slot is free ('/ll pin " .. string.lower(slot.name) .. " off' takes it back).")
        return
    end
    ns:Print("Pinned to " .. slot.name .. ": " .. found.name .. " - always in the set on this tab" .. (L.Target().player and " against a player" or "")
        .. ", whatever it adds ('/ll pin " .. string.lower(slot.name) .. " off' takes it back).")
end)
ns:RegisterCommand("pvp", "trinket on | off: against a player, hold one trinket slot for a trinket that breaks control (on where nothing is said)", function(rest)
    local L = ns.Loadout
    local what, word = string.match(string.lower(rest or ""), "^%s*(%a*)%s*(%a*)")
    if what ~= "trinket" and what ~= "" then
        ns:Print("'/ll pvp trinket on' or '/ll pvp trinket off'.")
        return
    end
    if word == "on" or word == "yes" then
        L.SetPvpHold(true)
    elseif word == "off" or word == "no" then
        L.SetPvpHold(false)
    end
    ns:Print(L.PvpHold() and "Against a player one trinket slot is held for a trinket that breaks control, whatever it adds ('/ll pvp trinket off' lets it go)."
        or "Against a player no trinket slot is held: the two trinkets that add the most ('/ll pvp trinket on' holds one for a trinket that breaks control).")
end)
ns:RegisterCommand("tank", "mitigation | damage | floor <per cent>: a tank's set - the most effective health, or the most damage that keeps so much of it", function(rest)
    local L = ns.Loadout
    local word, amount = string.match(string.lower(rest or ""), "^%s*(%a*)%s*(%d*%.?%d*)%s*$")
    if word == "damage" or word == "mitigation" then
        L.SetTankMode(word)
    elseif word == "floor" then
        if not L.SetTankFloor(tonumber(amount)) then
            ns:Print("'/ll tank floor <per cent>': from " .. L.TANK_FLOOR_LEAST .. " to 100 - the share of the mitigation set's effective health a damage heavy set keeps.")
            return
        end
    end
    ns:Print("A tank's set: " .. L.TankMode() .. " heavy" .. (L.TankMode() == "damage"
        and (" - the most damage that keeps " .. L.TankFloor() .. "% of the mitigation set's effective health ('/ll tank floor <per cent>').")
        or " - the most effective health ('/ll tank damage' for the other)."))
end)

ns:RegisterCommand("heal", "one | raid: a healer's set - every heal on one player, or several players hurt at once ('/ll hurt <2-5>')", function(rest)
    local L = ns.Loadout
    local word = string.match(string.lower(rest or ""), "^%s*(%a*)%s*$")
    if word == "one" or word == "raid" then
        L.SetHealMode(word)
    end
    ns:Print(L.HealMode() == "raid"
        and ("Raid healing: " .. L.Hurt() .. " hurt at once - a heal that lands on several players counts for each it reaches ('/ll hurt <2-5>', '/ll heal one').")
        or "Healing one target: every heal heals one player ('/ll heal raid' for several hurt at once).")
end)

ns:RegisterCommand("enemies", "<1-4> | logs: how many enemies are in reach - a spell or strike that lands on several counts on each (logs: as the top logged kills of the boss show, else 1)", function(rest)
    local L = ns.Loadout
    local said = string.match(string.lower(rest or ""), "^%s*(%S+)%s*$")
    if said == "logs" or said == "auto" then
        L.SetEnemies(nil)
    elseif said and not (tonumber(said) and L.SetEnemies(tonumber(said))) then
        ns:Print("'/ll enemies <number>': 1 to " .. L.ENEMIES_MOST .. " enemies in reach, or '/ll enemies logs' for what the logs show.")
        return
    end
    local count, from = L.Enemies()
    if from == "set" then
        ns:Print(count == 1 and "One enemy: everything lands on the enemy you fight ('/ll enemies logs' for what the logs show)."
            or (count .. " enemies in reach: a spell or strike that lands on several counts on each it reaches ('/ll enemies 1' for one)."))
    else
        ns:Print("Enemies in reach: as the logs show for the boss - " .. (count >= 2 and (count .. " here") or "one here")
            .. " ('/ll enemies <1-" .. L.ENEMIES_MOST .. ">' for your own count).")
    end
end)

ns:RegisterCommand("hurt", "<2-5>: how many players are hurt at once in raid healing ('/ll heal raid')", function(rest)
    local L = ns.Loadout
    local said = string.match(rest or "", "^%s*(%S+)%s*$")
    if said and not L.SetHurt(tonumber(said)) then
        ns:Print("'/ll hurt <number>': " .. L.HURT_LEAST .. " to " .. L.HURT_MOST .. " players hurt at once.")
        return
    end
    ns:Print("Raid healing counts " .. L.Hurt() .. " hurt at once" .. (L.HealMode() == "raid" and "." or " - once it is on ('/ll heal raid')."))
end)

ns:RegisterCommand("solo", "on | off | auto: solo the enemy faces you (it parries, Backstab is out, Mongoose Bite is in); off: with a tank, you stand behind it", soloCommand)
ns:RegisterCommand("tanking", "the same as '/ll solo'", soloCommand)
ns:RegisterCommand("bank", "on | off: your bank's pieces in the set (on where nothing is said), or only what you wear and carry - then a slot names what the bank has that is better", function(rest)
    local L = ns.Loadout
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if word == "on" or word == "yes" then
        L.SetUseBank(true)
    elseif word == "off" or word == "no" then
        L.SetUseBank(false)
    elseif word ~= "" then
        ns:Print("'/ll bank on' or '/ll bank off'.")
        return
    end
    ns:Print(L.UseBank() and "Your bank's pieces are in the set, as the bank was when you last stood at it ('/ll bank off': only what you wear and carry)."
        or "Your bank's pieces are not in the set: only what you wear and carry - a slot names what the bank has that is better ('/ll bank on' puts them in).")
end)
ns:RegisterCommand("mine", "the best set of what you have (after '/ll bis')", function()
    ns.Loadout.SetMode("mine")
    ns:Print("Mine: the best set of what you have.")
end)
-- BiS, once the set is up and only stragglers are waited for (pieces the game was slow to tell): the set is
-- worked out again as they come, but seldom (BIS_SLOW) - an answer a frame must not be a search a frame.
-- While the list is still read, the loader does the work and nothing is drawn for an answer; and nothing
-- in a fight.
Window.BIS_SLOW = 1.5
local bisDrawn, bisTimer = nil, false
ns:Listen("UPGRADES_CHANGED", function()
    if not (view and view.bis and view.bis.waiting > 0) or view.bis.loading or ns.inCombat then
        return
    end
    local now = ns.Number(_G.GetTime) or 0
    local gap = Window.BIS_SLOW
    local waits = type(C_Timer) == "table" and type(C_Timer.After) == "function"
    if not waits or not bisDrawn or now < bisDrawn or now - bisDrawn >= gap then
        bisDrawn = now
        cause("stragglers")
        Window.Refresh("stragglers")
    elseif not bisTimer then
        bisTimer = true
        C_Timer.After(gap - (now - bisDrawn), function()
            bisTimer = false
            ns.SafeCall(function()
                if view and view.bis and view.bis.waiting > 0 and not view.bis.loading and not ns.inCombat then
                    bisDrawn = ns.Number(_G.GetTime) or 0
                    cause("stragglers")
                    Window.Refresh("stragglers")
                end
            end)
        end)
    end
end)

ns:RegisterCommand("buffs", "the world buffs counted in the number (not against a raid) - the ones on you, unless you say otherwise: '<name>' ticks or unticks one (a what-if), 'off' goes back to what you have", function(rest)
    local B = ns.WorldBuffs
    if not B then
        return
    end
    local words = {}
    for word in string.gmatch(string.lower(rest or ""), "%S+") do
        words[#words + 1] = word
    end
    local last = words[#words]
    if #words == 1 and (last == "off" or last == "none") then
        B.Clear()
    elseif #words == 1 and last == "all" then
        B.SetAll()
    elseif #words > 0 then
        local to
        if last == "on" or last == "off" then
            to = last == "on"
            words[#words] = nil
        end
        local buff = B.Find(table.concat(words, " "))
        if not buff then
            ns:Print("'/ll buffs' lists them; '/ll buffs ony' ticks or unticks one ('... on' / '... off'); '/ll buffs all' ticks a full group's buffs; '/ll buffs off' goes back to what you have.")
            return
        end
        if to == nil then
            to = not B.Picked()[buff.key]
        end
        B.Set(buff.key, to)
    end
    local picked, on = B.Picked(), B.On()
    ns:Print("World buffs counted in the number - ticked as you have them, unless you chose otherwise"
        .. (raidTarget() and " - NOT against this target: they have no effect in a raid" or "") .. ":")
    local unit = view and view.model and tostring(view.model.unit) or ""
    for _, buff in ipairs(B.LIST) do
        local known = B.Known(buff)
        local worth = Window.BuffWorth(known.effects)
        local gain = worth and ("about +" .. number(worth) .. " " .. unit) or nil
        local tail = ""
        if on[buff.key] and picked[buff.key] then
            tail = " - on you" .. (gain and (": " .. gain .. " of your number is its already") or "")
        elseif on[buff.key] then
            tail = " - on you, left out: a what-if" .. (gain and (" (" .. gain .. " taken off)") or "")
        elseif gain then
            tail = " - " .. gain .. (picked[buff.key] and ", counted: a what-if (it is not on you)" or "")
        elseif picked[buff.key] then
            tail = " - counted: a what-if (it is not on you)"
        end
        print("   " .. (picked[buff.key] and (GREEN .. "[x]|r ") or "[ ] ") .. buff.short .. " - " .. buff.name .. ": " .. Window.BuffEffects(known.effects)
            .. GREY .. (known.from == "game" and " (the game's words)" or " (Classic's numbers, not read yet)") .. "|r" .. tail)
    end
    -- the natural buffs: the ones on you, then the enemy's
    local function line(buff)
        local known = B.Known(buff)
        local from = known.from == "game" and " (the game's words)" or (known.from == "classic" and " (Classic's numbers, not read yet)" or "")
        local tail = ""
        if on[buff.key] and picked[buff.key] then
            tail = " - on you: in your number already"
        elseif on[buff.key] then
            tail = " - on you, left out: a what-if"
        elseif picked[buff.key] and not buff.enemy then
            tail = " - counted: a what-if (it is not on you)"
        end
        print("   " .. (picked[buff.key] and (GREEN .. "[x]|r ") or "[ ] ") .. buff.short .. " - " .. buff.name .. ": " .. Window.BuffEffects(known.effects)
            .. GREY .. from .. "|r" .. tail)
    end
    ns:Print("Natural buffs - from players; they count against a raid too. At the rank your level can receive, with the caster's talent:")
    for _, buff in ipairs(B.NATURAL) do
        if not buff.enemy and (B.Available(buff) or on[buff.key]) then
            line(buff)
        end
    end
    print("   On the enemy:")
    for _, buff in ipairs(B.NATURAL) do
        if buff.enemy and B.Available(buff) then
            line(buff)
        end
    end
end)

ns:RegisterCommand("maxlevel", "<level> | off: below the highest level, list nothing that needs more than this level (your own: nothing overleveled)", function(rest)
    local L = ns.Loadout
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if not L.CanCapLevel() then
        ns:Print("You are at the highest level: nothing is above you to leave out.")
        return
    end
    if word == "off" or word == "reset" then
        L.SetMaxLevel(nil)
    elseif word ~= "" and not (tonumber(word) and L.SetMaxLevel(tonumber(word))) then
        ns:Print("'/ll maxlevel <level>' or '/ll maxlevel off'.")
        return
    end
    local cap = L.MaxLevel()
    if cap then
        local mine = ns.Level() or cap
        ns:Print("Nothing that needs more than level " .. math.max(cap, mine) .. " is listed."
            .. (cap < mine and (" (" .. cap .. " is below your own level: yours counts.)") or "")
            .. (cap > mine and " What you cannot wear yet is in grey." or ""))
    else
        ns:Print("No max level: the lists hold up to five levels above yours, in grey. '/ll maxlevel <level>' sets one.")
    end
end)

-- a budget typed or taken back, another price addon: the chips say it (the set itself does not change)
ns:Listen("SPEND_CHANGED", function()
    if frame and frame:IsShown() and view then
        drawTop()
    end
end)

ns:RegisterCommand("spend", "<gold> | off: a budget - the Best buys list marks the pieces and enchants that gain the most within it", function(rest)
    local S = ns.Spend
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if word == "off" or word == "reset" then
        S.SetBudget(nil)
    elseif word ~= "" then
        local copper = ns.Prices.Parse(word)
        if not copper then
            ns:Print("'/ll spend <gold>' (150, 12.5, 20g 50s) or '/ll spend off'.")
            return
        end
        S.SetBudget(copper / 10000)
    end
    local current = ns.Loadout.Compute()
    if not current.ready then
        ns:Print(current.why)
        return
    end
    local lines = S.Lines(S.List(current))
    ns:Print(lines[1])
    for index = 2, #lines do
        print(" " .. lines[index])
    end
end)

ns:RegisterCommand("supplies", "<gold an hour> | off: what the consumables under the gear may cost an hour; alone: what each costs", function(rest)
    local S = ns.Spend
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if word == "off" or word == "reset" then
        S.SetSuppliesCap(nil)
    elseif word ~= "" then
        local copper = ns.Prices.Parse(word)
        if not copper then
            ns:Print("'/ll supplies <gold an hour>' (20, 7.5) or '/ll supplies off'.")
            return
        end
        S.SetSuppliesCap(copper / 10000)
    end
    local current = ns.Loadout.Compute()
    if not current.ready then
        ns:Print(current.why)
        return
    end
    local lines = S.SupplyLines(current.consumes)
    ns:Print(lines[1])
    for index = 2, #lines do
        print(" " .. lines[index])
    end
end)

ns:RegisterCommand("prices", "auctionator | ahledger: whose prices the spending is counted in (Auctionator first)", function(rest)
    local P = ns.Prices
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    if word ~= "" and not P.SetPreferred(word) then
        ns:Print("'/ll prices auctionator' or '/ll prices ahledger'.")
        return
    end
    local source = P.Source()
    if not source then
        ns:Print(P.NO_SOURCE)
    elseif source ~= P.Preferred() then
        ns:Print("Prices: " .. P.SOURCES[source] .. " (" .. P.SOURCES[P.Preferred()] .. " is not loaded).")
    else
        ns:Print("Prices: " .. P.SOURCES[source] .. ".")
    end
end)

ns:RegisterCommand("swaps", "<number> | off: how many pieces you carry to swap in for single bosses of a whole raid", function(rest)
    local word = string.lower(string.match(rest or "", "^%s*(.-)%s*$"))
    local count = tonumber(word)
    if word == "off" or word == "reset" then
        ns.Loadout.SetSwaps(nil)
    elseif count and count >= 0 then
        ns.Loadout.SetSwaps(count)
    elseif word ~= "" then
        ns:Print("'/ll swaps <number>' (0: one set for every boss) or '/ll swaps off'.")
        return
    end
    local swaps, typed = ns.Loadout.Swaps()
    if typed then
        ns:Print("A whole raid: up to " .. swaps .. (swaps == 1 and " piece is" or " pieces are") .. " carried for swaps ('/ll swaps off': no limit).")
    else
        ns:Print("A whole raid: as many pieces as the bosses want are carried for swaps (no limit: '/ll swaps <number>' sets one).")
    end
end)

ns:RegisterCommand("model", "what the DPS or HPS number is made of, and what it leaves out", function()
    local current = ns.Loadout.Compute()
    if current.ready and current.raid then
        local whose = current.model and current.model.target and current.model.target.label or (current.tank and current.tank.target.label)
        ns:Print("A whole raid is the target: these are the numbers of one of its fights" .. (whose and (" (" .. tostring(whose) .. ")") or "")
            .. ". '/ll raid' has every boss.")
    end
    if not current.ready then
        ns:Print(current.why)
        return
    end
    local model = current.model
    if current.tank then
        local tank = current.tank
        ns:Print(current.role.name .. ", against " .. tostring(tank.target.label) .. ": " .. GOLD .. number(tank.now) .. "|r " .. tank.unit
            .. " as you stand, " .. GOLD .. number(tank.set) .. "|r with the set.")
        for _, line in ipairs(Window.TankLines(tank)) do
            print("   " .. line)
        end
        return
    end
    if not model then
        ns:Print(current.role.name .. ": no model here (" .. tostring(current.noModel) .. "). It is weighed in " .. current.role.unit .. ": /ll weights")
        return
    end
    ns:Print(current.role.name .. ", against " .. (model.target and model.target.label or "a boss") .. ": " .. GOLD .. number(model.now) .. "|r "
        .. model.unit .. " as you stand, " .. GOLD .. number(model.set) .. "|r with the set.")
    print("   " .. GREY .. Window.Disclaimer(model.unit) .. "|r")
    if current.whatIf then -- a what-if talent tree: said with the number, every time
        for _, line in ipairs(Window.TalentLines()) do
            print("   " .. GOLD .. line .. "|r")
        end
    end
    if current.as then -- a built character: said with the number, every time
        print("   " .. GOLD .. "As " .. tostring(ns.Built.Words(current.as)) .. ". " .. ns.Built.NOTE .. "|r")
    end
    for _, line in ipairs(Window.LuckLines(current)) do
        print("   " .. line)
    end
    -- the public logs' top kills for this tab's spec: the best on this boss, and what they cast
    if ns.Logs then
        for _, line in ipairs(ns.Logs.Lines(ns.Logs.Of(current), current.enemies)) do
            print("   " .. line)
        end
        local specs = ns.Talents.Specs()
        local spec = type(specs) == "table" and specs[specs.active] or nil
        local cast = ns.Logs.CastWords(ns.class, current.roleKey, type(spec) == "table" and spec.name or nil)
        if cast then
            print("   " .. cast)
        end
    end
    -- your pet: what it was read as, and what it takes of your stat
    for _, line in ipairs(ns.Spells and ns.Spells.CostLines() or {}) do
        ns:Print(line)
    end
    for _, line in ipairs(Window.PetLines(model)) do
        print("   " .. line)
    end
    -- a spec's way of playing: what it is limited to, and what it leaves out
    local style = ns.Worth.STYLES[current.roleKey or ""]
    if style then
        print("   " .. style.name .. ": only the spells this spec plays, with the talents you have now"
            .. (style.note and ("; " .. style.note) or "") .. ".")
    end
    for _, line in ipairs(Window.TargetLines(model)) do
        print("   " .. line)
    end
    for _, line in ipairs(Window.BuffLines(model.buffs) or {}) do
        print("   " .. line)
    end
    local taps
    for _, part in ipairs(model.parts) do
        if part.name == "Life Tap" and part.amount == 0 then
            taps = part -- no damage of its own: said in its own line below
        else
            local pace = part.uses and part.uses > 0 and ("  (every " .. number(1 / part.uses) .. " sec, " .. number(part.each) .. " a use)") or ""
            if part.opens then
                pace = "  (once, to open, " .. number(part.each) .. " a use)"
            end
            print("   " .. GOLD .. number(part.amount) .. "|r  " .. tostring(part.name) .. pace)
        end
    end
    if model.lifeTap then
        print("   Life Tap: " .. number(model.lifeTap.mana) .. " mana for " .. number(model.lifeTap.health) .. " health"
            .. (taps and taps.uses > 0 and (", one every " .. number(1 / taps.uses) .. " sec") or ", none needed")
            .. ". The health is not counted against you. '/ll ability life tap off' leaves it out.")
    end
    local procs = model.procs or {}
    if procs.windfury then
        print("   Windfury: " .. number(procs.windfury.chance) .. "% a hit, " .. procs.windfury.attacks .. " attacks with " .. number(procs.windfury.ap) .. " more attack power.")
    end
    if procs.totemFury then
        print("   Windfury Totem: " .. number(procs.totemFury.chance) .. "% a hit of the main hand, " .. procs.totemFury.attacks .. " attack with "
            .. number(procs.totemFury.ap) .. " more attack power. '/ll ability windfury totem off' leaves it out.")
    end
    if procs.flurry then
        print("   Flurry: " .. number(procs.flurry.haste) .. "% faster for " .. procs.flurry.swings .. " swings after a crit.")
    end
    if procs.devastation then
        print("   Elemental Devastation: " .. number(procs.devastation.crit) .. "% more melee crit for " .. number(procs.devastation.lasts)
            .. " sec after a spell of yours crits" .. (type(model.devastation) == "number"
                and (", up " .. number(model.devastation * 100) .. "% of the fight") or "")
            .. ". '/ll ability elemental devastation off' leaves it out.")
    end
    for _, line in ipairs(Window.ProcLines(model)) do
        print("   " .. line)
    end
    for _, line in ipairs(Window.ChargeLines(model)) do
        print("   " .. line)
    end
    for _, line in ipairs(Window.ComboLines(model)) do
        print("   " .. line)
    end
    -- raid healing: which heals reach several of the hurt, and what a cast of each is worth for it
    local hurtNow = type(model.state) == "table" and model.state.hurt or nil
    if hurtNow then
        local reach = {}
        for _, ability in ipairs(type(model.abilities) == "table" and model.abilities or {}) do
            local factor = ns.Model.Many(model.state, ability)
            if factor > 1 then
                reach[#reach + 1] = tostring(ability.name) .. " on " .. math.min(ability.many.targets, hurtNow) .. " (x" .. number(factor) .. ")"
            end
        end
        print("   Raid healing, " .. hurtNow .. " hurt at once: " .. (#reach > 0 and table.concat(reach, ", ")
            or "none of your heals lands on more than one player") .. ". '/ll heal one' heals one target.")
    end
    -- enemies in reach: what of yours lands on several of them, and what a use of each is worth for it
    local enemiesNow = type(model.state) == "table" and model.state.enemies or nil
    if enemiesNow then
        local reach = {}
        for _, ability in ipairs(type(model.abilities) == "table" and model.abilities or {}) do
            local factor = ns.Model.Several(model.state, ability)
            if factor > 1 then
                reach[#reach + 1] = tostring(ability.name) .. " on " .. math.min(ability.several.targets, enemiesNow) .. " (x" .. number(factor) .. ")"
            end
        end
        print("   " .. enemiesNow .. " enemies in reach (" .. (current.enemiesFrom == "logs" and "as the logs show for this boss" or "your pick") .. "): "
            .. (#reach > 0 and table.concat(reach, ", ") or "nothing of yours lands on more than one")
            .. ". What is cast on each enemy in turn is not counted. '/ll enemies 1' for one enemy.")
    end
    if model.potion then
        print("   Mana potions: " .. tostring(model.potion.name) .. ", " .. model.potion.uses .. " a fight (" .. number(model.potion.mana)
            .. " mana each). '/ll ability mana potion off' leaves them out.")
    end
    if model.rune then
        print("   Mana runes: " .. tostring(model.rune.name) .. ", " .. model.rune.uses .. " a fight (" .. number(model.rune.mana)
            .. " mana each, for " .. number(model.rune.health or 0) .. " health). '/ll ability mana rune off' leaves them out.")
    end
    local names = {}
    for output in pairs(model.weights) do names[#names + 1] = output end
    table.sort(names)
    local said = {}
    for _, output in ipairs(names) do
        if model.weights[output] > 0 then
            said[#said + 1] = (ns.Worth.LABELS[output] or output) .. " " .. string.format("%.3f", model.weights[output])
        end
    end
    print("   A point, in " .. model.unit .. ": " .. table.concat(said, ", ") .. ".")
    for _, skipped in ipairs(model.skipped or {}) do
        print("   " .. GREY .. "not used: " .. tostring(skipped.name) .. " - " .. skipped.why .. "|r")
    end
    print("   " .. GREY .. "Not counted: other procs, trinkets you press, totems, pets, a set bonus whose words are not read ('/ll sets'). '/ll ability <name> off' leaves one out.|r")
end)

ns:RegisterCommand("ability", "<name> off | on: leave an ability out of the model, or take it back in", function(rest)
    local name, how = string.match(rest or "", "^(.-)%s+(o[nf]f?)$")
    if not name or name == "" or (how ~= "on" and how ~= "off") then
        ns:Print("'/ll ability <name> off' or '... on' - the names are in '/ll model' (Windfury and Flurry too; 'pet' is your pet).")
        return
    end
    local known = { Windfury = true, Flurry = true, ["Elemental Devastation"] = true, ["Mana Potion"] = true, ["Mana Rune"] = true, Pet = true }
    for _, spell in ipairs(ns.Spells.Known()) do
        known[spell.name] = true
    end
    local found
    for candidate in pairs(known) do
        if string.lower(candidate) == string.lower(name) then
            found = candidate
        end
    end
    if not found then
        ns:Print("no ability '" .. name .. "' among yours.")
        return
    end
    ns.Spells.Off()[found] = how == "off" and true or nil
    ns:Print(found .. ": " .. (how == "off" and "left out of the model." or "back in the model."))
    ns:Fire("CHOICE_CHANGED")
end)

ns:RegisterCommand("weights", "what each output is worth for the role in use", function()
    local key = ns.Loadout.RoleKey()
    local role = ns.Worth.Role(key, ns.Loadout.Overrides(key))
    local rates = ns.Rates.known
    if ns.Window.view and ns.Window.view.model and ns.Window.view.roleKey == key then
        ns:Print(role.name .. " is weighed by the model, in " .. ns.Window.view.model.unit .. ": '/ll model' shows what a point is worth.")
        return
    end
    if ns.Window.view and ns.Window.view.tank and ns.Window.view.roleKey == key then
        -- a tank's set by the attack table: the weights the set was found with
        role = ns.Window.view.role
        ns:Print(role.name .. ", in " .. role.unit .. " - health, armor, dodge, parry, block and defense by the attack table ('/ll model'); the rest starting values:")
    else
        ns:Print(role.name .. ", in " .. role.unit .. " - starting values, not measured; '/ll weight <output> <number>' changes one:")
    end
    local names = {}
    for output in pairs(role.weights) do names[#names + 1] = output end
    for output in pairs(role.percent) do names[#names + 1] = output end
    table.sort(names)
    for _, output in ipairs(names) do
        local rule = role.percent[output]
        if rule then
            local each = ns.Worth.PercentUnit(rule[1], { rates = rates }) * rule[2]
            print("   " .. GOLD .. output .. "|r  1% = " .. number(each) .. "  (x" .. number(rule[2]) .. ", "
                .. (rule[1] == "level" and "in step with your level" or "1% of your white damage, as attack power") .. ")")
        else
            print("   " .. GOLD .. output .. "|r  " .. number(role.weights[output]) .. " a point")
        end
    end
    for hand, each in pairs(role.dps) do
        print("   " .. GOLD .. "weapon damage per second|r, " .. hand .. " hand: " .. number(each) .. " a point")
    end
end)

ns:RegisterCommand("weight", "<output> <number>: your own weight for the role in use ('/ll weight <output> reset')", function(rest)
    local output, amount = string.match(rest or "", "^(%S+)%s+(%S+)$")
    local key = ns.Loadout.RoleKey()
    local known = false
    for _, name in ipairs(ns.Worth.OUTPUTS) do
        known = known or name == output
    end
    if not known or output == "dps" then
        ns:Print("'/ll weight <output> <number>' - outputs: " .. table.concat(ns.Worth.OUTPUTS, ", ", 1, #ns.Worth.OUTPUTS - 1) .. ".")
        return
    end
    if amount == "reset" then
        ns.Loadout.SetWeight(key, output, nil)
        ns:Print(output .. " for " .. ns.Worth.ROLES[key].name .. ": back to the starting value.")
        return
    end
    local weight = tonumber(amount)
    if not weight or weight < 0 then
        ns:Print("a number of 0 or more, or 'reset'.")
        return
    end
    ns.Loadout.SetWeight(key, output, weight)
    ns:Print(output .. " for " .. ns.Worth.ROLES[key].name .. ": " .. number(weight) .. ".")
end)
