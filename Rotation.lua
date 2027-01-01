-- Rotation: the panel at the window's left that shows the rotation the number is worked out with, and
-- lets you change it (the user, 2026-12-24: "can it show me the rotation it is simming for? can i
-- adjust/create my own rotation to sim for?" - his pick: a priority list you can edit).
--
-- The model has no script of casts. Every second it uses the first ability of a list as often as its
-- cooldown and your mana allow, then the next, until the second is spent (Model.lua). The list is the
-- panel: an ability a row, in the order it is used, with its casts a minute, its share of the number and
-- the mana it takes a minute. Under them what is no cast of yours (swings, a proc, the pet), then what you
-- know and the number does not use, then what you left out.
--
--   the tick        leave an ability out, or take it back in ('/ll ability <name> off')
--   ^  v            one place up or down: from the first move on the order is yours
--   the box         "at most so many a minute"; empty: as often as it can be
--   Model's own     the order and the caps go, and what you left out comes back
-- A tab's rotation is its own, kept with the character (Loadout: cdb.rotation).
local _, ns = ...

local Rotation = {}
ns.Rotation = Rotation
Rotation.stats = { opens = 0, draws = 0 }

local WIDTH, PAD, ROW = 372, 10, 22
local TOP = -58
local GREY, GREEN, GOLD = "|cff808080", "|cff40e060", "|cffffd100"
-- the columns, from the left: tick, name, a minute, share, mana a minute, up, down, at most
local X_NAME, W_NAME = 20, 126
local X_PER, X_SHARE, X_MANA = 148, 190, 228
local X_UP, X_DOWN, X_MOST = 284, 302, 324

local panel, rows, w = nil, {}, {}
Rotation.rows = rows
local list, offset = {}, 0
local stale = false

local function thousands(value)
    local whole = string.format("%d", math.floor(math.abs(value) + 0.5))
    return (string.gsub(string.reverse(string.gsub(string.reverse(whole), "(%d%d%d)", "%1,")), "^,", ""))
end

-- a row's words: name, a minute, share, mana a minute (plain strings: the tests read these)
function Rotation.RowText(row)
    local name = row.name
    if row.off then
        name = GREY .. row.name .. "|r"
    elseif row.unused then
        name = GREY .. row.name .. "|r"
    elseif row.pinned then
        name = GOLD .. row.name .. "|r"
    end
    if row.off then
        return name, GREY .. "off|r", "", ""
    end
    if row.unused then
        return name, GREY .. "not used|r", "", ""
    end
    local share = string.format("%d%%", math.floor((row.share or 0) * 100 + 0.5))
    if row.passive then
        return GREY .. row.name .. "|r", "", share, ""
    end
    -- an opener from stealth: once a fight, whatever its length (the user, 2026-12-27: "starters out of
    -- stealth ... can that be in the rotation")
    local per = row.once and "once" or string.format("%.1f", row.perMinute or 0)
    return name, per, share, row.mana and thousands(row.mana) or ""
end

local function roleKey()
    return ns.Loadout.RoleKey()
end

-- can a row be ticked off: an ability of yours, or one of the two procs '/ll ability' knows
local function tickable(row)
    return not row.passive or row.name == "Windfury" or row.name == "Windfury Totem"
end

function Rotation.Tick(row)
    if type(row) ~= "table" or not tickable(row) then
        return
    end
    local off = ns.Spells.Off()
    off[row.name] = (not off[row.name]) and true or nil
    ns:Fire("CHOICE_CHANGED")
end

function Rotation.Move(row, by)
    if type(row) == "table" and not row.passive and not row.off then
        ns.Loadout.MoveRotation(roleKey(), row.name, by, list)
    end
end

function Rotation.SetMost(row, words)
    if type(row) ~= "table" or row.passive or row.off then
        return
    end
    local most = tonumber(words)
    local now = row.most
    if (most and most > 0 and most or nil) ~= now then
        ns.Loadout.SetRotationMost(roleKey(), row.name, most)
    end
end

-- back to the model's own: the order and the caps go, and what the panel shows as left out comes back
function Rotation.Reset()
    local off = ns.Spells.Off()
    for _, row in ipairs(list) do
        if row.off then
            off[row.name] = nil
        end
    end
    ns.Loadout.ResetRotation(roleKey())
end

local function rowsShown()
    return #rows
end

local function small(parent, words, width)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 16, 16)
    button.words = ns.Window.Text(button, "GameFontHighlightSmall", width or 16, "CENTER")
    button.words:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.words:SetText(words)
    return button
end

local function rowWidget(index)
    local row = CreateFrame("Frame", "LoadoutLabForeverRotationRow" .. index, panel)
    row:SetSize(WIDTH - 2 * PAD, ROW - 2)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, TOP - (index - 1) * ROW)
    row.index = index
    local function mine()
        return list[offset + index]
    end
    row.tick = small(row, "", 16)
    row.tick:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.tick.box = row.tick:CreateTexture(nil, "BACKGROUND")
    row.tick.box:SetAllPoints(row.tick)
    row.tick.box:SetColorTexture(0.2, 0.22, 0.3, 0.9)
    row.tick:SetScript("OnClick", function()
        ns.SafeCall(Rotation.Tick, mine())
    end)
    row.name = ns.Window.Text(row, "GameFontHighlightSmall", W_NAME)
    row.name:SetPoint("LEFT", row, "LEFT", X_NAME, 0)
    row.per = ns.Window.Text(row, "GameFontHighlightSmall", 40, "RIGHT")
    row.per:SetPoint("LEFT", row, "LEFT", X_PER, 0)
    row.share = ns.Window.Text(row, "GameFontHighlightSmall", 36, "RIGHT")
    row.share:SetPoint("LEFT", row, "LEFT", X_SHARE, 0)
    row.mana = ns.Window.Text(row, "GameFontHighlightSmall", 50, "RIGHT")
    row.mana:SetPoint("LEFT", row, "LEFT", X_MANA, 0)
    row.up = small(row, "^", 16)
    row.up:SetPoint("LEFT", row, "LEFT", X_UP, 0)
    row.up:SetScript("OnClick", function()
        ns.SafeCall(Rotation.Move, mine(), -1)
    end)
    row.down = small(row, "v", 16)
    row.down:SetPoint("LEFT", row, "LEFT", X_DOWN, 0)
    row.down:SetScript("OnClick", function()
        ns.SafeCall(Rotation.Move, mine(), 1)
    end)
    row.most = CreateFrame("EditBox", "LoadoutLabForeverRotationMost" .. index, row, "InputBoxTemplate")
    row.most:SetSize(30, 16)
    row.most:SetPoint("LEFT", row, "LEFT", X_MOST + 4, 0)
    row.most:SetAutoFocus(false)
    row.most:SetMaxLetters(4)
    row.most:SetScript("OnEnterPressed", function(self)
        ns.SafeCall(Rotation.SetMost, mine(), self:GetText())
        self:ClearFocus()
    end)
    row.most:SetScript("OnEditFocusLost", function(self)
        ns.SafeCall(Rotation.SetMost, mine(), self:GetText())
    end)
    row.most:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return row
