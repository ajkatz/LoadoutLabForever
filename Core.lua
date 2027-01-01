-- Loadout Lab Forever core: namespace, safe calls, event dispatch, message bus, saved variables, session
-- log and slash commands.
--
-- The mission of this addon family, built for the WoW: Forever game mode: minimalistic UI additions that
-- bring out the utility Blizzard's UI does not give - minimal in nature, no Lua errors, always smooth. So:
-- nothing runs on a timer of its own, every entry point goes through ns.SafeCall, and every error is kept
-- for /ll diag.
--
-- What this addon is for: Forever's gear is horizontal - many pieces of about the same level, each good
-- at something else, some of them better in one kind of place. Which of the pieces you own should be on
-- right now, for the job you are doing? This addon reads what you wear and carry, turns every stat into
-- what it gives THIS character (its level, its talents), weighs that for a role, and lists the best
-- piece per slot - with a button that puts them on.
--
-- House rules: it only READS the game (the sheet's numbers, the bags' contents, tooltips' lines) - and,
-- on your click, moves your own items onto your own character, out of combat. Nothing of Blizzard's is
-- re-parented, hidden, resized or scripted; no method of a Blizzard frame is hooked; what it draws are
-- frames of its own. Whatever the client hands over may be a secret value and is checked before it is
-- looked at: nothing is ever worked out from a secret.
local ADDON_NAME, ns = ...

ns.name = ADDON_NAME

local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = (getMetadata and getMetadata(ADDON_NAME, "Version")) or "dev"
if string.find(ns.version, "@", 1, true) then
    ns.version = "dev" -- a working copy: the packager has not replaced the @project-version@ token
end
ns.version = (string.gsub(ns.version, "^v", ""))

local PRINT_PREFIX = "|cff8fce8fLoadout Lab|r: "

function ns:Print(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end
    print(PRINT_PREFIX .. table.concat(parts, " "))
end

------------------------------------------------------------------------
-- Secret values. WoW: Forever runs the Midnight-era API, where some values handed to addons may be
-- held but not inspected: a value is asked whether it is secret BEFORE it is compared with anything.
------------------------------------------------------------------------
local issecret = type(issecretvalue) == "function" and issecretvalue or nil

function ns.IsSecret(value)
    if issecret then
        return issecret(value) and true or false
    end
    return false
end

function ns.AnySecret(...)
    for i = 1, select("#", ...) do
        if ns.IsSecret((select(i, ...))) then
            return true
        end
    end
    return false
end

-- The results of a getter as a list - or nil when the call failed or any result is secret.
function ns.Readable(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if not ok or ns.AnySecret(a, b, c, d, e, f) then
        return nil
    end
    return { a, b, c, d, e, f }
end

-- The first result of a getter, or nil when the call failed or that result is secret.
function ns.First(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn, ...)
    if not ok or ns.IsSecret(value) then
        return nil
    end
    return value
end

-- One number from the client, or nil: a call it lacks, an error, a secret, not a number.
function ns.Number(fn, ...)
    local value = ns.First(fn, ...)
    return type(value) == "number" and value or nil
end

-- A string the addon may look at: not nil, not empty, not a secret value.
function ns.ReadableString(value)
    if ns.IsSecret(value) or type(value) ~= "string" or value == "" then
        return nil
    end
    return value
end

-- A number the addon may look at.
function ns.ReadableNumber(value)
    if ns.IsSecret(value) or type(value) ~= "number" then
        return nil
    end
    return value
end

------------------------------------------------------------------------
-- Safe calls: every distinct error is kept for /ll diag.
------------------------------------------------------------------------
ns.errors = {}

local function onError(err)
    err = tostring(err)
    local seen = ns.errors[err]
    ns.errors[err] = (seen or 0) + 1
    if not seen then
        local handler = geterrorhandler and geterrorhandler()
        if handler then
            handler(err)
        end
    end
    return err
end

function ns.SafeCall(fn, ...)
    return xpcall(fn, onError, ...)
end

------------------------------------------------------------------------
-- Session log (ring buffer), saved with /ll diag
------------------------------------------------------------------------
local LOG_MAX = 60
ns.sessionLog = {}

function ns:Log(kind, data)
    local log = ns.sessionLog
    log[#log + 1] = {
        t = math.floor(GetTime() * 1000) / 1000,
        k = kind,
        d = data,
    }
    if #log > LOG_MAX then
        table.remove(log, 1)
    end
end

------------------------------------------------------------------------
-- Internal message bus
------------------------------------------------------------------------
local listeners = {}

function ns:Listen(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

-- WHAT THE GAME SAID, KEPT FOR THE REFRESH UNDER WAY (the user, 2026-12-31: "a deep pass on lag/choppiness").
-- A refresh is the set's sum, a sum for every other role's tab, and the redraw - and each asked the game
-- again for the sheet, every bag slot and every buff on you. ns.Kept hands a reading out again while a sum
-- or the redraw runs (ns.reading) and no message has told of a change since it was read (ns.news). Outside
-- a refresh whoever asks has the game asked: nothing old is ever handed to a command or a click.
local reads = { values = {} }
function ns.Renew()
    reads.news, reads.sheet, reads.bags, reads.values = ns.news, nil, nil, {}
end
-- the readings of the refresh under way (made empty when news came since)
function ns.Reads()
    if reads.news ~= ns.news then
        ns.Renew()
    end
    return reads
end
function ns.Kept(key, read)
    if not ns.reading then
        return read()
    end
    local now = ns.Reads()
    local value = now.values[key]
    if value == nil then
        value = read()
        now.values[key] = value
    else
        ns.keptReads = (ns.keptReads or 0) + 1
    end
    return value
end

function ns:Fire(message, ...)
    -- (a message is news: what was read of the game for the refresh under way is no longer handed out -
    -- Loadout.Sheet. Not the window saying it has drawn: that tells nothing of the game, and the tabs' sums
    -- that follow a draw are of the same refresh.)
    if message ~= "WINDOW_DRAWN" then
        ns.news = (ns.news or 0) + 1
    end
    local list = listeners[message]
    if not list then
        return
    end
    for i = 1, #list do
        ns.SafeCall(list[i], ...)
    end
end

------------------------------------------------------------------------
-- Game events: one frame, handlers per event, every handler in a SafeCall
------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local eventHandlers = {}
ns.unknownEvents = {}

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then
        return
    end
    for i = 1, #list do
        ns.SafeCall(list[i], event, ...)
    end
end)

function ns:On(event, fn)
    if not eventHandlers[event] then
        eventHandlers[event] = {}
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then
            ns.unknownEvents[event] = true
        end
    end
    table.insert(eventHandlers[event], fn)
end

-- "Interface action failed because of an AddOn": whoever is named, it is written down (every addon hears
-- the event for every addon). ns.lastAct says what this addon was doing, when it was doing anything.
ns.blockedActions = {}
for _, event in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    ns:On(event, function(_, addonName, functionName)
        local entry = {
            event = event,
            addon = ns.ReadableString(addonName) or "?",
            fn = ns.ReadableString(functionName) or "?",
            combat = type(InCombatLockdown) == "function" and InCombatLockdown() and true or false,
            doing = ns.lastAct,
        }
        entry.ours = entry.addon == ADDON_NAME
        if #ns.blockedActions < 20 then
            ns.blockedActions[#ns.blockedActions + 1] = entry
        end
        ns:Log("action_blocked", entry)
    end)
end

------------------------------------------------------------------------
-- Saved variables: ONE account-wide table, per-character data under db.chars["First Last - Realm"].
-- The account-wide part is bound at ADDON_LOADED, the character's profile at PLAYER_LOGIN, when the
-- client knows the character's name for sure (bindProfile). The same rules as the rest of the family.
------------------------------------------------------------------------
local function squeezeRealm(realm)
    return (string.gsub(realm, "[%s%-]", ""))
end

local readable = ns.ReadableString

local function realmName()
    local realm = GetNormalizedRealmName and readable(GetNormalizedRealmName())
    if not realm and GetRealmName then
        realm = readable(GetRealmName())
        realm = realm and squeezeRealm(realm)
    end
    return realm
end

-- The character's full name ("First Last") and the realm - each nil while the client does not give it.
-- WoW: Forever puts the SURNAME where other clients put the realm: UnitFullName("player") answers
-- "Purrdee", "Bubson", so whatever sits in the second slot and is not the realm is the surname.
local function characterName()
    local name, slot
    if UnitFullName then
        name, slot = UnitFullName("player")
    end
    name = readable(name) or (UnitName and readable((UnitName("player"))))
    if not name then
        return nil
    end
    local realm = realmName()
    slot = readable(slot)
    if slot and not (realm and squeezeRealm(slot) == realm) then
        name = name .. " " .. slot
    end
    return name, realm
end

-- The key of the character's profile: "First Last - Realm" while the client names a realm; without one,
-- the profile the name already has, and "First Last" for a name never seen. One name, one profile.
local function profileKey(chars, name, realm)
    if realm then
        return name .. " - " .. realm
    end
    if type(chars[name]) == "table" then
        return name
    end
    local found
    for key, profile in pairs(chars) do
        if type(profile) == "table" and string.match(key, "^(.-) %- ") == name and (not found or key < found) then
            found = key
        end
    end
    return found or name
end

-- Missing values in `target` are filled from `source`, down into nested tables.
local function fillGaps(target, source)
    for field, value in pairs(source) do
        local existing = target[field]
        if existing == nil then
            target[field] = value
        elseif type(existing) == "table" and type(value) == "table" then
            fillGaps(existing, value)
        end
    end
end

-- The other spellings the same character may be saved under (the same name under no realm or another).
local function olderSpellings(chars, key, name)
    local found = {}
    local same = {}
    for other in pairs(chars) do
        if other ~= key and (other == name or string.match(other, "^(.-) %- ") == name) then
            same[#same + 1] = other
        end
    end
    table.sort(same)
    for _, other in ipairs(same) do
        if type(chars[other]) == "table" then
            found[#found + 1] = other
        end
    end
    return found
end

local function bindProfile()
    local name, realm = characterName()
    local key = name and profileKey(ns.db.chars, name, realm)
    if not key then
        ns:Log("profile", { key = false, note = "the client did not give the character's name at login" })
        return
    end
    local chars = ns.db.chars
    local adopted = olderSpellings(chars, key, name)
    local cdb = chars[key]
    if type(cdb) ~= "table" then
        cdb = {}
        chars[key] = cdb
    end
    for _, old in ipairs(adopted) do
        fillGaps(cdb, chars[old])
        chars[old] = nil
    end
    if ns.cdb and ns.cdb ~= cdb then
        fillGaps(cdb, ns.cdb)
    end
    ns.characterKey, ns.cdb = key, cdb
    if #adopted > 0 or not realm then
        ns:Log("profile", { key = key, adopted = adopted, realm = realm or false })
    end
end

local function initDB()
    if type(LoadoutLabForeverDB) ~= "table" then
        LoadoutLabForeverDB = {}
        ns.savedStateSource = "none (first run, or the client did not load it)"
    else
        ns.savedStateSource = "client"
    end
    local db = LoadoutLabForeverDB
    db.schema = 1
    db.loads = (db.loads or 0) + 1
    db.chars = type(db.chars) == "table" and db.chars or {}
    db.options = type(db.options) == "table" and db.options or {}
    ns.db = db
    ns.cdb = {} -- a stand-in until bindProfile, at PLAYER_LOGIN
end

------------------------------------------------------------------------
-- WHO THE SET IS FOR. Yourself - or, while one is chosen, a built character (Built.lua: ns.as = { class,
-- race, level, side, ... }; ns.class and ns.cdb are then ITS class and settings). The level and the side
-- are asked here, never of the game directly.
------------------------------------------------------------------------
function ns.Level()
    if type(ns.as) == "table" then
        return ns.as.level
    end
    return ns.Number(_G.UnitLevel, "player")
end

-- "Alliance", "Horde" or nil
function ns.Faction()
    if type(ns.as) == "table" then
        return ns.as.side == 1 and "Alliance" or (ns.as.side == 2 and "Horde" or nil)
    end
    return ns.ReadableString(ns.First(_G.UnitFactionGroup, "player"))
end

------------------------------------------------------------------------
-- Slash commands: modules register their own sub-commands; '/ll' alone opens the window
------------------------------------------------------------------------
local commands, commandOrder = {}, {}

function ns:RegisterCommand(name, help, fn)
    commands[name] = { help = help, fn = fn }
    commandOrder[#commandOrder + 1] = name
end

local function help()
    ns:Print("v" .. ns.version .. " commands:")
    print("   |cffffd100/ll|r - the window: the best piece you own for every slot")
    for _, commandName in ipairs(commandOrder) do
        print("   |cffffd100/ll " .. commandName .. "|r - " .. commands[commandName].help)
    end
end
ns.Help = help

SLASH_LOADOUTLABFOREVER1 = "/ll"
SLASH_LOADOUTLABFOREVER2 = "/loadout"
SLASH_LOADOUTLABFOREVER3 = "/loadouts"
SLASH_LOADOUTLABFOREVER4 = "/loadoutlab"
SlashCmdList["LOADOUTLABFOREVER"] = function(message)
    local name, rest = string.match(message or "", "^%s*(%S*)%s*(.-)%s*$")
    local command = commands[string.lower(name or "")]
    if command then
        ns.SafeCall(command.fn, rest or "")
        return
    end
    if (name or "") == "" and ns.Toggle then
        ns.SafeCall(ns.Toggle)
        return
    end
    help()
end

ns:RegisterCommand("help", "this list", help)

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------
ns.inCombat = false

ns:On("ADDON_LOADED", function(_, addonName)
    if addonName == ADDON_NAME then
        initDB()
    end
end)

ns:On("PLAYER_LOGIN", function()
    if not ns.db then
        initDB() -- (a client that never said ADDON_LOADED for us)
    end
    bindProfile()
    local class = ns.Readable(UnitClass, "player")
    ns.class = class and type(class[2]) == "string" and class[2] or nil
    ns.inCombat = type(InCombatLockdown) == "function" and InCombatLockdown() and true or false
    ns:Fire("DB_READY") -- the saved tables, the character's profile included, are in place
    ns:Log("login", { version = ns.version, character = ns.characterKey, class = ns.class, loads = ns.db.loads, savedState = ns.savedStateSource })
    ns:Fire("LOGIN")
end)

ns:On("PLAYER_REGEN_DISABLED", function()
    ns.inCombat = true
    ns:Fire("COMBAT_START")
end)

ns:On("PLAYER_REGEN_ENABLED", function()
    ns.inCombat = false
    ns:Fire("COMBAT_END")
end)
