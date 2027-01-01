-- UpgradeList: the panel beside the window that lists, for the slot you clicked, the pieces you do not
-- have that would be better there - each with what it gains and where it comes from (Upgrades.lua) - and
-- below them the set's pick, then sidegrades (yellow) and downgrades (red), your own pieces among them.
-- Grey: a piece you cannot get yet (a standing, a PvP rank, the week's rank limit). "?": a piece the
-- number cannot weigh - of a slot whose pick is one too (a totem), every option is listed.
--
--   click a slot      its list opens (the same slot again closes it)
--   "From"            narrows it: quests, dungeons, raids, PvP, drops in the world, bind on equip, ...
--                     (the off hand, for a class that holds one: "Shields", against your best shield;
--                     its other lists hold the best three shields too, in red when they lose to the pick)
--   "Hide downgrades" leaves only what is better; "Show downgrades" brings the rest back (kept)
--   mouse wheel       scrolls           a row's tooltip: the piece, its worth, its source
--   Shift-click       the piece's link into the chat line
local _, ns = ...

local List = {}
ns.UpgradeList = List
List.stats = { opens = 0, draws = 0 }

local WIDTH, PAD, ROW, ICON = 340, 10, 38, 30
local TOP = -64
local GREY, GREEN, GOLD, RED = "|cff808080", "|cff40e060", "|cffffd100", "|cffff6060"
local TAG_COLOR = {
    Yours = "|cff80e0e0", ["The set's pick"] = "|cff80e0e0", ["Your best shield"] = "|cff80e0e0",
    Quest = "|cffffd100", Dungeon = "|cff66b3ff", Raid = "|cffff8040", Vendor = "|cffc8c8c8", Crafted = "|cffd6a86a",
    PvP = "|cffff6060",
}
local QUALITY = { [0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00", [3] = "|cff0070dd", [4] = "|cffa335ee", [5] = "|cffff8000" }

local panel, rows, w = nil, {}, {}
List.rows = rows -- the row widgets, top to bottom
List.w = w -- the panel's other widgets (title, status, the buttons): the tests look at them
local slotId, offset, list = nil, 0, nil
local BUYS = "buys" -- in place of a slot: what gold can get for the set, every slot together (Spend.List)
local HERE = "here" -- in place of a slot: what the target's place has, every slot together (Upgrades.Here)
local TALENTS = "talents" -- in place of a slot: the talent moves that gain (Talents.Moves)
local stale = false
-- what the panel lists: the slot's "pieces", or its "enchants" (the same ladder for what can be put on
-- the pick - Enchants.Ladder). Kept while the game runs; a new slot keeps it.
local mode = "pieces"
-- The place's list and the buys are long sums, run as a job. `fresh`: a click asked for the list (begin
-- the sum); `again`: news came while it ran - it is let finish and then made once more (begun again on
-- every piece of news it would never end); `jobFor`: what the running sum is of; `drawnFor`: what the rows
-- on the panel show. (The user, 2026-12-30: "i click the 'drops here' button while focused on enchants
-- before and then it was bugged to show enchants" - the enchants' rows stayed up under "Working it out".)
local fresh, again, jobFor, drawnFor = false, false, nil, nil
local BLUE = "|cff99ccff"

function List.Mode()
    return mode
end

local number = ns.Window.Number

local function filterKey()
    local kept = type(ns.cdb) == "table" and ns.cdb.upgradeFilter or nil
    return ns.Upgrades.Filter(kept, slotId).key
end

function List.SetFilter(key)
    if type(ns.cdb) == "table" then
        ns.cdb.upgradeFilter = ns.Upgrades.Filter(key, slotId).key
    end
    offset = 0
    List.Draw()
end

-- is what is below the pick listed too? Until you hide it.
local function lowerShown()
    return not (type(ns.cdb) == "table" and ns.cdb.upgradeLower == false)
end

function List.ToggleLower()
    if type(ns.cdb) == "table" then
        ns.cdb.upgradeLower = not lowerShown()
    end
    offset = 0
    List.Draw()
end

-- a gain in words: "+4", "-2.5"; a loss too small to write is "0"
local function signed(row)
    local words = number(row.gain)
    if words == "-0" then
        words = "0"
    end
    return (row.loses or row.pick) and words or ("+" .. words)
end

-- an enchant's row (Enchants.Ladder): what it adds and its gain, then its name and where it comes from
local function enchantText(row)
    local name = (row.none and GREY or "|cffffffff") .. tostring(row.words) .. "|r"
    local gain
    if row.pick then
        gain = GREY .. "yours|r"
    elseif row.unweighed then
        gain = GREY .. "?|r"
    else
        local words = number(row.gain)
        if words == "-0" or words == "0" then
            words = "0"
        elseif row.gain > 0 then
            words = "+" .. words
        end
        gain = (row.side and GOLD or (row.loses and RED or GREEN)) .. words .. "|r"
    end
    local on = list and list.piece and tostring(list.piece.name) or "the piece"
    local source
    if row.none then
        source = GREY .. "nothing on " .. on .. "|r"
    elseif row.pick then
        source = (row.enchant and (BLUE .. tostring(row.name) .. "|r" .. GREY .. " - |r") or "") .. GREY .. "on " .. on .. " now"
            .. (row.unread and ", not weighed" or "") .. "|r"
    else
        source = BLUE .. tostring(row.name) .. "|r" .. GREY .. " - " .. (row.says and (tostring(row.says) .. " - ") or "") .. tostring(row.how or "")
            .. (row.estimate and " - an estimate" or "") .. "|r"
    end
    return name, gain, source
end

-- A row's two lines, as the panel words them: the piece and its gain, then where it comes from.
function List.RowText(row)
    if row.move then -- a talent move, or where an unspent point goes: a click tries it
        local move = row.move
        local name = "|cffffffff" .. (move.from and (tostring(move.fromName) .. " -> ") or "Next point: ") .. tostring(move.toName) .. "|r"
        return name, GREEN .. "+" .. number(move.gain) .. "|r", GREY .. (move.from and "1 point moved" or "1 unspent point") .. " - click to try it as a what-if|r"
    elseif row.talentNote then -- a line of words (what could not be weighed)
        return GREY .. tostring(row.talentNote) .. "|r", "", GREY .. tostring(row.words or "") .. "|r"
    end
    if row.buy then -- a buy (Spend.lua): its slot and its price in place of where it comes from
        local buy = row.buy
        local name = row.piece and ((QUALITY[row.piece.quality or 1] or QUALITY[1]) .. tostring(row.piece.name) .. "|r")
            or ("|cffffffff" .. tostring(row.words) .. "|r" .. GREY .. " - |r" .. BLUE .. tostring(row.name) .. "|r")
        local gain = ((not buy.cost or buy.over) and GREY or GREEN) .. "+" .. number(row.gain) .. "|r"
        local price = ns.Spend.PriceWords(row)
        local colour = buy.have and GREEN or ((not buy.cost or buy.over) and GREY or GOLD)
        local source = GREY .. tostring(row.slotName) .. " - |r" .. colour .. price .. "|r"
        if buy.rate and not buy.over then
            source = source .. GREY .. " - " .. ns.Spend.Rate(buy.rate) .. " per gold|r"
        end
        return name, gain, source
    end
    if not row.piece then
        return enchantText(row)
    end
    -- grey: a piece you cannot get yet (row.needs says why); "?": one the number cannot weigh
    local name = (row.locked and GREY or QUALITY[row.piece.quality or 1] or QUALITY[1]) .. tostring(row.piece.name) .. "|r"
    local gain
    if row.pick then
        gain = GREY .. "pick|r"
    elseif row.unweighed then
        gain = GREY .. "?|r"
    else
        gain = (row.locked and GREY or (row.side and GOLD or (row.loses and RED or GREEN))) .. signed(row) .. "|r"
    end
    local source = (TAG_COLOR[row.tag] or "|cffa0d0a0") .. row.tag .. "|r"
    if row.words ~= "" then
        source = source .. GREY .. ": |r" .. row.words
    end
    if row.boe then
        source = source .. GREY .. " - |r" .. GOLD .. "BoE|r"
    end
    if row.entry.new then
        source = source .. GREY .. " - new in Forever|r"
    end
    if (row.needs or "") ~= "" then
        source = source .. GREY .. " - |r" .. RED .. "needs " .. row.needs .. "|r"
    end
    if row.utility then -- against a player: what the piece does when pressed
        source = GOLD .. "PvP utility: " .. row.utility .. "|r" .. GREY .. " - |r" .. source
    end
    if row.slotName then -- the place's list: which slot it is for
        source = GREY .. row.slotName .. " - |r" .. source
    end
    if row.beside then -- the other hand's piece it is counted with (a two-hander is picked)
        source = source .. GREY .. " - with " .. (row.beside.own and "your " or "") .. tostring(row.beside.name)
            .. (row.beside.own and "" or " (not yours)") .. "|r"
    end
    return name, gain, source
end

local function rowsShown()
    return #rows
end

local function showTooltip(self)
    local row = list and list.rows[offset + self.index]
    if not row or type(GameTooltip) ~= "table" then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not row.piece then -- an enchant's row
        local view = ns.Window.view
        local unit = view and view.role and view.role.unit or ""
        GameTooltip:AddLine(tostring(row.name), 1, 0.82, 0, true)
        if row.enchant and tostring(row.words) ~= tostring(row.name) then
            GameTooltip:AddLine(tostring(row.says or row.words), 1, 1, 1, true)
        end
        if row.unweighed then
            GameTooltip:AddLine("Not in the number: it cannot be weighed.", 1, 0.82, 0, true)
        elseif row.none then
            GameTooltip:AddLine("Nothing is on the piece.", 0.8, 0.8, 0.8, true)
        else
            GameTooltip:AddLine("Worth here: " .. number(row.worth) .. " " .. unit
                .. (row.pick and "" or (" (" .. (row.gain > 0 and "+" or "") .. number(row.gain) .. " over yours)"))
                .. (row.estimate and " - an estimate" or ""), 1, 0.82, 0, true)
        end
        if row.how then
            GameTooltip:AddLine(tostring(row.how), 0.6, 0.8, 1, true)
        end
        if row.enchant then
            ns.Window.AddMats(GameTooltip, row.enchant) -- what it takes, and what you have of it
        end
        if row.buy then
            GameTooltip:AddLine(ns.Spend.PriceWords(row), 1, 0.82, 0, true)
        end
        GameTooltip:Show()
        return
    end
    GameTooltip:SetHyperlink(row.piece.link)
    GameTooltip:AddLine(" ")
    local view = ns.Window.view
    local unit = view and view.role and view.role.unit or ""
    for _, words in ipairs(row.unweighed and row.piece.uncounted or {}) do
        GameTooltip:AddLine("Not in the number: " .. tostring(words), 1, 0.82, 0, true)
    end
    if row.utility then
        GameTooltip:AddLine("PvP utility: " .. tostring(row.utility) .. ". Worn for what it does, not for what it adds.", 1, 0.82, 0, true)
    end
    if not row.pick and not row.buy and type(slotId) == "number" then
        GameTooltip:AddLine("Right-click: always wear this here (a pin).", 0.6, 0.6, 0.6, true)
        if ns.Place.Has(row.piece) then
            GameTooltip:AddLine("Shift-right-click: wear it only where its place bonus counts.", 0.6, 0.6, 0.6, true)
        end
    end
    GameTooltip:AddLine(row.unweighed and " " or "Worth here: " .. number(row.score) .. " " .. unit .. (row.pick and "" or (" (" .. signed(row) .. ")")), 1, 0.82, 0)
    for index, part in ipairs(row.parts or {}) do
        if index > 6 then
            break
        end
        GameTooltip:AddDoubleLine("  " .. number(part.amount) .. " " .. part.label, number(part.worth), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
    end
    if row.suffixes and #row.suffixes > 0 then
        local others = {}
        for _, other in ipairs(row.suffixes) do
            others[#others + 1] = tostring(other.name) .. " " .. (other.gain > 0 and "+" or "") .. number(other.gain)
        end
        GameTooltip:AddLine("Other suffixes: " .. table.concat(others, ", "), 0.8, 0.8, 0.8, true)
    end
    GameTooltip:AddLine(row.tag .. (row.words ~= "" and (": " .. row.words) or "") .. (row.entry.boss and " (boss)" or ""), 0.6, 0.8, 1, true)
    if (row.needs or "") ~= "" then
        GameTooltip:AddLine("You still need: " .. row.needs, 1, 0.4, 0.4, true)
    end
    if row.note then
        GameTooltip:AddLine(row.note, 0.6, 0.6, 0.6, true)
    end
    if row.buy then
        GameTooltip:AddLine(ns.Spend.PriceWords(row) .. (row.buy.profession and row.buy.how == "materials"
            and (" - made by " .. tostring(row.buy.profession)) or ""), 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end

local function hideTooltip()
    if type(GameTooltip) == "table" then
        GameTooltip:Hide()
    end
end

-- A right click on a piece's row: "always wear this" in the slot the list is of (Loadout.SetPin). A piece
-- that is not yours is held only where the set may use it - in BiS; Mine says its slot's pin is not among
-- your gear. Not on the place's list, the best buys or the enchants.
function List.Pin(row, inPlace)
    if type(row) ~= "table" or not row.piece or not row.piece.id or row.buy or type(slotId) ~= "number" then
        return
    end
    if row.pick then
        return -- the set's own piece
    end
    -- (with Shift: only where its place bonus counts - for a piece that has one)
    inPlace = inPlace == true and ns.Place.Has(row.piece)
    ns.Loadout.SetPin(slotId, row.piece.id, nil, inPlace)
    local name = slotId
    for _, slot in ipairs(ns.Pool.Slots()) do
        if slot.id == slotId then
            name = slot.name
        end
    end
    if inPlace then
        ns:Print("Pinned to " .. tostring(name) .. ": " .. tostring(row.piece.name) .. " - in the set wherever its place bonus counts, on this tab; "
            .. "anywhere else the slot is free ('/ll pin " .. string.lower(tostring(name)) .. " off' takes it back).")
        return
    end
    ns:Print("Pinned to " .. tostring(name) .. ": " .. tostring(row.piece.name) .. " - always in the set on this tab"
        .. (ns.Loadout.Target().player and " against a player" or "") .. ", whatever it adds ('/ll pin " .. string.lower(tostring(name)) .. " off' takes it back).")
end

local function rowWidget(index)
    local button = CreateFrame("Button", nil, panel)
    button:SetSize(WIDTH - 2 * PAD, ROW - 2)
    button:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, TOP - (index - 1) * ROW)
    button.index = index
    button.mark = button:CreateTexture(nil, "BACKGROUND") -- behind the set's pick: better above, worse below
    button.mark:SetAllPoints(button)
    button.mark:SetColorTexture(0.5, 0.88, 0.88, 0.16)
    button.mark:Hide()
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(ICON, ICON)
    button.icon:SetPoint("LEFT", button, "LEFT", 0, 0)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.gain = ns.Window.Text(button, "GameFontHighlightSmall", 60, "RIGHT")
    button.gain:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, -3)
    button.name = ns.Window.Text(button, "GameFontHighlightSmall", WIDTH - 2 * PAD - ICON - 70)
    button.name:SetPoint("TOPLEFT", button.icon, "TOPRIGHT", 6, -3)
    button.source = ns.Window.Text(button, "GameFontHighlightSmall", WIDTH - 2 * PAD - ICON - 8)
    button.source:SetPoint("TOPLEFT", button.name, "BOTTOMLEFT", 0, -3)
    button:SetScript("OnEnter", function(self)
        ns.SafeCall(showTooltip, self)
    end)
    button:SetScript("OnLeave", hideTooltip)
    if type(button.RegisterForClicks) == "function" then
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    button:SetScript("OnClick", function(self, mouse)
        ns.SafeCall(function()
            local row = list and list.rows[offset + self.index]
            if row and row.move then
                List.TryMove(row.move)
                return
            elseif row and row.talentNote then
                return
            end
            if mouse == "RightButton" then
                List.Pin(row, type(_G.IsShiftKeyDown) == "function" and _G.IsShiftKeyDown() == true) -- always wear this
            elseif row and row.piece and type(_G.IsModifiedClick) == "function" and _G.IsModifiedClick("CHATLINK")
                and type(_G.ChatEdit_InsertLink) == "function" then
                _G.ChatEdit_InsertLink(row.piece.link)
            end
        end)
    end)
    return button
end

local function build(main)
    panel = CreateFrame("Frame", "LoadoutLabForeverUpgrades", main, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetPoint("TOPLEFT", main, "TOPRIGHT", 2, 0)
    panel:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", 2, 0)
    panel:SetWidth(WIDTH)
    panel:EnableMouse(true)
    if type(panel.SetBackdrop) == "function" then
        panel:SetBackdrop({
            bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        panel:SetBackdropColor(0.04, 0.05, 0.08, 0.94)
        panel:SetBackdropBorderColor(0.35, 0.4, 0.5, 1)
    end
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function()
        ns.SafeCall(List.Close)
    end)
    w.title = ns.Window.Text(panel, "GameFontNormal", WIDTH - 2 * PAD - 24 - 84)
    w.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -PAD)
    -- the slot's pieces, or its enchants
    w.mode = CreateFrame("Button", "LoadoutLabForeverUpgradesMode", panel, "UIPanelButtonTemplate")
    w.mode:SetSize(78, 18)
    w.mode:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -30, -7)
    w.mode:SetScript("OnClick", function()
        ns.SafeCall(List.SetMode, mode == "enchants" and "pieces" or "enchants")
    end)
    w.fromLabel = ns.Window.Text(panel, "GameFontHighlightSmall")
    w.fromLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -PAD - 26)
    w.fromLabel:SetText("From")
    w.from = ns.Window.Menu("LoadoutLabForeverUpgradesFrom", 150, function()
        return ns.Upgrades.Choices(slotId)
    end, filterKey, List.SetFilter, panel)
    w.from:SetPoint("LEFT", w.fromLabel, "RIGHT", 6, 0)
    w.lower = CreateFrame("Button", "LoadoutLabForeverUpgradesLower", panel, "UIPanelButtonTemplate")
    w.lower:SetSize(122, 20)
    w.lower:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -PAD - 22)
    w.lower:SetScript("OnClick", function()
        ns.SafeCall(List.ToggleLower)
    end)
    w.status = ns.Window.Text(panel, "GameFontDisableSmall", WIDTH - 2 * PAD)
    w.status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, PAD)
    if type(w.status.SetWordWrap) == "function" then
        w.status:SetWordWrap(true)
    end

    local height = ns.Number(main.GetHeight, main) or 520
    local count = math.max(3, math.floor((height + TOP - 52) / ROW))
    for index = 1, count do
        rows[index] = rowWidget(index)
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        ns.SafeCall(List.Scroll, delta)
    end)