end

local function hideTooltip()
    if type(GameTooltip) == "table" then
        GameTooltip:Hide()
    end
end

local function build(main)
    panel = CreateFrame("Frame", "LoadoutLabForeverRotation", main, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetPoint("TOPRIGHT", main, "TOPLEFT", -2, 0)
    panel:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", -2, 0)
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
        ns.SafeCall(Rotation.Close)
    end)
    w.title = ns.Window.Text(panel, "GameFontNormal", WIDTH - 2 * PAD - 24)
    w.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -PAD)
    -- the columns' words
    local function head(words, x, width, justify)
        local label = ns.Window.Text(panel, "GameFontDisableSmall", width, justify)
        label:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + x, -PAD - 28)
        label:SetText(words)
        return label
    end
    head("ability, in the order used", X_NAME, W_NAME)
    head("/min", X_PER, 40, "RIGHT")
    head("share", X_SHARE, 36, "RIGHT")
    head("mana/min", X_MANA, 50, "RIGHT")
    head("at most", X_MOST - 6, 48, "RIGHT")

    w.reset = CreateFrame("Button", "LoadoutLabForeverRotationReset", panel, "UIPanelButtonTemplate")
    w.reset:SetSize(104, 20)
    w.reset:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PAD, PAD)
    w.reset:SetText("Model's own")
    w.reset:SetScript("OnClick", function()
        ns.SafeCall(Rotation.Reset)
    end)
    w.reset:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Back to the model's own rotation")
        GameTooltip:AddLine("Your order and your caps go, and the abilities you left out come back - for this tab.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    w.reset:SetScript("OnLeave", hideTooltip)
    w.status = ns.Window.Text(panel, "GameFontDisableSmall", WIDTH - 2 * PAD - 110)
    w.status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, PAD)
    w.status:SetHeight(40)
    if type(w.status.SetWordWrap) == "function" then
        w.status:SetWordWrap(true)
    end

    local height = ns.Number(main.GetHeight, main) or 520
    local count = math.max(4, math.floor((height + TOP - 56) / ROW))
    for index = 1, count do
        rows[index] = rowWidget(index)
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        ns.SafeCall(Rotation.Scroll, delta)
    end)
