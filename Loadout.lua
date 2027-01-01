-- Loadout: puts the parts together - the gear you have (Pool), what each piece gives you (Worth), where
-- you are (Place), the best set (Search) - into one view the window draws and '/ll diag' reports.
--
-- What is searched: what you wear and what is in your bags - everything it picks can be put on at once -
-- and the bank's gear while the bank is open. With the bank closed, a better piece seen there the last
-- time is named on its slot's row ("in the bank: ...") and not picked.
-- Left out, and counted for the footer: a piece you cannot wear (a red line on its tooltip, a level you
-- have not reached), and a piece in the bags that would bind to you when put on.
local _, ns = ...

local Loadout = {}
ns.Loadout = Loadout
Loadout.stats = { computes = 0, notReady = 0 }
Loadout.last = nil -- the last view, for the report

------------------------------------------------------------------------
-- The choices: role, place and the kind of monster, kept with the character
------------------------------------------------------------------------
local roleAs -- a role the sums are made for while another is in use (Loadout.NumberFor)

-- Your roles: the class's own, and the optional ones you added (Worth.OPTIONAL_ROLES), kept with the character
function Loadout.Roles()
    return ns.Worth.RolesOf(ns.class, type(ns.cdb) == "table" and ns.cdb.addedRoles or nil)
end