end

function List.Scroll(delta)
    local most = math.max(0, (list and #list.rows or 0) - rowsShown())
    local to = math.max(0, math.min(most, offset - (delta > 0 and 3 or -3)))
    if to ~= offset then
        offset = to
        List.Draw()
    end
end

function List.SetMode(to)
    mode = to == "enchants" and "enchants" or "pieces"
    offset = 0
    List.Draw()
end

-- the panel's words, as they stand (for '/ll diag' and the tests)
function List.Title()
    return w.title and w.title:GetText() or ""
end

function List.StatusText()
    return w.status and w.status:GetText() or ""
end

-- the picture of an enchant's row: the enchant's own; the piece itself for "no enchant"
local function enchantIcon(row)
    local own = row.none and list and list.piece and list.piece.icon
    if type(own) == "number" or type(own) == "string" then
        return own
    end
    return ns.Enchants.Icon(row)
end

function List.Draw()
    if not panel or not panel:IsShown() or not slotId then
        return
    end
    List.stats.draws = List.stats.draws + 1
    local view = ns.Window.view
    local here = slotId == HERE and ns.Loadout.Here() or nil
    if slotId == HERE and not here then
        List.Close() -- the target is no place any more: nothing to list of it
        return
    end
    local buys = slotId == BUYS and ns.Spend ~= nil
    local moves = slotId == TALENTS
    local enchants = not here and not buys and not moves and mode == "enchants" and ns.Enchants ~= nil
    if buys or here or moves then
        -- every slot's list at once: a long sum, so a job (Job.lua) - a few milliseconds a frame, and the
        -- panel is drawn when it is done (at once, where it fits one slice)
        local which, late = slotId, false
        if ns.Job.Running("list") and jobFor == which and not fresh then
            again = true -- news, not a click: the sum under way goes on
            return
        end
        fresh, again, jobFor = false, false, which
        ns.Job.Run("list", function()
            if moves then
                return List.MoveRows(view)
            elseif buys then
                return ns.Spend.List(view)
            end
            return ns.Upgrades.Here(view, here)
        end, function(ok, found)
            List.working = false
            jobFor = nil
            ns.Talents.Trying(nil) -- (a sum of moves that was dropped half way leaves no build behind)
            if not ok then
                return
            end
            list = found
            if late and panel and panel:IsShown() and slotId == which then
                List.Render(view, here, buys, false)
            end
            if again and panel and panel:IsShown() and slotId == which then
                again = false
                List.Draw() -- the news that came meanwhile: once more
            end
        end)
        late = true
        if ns.Job.Running("list") then
            List.working = true
            w.title:SetText(moves and "Talent moves" or (buys and "What gold can buy" or ("Drops in " .. tostring(here.name))))
            w.status:SetText("Working it out...")
            if drawnFor ~= which then
                -- what is up is another list's (a slot's pieces, its enchants): none of it stays
                for _, button in ipairs(rows) do
                    button:Hide()
                end
                w.lower:Hide()
                w.mode:Hide()
                w.fromLabel:Hide()
                w.from:Hide()
            end
            return
        end
    elseif enchants then
        ns.Job.Cancel("list")
        list = ns.Enchants.Ladder(view, slotId, lowerShown())
    else
        ns.Job.Cancel("list")
        list = ns.Upgrades.List(view, slotId, filterKey(), lowerShown())
    end
    return List.Render(view, here, buys, enchants)
end

-- the panel shows the list that was made (List.Draw)
function List.Render(view, here, buys, enchants)
    List.list = list
    drawnFor = slotId
    local moves = slotId == TALENTS
    if moves then
        here, buys, enchants = nil, false, false
    end
    offset = math.max(0, math.min(offset, math.max(0, #list.rows - rowsShown())))
    List.offset, List.shown = offset, rowsShown()
    w.lower:SetText(lowerShown() and "Hide downgrades" or "Show downgrades")
    w.mode:SetText(enchants and "Pieces" or "Enchants")
    w.lower:SetShown(not here and not buys and not moves)
    w.mode:SetShown(not here and not buys and not moves)
    -- "From": only where a slot has a narrowing of its own (the off hand's Shields) - where a piece comes
    -- from is the window's Sources ticks, the same for every list
    local narrows = not enchants and not here and not buys and not moves and #ns.Upgrades.Choices(slotId) > 1
    w.fromLabel:SetShown(narrows)
    w.from:SetShown(narrows)
    if moves then
        w.title:SetText("Talent moves")
    elseif buys then
        w.title:SetText(list.budget and ("Best buys for " .. ns.Prices.Gold(list.budget)) or "What gold can buy")
    elseif here then
        w.title:SetText("Drops in " .. tostring(here.name))
    elseif enchants then
        w.title:SetText((lowerShown() and "Enchants for: " or "Better enchants for: ") .. (ns.Pool.SLOT_NAMES[slotId] or "?"))
    else
        w.title:SetText((lowerShown() and "Pieces for: " or "Better for: ") .. (ns.Pool.SLOT_NAMES[slotId] or "?"))
    end
    for index, button in ipairs(rows) do
        local row = list.rows[offset + index]
        if row and (row.move or row.talentNote) then
            local name, gain, source = List.RowText(row)
            button.name:SetText(name)
            button.gain:SetText(gain)
            button.source:SetText(source)
            button.icon:SetAlpha(row.move and 1 or 0)
            if type(button.icon.SetDesaturated) == "function" then
                button.icon:SetDesaturated(false)
            end
            button.mark:Hide()
            button.icon:SetTexture(row.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            button:Show()
        elseif row and not row.piece then
            local name, gain, source = List.RowText(row)
            button.name:SetText(name)
            button.gain:SetText(gain)
            button.source:SetText(source)
            button.icon:SetAlpha(1)
            if type(button.icon.SetDesaturated) == "function" then
                button.icon:SetDesaturated(false)
            end
            if row.pick or (row.buy and row.buy.picked) then
                button.mark:Show()
            else
                button.mark:Hide()
            end
            button.icon:SetTexture(enchantIcon(row))
            button:Show()
        elseif row then
            local name, gain, source = List.RowText(row)
            button.name:SetText(name)
            button.gain:SetText(gain)
            button.source:SetText(source)
            button.icon:SetAlpha(row.locked and 0.45 or 1)
            if type(button.icon.SetDesaturated) == "function" then
                button.icon:SetDesaturated(row.locked == true)
            end
            if row.pick or (row.buy and row.buy.picked) then
                button.mark:Show()
            else
                button.mark:Hide()
            end
            if type(row.piece.icon) == "number" or type(row.piece.icon) == "string" then
                button.icon:SetTexture(row.piece.icon)
            end
            button:Show()
        else
            button:Hide()
        end
    end
    local unit = view and view.role and view.role.unit or nil
    local status = moves and tostring(list.status)
        or buys and ns.Spend.Status(list)
        or (here and ns.Upgrades.HereStatus(list, unit) or (enchants and ns.Enchants.LadderStatus(list) or ns.Upgrades.Status(list, unit)))
    if #list.rows > rowsShown() then
        status = status .. " " .. (offset + 1) .. "-" .. math.min(#list.rows, offset + rowsShown()) .. " shown (wheel)."
    end
    w.status:SetText(status)
    if enchants or here or buys or moves then
        return
    end
    if w.from.isMenu and type(w.from.GenerateMenu) == "function" then
        w.from:GenerateMenu()
    elseif not w.from.isMenu then
        w.from:SetText(ns.Upgrades.Filter(filterKey(), slotId).text)
    end
end

-- stale: draw again on the next frame, once (the game answers about many pieces in one frame)
local function refresh()
    if not panel or not panel:IsShown() or stale then
        return
    end
    stale = true
    panel:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        stale = false
        ns.SafeCall(List.Draw)
    end)
end

function List.Open(slot)
    local main = _G.LoadoutLabForeverWindow
    if not main or not ns.Pool.SLOT_NAMES[slot] then
        return
    end
    if not panel then
        build(main)
    end
    List.stats.opens = List.stats.opens + 1
    slotId, offset = slot, 0
    List.slot = slot
    panel:Show()
    List.Draw()
end

-- the place's list ("Drops here", the button under the target's row); the same once more closes it
function List.OpenHere()
    local main = _G.LoadoutLabForeverWindow
    if not main or not ns.Loadout.Here() then
        return
    end
    if not panel then
        build(main)
    end
    List.stats.opens = List.stats.opens + 1
    mode, fresh = "pieces", true -- (the place's pieces: the enchants a slot was on are left)
    slotId, offset = HERE, 0
    List.slot = HERE
    panel:Show()
    List.Draw()
end
-- the buys ("Best buys": the Spend chip, '/ll spend'); the same once more closes it
-- TALENT MOVES (Talents.Moves) as the panel's rows: the moves, where an unspent point goes, and a line for
-- what could not be weighed. `status`: the panel's bottom line. A job's sum: it breathes between scores.
function List.MoveRows(view)
    local T = ns.Talents
    local found = T.Moves(type(view) == "table" and view.talentScore or nil)
    local out = { rows = {}, found = found }
    local tree = T.Tree()
    local function iconOf(nodeID)
        T.NameOf(nodeID)
        return tree and tree.nodes[nodeID] and tree.nodes[nodeID].icon or nil
    end
    for _, nextOne in ipairs(found.nexts) do
        out.rows[#out.rows + 1] = { move = nextOne, icon = iconOf(nextOne.to) }
    end
    for _, move in ipairs(found.moves) do
        out.rows[#out.rows + 1] = { move = move, icon = iconOf(move.to) }
    end
    local unit = type(view) == "table" and type(view.model) == "table" and view.model.unit or ""
    local words = found.why and (found.why:gsub("^%l", string.upper) .. ".")
        or ("One point moved, in " .. tostring(unit) .. " as you stand. A click tries a move as a what-if; nothing is spent.")
    if #found.unweighed > 0 then
        words = words .. " Not weighed: " .. table.concat(found.unweighed, ", ") .. " (their effect is inside your spells' own numbers, or not read)."
        out.rows[#out.rows + 1] = { talentNote = "Not weighed: " .. #found.unweighed .. " of your talents", words = "never moved: see the line below" }
    end
    out.status = words
    return out
end

-- try a move: the window is worked out with it (a what-if; '/ll talents mine' goes back)
function List.TryMove(move)
    local label = (move.from and (tostring(move.fromName) .. " -> ") or "+1 ") .. tostring(move.toName)
    local ok, why = ns.Talents.Try(move.ranks, label)
    if ok then
        ns:Print("Talents: trying " .. label .. " as a what-if - nothing is spent. '/ll talents mine' goes back.")
    else
        ns:Print("Talents: " .. tostring(why) .. ".")
    end
    return ok
end

function List.OpenTalents()
    local main = _G.LoadoutLabForeverWindow
    if not main then
        return
    end
    if not panel then
        build(main)
    end
    List.stats.opens = List.stats.opens + 1
    mode, fresh = "pieces", true
    slotId, offset = TALENTS, 0
    List.slot = TALENTS
    panel:Show()
    List.Draw()
end

function List.OpenBuys()
    local main = _G.LoadoutLabForeverWindow
    if not main or not ns.Spend then
        return
    end
    if not panel then
        build(main)
    end
    List.stats.opens = List.stats.opens + 1
    mode, fresh = "pieces", true
    slotId, offset = BUYS, 0
    List.slot = BUYS
    panel:Show()
    List.Draw()
end
ns:Listen("BUYS_CLICKED", function()
    if List.IsShown() and slotId == BUYS then
        List.Close()
    else
        List.OpenBuys()
    end
end)
-- a budget typed, another price addon chosen: the buys are marked again
ns:Listen("SPEND_CHANGED", function()
    if List.IsShown() and slotId == BUYS then
        List.Draw()
    end
end)

ns:Listen("HERE_CLICKED", function()
    if List.IsShown() and slotId == HERE then
        List.Close()
    else
        List.OpenHere()
    end
end)

function List.Close()
    ns.Job.Cancel("list")
    List.working = false
    jobFor, again, drawnFor = nil, false, nil
    slotId, List.slot = nil, nil
    if panel then
        panel:Hide()
    end
end

function List.IsShown()
    return panel ~= nil and panel:IsShown() and slotId ~= nil
end

-- a slot's picture: its pieces; its enchant square (wanted = "enchants"): its enchants. The same once
-- more closes the panel.
ns:Listen("SLOT_CLICKED", function(slot, wanted)
    local to = wanted == "enchants" and "enchants" or "pieces"
    if List.IsShown() and slotId == slot and mode == to then
        List.Close()
    else
        mode = to
        List.Open(slot)
    end
end)
ns:Listen("UPGRADES_CHANGED", function()
    if not ns.inCombat then -- (nothing is read on in a fight: the list is drawn again when it is over)
        refresh()
    end
end)
ns:Listen("WINDOW_DRAWN", function()
    ns.SafeCall(List.Draw) -- the set changed (a choice, the gear): the list is measured against it
end)

------------------------------------------------------------------------
-- '/ll upgrades <slot>': the list of a slot, in the chat too
------------------------------------------------------------------------
ns:RegisterCommand("upgrades", "<slot>: what would be better in a slot, and what comes next below it ('/ll upgrades head')", function(rest)
    local word = string.lower(rest or "")
    local found
    for _, slot in ipairs(ns.Pool.Slots()) do
        if word ~= "" and string.find(string.lower(slot.name), word, 1, true) == 1 then
            found = found or slot
        end
    end
    if not found then
        local names = {}
        for _, slot in ipairs(ns.Pool.Slots()) do
            names[#names + 1] = string.lower(slot.name)
        end
        ns:Print("slots: " .. table.concat(names, ", ") .. ".")
        return
    end
    if not ns.Window.IsShown() then
        ns.Toggle()
    end
    if not ns.Window.view then
        ns.Window.Draw()
    end
    mode = "pieces" -- this command lists the pieces
    List.Open(found.id)
    local shown = List.list
    if not shown then
        return
    end
    ns:Print(found.name .. ": " .. ns.Upgrades.Status(shown, ns.Window.view and ns.Window.view.role and ns.Window.view.role.unit or nil))
    for index = 1, math.min(5, #shown.rows) do
        local name, gain, source = List.RowText(shown.rows[index])
        ns:Print("  " .. name .. " " .. gain .. "  " .. source)
    end
end)
