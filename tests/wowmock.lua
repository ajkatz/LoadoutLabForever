-- A small stand-in for the WoW: Forever client, for the scenario tests (tests/run.lua).
--
-- What it is strict about, because the game is:
--   * a secret value: any arithmetic, comparison or concatenation on one is counted as a violation
--     (in the game it is a blocked action with a dialog, pcall or not);
--   * the game's Lua is 5.1: the addon's files are loaded in an environment without table.unpack,
--     table.pack, utf8, math.tointeger;
--   * gear moves the way the game moves it: a piece picked up from a bag and dropped on a slot it does
--     not fit stays on the cursor; nothing moves in a fight.
local Mock = {}

Mock.realPrint = print
Mock.errors, Mock.violations, Mock.printed, Mock.blocked = {}, {}, {}, {}

local ADDON = "LoadoutLabForever"
local FILES = { "Core", "Job", "Talents", "Rates", "Items", "Worth", "Model", "Spells", "Built", "Pet", "Pool", "Place", "Search", "Loadout", "Equip", "Window", "Upgrades", "Consumes", "WorldBuffs", "Enchants", "Prices", "Spend", "UpgradeList", "Rotation", "Logs", "Feedback", "Diagnostics" }

local state, frames, registered

------------------------------------------------------------------------
-- Secrets
------------------------------------------------------------------------
local function violation(what)
    return function()
        Mock.violations[#Mock.violations + 1] = what .. " on a secret value"
        error("secret " .. what, 2)
    end
end
local secretMeta = {
    __add = violation("arithmetic"), __sub = violation("arithmetic"), __mul = violation("arithmetic"),
    __div = violation("arithmetic"), __unm = violation("arithmetic"), __mod = violation("arithmetic"),
    __concat = violation("concatenation"), __lt = violation("comparison"), __le = violation("comparison"),
    __eq = violation("comparison"), __index = violation("indexing"), __call = violation("a call"),
    __tostring = function() return "<secret>" end,
}
function Mock.secret()
    return setmetatable({}, secretMeta)
end
local function isSecret(value)
    return type(value) == "table" and getmetatable(value) == secretMeta
end

function Mock.plain(text)
    text = tostring(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    return text
end

------------------------------------------------------------------------
-- Frames: every method exists; the ones the tests look at keep state
------------------------------------------------------------------------
local Methods = {}

function Methods:SetScript(name, fn) self.scripts[name] = fn end
function Methods:GetScript(name) return self.scripts[name] end
function Methods:RegisterEvent(event)
    if state.unknownEvents[event] then
        error("unknown event " .. event)
    end
    registered[event] = registered[event] or {}
    table.insert(registered[event], self)
end
function Methods:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Methods:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Methods:SetShown(on) if on then self:Show() else self:Hide() end end
function Methods:IsShown() return self.shown end
function Methods:IsVisible() return self.shown end
function Methods:SetText(text) self.text = text end
function Methods:GetText() return self.text end
function Methods:SetEnabled(on) self.enabled = on and true or false end
function Methods:IsEnabled() return self.enabled ~= false end
function Methods:SetPoint(point, to, toPoint, x, y)
    self.point = { point, x, y }
    self.anchor = { point, to, toPoint, x, y } -- (the last one set: what it hangs on)
end
function Methods:SetWidth(width) self.width = width end
function Methods:GetPoint() return (self.point or {})[1] or "CENTER", nil, nil, (self.point or {})[2] or 0, (self.point or {})[3] or 0 end
function Methods:Click(button)
    if self.enabled ~= false and self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end
end
function Methods:CreateFontString() return Mock.newFrame("FontString") end
function Methods:CreateTexture() return Mock.newFrame("Texture") end
function Methods:SetSize(width, height) self.width, self.height = width, height end
function Methods:SetTexture(texture) self.texture = texture end
function Methods:SetAlpha(alpha) self.alpha = alpha end
function Methods:SetGradient(orientation, from, to) self.gradient = { orientation, from, to } end
function Methods:CreateAnimationGroup() return Mock.newFrame("AnimationGroup") end
function Methods:CreateAnimation(kind) return Mock.newFrame(kind or "Animation") end
function Methods:Play() self.plays = (self.plays or 0) + 1 end
function Methods:SetDesaturated(on) self.desaturated = on and true or false end
function Methods:SetupMenu(generator) self.menuGenerator = generator end
function Methods:GenerateMenu() self.generated = (self.generated or 0) + 1 end
function Methods:IsMenuOpen() return self.menuOpen == true end -- (a test opens one: frame.menuOpen = true)
-- the tooltip
function Methods:SetOwner(owner) self.owner, self.lines = owner, {} end
function Methods:SetHyperlink(link) self.link = link end
function Methods:AddLine(text) self.lines[#self.lines + 1] = tostring(text) end
function Methods:AddDoubleLine(left, right) self.lines[#self.lines + 1] = tostring(left) .. " | " .. tostring(right) end

local frameMeta = {
    __index = function(_, key)
        if Methods[key] then
            return Methods[key]
        end
        if type(key) == "string" and key:match("^%u") then
            return function() end -- any other widget method: accepted, does nothing
        end
        return nil
    end,
}

function Mock.newFrame(kind, name, parent, template)
    local frame = setmetatable({ kind = kind, name = name, parent = parent, template = template, shown = true, scripts = {} }, frameMeta)
    frames[#frames + 1] = frame
    if name then
        _G[name] = frame
    end
    return frame
end

-- one frame of the game: every OnUpdate runs once
function Mock.frame()
    for _, frame in ipairs({ table.unpack(frames) }) do
        local update = frame.shown and frame.scripts.OnUpdate
        if update then
            update(frame, 0.016)
        end
    end
end

function Mock.fire(event, ...)
    for _, frame in ipairs(registered[event] or {}) do
        if frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

-- a dropdown's choices: { { text, selected = bool, pick = fn }, ... }
function Mock.menu(dropdown)
    local list = {}
    local root = {}
    function root:CreateRadio(text, isSelected, onSelect)
        list[#list + 1] = { text = text, selected = isSelected() and true or false, pick = onSelect }
    end
    -- a button with choices of its own is a branch: its radios are its `items`
    local function branchOf(into)
        return function(_, text, onClick)
            local entry = { text = text, pick = onClick, items = {} }
            into[#into + 1] = entry
            local branch = {}
            function branch:CreateRadio(name, isSelected, onSelect)
                entry.items[#entry.items + 1] = { text = name, selected = isSelected() and true or false, pick = onSelect }
            end
            function branch:CreateCheckbox(name, isSelected, onSelect)
                entry.items[#entry.items + 1] = { text = name, selected = isSelected() and true or false, pick = onSelect, checkbox = true }
            end
            branch.CreateButton = branchOf(entry.items) -- a branch of a branch
            return branch
        end
    end
    root.CreateButton = branchOf(list)
    function root:CreateTitle(text) list.title = text end -- (a menu's heading: kept beside its choices)
    function root:CreateDivider() end
    -- a tick: a choice that stands beside others (its `checkbox` says so)
    function root:CreateCheckbox(text, isSelected, onSelect)
        list[#list + 1] = { text = text, selected = isSelected() and true or false, pick = onSelect, checkbox = true }
    end
    dropdown.menuGenerator(dropdown, root)
    return list
end

------------------------------------------------------------------------
-- Items
------------------------------------------------------------------------
function Mock.link(id, enchant)
    local item = state.items[id]
    return "|cffffffff|Hitem:" .. id .. ":" .. (enchant or "") .. "::::::::60:::::|h[" .. (item and item.name or "?") .. "]|h|r"
end

-- state.variants = { ["<item id>:<bonus id>"] = <the id of the item that link stands for> }: a random
-- enchantment is a bonus id on the item's link ("item:10097::::::::60::::1:12719")
local function idOf(info)
    if type(info) == "number" then
        return info
    end
    if type(info) ~= "string" then
        return nil
    end
    local id = tonumber(info:match("item:(%d+)"))
    local bonus = info:match("item:%d+::::::::%d*::::1:(%d+)")
    return id and bonus and state.variants and state.variants[id .. ":" .. bonus] or id
end

local function tooltipOf(link)
    local id = idOf(link)
    local item = id and state.items[id]
    if not item then
        return nil
    end
    local lines = { { leftText = item.name, leftColor = { r = 1, g = 1, b = 1 } } }
    for _, line in ipairs(item.lines or {}) do
        if type(line) == "string" then
            lines[#lines + 1] = { leftText = line, leftColor = { r = 0, g = 1, b = 0 }, type = 0 }
        else
            lines[#lines + 1] = {
                leftText = line.left, rightText = line.right, type = line.type or 0,
                leftColor = line.red and { r = 1, g = 0.125, b = 0.125 } or { r = 1, g = 1, b = 1 },
                rightColor = line.rightRed and { r = 1, g = 0.125, b = 0.125 } or { r = 1, g = 1, b = 1 },
            }
        end
    end
    local enchant = type(link) == "string" and tonumber(link:match("item:%d+:(%d+)"))
    if enchant and state.enchants[enchant] then
        lines[#lines + 1] = { leftText = state.enchants[enchant], leftColor = { r = 0, g = 1, b = 0 }, type = 15 }
    end
    return { lines = lines }
end

-- can a piece go on that slot?
local FITS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
    INVTYPE_AMMO = { 0 },
}
local function fits(link, slot)
    local item = state.items[idOf(link)]
    for _, allowed in ipairs(item and FITS[item.equip] or {}) do
        if allowed == slot then
            if slot == 17 and item.equip == "INVTYPE_WEAPON" and not state.dualWield then
                return false
            end
            return true
        end
    end
    return false
end

local function freeBagSlot()
    for bag = 0, 4 do
        for slot = 1, state.bagSize[bag] or 0 do
            if not (state.bags[bag] and state.bags[bag][slot]) then
                return bag, slot
            end
        end
    end
    return nil
end

local function gearEvents()
    Mock.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
    Mock.fire("BAG_UPDATE_DELAYED")
end

local function refuse(fn)
    Mock.blocked[#Mock.blocked + 1] = fn
    Mock.fire("ADDON_ACTION_BLOCKED", ADDON, fn)
end

-- wear a piece / put one in a bag, for a scenario's set-up
function Mock.wear(slot, id, enchant)
    state.worn[slot] = { link = Mock.link(id, enchant) }
end
function Mock.carry(bag, slot, id, options)
    options = options or {}
    state.bags[bag] = state.bags[bag] or {}
    local link = Mock.link(id, options.enchant)
    if options.bonus then
        -- a piece of a random enchantment: the suffix is a bonus id on its link
        link = "|cff1eff00|Hitem:" .. id .. "::::::::60::::1:" .. options.bonus .. ":|h[" .. (state.items[id] and state.items[id].name or "?") .. "]|h|r"
    end
    state.bags[bag][slot] = { link = link, bound = options.bound ~= false, count = options.count }
    state.bagSize[bag] = math.max(state.bagSize[bag] or 0, slot)
end
-- the game's answer about an item it was asked about arrives
function Mock.answer(id)
    state.items[id].unknown = nil
    Mock.fire("GET_ITEM_INFO_RECEIVED", id, true)
end
-- hang a quiver (or any bag) in a bag's place: bag 1-4
function Mock.hang(bag, id)
    state.worn[30 + bag] = { link = Mock.link(id) }
end
function Mock.wornId(slot)
    return state.worn[slot] and idOf(state.worn[slot].link) or nil
end
function Mock.bagId(bag, slot)
    local entry = state.bags[bag] and state.bags[bag][slot]
    return entry and idOf(entry.link) or nil
end

------------------------------------------------------------------------
-- The client
------------------------------------------------------------------------
local function sheet(value)
    if state.secretSheet then
        return Mock.secret()
    end
    return value
end

local function installGlobals()
    local G = _G
    G.issecretvalue = isSecret
    G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[i] = tostring((select(i, ...)))
        end
        Mock.printed[#Mock.printed + 1] = table.concat(parts, " ")
    end
    G.geterrorhandler = function()
        return function(err)
            Mock.errors[#Mock.errors + 1] = err
        end
    end
    G.GetTime = function() return state.now end
    G.time, G.date = os.time, os.date
    G.GetBuildInfo = function() return "1.60.1", "71309" end
    G.C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
    G.SlashCmdList = {}
    G.UISpecialFrames = {}
    G.BackdropTemplateMixin = {}
    G.ITEM_QUALITY_COLORS = { [0] = { hex = "|cff9d9d9d" }, { hex = "|cffffffff" }, { hex = "|cff1eff00" }, { hex = "|cff0070dd" }, { hex = "|cffa335ee" } }
    G.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    G.Enum = {
        TooltipDataLineType = { ItemEnchantmentPermanent = 15 },
        PlayerInteractionType = { Banker = 8 },
        BankType = { Character = 0, Account = 2 },
    }
    G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    G.CreateFrame = function(kind, name, parent, template)
        if kind == "DropdownButton" and state.noDropdown then
            error("Unknown frame type: DropdownButton")
        end
        return Mock.newFrame(kind, name, parent, template)
    end
    G.UIParent = Mock.newFrame("Frame", "UIParent")
    G.GameTooltip = Mock.newFrame("GameTooltip", "GameTooltip")
    G.GameTooltip.shown = false

    -- who you are
    G.UnitFullName = function() return state.name, state.surname end
    G.UnitName = function(unit)
        if unit == "pet" then
            return state.pet and state.pet.name or nil
        end
        return state.name
    end
    G.GetNormalizedRealmName = function() return state.realm end
    G.GetRealmName = function() return state.realm end
    G.UnitClass = function() return state.class:sub(1, 1) .. state.class:sub(2):lower(), state.class end
    G.UnitLevel = function(unit)
        if unit == "pet" then
            return state.pet and (state.pet.level or state.level) or nil
        end
        return state.level
    end
    G.UnitFactionGroup = function() return state.faction or "Alliance" end
    -- the professions book: state.professions = { "Leatherworking", ... } (nil: a client without the calls)
    G.GetProfessions = function()
        if not state.professions then
            return nil
        elseif state.secretProfessions then
            return Mock.secret(), Mock.secret()
        end
        local slots = {}
        for index in ipairs(state.professions) do
            slots[index] = index + 4
        end
        return slots[1], slots[2], nil, slots[3], slots[4], slots[5]
    end
    G.GetProfessionInfo = function(slot)
        return state.professions[slot - 4], 134400, 150, 300
    end
    G.UnitRace = function() return state.race or "Orc", state.raceFile or "Orc" end
    G.GetLocale = function() return "enUS" end
    G.InCombatLockdown = function() return state.combat end

    -- the character sheet: straight lines, a rate a point
    local order = { "str", "agi", "sta", "int", "spi" }
    G.UnitStat = function(_, index)
        local value = state.stats[order[index]]
        return sheet(value), sheet(value), 0, 0
    end
    G.UnitHPPerStamina = function() return sheet(state.sheet.hpPerSta) end
    G.GetSpellCritChanceFromStat = function(index, value)
        return sheet(index == 4 and value * state.sheet.spellCritPerInt / 100 or 0)
    end
    G.GetCritChanceFromStat = function(index, value)
        return sheet(index == 2 and value * state.sheet.critPerAgi / 100 or 0)
    end
    G.GetAttackPowerForStat = function(index, value)
        local each = (index == 1 and state.sheet.apPerStr) or (index == 2 and state.sheet.apPerAgi) or (index == 4 and state.sheet.apPerInt) or 0
        return sheet(value * each)
    end
    G.GetRangedAttackPowerForStat = function(index, value)
        return sheet(index == 2 and value * state.sheet.rapPerAgi or 0)
    end
    G.GetDodgeChanceFromAttribute = function() return sheet(state.stats.agi * state.sheet.dodgePerAgi / 100) end
    G.GetCombatRatingBonusForCombatRatingValue = function(_, value) return sheet(value * state.sheet.percentPerRating) end
    G.GetManaRegenFromSpirit = function()
        local idle = state.stats.spi * state.sheet.regenPerSpirit
        return sheet(idle), sheet(idle * state.sheet.castingShare)
    end
    -- hit over the base: talents' and the worn gear's, as the sheet adds it up
    G.GetCombatRatingBonus = function() return sheet(0) end
    G.GetHitModifier = function() return sheet(state.sheet.hit.melee) end
    G.GetSpellHitModifier = function() return sheet(state.sheet.hit.spell) end
    G.GetInventorySlotInfo = function(token)
        local bag = string.match(token, "^BAG(%d)SLOT$") -- a bag's place: its own inventory id
        if token == "AMMOSLOT" then
            return state.ammoSlotId or 0, "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. token
        end
        return bag and 31 + tonumber(bag) or 1, "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. token
    end
    -- the swing; with state.model, the off hand and the damage's own factor as well (UnitDamage's seven)
    -- your pet: state.pet = { name, family, level, damage = { low, high }, speed, ap, spells = { { id, name, text, ... } } }
    G.UnitExists = function(unit) return unit == "pet" and state.pet ~= nil or false end
    G.UnitCreatureFamily = function(unit) return unit == "pet" and state.pet and state.pet.family or nil end
    G.UnitDamage = function(unit)
        if unit == "pet" then
            local pet = state.pet
            return pet and sheet(pet.damage[1]) or nil, pet and sheet(pet.damage[2]) or nil
        end
        local m = state.model
        local off = m and m.off
        return sheet(state.sheet.swing[1]), sheet(state.sheet.swing[2]), off and sheet(off[1]) or nil, off and sheet(off[2]) or nil,
            0, 0, m and (m.mod or 1) or nil
    end
    G.UnitAttackSpeed = function(unit)
        if unit == "pet" then
            return state.pet and sheet(state.pet.speed) or nil
        end
        local off = state.model and state.model.off
        return sheet(state.sheet.swing[3]), off and sheet(off[3]) or nil
    end
    -- the model's numbers (state.model = { ap, crit, haste, ... }; without it the client tells none)
    local function told(field, ...)
        local m = state.model
        if not m or m[field] == nil then
            return nil
        end
        return sheet(m[field]), ...
    end
    G.UnitAttackPower = function(unit)
        if unit == "pet" then
            return state.pet and sheet(state.pet.ap or 0) or nil, 0, 0
        end
        return told("ap", 0, 0)
    end
    G.GetCritChance = function() return told("crit") end
    G.GetMeleeHaste = function() return told("haste") end
    G.UnitSpellHaste = function() return told("spellHaste") end
    -- the group finder's activities: state.finder = { [activity id] = info table }, state.instances = { [map id] = name }
    G.C_LFGList = {
        GetAvailableCategories = function() return state.finder and { 2 } or {} end,
        GetAvailableActivities = function(category)
            local ids = {}
            for id in pairs(category == 2 and state.finder or {}) do
                ids[#ids + 1] = id
            end
            table.sort(ids)
            return ids
        end,
        GetActivityInfoTable = function(id) return state.finder and state.finder[id] or nil end,
    }
    G.GetRealZoneText = function(map) return state.instances and state.instances[map] or nil end
    G.UnitRangedAttackPower = function() return told("rap", 0, 0) end
    G.GetRangedCritChance = function() return told("rangedCrit") end
    G.GetRangedHaste = function() return told("rangedHaste") end
    G.GetSpellBonusDamage = function() return told("spellPower") end
    G.GetSpellBonusHealing = function() return told("healing") end
    G.GetSpellCritChance = function() return told("spellCrit") end
    G.UnitPowerMax = function() return told("manaMax") end
    G.UnitHealthMax = function() return told("health") end
    -- what stands between you and a hit (state.model.dodge and so on: nil = this client does not say)
    G.GetDodgeChance = function() return told("dodge") end
    G.GetParryChance = function() return told("parry") end
    G.GetBlockChance = function() return told("block") end
    G.GetShieldBlock = function() return told("blockValue") end
    G.UnitDefense = function(unit)
        if unit ~= "player" then
            return nil
        end
        return told("defense", 0)
    end
    G.UnitArmor = function(unit)
        local m = state.model
        if unit ~= "player" or not m or not m.armor then
            return nil
        end
        return sheet(m.armor), sheet(m.armor)
    end
    G.GetManaRegen = function()
        local m = state.model
        if not m or not m.regenCasting then
            return nil
        end
        return sheet(m.regen or m.regenCasting), sheet(m.regenCasting)
    end
    G.UnitPowerType = function() return state.model and (state.model.powerType or 0) or nil end
    -- the spellbook (state.spells = { { id, name, text, cast, cooldown, cost, powerType, passive, lines }, ... })
    local function spellOf(id)
        for _, spell in ipairs(state.spells or {}) do
            if spell.id == id then
                return spell
            end
        end
        for _, spell in ipairs(state.pet and state.pet.spells or {}) do
            if spell.id == id then
                return spell
            end
        end
        -- spells the client knows by their id that the spellbook does not list (a spell's lower ranks)
        for _, spell in ipairs(state.rankSpells or {}) do
            if spell.id == id then
                return spell
            end
        end
        -- spells of ANOTHER class the client knows by their id (a built character: Built.lua)
        for _, spell in ipairs(state.idSpells or {}) do
            if spell.id == id then
                return spell
            end
        end
    end
    -- the buffs on you (state.auras = { "Well Fed", ... })
    G.C_UnitAuras = {
        GetAuraDataByIndex = function(unit, index)
            local name = unit == "player" and (state.auras or {})[index] or nil
            return name and { name = name } or nil
        end,
    }
    G.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return state.spells and 1 or 0 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #(state.spells or {}) } end,
        HasPetSpells = function() return state.pet and #(state.pet.spells or {}) or nil end,
        GetSpellBookItemInfo = function(slot, bank)
            if bank == 1 then
                local spell = state.pet and (state.pet.spells or {})[slot]
                return spell and { itemType = 1, spellID = spell.id, name = spell.name, isPassive = spell.passive or false } or nil
            end
            local spell = (state.spells or {})[slot]
            return spell and { itemType = 1, spellID = spell.id, name = spell.name, isPassive = spell.passive or false, isOffSpec = false } or nil
        end,
    }
    G.C_Spell = {
        GetSpellDescription = function(id)
            local spell = spellOf(id)
            state.spellReads = (state.spellReads or 0) + 1
            return spell and (spell.unloaded and "" or spell.text) or nil
        end,
        GetSpellInfo = function(id)
            local spell = spellOf(id)
            return spell and { name = spell.name, castTime = (spell.cast or 0) * 1000 } or nil
        end,
        GetSpellPowerCost = function(id)
            local spell = spellOf(id)
            if state.costsUntold then
                -- a free-cast state (a battleground's Preparation, say): the client says every spell costs nothing
                return spell and { { type = spell.powerType or 0, cost = 0 } } or {}
            end
            return spell and spell.cost and { { type = spell.powerType or 0, cost = spell.cost } } or {}
        end,
    }
    G.UnitRangedDamage = function() return sheet(state.sheet.shot[3]), sheet(state.sheet.shot[1]), sheet(state.sheet.shot[2]) end
    if state.canDualWield ~= nil then
        G.CanDualWield = function() return state.canDualWield end
    else
        G.CanDualWield = nil
    end

    -- items
    G.C_Item = {
        GetItemInfo = function(info)
            local id = idOf(info)
            local item = id and state.items[id]
            if not item or item.unknown then
                if item then
                    state.infoAsks = (state.infoAsks or 0) + 1 -- asking is what makes the game fetch it
                end
                return nil
            end
            return item.name, Mock.link(id), item.quality or 2, item.level or 50, item.minLevel or 0, "Armor", "Misc", 1,
                item.equip, 134400, 100, item.classID or 4, item.subclassID or 0, item.bind or 1
        end,
        IsItemDataCachedByID = function(id)
            return state.items[id] ~= nil and not state.items[id].unknown
        end,
        -- how many of an item: the bags, and with the second argument the bank as well - which the game
        -- knows only while the bank is open (state.bankCountsAlways: a client that always knows)
        GetItemCount = function(info, withBank)
            local id, count = idOf(info), 0
            for bag, slots in pairs(state.bags) do
                if bag <= 5 or (withBank and (state.bankShown or state.bankCountsAlways)) then
                    for _, entry in pairs(slots) do
                        if idOf(entry.link) == id then
                            count = count + (entry.count or 1)
                        end
                    end
                end
            end
            return count
        end,
        GetItemInfoInstant = function(info)
            local id = idOf(info)
            local item = id and state.items[id]
            if not item then
                return nil
            end
            if item.noSubclass then -- a client that does not tell the subclass
                return id, "Armor", item.subType or "Misc", item.equip or "", 134400, item.classID or 4
            end
            return id, "Armor", item.subType or "Misc", item.equip or "", 134400, item.classID or 4, item.subclassID or 0
        end,
        GetItemStats = function(link)
            local item = state.items[idOf(link)]
            if not item or item.noStats then
                return nil
            end
            local copy = {}
            for key, value in pairs(item.stats or {}) do
                copy[key] = value
            end
            return copy
        end,
    }
    G.C_Container = {
        GetContainerNumSlots = function(bag) return state.bagSize[bag] or 0 end,
        ContainerIDToInventoryID = function(bag) return not state.noBagIds and 30 + bag or nil end,
        GetContainerNumFreeSlots = function(bag)
            local free = 0
            for slot = 1, state.bagSize[bag] or 0 do
                if not (state.bags[bag] and state.bags[bag][slot]) then
                    free = free + 1
                end
            end
            return free
        end,
        GetContainerItemLink = function(bag, slot)
            local entry = state.bags[bag] and state.bags[bag][slot]
            return entry and entry.link or nil
        end,
        GetContainerItemInfo = function(bag, slot)
            local entry = state.bags[bag] and state.bags[bag][slot]
            return entry and { hyperlink = entry.link, isBound = entry.bound, itemID = idOf(entry.link), stackCount = entry.count or 1 } or nil
        end,
        PickupContainerItem = function(bag, slot)
            if state.combat then
                return refuse("PickupContainerItem")
            end
            local entry = state.bags[bag] and state.bags[bag][slot]
            if not state.cursor and entry then
                state.cursor = { from = "bag", bag = bag, slot = slot, link = entry.link }
            end
        end,
    }
    G.C_TooltipInfo = {
        GetBagItem = function(bag, slot)
            local entry = state.bags[bag] and state.bags[bag][slot]
            state.tooltipReads = state.tooltipReads + 1
            return entry and tooltipOf(entry.link) or nil
        end,
        GetInventoryItem = function(_, slot)
            state.tooltipReads = state.tooltipReads + 1
            if slot == (state.ammoSlotId or 0) and type(state.ammoSilent) == "table" and state.ammoSilent.tip then
                return nil
            end
            local shown = state.worn[slot] and tooltipOf(state.worn[slot].link) or nil
            if shown then
                shown.id, shown.hyperlink = idOf(state.worn[slot].link), state.worn[slot].link
            end
            return shown
        end,
        GetHyperlink = function(link)
            state.tooltipReads = state.tooltipReads + 1
            return tooltipOf(link)
        end,
        GetSpellByID = function(id)
            local every = {}
            for _, spell in ipairs(state.spells or {}) do
                every[#every + 1] = spell
            end
            for _, spell in ipairs(state.pet and state.pet.spells or {}) do
                every[#every + 1] = spell
            end
            for _, spell in ipairs(state.idSpells or {}) do
                every[#every + 1] = spell
            end
            for _, spell in ipairs(every) do
                if spell.id == id then
                    local lines = { { leftText = spell.name } }
                    lines[#lines + 1] = { leftText = (spell.cast or 0) > 0 and (spell.cast .. " sec cast") or "Instant",
                        rightText = spell.cooldown and (spell.cooldown .. " sec cooldown") or nil }
                    for _, extra in ipairs(spell.lines or {}) do
                        lines[#lines + 1] = { leftText = extra }
                    end
                    return { lines = lines }
                end
            end
        end,
    }
    -- the ammunition's slot (0) on a client that does not answer for it: state.ammoSilent = { link, id, tip }
    local function silent(slot, what)
        return slot == (state.ammoSlotId or 0) and type(state.ammoSilent) == "table" and state.ammoSilent[what]
    end
    G.GetInventoryItemLink = function(_, slot)
        if silent(slot, "link") then
            return nil
        end
        return state.worn[slot] and state.worn[slot].link or nil
    end
    G.GetInventoryItemID = function(_, slot)
        if silent(slot, "id") then
            return nil
        end
        return state.worn[slot] and idOf(state.worn[slot].link) or nil
    end
    G.GetInventoryItemCount = function(_, slot) return state.worn[slot] and 200 or 0 end
    G.UnitUsesAmmo = function() return true end
    G.GetCursorInfo = function()
        if state.cursor then
            return "item", idOf(state.cursor.link), state.cursor.link
        end
        return nil
    end
    G.ClearCursor = function() state.cursor = nil end
    if state.noPickup then
        G.PickupInventoryItem = nil
        G.C_Item.EquipItemByName = function(link, slot)
            -- the piece of that link in the bags goes on
            for bag = 0, 4 do
                for index = 1, state.bagSize[bag] or 0 do
                    local entry = state.bags[bag] and state.bags[bag][index]
                    if entry and entry.link == link and fits(link, slot) then
                        state.bags[bag][index], state.worn[slot] = state.worn[slot] and { link = state.worn[slot].link, bound = true } or nil, { link = link }
                        gearEvents()
                        return
                    end
                end
            end
        end
    else
        G.PickupInventoryItem = function(slot)
            if state.combat then
                return refuse("PickupInventoryItem")
            end
            local held = state.cursor
            if not held then
                if state.worn[slot] then
                    state.cursor = { from = "inv", slot = slot, link = state.worn[slot].link }
                end
                return
            end
            if not fits(held.link, slot) then
                return -- it does not go there: it stays on the cursor
            end
            -- state.refuse[slot] = { words, times = n | nil (always), drop = bool }: the game does not put the
            -- piece on, says why in red (UI_ERROR_MESSAGE), and (drop) lets go of it all the same
            local refusal = state.refuse and state.refuse[slot]
            if refusal then
                if refusal.times then
                    refusal.times = refusal.times - 1
                    if refusal.times <= 0 then
                        state.refuse[slot] = nil
                    end
                end
                Mock.fire("UI_ERROR_MESSAGE", 50, refusal.words)
                if refusal.drop then
                    state.cursor = nil
                end
                return
            end
            local was = state.worn[slot]
            if slot == 0 then
                -- ammunition: the slot shows the stack that stays in its bag
                state.worn[slot] = { link = held.link }
                state.cursor = nil
                state.equips = state.equips + 1
                gearEvents()
                return
            end
            if held.from == "bag" then
                local item = state.items[idOf(held.link)]
                if slot == 16 and item.equip == "INVTYPE_2HWEAPON" and state.worn[17] then
                    local bag, free = freeBagSlot()
                    if not bag then
                        return -- no room for the off hand
                    end
                    state.bags[bag][free] = { link = state.worn[17].link, bound = true }
                    state.worn[17] = nil
                end
                state.worn[slot] = { link = held.link }
                state.bags[held.bag][held.slot] = was and { link = was.link, bound = true } or nil
            else
                state.worn[slot], state.worn[held.slot] = { link = held.link }, was
            end
            state.cursor = nil
            state.equips = state.equips + 1
            gearEvents()
        end
    end

    -- the bank
    G.C_Bank = { FetchPurchasedBankTabIDs = function() return { 20 } end }

    -- talents
    local function configOf(node) return math.floor(node / 100) end
    G.C_ClassTalents = { GetActiveConfigID = function() return state.activeConfig end }
    -- state.tree (where a test sets one): a whole tree, bought or not - { nodes = { { id, max, group, texts =
    -- { rank 1, rank 2, ... }, spell = { id, name, passive } }, ... }, bought = { [config] = { [node] = rank } } }
    local function treeNode(id)
        for _, node in ipairs(state.tree and state.tree.nodes or {}) do
            if node.id == id then
                return node
            end
        end
    end
    G.IsPassiveSpell = function(spell)
        for _, node in ipairs(state.tree and state.tree.nodes or {}) do
            if node.spell and node.spell.id == spell then
                return node.spell.passive and true or false
            end
        end
        return nil
    end
    G.C_SpecializationInfo = {
        GetSpecializationInfo = function() return state.specID end,
        GetActiveSpecGroup = function() return state.activeSpec end,
        GetCombatConfigIDForSpecGroup = function(group) return state.specConfigs[group] end,
    }
    G.GetNumSpecGroups = function()
        local count = 0
        for _ in pairs(state.specConfigs) do count = count + 1 end
        return count
    end
    G.C_Traits = {
        GetConfigInfo = function(config)
            if state.tree then
                return state.tree.bought[config] and { treeIDs = { 10 } } or nil
            end
            return state.talents[config] and { treeIDs = { 10 } } or nil
        end,
        GetEntryInfo = function(_, entry)
            return treeNode(entry - 9000) and { definitionID = entry + 1000 } or nil
        end,
        GetDefinitionInfo = function(definition)
            local node = treeNode(definition - 10000)
            return node and { spellID = node.spell and node.spell.id or nil } or nil
        end,
        GetTreeNodes = function()
            local nodes = {}
            if state.tree then
                for _, node in ipairs(state.tree.nodes) do
                    nodes[#nodes + 1] = node.id
                end
                return nodes
            end
            for config, list in pairs(state.talents) do
                for index = 1, #list do
                    nodes[#nodes + 1] = config * 100 + index
                end
            end
            table.sort(nodes)
            return nodes
        end,
        GetNodeInfo = function(config, node)
            if state.tree then
                local held = treeNode(node)
                if not held then
                    return nil
                end
                -- (held.row, held.unlocks: the grid the client lays a tree out on - rows 600 apart from 2130,
                -- the trees in bands 4000 wide - and the arrows to the talents this one is a prerequisite of)
                local edges = {}
                for _, target in ipairs(held.unlocks or {}) do
                    edges[#edges + 1] = { targetNode = target, type = 2, visualStyle = 1 }
                end
                return { ranksPurchased = (state.tree.bought[config] or {})[node] or 0, maxRanks = held.max, entryIDs = { node + 9000 },
                    activeEntry = { entryID = node + 9000 }, groupIDs = { held.group }, type = 0,
                    posX = held.row and (1020 + 4000 * (held.group - 1)) or nil, posY = held.row and (2130 + 600 * (held.row - 1)) or nil,
                    visibleEdges = edges }
            end
            return { ranksPurchased = configOf(node) == config and 1 or 0, activeEntry = { entryID = node } }
        end,
        GetTraitDescription = function(entry, rank)
            if state.tree then
                local held = treeNode(entry - 9000)
                return held and held.texts[rank or 1] or nil
            end
            local list = state.talents[configOf(entry)]
            return list and list[entry % 100] or nil
        end,
        GetTreeCurrencyInfo = function()
            return state.tree and { { quantity = state.tree.unspent or 0, maxQuantity = 51 } } or nil
        end,
        GetGroupDisplayInfoByTreeID = function()
            return { { groupID = 1, displayName = state.trees[1] }, { groupID = 2, displayName = state.trees[2] }, { groupID = 3, displayName = state.trees[3] } }
        end,
        GetGroupCurrencyInfo = function(config)
            local points = state.specPoints[config] or { 0, 0, 0 }
            if state.tree then
                points = { 0, 0, 0 }
                for node, rank in pairs(state.tree.bought[config] or {}) do
                    local held = treeNode(node)
                    points[held.group] = points[held.group] + rank
                end
            end
            local out = {}
            for id = 1, 3 do
                out[id] = { traitNodeGroupID = id, currencyInfos = { { spent = points[id] } } }
            end
            return out
        end,
    }
    G.AKForeverBiomesAPI = state.biomes
end

------------------------------------------------------------------------
-- A fresh client
------------------------------------------------------------------------
function Mock.install(options)
    options = options or {}
    Mock.errors, Mock.violations, Mock.printed, Mock.blocked = {}, {}, {}, {}
    frames, registered = {}, {}
    state = {
        now = 100, name = "Purrdee", surname = "Bubson", realm = "ForeverPvE",
        class = options.class or "SHAMAN", level = options.level or 60, combat = false,
        stats = { str = 100, agi = 80, sta = 120, int = 150, spi = 90 },
        sheet = {
            hpPerSta = 10, spellCritPerInt = 0.02, critPerAgi = 0.05, apPerStr = 2, apPerAgi = 0, apPerInt = 0,
            rapPerAgi = 0, dodgePerAgi = 0.05, percentPerRating = 0.1, regenPerSpirit = 0.1, castingShare = 0,
            swing = { 100, 200, 2.5 }, shot = { 0, 0, 0 }, hit = { melee = 0, spell = 0 },
        },
        items = {}, enchants = {}, worn = {}, bags = { [0] = {} }, bagSize = { [0] = 16 },
        talents = { [1] = {} }, activeConfig = 1, activeSpec = 1, specConfigs = { [1] = 1 },
        specPoints = { [1] = { 0, 31, 20 } }, trees = { "Elemental", "Enhancement", "Restoration" },
        unknownEvents = {}, tooltipReads = 0, equips = 0,
        dualWield = options.dualWield or false, canDualWield = options.canDualWield,
        noDropdown = options.noDropdown, noPickup = options.noPickup, biomes = options.biomes,
        saved = options.saved,
    }
    Mock.state = state
    _G.LoadoutLabForeverDB = options.saved
    installGlobals()

    local ns = {}
    -- the game's Lua is 5.1: no table.unpack / table.pack / utf8 / math.tointeger for the addon
    local tableLib, mathLib = {}, {}
    for key, value in pairs(table) do
        if key ~= "unpack" and key ~= "pack" and key ~= "move" then tableLib[key] = value end
    end
    for key, value in pairs(math) do
        if key ~= "tointeger" and key ~= "type" then mathLib[key] = value end
    end
    -- THE GAME'S LUA IS 5.1: a coroutine cannot stop inside pcall, xpcall, table.sort's comparison or
    -- string.gsub's function ("attempt to yield across metamethod/C-call boundary"). This Lua can - so each
    -- of them counts how deep the coroutine that called it stands in one, and a job that stops there
    -- (Job.Breathe -> Job.onYield) is a violation: the scenario fails.
    local depth = setmetatable({}, { __mode = "k" })
    local function tracked(fn)
        return function(...)
            local co = coroutine.running()
            depth[co] = (depth[co] or 0) + 1
            local results = table.pack(fn(...))
            depth[co] = depth[co] - 1
            return table.unpack(results, 1, results.n)
        end
    end
    tableLib.sort = tracked(table.sort)
    local stringLib = {}
    for key, value in pairs(string) do
        stringLib[key] = value
    end
    stringLib.gsub = tracked(string.gsub)
    Mock.depth = function()
        return depth[coroutine.running()] or 0
    end
    local env = setmetatable({ table = tableLib, math = mathLib, string = stringLib, unpack = table.unpack, utf8 = false,
        pcall = tracked(pcall), xpcall = tracked(xpcall) }, { __index = _G, __newindex = _G })
    for _, file in ipairs(FILES) do
        local chunk, err = loadfile(file .. ".lua", "t", env)
        if not chunk then
            error(err)
        end
        chunk(ADDON, ns)
    end
    Mock.ns = ns
    ns.Job.onYield = function(job)
        if Mock.depth() > 0 then
            Mock.violations[#Mock.violations + 1] = "the job '" .. tostring(job.name) .. "' stopped inside a pcall, a sort or a gsub: the game's Lua 5.1 cannot"
        end
    end
    return ns, state
end

function Mock.login()
    Mock.fire("ADDON_LOADED", ADDON)
    Mock.fire("PLAYER_LOGIN")
end

function Mock.slash(message)
    _G.SlashCmdList["LOADOUTLABFOREVER"](message)
end

function Mock.combat(on)
    state.combat = on
    Mock.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

return Mock