-- the roles your class can add: { { key, name, on }, ... }
function Loadout.OptionalRoles()
    local added = type(ns.cdb) == "table" and type(ns.cdb.addedRoles) == "table" and ns.cdb.addedRoles or {}
    local list = {}
    for _, key in ipairs(ns.Worth.OPTIONAL_ROLES[ns.class or ""] or {}) do
        list[#list + 1] = { key = key, name = ns.Worth.ROLES[key].name, on = added[key] == true }
    end
    return list
end

function Loadout.SetRoleAdded(key, on)
    if type(ns.cdb) ~= "table" then
        return
    end
    for _, extra in ipairs(Loadout.OptionalRoles()) do
        if extra.key == key and extra.on ~= (on and true or false) then
            ns.cdb.addedRoles = type(ns.cdb.addedRoles) == "table" and ns.cdb.addedRoles or {}
            ns.cdb.addedRoles[key] = on and true or nil
            ns:Fire("CHOICE_CHANGED")
        end
    end
end

function Loadout.RoleKey()
    if roleAs then
        return roleAs
    end
    local roles = Loadout.Roles()
    local kept = type(ns.cdb) == "table" and ns.cdb.role or nil
    for _, key in ipairs(roles) do
        if key == kept then
            return key
        end
    end
    -- none chosen: the one the spec in use points at
    local specs = ns.Talents.Specs()
    local spec = specs[specs.active]
    return ns.Worth.RoleOfSpec(ns.class, type(spec) == "table" and spec.name or nil)
end

-- A view's number and its unit: the model's for the picked set, else the set's worth in the role's unit.
-- Nothing for a view that is not ready.
function Loadout.NumberOf(view)
    if type(view) ~= "table" or not view.ready then
        return nil
    end
    if type(view.raid) == "table" and type(view.raid.number) == "number" then
        return view.raid.number, view.raid.unit -- a whole raid: every boss's own, by the length of its fight
    end
    if type(view.model) == "table" and type(view.model.set) == "number" then
        return view.model.set, view.model.unit
    end
    if type(view.tankDamage) == "table" and type(view.tankDamage.set) == "number" then
        return view.tankDamage.set, view.tankDamage.unit -- a tank's set, damage heavy: its damage (the health is said beside it)
    end
    if type(view.tank) == "table" and type(view.tank.set) == "number" then
        return view.tank.set, view.tank.unit
    end
    return view.total, type(view.role) == "table" and view.role.unit or nil
end

-- The number of the best set for ANOTHER role, with everything else as it stands (for the window's
-- tabs): the whole sum made as that role. The window's own view, the report's and the count of sums stay
-- as they were.
function Loadout.NumberFor(roleKey)
    if not ns.Worth.ROLES[roleKey or ""] then
        return nil
    end
    local last, computes = Loadout.last, Loadout.stats.computes
    roleAs = roleKey
    local ok, view
    if ns.Job and ns.Job.Inside() then
        ok, view = true, Loadout.Compute() -- (a job: no pcall to stop inside; Loadout.Abandon tidies up after an error)
    else
        ok, view = pcall(Loadout.Compute)
    end
    roleAs = nil
    Loadout.last, Loadout.stats.computes = last, computes
    if not ok then
        error(view, 0)
    end
    return Loadout.NumberOf(view)
end

-- SOLO or WITH A TANK (the user, 2026-12-23: "maybe have rogue (solo) and rogue (w tank)"). Solo, the enemy
-- faces you and hits you: it parries your swings, a strike that must come from behind (Backstab) is out,
-- and what answers a dodge of yours (Mongoose Bite) is in. With a tank you stand behind it: none of the
-- three. Yours to say (the Solo chip, '/ll solo on | off | auto'); unsaid, with a tank - but for a hunter
-- in the melee role, who is taken to be on his own.
function Loadout.BeingHit(roleKey)
    local said
    if type(ns.cdb) == "table" then
        said = ns.cdb.tanking -- (true, false or nothing: no "and ... or" here - false is an answer)
    end
    if said == true or said == false then
        return said
    end
    return ns.Worth.BaseOf(roleKey) == "melee" and ns.class == "HUNTER"
end

-- has the role a front and a back to stand at (a melee one, or in and out of melee)?
function Loadout.CanSolo(roleKey)
    local base = ns.Worth.BaseOf(roleKey)
    return base == "melee" or base == "weave"
end

function Loadout.SetTanking(said)
    if said ~= true and said ~= false then
        said = nil
    end
    if type(ns.cdb) == "table" and ns.cdb.tanking ~= said then
        ns.cdb.tanking = said
        ns:Fire("CHOICE_CHANGED")
    end
end

-- A TANK'S SET: MITIGATION HEAVY OR DAMAGE HEAVY (the user, 2026-12-29: "for tanks there should be a like a
-- damage heavy option and a mitigation heavy option" - asked how; his picks: "Most damage above a health
-- floor", "Buttons on the tank tab").
--   mitigation  as ever: the set that takes the most to kill (effective health)
--   damage      the set that does the most damage whose effective health is still at least Loadout.TankFloor()
--               per cent of the mitigation set's. Damage, not threat: what a Sunder or a Revenge adds in
--               threat alone is not counted. The shield you tank with stays in hand.
Loadout.TANK_FLOOR, Loadout.TANK_FLOOR_LEAST = 85, 50
-- A HEALER'S SET: ONE TARGET OR RAID HEALING (the user, 2026-12-30: "Add Raid healing" - his picks: "Buttons
-- + a number drop-down", and it starts on "One target, as today"). The public logs of that day: most of a
-- raid healer's healing is spells that land on several players (Chain Heal 68% of a restoration
-- shaman's), which the model counted as one heal on one player.
--   one   as ever: every heal heals one player
--   raid  Loadout.Hurt() players are hurt at once (2 to 5; 3 to begin with: Chain Heal's own count): a
--         heal whose words reach several lands on as many of them as it reaches (Model.Many)
-- Kept with the character. Not counted in either: a healing totem, and who is in reach of whom.
Loadout.HURT, Loadout.HURT_LEAST, Loadout.HURT_MOST = 3, 2, 5
function Loadout.HealMode()
    return type(ns.cdb) == "table" and ns.cdb.healMode == "raid" and "raid" or "one"
end

function Loadout.SetHealMode(mode)
    if (mode ~= "raid" and mode ~= "one") or type(ns.cdb) ~= "table" then
        return false
    end
    local kept = mode == "raid" and "raid" or nil
    if ns.cdb.healMode ~= kept then
        ns.cdb.healMode = kept
        ns:Fire("CHOICE_CHANGED")
    end
    return true
end

-- ENEMIES IN REACH (the user, 2026-12-31: "Add Enemies in reach"). How many enemies a set's number counts: a
-- spell or strike whose words reach several lands on as many of them (Model.Several); everything else lands
-- on the enemy you fight. Your own pick (1 to Loadout.ENEMIES_MOST, kept with the character) stands over
-- everything; without one it is what the top logged kills of the boss show for the tab's spec
-- (Logs.Enemies), and one enemy where they say nothing. A healer's number counts no enemies.
--   -> the count, and where it is from: "set" (your pick), "logs", nil (one enemy, nobody said otherwise)
Loadout.ENEMIES_MOST = 4
function Loadout.EnemiesPick()
    local said = type(ns.cdb) == "table" and ns.cdb.enemies or nil
    return type(said) == "number" and said or nil
end

-- count: 1 to Loadout.ENEMIES_MOST - or nil: as the logs show
function Loadout.SetEnemies(count)
    if type(ns.cdb) ~= "table" or (count ~= nil and (type(count) ~= "number" or count ~= math.floor(count) or count < 1
        or count > Loadout.ENEMIES_MOST)) then
        return false
    end
    if ns.cdb.enemies ~= count then
        ns.cdb.enemies = count
        ns:Fire("CHOICE_CHANGED")
    end
    return true
end

function Loadout.Enemies(roleKey)
    roleKey = roleKey or Loadout.RoleKey()
    if ns.Worth.BaseOf(roleKey or "") == "healer" then
        return 1
    end
    local pick = Loadout.EnemiesPick()
    if pick then
        return pick, "set"
    end
    local seen = ns.Logs and ns.Logs.Enemies(ns.class, roleKey, Loadout.TargetKey()) or nil
    if seen then
        return seen, "logs"
    end
    return 1
end

function Loadout.Hurt()
    local said = type(ns.cdb) == "table" and ns.cdb.hurt or nil
    return type(said) == "number" and said or Loadout.HURT
end

function Loadout.SetHurt(count)
    if type(count) ~= "number" or count ~= math.floor(count) or count < Loadout.HURT_LEAST or count > Loadout.HURT_MOST
        or type(ns.cdb) ~= "table" then
        return false
    end
    if ns.cdb.hurt ~= count then
        ns.cdb.hurt = count
        ns:Fire("CHOICE_CHANGED")
    end
    return true
end

-- how much a share of the health is worth beside the same share of the damage, tried one after another: the
-- sets they find are measured, and the one with the most damage above the floor is the set
Loadout.TANK_BLENDS = { 0, 0.25, 0.5, 1, 2, 4, 8 }
function Loadout.TankMode()
    return type(ns.cdb) == "table" and ns.cdb.tankMode == "damage" and "damage" or "mitigation"
end

function Loadout.SetTankMode(mode)
    if (mode ~= "damage" and mode ~= "mitigation") or type(ns.cdb) ~= "table" then
        return false
    end
    local kept = mode == "damage" and "damage" or nil
    if ns.cdb.tankMode ~= kept then
        ns.cdb.tankMode = kept
        ns:Fire("CHOICE_CHANGED")
    end
    return true
end

function Loadout.TankFloor()
    local said = type(ns.cdb) == "table" and ns.cdb.tankFloor or nil
    return type(said) == "number" and said or Loadout.TANK_FLOOR
end

function Loadout.SetTankFloor(percent)
    if type(percent) ~= "number" or percent < Loadout.TANK_FLOOR_LEAST or percent > 100 or type(ns.cdb) ~= "table" then
        return false
    end
    if ns.cdb.tankFloor ~= percent then
        ns.cdb.tankFloor = percent
        ns:Fire("CHOICE_CHANGED")
    end
    return true
end

-- the seconds of shooting a trip into melee and back costs, in and out (Model: weave)
Loadout.TRIP_MOST = 5
function Loadout.WeaveTrip()
    local said = type(ns.cdb) == "table" and ns.cdb.weaveTrip or nil
    if type(said) == "number" and said >= 0 and said <= Loadout.TRIP_MOST then
        return said
    end
    return ns.Model and ns.Model.WEAVE_TRIP or 1
end

function Loadout.SetWeaveTrip(seconds)
    if type(ns.cdb) ~= "table" then
        return false
    end
    if seconds ~= nil and not (type(seconds) == "number" and seconds >= 0 and seconds <= Loadout.TRIP_MOST) then
        return false
    end
    if ns.cdb.weaveTrip ~= seconds then
        ns.cdb.weaveTrip = seconds
        ns:Fire("CHOICE_CHANGED")
    end
    return true
end

function Loadout.SetRole(key)
    if ns.Worth.ROLES[key] and type(ns.cdb) == "table" then
        ns.cdb.role = key
        ns:Fire("CHOICE_CHANGED")
    end
end

function Loadout.PlaceChoice()
    local kept = type(ns.cdb) == "table" and ns.cdb.place or nil
    if kept == "none" then
        return "none"
    end
    if type(kept) == "string" and kept ~= "here" and ns.Place.Of(kept) then
        return kept
    end
    return "here"
end

function Loadout.SetPlace(choice)
    if type(ns.cdb) == "table" then
        ns.cdb.place = choice
        ns:Fire("CHOICE_CHANGED")
    end
end

-- THE PLACE A SET IS FOR. "Here" means where the FIGHT is: with a raid, or a boss of one, as the target
-- that is the raid - not the ground you stand on while you look at the window (the user, 2026-12-22: "it
-- seems to think jewel of the guard captain gets a bonus in barrows deeps?" - he stood in a forest; the
-- game's tables have Barrow Deeps as Cavernous). Where the other addon cannot tell a raid's place, none
-- counts. A biome you picked yourself stands, whatever the target.
-- Returns the place (nil: none), and the raid's name where the place is the target's.
-- the place of a target that has one: the place, nil (not known) or false (AKForeverBiomes too old to tell)
local function areaPlace(spec)
    local place
    for _, zone in ipairs(spec.zones or { spec.zone }) do -- (gear listed under two areas: the first one told)
        place = place or ns.Place.OfArea(zone)
    end
    return place
end

function Loadout.PlaceFor(choice)
    choice = choice or Loadout.PlaceChoice()
    if choice ~= "here" then
        return ns.Place.Of(choice), nil
    end
    local spec = Loadout.Target()
    if spec.zone then
        -- a boss's own place - where you stood at its pull, or what you set on its tab - before its raid's
        if spec.boss then
            local own, from = Loadout.BossPlace(spec.boss)
            if from ~= "raid" then
                return own or nil, spec.raid, from
            end
        end
        return areaPlace(spec) or nil, spec.raid
    end
    return ns.Place.Of("here"), nil
end

-- the menu's choices: "Here" says the target's place where it is the one that counts
function Loadout.PlaceChoices()
    local choices = ns.Place.Choices()
    local spec = choices[1] and Loadout.Target() or nil
    if spec and spec.zone then
        local place = areaPlace(spec)
        local what = place and place.text ~= "" and place.text or (place == false and "its place is not told: update AKForeverBiomes" or "no bonus of a place")
        choices[1] = { key = "here", text = "The target's: " .. tostring(spec.raid) .. " (" .. what .. ")" }
    end
    return choices
end

------------------------------------------------------------------------
-- The target the model's number is against (the user, 2026-12-14: "being able to see your dps vs any
-- mob ... how much spell resistance per se a boss has to know whether or not spell pen is a useful
-- stat"): how many levels it is above you, its armor, its resistance to each school. Three ways to say it:
--   * a preset - a boss (+3, where it starts), 2 levels up, 1 level up, your level - with the armor
--     Classic's mobs of that level usually have (a boss of level 63: 3731; others about 51 a level);
--   * your own numbers over it - an armor, a resistance (to every school, or to one);
--   * "your target": what the client tells of the enemy you have targeted - its level, and its armor
--     and resistances where the client answers for an enemy (UnitArmor / UnitResistance; what it keeps
--     to itself stays the preset's). Read once, out of combat, when you ask - never by itself.
-- Kept with the character, ONE FOR EVERY ROLE: cdb.targets.all = { key, armor, resist = { all, fire,
-- ... }, mine = { offset, armor, resist, label } }. (Each role had its own from 2026-12-15 - "A player"
-- picked for one role had counted Stamina in a healing set unseen. Then the roles became tabs with a number
-- each, and the user, 2026-12-23, on a hunter whose Ranged tab stood against an enemy of his level and
-- whose In/out tab against a boss: "can we make sure the outputs on the bottom always are for the target
-- that is currently focused/selected". One target; the row names it on every tab. A healer knows two
-- kinds of it - a fight in PvE, or players - so any enemy that is no player is the first to a healer.)
------------------------------------------------------------------------
-- (the words say whose level it is - the enemy's: the user, 2026-12-23: "in the initial target selection
-- (your level, +1, etc) can we make it more clear that this is your target mob")
Loadout.TARGETS = {
    { key = "boss", text = "A boss, 3 levels above you", short = "a boss", offset = 3, healer = "Healing alone (PvE)" },
    { key = "up2", text = "An enemy 2 levels above you", short = "a mob 2 levels up", offset = 2 },
    { key = "up1", text = "An enemy 1 level above you", short = "a mob 1 level up", offset = 1 },
    { key = "same", text = "An enemy of your level", short = "a mob of your level", offset = 0 },
    -- PvP (the user, 2026-12-14: "can you give pvp options which favor like stam and stuff?"): a player
    -- of your level, and survival counts. HALF AS MUCH AS WHAT YOU DO (the user, 2026-12-25, on a healing
    -- set against a player: "still getting don julios band and a lot of non healing gear"; of four ways
    -- he chose "Half as much"): the measure is what you do x effective health ^ 0.5, so a point of
    -- Stamina is worth about three of healing, not six. "Survival first" is the full measure - what you
    -- do before you die - which was the plain choice until then (and counted double there).
    { key = "player", text = "A player (PvP)", short = "a player", offset = 0, player = true, survival = 0.5, healer = "Players (PvP): health counts" },
    { key = "player2", text = "A player, survival first", short = "a player, survival first", offset = 0, player = true, survival = 1, healer = "Players, survival first" },
}
-- the armor a player is taken to wear at 60, between cloth (about 1200) and plate (about 5000): type your own
Loadout.PLAYER_ARMOR = 2500
-- WHAT A FIGHT ASKS OF THE SET (the user, 2026-12-21: "now lets consider resist gear and fights where
-- certain resistance/defense types have advantages" - asked how: a minimum per fight, typed per boss): a
-- resistance to a school, and for a tank's set a defense skill - each a number the set must reach, giving
-- up as little of the role's number as it can (the search's floors, like "hit at least"). Kept where the
-- target's numbers are kept: with the boss when the target is one (every role), else with the role.
Loadout.NEED_KINDS = { "fire", "nature", "frost", "shadow", "arcane", "holy", "defense" }
Loadout.NEED_NAMES = { fire = "fire resistance", nature = "nature resistance", frost = "frost resistance", shadow = "shadow resistance",
    arcane = "arcane resistance", holy = "holy resistance", defense = "defense" }
Loadout.TANKS = { tank = true, bear = true } -- the roles a defense to reach is for
-- THE BOSSES OF THE RAIDS THAT ARE OPEN (the user, 2026-12-20: "for each boss in hyjal/barrow deeps i
-- should be able to make a target set"): each is a target of its own - three levels up like "a boss", with
-- the armor, the resistance and the length of the fight you type for IT, kept for it (per character, for
-- every role). { encounter id, name }: the names and ids are the game's (as the raid timers addon lists
-- them); `zone` is the raid's in Data/Gear.lua, so a raid that is not open offers none.
Loadout.BOSSES = {
    { raid = "Hyjal Summit", zone = 16597, bosses = {
        { 3337, "Bandalar, Summit Guardian" }, { 3338, "Old Gloomlurker" }, { 3339, "Time-Lost Battalion" },
        { 3340, "Sylvestris and Stormwraith" }, { 3341, "Priestess of the Eclipse" }, { 3342, "The Restoration of Ala'ro" },
        { 3343, "Tracker Stillwind" }, { 3344, "Ancient of Decay" }, { 3345, "Gharalis the Abyssal" },
        { 3346, "Kathris the Haunted" }, { 3347, "Council of Thorns" }, { 3348, "Nythus the Dreambound" },
        { 3349, "The Wild King" },
    } },
    { raid = "Barrow Deeps", zone = 16871, bosses = {
        { 3491, "Chillhowl" }, { 3489, "Khalith the Dreadspinner" }, { 3484, "Amethrax" }, { 3486, "Elder Tangleclaw" },
        { 3485, "Torment of the Sayaad" }, { 3487, "Del'lynar Songwood" }, { 3490, "Sonya Darkhallow" },
        { 3488, "Umbrinoth" }, { 3483, "Well of Sorrow" },
    } },
}
-- how long a fight is taken to last where none was typed, in seconds
Loadout.FIGHT = 180
local SCHOOL_INDEX = { holy = 1, fire = 2, nature = 3, frost = 4, shadow = 5, arcane = 6 } -- UnitResistance's
Loadout.SCHOOL_INDEX = SCHOOL_INDEX

local function targetStore()
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return {}
    end
    cdb.target = nil -- (one for all roles, until 2026-12-15: whose it was is not known)
    -- ("Gear from" a raid or dungeon, 2026-12-22, a few hours: the place's gear joined yours and the set was
    -- a list to farm. The user, the same day: "it should be YOUR gear to go AGAINST hyjal - IE set hyjal as
    -- a target not as a bis list". Taken out; a raid is a target. Do not build it again.)
    cdb.from = nil
    if type(cdb.targets) ~= "table" then
        cdb.targets = {}
    end
    -- one for every role; the first time, the one of the role in use carries over
    local role = "all"
    if type(cdb.targets[role]) ~= "table" then
        local was = cdb.targets[type(cdb.role) == "string" and cdb.role or "?"]
        cdb.targets = { all = type(was) == "table" and was or {} }
    end
    local kept = cdb.targets[role]
    if type(kept.resist) ~= "table" then
        kept.resist = {}
    end
    return kept
end

-- ONYXIA AND THE DUNGEONS (the user, 2026-12-22: "we should also have options to search for ony and all
-- other dungeons based on the location and boss types"): Data/Places.lua (ns.PlaceData) has each place's
-- area and level range and each boss fight's id, name, level and creature type. A boss of theirs as the
-- target is its own level against yours (0 to 3 above: what the model knows), its kind is what the set is
-- "against" unless you chose one, and its place is the dungeon's (Loadout.PlaceFor). A dungeon boss's
-- fight is taken to last a minute where none was typed and no kill was timed (my figure, not a measurement).
-- A kind the client says at the start of a boss fight is kept (db.bossKinds) and goes before the data's.
Loadout.DUNGEON_FIGHT = 60
local KIND_BY_WORD = {} -- the client's word for a creature's type (enUS) -> a kind's key
for _, kind in ipairs(ns.Items.KINDS) do
    KIND_BY_WORD[string.lower((string.gsub(kind.name, "s$", "")))] = kind.key
    KIND_BY_WORD[kind.key] = kind.key
end
Loadout.KIND_BY_WORD = KIND_BY_WORD

local places, placesPrint -- the list as it was last put together, and what it was put together from
local learned = 0         -- how many kinds were learned in this session: a new one makes the list anew

-- Every place with bosses that can be targets, the raids first: { { key = "raid:<zone>[:<wing>]", name, zone,
-- zones = { every area its gear is listed under }, kind = "raid" | "dungeon", levels = { from, to }, bosses =
-- { { key = "enc:<id>", id, ids (its other fight ids), name, raid (the place's name), zone, zones, place (its
-- key), dungeon, level, type (a kind's key), typeFrom = "g" the game's cache | "c" Classic's | "seen" } } } }.
-- A raid that is not open (Upgrades.Closed) is not among them.
local function allPlaces()
    local data = type(ns.PlaceData) == "table" and type(ns.PlaceData.places) == "table" and ns.PlaceData.places or nil
    local sources, print = {}, { tostring(data), tostring(learned) }
    for _, raid in ipairs(Loadout.BOSSES) do
        sources[#sources + 1] = raid
    end
    for _, place in ipairs(data or {}) do
        sources[#sources + 1] = place
    end
    local open = {}
    for index, source in ipairs(sources) do
        local raid = source.kind ~= "dungeon"
        open[index] = not (raid and ns.Upgrades and ns.Upgrades.Closed({ kind = "r", zone = source.zone, id = 0 }))
        print[#print + 1] = tostring(source.zone) .. (open[index] and "+" or "-") .. #source.bosses
    end
    print = table.concat(print, " ")
    if places and placesPrint == print then
        return places
    end
    local kinds = type(ns.db) == "table" and type(ns.db.bossKinds) == "table" and ns.db.bossKinds or {}
    local made = { list = {}, bosses = {}, byKey = {}, byId = {}, placeByKey = {} }
    for index, source in ipairs(sources) do
        if open[index] then
            local name = source.name or source.raid
            local place = { key = "raid:" .. source.zone .. (source.wing and (":" .. source.wing) or ""), name = name, zone = source.zone,
                zones = { source.zone }, kind = source.kind == "dungeon" and "dungeon" or "raid", levels = source.levels, bosses = {} }
            for _, zone in ipairs(source.zones or {}) do
                place.zones[#place.zones + 1] = zone
            end
            for _, row in ipairs(source.bosses) do
                local boss = { key = "enc:" .. row[1], id = row[1], name = row[2], raid = name, zone = place.zone, zones = place.zones,
                    place = place.key, dungeon = place.kind == "dungeon" or nil, level = row[3] or nil, type = row[4] or nil,
                    typeFrom = row[4] and row[5] or nil, ids = row[6] or {} }
                if KIND_BY_WORD[kinds[boss.id] or ""] then
                    boss.type, boss.typeFrom = kinds[boss.id], "seen"
                end
                if not made.byKey[boss.key] then
                    place.bosses[#place.bosses + 1] = boss
                    made.bosses[#made.bosses + 1] = boss
                    made.byKey[boss.key] = boss
                    made.byId[boss.id] = boss
                    for _, other in ipairs(boss.ids) do
                        made.byId[other] = made.byId[other] or boss
                    end
                end
            end
            if #place.bosses > 0 and not made.placeByKey[place.key] then
                made.list[#made.list + 1] = place
                made.placeByKey[place.key] = place
            end
        end
    end
    places, placesPrint = made, print
    return made
end

-- Every boss that can be a target, place by place (a list of the addon's own: not yours to change).
function Loadout.Bosses()
    return allPlaces().bosses
end

-- A WHOLE RAID AS THE TARGET (the user, 2026-12-22: "one key thing about LL osrs is to be able to sim for a
-- boss or raid ... be able to sim for a raid" - asked how its bosses come together: "one set for raid w/
-- swaps just like osrs"). Its key is "raid:<zone>". Every boss is then worked out with ITS OWN numbers -
-- the fight's length (typed, or your kills), armor, resistance, what it hits with, what the set must reach
-- - and the raid's number is theirs by the length of each fight. One set is worn for all of them; what a
-- boss wants beside it is a swap, and only so many pieces are carried for swaps (Loadout.Swaps).
-- The raids that are open: { { key, name, zone, bosses = { ... as Loadout.Bosses ... } }, ... }
-- (and the dungeons, since 2026-12-22: a dungeon whole is the same sum - see Loadout.Places' note above)
function Loadout.Raids()
    return allPlaces().list
end

local function raidOf(key)
    if type(key) ~= "string" or not string.find(key, "^raid:%d+") then
        return nil
    end
    return allPlaces().placeByKey[key]
end

-- the boss the sums are made against while a whole raid is the target (Loadout.Compute), and what the
-- set must reach there, and how long its fight lasts, in place of that boss's own
local bossAs, needsAs, fightAs

-- IN THE BACKGROUND (Job.lua; the user, 2026-12-28: "we need to urgently learn how to background processes
-- and not have them take up the main ui"). The window works a set out as a job: in slices of a few
-- milliseconds, a frame apart. Between two pieces of a sum - two bosses of a raid, the gathering and the
-- search - the sum may stop here until the next frame. While it is stopped, whom it was being made for
-- (the role, the boss) is put away, so that anything worked out meanwhile - a slash command, the report - is
-- made for what is really chosen; and "the last view" is the last finished one, never a half-made one.
-- Called straight (no job), this does nothing: the sum runs whole, as it always did.
local settled -- the last view a sum finished with (not one made for another role's tab)
local stageClock -- when the stage being timed began (mark, below): a stop in the background is not its time
local mark -- (below: the time since the last mark is that stage's)
local function breathe(tag)
    if not ns.Job or not ns.Job.Inside() then
        return
    end
    local before = stageClock and type(_G.debugprofilestop) == "function" and ns.Number(_G.debugprofilestop) or nil
    local role, boss, needs, fight, last, why = roleAs, bossAs, needsAs, fightAs, Loadout.last, Loadout.modelWhy
    roleAs, bossAs, needsAs, fightAs = nil, nil, nil, nil
    Loadout.last = settled
    ns.Job.Breathe(tag)
    roleAs, bossAs, needsAs, fightAs = role, boss, needs, fight
    Loadout.last, Loadout.modelWhy = last, why
    local after = before and ns.Number(_G.debugprofilestop) or nil
    if after and stageClock then
        stageClock = stageClock + (after - before) -- (the frames it waited are nobody's stage)
    end
end
Loadout.Breathe = breathe

-- A job was dropped, or broke: nothing is being made for another role or boss any more.
function Loadout.Abandon()
    roleAs, bossAs, needsAs, fightAs = nil, nil, nil, nil
    ns.reading = nil
    Loadout.last = settled
    Loadout.progress = nil
end

-- fn(), and whether it ran through: guarded where the sum runs straight; inside a job it is called plainly -
-- the game's coroutines cannot stop inside a pcall - and an error is the job's (Loadout.Abandon tidies up)
local function guarded(fn)
    if ns.Job and ns.Job.Inside() then
        return true, fn()
    end
    return pcall(fn)
end

local function bossOf(key)
    if type(key) ~= "string" then
        return nil
    end
    return allPlaces().byKey[key]
end

-- what was typed for a boss: { armor, resist = {}, fight } - one record a boss, for every role of this character
local function bossStore(id)
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return { resist = {} }
    end
    if type(cdb.bosses) ~= "table" then
        cdb.bosses = {}
    end
    if type(cdb.bosses[id]) ~= "table" then
        cdb.bosses[id] = {}
    end
    if type(cdb.bosses[id].resist) ~= "table" then
        cdb.bosses[id].resist = {}
    end
    return cdb.bosses[id]
end

-- where the numbers typed for the target in use are kept: the boss's own record, else the role's
local function numbersStore()
    local kept = targetStore()
    local boss = bossOf(bossAs or kept.key)
    return boss and bossStore(boss.id) or kept, boss
end

-- The raid that is the target as a whole - nil while a boss of it, or anything else, is.
function Loadout.Raid()
    if bossAs then
        return nil
    end
    return raidOf(targetStore().key)
end

-- How many pieces are carried for swaps: yours where you typed one, else Loadout.SWAPS - no limit (the
-- user, 2026-12-22: "can we also just assume unlimited (infinity symbol) swaps unless specified lower";
-- it was four until then). Kept with the character.
Loadout.SWAPS, Loadout.SWAPS_MOST = math.huge, 16
function Loadout.Swaps()
    local kept = type(ns.cdb) == "table" and ns.cdb.swaps or nil
    if type(kept) == "number" then
        return kept, true -- (Loadout.SetSwaps keeps it whole, and between none and the most)
    end
    return Loadout.SWAPS, false
end

-- nil, or less than none: back to the usual. Returns what holds.
function Loadout.SetSwaps(count)
    if type(ns.cdb) == "table" then
        ns.cdb.swaps = type(count) == "number" and count >= 0 and math.min(Loadout.SWAPS_MOST, math.floor(count)) or nil
        ns:Fire("CHOICE_CHANGED")
    end
    return (Loadout.Swaps())
end

------------------------------------------------------------------------
-- KILL TIMES (the user, 2026-12-20: "Add kill times"). The client says when a boss fight begins and when
-- it ends (ENCOUNTER_START / ENCOUNTER_END - not the combat log): the length of a KILL of a boss on the
-- list is kept with that boss, the last five of them, and the middle one is that boss's fight length
-- until you type your own. A wipe is no kill; a fight whose beginning was not heard has no length.
-- Whatever the client handed over is checked before it is looked at: a secret id or outcome is no kill.
-- The last twelve ends heard are kept as they came (cdb.encounters), for the saved report: it shows
-- whether the ids on the list are the ones the client says.
------------------------------------------------------------------------
Loadout.KILLS_KEPT = 5
local HEARD_KEPT = 12
local pull -- { id, at }: the boss fight the client said began

-- (a boss fight can have more than one id - the client's builds differ: any of them is that boss)
local function bossById(id)
    return allPlaces().byId[id]
end

------------------------------------------------------------------------
-- A PLACE FOR EVERY BOSS (the user, 2026-12-31: "for my hyjal setting i'm not seeing it switch in boots that
-- get +20 spell power in snowy areas ... i just want to make sure that for the fights that are in mountains
-- - we are considering mountain bonuses, for the wing in underground we aren't considering forest bonus";
-- his pick: "Learn at the pull + let me set it"). The game's tables give a raid ONE area (Hyjal Summit:
-- Forest and Mountainous) and, beside it, sub-areas with biomes of their own that no table names or ties to
-- a boss. So a boss's place is
--   * what you SET on its tab: db.bossPlacePicks[id] = a biome's key | "none" | "raid" (the raid's, whatever
--     was learned);
--   * else what was LEARNED: the biomes the other addon told where you stood when its fight began -
--     db.bossPlaces[id] = { biomes = { keys }, zones = { ids }, on = the day } - then the shipped list;
--   * else the raid's.
-- Kept with the account: a fact about the boss, not about a character. A biome you picked yourself for the
-- whole set (Loadout.SetPlace) stands over all of it.
------------------------------------------------------------------------
Loadout.BOSS_PLACES = {} -- [encounter id] = { biomes = { "snowy", "cave" } }: shipped - what players' pulls taught

local function placeStore(name)
    if type(ns.db) ~= "table" then
        return nil
    end
    ns.db[name] = type(ns.db[name]) == "table" and ns.db[name] or {}
    return ns.db[name]
end

-- your pick for a boss: a biome's key, "none", "raid" - nil: none (what was learned, else the raid's)
function Loadout.BossPlacePick(id)
    local picks = type(ns.db) == "table" and type(ns.db.bossPlacePicks) == "table" and ns.db.bossPlacePicks or nil
    local pick = picks and picks[id]
    if pick == "raid" or pick == "none" then
        return pick
    end
    if type(pick) == "string" and pick ~= "here" and ns.Place.Of(pick) then
        return pick
    end
    return nil
end

-- pick: a biome's key, "none", "raid"; anything else takes the pick off
function Loadout.SetBossPlace(id, pick)
    local picks = placeStore("bossPlacePicks")
    if not picks or type(id) ~= "number" then
        return
    end
    local known = pick == "raid" or pick == "none" or (type(pick) == "string" and pick ~= "here" and ns.Place.Of(pick) ~= nil)
    local to = known and pick or nil
    if picks[id] ~= to then
        picks[id] = to
        ns:Fire("CHOICE_CHANGED")
    end
end

-- what a pull taught of a boss's place: { biomes = { keys }, zones = { ids }, on } - yours, then the shipped
function Loadout.BossPlaceLearned(id)
    local kept = type(ns.db) == "table" and type(ns.db.bossPlaces) == "table" and ns.db.bossPlaces[id] or nil
    if type(kept) == "table" and type(kept.biomes) == "table" then
        return kept
    end
    local shipped = Loadout.BOSS_PLACES[id]
    return type(shipped) == "table" and type(shipped.biomes) == "table" and shipped or nil
end

-- The place of a boss's fight, and where it is from:
--   place, "set"      your pick on its tab (false: "No place")
--   place, "learned"  where you stood at its pull
--   nil, "raid"       nothing of its own: its raid's place counts
function Loadout.BossPlace(id)
    local pick = Loadout.BossPlacePick(id)
    if pick == "none" then
        return false, "set"
    elseif pick == "raid" then
        return nil, "raid"
    elseif pick then
        return ns.Place.Of(pick), "set"
    end
    local learned = Loadout.BossPlaceLearned(id)
    local place = learned and ns.Place.From(learned.biomes, learned.zones) or nil
    if place then
        return place, "learned"
    end
    return nil, "raid"
end

-- a boss's own place as one word for telling fights apart ("" where the raid's counts)
function Loadout.BossPlaceKey(id)
    if Loadout.PlaceChoice() ~= "here" then
        return ""
    end
    local place, from = Loadout.BossPlace(id)
    if from == "raid" then
        return ""
    end
    local parts = {}
    for key in pairs(place and place.biomes or {}) do
        parts[#parts + 1] = tostring(key)
    end
    for zone in pairs(place and place.zones or {}) do
        parts[#parts + 1] = tostring(zone)
    end
    table.sort(parts)
    return from .. ":" .. table.concat(parts, ",")
end

-- the raid's own place, in words, for a boss of it ("Forest, Mountain")
function Loadout.RaidPlaceWords(id)
    local boss = bossById(id)
    local place = boss and areaPlace({ zone = boss.zone, zones = boss.zones }) or nil
    return place and place.text ~= "" and place.text or (place == false and "not told: update AKForeverBiomes" or "no bonus of a place")
end

-- At a pull: the biomes told where you stand are kept for the boss. True where something new was learned.
-- A place that is not told teaches nothing: the other addon may simply not know the room.
function Loadout.LearnBossPlace(id)
    local here = ns.Place.Of("here")
    if type(id) ~= "number" or type(here) ~= "table" then
        return false
    end
    local keys, zones = {}, {}
    for key, on in pairs(type(here.biomes) == "table" and here.biomes or {}) do
        if on == true and type(key) == "string" then
            keys[#keys + 1] = key
        end
    end
    for zone, on in pairs(type(here.zones) == "table" and here.zones or {}) do
        if on == true and type(zone) == "number" then
            zones[#zones + 1] = zone
        end
    end
    table.sort(keys)
    table.sort(zones)
    if #keys == 0 and #zones == 0 then
        Loadout.stats.placeNotTold = (Loadout.stats.placeNotTold or 0) + 1
        return false
    end
    local store = placeStore("bossPlaces")
    if not store then
        return false
    end
    local kept = store[id]
    if type(kept) == "table" and type(kept.biomes) == "table" and table.concat(kept.biomes, ",") == table.concat(keys, ",")
        and table.concat(type(kept.zones) == "table" and kept.zones or {}, ",") == table.concat(zones, ",") then
        return false
    end
    store[id] = { biomes = keys, zones = zones, on = type(date) == "function" and date("%Y-%m-%d") or "" }
    return true
end

-- the kills kept for a boss, in seconds, the newest last (a list of its own: yours to change)
function Loadout.Kills(id)
    local list = {}
    local cdb = ns.cdb
    local kept = type(cdb) == "table" and type(cdb.bosses) == "table" and cdb.bosses[id] or nil
    for _, seconds in ipairs(type(kept) == "table" and type(kept.kills) == "table" and kept.kills or {}) do
        if type(seconds) == "number" and seconds > 0 then
            list[#list + 1] = seconds
        end
    end
    return list
end

-- the middle one of a boss's kills, in seconds (two in the middle: halfway), and how many there are -
-- nil where there is none
function Loadout.KillTime(id)
    local list = Loadout.Kills(id)
    local count = #list
    if count == 0 then
        return nil
    end
    table.sort(list)
    local half = math.floor(count / 2)
    if count % 2 == 1 then
        return list[half + 1], count
    end
    return math.floor((list[half] + list[half + 1]) / 2 + 0.5), count
end

-- a boss's kills are forgotten; how many there were
function Loadout.ForgetKills(id)
    local count = #Loadout.Kills(id)
    if count > 0 then
        bossStore(id).kills = nil
        ns:Fire("CHOICE_CHANGED")
    end
    return count
end

local function heard(entry)
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return
    end
    if type(cdb.encounters) ~= "table" then
        cdb.encounters = {}
    end
    local list = cdb.encounters
    list[#list + 1] = entry
    while #list > HEARD_KEPT do
        table.remove(list, 1)
    end
end

local function minutes(seconds)
    return ns.Window and ns.Window.Minutes(seconds) or (seconds .. " sec")
end

ns:On("ENCOUNTER_START", function(_, encounterID)
    local id = ns.ReadableNumber(encounterID)
    pull = id and { id = id, at = GetTime() } or nil
    -- the boss's kind, where the client says it in words that can be read: kept, and it goes before the list's
    local boss = id and bossById(id) or nil
    local word = boss and ns.ReadableString(ns.First(_G.UnitCreatureType, "boss1")) or nil
    local kind = word and KIND_BY_WORD[string.lower(word)] or nil
    if kind and type(ns.db) == "table" then
        ns.db.bossKinds = type(ns.db.bossKinds) == "table" and ns.db.bossKinds or {}
        if ns.db.bossKinds[boss.id] ~= kind then
            ns.db.bossKinds[boss.id] = kind
            learned = learned + 1
            ns:Fire("CHOICE_CHANGED")
        end
    end
    -- where the fight is: the biomes you stand in as it begins (Loadout.BossPlace)
    if boss and Loadout.LearnBossPlace(boss.id) then
        ns:Fire("CHOICE_CHANGED")
    end
end)

ns:On("ENCOUNTER_END", function(_, encounterID, encounterName, _, _, success)
    local began = pull
    pull = nil
    local id = ns.ReadableNumber(encounterID)
    local won = ns.ReadableNumber(success) == 1
    local seconds = began and id and began.id == id and math.floor(GetTime() - began.at + 0.5) or nil
    local boss = id and bossById(id) or nil
    heard({ id = id or false, name = ns.ReadableString(encounterName) or false, seconds = seconds or false, won = won, known = boss ~= nil })
    if not (boss and won and seconds and seconds >= 1) then
        return
    end
    id = boss.id -- (the one its numbers are kept under)
    local kills = Loadout.Kills(id)
    kills[#kills + 1] = seconds
    while #kills > Loadout.KILLS_KEPT do
        table.remove(kills, 1)
    end
    local kept = bossStore(id)
    kept.kills = kills
    ns:Print(boss.name .. " down in " .. minutes(seconds) .. (type(kept.fight) == "number"
        and (" (the " .. minutes(kept.fight) .. " you typed stays: '/ll fight off' takes your kills).")
        or ": kept as that fight's length."))
    ns:Fire("CHOICE_CHANGED")
end)

-- what the set must reach of one kind ("fire", ..., "defense") for the target in use; nil: nothing
function Loadout.Need(kind)
    if needsAs then
        return needsAs[kind] -- (a raid's sums: all its bosses ask, of one set)
    end
    if Loadout.Raid() then
        return nil -- what a boss asks is the boss's own
    end
    local need = numbersStore().need
    local points = type(need) == "table" and need[kind] or nil
    return type(points) == "number" and points > 0 and points or nil
end

-- your own number for it (nil, 0 or less: taken back); false for a kind there is none of
function Loadout.SetNeed(kind, points)
    if not Loadout.NEED_NAMES[kind] or Loadout.Raid() then
        return false
    end
    local kept = numbersStore()
    if type(kept.need) ~= "table" then
        kept.need = {}
    end
    kept.need[kind] = type(points) == "number" and points > 0 and points or nil
    ns:Fire("CHOICE_CHANGED")
    return true
end

-- PHYSICAL OR MAGIC (the user, 2026-12-21: "Physical vs magic fights"; 2026-12-22: "Build both"). A
-- fight can be marked by what it hits with: "physical" or "magic" - kept with the boss when the target
-- is one, else with the role's target, like its armor. It counts where survival is in the set's number:
-- a tank's set (not marked: a tank is taken to be hit, all of it physical) and any set against a player
-- (not marked: half of each). On a magic fight armor, dodge, parry, block and defense stop nothing.
Loadout.HITS = { physical = "physical", magic = "magic" }

function Loadout.Hits()
    if Loadout.Raid() then
        return nil
    end
    local hits = numbersStore().hits
    return Loadout.HITS[hits or ""] and hits or nil
end

-- "physical" | "magic"; nil: not marked. False for a word that is neither.
function Loadout.SetHits(kind)
    if (kind ~= nil and not Loadout.HITS[kind]) or Loadout.Raid() then
        return false
    end
    numbersStore().hits = kind
    ns:Fire("CHOICE_CHANGED")
    return true
end

-- does the mark change this view's number: a tank's by the attack table, or a set against a player
function Loadout.HitsCount(view)
    return type(view) == "table" and view.ready == true
        and (view.tank ~= nil or (type(view.model) == "table" and view.model.survival ~= nil)) or false
end

-- all a role's set must reach: { { kind, want }, ... } in the kinds' order (a defense: a tank's alone)
function Loadout.Needs(roleKey)
    local list = {}
    for _, kind in ipairs(Loadout.NEED_KINDS) do
        local want = Loadout.Need(kind)
        if want and (kind ~= "defense" or Loadout.TANKS[roleKey or ""]) then
            list[#list + 1] = { kind = kind, want = want }
        end
    end
    return list
end

-- what the character sheet says you have of it now, as you stand (worn pieces, buffs and all); nil where
-- the client does not tell
function Loadout.Standing(kind)
    if kind == "defense" then
        local told = ns.Readable(_G.UnitDefense, "player")
        local base = told and type(told[1]) == "number" and told[1] or nil
        return base and (base + (type(told[2]) == "number" and told[2] or 0)) or nil
    end
    local told = SCHOOL_INDEX[kind] and ns.Readable(_G.UnitResistance, "player", SCHOOL_INDEX[kind]) or nil
    if not told then
        return nil
    end
    return type(told[2]) == "number" and told[2] or (type(told[1]) == "number" and told[1] or nil)
end

-- the armor Classic's mobs usually have at a level above yours (a starting value: type your own)
function Loadout.PresetArmor(offset, level)
    level = type(level) == "number" and level or 60
    if offset >= 3 then
        return math.floor(3731 * (level + 3) / 63 + 0.5)
    end
    return math.floor(51.25 * (level + offset) + 0.5)
end

-- The target as it stands: { key, label, offset, armor, armorFrom = "preset" | "typed" | "target",
-- resist = { [school] = points }, typedResist = the one number typed for every school (or nil),
-- fight = seconds, fightFrom = "typed" | "kills" (the middle of your kills of this boss) | "preset",
-- killTime = that middle and kills = how many, for a boss you have killed }
function Loadout.Target(level)
    local kept = targetStore()
    local numbers, boss = numbersStore()
    local raid = Loadout.Raid()
    if raid then
        numbers = { resist = {} } -- a whole raid has no numbers of its own: each boss has its own
    end
    local preset = Loadout.TARGETS[1]
    for _, choice in ipairs(Loadout.TARGETS) do
        if choice.key == kept.key then
            preset = choice
        end
    end
    local mine = kept.key == "mine" and type(kept.mine) == "table" and kept.mine or nil
    -- a healer's target is a fight in PvE or players: an enemy of some level, or the one you read, is the first
    if ns.Worth.BaseOf(Loadout.RoleKey()) == "healer" and not preset.player then
        preset, mine = Loadout.TARGETS[1], nil
    end
    local spec = { key = mine and "mine" or preset.key, offset = mine and mine.offset or preset.offset, resist = {} }
    spec.label = mine and (mine.label or "your target") or preset.short
    if boss then
        spec.key, spec.offset, spec.label, spec.boss, spec.raid, spec.zone = boss.key, 3, boss.name, boss.id, boss.raid, boss.zone
        spec.zones, spec.dungeon, spec.kind, spec.kindFrom, spec.bossLevel = boss.zones, boss.dungeon, boss.type, boss.typeFrom, boss.level
        spec.place = boss.place
        if boss.level then -- its own level against yours: the model knows 0 to 3 levels above you
            local mine = type(level) == "number" and level or ns.Level() or 60
            spec.offset = math.max(0, math.min(3, boss.level - mine))
        end
        preset = Loadout.TARGETS[1]
    elseif raid then
        spec.key, spec.offset, spec.raid, spec.whole, spec.zone, spec.zones = raid.key, 3, raid.name, true, raid.zone, raid.zones
        spec.dungeon, spec.place = raid.kind == "dungeon" or nil, raid.key
        spec.label = raid.name .. ", the whole " .. raid.kind
        preset = Loadout.TARGETS[1]
    end
    local typed = type(numbers.fight) == "number" and numbers.fight or nil
    if boss then
        spec.killTime, spec.kills = Loadout.KillTime(boss.id)
    end
    spec.fight = math.max(ns.Model.FIGHT_MIN, math.min(ns.Model.FIGHT_MAX,
        fightAs or typed or spec.killTime or (boss and boss.dungeon and Loadout.DUNGEON_FIGHT) or Loadout.FIGHT))
    spec.fightFrom = typed and "typed" or spec.killTime and "kills" or "preset"
    spec.armor, spec.armorFrom = Loadout.PresetArmor(spec.offset, level), "preset"
    if not mine and preset.player then
        spec.player, spec.survival = true, preset.survival
        spec.armor = math.floor(Loadout.PLAYER_ARMOR * (type(level) == "number" and level or 60) / 60 + 0.5)
    end
    if mine and type(mine.armor) == "number" then
        spec.armor, spec.armorFrom = mine.armor, "target"
    end
    if type(numbers.armor) == "number" then
        spec.armor, spec.armorFrom = numbers.armor, "typed"
    end
    spec.typedResist = type(numbers.resist.all) == "number" and numbers.resist.all or nil
    for school in pairs(SCHOOL_INDEX) do
        local own = type(numbers.resist[school]) == "number" and numbers.resist[school] or nil
        local told = mine and type(mine.resist) == "table" and type(mine.resist[school]) == "number" and mine.resist[school] or nil
        spec.resist[school] = own or spec.typedResist or told or 0
    end
    spec.hits = Loadout.HITS[numbers.hits or ""] and numbers.hits or nil
    spec.physical = spec.hits == "physical" and 1 or (spec.hits == "magic" and 0 or nil)
    return spec
end

-- a preset by its key; what was typed for the target before goes with that target
function Loadout.SetTargetKey(key)
    local kept = targetStore()
    if bossOf(key) or raidOf(key) then
        kept.key = key -- what was typed for a boss is the boss's own: nothing is taken back
        ns:Fire("CHOICE_CHANGED")
        return true
    end
    for _, choice in ipairs(Loadout.TARGETS) do
        if choice.key == key then
            kept.key, kept.armor, kept.resist, kept.hits = key, nil, {}, nil
            ns:Fire("CHOICE_CHANGED")
            return true
        end
    end
    return false
end

-- your own armor for the target (nil: back to the preset's or the target's own)
function Loadout.SetTargetArmor(armor)
    if Loadout.Raid() then
        return false -- a boss's own, typed with that boss picked
    end
    local kept = numbersStore()
    kept.armor = type(armor) == "number" and armor >= 0 and armor or nil
    ns:Fire("CHOICE_CHANGED")
end

-- how long the fight lasts, in seconds (nil: back to your kills of the boss, else the usual three
-- minutes); kept with the boss when the target is one, else with the role
function Loadout.SetFight(seconds)
    if Loadout.Raid() then
        return false
    end
    local kept = numbersStore()
    if type(seconds) == "number" and seconds > 0 then
        kept.fight = math.max(ns.Model.FIGHT_MIN, math.min(ns.Model.FIGHT_MAX, seconds))
    else
        kept.fight = nil
    end
    ns:Fire("CHOICE_CHANGED")
    return kept.fight
end

-- your own resistance for the target: to one school, or (school nil) to every one; nil takes it back
function Loadout.SetTargetResist(school, points)
    if Loadout.Raid() then
        return false
    end
    local kept = numbersStore()
    points = type(points) == "number" and points >= 0 and points or nil
    if school == nil then
        kept.resist = { all = points }
    elseif SCHOOL_INDEX[school] then
        kept.resist[school] = points
    else
        return false
    end
    ns:Fire("CHOICE_CHANGED")
    return true
end

-- "Your target": what the client tells of the enemy you have targeted. Returns true and what it read
-- ({ label, offset, level, armor, resist, told = { armor, resist } }), or false and why not.
function Loadout.ReadTarget()
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return false, "Out of combat only: the client keeps a target's numbers to itself in a fight."
    end
    if ns.First(_G.UnitExists, "target") ~= true or ns.First(_G.UnitCanAttack, "player", "target") ~= true then
        return false, "Target an enemy first."
    end
    local mine, own = ns.Level() or 60, ns.Number(_G.UnitLevel, "target")
    if not own then
        return false, "The client did not tell the target's level."
    end
    local read = { level = own, resist = {}, told = { armor = false, resist = false } }
    -- a boss tells -1 (a skull): three levels up, as the sheet counts it; below you counts as your level
    read.offset = own < 0 and 3 or math.max(0, math.min(3, own - mine))
    local name = ns.ReadableString(ns.First(_G.UnitName, "target"))
    read.label = name or (own < 0 and "your target, a boss" or ("your target, level " .. own))
    local armor = ns.Readable(_G.UnitArmor, "target")
    local effective = armor and (type(armor[2]) == "number" and armor[2] or armor[1])
    if type(effective) == "number" and effective > 0 then
        read.armor, read.told.armor = effective, true
    end
    for school, index in pairs(SCHOOL_INDEX) do
        local answer = ns.Readable(_G.UnitResistance, "target", index)
        local points = answer and (type(answer[2]) == "number" and answer[2] or answer[1])
        -- (0 to every question is how the client answers when it does not tell: measured 2026-12-14 on
        -- elites and a world boss, whose armor came back 0 as well)
        if type(points) == "number" and points > 0 then
            read.told.resist = true
            read.resist[school] = points
        end
    end
    local kept = targetStore()
    kept.key, kept.armor, kept.resist = "mine", nil, {}
    kept.mine = { offset = read.offset, level = own, armor = read.armor, resist = read.resist, label = read.label, told = read.told }
    ns:Fire("CHOICE_CHANGED")
    return true, read
end

-- what the window's menu offers, and the key in use
function Loadout.TargetChoices()
    local kept = targetStore()
    local choices = {}
    -- a heal lands on a friend: for a healer the only question is whether your own survival counts
    -- The raids and the dungeons, each a branch of "Raids" / "Dungeons" (`under`: the menu's path): the
    -- place whole first (the user, 2026-12-22: "the 'whole raid' options ... should be in the dropdown with
    -- the individual bosses not the level above"), then its bosses. `label`: the words on the target's row.
    -- A dungeon says its levels; one that is not for your level is dimmed (`dim`).
    local function bosses()
        local mine = ns.Level() or 60
        for _, place in ipairs(Loadout.Raids()) do
            local dungeon = place.kind == "dungeon"
            local levels = dungeon and type(place.levels) == "table" and place.levels or nil
            local branch = place.name .. (levels and levels[1] and (" (" .. levels[1] .. "-" .. tostring(levels[2] or levels[1]) .. ")") or "")
            local under = { dungeon and "Dungeons" or "Raids", branch }
            local dim = levels and levels[1] and (mine < levels[1] or mine > (levels[2] or levels[1])) or nil
            -- `whole`: the choice a click on the place's OWN line makes (the user, 2026-12-30: "the specific
            -- dungeon itself should be clickable and have the same effect") - the place whole; its one boss
            -- where it has but one
            if #place.bosses > 1 then
                choices[#choices + 1] = { key = place.key, text = "The whole " .. place.kind, under = under, dim = dim,
                    label = place.name .. " - the whole " .. place.kind, whole = true }
            end
            for _, boss in ipairs(place.bosses) do
                choices[#choices + 1] = { key = boss.key, text = boss.name, under = under, dim = dim, label = boss.name .. " - " .. place.name,
                    whole = #place.bosses == 1 or nil }
            end
        end
        return choices
    end
    if ns.Worth.BaseOf(Loadout.RoleKey()) == "healer" then
        for _, choice in ipairs(Loadout.TARGETS) do
            if choice.key == "boss" or choice.player then
                choices[#choices + 1] = { key = choice.key, text = choice.healer }
            end
        end
        return bosses() -- a heal lands on a friend, but how long the fight lasts is the boss's
    end
    for _, choice in ipairs(Loadout.TARGETS) do
        choices[#choices + 1] = { key = choice.key, text = choice.text }
    end
    local mine = type(kept.mine) == "table" and kept.mine or nil
    choices[#choices + 1] = { key = "mine", text = mine and kept.key == "mine" and ("Your target: " .. tostring(mine.label)) or "The enemy you have targeted now (read it)" }
    return bosses()
end

function Loadout.TargetKey()
    return Loadout.Target().key
end

-- a pick of the menu: a preset, or "mine" - which reads the enemy you have targeted now
function Loadout.ChooseTarget(key)
    if key == "mine" then
        local ok, why = Loadout.ReadTarget()
        if not ok then
            ns:Print(why)
        end
        return ok
    end
    return Loadout.SetTargetKey(key)
end

-- MINE / BIS (the user, 2026-12-22: "another signature thing missing is mine / bis buttons. to be able to see
-- bis (at this level/spec in this env against this type of monster)" - asked what it is made of: "All I
-- could get now"; and what the window shows: "The BiS set in the slots"). "mine": the best set of what you
-- have. "bis": the best set of what you have AND everything of the game's list you could go and get now
-- (Upgrades.Bis) - for the role, the target, the place and the kind in use. For this session only: the
-- window opens on what is yours. (Not the "Gear from" a place of the same day, which he threw out: that
-- was a set out of the places you picked.)
local mode = "mine"
function Loadout.Mode()
    return mode
end

function Loadout.SetMode(to)
    if to ~= "mine" and to ~= "bis" then
        return false
    end
    if to == "mine" and ns.as and not ns.as.gear then
        return false -- a built character owns nothing: BiS only (the user, 2026-12-28) - but for a player's own gear
    end
    if to ~= mode then
        mode = to
        ns:Fire("CHOICE_CHANGED")
    end
    return true
end

-- THE BANK, IN OR OUT (the user, 2026-12-29: "a toggle for bank items being included or not because sometimes
-- its nice to see you have an improvement in your bank and others you just want whats available in bags").
-- In - where nothing is said - the bank's pieces are in the set like what you carry (his pick of
-- 2026-12-28). Out: the set is what you wear and carry, and a slot names what the bank has that is better
-- (row.bank). The switch alone decides: an open bank changes nothing. BiS counts the bank either way - it is
-- the best of everything, and what lies in the bank is yours. Kept with the character (cdb.useBank = false).
function Loadout.UseBank()
    return not (type(ns.cdb) == "table" and ns.cdb.useBank == false)
end

function Loadout.SetUseBank(on)
    if type(ns.cdb) ~= "table" then
        return
    end
    local was = Loadout.UseBank()
    if on == false then
        ns.cdb.useBank = false
    else
        ns.cdb.useBank = nil
    end
    if was ~= Loadout.UseBank() then
        ns:Fire("CHOICE_CHANGED")
    end
end

-- With the bank out: on each slot's row the bank's best piece for it, where it beats the set's - row.bank =
-- { name, gain }. Of two rings or trinkets the lesser of the two picks is the one to beat, and a piece is
-- named once; a two-hander has to beat both hands.
function Loadout.BankNotes(view, banked)
    if type(view.worth) ~= "function" or #banked == 0 then
        return
    end
    local rows = {}
    for _, row in ipairs(view.rows) do
        rows[row.slot] = row
    end
    local TWIN = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }
    local named = {}
    for _, row in ipairs(view.rows) do
        local slot = row.slot
        local twin = TWIN[slot] and rows[TWIN[slot]] or nil
        -- (of a pair: only the slot whose pick is the lesser - the first of two that are as good)
        local lesser = not twin or (row.pickScore or 0) < (twin.pickScore or 0) or ((row.pickScore or 0) == (twin.pickScore or 0) and slot < twin.slot)
        local hand = (slot == 16 and "main") or (slot == 17 and "off") or (slot == 18 and "ranged") or nil
        local best
        for _, candidate in ipairs(lesser and banked or {}) do
            local piece = candidate.piece
            local kind = ns.Search.HANDS[piece.equipLoc or ""]
            if not named[candidate] and Loadout.FitsSlot(piece.equipLoc, slot) and not (slot == 17 and kind == "either" and not view.dualWield) then
                local beat = row.pickScore or 0
                if kind == "two" then
                    beat = beat + ((rows[17] and not rows[17].comesOff and rows[17].pickScore) or 0)
                end
                local gain = view.worth(candidate, hand).score - beat
                if gain > 0.0001 and (not best or gain > best.gain) then
                    best = { name = tostring(piece.name), gain = gain, candidate = candidate }
                end
            end
        end
        if best then
            named[best.candidate] = true
            row.bank = { name = best.name, gain = best.gain }
        end
    end
end

-- A LEVEL TO STOP AT (the user, 2026-12-22: "can we allow a 'max level' for <60 so that twinks aren't seeing
-- lvl 20 gear or something. maybe a way to show nothing overleveled"). Below the highest level there is,
-- a level of your own choosing: the lists hold nothing that needs more - your own level for a character
-- that stays where it is (nothing overleveled at all), a higher one to plan for the level you stop at. It
-- takes the place of the five levels listed in grey (Upgrades.lua). Kept with the character.
function Loadout.HighestLevel()
    return ns.Number(_G.GetMaxPlayerLevel) or 60
end

-- is there anything above you to leave out: false at the highest level (and where the level is not told)
function Loadout.CanCapLevel()
    local mine = ns.Level()
    return mine ~= nil and mine < Loadout.HighestLevel()
end

function Loadout.MaxLevel()
    local kept = type(ns.cdb) == "table" and ns.cdb.maxLevel or nil
    if type(kept) ~= "number" or not Loadout.CanCapLevel() then
        return nil
    end
    return kept
end

-- a whole level from 1 up (no higher than the highest; one below your own counts as your own), or nil:
-- back to the five levels. False where it is no level, or nothing is above you.
function Loadout.SetMaxLevel(level)
    if type(ns.cdb) ~= "table" then
        return false
    end
    if level ~= nil then
        if type(level) ~= "number" or level < 1 or level ~= math.floor(level) or not Loadout.CanCapLevel() then
            return false
        end
        level = math.min(level, Loadout.HighestLevel())
    end
    ns.cdb.maxLevel = level
    ns:Fire("CHOICE_CHANGED")
    return true
end

-- "Against": the kind of monster the set is for. Nil = anything, the default: a bonus that holds only
-- against Undead is then worth nothing (the user, 2026-12-13: "we almost need a type matrix of area in
-- vs monster against ... but should default to generalist").
function Loadout.Against()
    local kept = type(ns.cdb) == "table" and ns.cdb.against or nil
    for _, kind in ipairs(ns.Items.KINDS) do
        if kind.key == kept then
            return kept
        end
    end
    return nil
end

-- WHAT DROPS HERE (the user, 2026-12-22: "let's brainstorm a way to show: upgrades IN this
-- dungeon/instance/raid" - his pick: one list). The place of the target, for Upgrades.Here: { name, zones =
-- { [area] = true } (every area its gear is listed under), others = { [a boss's name, lower case] = true } -
-- the bosses of the OTHER places in the same area (the wings of one dungeon share it): what they drop is not
-- here }. Nil where the target is no place nor a boss of one.
function Loadout.Here()
    local spec = Loadout.Target()
    if not spec.zone then
        return nil
    end
    local here = { name = spec.raid, key = spec.place, zones = {}, others = {} }
    for _, zone in ipairs(spec.zones or { spec.zone }) do
        here.zones[zone] = true
    end
    for _, place in ipairs(allPlaces().list) do
        if place.key ~= spec.place and place.zone == spec.zone then
            for _, boss in ipairs(place.bosses) do
                here.others[string.lower(boss.name)] = true
            end
        end
    end
    return here
end

-- The kind the set is worked out against: yours where you chose one, else the target's own - a boss whose
-- kind is known (the user, 2026-12-22: "based on the location and boss types"). Returns the kind's key (nil:
-- anything) and, where it is the target's, where that is known from ("g", "c", "seen").
function Loadout.AgainstFor()
    local mine = Loadout.Against()
    if mine then
        return mine, nil
    end
    local spec = Loadout.Target()
    if spec.kind and KIND_BY_WORD[spec.kind] then
        return spec.kind, spec.kindFrom or "c"
    end
    return nil, nil
end

function Loadout.SetAgainst(key)
    if type(ns.cdb) == "table" then
        ns.cdb.against = (key ~= "any") and key or nil
        ns:Fire("CHOICE_CHANGED")
    end
end

-- what the window's menu offers: { { key, text }, ... }
function Loadout.AgainstChoices()
    local choices = { { key = "any", text = "Anything" } }
    local theirs
    if not Loadout.Against() then
        theirs = Loadout.AgainstFor()
    end
    for _, kind in ipairs(ns.Items.KINDS) do
        choices[#choices + 1] = { key = kind.key, text = kind.name }
        if kind.key == theirs then
            choices[1].text = kind.name .. " (the target's)" -- nothing chosen: the boss's own kind counts
        end
    end
    return choices
end

-- your own weights for a role: { [output] = number }
function Loadout.Overrides(roleKey)
    local all = type(ns.cdb) == "table" and ns.cdb.weights or nil
    return type(all) == "table" and type(all[roleKey]) == "table" and all[roleKey] or nil
end

function Loadout.SetWeight(roleKey, output, weight)
    if type(ns.cdb) ~= "table" then
        return
    end
    ns.cdb.weights = type(ns.cdb.weights) == "table" and ns.cdb.weights or {}
    ns.cdb.weights[roleKey] = type(ns.cdb.weights[roleKey]) == "table" and ns.cdb.weights[roleKey] or {}
    ns.cdb.weights[roleKey][output] = weight
    ns:Fire("CHOICE_CHANGED")
end

-- "Hit at least": the chance to hit - over the base, as the character sheet says it - the set must
-- reach, kept per role (the user, 2026-12-12: "should be able to opt for a minimum hit rating"). In per
-- cent: a rating on a piece is turned into its per cent at your level first. Nil: no wish.
function Loadout.MinHit(roleKey)
    local all = type(ns.cdb) == "table" and ns.cdb.minHit or nil
    local wish = type(all) == "table" and all[roleKey] or nil
    return type(wish) == "number" and wish > 0 and wish or nil
end

function Loadout.SetMinHit(roleKey, percent)
    if type(ns.cdb) ~= "table" then
        return
    end
    ns.cdb.minHit = type(ns.cdb.minHit) == "table" and ns.cdb.minHit or {}
    ns.cdb.minHit[roleKey] = (type(percent) == "number" and percent > 0) and percent or nil
    ns:Fire("CHOICE_CHANGED")
end

------------------------------------------------------------------------
-- HELD IN THE SET WHATEVER ITS WORTH (the user, 2026-12-29: "pvp doesn't seem to prefer to have a pvp
-- trinket equippeed to break out of stun and such, are there other break-out abilities being missed in pvp
-- gear and consumes"; his picks: "Hold a trinket slot for it", "Label them + let me pin a piece").
--   * AGAINST A PLAYER one trinket slot is held for a trinket of yours that breaks control (Items.Utility:
--     "breakout") - a rule, not a number: nothing is guessed about what a break-out is worth. BiS: one you
--     could get. '/ll pvp trinket off' lets it go (cdb.pvpHold = false).
--   * A PIN: "always wear this" on any slot - the piece is in the set and the rest is built around it. Kept
--     per character, per role tab, and apart for players and for everything else (a Spider Belt pinned
--     against players is not in your raid set): cdb.pins[<role>[":pvp"]][<slot>] = <item id>.
--   * A PIN FOR ITS PLACE: the same, but it holds only where the piece's own bonus of a place counts
--     (cdb.pinPlaces[<scope>][<slot>] = true) - elsewhere the slot is free. In a whole raid it is a swap for
--     the bosses that stand in such a place. The user, 2026-12-31: "for healing i alway use the darkspear
--     trinket for 15 mp5 wheneever i'm in a forest area because that effect is just so good ... i kinda
--     always want to see that on for fights i'm in a forest" - a rule, not a number.
------------------------------------------------------------------------
function Loadout.PvpHold()
    return not (type(ns.cdb) == "table" and ns.cdb.pvpHold == false)
end

function Loadout.SetPvpHold(on)
    if type(ns.cdb) ~= "table" then
        return
    end
    if on == false then
        ns.cdb.pvpHold = false
    else
        ns.cdb.pvpHold = nil
    end
    ns:Fire("CHOICE_CHANGED")
end

function Loadout.PinScope(roleKey)
    return tostring(roleKey or Loadout.RoleKey()) .. (Loadout.Target().player and ":pvp" or "")
end

-- { [inventory slot] = item id }: the pins of the role, against what you stand against now
function Loadout.Pins(roleKey)
    local all = type(ns.cdb) == "table" and type(ns.cdb.pins) == "table" and ns.cdb.pins or nil
    local mine = all and all[Loadout.PinScope(roleKey)]
    return type(mine) == "table" and mine or {}
end

-- { [inventory slot] = true }: the pins of the role that hold only where the piece's place bonus counts
function Loadout.PinPlaces(roleKey)
    local all = type(ns.cdb) == "table" and type(ns.cdb.pinPlaces) == "table" and ns.cdb.pinPlaces or nil
    local mine = all and all[Loadout.PinScope(roleKey)]
    return type(mine) == "table" and mine or {}
end

-- is the slot's pin one for its place?
function Loadout.PinInPlace(slot, roleKey)
    return Loadout.Pins(roleKey)[slot] ~= nil and Loadout.PinPlaces(roleKey)[slot] == true
end

-- pin an item to a slot; id nil: the slot's pin is taken off. slot nil: every pin of this tab.
-- inPlace: it holds only where the piece's own bonus of a place counts.
function Loadout.SetPin(slot, id, roleKey, inPlace)
    if type(ns.cdb) ~= "table" then
        return
    end
    ns.cdb.pins = type(ns.cdb.pins) == "table" and ns.cdb.pins or {}
    ns.cdb.pinPlaces = type(ns.cdb.pinPlaces) == "table" and ns.cdb.pinPlaces or {}
    local scope = Loadout.PinScope(roleKey)
    if slot == nil then
        ns.cdb.pins[scope], ns.cdb.pinPlaces[scope] = nil, nil
    else
        local mine = type(ns.cdb.pins[scope]) == "table" and ns.cdb.pins[scope] or {}
        mine[slot] = type(id) == "number" and id or nil
        ns.cdb.pins[scope] = next(mine) and mine or nil
        local places = type(ns.cdb.pinPlaces[scope]) == "table" and ns.cdb.pinPlaces[scope] or {}
        places[slot] = (mine[slot] ~= nil and inPlace == true) or nil
        ns.cdb.pinPlaces[scope] = next(places) and places or nil
    end
    ns:Fire("CHOICE_CHANGED")
end

-- does a piece of this kind go in that slot?
function Loadout.FitsSlot(equipLoc, slot)
    local S = ns.Search
    if S.SINGLE[equipLoc or ""] then
        return S.SINGLE[equipLoc] == slot
    elseif S.PAIRS[equipLoc or ""] then
        return S.PAIRS[equipLoc][1] == slot or S.PAIRS[equipLoc][2] == slot
    end
    local kind = S.HANDS[equipLoc or ""]
    if kind == "two" or kind == "main" then
        return slot == 16
    elseif kind == "off" then
        return slot == 17
    end
    return kind == "either" and (slot == 16 or slot == 17) or false
end

-- What the search holds (Search.Best's options.held): { [candidate] = its slot | true }, and the pins whose
-- piece is not among what the search may use: { [slot] = item id }. Of several copies the one worn in the
-- slot, then what is with you, then the bank's, last one you would have to get.
local HELD_ORDER = { worn = 1, bags = 2, bank = 3, bis = 5 }
local function heldOf(usable, roleKey, pvp, place)
    local held, missing, taken, idle = {}, {}, {}, {}
    local pins, inPlace = Loadout.Pins(roleKey), Loadout.PinPlaces(roleKey)
    local slots = {}
    for slot in pairs(pins) do
        slots[#slots + 1] = slot
    end
    table.sort(slots)
    local trinkets, breaks = 0, false
    for _, slot in ipairs(slots) do
        local best, bestRank
        for _, candidate in ipairs(usable) do
            if candidate.piece.id == pins[slot] and not taken[candidate] and Loadout.FitsSlot(candidate.piece.equipLoc, slot) then
                local rank = (candidate.source == "worn" and candidate.invSlot == slot) and 0 or (HELD_ORDER[candidate.source] or 4)
                if not best or rank < bestRank then
                    best, bestRank = candidate, rank
                end
            end
        end
        if best and inPlace[slot] and not ns.Place.Check(best.piece, place) then
            idle[slot] = pins[slot] -- (a pin for its place, and this is not it: the slot is free)
        elseif best then
            held[best], taken[best] = slot, true
            if slot == 13 or slot == 14 then
                trinkets = trinkets + 1
                breaks = breaks or Loadout.Breakout(best.piece) ~= nil
            end
        else
            missing[slot] = pins[slot]
        end
    end
    -- against a player: a slot for the break-out trinket, unless a pin holds one already or both slots are pinned
    if pvp and Loadout.PvpHold() and not breaks and trinkets < 2 then
        local best, bestRank
        for _, candidate in ipairs(usable) do
            if candidate.piece.equipLoc == "INVTYPE_TRINKET" and not taken[candidate] and Loadout.Breakout(candidate.piece) then
                local rank = HELD_ORDER[candidate.source] or 4
                if not best or rank < bestRank or (rank == bestRank and tostring(candidate.key) < tostring(best.key)) then
                    best, bestRank = candidate, rank
                end
            end
        end
        if best then
            held[best] = true
        end
    end
    return held, missing, idle
end

-- what a piece does when pressed, in words ("breaks a root (30 min), run speed (5 min)"), or nil
function Loadout.UtilityWords(piece)
    local words = {}
    for _, utility in ipairs(type(piece) == "table" and type(piece.utility) == "table" and piece.utility or {}) do
        words[#words + 1] = utility.words
    end
    return #words > 0 and table.concat(words, ", ") or nil
end

-- The pieces of yours that go in a slot, the one that adds the most first: { { id, name, score, words }, ... }
-- (one of an item; words: what it does when pressed). What a pin can hold in Mine.
function Loadout.Pinnable(view, slot)
    local out, seen = {}, {}
    if type(view) ~= "table" or type(view.worth) ~= "function" then
        return out
    end
    local hand = (slot == 16 and "main") or (slot == 17 and "off") or (slot == 18 and "ranged") or nil
    for _, candidate in ipairs(type(view.usable) == "table" and view.usable or {}) do
        local piece = candidate.piece
        if piece.id and not seen[piece.id] and Loadout.FitsSlot(piece.equipLoc, slot)
            and not (slot == 17 and ns.Search.HANDS[piece.equipLoc or ""] == "either" and not view.dualWield) then
            seen[piece.id] = true
            out[#out + 1] = { id = piece.id, name = tostring(piece.name), score = view.worth(candidate, hand).score, words = Loadout.UtilityWords(piece),
                place = ns.Place.Has(piece) } -- (place: it has a bonus of a place - it can be pinned for it)
        end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then
            return a.score > b.score
        end
        return a.name < b.name
    end)
    return out
end

-- the piece's effect that breaks control (Items.Utility), or nil
function Loadout.Breakout(piece)
    for _, utility in ipairs(type(piece) == "table" and type(piece.utility) == "table" and piece.utility or {}) do
        if utility.kind == "breakout" then
            return utility
        end
    end
    return nil
end

------------------------------------------------------------------------
-- Can this character hold a weapon in the off hand?
------------------------------------------------------------------------
local function dualWield(candidates)
    if ns.as and ns.Built then
        local from = ns.Built.DualFrom(ns.class)
        return from ~= nil and ns.as.level >= from, "a built character: by its class and level"
    end
    local told = ns.First(_G.CanDualWield)
    if told == true or told == false then
        return told, "CanDualWield"
    end
    for _, candidate in ipairs(candidates) do
        if candidate.source == "worn" and candidate.invSlot == 17 and candidate.piece.equipLoc == "INVTYPE_WEAPON" then
            return true, "a weapon is in the off hand"
        end
    end
    return ns.class == "ROGUE", "by class"
end

------------------------------------------------------------------------
-- The view
------------------------------------------------------------------------
local function kindNames(kinds)
    local names = {}
    for _, kind in ipairs(ns.Items.KINDS) do
        if kinds[kind.key] then
            names[#names + 1] = kind.name
        end
    end
    return table.concat(names, " and ")
end

local function noteOf(candidate, placeNote, against, pvp)
    local notes = {}
    local piece = candidate.piece
    if candidate.bis then -- a piece of the BiS set that is not yours: where it is to be had
        notes[#notes + 1] = "get: " .. tostring(candidate.bis.tag) .. ((candidate.bis.words or "") ~= "" and (": " .. candidate.bis.words) or "")
        -- (the enchant it is counted with is the row's own word: row.bisEnchant)
    end
    if placeNote then
        notes[#notes + 1] = placeNote
    end
    for _, entry in ipairs(piece.versus or {}) do
        if type(entry.kinds) == "table" then
            if not entry.kinds[against or ""] then
                notes[#notes + 1] = "a bonus only against " .. kindNames(entry.kinds) .. " - not counted"
            elseif type(entry.adds) ~= "table" then
                notes[#notes + 1] = "a bonus against " .. kindNames(entry.kinds) .. " the number does not count"
            end
        end
    end
    -- against a player what you press is said by what it does ("PvP utility: breaks a root (30 min)"): the
    -- number counts it no more than elsewhere, but there it is why you would wear the piece
    local utility = pvp and type(piece.utility) == "table" and piece.utility or {}
    local others = 0
    for _, line in ipairs(type(piece.uncounted) == "table" and piece.uncounted or {}) do
        local said = false
        for _, entry in ipairs(utility) do
            said = said or entry.text == line
        end
        others = others + (said and 0 or 1)
    end
    if #utility > 0 then
        local words = {}
        for _, entry in ipairs(utility) do
            words[#words + 1] = entry.words
        end
        notes[#notes + 1] = "PvP utility: " .. table.concat(words, ", ")
    end
    if others > 0 then
        notes[#notes + 1] = (others == 1 and "an effect" or (others .. " effects")) .. " not counted"
    end
    if piece.enchantUnread then
        notes[#notes + 1] = "enchant not counted"
    end
    if piece.noStats then
        notes[#notes + 1] = "its stats were not told"
    end
    return #notes > 0 and table.concat(notes, "; ") or nil
end

-- What the model starts from: the state the sheet told (with the weapons you hold taken apart from
-- what the sheet adds to them), the abilities of the role, the effects that are no abilities. Nil - and
-- Loadout.modelWhy says why - for a role the model does not speak for, a sheet that did not tell its
-- numbers, a caster or healer whose spellbook gave nothing to cast.
-- Life Tap, where you know it and have not switched it off ('/ll ability life tap off'):
-- { health, mana, spirit } as its words say (Spells.LifeTap) - nil for everybody else.
function Loadout.LifeTap()
    if not ns.Spells or ns.Spells.Off()["Life Tap"] then
        return nil
    end
    for _, spell in ipairs(ns.Spells.Known()) do
        if spell.name == "Life Tap" then
            return ns.Spells.LifeTap(spell.text)
        end
    end
    return nil
end

-- THE SHEET UNDER ANOTHER TALENT TREE (Talents.lua's what-if). The sheet's numbers hold your real talents:
-- what a what-if tree has more or less of than they is taken to them - never a talent's whole effect.
--   * a stat raised by a per cent: the points the stat would have (rates.<stat> is the sheet's total), and
--     what those points give (Worth.Outputs, with the what-if's own shares);
--   * attack power, spell damage, healing, armor from a share of a stat: the share's difference, of the stat
--     as the sheet has it;
--   * mana and health raised by a per cent; a chance to hit or to crit (Talents.Chances).
-- real, new: Talents.Effects of your tree and of the what-if. Returns the state and the outputs it moved.
local REBASE_SHARES = { ap = "ap", rap = "rap", spell = "spellDamage", heal = "healing", armor = "armor" }
local REBASE_CHANCES = { "meleeCrit", "rangedCrit", "spellCrit", "meleeHit", "rangedHit", "spellHit" }
function Loadout.Rebase(state, rates, real, new)
    real, new = type(real) == "table" and real or ns.Talents.NONE, type(new) == "table" and new or ns.Talents.NONE
    local delta = {}
    local function add(output, amount)
        if type(amount) == "number" and amount ~= 0 then
            delta[output] = (delta[output] or 0) + amount
        end
    end
    local moved, any = {}, false
    for _, stat in ipairs(ns.Talents.STAT_ORDER) do
        local have = rates[stat]
        local was = type(real.stat) == "table" and real.stat[stat] or 1
        local now = type(new.stat) == "table" and new.stat[stat] or 1
        if type(have) == "number" and was > 0 and now ~= was then
            moved[stat], any = have / was * (now - was), true
        end
    end
    if any then
        -- (the points are the stat's own change: weighed with no raise of a stat on top)
        local plain = {}
        for key, value in pairs(new) do
            plain[key] = value
        end
        plain.stat = {}
        for output, amount in pairs(ns.Worth.Outputs({ flat = moved }, rates, plain)) do
            add(output, amount)
        end
    end
    for kind, output in pairs(REBASE_SHARES) do
        for _, stat in ipairs(ns.Talents.STAT_ORDER) do
            local was = type(real[kind]) == "table" and real[kind][stat] or 0
            local now = type(new[kind]) == "table" and new[kind][stat] or 0
            if now ~= was and type(rates[stat]) == "number" then
                add(output, rates[stat] * (now - was))
            end
        end
    end
    for _, pool in ipairs({ { "mana", "manaMax" }, { "health", "health" } }) do
        local was = type(real[pool[1]]) == "number" and real[pool[1]] or 1
        local now = type(new[pool[1]]) == "number" and new[pool[1]] or 1
        if now ~= was and was > 0 and type(state[pool[2]]) == "number" then
            add(pool[1], state[pool[2]] * (now / was - 1))
        end
    end
    for _, output in ipairs(REBASE_CHANCES) do
        add(output, (type(new.chance) == "table" and new.chance[output] or 0) - (type(real.chance) == "table" and real.chance[output] or 0))
    end
    if next(delta) == nil then
        return state, delta
    end
    return ns.Model.Apply(state, delta), delta
end

-- fine: the caller is the set's own sum (computeOne), with nothing between it and the job that a stop cannot
-- cross - only then does this breathe between its pieces, and time each ("state", "spells", "pet", "buffs").
function Loadout.Model(roleKey, rates, all, talents, fine)
    local function piece(name)
        if fine then
            mark(name)
            breathe(name)
        end
    end
    Loadout.modelWhy = nil
    if not ns.Model or not ns.Model.UNITS[roleKey] then
        Loadout.modelWhy = "no model for this role"
        return nil
    end
    local sheet = rates.sheet
    if type(sheet) ~= "table" or not sheet.told then
        Loadout.modelWhy = "the sheet did not tell its damage numbers"
        return nil
    end
    local worn = {}
    local procDps = 0 -- what the enchants of the worn weapons land by chance: no sheet shows it (Enchants.lua)
    for _, candidate in ipairs(all) do
        if candidate.source == "worn" and type(candidate.piece.flat) == "table" and type(candidate.piece.flat.procDps) == "number" then
            procDps = procDps + candidate.piece.flat.procDps
        end
        local slot = candidate.source == "worn" and ({ [16] = "main", [17] = "off", [18] = "ranged" })[candidate.invSlot or 0]
        local dps = slot and type(candidate.piece.flat) == "table" and candidate.piece.flat.dps
        if slot and type(dps) == "number" and dps > 0 then
            worn[slot] = { dps = dps, speed = candidate.piece.speed }
        end
    end
    local state, check = ns.Model.StateOf(sheet, rates, worn)
    -- a what-if talent tree: the sheet's numbers as they would stand under it (Loadout.Rebase)
    local what = ns.Talents.WhatIf()
    if what then
        state = Loadout.Rebase(state, rates, ns.Talents.Real(), what.effects)
    end
    state.procDps = procDps
    -- what the pieces that are on do to spells they name (a totem): the spellbook's numbers hold none of it
    local wornMods = {}
    for _, candidate in ipairs(all) do
        if candidate.source == "worn" and type(candidate.piece.spellMods) == "table" then
            for _, entry in ipairs(candidate.piece.spellMods) do
                wornMods[#wornMods + 1] = entry
            end
        end
    end
    state.spellMods = ns.Model.Mods(wornMods)
    -- ... and what they land by chance on a hit (Items.Procs): a weapon's by the hand it is in
    local wornProcs = {}
    for _, candidate in ipairs(all) do
        if candidate.source == "worn" then
            Loadout.ProcsIn(candidate.piece.procs, ({ [16] = "main", [17] = "off" })[candidate.invSlot or 0], wornProcs)
        end
    end
    state.itemProcs = wornProcs
    -- what comes back while casting: the sheet's number holds Spirit's regen at the share of the moment
    -- it was read; a fight's share goes in its place (Rates.FightShare)
    if type(talents) == "table" and type(talents.castingShare) == "number" and type(rates.castingShare) == "number"
        and type(rates.spiritRegen) == "number" then
        state.mp5Casting = math.max(0, (state.mp5Casting or 0) + rates.spiritRegen * 5 * (talents.castingShare - rates.castingShare))
    end
    -- the target: its armor's share by the client's own rule where it has one
    local spec = Loadout.Target(rates.level)
    local clientRule = type(C_PaperDollInfo) == "table" and type(C_PaperDollInfo.GetArmorEffectiveness) == "function"
    -- the debuffs ticked for the enemy (WorldBuffs.lua: Sunder Armor, Faerie Fire, the curses): its armor and
    -- its resistance as they stand under them - never under none - and what it takes more of
    local enemy = ns.WorldBuffs and ns.WorldBuffs.Enemy() or nil
    local under = spec
    if enemy and #enemy.rows > 0 then
        under = {}
        for key, value in pairs(spec) do
            under[key] = value
        end
        under.armor = math.max(0, (spec.armor or 0) - enemy.armor)
        under.resist = {}
        for school, points in pairs(type(spec.resist) == "table" and spec.resist or {}) do
            under.resist[school] = math.max(0, points - (enemy.resist[school] or 0) - (enemy.resist.all or 0))
        end
    end
    state.target = ns.Model.Target(under, rates.level, clientRule and function(armor, level)
        return ns.Number(C_PaperDollInfo.GetArmorEffectiveness, armor, level)
    end or nil)
    state.target.taken = enemy and enemy.taken or {}
    -- Judgement of Wisdom on it: the mana a hit of yours that lands brings, on average (Model: state.hitMana);
    -- Hunter's Mark: ranged attack power for your shots at it
    if enemy and (enemy.mana or 0) > 0 then
        state.hitMana = enemy.mana * ns.WorldBuffs.HIT_MANA_CHANCE
    end
    if enemy and (enemy.rap or 0) > 0 then
        state.rap = (state.rap or 0) + enemy.rap
    end
    spec.armorShare, spec.classicShare = state.target.armor, ns.Model.ArmorShare(under.armor, state.target.level)
    spec.armorRule = clientRule and state.target.armor ~= spec.classicShare and "the client's" or "Classic's"
    piece("state")
    local spells = ns.Spells.Known()
    piece("spellbook")
    local enemies = Loadout.Enemies(roleKey) -- (how many are in reach: what lands on several counts on each)
    local abilities, skipped = ns.Spells.For(roleKey, spells, ns.Spells.Off(), ns.Talents.Texts(), enemies)
    piece("spells")
    local base = ns.Worth.BaseOf(roleKey)
    if enemies >= 2 then
        state.enemies = enemies -- (Model.Several)
    end
    if base == "healer" and Loadout.HealMode() == "raid" then
        state.hurt = Loadout.Hurt() -- raid healing: so many players hurt at once (Model.Many)
    end
    if base == "melee" then
        -- (the main hand as you stand: Maelstrom Weapon's chance in the talent's words was summed with its speed)
        state.procs = ns.Spells.Procs(spells, ns.Talents.Texts(), type(state.main) == "table" and state.main.speed or nil)
        local off = ns.Spells.Off()
        if off["Windfury"] then state.procs.windfury = nil end
        if off["Windfury Totem"] then state.procs.totemFury = nil end
        if off["Flurry"] then state.procs.flurry = nil end
        if off["Elemental Devastation"] then state.procs.devastation = nil end
    end
    if (base == "caster" or base == "healer") and #abilities == 0 then
        Loadout.modelWhy = "the spellbook gave nothing to cast" .. (ns.Spells.why and (" (" .. ns.Spells.why .. ")") or "")
        return nil
    end
    if (base == "ranged" or base == "weave") and not state.ranged then
        Loadout.modelWhy = "nothing to shoot with"
        return nil
    end
    if base == "melee" and not state.main then
        Loadout.modelWhy = "the sheet told no swing"
        return nil
    end
    -- A strike that answers a dodge (Mongoose Bite) is used as often as you dodge - an enemy swinging at
    -- you every Model.ENEMY_SWING seconds - and only where you are the one being hit (Loadout.BeingHit).
    do
        local kept = {}
        for _, ability in ipairs(abilities) do
            if ability.behind and Loadout.BeingHit(roleKey) then
                skipped[#skipped + 1] = { name = ability.name, why = "must be behind the enemy: not solo, when it faces you ('/ll solo off')" }
            elseif not ability.afterDodge then
                kept[#kept + 1] = ability
            elseif not Loadout.BeingHit(roleKey) then
                skipped[#skipped + 1] = { name = ability.name, why = "only after you dodge: counted when you are the one being hit ('/ll solo on')" }
            else
                local dodge = type(rates.guard) == "table" and rates.guard.dodge or ns.Number(_G.GetDodgeChance)
                if type(dodge) == "number" and dodge > 0 then
                    ability.most = dodge / 100 / ns.Model.ENEMY_SWING
                    kept[#kept + 1] = ability
                else
                    skipped[#skipped + 1] = { name = ability.name, why = "only after you dodge, and the sheet did not tell your dodge" }
                end
            end
        end
        abilities = kept
    end
    state.weaveTrip = Loadout.WeaveTrip()
    state.rotation = Loadout.RotationState(roleKey)
    state.solo = Loadout.CanSolo(roleKey) and Loadout.BeingHit(roleKey) or nil
    -- your pet, where you have one (Pet.lua): its own damage is part of the number, and your stats feed it
    local petWhy
    if ns.Pet and ns.Model.UNITS[roleKey] == "DPS" and not ns.as then -- (a built character has no pet)
        state.pet, petWhy = ns.Pet.State(state, ns.class)
    end
    piece("pet")
    -- The world buffs you ticked, and the ones on you (WorldBuffs.lua): counted against anything but a raid
    -- - and one that is on you is taken out again against a raid, where it has no effect.
    local buffs
    if ns.WorldBuffs then
        buffs = ns.WorldBuffs.Adjust({ rates = rates, talents = talents, against = (Loadout.AgainstFor()),
            raid = spec.zone ~= nil and not spec.dungeon })
        if buffs.outputs then
            state = ns.Model.Apply(state, buffs.outputs)
        end
        if buffs.damage ~= 0 then
            state.damageMore = (state.damageMore or 0) + buffs.damage
        end
        buffs.enemy = enemy
    end
    piece("buffs")
    -- survival counts against a player - where your own health was told
    local survival = spec.survival and (state.health or 0) > 0 and spec.survival or nil
    -- Mana potions (the user, 2026-12-19, who runs dry in dungeons "if i'm not using mana pots": "Count mana
    -- potions"): the best one you can drink, as often as its cooldown lets you in a fight, is mana to
    -- spend. '/ll ability mana potion off' leaves it out.
    local potion
    if ns.Consumes and (state.manaMax or 0) > 0 and not ns.Spells.Off()["Mana Potion"] then
        local faction = ns.Faction()
        potion = ns.Consumes.ManaPotion({ level = type(rates.level) == "number" and rates.level or 60,
            side = faction == "Alliance" and 1 or (faction == "Horde" and 2 or nil),
            classBit = ns.Upgrades and ns.Upgrades.CLASS_BIT[ns.class or ""] or nil })
        if potion then
            local fight = state.target.fight or ns.Model.TARGET.fight
            potion.uses = ns.Model.PotionUses(potion.cooldown, fight)
            state.potionMana = potion.mana * potion.uses / fight
        end
    end
    -- Runes (Dark, Demonic): mana on a cooldown of their own, beside the potions - what top kills use
    -- (Consumes.Parse). '/ll ability mana rune off' leaves them out. The health they cost is not counted.
    local rune
    if ns.Consumes and (state.manaMax or 0) > 0 and not ns.Spells.Off()["Mana Rune"] then
        local faction = ns.Faction()
        rune = ns.Consumes.ManaRune({ level = type(rates.level) == "number" and rates.level or 60,
            side = faction == "Alliance" and 1 or (faction == "Horde" and 2 or nil),
            classBit = ns.Upgrades and ns.Upgrades.CLASS_BIT[ns.class or ""] or nil })
        if rune then
            local fight = state.target.fight or ns.Model.TARGET.fight
            rune.uses = ns.Model.PotionUses(rune.cooldown, fight)
            state.potionMana = (state.potionMana or 0) + rune.mana * rune.uses / fight
        end
    end
    -- Life Tap: the mana a warlock is short of is tapped (Model: caster)
    local tap = (base == "caster") and Loadout.LifeTap() or nil
    if tap then
        state.lifeTap = { mana = tap.mana, health = tap.health }
    end
    return { state = state, abilities = abilities, skipped = skipped, check = check, target = spec, survival = survival, potion = potion, rune = rune,
        lifeTap = tap, buffs = buffs, pet = state.pet, petWhy = petWhy }
end

------------------------------------------------------------------------
-- YOUR ROTATION, a tab's own (the user, 2026-12-24; Model: toldOf). Kept with the character:
--   cdb.rotation[roleKey] = { order = { "Stormstrike", "Earth Shock", ... } | nil, most = { [name] = a minute } }
-- An ability left out altogether is Spells.Off's, as before ('/ll ability <name> off').
------------------------------------------------------------------------
local function rotationStore(roleKey, make)
    local cdb = ns.cdb
    if type(cdb) ~= "table" or type(roleKey) ~= "string" then
        return nil
    end
    if type(cdb.rotation) ~= "table" then
        if not make then
            return nil
        end
        cdb.rotation = {}
    end
    local kept = cdb.rotation[roleKey]
    if type(kept) ~= "table" then
        if not make then
            return nil
        end
        kept = { most = {} }
        cdb.rotation[roleKey] = kept
    end
    if type(kept.most) ~= "table" then
        kept.most = {}
    end
    return kept
end

-- is a tab's rotation yours (an order, a cap), or the model's own?
function Loadout.RotationCustom(roleKey)
    local kept = rotationStore(roleKey or Loadout.RoleKey())
    return kept ~= nil and ((type(kept.order) == "table" and #kept.order > 0) or next(kept.most) ~= nil) or false
end

-- what the model is told (nil: nothing)
function Loadout.RotationState(roleKey)
    local kept = rotationStore(roleKey)
    if not kept or not Loadout.RotationCustom(roleKey) then
        return nil
    end
    local told = { order = {}, most = {} }
    for place, name in ipairs(type(kept.order) == "table" and kept.order or {}) do
        if type(name) == "string" then
            told.order[string.lower(name)] = place
        end
    end
    for name, perMinute in pairs(kept.most) do
        if type(name) == "string" and type(perMinute) == "number" and perMinute > 0 then
            told.most[string.lower(name)] = perMinute / 60
        end
    end
    return told
end

-- "at most so many a minute" for an ability of a tab; nil, nought or less: no cap
function Loadout.SetRotationMost(roleKey, name, perMinute)
    local kept = rotationStore(roleKey, true)
    if not kept or type(name) ~= "string" or name == "" then
        return false
    end
    kept.most[name] = type(perMinute) == "number" and perMinute > 0 and perMinute or nil
    ns:Fire("CHOICE_CHANGED")
    return true
end

-- Move an ability one place up (-1) or down (1) in a tab's order. `rows`: the list as it stands
-- (Loadout.RotationRows) - the first move makes the order shown your own.
function Loadout.MoveRotation(roleKey, name, by, rows)
    local kept = rotationStore(roleKey, true)
    if not kept or type(name) ~= "string" or (by ~= -1 and by ~= 1) then
        return false
    end
    local order = {}
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        if not row.passive and not row.off then
            order[#order + 1] = row.name
        end
    end
    local at
    for index, entry in ipairs(order) do
        if entry == name then
            at = index
        end
    end
    local to = at and at + by
    if not at or to < 1 or to > #order then
        return false
    end
    order[at], order[to] = order[to], order[at]
    kept.order = order
    ns:Fire("CHOICE_CHANGED")
    return true
end

-- back to the model's own
function Loadout.ResetRotation(roleKey)
    local cdb = ns.cdb
    if type(cdb) == "table" and type(cdb.rotation) == "table" then
        cdb.rotation[roleKey] = nil
    end
    ns:Fire("CHOICE_CHANGED")
end

-- The rotation the set's number is made of, for the panel:
--   { { name, perMinute, share, amount, each, mana (a minute), rank, most, pinned,    an ability used
--       once (an opener from stealth: once a fight) }
--     { name, share, amount, passive = true }                                         swings, a proc, the pet
--     { name, unused = true, most, pinned }                                           known, and not used
--     { name, off = true }, ... }                                                     left out by you
-- The abilities in the order they are used, then what is no cast of yours (the biggest first), then the rest.
function Loadout.RotationRows(view)
    local rows = {}
    local model = type(view) == "table" and view.model or nil
    if not model then
        return rows
    end
    local kept = rotationStore(view.roleKey) or { most = {} }
    local pinned = {}
    for place, name in ipairs(type(kept.order) == "table" and kept.order or {}) do
        pinned[name] = place
    end
    local total = type(model.set) == "number" and model.set > 0 and model.set or 1
    local used, passive, seen = {}, {}, {}
    for _, part in ipairs(type(model.parts) == "table" and model.parts or {}) do
        seen[part.name] = true
        if part.rank then
            used[#used + 1] = { name = part.name, perMinute = (part.uses or 0) * 60, share = part.amount / total, amount = part.amount, each = part.each,
                mana = part.paid and part.cost and (part.uses or 0) * 60 * part.cost or nil, rank = part.rank,
                most = kept.most[part.name], pinned = pinned[part.name], once = part.opens }
        else
            passive[#passive + 1] = { name = part.name, share = part.amount / total, amount = part.amount, passive = true }
        end
    end
    table.sort(used, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        end
        return a.name < b.name
    end)
    table.sort(passive, function(a, b)
        if a.amount ~= b.amount then
            return a.amount > b.amount
        end
        return a.name < b.name
    end)
    for _, row in ipairs(used) do
        rows[#rows + 1] = row
    end
    for _, row in ipairs(passive) do
        rows[#rows + 1] = row
    end
    local rest = {}
    rows.hiddenRanks = 0
    for _, ability in ipairs(type(model.abilities) == "table" and model.abilities or {}) do
        if type(ability.name) == "string" and not seen[ability.name] then
            seen[ability.name] = true
            if ability.spell and not pinned[ability.name] and not kept.most[ability.name] then
                -- a lower rank the number does not cast: a heal has many, and they are not listed one by one
                rows.hiddenRanks = rows.hiddenRanks + 1
            else
                rest[#rest + 1] = { name = ability.name, unused = true, most = kept.most[ability.name], pinned = pinned[ability.name] }
            end
        end
    end
    table.sort(rest, function(a, b) return a.name < b.name end)
    for _, row in ipairs(rest) do
        rows[#rows + 1] = row
    end
    local off = {}
    for name, isOff in pairs(ns.Spells.Off()) do
        if isOff and type(name) == "string" and not seen[name] then
            off[#off + 1] = { name = name, off = true }
        end
    end
    table.sort(off, function(a, b) return a.name < b.name end)
    for _, row in ipairs(off) do
        rows[#rows + 1] = row
    end
    return rows
end

-- A piece's chances on hit (piece.procs) as the model takes them: a weapon's goes off on the hits of the
-- hand it is in ("main" where the hand is not told), any other piece's on every hit. Added to `into`.
function Loadout.ProcsIn(entries, hand, into)
    into = into or {}
    for _, entry in ipairs(type(entries) == "table" and entries or {}) do
        local copy = {}
        for key, value in pairs(entry) do
            copy[key] = value
        end
        copy.hand = entry.weapon and (hand == "off" and "off" or "main") or nil
        into[#into + 1] = copy
    end
    return into
end

-- The state with a search's picks on: every picked piece's outputs in place of the worn one's, and the
-- weapons the picks put in the hands.
function Loadout.StateWith(state, result, worth, hand, sets)
    local delta, weapons, mods, procs = {}, {}, {}, {}
    -- (sets: the outputs the set bonuses of the picks give, less those of what is on - the view's setsDelta)
    for output, amount in pairs(sets and sets(result) or {}) do
        delta[output] = amount
    end
    local function add(candidate, inHand, sign)
        for output, amount in pairs(worth(candidate, inHand).out) do
            if type(amount) == "number" then
                delta[output] = (delta[output] or 0) + sign * amount
            end
        end
    end
    for _, slot in ipairs(ns.Search.ORDER) do
        local now, pick = result.current[slot], result.slots[slot]
        if now then
            add(now.candidate, hand[slot], -1)
        end
        if pick then
            add(pick.candidate, hand[slot], 1)
            for _, entry in ipairs(type(pick.candidate.piece.spellMods) == "table" and pick.candidate.piece.spellMods or {}) do
                mods[#mods + 1] = entry
            end
            Loadout.ProcsIn(pick.candidate.piece.procs, hand[slot], procs)
        end
        if hand[slot] and (pick or now) then
            local piece = pick and pick.candidate.piece
            local dps = piece and type(piece.flat) == "table" and piece.flat.dps
            if type(dps) == "number" and dps > 0 then
                weapons[hand[slot]] = { dps = dps, speed = piece.speed }
            else
                weapons[hand[slot]] = false
            end
        end
    end
    local after = ns.Model.Apply(state, delta, weapons)
    after.spellMods = ns.Model.Mods(mods) -- the picks' in place of the worn pieces'
    after.itemProcs = procs
    return after
end

-- A tank as the sheet shows it, against the target (Model.TankTable's `tank`); nil where the sheet kept
-- its health or its dodge to itself. shield: what the off hand holds now.
local BLOCKERS = { WARRIOR = true, PALADIN = true, SHAMAN = true }
function Loadout.Tank(rates, spec, level, all)
    local guard = type(rates) == "table" and rates.guard or nil
    if type(guard) ~= "table" then
        return nil -- (Rates keeps a guard only where the sheet told its health and its dodge)
    end
    local shield = false
    for _, candidate in ipairs(all or {}) do
        if candidate.source == "worn" and candidate.invSlot == 17 and candidate.piece.equipLoc == "INVTYPE_SHIELD" then
            shield = true
        end
    end
    return {
        health = guard.health, armor = guard.armor or 0, dodge = guard.dodge, parry = guard.parry or 0, block = guard.block or 0,
        blockValue = guard.blockValue or 0, defense = type(guard.defense) == "number" and guard.defense or 5 * level,
        level = level, offset = spec.offset, physical = type(spec.physical) == "number" and spec.physical or 1, shield = shield,
    }
end

-- The tank with a search's picks on: every picked piece's outputs in place of the worn one's, and a
-- shield where the set holds one.
function Loadout.TankWith(tank, result, worth, hand, sets)
    local delta = {}
    for output, amount in pairs(sets and sets(result) or {}) do
        delta[output] = amount
    end
    local function add(candidate, inHand, sign)
        for output, amount in pairs(worth(candidate, inHand).out) do
            if type(amount) == "number" then
                delta[output] = (delta[output] or 0) + sign * amount
            end
        end
    end
    for _, slot in ipairs(ns.Search.ORDER) do
        local now, pick = result.current[slot], result.slots[slot]
        if now then
            add(now.candidate, hand[slot], -1)
        end
        if pick then
            add(pick.candidate, hand[slot], 1)
        end
    end
    local out = ns.Model.TankWith(tank, delta)
    local off = result.slots[17]
    out.shield = off ~= nil and off.candidate.piece.equipLoc == "INVTYPE_SHIELD"
    return out
end

-- how many times at most the weights are taken again at the set they found
Loadout.ROUNDS = 3

-- WHERE THE TIME OF A SUM GOES (the user, 2026-12-28: "the lag when you open /ll"): milliseconds by stage -
-- the last sum's, the most any took, all of them added up - for the report ('/ll diag'). Nothing where the
-- client has no clock for it. (model: the sheet and the abilities; sets: the searches of the set; consumes:
-- the consumables; numbers: what is left of the sum's numbers.)
function mark(name)
    local now = type(_G.debugprofilestop) == "function" and ns.Number(_G.debugprofilestop) or nil
    if not now then
        return
    end
    if name and stageClock then
        Loadout.stats.stages = Loadout.stats.stages or {}
        local stage = Loadout.stats.stages[name] or { last = 0, most = 0, sum = 0, count = 0 }
        Loadout.stats.stages[name] = stage
        local took = now - stageClock
        stage.last, stage.most, stage.sum, stage.count = took, math.max(stage.most, took), stage.sum + took, stage.count + 1
    end
    stageClock = now
end

-- HOW MANY PIECES A SET HAS. The tooltip's "(2/8)" is not to be trusted on Forever (Items.lua: it read 0 for a
-- set of eight, 1 for a set of five), so it is the most of three things: the pieces the tooltip names under
-- the header, the pieces the last bonus takes, and the header's own number where that is no nonsense. Nil
-- when nothing says.
function Loadout.SetSize(listed, total, bonuses)
    local most = type(listed) == "number" and listed or 0
    for _, bonus in ipairs(type(bonuses) == "table" and bonuses or {}) do
        if type(bonus.need) == "number" and not bonus.guessed then
            most = math.max(most, bonus.need)
        end
    end
    if type(total) == "number" and total > most and total <= Loadout.SET_MOST then
        most = total
    end
    return most >= 2 and most or nil
end
Loadout.SET_MOST = 12
-- how often a floor's price is halved towards the smallest that holds (each is a whole search of the set):
-- the price starts within a range of four; nine halvings leave it within a hundredth of the smallest.
-- (It was 14: seventy of the ninety-seven searches of a sum went on a precision no set could tell apart.)
Loadout.PRICE_STEPS = 9

-- THE GAME IS ASKED ONCE A REFRESH (the user, 2026-12-31: "a deep pass on lag/choppiness"). A refresh is
-- the set's sum and then a sum for every other role's tab - and with a whole raid as the target a sum for
-- every kind of boss in each: four to twenty sums, and each used to ask the game for the character sheet
-- and for every bag slot again, for the same answers (his saved file: 48 ms a sum for it). What was read is
-- handed out again until a message says something changed (ns.news: Core's Fire) or the set's own sum
-- begins anew (Loadout.Compute). A built character's sheet is never the game's: always made.
function Loadout.Fresh()
    ns.Renew()
end

-- the sheet, read from the game at most once for the refresh under way
function Loadout.Sheet()
    local reads = ns.Reads()
    if ns.as or not reads.sheet then
        ns.Rates.Refresh()
        reads.sheet = not ns.as and ns.Rates.Ready() or nil -- (a sheet that did not tell is asked again)
    else
        Loadout.stats.sheetKept = (Loadout.stats.sheetKept or 0) + 1
    end
end

local function computeOne()
    mark(nil)
    Loadout.stats.computes = Loadout.stats.computes + 1
    local view = { rows = {}, changes = {}, gain = 0, leftOut = { unusable = 0, bind = 0, thrown = 0 } }
    Loadout.last = view
    Loadout.Sheet()
    mark("sheet")
    breathe("sheet")
    if not ns.Rates.Ready() then
        Loadout.stats.notReady = Loadout.stats.notReady + 1
        view.ready, view.why = false, "The character sheet has not told its numbers yet (in a fight?). Open this again out of combat."
        return view
    end
    local rates = ns.Rates.known
    local roleKey = Loadout.RoleKey()
    local role = ns.Worth.Role(roleKey, Loadout.Overrides(roleKey))
    -- the talents, with the share of Spirit's regen that runs on while casting in a fight of THIS role:
    -- a for-a-while talent counts for the abilities the role presses (healing: the heals; any other
    -- role, Mana regen too: what does damage)
    -- (a function: a talent move is scored with the talents as they would be - view.talentScore)
    ns.Talents.Trying(nil)
    local function talentsNow()
    local talents, whatNow = {}, nil
    for key, value in pairs(ns.Talents.Of()) do
        talents[key] = value
    end
    -- Spirit makes a Life Tap bigger, where its words say so: a piece's Spirit is mana a tap
    if ns.Worth.BaseOf(roleKey) == "caster" then
        local tap = Loadout.LifeTap()
        talents.tapPerSpirit = tap and tap.spirit and 1 or nil
    end
    do
        local waits = {}
        local spells = ns.Spells and ns.Spells.Known() or {}
        for _, ability in ipairs(ns.Spells and ns.Spells.For(roleKey, spells, ns.Spells.Off()) or {}) do
            if type(ability.name) == "string" then
                waits[string.lower(ability.name)] = ability.cooldown or 0
            end
        end
        -- (a what-if tree: the sheet's share is your real talents' - their always-on part out, the what-if's in)
        local reading = rates.castingShare
        local what = ns.Talents.WhatIf()
        if what and type(reading) == "number" then
            local real = ns.Talents.Real()
            reading = math.max(0, math.min(1, (ns.Rates.FightShare(reading, real) or reading)
                - (type(real.casting) == "number" and real.casting or 0) / 100 + (type(talents.casting) == "number" and talents.casting or 0) / 100))
        end
        whatNow = what
        talents.castingShare = ns.Rates.FightShare(reading, talents, function(name)
            return waits[name]
        end)
    end
    return talents, whatNow
    end
    local talents, what = talentsNow()
    mark("talents")
    breathe("talents")
    view.whatIf = what and { key = what.key, label = what.label, name = what.name, points = what.points, count = what.count, gives = what.gives } or nil
    view.castingShare, view.castingRead = talents.castingShare, rates.castingShare
    local choice = Loadout.PlaceChoice()
    local place, placeOf = Loadout.PlaceFor(choice)
    view.ready, view.role, view.roleKey, view.placeChoice, view.place = true, role, roleKey, choice, place
    view.enemies, view.enemiesFrom = Loadout.Enemies(roleKey) -- how many enemies the number counts in reach
    view.placeOf = placeOf -- the raid whose place it is, where "here" is the target's
    local against, againstFrom = Loadout.AgainstFor()
    view.against, view.againstFrom = against, againstFrom
    view.level = rates.level
    -- a built character (Built.lua): who the set is worked out for, where it is not you
    view.as = ns.as and { class = ns.as.class, race = ns.as.race, level = ns.as.level, raceName = ns.as.raceName,
        className = ns.as.className, classic = ns.as.classic } or nil

    local reads = ns.Reads()
    local all = ns.Pool.Gather(reads.bags == true) -- (the bags' line: read once for the refresh under way)
    reads.bags = true
    mark("gather")
    breathe("gather")
    local level = type(rates.level) == "number" and rates.level or 60
    local usable, aside, ahead = {}, {}, {}
    for _, candidate in ipairs(all) do
        local piece = candidate.piece
        -- (what is on, you can wear - whatever its tooltip paints red)
        if candidate.source ~= "worn" and (piece.unusable or (type(piece.minLevel) == "number" and piece.minLevel > level)) then
            view.leftOut.unusable = view.leftOut.unusable + 1
            ahead[#ahead + 1] = candidate
        elseif candidate.source ~= "worn" and ns.class == "HUNTER" and piece.equipLoc == "INVTYPE_THROWN" then
            -- (the user, 2026-12-23: a thrown weapon "does not activate auto shot so while they can wield this
            -- weapon type it makes no sense to use")
            view.leftOut.thrown = view.leftOut.thrown + 1
        elseif candidate.wouldBind then
            view.leftOut.bind = view.leftOut.bind + 1
            aside[#aside + 1] = candidate
        -- (THE BANK'S PIECES ARE YOURS, open or closed - the user, 2026-12-28, asked whether Mine should use them
        -- with the bank closed: "Include bank pieces". They are in the set like what you carry, as the bank
        -- was when you last stood at it; the window marks each "in your bank", and Equip leaves them until
        -- the bank stands open (Equip.Plan). Until then a closed bank's piece was only a note on its slot.)
        -- SWITCHED OUT ("With me": Loadout.UseBank): they are set aside, and a slot names the better one.
        elseif candidate.source == "bank" and not Loadout.UseBank() and Loadout.Mode() ~= "bis" then
            view.banked = view.banked or {}
            view.banked[#view.banked + 1] = candidate
            aside[#aside + 1] = candidate
        else
            usable[#usable + 1] = candidate
        end
    end
    view.pieces = #usable

    -- what you have: by item id, and of a random enchantment which suffix (the bonus ids on its link)
    view.owned, view.ownedSuffix = view.owned or {}, {}
    for _, candidate in ipairs(all) do
        local id = candidate.piece.id
        if id then
            view.owned[id] = true
            for _, bonus in ipairs(ns.Items.Bonuses(candidate.piece.link)) do
                view.ownedSuffix[id] = view.ownedSuffix[id] or {}
                view.ownedSuffix[id][bonus] = true
            end
        end
    end
    local canDual, dualFrom = dualWield(all)
    -- (a two-hander's spec - Arms - holds no second weapon)
    local style = ns.Worth.STYLES[roleKey]
    if style and style.noDualWield and canDual then
        canDual, dualFrom = false, style.name .. ": no second weapon"
    end
    view.dualWield, view.dualWieldFrom = canDual, dualFrom
    local options = { dualWield = canDual }
    local hand = { [16] = "main", [17] = "off", [18] = "ranged" }

    -- BIS: everything you could go and get now joins what you have in the search (Loadout.Mode). A piece of
    -- theirs with no enchant is weighed with the enchant of the piece you wear in its slot on it, like the
    -- upgrade lists'. What is yours stays told apart (view.usable).
    local mine = usable
    -- (another role's number, for its tab, is of your own set: never a search of the whole list behind you)
    if Loadout.Mode() == "bis" and ns.Upgrades and not roleAs then
        local wornAt = {}
        for _, candidate in ipairs(all) do
            if candidate.source == "worn" and candidate.invSlot then
                wornAt[candidate.invSlot] = candidate.piece
            end
        end
        -- which suffixes of a green are worth reading: by what their stats are worth to the role - by the
        -- model's weights at what you wear, where the model speaks for the role
        local rankRole
        local function rank(shape)
            if rankRole == nil then
                local model = Loadout.Model(roleKey, rates, all, talents)
                local weighed = model and ns.Model.Weights(roleKey, model.state, model.abilities, model.survival) or nil
                rankRole = weighed and ns.Worth.ModelRole(role, weighed) or role
            end
            local out = ns.Worth.Outputs({ flat = shape }, rates, talents, false, against)
            return (ns.Worth.Score(out, rankRole, { rates = rates }))
        end
        -- Nothing of it in a fight (the user, 2026-12-23: "make it so that combat pauses/stops everything so
        -- screen lock goes away"): the list is not read and not searched; where the reading stands is said.
        local paused = ns.inCombat == true
        local extra, unknown, looked
        if paused then
            extra = {}
            unknown, looked = ns.Upgrades.BisProgress()
        else
            extra, unknown, looked = ns.Upgrades.Bis(view, rank)
        end
        usable = {}
        for _, candidate in ipairs(mine) do
            usable[#usable + 1] = candidate
        end
        -- The search over the whole list is made once it is whole (Upgrades.BisSettled): while the game
        -- still has pieces to tell, the set is your own and view.bis says how far the reading is.
        local loading = paused or not ns.Upgrades.BisSettled(unknown)
        for _, candidate in ipairs(loading and {} or extra) do
            local loc = candidate.piece.equipLoc or ""
            local held = ns.Search.HANDS[loc]
            local slot = ns.Search.SINGLE[loc] or (ns.Search.PAIRS[loc] and ns.Search.PAIRS[loc][1]) or (held and (held == "off" and 17 or 16))
            local lent = ns.Enchants and slot and wornAt[slot] and ns.Enchants.Carry(candidate.piece, wornAt[slot]) or nil
            if lent then
                candidate.piece, candidate.carried = lent, lent.carried
            end
            usable[#usable + 1] = candidate
        end
        view.bis = { pieces = #extra, waiting = unknown, looked = looked, loading = loading, paused = paused or nil, toGet = 0, have = 0, picked = {} }
    end

    -- what is in the set whatever its worth: your pins, and against a player a break-out trinket (heldOf)
    options.pvp = Loadout.Target().player == true
    options.held, view.pinMissing, view.pinIdle = heldOf(usable, roleKey, options.pvp, place)
    view.heldKeys = {} -- (by key: a raid's sums each gather their own copies - Loadout.PlanSwaps)
    for candidate in pairs(options.held) do
        view.heldKeys[candidate.key] = true
    end

    mark("pieces")
    breathe("pieces")
    -- SET BONUSES (Items.lua: a tooltip's set). Every set a piece of yours belongs to, with its bonuses in
    -- the order of the pieces they take. A bonus whose words are read counts like a piece's own stats -
    -- for the set that holds enough pieces: it is in the set's worth, in the model's number (what is on
    -- now is in the sheet already: only what comes or goes is added or taken), and a search that would
    -- break a bonus or come one piece short of one is made again with the pieces that hold it.
    local sets, setOf = {}, {}
    for _, candidate in ipairs(all) do
        local told = candidate.piece.set
        if type(told) == "table" and type(told.name) == "string" and type(told.bonuses) == "table" then
            local set = setOf[told.name]
            if not set then
                set = { name = told.name, total = told.total, listed = 0, header = told.header, bonuses = {}, byText = {}, bySlot = {} }
                setOf[told.name] = set
                sets[#sets + 1] = set
            end
            set.listed = math.max(set.listed, type(told.listed) == "number" and told.listed or 0)
            for _, bonus in ipairs(told.bonuses) do
                local key = string.lower(tostring(bonus.text))
                local need = ns.Items.SetNeed(told.name, bonus.text)
                -- (how many pieces it takes: what was ever read off a numbered line, whichever piece showed it)
                if not set.byText[key] then
                    local known = { need = need or bonus.need, text = bonus.text, adds = bonus.adds, guessed = not need and bonus.guessed or nil }
                    set.byText[key] = known
                    set.bonuses[#set.bonuses + 1] = known
                end
            end
        end
    end
    table.sort(sets, function(a, b) return a.name < b.name end)
    for _, set in ipairs(sets) do
        set.size = Loadout.SetSize(set.listed, set.total, set.bonuses)
        table.sort(set.bonuses, function(a, b)
            if a.need ~= b.need then
                return a.need < b.need
            end
            return a.text < b.text
        end)
    end
    local function nameOfSet(pick)
        local told = pick and pick.candidate.piece.set
        return type(told) == "table" and told.name or nil
    end
    -- how many pieces of each set a set of slots holds
    local function countsOf(slots)
        local counts = {}
        for _, pick in pairs(slots) do
            local name = nameOfSet(pick)
            if name then
                counts[name] = (counts[name] or 0) + 1
            end
        end
        return counts
    end
    local function outOf(bonus)
        if not bonus.out then
            local adds = bonus.adds
            bonus.out = ns.Worth.Outputs({ flat = adds.flat or {}, rating = adds.rating or {}, textPercent = {},
                enchantPercent = adds.percent or {} }, rates, talents, false, against)
        end
        return bonus.out
    end
    -- the outputs the bonuses of the picks give, less those of what is on (for the model's state)
    local function setsDelta(result)
        local delta = {}
        if #sets == 0 then
            return delta
        end
        local after, before = countsOf(result.slots), countsOf(result.current)
        for _, set in ipairs(sets) do
            for _, bonus in ipairs(set.bonuses) do
                local sign = bonus.adds and (((after[set.name] or 0) >= bonus.need and 1 or 0) - ((before[set.name] or 0) >= bonus.need and 1 or 0)) or 0
                if sign ~= 0 then
                    for output, amount in pairs(outOf(bonus)) do
                        if type(amount) == "number" then
                            delta[output] = (delta[output] or 0) + sign * amount
                        end
                    end
                end
            end
        end
        return delta
    end
    -- what the bonuses a set of slots holds are worth to a role
    local function bonusWorth(slots, role, only, less)
        local sum = 0
        if #sets == 0 then
            return sum
        end
        local counts = countsOf(slots)
        for _, set in ipairs(sets) do
            if not only or only == set.name then
                for _, bonus in ipairs(set.bonuses) do
                    if bonus.adds and (counts[set.name] or 0) - (less or 0) >= bonus.need then
                        sum = sum + (ns.Worth.Score(outOf(bonus), role, { rates = rates }))
                    end
                end
            end
        end
        return sum
    end
    -- A search's result made again where a set's bonus is worth more than what its pieces cost: for
    -- every bonus the result is short of, the pieces of the set that cost least come in (armor and the
    -- like: a slot that takes one piece) - the best such change is made, then the next, while one adds.
    -- holds(slots): what the fight asks still holds.
    local function withSets(result, role, scoreOf, holds)
        if #sets == 0 then
            return result
        end
        local heldNow = options.held or {} -- (a held piece keeps its slot: no set's bonus is worth its place)
        local function value(slots)
            local sum = 0
            for slot, pick in pairs(slots) do
                sum = sum + scoreOf(pick.candidate, hand[slot])
            end
            return sum + bonusWorth(slots, role)
        end
        -- each set's best piece for a slot
        local pieces = {}
        for _, candidate in ipairs(usable) do
            local told = candidate.piece.set
            local slot = ns.Search.SINGLE[candidate.piece.equipLoc or ""]
            if slot and type(told) == "table" and setOf[told.name or ""] then
                pieces[told.name] = pieces[told.name] or {}
                local best = pieces[told.name][slot]
                if not best or scoreOf(candidate, hand[slot]) > scoreOf(best, hand[slot]) then
                    pieces[told.name][slot] = candidate
                end
            end
        end
        local slots, best, changed = result.slots, value(result.slots), false
        for _ = 1, 6 do
            local found
            for _, set in ipairs(sets) do
                local count = countsOf(slots)[set.name] or 0
                local options = {}
                for slot, candidate in pairs(pieces[set.name] or {}) do
                    if nameOfSet(slots[slot]) ~= set.name and not (slots[slot] and heldNow[slots[slot].candidate]) then
                        options[#options + 1] = { slot = slot, candidate = candidate,
                            loss = (slots[slot] and scoreOf(slots[slot].candidate, hand[slot]) or 0) - scoreOf(candidate, hand[slot]) }
                    end
                end
                table.sort(options, function(a, b)
                    if a.loss ~= b.loss then
                        return a.loss < b.loss
                    end
                    return a.slot < b.slot
                end)
                for _, bonus in ipairs(set.bonuses) do
                    local more = bonus.need - count
                    if bonus.adds and more > 0 and more <= #options then
                        local trial = {}
                        for slot, pick in pairs(slots) do
                            trial[slot] = pick
                        end
                        for index = 1, more do
                            trial[options[index].slot] = { candidate = options[index].candidate }
                        end
                        local worthIt = value(trial)
                        if worthIt > best + 0.0001 and (not found or worthIt > found.value + 0.0001) and holds(trial) then
                            found = { slots = trial, value = worthIt }
                        end
                    end
                end
            end
            if not found then
                break
            end
            slots, best, changed = found.slots, found.value, true
        end
        if not changed then
            return result
        end
        local made = {}
        for key, value in pairs(result) do
            made[key] = value
        end
        made.slots = slots
        return made
    end

    -- what a candidate gives toward something the fight asks: a resistance its piece has, a defense by
    -- its worth's outputs
    local function towards(kind, worthOf)
        if kind == "defense" then
            return function(candidate)
                return worthOf(candidate, nil).out.defense or 0
            end
        end
        return function(candidate)
            local resist = candidate.piece.resist
            return type(resist) == "table" and resist[kind] or 0
        end
    end
    local asked = Loadout.Needs(roleKey)

    -- One search: with a role's weights (and, for a role the model speaks for, the model's state the
    -- weights were taken at). Returns the result, the worth of a candidate, and the hit wish's outcome.
    -- weighAt: the state the weights were taken at, where that is not the one you stand in (a later round).
    -- what a candidate gives - its outputs, its place's bonus, its note - is the same for every attempt of
    -- a search: worked out once (BiS weighs over a thousand pieces, nine attempts a search)
    local bases = {}
    local function basisOf(candidate)
        local base = bases[candidate]
        if not base then
            local boosted, placeNote = ns.Place.Check(candidate.piece, place)
            base = { boosted = boosted, note = noteOf(candidate, placeNote, against, options.pvp),
                out = ns.Worth.Outputs(candidate.piece, rates, talents, boosted, against) }
            bases[candidate] = base
        end
        return base
    end
    local modelKey = roleKey -- the role the model is asked as (a tank's damage heavy set: "melee")
    local function attempt(role, state, abilities, wishAtLeast, weighAt)
        local hitView, needViews
        local asKey = modelKey
        local weapon = state and function(inHand, dps, speed)
            return ns.Model.WeaponWorth(asKey, weighAt or state, abilities, inHand, dps, speed)
        end or nil
        local mods = state and function(entries)
            return ns.Model.ModsWorth(asKey, weighAt or state, abilities, entries)
        end or nil
        local procs = state and function(entries, inHand)
            return ns.Model.ProcsWorth(asKey, weighAt or state, abilities, Loadout.ProcsIn(entries, inHand))
        end or nil
        -- a candidate's worth, worked out once per hand
        -- (kept by hand, then by the candidate's key: a search asks for every candidate's, and a sum makes
        -- seventy searches - a key made of the two joined was a new string each time)
        local made = {}
        local function worth(candidate, hand)
            local byHand = made[hand or ""]
            if not byHand then
                byHand = {}
                made[hand or ""] = byHand
            end
            local id = candidate.key
            local entry = byHand[id]
            if not entry then
                local base = basisOf(candidate)
                local score, parts = ns.Worth.Score(base.out, role, { rates = rates, hand = hand, piece = candidate.piece, weapon = weapon, mods = mods, procs = procs })
                entry = { score = score, parts = parts, boosted = base.boosted, note = base.note, out = base.out }
                byHand[id] = entry
            end
            return entry
        end
        local function scoreOf(candidate, hand)
            return worth(candidate, hand).score
        end

        local result = ns.Search.Best(usable, scoreOf, options)

        -- "Hit at least": the set's hit = what the sheet says you have, less what the worn pieces give, plus
        -- what the picked ones give. While the best set falls short, hit is paid for: every per cent of it
        -- counts for a little more worth, and the smallest price that reaches the wish is the one used - so
        -- no more worth is given up than the hit costs. A wish nothing you have can reach: the set with the
        -- most hit, and the window says so.
        -- The same for a healer's "mana per 5 at least" (role.atLeast): what comes back while casting, as
        -- the model's state has it for a fight, less the worn pieces', plus the picked ones'.
        -- What the fight asks beside it (Loadout.Needs: a resistance, a tank's defense) is reached the same
        -- way, each with a price of its own.
        local floors = {}
        local kind = role.hit or role.atLeast
        local wish = kind and Loadout.MinHit(roleKey) or nil
        if role.hit and wishAtLeast then
            wish = math.max(wish or 0, wishAtLeast)
        end
        if wish then
            local sheet
            if role.hit then
                sheet = type(rates.hit) == "table" and rates.hit[role.hit] or nil
            else
                sheet = state and state[kind] or (type(rates.sheet) == "table" and rates.sheet[kind]) or nil
            end
            floors[#floors + 1] = { kind = kind, want = wish, sheet = sheet, of = function(candidate)
                return worth(candidate, nil).out[kind] or 0
            end }
        end
        for _, need in ipairs(asked) do
            floors[#floors + 1] = { kind = need.kind, want = need.want, sheet = Loadout.Standing(need.kind), need = true,
                of = towards(need.kind, worth) }
        end
        if #floors > 0 then
            local function sumOf(floor, slots)
                local sum = 0
                for _, pick in pairs(slots) do
                    sum = sum + floor.of(pick.candidate)
                end
                return sum
            end
            for _, floor in ipairs(floors) do
                floor.base = type(floor.sheet) == "number" and math.max(0, floor.sheet - sumOf(floor, result.current)) or 0
                floor.price = 0
            end
            local function priced()
                return ns.Search.Best(usable, function(candidate, inHand)
                    local score = scoreOf(candidate, inHand)
                    for _, floor in ipairs(floors) do
                        if floor.price > 0 then
                            score = score + floor.price * floor.of(candidate)
                        end
                    end
                    return score
                end, options)
            end
            local function met(floor, found)
                return floor.base + sumOf(floor, found.slots) >= floor.want - 0.0001
            end
            -- Every floor that does not hold gets a price, four times dearer each time, all of them at once -
            -- until all hold, or a price has run out (that floor is short: nothing you have reaches it).
            -- Then each price is brought down again as far as every floor still holds. (One after the
            -- other does not do: two floors that want the same slot push each other out for ever.)
            local function allMet(found)
                for _, floor in ipairs(floors) do
                    if not floor.short and not met(floor, found) then
                        return false
                    end
                end
                return true
            end
            while true do
                local raised = false
                for _, floor in ipairs(floors) do
                    if not floor.short and not met(floor, result) then
                        raised = true
                        if floor.price >= 1048576 then
                            floor.short = true
                        else
                            floor.low = floor.price
                            floor.price = floor.price == 0 and 1 or floor.price * 4
                        end
                    end
                end
                if not raised then
                    break
                end
                result = priced()
            end
            for _, floor in ipairs(floors) do
                if floor.low and not floor.short then
                    local low, high = floor.low, floor.price
                    for _ = 1, Loadout.PRICE_STEPS do
                        local middle = (low + high) / 2
                        floor.price = middle
                        local tried = priced()
                        if allMet(tried) then
                            high, result = middle, tried
                        else
                            low = middle
                        end
                    end
                    floor.price = high
                end
            end
            result = withSets(result, role, scoreOf, function(slots)
                return allMet({ slots = slots })
            end)
            for _, floor in ipairs(floors) do
                local said = { kind = floor.kind, want = floor.want, base = floor.base, have = floor.base + sumOf(floor, result.slots),
                    short = not met(floor, result), sheet = floor.sheet or false }
                if floor.need then
                    needViews = needViews or {}
                    needViews[#needViews + 1] = said
                else
                    hitView = said
                end
            end
        else
            result = withSets(result, role, scoreOf, function()
                return true
            end)
        end

        return result, worth, hitView, needViews
    end

    -- The model (Model.lua): the role's own number - damage or healing a second - where the sheet and the
    -- spellbook told enough for it. A point of each output is worth what the model says it adds at what
    -- you wear. A chance to hit is the one thing a straight line cannot weigh: it counts up to the boss's
    -- cap and not at all past it. So three sets are searched - hit weighed like any stat, hit worth nothing
    -- but the cap demanded, hit worth nothing at all - each is worked out whole by the model, and the one
    -- that does the most is the set.
    mark("search")
    breathe("search")
    local modelled = Loadout.Model(roleKey, rates, all, talents, true)
    mark("model")
    breathe("model")
    local result, worth
    if modelled then
        local state, best = modelled.state, nil
        local survival = modelled.survival
        local cap = role.hit and ns.Model.HitCap(role.hit, state) or nil
        -- A point is worth what it adds where it is added: a per cent of crit, hit or Expertise is a per
        -- cent of your damage, so it is worth little at a healing set's attack power and much at a melee
        -- set's. The weights are taken at what you wear first, then again at the set they found, until a
        -- round finds nothing better (the user, 2026-12-19: "it feels like it is heavily undervaluing
        -- expertise" - the weights were those of whatever was on when the window opened).
        local at, weights = state, nil
        local function try(hitCounts, wishAtLeast)
            breathe("try") -- (each search of the set is a piece of the sum)
            local modelRole = ns.Worth.ModelRole(role, weights)
            if role.hit and not hitCounts then
                modelRole.weights[role.hit] = 0
            end
            local found, foundWorth, foundHit, foundNeeds = attempt(modelRole, state, modelled.abilities, wishAtLeast, at)
            breathe("found")
            local after = Loadout.StateWith(state, found, foundWorth, hand, setsDelta)
            local total = ns.Model.Measure(roleKey, after, modelled.abilities, survival)
            breathe("measured")
            if not best or total.measure > best.total.measure * 1.0000001 then
                best = { result = found, worth = foundWorth, hit = foundHit, needs = foundNeeds, role = modelRole, total = total,
                    weights = weights, state = after }
            end
        end
        view.rounds = 0
        for _ = 1, Loadout.ROUNDS do
            weights = ns.Model.Weights(roleKey, at, modelled.abilities, survival, breathe)
            local before = best
            try(true, nil)
            if cap then
                try(false, cap)
                try(false, nil)
            end
            view.rounds = view.rounds + 1
            if best == before then
                break -- these weights found nothing better: the set stands
            end
            at = best.state
        end
        if not ((role.hit or role.atLeast) and Loadout.MinHit(roleKey)) then
            best.hit = nil -- the cap was the model's demand, not a wish of yours: nothing to say about it
        end
        result, worth, view.hit, role = best.result, best.worth, best.hit, best.role
        view.needs = best.needs
        view.role = role
        local now = ns.Model.Measure(roleKey, modelled.state, modelled.abilities, survival)
        -- THE NUMBER AS YOU STAND, UNDER ANOTHER BUILD ({ [node] = rank }): what a talent move is weighed with
        -- (Talents.Moves). The gear is what you wear now; only the talents differ. Nil: no number.
        view.talentScore = function(ranks)
            local build = ns.Talents.Build(ranks)
            if not build then
                return nil
            end
            ns.Talents.Trying(build)
            local under = Loadout.Model(roleKey, rates, all, (talentsNow()))
            local scored = under and ns.Model.Measure(roleKey, under.state, under.abilities, under.survival) or nil
            ns.Talents.Trying(nil)
            return scored and scored.total or nil
        end
        view.model = {
            unit = role.unit, now = now.total, set = best.total.total, nowParts = now.parts, parts = best.total.parts,
            weights = best.weights.weights, skipped = modelled.skipped, abilities = modelled.abilities, procs = modelled.state.procs,
            devastation = best.total.devastation, -- (the share of the fight a spell crit's melee crit is up)
            check = modelled.check, target = modelled.target, state = modelled.state, setState = best.state, potion = modelled.potion, rune = modelled.rune,
            lifeTap = modelled.lifeTap, buffs = modelled.buffs, pet = modelled.pet, petWhy = modelled.petWhy,
            roleFor = roleKey, -- the role the model was asked for (Loadout.Luck asks it again)
        }
        view.measure = function(slots)
            local after = Loadout.StateWith(modelled.state, { slots = slots, current = result.current }, worth, hand, setsDelta)
            return ns.Model.Measure(roleKey, after, modelled.abilities, survival).total
        end
        if survival then
            -- against a player: what you do before you die, before and after
            view.model.survival = { power = survival, ehpNow = now.ehp, ehpSet = best.total.ehp,
                gain = now.measure > 0 and (best.total.measure / now.measure - 1) or 0 }
        end
        -- the consumables that add the most on top of the set (Consumes.lua): each is a whole sum of the
        -- model, so they are picked ONCE, for the set that is shown - not for a role tab's number (it has
        -- none in it), and of a raid's sums only for the one the window shows (computeRaid asks for it)
        mark("sets")
        breathe("sets")
        if ns.Consumes and not roleAs then
            local side = ns.Faction()
            local function pick()
                return ns.Consumes.Pick({
                    roleKey = roleKey, state = best.state, abilities = modelled.abilities, survival = survival, rates = rates,
                    talents = talents, against = against, level = level,
                    side = side == "Alliance" and 1 or (side == "Horde" and 2 or nil),
                    classBit = ns.Upgrades and ns.Upgrades.CLASS_BIT[ns.class or ""] or nil,
                })
            end
            if bossAs then
                view.pickConsumes = pick
            else
                view.consumes = pick()
            end
        end
        mark("consumes")
    else
        view.noModel = Loadout.modelWhy
        -- A tank's set: where the sheet told its dodge, a point is worth what the attack table says it
        -- adds to your effective health (Model.TankWeights) - at what you wear first, then again at the
        -- set that found, while a round still finds a set that takes more to kill.
        local spec = Loadout.TANKS[roleKey] and Loadout.Target(level) or nil
        local tank = spec and Loadout.Tank(rates, spec, level, all) or nil
        local best
        if tank then
            local own, blocks = Loadout.Overrides(roleKey), BLOCKERS[ns.class or ""] == true and roleKey == "tank"
            local at = tank
            for round = 1, Loadout.ROUNDS do
                -- (weighed as if a shield were in hand, for who can hold one: block is worth something
                -- to a set that could pick one up)
                local standing = ns.Model.TankWith(at, {})
                standing.shield = blocks
                local weighed = ns.Model.TankWeights(standing)
                if not weighed then
                    break
                end
                local tankRole = ns.Worth.TankRole(role, weighed, own)
                local found, foundWorth, foundHit, foundNeeds = attempt(tankRole, nil, nil)
                local after = Loadout.TankWith(tank, found, foundWorth, hand, setsDelta)
                local ehp = ns.Model.TankEhp(after)
                if best and ehp <= best.ehp * 1.0000001 then
                    break -- these weights found nothing that takes more to kill: the set stands
                end
                best = { result = found, worth = foundWorth, hit = foundHit, needs = foundNeeds, role = tankRole, ehp = ehp,
                    state = after, weights = weighed.weights }
                view.rounds = round
                at = after
            end
        end
        if best then
            result, worth, view.hit, view.needs, role = best.result, best.worth, best.hit, best.needs, best.role
            view.role = role
            view.tank = {
                unit = role.unit, now = ns.Model.TankEhp(tank), set = best.ehp, table = ns.Model.TankTable(best.state),
                nowTable = ns.Model.TankTable(tank), weights = best.weights, target = spec, physical = tank.physical,
                state = best.state, start = tank,
            }
            view.measure = function(slots)
                return ns.Model.TankEhp(Loadout.TankWith(tank, { slots = slots, current = result.current }, worth, hand, setsDelta))
            end
            -- DAMAGE HEAVY (Loadout.TankMode): the most damage above the floor. A set is found by weights, and
            -- no weight says "at least so much health" - so the damage's weights are blended with the
            -- health's at several strengths (Loadout.TANK_BLENDS), each found set is measured whole (its
            -- damage by the model as a melee role, its effective health by the attack table), and of those
            -- above the floor the one that does the most is the set. The mitigation set is always one of them.
            if Loadout.TankMode() == "damage" then
                breathe("tank")
                local floor = Loadout.TankFloor()
                local damage = { floor = floor, mitigation = best.ehp, unit = "DPS" }
                view.tankDamage = damage
                local modelled = Loadout.Model("melee", rates, all, talents)
                local weighed = modelled and ns.Model.Weights("melee", modelled.state, modelled.abilities) or nil
                if not weighed then
                    damage.why = Loadout.modelWhy or "the model has no damage number for you"
                else
                    local abilities = modelled.abilities
                    local function dpsOf(found, foundWorth)
                        local after = Loadout.StateWith(modelled.state, found, foundWorth, hand, setsDelta)
                        return ns.Model.Measure("melee", after, abilities).total
                    end
                    damage.now = ns.Model.Measure("melee", modelled.state, abilities).total
                    damage.mitigationDps = dpsOf(best.result, best.worth)
                    local picked = { result = best.result, worth = best.worth, hit = best.hit, needs = best.needs, role = best.role,
                        dps = damage.mitigationDps, ehp = best.ehp, state = best.state }
                    -- the shield you tank with stays in hand, whatever a two-handed weapon would do
                    local shield = best.result.slots[17] or best.result.current[17]
                    local heldWas = options.held
                    if shield and shield.candidate.piece.equipLoc == "INVTYPE_SHIELD" then
                        options.held = {}
                        for candidate, at in pairs(type(heldWas) == "table" and heldWas or {}) do
                            options.held[candidate] = at
                        end
                        options.held[shield.candidate] = 17
                    end
                    modelKey = "melee"
                    -- a share of the health, said in damage: one per cent of the one beside one per cent of the other
                    local each = best.ehp > 0 and damage.now / best.ehp or 0
                    for _, share in ipairs(Loadout.TANK_BLENDS) do
                        breathe("tank try")
                        local blend = ns.Worth.ModelRole(best.role, weighed)
                        for output, weight in pairs(best.weights) do
                            blend.weights[output] = (blend.weights[output] or 0) + share * weight * each
                        end
                        local found, foundWorth, foundHit, foundNeeds = attempt(blend, modelled.state, abilities, nil, modelled.state)
                        local dps = dpsOf(found, foundWorth)
                        local after = Loadout.TankWith(tank, found, foundWorth, hand, setsDelta)
                        local ehp = ns.Model.TankEhp(after)
                        if ehp >= best.ehp * floor / 100 - 1e-6 and dps > picked.dps * 1.0000001 then
                            picked = { result = found, worth = foundWorth, hit = foundHit, needs = foundNeeds, role = blend, dps = dps, ehp = ehp, state = after }
                        end
                    end
                    modelKey = roleKey
                    options.held = heldWas
                    damage.set, damage.ehp = picked.dps, picked.ehp
                    result, worth, view.hit, view.needs, role = picked.result, picked.worth, picked.hit, picked.needs, picked.role
                    view.role = role
                    view.tank.set, view.tank.table, view.tank.state = picked.ehp, ns.Model.TankTable(picked.state), picked.state
                    view.measure = function(slots)
                        local after = Loadout.StateWith(modelled.state, { slots = slots, current = result.current }, worth, hand, setsDelta)
                        return ns.Model.Measure("melee", after, abilities).total
                    end
                end
            end
        else
            result, worth, view.hit, view.needs = attempt(role, nil, nil)
        end
    end
    -- what an enchant's adds are worth on a piece, by the weights the set was found with (Enchants.lua)
    view.addsWorth = function(adds, piece, inHand)
        local lent = { flat = adds.flat or {}, rating = adds.rating or {}, textPercent = {}, enchantPercent = adds.percent or {},
            speed = piece.speed, ranged = piece.ranged }
        local out = ns.Worth.Outputs(lent, rates, talents, false, against)
        return (ns.Worth.Score(out, role, { rates = rates, hand = inHand }))
    end
    -- ANY set's number against this target, as this view counts it - slots: { [slot] = { candidate } } -
    -- and what it reaches of what the fight asks (a whole raid weighs one boss's set on another's fight)
    view.measure = view.measure or function(slots)
        local sum = 0
        for slot, pick in pairs(slots) do
            sum = sum + worth(pick.candidate, hand[slot]).score
        end
        return sum + bonusWorth(slots, role)
    end
    view.reach = function(slots)
        local list = {}
        for _, need in ipairs(asked) do
            local of, sheet = towards(need.kind, worth), Loadout.Standing(need.kind)
            local worn, have = 0, 0
            for _, pick in pairs(result.current) do
                worn = worn + of(pick.candidate)
            end
            for _, pick in pairs(slots) do
                have = have + of(pick.candidate)
            end
            local base = type(sheet) == "number" and math.max(0, sheet - worn) or 0
            list[#list + 1] = { kind = need.kind, want = need.want, base = base, have = base + have,
                short = base + have < need.want - 0.0001, sheet = sheet or false }
        end
        return list
    end
    view.ahead = ahead -- yours, but you cannot wear it (yet)
    view.worth, view.usable, view.aside = worth, mine, aside -- aside: yours, but not for the set (pieces that would bind when put on)
    local function scoreOf(candidate, inHand)
        return worth(candidate, inHand).score
    end

    -- the worth of every slot by the role's weights alone (a price paid for hit is not worth)
    result.total, result.currentTotal, result.changes = 0, 0, {}
    for _, slot in ipairs(ns.Search.ORDER) do
        local now, pick = result.current[slot], result.slots[slot]
        if now then
            now.score = scoreOf(now.candidate, hand[slot])
            result.currentTotal = result.currentTotal + now.score
        end
        if pick then
            pick.score = scoreOf(pick.candidate, hand[slot])
            result.total = result.total + pick.score
            if not now or now.candidate ~= pick.candidate then
                result.changes[#result.changes + 1] = {
                    slot = slot, from = now and now.candidate or nil, to = pick.candidate, gain = pick.score - (now and now.score or 0),
                }
            end
        end
    end
    -- the sets: what their bonuses are worth in the set and as you stand, and for the window which are on
    result.total = result.total + bonusWorth(result.slots, role)
    result.currentTotal = result.currentTotal + bonusWorth(result.current, role)
    view.sets = {}
    do
        local after, before = countsOf(result.slots), countsOf(result.current)
        for _, set in ipairs(sets) do
            -- (total: the set's size as Loadout.SetSize has it - never the tooltip's own number alone)
            local said = { name = set.name, total = set.size, header = set.header, listed = set.listed, count = after[set.name] or 0,
                was = before[set.name] or 0, bonuses = {} }
            for _, bonus in ipairs(set.bonuses) do
                said.bonuses[#said.bonuses + 1] = { need = bonus.need, text = bonus.text, counted = bonus.adds ~= nil, guessed = bonus.guessed,
                    on = said.count >= bonus.need, wasOn = said.was >= bonus.need,
                    score = bonus.adds and (ns.Worth.Score(outOf(bonus), role, { rates = rates })) or 0 }
            end
            view.sets[#view.sets + 1] = said
        end
    end
    -- what a slot's piece holds of its set's bonuses: what would go with it (Upgrades: a piece for the
    -- slot has to beat that too)
    view.setLoss = function(slot)
        local name = nameOfSet(result.slots[slot])
        if not name then
            return nil
        end
        local loss = bonusWorth(result.slots, role, name) - bonusWorth(result.slots, role, name, 1)
        return loss > 0.0001 and loss or nil, name, countsOf(result.slots)[name]
    end
    result.gain = result.total - result.currentTotal
    view.result, view.changes, view.gain = result, result.changes, result.gain
    -- what the set's ranged weapon shoots ("arrow" | "bullet"): a hunter's ammo and quiver lists are of that kind
    view.shoots = result.slots[18] and result.slots[18].candidate.piece.shoots or nil
    view.total, view.currentTotal = result.total, result.currentTotal

    for _, slot in ipairs(ns.Pool.Slots()) do
        local now, pick = result.current[slot.id], result.slots[slot.id]
        local row = { slot = slot.id, slotName = slot.name }
        if now then
            row.current, row.currentScore = now.candidate, now.score
        end
        if pick then
            local entry = worth(pick.candidate, hand[slot.id])
            row.pick, row.pickScore, row.parts, row.note, row.boosted = pick.candidate, pick.score, entry.parts, entry.note, entry.boosted
            row.changed = not now or now.candidate ~= pick.candidate
            row.gain = pick.score - (now and now.score or 0)
            local why = options.held[pick.candidate]
            if why == true then
                -- held against a player: said by what it does
                row.held = "pvp"
                local breaks = Loadout.Breakout(pick.candidate.piece)
                local said, words = "PvP utility: ", "held for PvP: " .. (breaks and breaks.words or "breaks control")
                local at = row.note and string.find(row.note, said, 1, true)
                if at then
                    local stop = string.find(row.note, "; ", at, true)
                    row.note = string.sub(row.note, 1, at - 1) .. words .. (stop and string.sub(row.note, stop) or "")
                else
                    row.note = words .. (row.note and ("; " .. row.note) or "")
                end
            elseif why then
                row.pinned = true
                row.pinPlace = Loadout.PinInPlace(slot.id, view.roleKey) or nil -- (held because this is its place)
            end
        elseif now and slot.id == 17 and result.twoHanded then
            row.comesOff, row.changed, row.gain = true, true, -now.score
        end
        if view.bis and pick then -- BiS: which of the picks are still to get
            if pick.candidate.source == "bis" then
                view.bis.toGet = view.bis.toGet + 1
                view.bis.picked[pick.candidate.piece.id or 0] = true
                row.toGet = true
            else
                view.bis.have = view.bis.have + 1
                row.yours = true
            end
        end
        if pick then
            local loss, name, count = view.setLoss(slot.id)
            if loss then
                row.setLoss = loss
                row.note = (row.note and (row.note .. "; ") or "") .. "holds the bonus of " .. count .. " pieces of " .. name
            end
        end
        row.pinMissing = view.pinMissing[slot.id] -- (a pin whose piece is not among what the set may use)
        row.pinIdle = view.pinIdle and view.pinIdle[slot.id] or nil -- (a pin for its place, resting: this is not it)
        view.rows[#view.rows + 1] = row
    end
    if view.banked then -- the bank is switched out: what it has that is better, named on its slot
        Loadout.BankNotes(view, view.banked)
    end
    -- BiS goes as far as the enchants (the user, 2026-12-23: "bis should also go as far to show bis
    -- enchants"): on every piece of the set the enchant that adds the most, over the one it is counted
    -- with - named on the slot's row, and together in the set's number (Loadout.NumberOf leaves them out;
    -- the window adds view.bis.enchantGain).
    mark("numbers")
    breathe("numbers")
    if view.bis and not view.bis.loading and ns.Enchants then
        local found = ns.Enchants.Suggest(view)
        local bySlot = {}
        for _, suggested in ipairs(found and found.rows or {}) do
            bySlot[suggested.slot] = suggested
        end
        view.bis.enchants, view.bis.enchantGain = 0, 0
        for _, row in ipairs(view.rows) do
            local suggested = bySlot[row.slot]
            local piece = row.pick and row.pick.piece
            if suggested and piece then
                row.bisEnchant = { name = suggested.best.name, words = suggested.words, gain = suggested.gain, how = suggested.best.how,
                    estimate = suggested.estimate, now = suggested.now }
                view.bis.enchants = view.bis.enchants + 1
                view.bis.enchantGain = view.bis.enchantGain + suggested.gain
            elseif piece then
                -- nothing beats the one it is counted with (its own, or yours lent to a piece to get): that one
                local words = ns.Enchants.WordsOn(piece) or (piece.carriedAdds and piece.carried) or nil
                if words then
                    row.bisEnchant = { name = words, words = words, gain = 0, kept = true }
                end
            end
        end
    end
    mark("enchants")
    return view
end

------------------------------------------------------------------------
-- A whole raid: one set, and the swaps to carry
------------------------------------------------------------------------
local SINGLES = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 18 }
local TWINS = { { 11, 12 }, { 13, 14 } }
local TINY = 0.000001
local FREE = 0.001 -- a swap that costs no room ranks before any that does
Loadout.BASES = 5              -- how many sets at most are tried as the one to wear

local function keyOf(pick)
    return pick and pick.candidate.key or nil
end

-- The pieces two sets differ in, as the swaps that turn `base` into `ideal` (both { [slot] = { candidate } }):
-- { { slots = { slot, ... }, picks = { [slot] = the pick that goes there, or false: the slot is left
-- empty } }, ... }. A ring or trinket both sets hold keeps the place it has. The hands are one swap where a
-- two-hander comes or goes, or a piece changes hands; else each hand is its own.
function Loadout.SwapUnits(base, ideal)
    local units = {}
    local function unit(slots, first, second)
        local made = { slots = slots, picks = { [slots[1]] = first or false } }
        if slots[2] then
            made.picks[slots[2]] = second or false
        end
        units[#units + 1] = made
    end
    for _, slot in ipairs(SINGLES) do
        if keyOf(base[slot]) ~= keyOf(ideal[slot]) then
            unit({ slot }, ideal[slot])
        end
    end
    for _, twin in ipairs(TWINS) do
        local a, b = twin[1], twin[2]
        local first, second = ideal[a], ideal[b]
        if (first and keyOf(first) == keyOf(base[b])) or (second and keyOf(second) == keyOf(base[a])) then
            first, second = second, first
        end
        if keyOf(base[a]) ~= keyOf(first) then
            unit({ a }, first)
        end
        if keyOf(base[b]) ~= keyOf(second) then
            unit({ b }, second)
        end
    end
    local main, off = keyOf(base[16]) ~= keyOf(ideal[16]), keyOf(base[17]) ~= keyOf(ideal[17])
    if main or off then
        local function twoHander(pick)
            return pick ~= nil and pick.candidate.piece.equipLoc == "INVTYPE_2HWEAPON"
        end
        local crossed = (ideal[16] and keyOf(ideal[16]) == keyOf(base[17])) or (ideal[17] and keyOf(ideal[17]) == keyOf(base[16]))
        if twoHander(base[16]) or twoHander(ideal[16]) or crossed then
            unit({ 16, 17 }, ideal[16], ideal[17])
        else
            if main then
                unit({ 16 }, ideal[16])
            end
            if off then
                unit({ 17 }, ideal[17])
            end
        end
    end
    return units
end

-- how far a set is from what its fight asks: of each thing asked, the share that is missing - together
local function lacking(reach)
    local sum = 0
    for _, need in ipairs(reach or {}) do
        if need.short then
            sum = sum + math.max(0, need.want - need.have) / math.max(1, need.want)
        end
    end
    return sum
end

-- THE SWAPS TO CARRY beside the set `base`, with room for `budget` pieces.
-- groups: { { view (its result.slots: that fight's own best set; view.measure, view.reach), weight (its
-- share of the raid's time), names (its bosses) }, ... }.
-- One swap at a time, the best first: what a fight must have (a share of what it asks, by the fight's
-- weight) before anything that only adds to a number; then the most gained - by the fight's weight - for
-- a piece of room. A piece of the set, or one carried already, costs no room; a swap that loses is not made.
-- Returns { used, bag = { { candidate, names } }, groups = { { set, number, reach, swaps = { { slot, to,
-- from } }, weight, names } } (as they came), number (the fights' numbers by their weights), short (how
-- many fights go without something they ask), shortWeight }.
function Loadout.PlanSwaps(base, groups, budget)
    local inBase, carried = {}, {}
    for _, pick in pairs(base) do
        inBase[pick.candidate.key] = true
    end
    local plan = { used = 0, bag = {}, groups = {}, number = 0, short = 0, shortWeight = 0 }
    for index, group in ipairs(groups) do
        local set = {}
        for slot, pick in pairs(base) do
            set[slot] = pick
        end
        local plain = group.view.measure(set) -- (the group's number in the one set, before any swap)
        plan.groups[index] = { set = set, swaps = {}, units = Loadout.SwapUnits(base, group.view.result.slots), weight = group.weight,
            names = group.names, view = group.view, index = index, number = plain, plain = plain, reach = group.view.reach(set),
            held = type(group.view.heldKeys) == "table" and group.view.heldKeys or {} }
    end
    local function costOf(unit)
        local cost = 0
        for _, slot in ipairs(unit.slots) do
            local key = keyOf(unit.picks[slot] or nil)
            if key and not inBase[key] and not carried[key] then
                cost = cost + 1
            end
        end
        return cost
    end
    local function tryOf(entry, unit)
        if not unit.tried then
            local set = {}
            for slot, pick in pairs(entry.set) do
                set[slot] = pick
            end
            for _, slot in ipairs(unit.slots) do
                set[slot] = unit.picks[slot] or nil
            end
            unit.tried = { set = set, number = entry.view.measure(set), reach = entry.view.reach(set) }
        end
        return unit.tried
    end
    while true do
        local best
        for _, entry in ipairs(plan.groups) do
            local missing = lacking(entry.reach)
            for _, unit in ipairs(entry.units) do
                local cost = not unit.done and costOf(unit) or nil
                if cost and cost <= budget - plan.used then
                    local tried = tryOf(entry, unit)
                    local closes = missing - lacking(tried.reach)
                    local gain = (tried.number - entry.number) * entry.weight
                    local must, rank = closes > TINY, nil
                    -- a piece your pin holds on this fight (a pin for its place) goes on whatever it adds
                    local holds = false
                    for _, slot in ipairs(unit.slots) do
                        local key = keyOf(unit.picks[slot] or nil)
                        holds = holds or (key ~= nil and entry.held[key] == true)
                    end
                    if must then
                        rank = closes * entry.weight / math.max(cost, FREE)
                    elseif holds and closes > -TINY then
                        must, rank = true, entry.weight / math.max(cost, FREE)
                    elseif closes > -TINY and gain > TINY then
                        rank = gain / math.max(cost, FREE)
                    end
                    if rank and (not best or (must and not best.must) or (must == best.must and rank > best.rank * (1 + TINY))) then
                        best = { must = must, rank = rank, entry = entry, unit = unit, cost = cost, tried = tried }
                    end
                end
            end
        end
        if not best then
            break
        end
        local entry, unit = best.entry, best.unit
        for _, slot in ipairs(unit.slots) do
            local pick, from = unit.picks[slot] or nil, entry.set[slot]
            entry.swaps[#entry.swaps + 1] = { slot = slot, slotName = ns.Pool.SLOT_NAMES[slot], to = pick and pick.candidate or nil,
                from = from and from.candidate or nil }
            local key = keyOf(pick)
            if key and not inBase[key] then
                if not carried[key] then
                    carried[key] = { candidate = pick.candidate, groups = {} }
                    plan.bag[#plan.bag + 1] = carried[key]
                    plan.used = plan.used + 1
                end
                carried[key].groups[entry.index] = true
            end
        end
        unit.done = true
        entry.set, entry.number, entry.reach = best.tried.set, best.tried.number, best.tried.reach
        for _, other in ipairs(entry.units) do
            other.tried = nil -- what the others would add is counted on top of this one now
        end
    end
    for _, carriedPiece in ipairs(plan.bag) do
        carriedPiece.names = {}
        for index, entry in ipairs(plan.groups) do
            if carriedPiece.groups[index] then
                for _, name in ipairs(entry.names or {}) do
                    carriedPiece.names[#carriedPiece.names + 1] = name
                end
            end
        end
        carriedPiece.groups = nil
    end
    for _, entry in ipairs(plan.groups) do
        plan.number = plan.number + entry.number * entry.weight
        if lacking(entry.reach) > TINY then
            plan.short = plan.short + 1
            plan.shortWeight = plan.shortWeight + entry.weight
        end
        entry.units, entry.view, entry.held = nil, nil, nil
    end
    return plan
end

-- Fights of nearly one length are one sum: every boss has its own kill time, and a sum a boss would be
-- felt. A fight's step: fights within about an eighth of each other share one (a quarter longer is the
-- next) and are worked out at their middle length - in the raid's number each still weighs its own.
local STEP = math.log(1.25)
function Loadout.FightStep(seconds)
    return math.floor(math.log(math.max(1, seconds)) / STEP + 0.5)
end

-- everything kept for a boss that can change its set, as one line: bosses with the same line are one sum
local function signature(boss, fight, spec, enemies)
    local cdb = ns.cdb
    local kept = type(cdb) == "table" and type(cdb.bosses) == "table" and type(cdb.bosses[boss.id]) == "table" and cdb.bosses[boss.id] or {}
    local resist, need = type(kept.resist) == "table" and kept.resist or {}, type(kept.need) == "table" and kept.need or {}
    local parts = { tostring(Loadout.FightStep(fight)), tostring(kept.armor or ""), tostring(kept.hits or ""), tostring(resist.all or ""),
        -- (its level as the model sees it - 0 to 3 above you - and its kind, where the kind is the one counted)
        "level" .. tostring(spec and spec.offset or ""), "kind" .. tostring(not Loadout.Against() and spec and spec.kind or ""),
        "place" .. Loadout.BossPlaceKey(boss.id), -- (a boss with a place of its own is a sum of its own)
        "enemies" .. tostring(enemies or 1) } -- (and so is one with more enemies in reach than the others)
    for school in pairs(SCHOOL_INDEX) do
        parts[#parts + 1] = school .. "=" .. tostring(resist[school] or "")
    end
    table.sort(parts)
    for _, kind in ipairs(Loadout.NEED_KINDS) do
        parts[#parts + 1] = tostring(need[kind] or "")
    end
    return table.concat(parts, "|")
end

local function setKey(slots)
    local parts = {}
    for _, slot in ipairs(ns.Search.ORDER) do
        parts[#parts + 1] = keyOf(slots[slot]) or "-"
    end
    return table.concat(parts, "|")
end

-- The whole raid. Every boss is worked out as its own target (bosses whose kept numbers are the same,
-- once); each such sum's best set is tried as THE SET to wear - and, where bosses ask for something, the
-- set that reaches all they ask at once - with the swaps the room allows beside it (Loadout.PlanSwaps).
-- The one kept: the least of the raid's time fought without something a boss asks, then the highest
-- number. The view is that set's, with view.raid = { key, name, zone, unit, budget, typed (the room is
-- your own number), used, bag = { { candidate, bosses } }, number, now (as you stand), ideal (every boss
-- in its own best set), groups (how many sums), short = { { name, need, never (its own best set does not
-- reach it either) } }, bosses = { { id, name, fight, number, ideal, swaps, needs } } }.
local function computeRaid(raid)
    local computes = Loadout.stats.computes
    local function one(boss, needs, fight)
        if Loadout.progress then -- (how far it is, for the window: Window.WorkingWords)
            Loadout.progress.done = Loadout.progress.done + 1
        end
        bossAs, needsAs, fightAs = boss.key, needs, fight
        local ok, view = guarded(computeOne)
        bossAs, needsAs, fightAs = nil, nil, nil
        breathe("boss") -- (a boss's sum is done: the next one can wait a frame)
        if not ok then
            error(view, 0)
        end
        return view
    end
    local function done(view)
        if view.pickConsumes then -- (the sum that is shown: its consumables now)
            view.consumes, view.pickConsumes = view.pickConsumes(), nil
        end
        Loadout.stats.computes = computes + 1
        Loadout.last = view
        return view
    end
    -- the sums: bosses alike together, in the raid's order
    local groups, bySignature, total = {}, {}, 0
    for _, boss in ipairs(raid.bosses) do
        bossAs = boss.key
        local spec = Loadout.Target()
        local fight = spec.fight
        local enemies, enemiesFrom = Loadout.Enemies()
        bossAs = nil
        local line = signature(boss, fight, spec, enemies)
        local group = bySignature[line]
        if not group then
            group = { bosses = {}, names = {}, fights = {}, time = 0, enemies = enemies >= 2 and enemies or nil, enemiesFrom = enemiesFrom }
            bySignature[line] = group
            groups[#groups + 1] = group
        end
        group.bosses[#group.bosses + 1] = boss
        group.names[#group.names + 1] = boss.name
        group.fights[boss.id] = fight
        group.time = group.time + fight
        total = total + fight
    end
    local union, asks = {}, false
    -- how far the raid's sums are - only of a sum made in the background: one made straight is done at once
    Loadout.progress = ns.Job and ns.Job.Inside() and { done = 0, of = #groups } or Loadout.progress
    for _, group in ipairs(groups) do
        group.fight = group.time / #group.bosses -- the middle length of its fights
        group.view = one(group.bosses[1], nil, group.fight)
        if not group.view.ready then
            return done(group.view)
        end
        group.weight = group.time / total
        for _, need in ipairs(group.view.reach({})) do
            union[need.kind] = math.max(union[need.kind] or 0, need.want)
            asks = true
        end
    end
    -- the sets to try as the one to wear: each sum's own best, the fights that last longest first
    local order = {}
    for index, group in ipairs(groups) do
        order[index] = group
    end
    table.sort(order, function(a, b)
        if a.weight ~= b.weight then
            return a.weight > b.weight
        end
        return a.bosses[1].id < b.bosses[1].id
    end)
    local bases, seen = {}, {}
    local function offer(view)
        local key = setKey(view.result.slots)
        if not seen[key] then
            seen[key] = true
            bases[#bases + 1] = view
        end
    end
    for _, group in ipairs(order) do
        if #bases < Loadout.BASES then
            offer(group.view)
        end
    end
    if asks then
        local all = one(order[1].bosses[1], union, order[1].fight)
        if all.ready then
            offer(all)
        end
    end
    local budget, typed = Loadout.Swaps()
    local view, plan
    for _, candidate in ipairs(bases) do
        breathe("raid")
        local tried = Loadout.PlanSwaps(candidate.result.slots, groups, budget)
        if not plan or tried.shortWeight < plan.shortWeight - TINY
            or (tried.shortWeight <= plan.shortWeight + TINY and tried.number > plan.number * (1 + TINY)) then
            view, plan = candidate, tried
        end
    end
    local _, unit = Loadout.NumberOf(view)
    local info = { key = raid.key, name = raid.name, zone = raid.zone, kind = raid.kind, unit = unit, budget = budget, typed = typed, used = plan.used, bag = {},
        number = plan.number, now = 0, ideal = 0, groups = #groups, bosses = {}, short = {} }
    for _, carried in ipairs(plan.bag) do
        info.bag[#info.bag + 1] = { candidate = carried.candidate, bosses = carried.names }
    end
    local at = {}
    for index, group in ipairs(groups) do
        local entry = plan.groups[index]
        local own = group.view.measure(group.view.result.slots)
        info.now = info.now + group.weight * group.view.measure(group.view.result.current)
        info.ideal = info.ideal + group.weight * own
        local never = {}
        for _, need in ipairs(group.view.needs or {}) do
            never[need.kind] = need.short or nil
        end
        for _, need in ipairs(entry.reach) do
            need.never = never[need.kind] or nil
        end
        for _, boss in ipairs(group.bosses) do
            at[boss.id] = { id = boss.id, name = boss.name, fight = group.fights[boss.id], number = entry.number, ideal = own, swaps = entry.swaps,
                needs = entry.reach, group = index, plain = entry.plain, enemies = group.enemies, enemiesFrom = group.enemies and group.enemiesFrom or nil }
        end
    end
    for _, boss in ipairs(raid.bosses) do
        at[boss.id].sumAt = groups[at[boss.id].group].fight -- the length its sum was made at
        info.bosses[#info.bosses + 1] = at[boss.id]
        for _, need in ipairs(at[boss.id].needs) do
            if need.short then
                info.short[#info.short + 1] = { name = boss.name, need = need, never = need.never }
            end
        end
    end
    -- on the set's rows: what is swapped in there, and for whom
    local bySlot = {}
    for index, entry in ipairs(plan.groups) do
        for _, swap in ipairs(entry.swaps) do
            bySlot[swap.slot] = bySlot[swap.slot] or {}
            local key = swap.to and swap.to.key or "-"
            local found
            for _, known in ipairs(bySlot[swap.slot]) do
                found = found or (known.key == key and known)
            end
            if not found then
                found = { key = key, to = swap.to, names = {} }
                table.insert(bySlot[swap.slot], found)
            end
            for _, name in ipairs(groups[index].names) do
                found.names[#found.names + 1] = name
            end
        end
    end
    for _, row in ipairs(view.rows) do
        row.swaps = bySlot[row.slot]
    end
    view.raid = info
    return done(view)
end

-- A BOSS'S OWN SET OF A WHOLE RAID (the user, 2026-12-30: "swap items for raid like in osrs - to show for a
-- fight you'd swap in these items and show this really easily"): the one set with that boss's swaps in
-- it, as the changes from what is ON now - so that from the one set it is the boss's swaps, and from
-- another boss's set what that boss had swapped goes back too. { boss, set = { [slot] = candidate | false },
-- changes = { { slot, from, to } }, result = { twoHanded, current } } - changes and result as Equip.Plan
-- reads them of a view; nil where the view is no raid's or has no such boss.
-- (Pieces are told apart by their key: each boss's sum gathered its own copies of them.)
function Loadout.BossChanges(view, bossId)
    local raid = type(view) == "table" and view.ready and view.raid or nil
    if type(raid) ~= "table" or type(view.rows) ~= "table" then
        return nil
    end
    local boss
    for _, known in ipairs(raid.bosses) do
        boss = boss or (known.id == bossId and known)
    end
    if not boss then
        return nil
    end
    local swapped, rows = {}, {}
    for _, swap in ipairs(boss.swaps) do
        swapped[swap.slot] = swap
    end
    for _, row in ipairs(view.rows) do
        rows[row.slot] = row
    end
    local out = { boss = boss, set = {}, changes = {} }
    for _, slot in ipairs(ns.Search.ORDER) do
        local row = rows[slot]
        if row then
            local piece
            if swapped[slot] then
                piece = swapped[slot].to
            elseif not row.comesOff then
                piece = row.pick or row.current
            end
            out.set[slot] = piece or false
            if piece and piece.key ~= (row.current and row.current.key or nil) then
                out.changes[#out.changes + 1] = { slot = slot, from = row.current, to = piece, gain = 0 }
            end
        end
    end
    local main = out.set[16]
    out.result = { twoHanded = type(main) == "table" and type(main.piece) == "table" and main.piece.equipLoc == "INVTYPE_2HWEAPON" or false,
        current = type(view.result) == "table" and view.result.current or {} }
    return out
end

function Loadout.Compute()
    local raid = Loadout.Raid()
    local forRole = roleAs
    if not forRole then
        Loadout.Fresh() -- (the set's own sum: the game is asked again; the tabs' sums after it are handed the same)
    end
    ns.reading = true -- (a sum runs: what is read of the game is kept for it - ns.Kept)
    local view = raid and computeRaid(raid) or computeOne()
    ns.reading = nil
    if ns.Job and ns.Job.Inside() then
        Loadout.progress = nil -- (the background sum is done)
    end
    if not forRole then
        settled = view
    end
    return view
end

-- THE LUCK OF THE SET SHOWN (Model.Luck; the user, 2026-12-27: "sim to 50th percentile of luck but also be
-- able to achieve 100th"). The number stays the average and the gear is picked by it (his pick); this says
-- how far a fight swings: { average, sd, fight, sources, low, high } - low and high the numbers one fight
-- in ten falls under and one in ten goes over. Worked out once for a view, the first time it is asked
-- for; nil where there is no model or no chance in it.
function Loadout.Luck(view)
    local model = type(view) == "table" and view.ready and view.model or nil
    if type(model) ~= "table" or type(model.setState) ~= "table" or type(model.set) ~= "number" or not model.roleFor then
        return nil
    end
    if model.luck == nil then
        local luck = ns.Model.Luck(model.roleFor, model.setState, model.abilities)
        if luck and luck.sd > 0 then
            luck.low, luck.high = ns.Model.LuckAt(luck, -ns.Model.ONE_IN_TEN), ns.Model.LuckAt(luck, ns.Model.ONE_IN_TEN)
            model.luck = luck
        else
            model.luck = false
        end
    end
    return model.luck or nil
end

-- a raid's sums for the report: names and numbers, no piece
function Loadout.RaidReport(view)
    local raid = type(view) == "table" and view.raid or nil
    if not raid then
        return nil
    end
    -- (no limit is said in words: nothing endless goes into a saved file)
    local out = { name = raid.name, key = raid.key, unit = raid.unit, budget = raid.typed and raid.budget or "no limit", used = raid.used, number = raid.number,
        now = raid.now, ideal = raid.ideal, groups = raid.groups, bag = {}, bosses = {} }
    for _, carried in ipairs(raid.bag) do
        out.bag[#out.bag + 1] = tostring(carried.candidate.piece.name) .. " (" .. table.concat(carried.bosses, ", ") .. ")"
    end
    for _, boss in ipairs(raid.bosses) do
        local swaps, short = {}, {}
        for _, swap in ipairs(boss.swaps) do
            swaps[#swaps + 1] = (ns.Pool.SLOT_NAMES[swap.slot] or "?") .. ": " .. (swap.to and tostring(swap.to.piece.name) or "nothing")
        end
        for _, need in ipairs(boss.needs) do
            if need.short then
                short[#short + 1] = need.kind .. " " .. need.have .. "/" .. need.want
            end
        end
        out.bosses[#out.bosses + 1] = { name = boss.name, id = boss.id, fight = boss.fight, number = boss.number, ideal = boss.ideal,
            swaps = swaps, short = short }
    end
    return out
end
