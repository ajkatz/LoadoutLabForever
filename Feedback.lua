-- Feedback: "the sim is off", as text a player copies out of the game (the user, 2026-12-20: "i'd like
-- there to be a way to send me feedback on whether a sim is accurate or not. would be great to be able to
-- capture the class, level, type of build and maybe more detail when someone has an issue for quick
-- diagnosis"). An addon sends nothing anywhere, so the report is a window of text: press Ctrl+C, paste it
-- in the Discord. His picks: the AK Addons Discord; a typed number and a note; a readable summary plus a
-- packed block of details; no character name, no realm.
--
-- THE TEXT: a few lines anybody can read - class, level, race, build, role, target, the sim's number, the
-- number the player saw, their note - then ONE line of details that starts with "LLF1!".
--
-- THE DETAILS LINE is sections joined by "!", each "<key>=<body>". A body is records joined by ";", a
-- record is "key:value" pairs joined by ","; a table inside a table is a dotted key ("main.speed:2.6").
-- Zeros, false and empty values are left out. Only letters, digits and . : ; , ! = + - / ' ( ) appear, so
-- Discord's markdown changes nothing (no * _ ~ ` |) and a half-copied line still reads up to the cut.
-- tools/read_report.py turns it back into a table. The sections, the most telling first:
--     h   the head: version, game build, class, race, level, build, role, the numbers
--     tg  the target the number is against
--     pa  the parts the number is made of        ab  the abilities as they were read
--     st  what the model started from (the sheet) it  the picked pieces (slot:item/enchant/bonus ids)
--     wo  the worn pieces where they differ      w   the weights
--     ot  the potion, Life Tap, what was skipped  ra  the rates
-- One Discord message holds 2,000 characters: sections are added in that order while the text stays under
-- LIMIT, and the ones that did not fit are named in "cut=". '/ll report whole' leaves nothing out (Discord
-- then offers to send it as a file).
local _, ns = ...

local Feedback = {}
ns.Feedback = Feedback

Feedback.TAG = "LLF1"
Feedback.LIMIT = 1900
Feedback.NOTE_MOST = 200
Feedback.WHERE = "#feedback on the AK Addons Discord"

-- short keys for what a record of the parts or the abilities holds; any other key goes as it is
local SHORT = {
    id = "i", name = "n", kind = "k", school = "s", cooldown = "cd", cost = "c", cast = "t", baseCast = "bt",
    flat = "f", amount = "a", coefficient = "co", uses = "u", each = "e", power = "p", weapon = "w", over = "o",
    boost = "b",
}
Feedback.SHORT = SHORT
local SKIP = { icon = true, hold = true, said = true }

-- a number in few characters: three or four telling digits, no zeros at the end; never an exponent
function Feedback.Number(value)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
        return "0"
    end
    local size = math.abs(value)
    local text
    if size >= 1000 then
        text = string.format("%.0f", value)
    elseif size >= 100 then
        text = string.format("%.1f", value)
    elseif size >= 10 then
        text = string.format("%.2f", value)
    elseif size >= 1 then
        text = string.format("%.3f", value)
    else
        text = string.format("%.4f", value)
    end
    if string.find(text, ".", 1, true) then
        text = string.gsub(text, "0+$", "")
        text = string.gsub(text, "%.$", "")
    end
    return text == "-0" and "0" or text
end

-- words made safe for the details line: what would cut it up, or what Discord reads as markdown, is a "+"
function Feedback.Clean(text)
    text = tostring(text)
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|[rRnN]", "")
    text = string.gsub(text, "[%s%c!;,:=%*_~|`<>#@\\\"]+", "+")
    text = string.gsub(text, "^%++", "")
    text = string.gsub(text, "%++$", "")
    return text
end

local function byKey(a, b)
    return tostring(a) < tostring(b)
end

-- "key:value,key:value" of a table, keys in order; `short`: use the short keys
function Feedback.Flat(source, short, prefix, out)
    out = out or {}
    if ns.IsSecret(source) or type(source) ~= "table" then
        return out
    end
    local keys = {}
    for key in pairs(source) do
        if (type(key) == "string" or type(key) == "number") and not SKIP[key] then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys, byKey)
    for _, key in ipairs(keys) do
        local value = source[key]
        local name = (prefix and (prefix .. ".") or "") .. Feedback.Clean(short and SHORT[key] or key)
        if ns.IsSecret(value) then
            -- nothing of a secret value is written
        elseif type(value) == "table" then
            Feedback.Flat(value, false, name, out)
        elseif type(value) == "number" then
            if value ~= 0 then
                out[#out + 1] = name .. ":" .. Feedback.Number(value)
            end
        elseif value == true then
            out[#out + 1] = name .. ":T"
        elseif type(value) == "string" and value ~= "" then
            out[#out + 1] = name .. ":" .. Feedback.Clean(value)
        end
    end
    return out
end

local function line(source, short)
    return table.concat(Feedback.Flat(source, short), ",")
end

local function records(list, short)
    local out = {}
    for _, row in ipairs(type(list) == "table" and list or {}) do
        local text = line(row, short)
        if text ~= "" then
            out[#out + 1] = text
        end
    end
    return table.concat(out, ";")
end

-- "<item id>/<enchant id>/<bonus id>/..." of a piece's link: enough to look the piece up
function Feedback.ItemOf(piece)
    local link = type(piece) == "table" and piece.link or nil
    if ns.IsSecret(link) or type(link) ~= "string" then
        return type(piece) == "table" and type(piece.id) == "number" and tostring(piece.id) or nil
    end
    local id, enchant = string.match(link, "item:(%d+):(%d*)")
    if not id then
        return nil
    end
    local parts = { id, enchant ~= "" and enchant or "0" }
    for _, bonus in ipairs(ns.Items.Bonuses(link)) do
        parts[#parts + 1] = tostring(bonus)
    end
    if #parts == 2 and parts[2] == "0" then
        return id
    end
    return table.concat(parts, "/")
end

-- who is asking, without a name: class, race, level, build
function Feedback.Who(view)
    local race = ns.Readable(_G.UnitRace, "player")
    local specs = ns.Talents and ns.Talents.Specs() or {}
    local spec = type(specs) == "table" and specs[specs.active or 1] or nil
    return {
        class = ns.class, race = race and ns.ReadableString(race[2]) or nil, raceName = race and ns.ReadableString(race[1]) or nil,
        level = type(view) == "table" and view.level or nil,
        build = type(spec) == "table" and spec.name or nil, points = type(spec) == "table" and spec.points or nil,
    }
end

-- the sections of the details line, the most telling first: { { key, body }, ... }
function Feedback.Details(view, seen)
    local who = Feedback.Who(view)
    local model = type(view.model) == "table" and view.model or nil
    local tank = type(view.tank) == "table" and view.tank or nil -- a tank's set by the attack table
    local build = ns.Readable(_G.GetBuildInfo)
    local head = {
        v = ns.version, g = build and (tostring(build[1]) .. "." .. tostring(build[2])) or nil,
        loc = ns.ReadableString(ns.First(_G.GetLocale)),
        cl = who.class, rc = who.race, lv = who.level, sp = who.build, pt = who.points,
        ro = view.roleKey, un = model and model.unit or (view.role and view.role.unit) or nil,
        sim = model and model.set or (tank and tank.set) or nil, now = model and model.now or (tank and tank.now) or nil, seen = seen,
        pl = view.placeChoice, ag = ns.Loadout.Against() or nil, nm = view.noModel,
    }
    local sections = { { "h", line(head) } }
    local function add(key, body)
        if type(body) == "string" and body ~= "" then
            sections[#sections + 1] = { key, body }
        end
    end
    if model then
        local target = {}
        for key, value in pairs(type(model.target) == "table" and model.target or {}) do
            target[key] = value
        end
        target.fight = type(model.state) == "table" and type(model.state.target) == "table" and model.state.target.fight or nil
        add("tg", line(target))
        add("pa", records(model.parts, true))
        add("ab", records(model.abilities, true))
        local state = {}
        for key, value in pairs(type(model.state) == "table" and model.state or {}) do
            if key ~= "target" and key ~= "procs" and key ~= "lifeTap" then
                state[key] = value
            end
        end
        add("st", line(state))
    end
    if tank then
        -- where the tank started (the sheet), the table with the set on, what a point came to
        local said = { target = type(tank.target) == "table" and tank.target.label or nil, hits = type(tank.target) == "table" and tank.target.hits or nil }
        for key, value in pairs(type(tank.start) == "table" and tank.start or {}) do
            said[key] = value
        end
        for key, value in pairs(type(tank.table) == "table" and tank.table or {}) do
            said["T" .. key] = value
        end
        for key, value in pairs(type(tank.weights) == "table" and tank.weights or {}) do
            said["W" .. key] = value
        end
        add("tk", line(said))
    end
    local picked, worn = {}, {}
    for _, row in ipairs(type(view.rows) == "table" and view.rows or {}) do
        local pick = row.pick and Feedback.ItemOf(row.pick.piece)
        local now = row.current and Feedback.ItemOf(row.current.piece)
        if pick then
            picked[#picked + 1] = tostring(row.slot) .. ":" .. pick
        end
        if now and now ~= pick then
            worn[#worn + 1] = tostring(row.slot) .. ":" .. now
        end
    end
    add("it", table.concat(picked, ","))
    add("wo", table.concat(worn, ","))
    if model then
        add("w", line(model.weights))
        add("ot", line({ potion = model.potion, lifeTap = model.lifeTap, skipped = model.skipped, procs = model.procs }))
    end
    local rates = {}
    for key, value in pairs(type(ns.Rates.known) == "table" and ns.Rates.known or {}) do
        if key ~= "sheet" and key ~= "rating" and key ~= "spiritReadings" then
            rates[key] = value
        end
    end
    add("ra", line(rates))
    return sections
end

-- what the player typed as the number they saw: a number above zero, or nil
function Feedback.Seen(text)
    if type(text) == "number" then
        return text > 0 and text or nil
    end
    if ns.IsSecret(text) or type(text) ~= "string" then
        return nil
    end
    local value = tonumber((string.gsub(text, "[,%s]", "")))
    return value and value > 0 and value or nil
end

-- their note, as one line of plain words
function Feedback.Note(text)
    if ns.IsSecret(text) or type(text) ~= "string" then
        return nil
    end
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|[rRnN]", "")
    text = string.gsub(text, "[%c|`]+", " ")
    text = string.gsub(text, "%s+", " ")
    text = string.gsub(text, "^ ", "")
    text = string.gsub(text, " $", "")
    if text == "" then
        return nil
    end
    return string.sub(text, 1, Feedback.NOTE_MOST)
end

local CLASS_NAMES = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman",
    MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}

-- the lines anybody can read
function Feedback.Summary(view, seen, note)
    local who = Feedback.Who(view)
    local model = type(view.model) == "table" and view.model or nil
    local lines = { "Loadout Lab Forever " .. tostring(ns.version) .. " - sim report" }
    local build = who.build and (", " .. who.build .. (who.points and (" " .. who.points) or "")) or ""
    lines[#lines + 1] = (CLASS_NAMES[who.class or ""] or tostring(who.class)) .. " " .. tostring(who.level or "?")
        .. (who.raceName and (" (" .. who.raceName .. ")") or "") .. build
        .. " - role: " .. tostring(view.role and view.role.name or view.roleKey)
    if type(view.raid) == "table" then
        -- a whole raid: the number is every boss's own by the length of its fight; the lines below are one fight's
        local raid = view.raid
        lines[#lines + 1] = "Raid: " .. tostring(raid.name) .. ", the whole " .. tostring(raid.kind or "raid") .. " (" .. #raid.bosses .. " bosses, " .. tostring(raid.used)
            .. " swaps carried): " .. Feedback.Number(raid.number or 0) .. " " .. tostring(raid.unit) .. " over the raid, "
            .. Feedback.Number(raid.now or 0) .. " as worn. What follows is one of its fights."
    end
    for _, line in ipairs(model and ns.Window.BuffLines(model.buffs) or {}) do
        lines[#lines + 1] = line
    end
    if model then
        local unit = tostring(model.unit)
        local target = type(model.target) == "table" and model.target.label or nil
        local fight = type(model.state) == "table" and type(model.state.target) == "table" and model.state.target.fight or nil
        if target or fight then
            lines[#lines + 1] = "Target: " .. tostring(target or "?") .. (fight and (", a fight of " .. Feedback.Number(fight) .. " sec") or "")
                .. (fight and model.target.fightFrom == "kills" and " (your kills)" or "")
        end
        local needs = {}
        for _, need in ipairs(type(view.needs) == "table" and view.needs or {}) do
            needs[#needs + 1] = tostring(ns.Loadout.NEED_NAMES[need.kind] or need.kind) .. " " .. Feedback.Number(need.want)
                .. " (has " .. Feedback.Number(need.have) .. ")"
        end
        if #needs > 0 then
            lines[#lines + 1] = "Must reach: " .. table.concat(needs, ", ")
        end
        local said = "Sim: " .. Feedback.Number(model.set or 0) .. " " .. unit .. " with the picked set"
        if model.now and model.now ~= model.set then
            said = said .. ", " .. Feedback.Number(model.now) .. " as worn"
        end
        said = said .. "."
        if seen then
            said = said .. " Seen in game: " .. Feedback.Number(seen) .. " " .. unit .. "."
            if (model.set or 0) > 0 then
                local off = (model.set / seen - 1) * 100
                said = said .. string.format(" The sim is %s by %d%%.", off >= 0 and "high" or "low", math.floor(math.abs(off) + 0.5))
            end
        else
            said = said .. " Seen in game: not said."
        end
        lines[#lines + 1] = said
    elseif type(view.tank) == "table" then
        -- a tank's set: effective health by the attack table (nothing a meter shows to hold against it)
        local tank = view.tank
        local target = type(tank.target) == "table" and tank.target or {}
        lines[#lines + 1] = "Target: " .. tostring(target.label or "?") .. (target.hits and (", marked " .. target.hits) or "")
        local said = "Sim: " .. Feedback.Number(tank.set or 0) .. " " .. tostring(tank.unit) .. " with the picked set"
        if tank.now and tank.now ~= tank.set then
            said = said .. ", " .. Feedback.Number(tank.now) .. " as worn"
        end
        lines[#lines + 1] = said .. "." .. (seen and (" Seen in game: " .. Feedback.Number(seen) .. ".") or "")
    else
        lines[#lines + 1] = "Sim: no number for this role (" .. tostring(view.noModel or "it is weighed, not modelled") .. ")."
            .. (seen and (" Seen in game: " .. Feedback.Number(seen) .. ".") or "")
    end
    if note then
        lines[#lines + 1] = "Note: " .. note
    end
    return lines
end

-- The whole report: the text, and the keys of the sections that did not fit (nil when all did). Nil and
-- why when there is no set to report on. `whole`: leave nothing out, whatever the length.
function Feedback.Text(view, seen, note, whole)
    if type(view) ~= "table" or not view.ready then
        return nil, type(view) == "table" and view.why or "No set has been worked out yet."
    end
    seen, note = Feedback.Seen(seen), Feedback.Note(note)
    local head = table.concat(Feedback.Summary(view, seen, note), "\n") .. "\n"
    local block, cut = Feedback.TAG, {}
    for index, section in ipairs(Feedback.Details(view, seen)) do
        local more = "!" .. section[1] .. "=" .. section[2]
        -- the head always goes; room is kept for the list of what was cut
        if whole or index == 1 or #head + #block + #more + 40 <= Feedback.LIMIT then
            block = block .. more
        else
            cut[#cut + 1] = section[1]
        end
    end
    if #cut > 0 then
        block = block .. "!cut=" .. table.concat(cut, ",")
    end
    return head .. block, #cut > 0 and cut or nil
end

------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------
local WIDTH, HEIGHT, PAD = 460, 330, 14
local frame
local w = {}
Feedback.widgets = w
Feedback.stats = { opened = 0, made = 0 }

local function current()
    local view = ns.Window and ns.Window.view
    if type(view) ~= "table" or not view.ready then
        view = ns.Loadout.Compute()
    end
    return view
end

function Feedback.Refresh()
    if not frame then
        return
    end
    local view = current()
    local text, cut = Feedback.Text(view, w.seen:GetText(), w.note:GetText(), Feedback.whole)
    Feedback.text = text or ("Nothing to report yet: " .. tostring(cut))
    w.text:SetText(Feedback.text)
    w.unit:SetText(type(view) == "table" and type(view.model) == "table" and tostring(view.model.unit) or "")
    local length = #Feedback.text
    if not text then
        w.status:SetText("")
    elseif length > 2000 then
        w.status:SetText(length .. " characters: Discord will offer to send it as a file - say yes.")
    elseif cut then
        w.status:SetText(length .. " characters, fits one message. Left out to fit: " .. #cut .. " sections ('/ll report whole' for all).")
    else
        w.status:SetText(length .. " characters, fits one Discord message.")
    end
    Feedback.stats.made = Feedback.stats.made + 1
end

local function label(parent, words, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    text:SetJustifyH("LEFT")
    text:SetText(words)
    return text
end

local function typed(box)
    ns.SafeCall(Feedback.Refresh)
end

local function build()
    frame = CreateFrame("Frame", "LoadoutLabForeverReport", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        frame:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
        frame:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
    end
    w.title = label(frame, "Is the sim off? Tell me.", "GameFontNormal")
    w.title:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -PAD)
    w.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    w.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

    w.seenLabel = label(frame, "What you saw in game:")
    w.seenLabel:SetPoint("TOPLEFT", w.title, "BOTTOMLEFT", 0, -14)
    w.seen = CreateFrame("EditBox", "LoadoutLabForeverReportSeen", frame, "InputBoxTemplate")
    w.seen:SetSize(70, 18)
    w.seen:SetPoint("LEFT", w.seenLabel, "RIGHT", 10, 0)
    w.seen:SetAutoFocus(false)
    w.seen:SetMaxLetters(9)
    w.unit = label(frame, "")
    w.unit:SetPoint("LEFT", w.seen, "RIGHT", 6, 0)

    w.noteLabel = label(frame, "Note (the fight, how long, what felt wrong):")
    w.noteLabel:SetPoint("TOPLEFT", w.seenLabel, "BOTTOMLEFT", 0, -12)
    w.note = CreateFrame("EditBox", "LoadoutLabForeverReportNote", frame, "InputBoxTemplate")
    w.note:SetSize(WIDTH - 2 * PAD - 6, 18)
    w.note:SetPoint("TOPLEFT", w.noteLabel, "BOTTOMLEFT", 4, -4)
    w.note:SetAutoFocus(false)
    w.note:SetMaxLetters(Feedback.NOTE_MOST)
    for _, box in ipairs({ w.seen, w.note }) do
        box:SetScript("OnTextChanged", typed)
        box:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
        end)
    end

    w.how = label(frame, "Click the text, press Ctrl+C, and paste it in " .. Feedback.WHERE .. ". No name or realm is in it.")
    w.how:SetPoint("TOPLEFT", w.note, "BOTTOMLEFT", -4, -12)
    w.how:SetWidth(WIDTH - 2 * PAD)

    -- the text to copy: a box that keeps its own words whatever is typed into it, in a pane that clips it
    w.pane = CreateFrame("ScrollFrame", "LoadoutLabForeverReportPane", frame)
    w.pane:SetPoint("TOPLEFT", w.how, "BOTTOMLEFT", 0, -8)
    w.pane:SetSize(WIDTH - 2 * PAD, 130)
    w.text = CreateFrame("EditBox", "LoadoutLabForeverReportText", w.pane)
    w.text:SetMultiLine(true)
    w.text:SetAutoFocus(false)
    w.text:SetFontObject("GameFontHighlightSmall")
    w.text:SetWidth(WIDTH - 2 * PAD)
    w.text:SetMaxLetters(0)
    w.pane:SetScrollChild(w.text)
    w.pane:EnableMouseWheel(true)
    w.pane:SetScript("OnMouseWheel", function(self, delta)
        ns.SafeCall(function()
            local at = (ns.Number(self.GetVerticalScroll, self) or 0) - (ns.ReadableNumber(delta) or 0) * 30
            local most = ns.Number(self.GetVerticalScrollRange, self) or 0
            self:SetVerticalScroll(math.max(0, math.min(most, at)))
        end)
    end)
    w.text:SetScript("OnTextChanged", function(self, byUser)
        if byUser then
            ns.SafeCall(function()
                self:SetText(Feedback.text or "")
                self:HighlightText()
            end)
        end
    end)
    w.text:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)
    w.text:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    w.status = label(frame, "", "GameFontDisableSmall")
    w.status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, PAD + 4)
    w.status:SetWidth(WIDTH - 2 * PAD - 110)
    w.select = CreateFrame("Button", "LoadoutLabForeverReportSelect", frame, "UIPanelButtonTemplate")
    w.select:SetSize(100, 22)
    w.select:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, PAD)
    w.select:SetText("Select all")
    w.select:SetScript("OnClick", function()
        ns.SafeCall(function()
            w.text:SetFocus()
            w.text:HighlightText()
        end)
    end)
    frame:Hide()
end

-- Opens the window; `seen` and `note` fill its boxes; `whole`: nothing is left out to fit a message.
function Feedback.Open(seen, note, whole)
    if not frame then
        build()
    end
    Feedback.whole = whole == true
    if seen ~= nil then
        w.seen:SetText(tostring(seen))
    elseif w.seen:GetText() == nil then
        w.seen:SetText("")
    end
    if note ~= nil then
        w.note:SetText(tostring(note))
    elseif w.note:GetText() == nil then
        w.note:SetText("")
    end
    frame:Show()
    Feedback.stats.opened = Feedback.stats.opened + 1
    Feedback.Refresh()
end

function Feedback.IsShown()
    return frame ~= nil and frame:IsShown() == true
end

ns:RegisterCommand("report", "[<the number you saw>] [<a note>] | whole: the sim is off - text to copy and send", function(rest)
    rest = type(rest) == "string" and rest or ""
    local whole = false
    if string.match(rest, "^%s*whole%f[%A]") then
        whole, rest = true, (string.gsub(rest, "^%s*whole", ""))
    end
    local seen, note = string.match(rest, "^%s*([%d][%d,%.]*)%s*(.*)$")
    if not seen then
        note = string.match(rest, "^%s*(.-)%s*$")
    end
    Feedback.Open(seen, note ~= "" and note or nil, whole)
end)