end

function Rotation.Scroll(delta)
    local most = math.max(0, #list - rowsShown())
    local to = math.max(0, math.min(most, offset - (delta > 0 and 3 or -3)))
    if to ~= offset then
        offset = to
        Rotation.Draw()
    end
end

function Rotation.Title()
    return w.title and w.title:GetText() or ""
end

function Rotation.StatusText()
    return w.status and w.status:GetText() or ""
end

-- what stands under the list
function Rotation.Status(view)
    if not view or not view.ready then
        return view and view.why or ""
    end
    if not view.model then
        return "This tab has no model: nothing is cast in its number."
    end
    local hidden = type(list) == "table" and (list.hiddenRanks or 0) or 0
    local ranks = hidden > 0 and (" " .. hidden .. " lower rank" .. (hidden == 1 and "" or "s") .. " not cast are not listed.") or ""
    if ns.Loadout.RotationCustom(view.roleKey) then
        return GREEN .. "Yours.|r Gold: an ability you placed. The gear is weighed with this rotation." .. ranks
    end
    if ns.Model.UNITS[view.roleKey or ""] == "HPS" then
        return "The model's own: flat out the best heal for its time; short of mana, the mix of ranks that spends all the time and all the mana." .. ranks
    end
    return "The model's own: the best for its time first, as often as cooldown and mana allow." .. ranks
end

function Rotation.Draw()
    if not panel or not panel:IsShown() then
        return
    end
    Rotation.stats.draws = Rotation.stats.draws + 1
    local view = ns.Window.view
    list = view and view.ready and ns.Loadout.RotationRows(view) or {}
    Rotation.list = list
    offset = math.max(0, math.min(offset, math.max(0, #list - rowsShown())))
    local number = view and view.ready and view.model and type(view.model.set) == "number"
        and (ns.Window.Number(view.model.set) .. " " .. tostring(view.model.unit)) or ""
    w.title:SetText("Rotation - " .. tostring(view and view.role and view.role.name or "") .. (number ~= "" and ("   " .. GOLD .. number .. "|r") or ""))
    w.status:SetText(Rotation.Status(view))
    for index, widget in ipairs(rows) do
        local row = list[offset + index]
        widget:SetShown(row ~= nil)
        if row then
            local name, per, share, mana = Rotation.RowText(row)
            widget.name:SetText(name)
            widget.per:SetText(per)
            widget.share:SetText(share)
            widget.mana:SetText(mana)
            local ticks = tickable(row)
            widget.tick:SetShown(ticks)
            widget.tick.words:SetText(row.off and "" or "x")
            local moves = not row.passive and not row.off
            widget.up:SetShown(moves)
            widget.down:SetShown(moves)
            widget.most:SetShown(moves)
            if moves and not (type(widget.most.HasFocus) == "function" and widget.most:HasFocus()) then
                widget.most:SetText(row.most and tostring(row.most) or "")
            end
        end
    end
end

local function refresh()
    if not panel or not panel:IsShown() or stale then
        return
    end
    stale = true
    panel:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        stale = false
        ns.SafeCall(Rotation.Draw)
    end)
end

function Rotation.IsShown()
    return panel ~= nil and panel:IsShown() and true or false
end

-- the panel itself, once built (a raid's boss tabs hang off its far edge while it is open: Window.PlaceBosses)
function Rotation.Panel()
    return panel
end

function Rotation.Open()
    local main = _G.LoadoutLabForeverWindow
    if not main then
        return
    end
    if not panel then
        build(main)
    end
    Rotation.stats.opens = Rotation.stats.opens + 1
    offset = 0
    panel:Show()
    Rotation.Draw()
    ns.Window.PlaceBosses() -- (a raid's boss tabs hang on this side: they move out to this panel's edge)
end

function Rotation.Close()
    if panel then
        panel:Hide()
        ns.Window.PlaceBosses()
    end
end

function Rotation.Toggle()
    if Rotation.IsShown() then
        Rotation.Close()
    else
        Rotation.Open()
    end
end

ns:Listen("WINDOW_DRAWN", function()
    ns.SafeCall(refresh)
end)

------------------------------------------------------------------------
-- '/ll rotation': the list in the chat, and the panel's moves by word
------------------------------------------------------------------------
-- one of the list's rows by (the start of) its name
local function rowNamed(view, words)
    local lower = string.lower(words or "")
    if lower == "" then
        return nil
    end
    local found
    for _, row in ipairs(ns.Loadout.RotationRows(view)) do
        local name = string.lower(row.name)
        if name == lower then
            return row
        end
        if not found and string.find(name, lower, 1, true) == 1 then
            found = row
        end
    end
    return found
end

function Rotation.Lines(view)
    local lines = {}
    for _, row in ipairs(ns.Loadout.RotationRows(view)) do
        local name, per, share, mana = Rotation.RowText(row)
        local words = name
        if row.once then
            words = words .. ": once, to open"
        elseif per ~= "" then
            words = words .. ": " .. per .. (row.perMinute and " a minute" or "")
        end
        if share ~= "" then
            words = words .. ", " .. share .. " of the number"
        end
        if mana ~= "" then
            words = words .. ", " .. mana .. " mana a minute"
        end
        if row.most then
            words = words .. " (at most " .. tostring(row.most) .. " a minute)"
        end
        lines[#lines + 1] = words
    end
    return lines
end

ns:RegisterCommand("rotation", "the rotation the number is made with; 'first <name>', 'up|down <name>', 'most <name> <a minute|off>', 'reset'", function(rest)
    local view = ns.Loadout.Compute()
    if not view.ready then
        ns:Print(view.why)
        return
    end
    if not view.model then
        ns:Print(tostring(view.role and view.role.name) .. ": no model here, so no rotation.")
        return
    end
    local verb, words = string.match(rest or "", "^(%a+)%s*(.-)%s*$")
    verb = verb and string.lower(verb) or ""
    local key = view.roleKey
    if verb == "reset" then
        ns.Loadout.ResetRotation(key)
        ns:Print("The rotation is the model's own again.")
        return
    end
    if verb == "up" or verb == "down" or verb == "first" then
        local row = rowNamed(view, words)
        if not row or row.passive or row.off then
            ns:Print("no ability '" .. tostring(words) .. "' in the rotation - '/ll rotation' lists them.")
            return
        end
        if verb == "first" then
            local guard = 0
            while guard < 40 and ns.Loadout.MoveRotation(key, row.name, -1, ns.Loadout.RotationRows(ns.Loadout.Compute())) do
                guard = guard + 1
            end
        else
            ns.Loadout.MoveRotation(key, row.name, verb == "up" and -1 or 1, ns.Loadout.RotationRows(view))
        end
        view = ns.Loadout.Compute()
    elseif verb == "most" then
        local name, amount = string.match(words or "", "^(.-)%s+(%S+)$")
        local row = name and rowNamed(view, name)
        local most = tonumber(amount)
        if not row or row.passive or row.off or (not most and amount ~= "off") then
            ns:Print("'/ll rotation most <name> <so many a minute>', or '... off' for no cap.")
            return
        end
        ns.Loadout.SetRotationMost(key, row.name, most)
        view = ns.Loadout.Compute()
    elseif verb ~= "" then
        ns:Print("'/ll rotation' lists it; 'first <name>', 'up <name>', 'down <name>', 'most <name> <a minute|off>', 'reset'.")
        return
    end
    ns:Print("Rotation, " .. tostring(view.role and view.role.name) .. " - " .. ns.Window.Number(view.model.set) .. " " .. tostring(view.model.unit)
        .. (ns.Loadout.RotationCustom(key) and " (yours)" or " (the model's own)") .. ":")
    for _, line in ipairs(Rotation.Lines(view)) do
        print("   " .. line)
    end
end)
