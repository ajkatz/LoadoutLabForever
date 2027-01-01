-- '/ll diag': everything the addon read and decided, saved with the settings (LoadoutLabForeverDB.report
-- in WTF\Account\<account>\SavedVariables\LoadoutLabForever.lua after a /reload). This is how what
-- cannot be seen from outside the game gets checked: which stat keys the client gives, which calls it
-- has, what each piece was read as, what the search picked, what the Equip button did.
local _, ns = ...

local PIECES_MOST = 60
local TARGETS_MOST = 25

-- WHAT THE CLIENT TELLS ABOUT A TARGET (the user, 2026-12-14: "being able to see your dps vs any mob ...
-- how much spell resistance per se a boss has to know whether or not spell pen is a useful stat"). An
-- experiment before anything is built on it: each enemy you target out of combat is written down with
-- what UnitLevel, UnitClassification, UnitCreatureType, UnitArmor and UnitResistance answer for it
-- (wow-ui-source forever, UnitDocumentation: all take a unit; the last two are secret while stats or
-- identities are restricted). "<secret>" and false (no answer) are answers too. Kept with the settings:
-- LoadoutLabForeverDB.targets, the newest last. Read-only; never in a fight.
local function readTarget()
    if type(ns.db) ~= "table" or (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        return
    end
    local exists = ns.First(_G.UnitExists, "target")
    local hostile = ns.First(_G.UnitCanAttack, "player", "target")
    if exists ~= true or hostile ~= true then
        return
    end
    local function told(fn, ...)
        if type(fn) ~= "function" then
            return false
        end
        local ok, first, second = pcall(fn, ...)
        if not ok then
            return false
        end
        if ns.AnySecret(first, second) then
            return "<secret>"
        end
        return { first, second }
    end
    local function first(answer)
        return type(answer) == "table" and answer[1] or answer
    end
    local entry = {
        at = type(time) == "function" and time() or nil,
        name = first(told(_G.UnitName, "target")), level = first(told(_G.UnitLevel, "target")),
        classification = first(told(_G.UnitClassification, "target")), kind = first(told(_G.UnitCreatureType, "target")),
        armor = told(_G.UnitArmor, "target"), resistance = {},
        penetration = first(told(_G.GetSpellPenetration)),
    }
    for school = 0, 6 do
        entry.resistance[school] = told(_G.UnitResistance, "target", school)
    end
    if type(ns.db.targets) ~= "table" then
        ns.db.targets = {}
    end
    local list = ns.db.targets
    list[#list + 1] = entry
    while #list > TARGETS_MOST do
        table.remove(list, 1)
    end
end
ns.ReadTarget = readTarget
ns:On("PLAYER_TARGET_CHANGED", readTarget)

local function has(name)
    local value = _G
    for part in string.gmatch(name, "[^%.]+") do
        value = type(value) == "table" and value[part] or nil
    end
    return type(value) == "function"
end

local function plain(value, depth)
    depth = depth or 0
    if ns.IsSecret(value) then
        return "<secret>"
    end
    local kind = type(value)
    if kind == "number" then
        return math.floor(value * 1000 + 0.5) / 1000
    elseif kind == "string" or kind == "boolean" then
        return value
    elseif kind == "table" and depth < 6 then
        local copy = {}
        for key, inner in pairs(value) do
            if type(key) == "string" or type(key) == "number" then
                copy[key] = plain(inner, depth + 1)
            end
        end
        return copy
    end
    return nil
end

local function pieceReport(candidate)
    local piece = candidate.piece
    return {
        name = piece.name, id = piece.id, slot = piece.equipLoc, source = candidate.source, level = piece.level,
        flat = plain(piece.flat), rating = plain(piece.rating), textPercent = plain(piece.textPercent),
        enchant = plain(piece.enchant), enchantUnread = piece.enchantUnread, speed = piece.speed,
        unusable = piece.unusable, unique = piece.unique, uniqueText = piece.uniqueText, family = piece.family, spellMods = piece.spellMods, wouldBind = candidate.wouldBind,
        boosts = plain(piece.boosts), versus = plain(piece.versus), bind = piece.bind, uncounted = plain(piece.uncounted), noStats = piece.noStats, fromText = piece.fromText,
    }
end

function ns.BuildReport()
    -- the set is worked out first: the reading of the pieces and the sheet is what the report is about
    -- the view the window last drew, where there is one: closing the window must not work a set out again
    -- (in BiS that is a search of the whole list - the user, 2026-12-23: "closing the window also pauses")
    local view = type(ns.Loadout.last) == "table" and ns.Loadout.last.ready and ns.Loadout.last or ns.Loadout.Compute()
    local build = ns.Readable(GetBuildInfo)
    local report = {
        version = ns.version,
        at = type(date) == "function" and date("%Y-%m-%d %H:%M:%S") or nil,
        build = build and (tostring(build[1]) .. "." .. tostring(build[2])) or nil,
        character = ns.characterKey, class = ns.class,
        savedState = ns.savedStateSource, loads = ns.db and ns.db.loads,
        calls = {
            EquipItemByName = has("C_Item.EquipItemByName"), PickupInventoryItem = has("PickupInventoryItem"),
            PickupContainerItem = has("C_Container.PickupContainerItem"), GetItemStats = has("C_Item.GetItemStats"),
            GetCursorInfo = has("GetCursorInfo"), ClearCursor = has("ClearCursor"), CanDualWield = has("CanDualWield"),
            UseEquipmentSet = has("C_EquipmentSet.UseEquipmentSet"), GetBagItem = has("C_TooltipInfo.GetBagItem"),
            GetManaRegenFromSpirit = has("GetManaRegenFromSpirit"), UnitHPPerStamina = has("UnitHPPerStamina"),
            biomes = ns.Place.Available(),
        },
        rates = plain(ns.Rates.known),
        -- the share of Spirit's regen that runs on while casting: as the sheet had it, and as a fight of
        -- the role in use has it (Rates.FightShare)
        castingShare = ns.Window and ns.Window.view and { read = ns.Window.view.castingRead, fight = ns.Window.view.castingShare } or nil,
        ratesStats = plain(ns.Rates.stats),
        talents = plain(ns.Talents.report),
        -- every rank's words of every talent of the class (Talents.Words): what the talent work is read from
        talentWords = plain(ns.Talents.Words and ns.Talents.Words() or nil),
        talentsSaid = plain(ns.Talents.Of().said),
        otherKeys = plain(ns.Items.otherKeys),
        items = plain(ns.Items.stats),
        pool = plain(ns.Pool.stats),
        place = plain(ns.Place.stats),
        equip = plain(ns.Equip.last),
        equipRuns = plain(type(ns.cdb) == "table" and ns.cdb.equipRuns or nil), -- kept over a /reload
        equipStats = plain(ns.Equip.stats),
        window = plain(ns.Window.stats),
        top = plain(ns.Window.TopWords()), -- the target's row and the chips as they stood
        roleNumbers = plain(ns.Window.roleNumbers), -- the other roles' numbers on the tabs
        against = ns.Loadout.Against() or "any",
        encounters = plain(type(ns.cdb) == "table" and ns.cdb.encounters or nil), -- the boss fights' ends heard: are the list's ids the client's?
        upgrades = ns.Upgrades and ns.Upgrades.Report() or nil, -- (a file new to the TOC loads only after a client restart)
        errors = plain(ns.errors),
        blockedActions = plain(ns.blockedActions),
        unknownEvents = plain(ns.unknownEvents),
        log = plain(ns.sessionLog),
    }
    report.ready, report.why = view.ready, view.why
    -- a built character's probe ('/ll as <class> <level>'): what the game told of another class's spells
    report.built = ns.Built and type(ns.Built.Own()) == "table" and plain(ns.Built.Own().built) or nil
    report.builtTalents = ns.Built and type(ns.Built.Own()) == "table" and plain(ns.Built.Own().builtTalents) or nil
    report.as = plain(ns.as) -- who the set was worked out for, where it was not you
    report.asRuns = plain(type(ns.db) == "table" and ns.db.asRuns or nil) -- the last '/ll as target' runs (Built.KeepRun): no names
    -- where each boss's fight is: learned at its pull, and what was set on its tab (Loadout.BossPlace)
    report.bossPlaces = plain(type(ns.db) == "table" and ns.db.bossPlaces or nil)
    report.bossPlacePicks = plain(type(ns.db) == "table" and ns.db.bossPlacePicks or nil)
    -- the spells the logs show and nobody explains, in the game's own words (Logs.Learn)
    report.learn = ns.Logs and ns.Logs.Learn and plain(ns.Logs.Learn()) or nil
    -- how long things took, in milliseconds (the user, 2026-12-28: "the lag when you open /ll"): a sum by
    -- its stages, the window's sum and draw, a tab's number; how often it opened and how often on what it had
    report.timing = { stages = plain(ns.Loadout.stats.stages), window = ns.Window and plain(ns.Window.stats.timing) or nil,
        opens = ns.Window and ns.Window.stats.opens or nil, reused = ns.Window and ns.Window.stats.reused or nil,
        draws = ns.Window and ns.Window.stats.draws or nil, computes = ns.Loadout.stats.computes,
        jobs = ns.Job and ns.Job.Report() or nil, -- the sums run in the background: slices, stops, the longest slice (ms)
        quietBags = ns.Pool.stats.quiet } -- bag events that moved nothing: no set worked out
    report.needs = plain(view.needs) -- what the fight asks of the set, and what the set reaches
    do -- how many enemies the number counts in reach, whose count it is, and what of yours reaches them (x what)
        local count, from = ns.Loadout.Enemies(view.roleKey)
        local reach, model = {}, view.model
        for _, ability in ipairs(type(model) == "table" and type(model.abilities) == "table" and model.abilities or {}) do
            if type(ability.several) == "table" then
                reach[tostring(ability.name)] = ns.Model.Several(model.state, ability)
            end
        end
        report.enemies = { count = count, from = from, pick = ns.Loadout.EnemiesPick(), reach = reach }
    end
    if view.ready then
        report.role, report.placeChoice = view.roleKey, view.placeChoice
        report.placeIs = view.place and plain(view.place.biomes) or false
        report.placeOf = view.placeOf or false -- the raid whose place it is, where the target is one
        report.sets = plain(view.sets) -- the sets of your gear: pieces on and picked, each bonus with its words, need and worth
        report.dualWield, report.dualWieldFrom = view.dualWield, view.dualWieldFrom
        report.leftOut, report.gain = plain(view.leftOut), plain(view.gain)
        -- the model: what it started from, what it made of it, what it left out
        report.noModel = view.noModel
        report.tank = plain(view.tank) -- a tank's set by the attack table: where it started, the table, the weights
        report.guard = plain(ns.Rates.known.guard) -- what the sheet said of dodge, parry, block, block value, defense
        report.bis = view.bis and { pieces = view.bis.pieces, waiting = view.bis.waiting, looked = view.bis.looked, loading = view.bis.loading or nil, toGet = view.bis.toGet,
            have = view.bis.have } or nil -- the BiS view was up: how much of the set is not yours
        report.worldBuffs = view.model and view.model.buffs and plain(view.model.buffs.rows) or nil -- ticked or on you: what the number did with each
        -- the debuffs ticked for the enemy: what each was read as (`text`: words the game gave that were not understood)
        report.enemyDebuffs = view.model and view.model.buffs and view.model.buffs.enemy and plain(view.model.buffs.enemy.rows) or nil
        report.pet = ns.Pet and ns.Pet.Report(ns.class) or nil -- the pet as read, the looks at its stats, the shares in use
        report.raid = ns.Loadout.RaidReport(view) or false -- a whole raid: each boss's fight, number and swaps
        if view.model then
            local model = view.model
            report.model = {
                unit = model.unit, now = model.now, set = model.set, parts = plain(model.parts), nowParts = plain(model.nowParts),
                weights = plain(model.weights), skipped = plain(model.skipped), abilities = plain(model.abilities),
                procs = plain(model.procs), devastation = model.devastation, check = plain(model.check), target = plain(model.target), potion = plain(model.potion), rune = plain(model.rune),
                targetNumbers = plain(model.state and model.state.target), survival = plain(model.survival),
                itemProcs = plain(model.state and model.state.itemProcs), -- the worn pieces' chances on hit, with their rates
            }
        end
        report.spells = ns.Spells and plain(ns.Spells.Report()) or nil
        -- the top kills of the public logs for this tab's spec beside the model: the best logged on this boss,
        -- and casts a minute and share spell by spell (Logs.lua)
        report.logs = ns.Logs and plain(ns.Logs.Report(view)) or nil
        report.consumes = ns.Consumes and plain(ns.Consumes.Report(view.consumes)) or nil
        report.enchants = ns.Enchants and plain(ns.Enchants.Report(view)) or nil
        report.spend = ns.Spend and plain(ns.Spend.Report(view)) or nil
        -- against a player: the held trinket slot, the pins, what the carry bar shows (no names of others in it)
        do
            local pvp = { player = ns.Loadout.Target().player == true, hold = ns.Loadout.PvpHold(), scope = ns.Loadout.PinScope(),
                pins = plain(ns.Loadout.Pins()), rows = {}, carry = {} }
            for _, row in ipairs(view.rows or {}) do
                if row.held or row.pinned or row.pinMissing then
                    pvp.rows[#pvp.rows + 1] = { slot = row.slotName, pick = row.pick and row.pick.piece.name or nil, held = row.held,
                        pinned = row.pinned, missing = row.pinMissing }
                end
            end
            for _, row in ipairs(pvp.player and ns.Consumes and ns.Consumes.Carry(ns.Level()) or {}) do
                pvp.carry[#pvp.carry + 1] = { id = row.id, name = row.name, have = row.have, bank = row.bank }
            end
            report.pvp = pvp
        end
        report.rounds = view.rounds
        report.hands = plain(type(view.result) == "table" and view.result.hands or nil) -- two-hander or pair: the best three of each, by worth
        report.mode = view.bis and "bis" or "mine"
        -- the tab's rotation where it is yours (an order, caps), and what the pieces do to spells they name
        report.rotation = plain(type(ns.cdb) == "table" and type(ns.cdb.rotation) == "table" and ns.cdb.rotation[view.roleKey or ""] or nil)
        report.spellMods = plain(view.model and view.model.setState and view.model.setState.spellMods or nil)
        report.rows = {}
        for _, row in ipairs(view.rows) do
            report.rows[#report.rows + 1] = {
                slot = row.slotName,
                now = row.current and row.current.piece.name or false, nowScore = plain(row.currentScore),
                pick = row.pick and row.pick.piece.name or false, pickScore = plain(row.pickScore),
                from = row.pick and row.pick.source or nil, changed = row.changed or false,
                note = row.note, boosted = row.boosted or nil, parts = plain(row.parts),
                bank = row.pick and row.pick.source == "bank" or nil, -- the pick lies in the bank
            }
        end
        report.pieces = {}
        for index, candidate in ipairs(ns.Pool.Gather()) do
            if index > PIECES_MOST then
                break
            end
            report.pieces[#report.pieces + 1] = pieceReport(candidate)
        end
    end
    return report
end

ns:RegisterCommand("diag", "save a report of what was read and picked (then /reload writes it to disk)", function()
    local report = ns.BuildReport()
    ns.db.report = report
    local errors = 0
    for _ in pairs(ns.errors) do
        errors = errors + 1
    end
    ns:Print("report saved: " .. (report.ready and (#report.rows .. " slots, " .. #report.pieces .. " pieces read") or "the sheet's numbers were not told")
        .. ", " .. errors .. " errors, " .. #ns.blockedActions .. " blocked actions. /reload writes it to disk.")
end)

-- The same report, by itself: when the window closes, and on the way out (a /reload too) once the window
-- was open this session - so that the saved file says what was read and picked without '/ll diag'. At
-- PLAYER_LOGOUT the client has put your gear and your spells away already (measured 2026-12-16: nothing
-- worn, an empty spellbook): a report without anything worn never replaces one that has it.
local taken = false -- a report of this session with your gear in it is saved
local function take()
    if type(ns.db) ~= "table" or ns.Window.stats.opens == 0 then
        return
    end
    local report = ns.BuildReport()
    report.auto = true
    local full = ns.Pool.stats.worn > 0
    if full or not taken then
        ns.db.report = report
        taken = taken or full
    end
end
ns:On("PLAYER_LOGOUT", take)
ns:Listen("WINDOW_CLOSED", function()
    ns.SafeCall(take)
end)
