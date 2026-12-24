-- Scenario tests for Loadout Lab Forever: lua tests/run.lua  (from the addon's folder)
package.path = "tests/?.lua;" .. package.path
local Mock = require("wowmock")

local passed, failures = 0, {}

local function check(condition, message)
    if not condition then
        error(message or "check failed", 2)
    end
end

local function equal(actual, expected, message)
    if actual ~= expected then
        error((message and (message .. ": ") or "") .. "expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function near(actual, expected, message)
    if type(actual) ~= "number" or math.abs(actual - expected) > 0.001 then
        error((message and (message .. ": ") or "") .. "expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function scenario(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok and #Mock.errors > 0 then
        ok, err = false, "the addon raised an error: " .. tostring(Mock.errors[1])
    end
    if ok and #Mock.violations > 0 then
        ok, err = false, "the addon worked on a secret: " .. tostring(Mock.violations[1])
    end
    if ok then
        passed = passed + 1
        Mock.realPrint("  ok    " .. name)
    else
        failures[#failures + 1] = name
        Mock.realPrint("  FAIL  " .. name .. "\n          " .. tostring(err):gsub("\n", "\n          "))
    end
end

-- a fresh client; prepare(state) sets the world up before the character logs in
local function start(options, prepare)
    local ns, state = Mock.install(options)
    if prepare then
        prepare(state)
    end
    Mock.login()
    return ns, state
end

local function item(state, id, name, equip, stats, more)
    local entry = { name = name, equip = equip, stats = stats or {} }
    for key, value in pairs(more or {}) do
        entry[key] = value
    end
    state.items[id] = entry
    return id
end

local function printed(text)
    for _, line in ipairs(Mock.printed) do
        if Mock.plain(line):find(text, 1, true) then
            return true
        end
    end
    return false
end

-- the row of a slot in the window's view, as the window words it
local function rowOf(ns, slotName)
    for _, row in ipairs(ns.Window.view.rows) do
        if row.slotName == slotName then
            local what, gain, note = ns.Window.RowText(row)
            return row, Mock.plain(what), Mock.plain(gain), note
        end
    end
    error("no row " .. slotName, 2)
end

local function open()
    Mock.slash("")
end

-- a stand-in for AKForeverBiomes' public table
local function biomes(here, items)
    local api = { version = 1, listeners = {} }
    api.here = here
    function api.Here() return { biomes = api.here, zones = {} } end
    function api.Biomes()
        return { { key = "snowy", name = "Snowy", short = "Snowy" }, { key = "mountain", name = "Mountainous", short = "Mountain" } }
    end
    function api.Item(id) return items[id] end
    function api.Counts(where, place)
        for _, entry in ipairs(where) do
            if type(entry) == "string" and place.biomes[entry] then
                return true
            end
        end
        return false
    end
    function api.OnChange(fn) api.listeners[#api.listeners + 1] = fn end
    return api
end

Mock.realPrint("Loadout Lab Forever scenarios")

------------------------------------------------------------------------
-- The sums
------------------------------------------------------------------------
scenario("a talent's words 'Attack Power by 100% of your Intellect' are read as attack power from Intellect", function()
    local ns = start()
    local effects = ns.Talents.Parse("Increases your Attack Power by an amount equal to 100% of your Intellect.")
    equal(#effects, 2, "plain 'attack power' is the melee kind and the ranged kind")
    equal(effects[1].kind, "ap")
    equal(effects[1].stat, "int")
    near(effects[1].each, 1)
    equal(effects[2].kind, "rap")
    local sum = ns.Talents.Effects({ { text = "Increases your Intellect by 10%.", rank = 5 } })
    near(sum.stat.int, 1.1)
end)

scenario("a talent that works by chance or for a while is not counted", function()
    local ns = start()
    equal(#ns.Talents.Parse("Your critical strikes have a 50% chance to increase your Strength by 10% for 15 sec."), 0)
    equal(#ns.Talents.Parse("Increases your Agility by 10% while in Cat Form."), 0)
end)

scenario("a stepped stat counts its first 20 points once and every later point at the rate", function()
    local ns = start()
    near(ns.Rates.Stepped(10, 100, 20, 15), 150)
    near(ns.Rates.Stepped(10, 15, 20, 15), 5 + 5 * 15)
end)

scenario("the stat table is sorted into stats, ratings and resistances; a key nothing converts is kept for the report", function()
    local ns = start()
    local read = ns.Items.ReadStats({
        ITEM_MOD_STRENGTH_SHORT = 12, ITEM_MOD_CRIT_RATING_SHORT = 14, RESISTANCE0_NAME = 300, RESISTANCE2_NAME = 10,
        ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 41.5, ITEM_MOD_SOMETHING_NEW = 3, ITEM_MOD_AGILITY_SHORT = Mock.secret(),
    })
    equal(read.flat.str, 12)
    equal(read.flat.armor, 300)
    equal(read.flat.dps, 41.5)
    equal(read.rating.meleeCrit, 14)
    equal(read.rating.spellCrit, 14)
    equal(read.resist.fire, 10)
    equal(read.flat.agi, nil, "a secret entry is passed over")
    equal(ns.Items.otherKeys.ITEM_MOD_SOMETHING_NEW, 3)
end)

scenario("a tooltip's lines give the green per cents, the speed, a red requirement and Unique-Equipped", function()
    local ns = start()
    local said = ns.Items.ReadLines({
        { leftText = "Stormcaller's Blade" },
        { leftText = "Unique-Equipped" },
        { leftText = "One-Hand", rightText = "Sword" },
        { leftText = "40 - 80 Damage", rightText = "Speed 2.60" },
        { leftText = "(23.1 damage per second)" },
        { leftText = "Requires Level 62", leftColor = { r = 1, g = 0.125, b = 0.125 } },
        { leftText = "Equip: Improves your chance to get a critical strike by 1%." },
        { leftText = "Equip: Improves your chance to hit with spells by 2%." },
        { leftText = "Equip: +30 Attack Power." },
        { leftText = "Use: Summons a storm." },
        { leftText = "Equip: Does something nobody can price." },
    })
    equal(said.unique, true)
    equal(said.speed, 2.6)
    equal(said.dps, 23.1)
    equal(said.unusable, "Requires Level 62")
    equal(said.percent.physCrit, 1)
    equal(said.percent.spellHit, 2)
    equal(said.flat.ap, 30)
    equal(#said.uncounted, 2)
end)

scenario("a bonus of a place is kept apart from what the piece always gives", function()
    local ns = start()
    local said = ns.Items.ReadLines({
        { leftText = "Crag Band" },
        { leftText = "Equip: Strength increased by 6 in Mountainous areas." },
        { leftText = "Equip: Improves your chance to get a critical strike by 1.0%. This effect is doubled in Snowy areas." },
        { leftText = "Equip: Sometimes heals the bearer. This effect occurs twice as often in Strongholds and Cities." },
    })
    equal(said.flat.str, nil, "the Strength counts only in the place")
    equal(said.percent.physCrit, 1, "the crit before the place sentence always counts")
    equal(#said.boosts, 3)
    equal(said.boosts[1].adds.flat.str, 6)
    local gate = ns.Items.ReadLines({
        { leftText = "Gate Charm" },
        { leftText = "Equip: Healing increased by 11. This effect is doubled in Strongholds and Cities." },
    })
    equal(gate.flat.healing, 11, "a name and an amount, always")
    equal(gate.boosts[1].adds.flat.healing, 11, "... and once more in the place")
    equal(said.boosts[2].adds.percent.physCrit, 1, "doubled: the line's own amount once more")
    equal(said.boosts[3].unread, true)
    equal(#said.uncounted, 0)
end)

scenario("an enchant's words are read: stats either way round, all stats, a per cent; what is not read is said", function()
    local ns = start()
    equal(ns.Items.ReadAdds("+7 Strength").flat.str, 7)
    equal(ns.Items.ReadAdds("Agility +15").flat.agi, 15)
    local all = ns.Items.ReadAdds("+4 All Stats")
    equal(all.flat.sta, 4)
    equal(all.flat.spi, 4)
    local mixed, unread = ns.Items.ReadAdds("+24 Attack Power/+1% Hit/Crusader")
    equal(mixed.flat.ap, 24)
    equal(mixed.percent.physHit, 1)
    equal(unread[1], "crusader")
    equal(ns.Items.ReadAdds("Crusader"), nil)
end)

scenario("a piece's stats become what they give this character: attack power, health, mana, crit", function()
    local ns = start()
    local piece = ns.Items.Build({ equipLoc = "INVTYPE_HEAD" }, {
        ITEM_MOD_STRENGTH_SHORT = 10, ITEM_MOD_STAMINA_SHORT = 10, ITEM_MOD_INTELLECT_SHORT = 10, ITEM_MOD_AGILITY_SHORT = 10,
        ITEM_MOD_CRIT_RATING_SHORT = 20,
    }, nil)
    local rates = { str = 100, agi = 80, sta = 120, int = 150, spi = 90, hpPerSta = 10, apPerStr = 2, critPerAgi = 0.05,
        spellCritPerInt = 0.02, rating = { meleeCrit = 0.1 } }
    local out = ns.Worth.Outputs(piece, rates, nil, false)
    near(out.ap, 20)
    near(out.health, 100)
    near(out.mana, 150)
    near(out.meleeCrit, 0.5 + 2, "Agility's crit and the rating's")
    near(out.spellCrit, 0.2, "no rate for the spell rating: Intellect's alone")
    near(out.armor, 20, "2 a point of Agility")
end)

scenario("Intellect counts as attack power when a talent says so, and a talent's 10% more Intellect counts too", function()
    local ns = start()
    local piece = ns.Items.Build({ equipLoc = "INVTYPE_HEAD" }, { ITEM_MOD_INTELLECT_SHORT = 10 }, nil)
    local talents = ns.Talents.Effects({
        { text = "Increases your Attack Power by an amount equal to 100% of your Intellect." },
        { text = "Increases your Intellect by 10%." },
    })
    local out = ns.Worth.Outputs(piece, { int = 150, str = 100, agi = 80, sta = 100, spi = 90 }, talents, false)
    near(out.ap, 11)
    near(out.mana, 165)
end)

scenario("a place's bonus is in the numbers only where the place counts", function()
    local ns = start()
    local piece = ns.Items.Build({ equipLoc = "INVTYPE_FINGER" }, {}, {
        { leftText = "Crag Band" }, { leftText = "Equip: Strength increased by 6 in Mountainous areas." },
    })
    local rates = { str = 100, agi = 80, sta = 100, int = 100, spi = 90, apPerStr = 2 }
    near(ns.Worth.Outputs(piece, rates, nil, false).ap, 0)
    near(ns.Worth.Outputs(piece, rates, nil, true).ap, 12)
end)

scenario("the words of a green line count only where the stat table says nothing of it", function()
    local ns = start()
    local lines = { { leftText = "Belt" }, { leftText = "Equip: +30 Attack Power." } }
    local told = ns.Items.Build({ equipLoc = "INVTYPE_WAIST" }, { ITEM_MOD_ATTACK_POWER_SHORT = 30 }, lines)
    equal(told.flat.ap, 30, "the table has it: not counted twice")
    equal(told.fromText, nil)
    local untold = ns.Items.Build({ equipLoc = "INVTYPE_WAIST" }, {}, lines)
    equal(untold.flat.ap, 30)
    equal(untold.fromText, true)
    local out = ns.Worth.Outputs(untold, { str = 100, agi = 80, sta = 100, int = 100, spi = 90 }, nil, false)
    near(out.ap, 30, "the piece's own attack power is in the number")
    near(out.rap, 30)
end)

scenario("Spirit becomes mana every five seconds, and only its casting share while casting", function()
    local ns = start()
    local piece = ns.Items.Build({ equipLoc = "INVTYPE_NECK" }, { ITEM_MOD_SPIRIT_SHORT = 20, ITEM_MOD_MANA_REGENERATION_SHORT = 4 }, nil)
    local out = ns.Worth.Outputs(piece, { str = 100, agi = 80, sta = 100, int = 100, spi = 90, mp5PerSpirit = 0.25, castingShare = 0.3 }, nil, false)
    near(out.mp5, 9)
    near(out.mp5Casting, 5.5)
end)

scenario("weapon damage from an enchant counts as attack power by the weapon's speed", function()
    local ns = start()
    local piece = ns.Items.Build({ equipLoc = "INVTYPE_WEAPONMAINHAND" }, {}, {
        { leftText = "Blade" }, { leftText = "10 - 20 Damage", rightText = "Speed 2.50" }, { leftText = "+5 Weapon Damage", type = 15 },
    })
    near(ns.Worth.Outputs(piece, {}, nil, false).ap, 28)
    local gloves = ns.Items.Build({ equipLoc = "INVTYPE_HAND" }, {}, { { leftText = "Gloves" }, { leftText = "+5 Weapon Damage", type = 15 } })
    near(ns.Worth.Outputs(gloves, { weaponSpeed = 3.5 }, nil, false).ap, 20, "not a weapon: the speed of the one in hand")
end)

scenario("1% crit is weighed as 1% of your white damage, said as attack power; a weapon counts by its hand", function()
    local ns = start()
    local role = ns.Worth.Role("melee")
    local rates = { swingDps = 60, level = 60 }
    local total = ns.Worth.Score({ ap = 10, meleeCrit = 1 }, role, { rates = rates })
    near(total, 10 + 60 * 14 / 100)
    near(ns.Worth.Score({ dps = 40 }, role, { rates = rates, hand = "main" }), 560)
    near(ns.Worth.Score({ dps = 40 }, role, { rates = rates, hand = "off" }), 280)
    near(ns.Worth.Score({ dps = 40 }, role, { rates = rates }), 0, "no hand named: a weapon's damage counts for nothing")
    near(ns.Worth.Score({ dps = 40 }, ns.Worth.Role("caster"), { rates = rates, hand = "main" }), 0)
    local _, parts = ns.Worth.Score({ ap = 10, health = 100 }, role, { rates = rates })
    equal(parts[1].output, "ap", "the biggest part first")
end)

scenario("your own weight lies over the starting one, for a plain output and for a per cent", function()
    local ns = start()
    local role = ns.Worth.Role("caster", { spellDamage = 2, spellCrit = 20, health = "x" })
    equal(role.weights.spellDamage, 2)
    equal(role.percent.spellCrit[2], 20)
    equal(role.weights.health, 0.01, "what is not a number changes nothing")
    equal(ns.Worth.ROLES.caster.weights.spellDamage, 1, "the starting values stay as they are")
end)

------------------------------------------------------------------------
-- The search
------------------------------------------------------------------------
local function candidate(key, equipLoc, score, more)
    local entry = { key = key, source = "bags", piece = { equipLoc = equipLoc, id = more and more.id or key, name = key, unique = more and more.unique }, score = score }
    if more and more.worn then
        entry.source, entry.invSlot = "worn", more.worn
    end
    entry.off = more and more.off
    return entry
end

local function scoreOf(entry, hand)
    if hand == "off" and entry.off then
        return entry.off
    end
    return entry.score
end

scenario("each slot gets its best piece, and a worn piece that is as good stays on", function()
    local ns = start()
    local result = ns.Search.Best({
        candidate("old helm", "INVTYPE_HEAD", 10, { worn = 1 }),
        candidate("new helm", "INVTYPE_HEAD", 14),
        candidate("worn legs", "INVTYPE_LEGS", 8, { worn = 7 }),
        candidate("same legs", "INVTYPE_LEGS", 8),
    }, scoreOf)
    equal(result.slots[1].candidate.key, "new helm")
    equal(result.slots[7].candidate.key, "worn legs")
    equal(#result.changes, 1)
    near(result.changes[1].gain, 4)
    near(result.gain, 4)
end)

scenario("the best two rings are picked, and one of them that is already on keeps its finger", function()
    local ns = start()
    local result = ns.Search.Best({
        candidate("weak ring", "INVTYPE_FINGER", 1, { worn = 11 }),
        candidate("good ring", "INVTYPE_FINGER", 5, { worn = 12 }),
        candidate("best ring", "INVTYPE_FINGER", 9),
    }, scoreOf)
    equal(result.slots[12].candidate.key, "good ring", "it stays on its finger")
    equal(result.slots[11].candidate.key, "best ring")
    equal(#result.changes, 1)
    equal(result.changes[1].slot, 11)
end)

scenario("a Unique-Equipped ring is not worn twice", function()
    local ns = start()
    local result = ns.Search.Best({
        candidate("band a", "INVTYPE_FINGER", 9, { id = 77, unique = true }),
        candidate("band b", "INVTYPE_FINGER", 9, { id = 77, unique = true }),
        candidate("plain", "INVTYPE_FINGER", 2),
    }, scoreOf)
    local picked = { result.slots[11].candidate.key, result.slots[12].candidate.key }
    table.sort(picked)
    equal(picked[1], "band a")
    equal(picked[2], "plain")
end)

scenario("a two-hander is picked over a weaker pair, and the pair over a weaker two-hander", function()
    local ns = start()
    local pieces = {
        candidate("sword", "INVTYPE_WEAPONMAINHAND", 10, { worn = 16 }),
        candidate("shield", "INVTYPE_SHIELD", 6, { worn = 17 }),
        candidate("maul", "INVTYPE_2HWEAPON", 20),
    }
    local result = ns.Search.Best(pieces, scoreOf)
    equal(result.slots[16].candidate.key, "maul")
    equal(result.slots[17], nil)
    equal(result.twoHanded, true)
    near(result.gain, 4)
    pieces[3].score = 15
    result = ns.Search.Best(pieces, scoreOf)
    equal(result.slots[16].candidate.key, "sword")
    equal(result.slots[17].candidate.key, "shield")
    equal(#result.changes, 0)
end)

scenario("a one-hander goes in the off hand only for a character that can dual wield, at the off hand's worth", function()
    local ns = start()
    local pieces = {
        candidate("axe", "INVTYPE_WEAPON", 10, { off = 5 }),
        candidate("mace", "INVTYPE_WEAPON", 8, { off = 4 }),
    }
    local single = ns.Search.Best(pieces, scoreOf, { dualWield = false })
    equal(single.slots[16].candidate.key, "axe")
    equal(single.slots[17], nil)
    local dual = ns.Search.Best(pieces, scoreOf, { dualWield = true })
    equal(dual.slots[16].candidate.key, "axe")
    equal(dual.slots[17].candidate.key, "mace")
    near(dual.total, 14)
end)

------------------------------------------------------------------------
-- In the game
------------------------------------------------------------------------
local STR = "ITEM_MOD_STRENGTH_SHORT"

scenario("the window lists a better piece from the bags with what it gains", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 1003, "Linen Cloth", "")
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    open()
    check(ns.Window.IsShown(), "the window is up")
    local row, what, gain = rowOf(ns, "Head")
    equal(what, "New Helm")
    equal(gain, "+20")
    equal(row.changed, true)
    equal(Mock.plain(ns.Window.Summary(ns.Window.view)), "1 change, worth +20 attack power")
    equal(ns.Window.view.roleKey, "melee", "an Enhancement shaman: melee")
    local label, enabled = ns.Window.EquipState(ns.Window.view)
    equal(label, "Equip 1")
    equal(enabled, true)
end)

scenario("Equip puts the picks on, the old pieces land in the bags, and the window then says nothing is left to change", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 1011, "Old Ring", "INVTYPE_FINGER", { [STR] = 1 })
        item(state, 1012, "New Ring", "INVTYPE_FINGER", { [STR] = 5 })
        Mock.wear(1, 1001)
        Mock.wear(11, 1011)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1012)
    end)
    open()
    _G.LoadoutLabForeverEquip:Click()
    equal(Mock.wornId(1), 1002)
    equal(Mock.bagId(0, 1), 1001)
    equal(Mock.wornId(12), 1012, "the free finger takes the new ring")
    equal(Mock.wornId(11), 1011)
    equal(ns.Window.said, "Put on 2 of 2.")
    Mock.frame()
    equal(Mock.plain(ns.Window.Summary(ns.Window.view)), "You wear the best you have for this.")
    equal(#Mock.blocked, 0)
end)

scenario("nothing is put on in a fight: the button cannot be pressed and no protected call is made", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    Mock.combat(true)
    Mock.frame()
    local _, enabled = ns.Window.EquipState(ns.Window.view)
    equal(enabled, false)
    local run = ns.Equip.Run(ns.Window.view)
    equal(run.refused, "not in a fight")
    equal(Mock.wornId(1), 1001)
    equal(#Mock.blocked, 0)
    equal(state.equips, 0)
end)

scenario("a piece that would bind when put on is left out and counted", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "Helm For Sale", "INVTYPE_HEAD", { [STR] = 30 }, { bind = 2 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002, { bound = false })
    end)
    open()
    local row = rowOf(ns, "Head")
    equal(row.changed, false)
    equal(ns.Window.view.leftOut.bind, 1)
    check(Mock.plain(ns.Window.Summary(ns.Window.view)):find("Left out: 1 would bind when put on", 1, true), "the footer says so")
end)

scenario("a piece with a red line on its tooltip, or above your level, is left out", function()
    local ns = start({ level = 40 }, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "Plate Helm", "INVTYPE_HEAD", { [STR] = 30 }, { lines = { { left = "Head", right = "Plate", rightRed = true } } })
        item(state, 1003, "Helm Of Later", "INVTYPE_HEAD", { [STR] = 40 }, { minLevel = 50 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    open()
    equal(rowOf(ns, "Head").changed, false)
    equal(ns.Window.view.leftOut.unusable, 2)
end)

scenario("a piece that is no longer where the search saw it is skipped, with the reason", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    state.bags[0][1] = nil -- sold, moved, mailed - without an event the window heard
    local run = ns.Window.Equip()
    equal(run.done, 0)
    equal(ns.Window.said, "Put on 0 of 1. Skipped: Head (no longer where it was).")
    equal(Mock.wornId(1), 1001)
end)

scenario("while the sheet keeps its numbers secret nothing is worked out; what it told before is remembered", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        state.secretSheet = true
    end)
    open()
    equal(ns.Window.view.ready, false)
    check(ns.Window.Summary(ns.Window.view):find("has not told its numbers", 1, true), "the window says why")
    local label, enabled = ns.Window.EquipState(ns.Window.view)
    equal(enabled, false)
    state.secretSheet = false
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Window.view.ready, true)
    state.secretSheet = true
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Window.view.ready, true, "the rates told once stand")
    local _, what = rowOf(ns, "Head")
    equal(what, "New Helm")
end)

scenario("the role menu changes what is best: a healer's piece for Healing, a fighter's for Melee damage", function()
    local ns = start(nil, function(state)
        item(state, 1001, "War Helm", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 1002, "Mending Crown", "INVTYPE_HEAD", { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 40 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    equal(rowOf(ns, "Head").changed, false)
    -- (a tab a role since 2026-12-21; a drop-down before)
    local tabs, shown = ns.Window.tabs, 0
    for _, tab in ipairs(tabs) do
        shown = shown + (tab:IsShown() and 1 or 0)
    end
    equal(shown, 4, "a shaman's roles: three jobs and mana regen")
    equal(tabs[4].key, "regen")
    equal(tabs[1].key, "melee")
    equal(tabs[1].lit, true)
    equal(tabs[3].lit, false)
    tabs[3]:Click()
    Mock.frame()
    equal(ns.Window.view.roleKey, "healer")
    local _, what, gain = rowOf(ns, "Head")
    equal(what, "Mending Crown")
    equal(gain, "+40")
    equal(ns.cdb.role, "healer", "kept with the character")
end)

local HIT_LINE = "Equip: Improves your chance to hit by 1%."

scenario("the regen goal picks what brings the most mana back while casting", function()
    local ns = start(nil, function(state)
        state.sheet.castingShare = 0.3
        item(state, 1001, "War Helm", "INVTYPE_HEAD", { [STR] = 30 })
        item(state, 1002, "Spirit Cowl", "INVTYPE_HEAD", { ITEM_MOD_SPIRIT_SHORT = 20 })
        item(state, 1003, "Wellspring Cap", "INVTYPE_HEAD", { ITEM_MOD_MANA_REGENERATION_SHORT = 4 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    Mock.slash("role regen")
    open()
    local _, what, gain = rowOf(ns, "Head")
    equal(what, "Wellspring Cap", "4 outright beats 20 Spirit at 0.5 a point and a 30% share: 3")
    equal(gain, "+4")
    equal(ns.Window.view.role.unit, "mana per 5 sec while casting")
    equal(_G.LoadoutLabForeverHit:IsShown(), false, "no hit box for a goal that does not hit")
end)

scenario("hit at least: worth is given up for hit only as far as the wish needs", function()
    local ns = start(nil, function(state)
        item(state, 1001, "War Helm", "INVTYPE_HEAD", { [STR] = 30 })
        item(state, 1002, "Keen Helm", "INVTYPE_HEAD", { [STR] = 5 }, { lines = { HIT_LINE } })
        item(state, 1011, "War Gloves", "INVTYPE_HAND", { [STR] = 30 })
        item(state, 1012, "Keen Gloves", "INVTYPE_HAND", { [STR] = 20 }, { lines = { HIT_LINE } })
        Mock.wear(1, 1001)
        Mock.wear(10, 1011)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1012)
    end)
    open()
    equal(#ns.Window.view.changes, 0, "no wish: the hit pieces are worth less (1% = 8.4 attack power)")
    equal(ns.Window.view.hit, nil)
    Mock.slash("hit 1")
    Mock.frame()
    local view = ns.Window.view
    equal(#view.changes, 1, "one per cent is wanted: the cheaper of the two hit pieces goes on")
    local _, hands, gain = rowOf(ns, "Hands")
    equal(hands, "Keen Gloves")
    equal(gain, "-11.6", "20 attack power less, 8.4 back for the hit")
    equal(rowOf(ns, "Head").changed, false)
    near(view.hit.have, 1)
    equal(view.hit.short, false)
    check(Mock.plain(ns.Window.Summary(view)):find("Hit 1% (1% wanted).", 1, true), "the footer says what the set reaches")
    check(printed("Melee damage: hit at least 1%."), "the command answers")
    equal(_G.LoadoutLabForeverHit:GetText(), "1", "the box shows the wish")
    -- two per cent: both
    _G.LoadoutLabForeverHit:SetText("2")
    _G.LoadoutLabForeverHit.scripts.OnEnterPressed(_G.LoadoutLabForeverHit)
    Mock.frame()
    equal(#ns.Window.view.changes, 2)
    near(ns.Window.view.hit.have, 2)
    -- three: nothing you have reaches it - the most hit there is, and the window says so
    Mock.slash("hit 3")
    Mock.frame()
    equal(ns.Window.view.hit.short, true)
    near(ns.Window.view.hit.have, 2)
    check(Mock.plain(ns.Window.Summary(ns.Window.view)):find("Hit 2% - 3% cannot be reached with what you have.", 1, true), "said in the footer")
    Mock.slash("hit off")
    Mock.frame()
    equal(#ns.Window.view.changes, 0)
    equal(ns.cdb.minHit.melee, nil)
end)

scenario("hit at least counts what talents give: the sheet's hit less the worn pieces', plus the picked ones'", function()
    local ns = start(nil, function(state)
        state.sheet.hit.melee = 4 -- three from talents, one from the helm that is on
        item(state, 1001, "Keen Helm", "INVTYPE_HEAD", { [STR] = 5 }, { lines = { HIT_LINE } })
        item(state, 1002, "War Helm", "INVTYPE_HEAD", { [STR] = 30 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    Mock.slash("hit 3")
    open()
    local view = ns.Window.view
    near(view.hit.base, 3)
    near(view.hit.have, 3, "the talents alone reach it: the helm with no hit goes on")
    equal(rowOf(ns, "Head").changed, true)
    Mock.slash("hit 4")
    Mock.frame()
    equal(rowOf(ns, "Head").changed, false, "four are wanted: the helm with the hit stays on")
    near(ns.Window.view.hit.have, 4)
    Mock.slash("role healer")
    Mock.slash("hit 5")
    check(printed("Healing does not live by hitting"), "a healer has no hit to reach")
end)

scenario("the slots are drawn as on the character sheet: the picked piece's picture, a green edge where it changes", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 1011, "Good Gloves", "INVTYPE_HAND", { [STR] = 10 })
        Mock.wear(1, 1001)
        Mock.wear(10, 1011)
        Mock.carry(0, 1, 1002)
    end)
    open()
    local bySlot = {}
    for index, slot in ipairs(ns.Pool.SLOTS) do
        bySlot[slot.name] = ns.Window.slots[index]
    end
    equal(#ns.Window.slots, 17)
    local head, hands, neck = bySlot["Head"], bySlot["Hands"], bySlot["Neck"]
    equal(head.icon.texture, 134400, "the picked piece's picture")
    equal(head.icon:IsShown(), true)
    equal(head.edge:IsShown(), true, "a change: the green edge")
    equal(head.icon.alpha, 1)
    equal(Mock.plain(head.name:GetText()), "New Helm")
    equal(Mock.plain(head.gain:GetText()), "+20")
    equal(hands.edge:IsShown(), false, "what stays on has no edge and steps back")
    equal(hands.icon.alpha, 0.55)
    equal(Mock.plain(hands.name:GetText()), "Good Gloves")
    equal(neck.icon:IsShown(), false, "an empty slot shows the slot's own picture")
    equal(neck.empty.texture, "Interface\\PaperDoll\\UI-PaperDoll-Slot-NECKSLOT")
    -- hovering a slot: the piece, what its worth is made of, what is on now
    head.scripts.OnEnter(head)
    equal(_G.GameTooltip.owner, head)
    local lines = table.concat(_G.GameTooltip.lines, "\n")
    check(lines:find("Worth for Melee damage: 40 attack power", 1, true), "the worth")
    check(lines:find("Now on: Old Helm (20)", 1, true), "what is on now")
end)

scenario("every slot stands where the character sheet has it: eight a side, the weapons side by side in the middle of the bottom", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        Mock.wear(1, 1001)
    end)
    _G.GetInventoryItemTexture = function(unit, id)
        return unit == "player" and id == 4 and 135005 or nil -- a shirt is on, no tabard
    end
    open()
    local at = {}
    for index, slot in ipairs(ns.Pool.SLOTS) do
        at[slot.name] = ns.Window.slots[index]
    end
    local function row(name)
        local widget = at[name]
        return widget.point[1], widget.point[2], widget.point[3]
    end
    local corner, x, top = row("Head")
    equal(corner, "TOPLEFT")
    equal(x, 12)
    local step = 42
    -- the left column, top to bottom: head, neck, shoulder, back, chest, (shirt), (tabard), wrist
    for place, name in ipairs({ "Head", "Neck", "Shoulder", "Back", "Chest", false, false, "Wrist" }) do
        if name then
            local c, cx, cy = row(name)
            equal(c, "TOPLEFT", name)
            equal(cx, 12, name)
            equal(cy, top - (place - 1) * step, name .. " is place " .. place .. " of the left column")
        end
    end
    -- the right column: hands, waist, legs, feet, the rings, the trinkets
    for place, name in ipairs({ "Hands", "Waist", "Legs", "Feet", "Ring 1", "Ring 2", "Trinket 1", "Trinket 2" }) do
        local c, cx, cy = row(name)
        equal(c, "TOPRIGHT", name)
        equal(cx, -12, name)
        equal(cy, top - (place - 1) * step, name .. " is place " .. place .. " of the right column")
    end
    equal(select(3, row("Wrist")), select(3, row("Trinket 2")), "the wrist sits level with the second trinket, as on the sheet")
    -- the words of a column's slot run inward from it
    equal(at["Head"].wordsAt, "RIGHT")
    equal(at["Hands"].wordsAt, "LEFT")

    -- the shirt's and the tabard's places: shown, faded, not part of a set
    equal(#ns.Window.others, 2)
    local shirt, tabard = ns.Window.others[1], ns.Window.others[2]
    equal(shirt.point[2], 12)
    equal(shirt.point[3], top - 5 * step, "the shirt is place 6 of the left column")
    equal(tabard.point[3], top - 6 * step, "the tabard place 7")
    equal(shirt.icon.texture, 135005, "the shirt that is on")
    equal(shirt.icon:IsShown(), true)
    equal(shirt.icon.alpha, 0.3, "faded")
    equal(tabard.icon:IsShown(), false, "no tabard on: the slot's own picture")
    equal(tabard.empty.texture, "Interface\\PaperDoll\\UI-PaperDoll-Slot-TABARDSLOT")
    shirt.scripts.OnEnter(shirt)
    equal(table.concat(_G.GameTooltip.lines, " / "), "Shirt / Not gear: a set leaves it as it is.")
    equal(#ns.Window.slots, 17, "they are not among the slots a set fills")
    equal(#ns.Window.view.rows, 17)

    -- the weapons: under the columns, side by side, in the middle of the window
    local _, mainX, handsY = row("Main hand")
    local _, offX, offY = row("Off hand")
    local _, rangedX, rangedY = row("Ranged")
    equal(handsY, top - 8 * step - 6, "under the eight rows")
    equal(offY, handsY)
    equal(rangedY, handsY)
    equal(offX - mainX, 42, "side by side")
    equal(rangedX - offX, 42)
    equal(mainX + (rangedX + 36 - mainX) / 2, 590 / 2, "the three stand in the middle")
    equal(at["Main hand"].wordsAt, "LEFT", "the main hand's words: to its left")
    equal(at["Off hand"].wordsAt, "UNDER", "the off hand's: under it")
    equal(at["Ranged"].wordsAt, "RIGHT", "the ranged slot's: to its right")
    equal(#Mock.errors, 0)
end)

scenario("a piece boosted in the place you stand in wins there, and not under 'No place'", function()
    local api = biomes({ mountain = true }, { [1002] = { { where = { "mountain" } } } })
    local ns = start({ biomes = api }, function(state)
        item(state, 1001, "Plain Band", "INVTYPE_FINGER", { [STR] = 4 })
        item(state, 1002, "Crag Band", "INVTYPE_FINGER", { [STR] = 1 }, { lines = { "Equip: Strength increased by 6 in Mountainous areas." } })
        item(state, 1004, "Other Band", "INVTYPE_FINGER", { [STR] = 3 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1004)
        Mock.carry(0, 1, 1002)
    end)
    open()
    local row, what, gain = rowOf(ns, "Ring 2")
    equal(what, "Crag Band")
    equal(gain, "+8", "(1 + 6) Strength against 3, 2 attack power a point")
    equal(row.boosted, true)
    local menu = Mock.menu(_G.LoadoutLabForeverPlace)
    equal(menu[1].text, "Here (Mountain)")
    equal(menu[2].text, "No place")
    menu[2].pick()
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, false)
    -- packing for a Snowy zone: the bonus of a Mountainous place does not count there
    Mock.menu(_G.LoadoutLabForeverPlace)[3].pick()
    Mock.frame()
    equal(ns.Window.view.placeChoice, "snowy")
    equal(rowOf(ns, "Ring 2").changed, false)
    -- you walk out of the mountains: the other addon says so and the window follows
    Mock.menu(_G.LoadoutLabForeverPlace)[1].pick()
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, true)
    api.here = {}
    api.listeners[1]()
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, false)
end)

scenario("a bonus that holds only against one kind of monster is kept apart from what the piece always gives", function()
    local ns = start()
    local said = ns.Items.ReadLines({
        { leftText = "Seal of the Dawn" },
        { leftText = "Equip: +81 Attack Power when fighting Undead.  It also allows the acquisition of Scourgestones." },
        { leftText = "Equip: Increases damage done to Undead and Demons by magical spells and effects by up to 85." },
        { leftText = "Equip: Increases attack power by 45 when fighting Demons." },
        { leftText = "Equip: Does something strange against Beasts." },
        { leftText = "Equip: +10 Attack Power." },
    })
    equal(said.flat.ap, 10, "only the plain line is what the piece always gives")
    equal(said.flat.spellDamage, nil)
    equal(#said.versus, 4)
    equal(said.versus[1].kinds.undead, true)
    equal(said.versus[1].kinds.demon, nil)
    equal(said.versus[1].adds.flat.ap, 81)
    equal(said.versus[2].kinds.undead, true)
    equal(said.versus[2].kinds.demon, true)
    equal(said.versus[2].adds.flat.spellDamage, 85)
    equal(said.versus[3].kinds.demon, true)
    equal(said.versus[3].adds.flat.ap, 45)
    equal(said.versus[4].kinds.beast, true)
    equal(said.versus[4].adds, nil, "named, not read")
    equal(#said.uncounted, 0, "said by its own note, not as an effect nobody read")
    local plain = ns.Items.ReadLines({ { leftText = "x" }, { leftText = "Equip: Increases your resistance against Fire by 10." },
        { leftText = "Equip: Undead flee from the wearer." } })
    equal(#plain.versus, 0, "'against' with no kind of monster is no such bonus, nor is a kind with no 'against'")
    equal(#plain.uncounted, 2)
end)

scenario("a general set leaves a bonus against Undead out; chosen against Undead, it counts", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Plain Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
        item(state, 1002, "Seal of the Dawn", "INVTYPE_TRINKET", {}, { lines = { "Equip: +81 Attack Power when fighting Undead." } })
        item(state, 1003, "Small Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 5 })
        Mock.wear(13, 1001)
        Mock.wear(14, 1002)
    end)
    open()
    equal(ns.Window.view.against, nil, "nothing chosen: against anything")
    local row, what, gain, note = rowOf(ns, "Trinket 2")
    equal(row.changed, false, "nothing else to wear: the Seal stays on")
    equal(row.pickScore, 0, "and counts for nothing")
    equal(note, "a bonus only against Undead - not counted")
    Mock.carry(0, 1, 1003)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    row, what, gain, note = rowOf(ns, "Trinket 2")
    equal(what, "Small Charm", "5 attack power beats a bonus that counts for nothing here")
    equal(gain, "+5")

    local menu = Mock.menu(_G.LoadoutLabForeverAgainst)
    equal(menu[1].text, "Anything")
    equal(menu[1].selected, true)
    equal(menu[2].text, "Undead")
    menu[2].pick()
    Mock.frame()
    equal(ns.Window.view.against, "undead")
    equal(ns.cdb.against, "undead", "kept with the character")
    row, what, gain, note = rowOf(ns, "Trinket 2")
    equal(row.changed, false, "81 attack power against Undead: the Seal stays on")
    equal(note, "")
    equal(row.pickScore, 81)

    Mock.slash("against demons")
    Mock.frame()
    equal(ns.Window.view.against, "demon")
    equal(rowOf(ns, "Trinket 2").changed, true, "against Demons the Seal counts for nothing again")
    Mock.slash("against anything")
    Mock.frame()
    equal(ns.cdb.against, nil)
    Mock.slash("against")
    check(printed("In use: anything."), "the choices are listed")
end)

scenario("a set bonus of a place is said on the row and not counted", function()
    local api = biomes({ snowy = true }, { [1002] = { { where = { "snowy" }, set = { name = "Rime Battlegear", need = 4, items = { 1002 } } } } })
    local ns = start({ biomes = api }, function(state)
        item(state, 1002, "Rime Helm", "INVTYPE_HEAD", { [STR] = 5 })
        Mock.carry(0, 1, 1002)
    end)
    open()
    local row, _, gain, note = rowOf(ns, "Head")
    equal(gain, "+10")
    equal(row.boosted, false)
    equal(note, "set bonus here with 4 pieces - not counted")
end)

scenario("a client that does not say who can dual wield: a weapon in the off hand says so, else only a rogue", function()
    local function world(state)
        item(state, 1031, "Axe", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 })
        item(state, 1032, "Knife", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 })
        item(state, 1033, "Hatchet", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 30 })
        Mock.wear(16, 1031)
        Mock.carry(0, 1, 1033)
    end
    local ns = start({ dualWield = true }, world)
    open()
    equal(ns.Window.view.dualWield, false)
    equal(rowOf(ns, "Off hand").pick, nil, "a shaman with nothing in the off hand: no weapon is offered for it")
    local dual = start({ dualWield = true }, function(state)
        world(state)
        Mock.wear(17, 1032)
    end)
    open()
    equal(dual.Window.view.dualWield, true)
    equal(dual.Window.view.dualWieldFrom, "a weapon is in the off hand")
    local _, off = rowOf(dual, "Off hand")
    equal(off, "Hatchet")
    local rogue = start({ class = "ROGUE", dualWield = true }, world)
    open()
    equal(rogue.Window.view.dualWield, true)
end)

scenario("a bonus of a place the number cannot count is said on the row", function()
    local api = biomes({ snowy = true }, { [1002] = { { where = { "snowy" } } } })
    local ns = start({ biomes = api }, function(state)
        item(state, 1002, "Rime Token", "INVTYPE_TRINKET", { [STR] = 5 },
            { lines = { "Equip: Sometimes heals the bearer. This effect occurs twice as often in Snowy areas." } })
        Mock.carry(0, 1, 1002)
    end)
    open()
    local _, what, _, note = rowOf(ns, "Trinket 1")
    equal(what, "Rime Token")
    equal(note, "boosted here - a bonus the number does not count")
end)

scenario("without AKForeverBiomes the search still runs and a piece with a place bonus says so", function()
    local ns = start(nil, function(state)
        item(state, 1002, "Crag Band", "INVTYPE_FINGER", { [STR] = 1 }, { lines = { "Equip: Strength increased by 6 in Mountainous areas." } })
        Mock.carry(0, 1, 1002)
    end)
    open()
    local row, what, gain, note = rowOf(ns, "Ring 1")
    equal(what, "Crag Band")
    equal(gain, "+2", "what it always gives: 1 Strength")
    equal(note, "has a bonus in some places (AKForeverBiomes tells where)")
    equal(ns.Place.Available(), false)
    equal(_G.LoadoutLabForeverPlace:IsShown(), false)
    Mock.slash("place snowy")
    check(printed("places need the addon AKForeverBiomes"), "the command says what is missing")
end)

scenario("a better piece seen in the bank is named on the row while the bank is closed, and picked while it is open", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "Banked Helm", "INVTYPE_HEAD", { [STR] = 25 })
        Mock.wear(1, 1001)
        Mock.carry(20, 1, 1002)
    end)
    Mock.fire("BANKFRAME_OPENED")
    Mock.fire("BANKFRAME_CLOSED")
    equal(#ns.cdb.bank.links, 1, "kept with the character")
    open()
    local row, _, _, note = rowOf(ns, "Head")
    equal(row.changed, false)
    equal(note, "in the bank: Banked Helm (+30)")
    Mock.fire("BANKFRAME_OPENED")
    Mock.frame()
    local _, what, gain = rowOf(ns, "Head")
    equal(what, "Banked Helm (bank)")
    equal(gain, "+30")
    _G.LoadoutLabForeverEquip:Click()
    equal(Mock.wornId(1), 1002)
    equal(Mock.bagId(20, 1), 1001)
end)

scenario("a right-click on a slot puts that slot's pick on, and only that one", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 1011, "Old Gloves", "INVTYPE_HAND", { [STR] = 5 })
        item(state, 1012, "New Gloves", "INVTYPE_HAND", { [STR] = 9 })
        Mock.wear(1, 1001)
        Mock.wear(10, 1011)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1012)
    end)
    open()
    local bySlot = {}
    for index, slot in ipairs(ns.Pool.SLOTS) do
        bySlot[slot.name] = ns.Window.slots[index]
    end
    equal(#ns.Window.view.changes, 2)
    local head = bySlot["Head"]
    head.scripts.OnEnter(head)
    check(table.concat(_G.GameTooltip.lines, " / "):find("Right-click: put it on.", 1, true), "the tooltip says how")
    head.scripts.OnClick(head, "RightButton")
    equal(Mock.wornId(1), 1002, "the helm is on")
    equal(Mock.wornId(10), 1011, "the gloves were not touched")
    equal(ns.Window.said, "Put on New Helm.")
    check(not ns.UpgradeList.IsShown(), "a right-click does not open the list of better pieces")
    Mock.frame()
    equal(#ns.Window.view.changes, 1, "one change left")
    -- the slot is done: another right-click says so, and moves nothing
    local equips = state.equips
    head.scripts.OnClick(head, "RightButton")
    equal(ns.Window.said, "Head: what is picked is on already.")
    equal(state.equips, equips)
    head.scripts.OnEnter(head)
    check(not table.concat(_G.GameTooltip.lines, " / "):find("Right-click", 1, true), "nothing to put on: no such hint")
    -- not in a fight
    state.combat = true
    Mock.fire("PLAYER_REGEN_DISABLED")
    local hands = bySlot["Hands"]
    hands.scripts.OnClick(hands, "RightButton")
    equal(Mock.wornId(10), 1011)
    equal(ns.Window.said, "Nothing was put on: not in a fight.")
    state.combat = false
    Mock.fire("PLAYER_REGEN_ENABLED")
    hands.scripts.OnClick(hands, "RightButton")
    equal(Mock.wornId(10), 1012)
    -- a plain click is still the list of what you do not have
    hands:Click()
    check(ns.UpgradeList.IsShown(), "the left button opens the list")
    equal(#Mock.errors, 0)
end)

scenario("a right-click on a later slot puts that one on and reports it alone", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 1011, "Old Gloves", "INVTYPE_HAND", { [STR] = 5 })
        item(state, 1012, "New Gloves", "INVTYPE_HAND", { [STR] = 9 })
        Mock.wear(1, 1001)
        Mock.wear(10, 1011)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1012)
    end)
    open()
    local run = ns.Window.EquipSlot(10)
    equal(Mock.wornId(10), 1012)
    equal(Mock.wornId(1), 1001)
    equal(ns.Window.said, "Put on New Gloves.")
    equal(#run.results, 1, "the helm's change is not among the results")
    equal(run.done, 1)
    equal(ns.Equip.stats.skipped, 0, "and is not counted as skipped")
end)

scenario("a two-hander replaces the pair and the off hand goes to the bags; with no bag slot free it is not put on", function()
    local function world(state)
        item(state, 1021, "Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 })
        item(state, 1022, "Shield", "INVTYPE_SHIELD", { [STR] = 5 })
        item(state, 1023, "Maul", "INVTYPE_2HWEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 })
        Mock.wear(16, 1021)
        Mock.wear(17, 1022)
        Mock.carry(0, 1, 1023)
    end
    local ns = start(nil, world)
    open()
    local _, main, gain = rowOf(ns, "Main hand")
    equal(main, "Maul")
    equal(gain, "+280")
    local _, off = rowOf(ns, "Off hand")
    equal(off, "comes off (a two-hander is picked)")
    _G.LoadoutLabForeverEquip:Click()
    equal(Mock.wornId(16), 1023)
    equal(Mock.wornId(17), nil)
    equal(Mock.bagId(0, 1), 1021)
    equal(Mock.bagId(0, 2), 1022)

    local full, state = start(nil, function(state)
        world(state)
        state.bagSize[0] = 1
    end)
    open()
    local label, enabled = full.Window.EquipState(full.Window.view)
    equal(enabled, false)
    local run = full.Equip.Run(full.Window.view)
    equal(run.results[1].why, "no free bag slot for the off hand")
    equal(Mock.wornId(16), 1021)
    equal(state.equips, 0)
end)

scenario("two weapons change hands with one swap", function()
    local ns, state = start({ dualWield = true, canDualWield = true }, function(state)
        item(state, 1031, "Slow Axe", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 })
        item(state, 1032, "Quick Knife", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 })
        Mock.wear(16, 1032)
        Mock.wear(17, 1031)
    end)
    open()
    local _, main = rowOf(ns, "Main hand")
    equal(main, "Slow Axe")
    _G.LoadoutLabForeverEquip:Click()
    equal(Mock.wornId(16), 1031)
    equal(Mock.wornId(17), 1032)
    equal(state.equips, 1)
    equal(ns.Window.said, "Put on 2 of 2.")
end)

scenario("an enchant on a piece counts, and one that cannot be read is said on the row", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Plain Gloves", "INVTYPE_HAND", { [STR] = 10 })
        item(state, 1002, "Lesser Gloves", "INVTYPE_HAND", { [STR] = 8 })
        item(state, 1005, "Fine Blade", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 })
        state.enchants[900] = "+7 Strength"
        state.enchants[901] = "Crusader"
        Mock.wear(10, 1001)
        Mock.carry(0, 1, 1002, { enchant = 900 })
        Mock.carry(0, 2, 1005, { enchant = 901 })
    end)
    open()
    local _, what, gain = rowOf(ns, "Hands")
    equal(what, "Lesser Gloves")
    equal(gain, "+10", "8 + 7 Strength against 10")
    local _, _, _, note = rowOf(ns, "Main hand")
    equal(note, "enchant not counted")
end)

scenario("your own weight changes the pick, is kept with the character, and 'reset' brings the starting value back", function()
    local ns = start(nil, function(state)
        item(state, 1001, "War Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "Stout Helm", "INVTYPE_HEAD", { ITEM_MOD_STAMINA_SHORT = 30 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    equal(rowOf(ns, "Head").changed, false, "300 health at 0.02 is 6, against 20 attack power")
    Mock.slash("weight health 0.1")
    Mock.frame()
    local _, what, gain = rowOf(ns, "Head")
    equal(what, "Stout Helm")
    equal(gain, "+10", "300 health at 0.1 is 30, against 20 attack power")
    equal(ns.cdb.weights.melee.health, 0.1)
    Mock.slash("weight health reset")
    Mock.frame()
    equal(rowOf(ns, "Head").changed, false)
    Mock.slash("weight nonsense 3")
    check(printed("'/ll weight <output> <number>'"), "an unknown output is answered with the list")
    Mock.slash("weights")
    check(printed("Melee damage, in attack power"), "the weights are listed")
    check(printed("meleeCrit  1% = 8.4"), "1% of 60 damage a second, as attack power")
end)

scenario("the report keeps what was read and picked: rows, pieces, the calls the client has", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10, ITEM_MOD_MYSTERY_SHORT = 2 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    Mock.slash("diag")
    local report = _G.LoadoutLabForeverDB.report
    equal(report.ready, true)
    equal(report.class, "SHAMAN")
    equal(report.character, "Purrdee Bubson - ForeverPvE")
    equal(report.calls.PickupInventoryItem, true)
    equal(report.calls.biomes, false)
    equal(report.rows[1].slot, "Head")
    equal(report.rows[1].pick, "New Helm")
    equal(report.rows[1].parts[1].output, "ap")
    equal(#report.pieces, 2)
    equal(report.otherKeys.ITEM_MOD_MYSTERY_SHORT, 2)
    near(report.rates.apPerStr, 2)
    check(printed("report saved: 17 slots, 2 pieces read, 0 errors, 0 blocked actions"), "the chat line sums it up")
end)

scenario("a client without the pick-up calls puts a piece on by its link", function()
    local ns = start({ noPickup = true }, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    local run = ns.Window.Equip()
    equal(run.route, "by name")
    equal(Mock.wornId(1), 1002)
end)

scenario("a client without the dropdown has the roles' tabs all the same, and a button that walks through the kinds of monster", function()
    local ns = start({ noDropdown = true })
    open()
    equal(ns.Loadout.RoleKey(), "melee")
    ns.Window.tabs[2]:Click()
    Mock.frame()
    equal(ns.Loadout.RoleKey(), "caster")
    equal(ns.Window.tabs[2].lit, true)
    equal(_G.LoadoutLabForeverAgainst:GetText(), "vs Anything")
    _G.LoadoutLabForeverAgainst:Click()
    Mock.frame()
    equal(ns.Loadout.Against(), ns.Loadout.AgainstChoices()[2].key)
    equal(_G.LoadoutLabForeverAgainst:GetText(), "vs " .. ns.Loadout.AgainstChoices()[2].text)
    equal(next(ns.errors), nil)
end)

scenario("a piece's tooltip is read once: drawing again asks the client for none", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 1003, "Linen Cloth", "")
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    open()
    equal(state.tooltipReads, 2, "the two pieces of gear; never the cloth")
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(state.tooltipReads, 2)
end)

scenario("several changes in one frame make one draw, and a closed window works nothing out", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        Mock.wear(1, 1001)
    end)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Loadout.stats.computes, 0, "closed: nothing")
    open()
    local draws = ns.Window.stats.draws
    for _ = 1, 5 do
        Mock.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
        Mock.fire("BAG_UPDATE_DELAYED")
    end
    Mock.frame()
    Mock.frame()
    equal(ns.Window.stats.draws, draws + 1)
    open() -- '/ll' again closes it
    equal(ns.Window.IsShown(), false)
end)

scenario("each character has its own choices, under its full name", function()
    local ns = start()
    Mock.slash("role healer")
    equal(_G.LoadoutLabForeverDB.chars["Purrdee Bubson - ForeverPvE"].role, "healer")
    check(printed("best for: Healing."), "the command answers")
    local saved = _G.LoadoutLabForeverDB
    local again = start({ saved = saved })
    equal(again.Loadout.RoleKey(), "healer", "it is there at the next login")
    equal(saved.loads, 2)
end)

scenario("the other spec's talents are read too, and the role follows the spec in use", function()
    local ns = start({ class = "PRIEST" }, function(state)
        state.trees = { "Discipline", "Holy", "Shadow" }
        state.specPoints = { [1] = { 0, 0, 51 }, [2] = { 21, 30, 0 } }
        state.talents = { [1] = { "Increases your Stamina by 10%." }, [2] = { "Increases your Spirit by 5%." } }
        state.specConfigs = { [1] = 1, [2] = 2 }
    end)
    equal(ns.Loadout.RoleKey(), "shadow", "Shadow: its own way of playing")
    local specs = ns.Talents.Specs()
    equal(specs.count, 2)
    equal(specs[1].name, "Shadow")
    equal(specs[2].name, "Holy")
    near(specs[1].effects.stat.sta, 1.1)
    near(specs[2].effects.stat.spi, 1.05)
end)

------------------------------------------------------------------------
-- Upgrades: what you do not have
------------------------------------------------------------------------
-- one entry of the gear data: "id,class,subclass,level needed,item level,quality,side,classes,kind,name,zone,marks"
local function entry(id, more)
    more = more or {}
    return table.concat({
        id, more.class or 4, more.sub or 0, more.need or 0, more.level or 50, more.quality or 3, more.side or 0,
        more.classes or 0, more.kind or "w", more.name or 0, more.zone or 0, more.marks or "",
    }, ",") .. ((more.get or more.tree) and ("," .. (more.get or 0)) or "") .. (more.tree and ("," .. more.tree) or "")
end

local function gear(ns, slots, names, zones, trees, suffixes)
    local data = { pieces = 0, names = names or {}, zones = zones or {}, slots = {}, trees = trees, suffixes = suffixes }
    for invType, entries in pairs(slots) do
        data.slots[invType] = table.concat(entries, ";")
        data.pieces = data.pieces + #entries
    end
    ns.GearData = data
    ns.Upgrades.Forget()
    ns.cdb.upgradeLower = false -- what is below the pick is hidden here; the ladder's own scenarios show it
end

local function click(ns, slotName)
    for index, slot in ipairs(ns.Pool.SLOTS) do
        if slot.name == slotName then
            ns.Window.slots[index]:Click()
            return
        end
    end
    error("no slot " .. slotName, 2)
end

-- the Sources ticks: nothing but the one of this name ("Bind on equip": every source, and no bind on pickup)
local function fromOnly(ns, text)
    local U = ns.Upgrades
    U.SetSourcesAll()
    if text == "Bind on equip" then
        U.SetSource("bop", false)
    elseif text then
        local found = false
        for _, source in ipairs(U.SOURCES) do
            found = found or source.text == text
            U.SetSource(source.key, source.text == text)
        end
        assert(found, "no source " .. tostring(text))
    end
    Mock.frame()
end

local function listed(ns)
    local out = {}
    for _, row in ipairs(ns.UpgradeList.list.rows) do
        local name, gain, source = ns.UpgradeList.RowText(row)
        out[#out + 1] = Mock.plain(name) .. " " .. Mock.plain(gain) .. " " .. Mock.plain(source)
    end
    return out
end

scenario("a click on a slot lists the pieces you do not have that beat the pick, the best first, with their source", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "Mograine's Helm", "INVTYPE_HEAD", { [STR] = 30 })
        item(state, 2002, "Helm of Thanks", "INVTYPE_HEAD", { [STR] = 20 })
        item(state, 2003, "Weak Helm", "INVTYPE_HEAD", { [STR] = 5 })
        item(state, 2004, "Helm of Later", "INVTYPE_HEAD", { [STR] = 90 })
        item(state, 2005, "Horde Helm", "INVTYPE_HEAD", { [STR] = 90 })
        item(state, 2006, "Plate Helm", "INVTYPE_HEAD", { [STR] = 90 })
        item(state, 2007, "Smith's Helm", "INVTYPE_HEAD", { [STR] = 15 }, { bind = 2 })
        item(state, 2008, "Priest's Helm", "INVTYPE_HEAD", { [STR] = 90 })
        item(state, 2009, "Red Helm", "INVTYPE_HEAD", { [STR] = 90 },
            { lines = { { left = "Requires Something", red = true } } })
        item(state, 2010, "Helm For Sale", "INVTYPE_HEAD", { [STR] = 90 }, { bind = 2 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 2010, { bound = false }) -- in the bags, left out of the set: it would bind
    end)
    gear(ns, { [1] = {
        entry(1001, { kind = "q" }),                                             -- yours already
        entry(2001, { kind = "d", name = 1, zone = 796, marks = "b" }),
        entry(2002, { kind = "q", name = 2, marks = "n" }),
        entry(2003),                                                             -- not better
        entry(2004, { need = 61 }),                                              -- above your level
        entry(2005, { side = 2 }),                                               -- the other faction's
        entry(2006, { sub = 4 }),                                                -- plate, on a shaman
        entry(2007, { kind = "c", name = 3, sub = 3 }),
        entry(2008, { classes = 16 }),                                           -- priests only
        entry(2009),                                                             -- a red line on its tooltip
        entry(2010),                                                             -- yours too: not "what you do not have"
        entry(2999),                                                             -- the game has no such item
    } }, { "Scarlet Commander Mograine", "A Helm for Your Trouble", "Blacksmithing" }, { [796] = "Scarlet Monastery" })
    open()
    check(not ns.UpgradeList.IsShown(), "nothing is listed until a slot is clicked")
    click(ns, "Head")
    check(ns.UpgradeList.IsShown(), "the list is up")
    local rows = listed(ns)
    equal(#rows, 3)
    equal(rows[1], "Mograine's Helm +40 Dungeon: Scarlet Commander Mograine, Scarlet Monastery")
    equal(rows[2], "Helm of Thanks +20 Quest: A Helm for Your Trouble - new in Forever")
    equal(rows[3], "Smith's Helm +10 Crafted: Blacksmithing - BoE")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"), "3 better pieces, in attack power.")
    equal(ns.UpgradeList.list.waiting, 0)
    equal(ns.Upgrades.stats.missing, 1, "the id the game has never heard of is set aside, not waited for")

    -- where a piece may come from is the window's Sources ticks (since 2026-12-23; each list had a "From" before)
    equal(_G.LoadoutLabForeverUpgradesFrom:IsShown(), false, "a helm's list has no narrowing of its own")
    fromOnly(ns, "Dungeons")
    equal(#listed(ns), 1)
    equal(listed(ns)[1], "Mograine's Helm +40 Dungeon: Scarlet Commander Mograine, Scarlet Monastery")
    equal(ns.cdb.sourcesOff.quest, true, "kept with the character")
    fromOnly(ns, "Bind on equip")
    equal(#listed(ns), 1)
    equal(listed(ns)[1], "Smith's Helm +10 Crafted: Blacksmithing - BoE", "bind on equip")
    fromOnly(ns, "Raids")
    equal(#listed(ns), 0)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Nothing of this kind beats the pick (3 of other kinds do).")
    fromOnly(ns, nil)
    equal(#listed(ns), 3)

    click(ns, "Head")
    check(not ns.UpgradeList.IsShown(), "the same slot again closes the list")
    click(ns, "Legs")
    equal(ns.UpgradeList.slot, 7)
    equal(#listed(ns), 0)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Nothing listed beats what the set picks here.")
end)

scenario("the game is asked about a piece it does not know yet, and the list fills in when it answers", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "Far Helm", "INVTYPE_HEAD", { [STR] = 30 }, { unknown = true })
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = { entry(2001, { kind = "r", name = 1, zone = 5 }) } }, { "Onyxia" }, { [5] = "Onyxia's Lair" })
    open()
    click(ns, "Head")
    equal(#listed(ns), 0)
    equal(ns.UpgradeList.list.waiting, 1)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Asking the game about 1 more piece...")
    equal(ns.Upgrades.Waiting(), 1)
    Mock.answer(2001)
    equal(#listed(ns), 0, "an answer draws the list on the next frame, once")
    Mock.frame()
    equal(listed(ns)[1], "Far Helm +40 Raid: Onyxia, Onyxia's Lair")
    equal(ns.Upgrades.Waiting(), 0)
    Mock.fire("GET_ITEM_INFO_RECEIVED", 777, true)
    Mock.fire("GET_ITEM_INFO_RECEIVED", Mock.secret(), true)
    equal(#Mock.violations, 0, "an answer about something else, or a secret one, is left alone")
end)

scenario("only pieces near the picked piece's item level are asked about, forty unknown ones at a time", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 }, { level = 50 })
        Mock.wear(1, 1001)
        for id = 3001, 3044 do
            item(state, id, "Helm " .. id, "INVTYPE_HEAD", { [STR] = 11 }, { unknown = true })
        end
        item(state, 3045, "Helm 3045", "INVTYPE_HEAD", { [STR] = 11 }) -- the game holds this one already
        item(state, 3100, "Low Helm", "INVTYPE_HEAD", { [STR] = 99 }, { unknown = true })
    end)
    local entries = { entry(3100, { level = 34 }) }
    for id = 3001, 3045 do
        entries[#entries + 1] = entry(id, { level = 60 })
    end
    gear(ns, { [1] = entries })
    open()
    click(ns, "Head")
    local list = ns.UpgradeList.list
    equal(list.floor, 35, "fifteen item levels under the pick's 50")
    equal(list.below, 1, "the piece of item level 34 is not looked at")
    equal(list.looked, 45)
    equal(list.waiting, 44)
    equal(state.infoAsks, 40, "the game is asked about forty at a time")
    equal(#listed(ns), 1, "past the forty, a piece the game already holds is still read")
    equal(ns.Upgrades.Status(list, "attack power"),
        "Asking the game about 44 more pieces... 1 better piece, in attack power. Looked at item level 35 and up.")
    state.infoAsks = 0
    local draws = ns.UpgradeList.stats.draws
    for id = 3001, 3040 do
        Mock.answer(id)
    end
    Mock.frame()
    equal(ns.UpgradeList.stats.draws, draws + 1, "forty answers in one frame make one draw")
    equal(#listed(ns), 41)
    equal(ns.UpgradeList.list.waiting, 4)
    equal(state.infoAsks, 4, "the four left are asked about now")
    equal(Mock.plain((ns.UpgradeList.RowText(ns.UpgradeList.list.rows[1]))), "Helm 3001", "rows of equal gain are in id order")
    -- the wheel walks through a list longer than the panel
    local status = ns.Upgrades.Status(ns.UpgradeList.list)
    ns.UpgradeList.Scroll(-1)
    ns.UpgradeList.Scroll(-1)
    equal(ns.UpgradeList.offset, 6, "three rows a notch")
    for _ = 1, 30 do
        ns.UpgradeList.Scroll(-1)
    end
    equal(ns.UpgradeList.offset, 41 - ns.UpgradeList.shown, "and no further than the last row")
    ns.UpgradeList.Scroll(1)
    equal(ns.UpgradeList.offset, 41 - ns.UpgradeList.shown - 3)
    check(status ~= "", "the status is worded")
end)

scenario("of two rings the lesser pick is the one to beat", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Good Band", "INVTYPE_FINGER", { [STR] = 20 })
        item(state, 1002, "Poor Band", "INVTYPE_FINGER", { [STR] = 5 })
        item(state, 2001, "Fair Band", "INVTYPE_FINGER", { [STR] = 10 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1002)
    end)
    gear(ns, { [11] = { entry(2001, { kind = "v", name = 1 }) } }, { "A Quartermaster" })
    open()
    click(ns, "Ring 1")
    equal(listed(ns)[1], "Fair Band +10 Vendor: A Quartermaster", "10 Strength against the lesser ring's 5")
    click(ns, "Ring 2")
    equal(listed(ns)[1], "Fair Band +10 Vendor: A Quartermaster")
end)

scenario("a two-hander has to beat both hands' picks; with a two-hander picked the off hand lists nothing", function()
    local ns = start({ dualWield = true }, function(state)
        item(state, 1001, "Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
        item(state, 1002, "Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 10 })
        item(state, 2001, "Small Maul", "INVTYPE_2HWEAPON", { ITEM_MOD_ATTACK_POWER_SHORT = 25 })
        item(state, 2002, "Great Maul", "INVTYPE_2HWEAPON", { ITEM_MOD_ATTACK_POWER_SHORT = 36 })
        item(state, 2003, "Fine Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_ATTACK_POWER_SHORT = 24 })
        item(state, 2004, "Tome", "INVTYPE_HOLDABLE", { ITEM_MOD_ATTACK_POWER_SHORT = 12 })
        item(state, 1003, "Owned Maul", "INVTYPE_2HWEAPON", { ITEM_MOD_ATTACK_POWER_SHORT = 50 })
        Mock.wear(16, 1001)
        Mock.wear(17, 1002)
    end)
    gear(ns, { [17] = { entry(2001, { class = 2 }), entry(2002, { class = 2 }) }, [21] = { entry(2003, { class = 2 }) },
        [23] = { entry(2004) } })
    open()
    click(ns, "Main hand")
    local rows = listed(ns)
    equal(#rows, 2, "the maul of 25 does not beat sword and shield together")
    equal(rows[1], "Great Maul +6 World drop")
    equal(rows[2], "Fine Sword +4 World drop")
    click(ns, "Off hand")
    equal(listed(ns)[1], "Tome +2 World drop")
    Mock.carry(0, 1, 1003)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Window.view.result.twoHanded, true, "the maul in the bags is now the pick")
    equal(#listed(ns), 0, "the tome of 12 beside the fine sword of 24 does not beat the maul of 50")
end)

scenario("a one-hander is listed for the off hand only of a character that can hold a weapon there", function()
    local function offHand(options)
        local ns = start(options, function(state)
            item(state, 1001, "Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
            item(state, 2001, "Dagger", "INVTYPE_WEAPON", { ITEM_MOD_ATTACK_POWER_SHORT = 12 })
            item(state, 2002, "Buckler", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 8 })
            Mock.wear(16, 1001)
        end)
        gear(ns, { [13] = { entry(2001, { class = 2 }) }, [14] = { entry(2002, { sub = 6 }) } })
        open()
        click(ns, "Off hand")
        return listed(ns)
    end
    local plain = offHand(nil)
    equal(#plain, 1)
    equal(plain[1], "Buckler +8 World drop")
    local dual = offHand({ canDualWield = true })
    equal(#dual, 2)
end)

scenario("the list is measured by the choices in use: a bonus against Undead counts once Undead is chosen", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Plain Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
        item(state, 1002, "Other Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 30 })
        item(state, 2001, "Seal of the Dawn", "INVTYPE_TRINKET", {}, { lines = { "Equip: +81 Attack Power when fighting Undead." } })
        Mock.wear(13, 1001)
        Mock.wear(14, 1002)
    end)
    gear(ns, { [12] = { entry(2001, { kind = "v", name = 1 }) } }, { "Argent Quartermaster" })
    open()
    click(ns, "Trinket 1")
    equal(#listed(ns), 0, "against anything it is worth nothing")
    Mock.slash("against undead")
    Mock.frame()
    equal(listed(ns)[1], "Seal of the Dawn +61 Vendor: Argent Quartermaster", "81 against the lesser trinket's 20")
end)

scenario("a piece from a raid that is not open yet is left out of the list, and the game is not asked about it", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "Helm of the Core", "INVTYPE_HEAD", { [STR] = 60 }, { quality = 4, unknown = true })
        item(state, 2002, "Helm of the Deeps", "INVTYPE_HEAD", { [STR] = 40 }, { quality = 4 })
        item(state, 2003, "Tier Helm", "INVTYPE_HEAD", { [STR] = 30 }, { quality = 4, unknown = true })
        item(state, 2004, "Dungeon Helm", "INVTYPE_HEAD", { [STR] = 20 })
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = {
        entry(2001, { kind = "r", name = 1, zone = 2717, marks = "b" }),         -- Molten Core: not open
        entry(2002, { kind = "r", name = 2, zone = 16871, marks = "nb" }),       -- The Barrow Deeps: open
        entry(2003, { kind = "q", name = 3, zone = 3456 }),                      -- a quest of Naxxramas: not open either
        entry(2004, { kind = "d", name = 4, zone = 796 }),
    } }, { "Ragnaros", "Deep Thing", "A Helm From the Dead", "Herod" },
        { [2717] = "Molten Core", [16871] = "The Barrow Deeps", [3456] = "Naxxramas", [796] = "Scarlet Monastery" })
    open()
    click(ns, "Head")
    local rows = listed(ns)
    equal(#rows, 2, "only what is in the game")
    equal(rows[1], "Helm of the Deeps +60 Raid: Deep Thing, The Barrow Deeps - new in Forever", "an open raid's piece is listed")
    equal(rows[2], "Dungeon Helm +20 Dungeon: Herod, Scarlet Monastery")
    local list = ns.UpgradeList.list
    equal(list.closed, 2, "two left out: Molten Core's drop and Naxxramas' quest")
    equal(list.waiting, 0, "nothing is waited for")
    equal(state.infoAsks or 0, 0, "the game was not asked about either")
    equal(ns.Upgrades.Status(list, "attack power"), "2 better pieces, in attack power.")
    equal(ns.Upgrades.Closed({ zone = 2717 }), "Molten Core")
    equal(ns.Upgrades.Closed({ zone = 16871 }), nil)
    equal(ns.Upgrades.Closed(nil), nil, "no entry: nothing closed")

    Mock.slash("diag")
    equal(_G.LoadoutLabForeverDB.report.upgrades.last.closed, 2)

    -- the day a raid opens: one line out of the list, and its loot is there like any other
    ns.Upgrades.CLOSED[2717] = nil
    state.items[2001].unknown = nil
    Mock.menu(_G.LoadoutLabForeverUpgradesFrom)[1].pick()
    equal(listed(ns)[1], "Helm of the Core +100 Raid: Ragnaros, Molten Core")
    equal(ns.UpgradeList.list.closed, 1)
end)

scenario("the shipped list of gear knows the raids that are not open yet by their names", function()
    local ns = start()
    local holder = {}
    local chunk = assert(loadfile("Data/Gear.lua", "t", {}))
    chunk("LoadoutLabForever", holder)
    local named = {}
    for zone in pairs(ns.Upgrades.CLOSED) do
        named[zone] = holder.GearData.zones[zone]
    end
    equal(named[2717], "Molten Core")
    equal(named[2677], "Blackwing Lair")
    equal(named[1977], "Zul'Gurub")
    equal(named[3429], "Ruins of Ahn'Qiraj")
    equal(named[3428], "Ahn'Qiraj")
    equal(named[3456], "Naxxramas")
    equal(ns.Upgrades.CLOSED[16871], nil, "The Barrow Deeps is open")
    equal(ns.Upgrades.CLOSED[16597], nil, "Hyjal Summit is open")
    equal(ns.Upgrades.CLOSED[2159], nil, "Onyxia's Lair is open")
end)

scenario("a piece only one class can get - by its quest, though the item names no class - is that class's in the shipped list", function()
    local holder = {}
    local chunk = assert(loadfile("Data/Gear.lua", "t", {}))
    chunk("LoadoutLabForever", holder)
    local ns = start()
    ns.GearData = holder.GearData
    ns.Upgrades.Forget()
    local byId = {}
    for invType in pairs(holder.GearData.slots) do
        for _, piece in ipairs(ns.Upgrades.Entries(invType)) do
            byId[piece.id] = piece
        end
    end
    -- the dungeon sets of the second kind
    equal(byId[227002].classes, 64, "Coif of The Five Thunders: shamans")
    equal(byId[226976].classes, 2, "Soulforge Greathelm: paladins")
    equal(byId[226864].classes, 1, "Belt of Heroism: warriors")
    equal(byId[226885].classes, 4, "Beastmaster's Bindings: hunters")
    -- a class's own quest gives it, and the item names no class
    equal(byId[20521].classes, 1, "Fury Visor: warriors")
    equal(byId[19984].classes, 8, "Ebon Mask: rogues")
    equal(byId[19984].kind, "q")
    -- the first kind drops for whoever is there: no class
    equal(byId[16667].classes, 0, "Coif of Elements drops in a dungeon: anyone's")
    equal(byId[16667].kind, "d")

    -- and so a shaman is offered the shaman's coif, not the paladin's helm
    ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 227002, "Coif of The Five Thunders", "INVTYPE_HEAD", { [STR] = 30 }, { subclassID = 3 })
        item(state, 226976, "Soulforge Helm", "INVTYPE_HEAD", { [STR] = 90 }, { subclassID = 3 })
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = { entry(227002, { kind = "q", classes = byId[227002].classes }), entry(226976, { kind = "q", classes = byId[226976].classes }) } })
    open()
    click(ns, "Head")
    local rows = listed(ns)
    equal(#rows, 1)
    check(rows[1]:find("Coif of The Five Thunders", 1, true), rows[1])
end)

scenario("an enemy targeted out of combat is written down with what the client tells of its level, armor and resistances", function()
    local ns, state = start()
    local target = { name = "Ragnaros", level = -1, classification = "worldboss", kind = "Elemental", armor = 3795, fire = 300 }
    _G.UnitExists = function(unit) return unit == "target" and target ~= nil end
    _G.UnitCanAttack = function() return target ~= nil and not target.friend end
    _G.UnitName = function(unit) return unit == "target" and target.name or state.name end
    _G.UnitLevel = function(unit) return unit == "target" and target.level or state.level end
    _G.UnitClassification = function() return target.classification end
    _G.UnitCreatureType = function() return target.kind end
    _G.UnitArmor = function() return target.armor, target.armor end
    _G.UnitResistance = function(_, school)
        if school == 2 then
            return Mock.secret(), Mock.secret()
        end
        return 0, school == 3 and target.fire or 0
    end
    _G.GetSpellPenetration = function() return 10 end
    Mock.fire("PLAYER_TARGET_CHANGED")
    local kept = _G.LoadoutLabForeverDB.targets
    equal(#kept, 1)
    equal(kept[1].name, "Ragnaros")
    equal(kept[1].level, -1, "a boss tells no level: -1, as the client says it")
    equal(kept[1].classification, "worldboss")
    equal(kept[1].armor[1], 3795)
    equal(kept[1].resistance[3][2], 300)
    equal(kept[1].resistance[2], "<secret>", "what the client keeps to itself is written down as kept")
    equal(kept[1].penetration, 10)
    -- a call the client lacks: false, not an error
    _G.UnitResistance = nil
    Mock.fire("PLAYER_TARGET_CHANGED")
    equal(kept[2].resistance[3], false)
    -- nothing in a fight, nothing for a friend, nothing with no target
    state.combat = true
    Mock.fire("PLAYER_TARGET_CHANGED")
    state.combat = false
    target.friend = true
    Mock.fire("PLAYER_TARGET_CHANGED")
    target = nil
    Mock.fire("PLAYER_TARGET_CHANGED")
    equal(#kept, 2)
    -- only the newest are kept
    target = { name = "Rat", level = 1, classification = "normal", kind = "Critter", armor = 20, fire = 0 }
    for _ = 1, 30 do
        Mock.fire("PLAYER_TARGET_CHANGED")
    end
    equal(#kept, 25)
    equal(kept[25].name, "Rat")
    equal(#Mock.errors, 0)
    _G.UnitExists, _G.UnitCanAttack, _G.UnitClassification, _G.UnitCreatureType, _G.UnitArmor, _G.GetSpellPenetration = nil, nil, nil, nil, nil, nil
end)

scenario("'/ll upgrades <slot>' opens the list and says the best in the chat", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "New Helm", "INVTYPE_HEAD", { [STR] = 30 })
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = { entry(2001, { kind = "m", name = 1, zone = 45 }) } }, { "Prince Nazjak" }, { [45] = "Arathi Highlands" })
    Mock.slash("upgrades head")
    check(ns.Window.IsShown() and ns.UpgradeList.IsShown(), "window and list are up")
    check(printed("Head: 1 better piece, in attack power."), "the count")
    check(printed("New Helm +40  Drop: Prince Nazjak, Arathi Highlands"), "the best piece")
    Mock.slash("upgrades")
    check(printed("slots: head, neck"), "no slot named: the slots are listed")
    Mock.slash("diag")
    local report = _G.LoadoutLabForeverDB.report
    equal(report.upgrades.pieces, 1)
    equal(report.upgrades.last.slot, 1)
    equal(report.upgrades.last.rows[1].id, 2001)
    equal(report.against, "any")
end)

scenario("without a list of gear the panel says so, and nothing breaks", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        Mock.wear(1, 1001)
    end)
    ns.GearData = nil
    open()
    click(ns, "Head")
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "This build has no list of gear.")
    equal(#Mock.errors, 0)
end)

scenario("the menu narrows the list to PvP gear, and a vendor's own goods are not PvP", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "Premier Helm", "INVTYPE_HEAD", { [STR] = 30 })
        item(state, 2002, "Shop Helm", "INVTYPE_HEAD", { [STR] = 20 })
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = { entry(2001, { kind = "p", name = 1 }), entry(2002, { kind = "v", name = 2 }) } },
        { "9,000 Honor, 15 Alterac Valley marks", "A Shopkeeper" })
    open()
    click(ns, "Head")
    equal(listed(ns)[1], "Premier Helm +40 PvP: 9,000 Honor, 15 Alterac Valley marks")
    local picked = { PvP = function() fromOnly(ns, "PvP") end, Vendors = function() fromOnly(ns, "Vendors") end }
    picked["PvP"]()
    equal(#listed(ns), 1)
    equal(listed(ns)[1], "Premier Helm +40 PvP: 9,000 Honor, 15 Alterac Valley marks")
    picked["Vendors"]()
    equal(#listed(ns), 1)
    equal(listed(ns)[1], "Shop Helm +20 Vendor: A Shopkeeper")
end)

scenario("a red line you can still earn - a PvP rank, a standing - names what is needed; any other red line hides the piece", function()
    local function red(...)
        local lines = {}
        for _, words in ipairs({ ... }) do
            lines[#lines + 1] = { left = words, red = true }
        end
        return { lines = lines }
    end
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "Ranked Helm", "INVTYPE_HEAD", { [STR] = 60 }, red("Requires Warlord"))
        item(state, 2002, "Exalted Helm", "INVTYPE_HEAD", { [STR] = 50 }, red("Requires The Defilers - Exalted"))
        item(state, 2003, "Smith's Own Helm", "INVTYPE_HEAD", { [STR] = 90 }, red("Requires Blacksmithing (300)"))
        item(state, 2004, "Ranked Helm of Later", "INVTYPE_HEAD", { [STR] = 90 }, red("Requires Level 62"))
        item(state, 2005, "Ranked Plate", "INVTYPE_HEAD", { [STR] = 90 }, red("Requires Warlord", "Plate"))
        item(state, 2006, "Quest Helm", "INVTYPE_HEAD", { [STR] = 90 }, red("Requires Warlord"))
        item(state, 2007, "Ranked Smith's Helm", "INVTYPE_HEAD", { [STR] = 90 }, red("Requires Blacksmithing (300)"))
        item(state, 2008, "Two Needs", "INVTYPE_HEAD", { [STR] = 40 }, red("Requires Warlord", "Requires The Defilers - Revered"))
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = {
        entry(2001, { kind = "p" }), entry(2002, { kind = "v" }), entry(2003, { kind = "c" }), entry(2004, { kind = "p" }),
        entry(2005, { kind = "p" }), entry(2006, { kind = "q" }), entry(2007, { kind = "p" }), entry(2008, { kind = "p" }),
    } })
    open()
    click(ns, "Head")
    local rows = listed(ns)
    table.sort(rows)
    -- (a profession's skill is one you can train - the user, 2026-12-21: "i'd expect for professions i dont
    -- have this would be grey"; until then such a piece was hidden)
    equal(table.concat(rows, "\n"), table.concat({
        "Exalted Helm +80 Vendor - needs The Defilers - Exalted",
        "Ranked Helm +100 PvP - needs Warlord",
        "Ranked Smith's Helm +160 PvP - needs Blacksmithing (300)",
        "Smith's Own Helm +160 Crafted - needs Blacksmithing (300)",
        "Two Needs +60 PvP - needs Warlord, The Defilers - Revered",
    }, "\n"), "a level beyond reach, an armor you cannot wear, a rank on a quest's piece: not listed")
    equal(ns.UpgradeList.list.locked, 5)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "5 better pieces. In grey: 5 you cannot get yet.")
    -- what you own but cannot wear yet stays out of the set all the same
    Mock.carry(0, 1, 2001)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Window.view.leftOut.unusable, 1)
end)

scenario("the off hand's shields can be listed on their own, against the best shield you have", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
        item(state, 1002, "Great Tome", "INVTYPE_HOLDABLE", { ITEM_MOD_ATTACK_POWER_SHORT = 50 }, { level = 60 })
        item(state, 1003, "My Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 10 }, { level = 40, subclassID = 6 })
        item(state, 1004, "My Old Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 5 }, { level = 60, subclassID = 6 })
        item(state, 2001, "Better Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 30 }, { subclassID = 6 })
        item(state, 2002, "Worse Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 8 }, { subclassID = 6 })
        item(state, 2003, "Best Tome", "INVTYPE_HOLDABLE", { ITEM_MOD_ATTACK_POWER_SHORT = 60 })
        item(state, 2004, "Plain Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 12 }, { subclassID = 6 })
        item(state, 2005, "Low Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 90 }, { subclassID = 6 })
        Mock.wear(16, 1001)
        Mock.wear(17, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
    end)
    gear(ns, {
        [14] = { entry(2001, { sub = 6, level = 50 }), entry(2002, { sub = 6, level = 50 }), entry(2004, { sub = 6, level = 30 }), entry(2005, { sub = 6, level = 24 }) },
        [23] = { entry(2003, { level = 60 }) },
        [1] = {},
    })
    open()
    click(ns, "Off hand")
    equal(#listed(ns), 2, "the tome that wins, then the shield that beats your own one")
    equal(listed(ns)[1], "Best Tome +10 World drop")
    equal(listed(ns)[2], "Better Shield -20 World drop")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"),
        "1 better piece, in attack power. No shield beats the pick; the best one is listed too. Looked at item level 45 and up.")
    local function choices()
        local picked = {}
        for _, choice in ipairs(Mock.menu(_G.LoadoutLabForeverUpgradesFrom)) do
            picked[choice.text] = choice
        end
        return picked
    end
    choices()["Shields"].pick()
    local rows = listed(ns)
    equal(#rows, 2, "the tome is no shield, the weak one no better")
    equal(rows[1], "Better Shield +20 World drop", "against the best shield you have (10), not the tome (50)")
    equal(rows[2], "Plain Shield +2 World drop", "and from that shield's item level down, not the tome's")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"),
        "2 shields better than your My Shield, in attack power. Looked at item level 25 and up.")
    equal(choices()["Shields"].selected, true)

    -- another slot has no shields: the choice waits for the off hand
    click(ns, "Head")
    equal(choices()["Shields"], nil)
    equal(choices()["Anything"].selected, true)
    equal(ns.UpgradeList.list.filter, "all")
    click(ns, "Off hand")
    equal(ns.UpgradeList.list.filter, "shield")

    -- a two-hander picked: shields are still compared when asked for
    item(Mock.state, 1005, "Huge Maul", "INVTYPE_2HWEAPON", { ITEM_MOD_ATTACK_POWER_SHORT = 500 })
    Mock.carry(0, 3, 1005)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Window.view.result.twoHanded, true)
    equal(#listed(ns), 2)
end)

scenario("without a shield of your own every shield that gives something is listed; a class that holds none is not offered them", function()
    local function offHand(class)
        local ns = start({ class = class }, function(state)
            item(state, 1001, "Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
            item(state, 2001, "First Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 8 }, { subclassID = 6 })
            Mock.wear(16, 1001)
        end)
        gear(ns, { [14] = { entry(2001, { sub = 6 }) } })
        open()
        click(ns, "Off hand")
        local found
        for _, choice in ipairs(Mock.menu(_G.LoadoutLabForeverUpgradesFrom)) do
            found = choice.text == "Shields" and choice or found
        end
        return ns, found
    end
    local ns, found = offHand("SHAMAN")
    found.pick()
    equal(listed(ns)[1], "First Shield +8 World drop")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"), "1 shield, in attack power (you have none).")
    ns, found = offHand("ROGUE")
    equal(found, nil)
    equal(#listed(ns), 0)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Nothing listed beats what the set picks here.")
end)

scenario("shields on their own: a held piece is never the one to beat, nor a shield you cannot wear; the hint shows only when no shield is listed", function()
    local function offHand(extra, entries)
        local ns = start(nil, function(state)
            item(state, 1001, "Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
            item(state, 1002, "Tome", "INVTYPE_HOLDABLE", { ITEM_MOD_ATTACK_POWER_SHORT = 15 })
            item(state, 1003, "Shield of Later", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 80 },
                { subclassID = 6, lines = { { left = "Requires Level 62", red = true } } })
            item(state, 1004, "Good Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 14 }, { subclassID = 6 })
            item(state, 2001, "Small Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 8 }, { subclassID = 6 })
            item(state, 2002, "Big Shield", "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = 40 }, { subclassID = 6 })
            Mock.wear(16, 1001)
            Mock.wear(17, 1002)
            if extra then
                Mock.carry(0, 1, extra)
            end
        end)
        gear(ns, { [14] = entries })
        open()
        click(ns, "Off hand")
        local all = ns.Upgrades.Status(ns.UpgradeList.list)
        for _, choice in ipairs(Mock.menu(_G.LoadoutLabForeverUpgradesFrom)) do
            if choice.text == "Shields" then
                choice.pick()
            end
        end
        return ns, all
    end
    local small, big = entry(2001, { sub = 6 }), entry(2002, { sub = 6 })
    -- a tome in the hand and no shield: the small shield loses to the tome, and is still a shield to get
    local ns, all = offHand(nil, { small })
    equal(all, "Nothing listed beats what the set picks here. No shield beats the pick; the best one is listed too.")
    equal(listed(ns)[1], "Small Shield +8 World drop")
    -- a shield you own but cannot wear yet is not the one to beat
    ns = offHand(1003, { small })
    equal(listed(ns)[1], "Small Shield +8 World drop")
    -- a shield that beats the tome is in the list anyway: no hint
    ns, all = offHand(nil, { big })
    equal(all, "1 better piece.")
    -- your own shield is the best there is: said plainly, without the hint
    ns, all = offHand(1004, { small })
    equal(all, "Nothing listed beats what the set picks here. No shield beats the pick: \"Shields\" compares them with your best shield.")
    equal(#listed(ns), 0)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Nothing listed beats your Good Shield.")
end)

scenario("the off hand's list shows the three best shields near its top, also when held pieces are worth more", function()
    local function offHand(class, shields)
        local ns = start({ class = class }, function(state)
            item(state, 1001, "Sword", "INVTYPE_WEAPONMAINHAND", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
            item(state, 1002, "Tome", "INVTYPE_HOLDABLE", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
            for index = 1, 5 do
                item(state, 2000 + index, "Tome " .. index, "INVTYPE_HOLDABLE", { ITEM_MOD_ATTACK_POWER_SHORT = 100 - index })
            end
            item(state, 2006, "Weak Tome", "INVTYPE_HOLDABLE", { ITEM_MOD_ATTACK_POWER_SHORT = 18 }) -- never listed
            for index, power in ipairs(shields) do
                item(state, 3000 + index, "Shield " .. index, "INVTYPE_SHIELD", { ITEM_MOD_ATTACK_POWER_SHORT = power }, { subclassID = 6 })
            end
            Mock.wear(16, 1001)
            Mock.wear(17, 1002)
        end)
        local tomes, held = {}, {}
        for index = 1, 6 do
            tomes[index] = entry(2000 + index)
        end
        for index in ipairs(shields) do
            held[index] = entry(3000 + index, { sub = 6, kind = index == 4 and "p" or "w" })
        end
        gear(ns, { [23] = tomes, [14] = held })
        open()
        click(ns, "Off hand")
        return ns
    end
    local function names(ns)
        local out = {}
        for _, row in ipairs(ns.UpgradeList.list.rows) do
            out[#out + 1] = row.piece.name
        end
        return table.concat(out, ", ")
    end
    -- four shields, all worth less than the tome in hand: the best three, after the three best tomes
    local ns = offHand("SHAMAN", { 12, 15, 10, 5 })
    equal(names(ns), "Tome 1, Tome 2, Tome 3, Shield 2, Shield 1, Shield 3, Tome 4, Tome 5")
    equal(listed(ns)[4], "Shield 2 -5 World drop")
    check(string.find(select(2, ns.UpgradeList.RowText(ns.UpgradeList.list.rows[4])), "|cffff6060", 1, true), "a loss is red")
    check(string.find(select(2, ns.UpgradeList.RowText(ns.UpgradeList.list.rows[1])), "|cff40e060", 1, true), "a gain is green")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"),
        "5 better pieces, in attack power. No shield beats the pick; the best 3 are listed too.")
    -- the sources ticked narrow the shields as well
    fromOnly(ns, "PvP")
    equal(names(ns), "Shield 4")
    equal(ns.Upgrades.Status(ns.UpgradeList.list),
        "Nothing of this kind beats the pick (5 of other kinds do). No shield beats the pick; the best one is listed too.")
    -- one shield wins: it moves up, no losing one is listed beyond the three, and nothing is said
    ns = offHand("SHAMAN", { 12, 30, 10, 5 })
    equal(names(ns), "Tome 1, Tome 2, Tome 3, Shield 2, Shield 1, Shield 3, Tome 4, Tome 5")
    equal(listed(ns)[4], "Shield 2 +10 World drop")
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "6 better pieces.")
    -- every shield that wins is listed, the fourth in its own place
    ns = offHand("SHAMAN", { 40, 50, 60, 30 })
    equal(names(ns), "Tome 1, Tome 2, Tome 3, Shield 3, Shield 2, Shield 1, Tome 4, Tome 5, Shield 4")
    -- shields worth more than the tomes stay on top
    ns = offHand("SHAMAN", { 300, 200, 98.5, 5 })
    equal(names(ns), "Shield 1, Shield 2, Tome 1, Shield 3, Tome 2, Tome 3, Tome 4, Tome 5")
    -- a class that holds none sees none
    ns = offHand("ROGUE", { 12, 15 })
    equal(names(ns), "Tome 1, Tome 2, Tome 3, Tome 4, Tome 5")
end)

------------------------------------------------------------------------
-- The ladder: what is below the pick
------------------------------------------------------------------------
local AP = "ITEM_MOD_ATTACK_POWER_SHORT"

local function season(cap, mine)
    _G.C_MajorFactions = { GetMajorFactionProgressionInfo = function(id)
        if id == 2800 then
            return { renownLevel = mine or 0, currentWeekProgressiveMaxLevel = cap, maxLevel = 14, weekNumber = 7 }
        end
    end }
end

local function ladder(ns)
    ns.cdb.upgradeLower = nil -- as it is for a character that never chose
end

scenario("below the pick the list goes on with sidegrades and downgrades, your own pieces among them, and a button hides them", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 100 })
        item(state, 1002, "Bag Helm", "INVTYPE_HEAD", { [AP] = 80 })
        item(state, 1003, "Useless Helm", "INVTYPE_HEAD", {})
        item(state, 1004, "Helm For Sale", "INVTYPE_HEAD", { [AP] = 120 }, { bind = 2 })
        item(state, 2001, "Better Helm", "INVTYPE_HEAD", { [AP] = 110 })
        item(state, 2002, "Same Helm", "INVTYPE_HEAD", { [AP] = 100 })
        item(state, 2003, "Near Helm", "INVTYPE_HEAD", { [AP] = 95 })
        item(state, 2004, "Less Helm", "INVTYPE_HEAD", { [AP] = 94 })
        item(state, 2005, "Poor Helm", "INVTYPE_HEAD", { [AP] = 40 })
        item(state, 2006, "Nothing Helm", "INVTYPE_HEAD", {})
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
        Mock.carry(0, 3, 1004, { bound = false })
    end)
    gear(ns, { [1] = { entry(1001), entry(1002), entry(2001), entry(2002), entry(2003, { kind = "q", name = 1 }), entry(2004),
        entry(2005), entry(2006) } }, { "A Near Thing" })
    ladder(ns)
    open()
    click(ns, "Head")
    local rows = listed(ns)
    equal(table.concat(rows, "\n"), table.concat({
        "Helm For Sale +20 Yours: in your bags, would bind to you",
        "Better Helm +10 World drop",
        "Worn Helm pick The set's pick: on you",
        "Same Helm 0 World drop",
        "Near Helm -5 Quest: A Near Thing",
        "Less Helm -6 World drop",
        "Bag Helm -20 Yours: in your bags",
        "Poor Helm -60 World drop",
    }, "\n"))
    local function gain(index)
        return (select(2, ns.UpgradeList.RowText(ns.UpgradeList.list.rows[index])))
    end
    equal(ns.UpgradeList.list.rows[1].note, nil, "left out because it would bind, which its row says - not for hit")
    equal(ns.UpgradeList.rows[3].mark:IsShown(), true, "the pick is shaded")
    equal(ns.UpgradeList.rows[2].mark:IsShown(), false)
    equal(Mock.plain(select(2, ns.UpgradeList.RowText({ piece = { name = "x" }, entry = {}, tag = "Yours", words = "", gain = -0.01, loses = true, side = true }))),
        "0", "a loss too small to write is no minus nought")
    check(gain(2):find("|cff40e060", 1, true), "better is green")
    check(gain(5):find("|cffffd100", 1, true), "within a twentieth of the pick's worth: a sidegrade, yellow")
    check(gain(6):find("|cffff6060", 1, true), "further below: a downgrade, red")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"),
        "1 better piece, in attack power. Below the pick: 2 sidegrades, 3 downgrades.")
    for _, widget in ipairs(ns.UpgradeList.rows) do
        if widget:IsShown() then
            widget:GetScript("OnEnter")(widget) -- every kind of row has a tooltip
        end
    end
    -- the sources ticked narrow what is below too; the pick stays as the mark between the two
    fromOnly(ns, "Quests")
    equal(table.concat(listed(ns), "\n"), "Worn Helm pick The set's pick: on you\nNear Helm -5 Quest: A Near Thing")
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Nothing of this kind beats the pick (1 of other kinds do). Below the pick: 1 sidegrade.")
    fromOnly(ns, nil)
    -- the button
    local button = _G.LoadoutLabForeverUpgradesLower
    equal(button:GetText(), "Hide downgrades")
    button:Click()
    equal(table.concat(listed(ns), "\n"), "Better Helm +10 World drop", "only what you do not have and is better")
    equal(button:GetText(), "Show downgrades")
    equal(ns.cdb.upgradeLower, false, "kept with the character")
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "1 better piece.")
    button:Click()
    equal(#listed(ns), 8)
    equal(ns.cdb.upgradeLower, true)
end)

scenario("of two rings the lesser pick is the mark, and the other pick is not listed again", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Good Band", "INVTYPE_FINGER", { [AP] = 40 })
        item(state, 1002, "Poor Band", "INVTYPE_FINGER", { [AP] = 10 }, { unique = true })
        item(state, 1003, "Spare Band", "INVTYPE_FINGER", { [AP] = 5 })
        item(state, 2001, "Fair Band", "INVTYPE_FINGER", { [AP] = 20 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1003)
        Mock.carry(0, 3, 1001) -- a second Good Band: it would be the better second ring
    end)
    gear(ns, { [11] = { entry(2001) } })
    ladder(ns)
    open()
    click(ns, "Ring 1")
    equal(ns.UpgradeList.list.rows[1].piece.name, "Good Band", "the lesser of the two picks is the second Good Band")
    equal(table.concat(listed(ns), "\n"), table.concat({
        "Good Band pick The set's pick: " .. (ns.UpgradeList.list.rows[1].source == "worn" and "on you" or "in your bags"),
        "Fair Band -20 World drop",
        "Poor Band -30 Yours: on you",
        "Spare Band -35 Yours: in your bags",
    }, "\n"), "a spare you have twice is one row")
end)

scenario("a second copy of a unique piece of the set is not offered, though another enchant is on it", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Good Band", "INVTYPE_FINGER", { [AP] = 40 }, { lines = { "Unique-Equipped" } })
        item(state, 1002, "Poor Band", "INVTYPE_FINGER", { [AP] = 10 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1002)
        Mock.carry(0, 1, 1001, { enchant = 99 })
    end)
    gear(ns, { [1] = { entry(1) } })
    ladder(ns)
    open()
    click(ns, "Ring 1")
    equal(table.concat(listed(ns), "\n"), "Poor Band pick The set's pick: on you")
end)

scenario("your own two-hander is measured against both hands' picks, and a spare one-hander stands in both hands' ladders if you dual wield", function()
    local ns = start({ canDualWield = true }, function(state)
        item(state, 1001, "Sword", "INVTYPE_WEAPON", { [AP] = 60 })
        item(state, 1002, "Axe", "INVTYPE_WEAPON", { [AP] = 50 })
        item(state, 1003, "Knife", "INVTYPE_WEAPON", { [AP] = 20 })
        item(state, 1004, "Maul", "INVTYPE_2HWEAPON", { [AP] = 70 })
        Mock.wear(16, 1001)
        Mock.wear(17, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
    end)
    gear(ns, { [1] = { entry(1) } })
    ladder(ns)
    open()
    click(ns, "Main hand")
    equal(table.concat(listed(ns), "\n"), "Sword pick The set's pick: on you\nKnife -40 Yours: in your bags\nMaul -40 Yours: in your bags")
    click(ns, "Off hand")
    equal(table.concat(listed(ns), "\n"), "Axe pick The set's pick: on you\nKnife -30 Yours: in your bags")
end)

scenario("with a two-hander picked, a one-hander is measured with your best off hand beside it", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Great Maul", "INVTYPE_2HWEAPON", { [AP] = 50 })
        item(state, 1002, "Old Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 20 })
        item(state, 1003, "Old Tome", "INVTYPE_HOLDABLE", { [AP] = 15 })
        item(state, 1004, "Older Tome", "INVTYPE_HOLDABLE", { [AP] = 5 })
        item(state, 2001, "New Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 38 })
        item(state, 2002, "Small Maul", "INVTYPE_2HWEAPON", { [AP] = 48 })
        Mock.wear(16, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
        Mock.carry(0, 3, 1004)
    end)
    gear(ns, { [21] = { entry(2001, { class = 2 }) }, [17] = { entry(2002, { class = 2 }) } })
    ladder(ns)
    open()
    equal(ns.Window.view.result.twoHanded, true)
    click(ns, "Main hand")
    equal(table.concat(listed(ns), "\n"), table.concat({
        "New Sword +3 World drop - with your Old Tome",
        "Great Maul pick The set's pick: on you",
        "Small Maul -2 World drop",
        "Old Sword -15 Yours: in your bags - with your Old Tome",
    }, "\n"))
    equal(ns.UpgradeList.list.rows[1].note, "With your Old Tome in the off hand.")
    equal(ns.UpgradeList.list.rows[3].note, nil, "a two-hander stands alone")
end)

scenario("a one-hander is never measured with itself in the off hand", function()
    local ns = start({ canDualWield = true }, function(state)
        item(state, 1001, "Great Maul", "INVTYPE_2HWEAPON", { [AP] = 100 })
        item(state, 1002, "Dagger", "INVTYPE_WEAPON", { [AP] = 30 })
        Mock.wear(16, 1001)
        Mock.carry(0, 1, 1002)
    end)
    gear(ns, { [1] = { entry(1) } })
    ladder(ns)
    open()
    click(ns, "Main hand")
    equal(listed(ns)[2], "Dagger -70 Yours: in your bags")
end)

scenario("with a two-hander picked, a one-hander is weighed with the best off hand you could get now, when that beats yours", function()
    local function red(words)
        return { lines = { { left = words, red = true } } }
    end
    local ns = start({ level = 50 }, function(state)
        item(state, 1001, "Great Maul", "INVTYPE_2HWEAPON", { [AP] = 50 })
        item(state, 1003, "Old Tome", "INVTYPE_HOLDABLE", { [AP] = 5 })
        item(state, 1004, "Good Tome", "INVTYPE_HOLDABLE", { [AP] = 25 })
        item(state, 1006, "Even Tome", "INVTYPE_HOLDABLE", { [AP] = 20 })
        item(state, 2001, "New Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 38 })
        item(state, 2002, "Fine Tome", "INVTYPE_HOLDABLE", { [AP] = 20 })
        item(state, 2003, "Exalted Tome", "INVTYPE_HOLDABLE", { [AP] = 40 }, red("Requires The Defilers - Exalted"))
        item(state, 2004, "Raid Tome", "INVTYPE_HOLDABLE", { [AP] = 45 })
        item(state, 2005, "Later Tome", "INVTYPE_HOLDABLE", { [AP] = 60 })
        item(state, 2006, "Weak Tome", "INVTYPE_HOLDABLE", { [AP] = 12 })
        item(state, 2007, "Far Tome", "INVTYPE_HOLDABLE", { [AP] = 90 }, { unknown = true })
        item(state, 2008, "Warlord's Tome", "INVTYPE_HOLDABLE", { [AP] = 70 })
        item(state, 2009, "Ancient Tome", "INVTYPE_HOLDABLE", { [AP] = 80 })
        item(state, 2010, "Their Tome", "INVTYPE_HOLDABLE", { [AP] = 85 })
        item(state, 2011, "Hand Axe", "INVTYPE_WEAPON", { [AP] = 31 })
        Mock.wear(16, 1001)
        Mock.carry(0, 1, 1003)
    end)
    gear(ns, { [21] = { entry(2001, { class = 2 }) }, [13] = { entry(2011, { class = 2 }) }, [23] = {
        entry(2006), entry(2002), entry(2003, { kind = "v" }),      -- a standing you do not have: not counted on
        entry(2004, { kind = "r", zone = 2717 }),                   -- a raid that is not open
        entry(2005, { need = 52 }),                                 -- two levels away
        entry(2007),                                                -- the game has not answered about it yet
        entry(2008, { kind = "p", name = 1 }),                      -- a rank nobody can reach this week
        entry(2009, { level = 20 }),                                -- far under the two-hander's item level: not looked at
        entry(2010, { side = 2 }),                                  -- the other faction's
    } }, { "Rank 14, 12,000 Honor" })
    ladder(ns)
    season(11)
    open()
    equal(ns.Window.view.result.twoHanded, true)
    click(ns, "Main hand")
    equal(table.concat(listed(ns), "\n"), table.concat({
        "New Sword +8 World drop - with Fine Tome (not yours)",
        "Hand Axe +1 World drop - with Fine Tome (not yours)", -- it cannot dual wield: an axe is no off hand
        "Great Maul pick The set's pick: on you",
    }, "\n"))
    local row = ns.UpgradeList.list.rows[1]
    equal(row.note, "With Fine Tome in the off hand, which you do not have (World drop).")
    equal(row.beside.name, "Fine Tome")
    equal(row.beside.own, false)
    equal(ns.UpgradeList.list.waiting, 1, "the off hand the game has not answered about is waited for")
    check(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"):find("One-handers are counted with the best off hand beside them.", 1, true),
        ns.Upgrades.Status(ns.UpgradeList.list, "attack power"))

    -- one of your own that is as good stands beside it instead
    Mock.carry(0, 2, 1006)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(listed(ns)[1], "New Sword +8 World drop - with your Even Tome")
    Mock.carry(0, 3, 1004)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Window.view.result.twoHanded, true)
    equal(listed(ns)[1], "New Sword +13 World drop - with your Good Tome")
    equal(ns.UpgradeList.list.rows[1].note, "With your Good Tome in the off hand.")
    equal(ns.UpgradeList.list.rows[1].beside.own, true)

    Mock.answer(2007)
    Mock.frame()
    equal(listed(ns)[1], "New Sword +78 World drop - with Far Tome (not yours)", "the answer is counted")
    equal(ns.UpgradeList.list.waiting, 0)
    click(ns, "Head")
    click(ns, "Main hand")
    equal(listed(ns)[1], "New Sword +78 World drop - with Far Tome (not yours)", "the same when the list is opened again")
end)

scenario("with a two-hander picked, the off hand lists its pieces with the best one-hander beside them", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Great Maul", "INVTYPE_2HWEAPON", { [AP] = 8, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 3 }) -- 8 + 3 x 14 in the main hand
        item(state, 1002, "Old Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 20 })
        item(state, 1003, "Old Tome", "INVTYPE_HOLDABLE", { [AP] = 4 })
        item(state, 2001, "New Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 35 })
        item(state, 2002, "Fine Tome", "INVTYPE_HOLDABLE", { [AP] = 40 })
        item(state, 2003, "Weak Tome", "INVTYPE_HOLDABLE", { [AP] = 10 })
        item(state, 2004, "Other Maul", "INVTYPE_2HWEAPON", { [AP] = 300 })
        item(state, 2005, "Rusty Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 99 })
        Mock.wear(16, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    gear(ns, { [21] = { entry(2001, { class = 2 }), entry(2005, { class = 2, level = 20 }) }, [17] = { entry(2004, { class = 2 }) },
        [23] = { entry(2002), entry(2003) } })
    ladder(ns)
    open()
    equal(ns.Window.view.result.twoHanded, true)
    click(ns, "Off hand")
    equal(table.concat(listed(ns), "\n"), table.concat({
        "Fine Tome +25 World drop - with New Sword (not yours)",
        "Great Maul pick The set's two-hander: on you",
        "Weak Tome -5 World drop - with New Sword (not yours)",
        "Old Tome -11 Yours: in your bags - with New Sword (not yours)",
    }, "\n"), "never with a two-hander beside it, nor with a sword far under the maul's item level")
    equal(ns.UpgradeList.list.rows[1].note, "With New Sword in the main hand, which you do not have (World drop).")
    near(ns.UpgradeList.list.rows[2].score, 50, "the two-hander's worth in the main hand")
    local status = ns.Upgrades.Status(ns.UpgradeList.list, "attack power")
    check(status:find("A two-hander is picked: each piece is counted with the best one-hander beside it.", 1, true), status)

    -- your own one-hander, once it is the better one
    item(Mock.state, 1004, "Good Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 44 })
    Mock.carry(0, 3, 1004)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(ns.Window.view.result.twoHanded, true, "44 + 4 does not beat 50")
    equal(listed(ns)[1], "Fine Tome +34 World drop - with your Good Sword")
    equal(ns.UpgradeList.list.rows[1].note, "With your Good Sword in the main hand.")

    -- and in the main hand's list that sword of yours stands above the two-hander: with a tome to go and get
    click(ns, "Main hand")
    equal(listed(ns)[1], "Other Maul +250 World drop")
    equal(listed(ns)[2], "Good Sword +34 Yours: in your bags - with Fine Tome (not yours)")
    equal(ns.UpgradeList.list.rows[2].note, "With Fine Tome in the off hand, which you do not have (World drop).")

    -- hidden downgrades: only what beats the two-hander
    ns.cdb.upgradeLower = false
    click(ns, "Head")
    click(ns, "Off hand")
    equal(table.concat(listed(ns), "\n"),
        "Fine Tome +34 World drop - with your Good Sword\nWeak Tome +4 World drop - with your Good Sword")
end)

scenario("a one-hander you could get is never weighed with itself in the other hand", function()
    local function mainHand(powers)
        local ns = start({ canDualWield = true }, function(state)
            item(state, 1001, "Great Maul", "INVTYPE_2HWEAPON", { [AP] = 100 })
            for index, power in ipairs(powers) do
                item(state, 2000 + index, "Blade of " .. power, "INVTYPE_WEAPON", { [AP] = power })
            end
            Mock.wear(16, 1001)
        end)
        local entries = {}
        for index in ipairs(powers) do
            entries[index] = entry(2000 + index, { class = 2 })
        end
        gear(ns, { [13] = entries })
        ladder(ns)
        open()
        click(ns, "Main hand")
        return table.concat(listed(ns), "\n")
    end
    local expected = table.concat({
        "Great Maul pick The set's pick: on you",
        "Blade of 30 -45 World drop - with Blade of 25 (not yours)",
        "Blade of 25 -45 World drop - with Blade of 30 (not yours)",
    }, "\n")
    -- (by id: the best last, then the best first with the second best after a lesser one)
    equal(mainHand({ 20, 25, 30 }), "Great Maul pick The set's pick: on you\nBlade of 25 -45 World drop - with Blade of 30 (not yours)\n"
        .. "Blade of 30 -45 World drop - with Blade of 25 (not yours)\nBlade of 20 -50 World drop - with Blade of 30 (not yours)")
    equal(mainHand({ 30, 5, 25 }), expected .. "\nBlade of 5 -65 World drop - with Blade of 30 (not yours)")
end)

scenario("the off hand keeps its three best shields near the top, and the others follow below the pick", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 20 })
        item(state, 1002, "Tome", "INVTYPE_HOLDABLE", { [AP] = 50 })
        item(state, 1003, "My Shield", "INVTYPE_SHIELD", { [AP] = 4 }, { subclassID = 6 })
        item(state, 2001, "Fine Tome", "INVTYPE_HOLDABLE", { [AP] = 60 })
        item(state, 2002, "Weak Tome", "INVTYPE_HOLDABLE", { [AP] = 8 })
        for index, power in ipairs({ 12, 11, 10, 9, 3 }) do
            item(state, 3000 + index, "Shield " .. index, "INVTYPE_SHIELD", { [AP] = power }, { subclassID = 6 })
        end
        Mock.wear(16, 1001)
        Mock.wear(17, 1002)
        item(state, 1004, "Old Shield", "INVTYPE_SHIELD", { [AP] = 2 }, { subclassID = 6 })
        item(state, 1005, "Old Tome", "INVTYPE_HOLDABLE", { [AP] = 1 })
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
        Mock.carry(0, 3, 1005)
    end)
    local held = {}
    for index = 1, 5 do
        held[index] = entry(3000 + index, { sub = 6 })
    end
    gear(ns, { [23] = { entry(2001), entry(2002) }, [14] = held })
    ladder(ns)
    open()
    click(ns, "Off hand")
    local function names()
        local out = {}
        for _, row in ipairs(ns.UpgradeList.list.rows) do
            out[#out + 1] = row.piece.name
        end
        return table.concat(out, ", ")
    end
    equal(names(), "Fine Tome, Shield 1, Shield 2, Shield 3, Tome, Shield 4, Weak Tome, My Shield, Shield 5, Old Shield, Old Tome")
    equal(ns.Upgrades.Status(ns.UpgradeList.list),
        "1 better piece. No shield beats the pick; the best 3 are listed too. Below the pick: 6 downgrades.")
    -- shields alone: the mark is your best shield, not the tome
    for _, choice in ipairs(Mock.menu(_G.LoadoutLabForeverUpgradesFrom)) do
        if choice.text == "Shields" then
            choice.pick()
        end
    end
    equal(names(), "Shield 1, Shield 2, Shield 3, Shield 4, My Shield, Shield 5, Old Shield")
    equal(listed(ns)[5], "My Shield pick Your best shield: in your bags")
end)

scenario("the thirty best of what you do not have are listed below the pick, and the status says how many more there are", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 200 })
        Mock.wear(1, 1001)
        for index = 1, 35 do
            item(state, 2000 + index, "Helm " .. index, "INVTYPE_HEAD", { [AP] = 100 - index })
        end
    end)
    local entries = {}
    for index = 1, 35 do
        entries[index] = entry(2000 + index)
    end
    gear(ns, { [1] = entries })
    ladder(ns)
    open()
    click(ns, "Head")
    local rows = listed(ns)
    equal(#rows, 31)
    equal(rows[2], "Helm 1 -101 World drop")
    equal(rows[31], "Helm 30 -130 World drop")
    equal(ns.Upgrades.Status(ns.UpgradeList.list),
        "Nothing listed beats what the set picks here. Below the pick: 30 downgrades (5 more are worse still).")
    equal(ns.Upgrades.Report().last.lower, 30)
end)

scenario("your own piece that beats the pick, left out for the hit you asked for, stands above it and says why", function()
    local ns = start(nil, function(state)
        item(state, 1001, "War Helm", "INVTYPE_HEAD", { [AP] = 60 })
        item(state, 1002, "Keen Helm", "INVTYPE_HEAD", { [AP] = 40 }, { lines = { HIT_LINE } })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    gear(ns, { [2] = { entry(1) } })
    ladder(ns)
    open()
    Mock.slash("hit 1")
    Mock.frame()
    click(ns, "Head")
    equal(table.concat(listed(ns), "\n"), "War Helm +11.6 Yours: on you\nKeen Helm pick The set's pick: in your bags")
    equal(ns.UpgradeList.list.rows[1].note, "Worth more than the pick, but the set needs the pick's hit.")
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Nothing listed beats what the set picks here.", "nothing to go and get")
end)

scenario("a piece left in the closed bank is on the ladder, and an empty slot has no mark", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 100 })
        item(state, 1002, "Bank Helm", "INVTYPE_HEAD", { [AP] = 60 })
        item(state, 2001, "New Cloak", "INVTYPE_CLOAK", { [AP] = 10 })
        Mock.wear(1, 1001)
    end)
    ns.cdb.bank = { links = { ns.First(C_Item.GetItemInfo, 1002) and (select(2, C_Item.GetItemInfo(1002))) } }
    gear(ns, { [16] = { entry(2001) } })
    ladder(ns)
    open()
    click(ns, "Head")
    equal(table.concat(listed(ns), "\n"), "Worn Helm pick The set's pick: on you\nBank Helm -40 Yours: in the bank")
    click(ns, "Back")
    equal(table.concat(listed(ns), "\n"), "New Cloak +10 World drop")
end)

scenario("the shipped list holds the Premier PvP sets with their price, side and rank, and not the old rank sets they replaced", function()
    local holder = {}
    local chunk = assert(loadfile("Data/Gear.lua", "t", {}))
    chunk("LoadoutLabForever", holder)
    local ns = start()
    ns.GearData = holder.GearData
    ns.Upgrades.Forget()
    local byId, pvp = {}, 0
    for invType in pairs(holder.GearData.slots) do
        for _, piece in ipairs(ns.Upgrades.Entries(invType)) do
            byId[piece.id] = piece
            pvp = pvp + (piece.kind == "p" and 1 or 0)
        end
    end
    local function said(id)
        local tag, words = ns.Upgrades.Source(byId[id] or error("no piece " .. id))
        return tag .. ": " .. words
    end
    -- a rare piece: Honor and marks, no rank
    equal(said(272647), "PvP: 9,000 Honor, 15 Alterac Valley marks", "Premier Linked Headguard")
    equal(byId[272647].side, 2, "Linked is the Horde shaman's")
    equal(byId[272647].classes, 64)
    equal(byId[274196].side, 1, "Flatmail is the Alliance shaman's")
    equal(said(272609), "PvP: 7,500 Honor, 10 Darkspear Islands marks", "Premier Linked Greaves: a vendor's on Wowhead, PvP all the same")
    -- its epic version: a seal, from a rank
    equal(said(272543), "PvP: Rank 13 seal, used on Premier Linked Headguard", "Premier Warlord's Linked Helm")
    equal(byId[272543].side, 2)
    equal(byId[274188].side, 1, "Premier Field Marshal's Flatmail Helm")
    equal(said(272541), "PvP: Rank 8 seal, used on Premier Linked Wristguards")
    -- weapons, shields and tomes
    equal(said(278469), "PvP: Rank 14, 10,500 Honor, 10 Darkspear Islands marks", "Premier High Warlord's Barricade, a shield")
    equal(byId[278469].side, 2)
    equal(said(272682), "PvP: Rank 14, 22,500 Honor, 20 Alterac Valley marks", "Premier High Warlord's Destroyer, two hands")
    equal(said(274968), "PvP: Rank 4, 7,500 Honor, 10 Darkspear Islands marks", "the necklace")
    equal(byId[274968].side, 2)
    equal(byId[274969].side, 1)
    -- the battlegrounds' quartermasters
    equal(said(20175) ~= nil and byId[20175].kind, "p", "Defiler's goods")
    equal(byId[19312].kind, "p", "Lei of the Lifegiver: Alterac Valley's")
    equal(said(19312), "PvP: Alterac Valley quartermaster")
    equal(byId[19088].side, 2, "Frostwolf Mail Belt")
    equal(byId[19092].side, 1, "Stormpike Mail Girdle")
    equal(byId[272106].side, 2, "Darkspear Epaulets")
    equal(byId[271956].side, 1, "Theramore Epaulets")
    -- the old rank sets
    equal(byId[16577], nil, "Warlord's Mail Armor")
    equal(byId[18826], nil, "High Warlord's Shield Wall")
    equal(byId[18845], nil, "the old Insignia of the Horde")
    check(byId[274444] ~= nil, "the new one is there")
    equal(byId[274444].side, 2)
    check(pvp > 700, "PvP pieces: " .. pvp)
end)

-- what the game says about the PvP season: the highest rank anybody can have this week, and yours

scenario("a PvP piece of a rank nobody can reach yet this week is listed in grey, and is plain the week its rank opens", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Sword", "INVTYPE_WEAPONMAINHAND", { [STR] = 10 })
        item(state, 2001, "Warlord's Blade", "INVTYPE_WEAPONMAINHAND", { [STR] = 60 })
        item(state, 2002, "Sealed Blade", "INVTYPE_WEAPONMAINHAND", { [STR] = 50 })
        item(state, 2003, "Honor Blade", "INVTYPE_WEAPONMAINHAND", { [STR] = 40 })
        item(state, 2004, "Quest Blade", "INVTYPE_WEAPONMAINHAND", { [STR] = 30 })
        Mock.wear(16, 1001)
    end)
    gear(ns, { [21] = {
        entry(2001, { kind = "p", name = 1 }), entry(2002, { kind = "p", name = 2 }), entry(2003, { kind = "p", name = 3 }),
        entry(2004, { kind = "q", name = 4 }),
    } }, { "Rank 14, 12,000 Honor, 10 Darkspear Islands marks", "Rank 11 seal, used on Honor Blade",
        "9,000 Honor, 15 Alterac Valley marks", "Rank 14 and Other Stories" })
    local function names()
        local out = {}
        for _, row in ipairs(ns.UpgradeList.list.rows) do
            out[#out + 1] = row.piece.name
        end
        return table.concat(out, ", ")
    end
    local function grey()
        local out = {}
        for _, row in ipairs(ns.UpgradeList.list.rows) do
            if row.locked then
                out[#out + 1] = row.piece.name
            end
        end
        return table.concat(out, ", ")
    end
    season(11, 3)
    open()
    click(ns, "Main hand")
    equal(names(), "Warlord's Blade, Sealed Blade, Honor Blade, Quest Blade", "nothing is left out")
    equal(grey(), "Warlord's Blade", "rank 11 can be had this week, rank 14 cannot; a quest's name is no rank")
    equal(Mock.plain(listed(ns)[1]),
        "Warlord's Blade +100 PvP: Rank 14, 12,000 Honor, 10 Darkspear Islands marks - needs Rank 14 (nobody can reach it yet: this week's limit is rank 11)")
    local name, gain = ns.UpgradeList.RowText(ns.UpgradeList.list.rows[1])
    check(name:find("^|cff808080") and gain:find("^|cff808080"), "its name and its number are grey")
    name, gain = ns.UpgradeList.RowText(ns.UpgradeList.list.rows[2])
    check(not name:find("^|cff808080") and gain:find("^|cff40e060"), "a piece you can get is not")
    equal(ns.UpgradeList.rows[1].icon.alpha, 0.45, "and its picture is faded")
    equal(ns.UpgradeList.rows[1].icon.desaturated, true)
    equal(ns.UpgradeList.rows[2].icon.alpha, 1)
    equal(ns.UpgradeList.rows[2].icon.desaturated, false)
    equal(ns.UpgradeList.list.locked, 1)
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"),
        "4 better pieces, in attack power. In grey: 1 you cannot get yet.")
    season(10)
    ns.UpgradeList.Draw()
    equal(grey(), "Warlord's Blade, Sealed Blade")
    equal(ns.UpgradeList.list.locked, 2)
    check(ns.Upgrades.Status(ns.UpgradeList.list):find("In grey: 2 you cannot get yet.", 1, true))
    -- the week it opens
    season(14)
    ns.UpgradeList.Draw()
    equal(names(), "Warlord's Blade, Sealed Blade, Honor Blade, Quest Blade")
    equal(grey(), "")
    equal(ns.UpgradeList.list.locked, 0)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "4 better pieces.")
    -- a rank you already hold counts, whatever the week's limit says
    season(5, 14)
    ns.UpgradeList.Draw()
    equal(ns.UpgradeList.list.locked, 0)
    -- the game's own red line and the week's limit are one need, not two
    ns.UpgradeList.Close()
end)

scenario("a piece behind a standing or a rank you do not have is grey; below the pick too", function()
    local function red(words)
        return { lines = { { left = words, red = true } } }
    end
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 50 })
        item(state, 2001, "Exalted Helm", "INVTYPE_HEAD", { [STR] = 60 }, red("Requires The Defilers - Exalted"))
        item(state, 2002, "Plain Helm", "INVTYPE_HEAD", { [STR] = 55 })
        item(state, 2003, "Revered Helm", "INVTYPE_HEAD", { [STR] = 40 }, red("Requires The Defilers - Revered"))
        item(state, 2004, "Ranked Helm", "INVTYPE_HEAD", { [STR] = 70 }, red("Requires High Warlord"))
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = { entry(2001, { kind = "v" }), entry(2002), entry(2003, { kind = "v" }), entry(2004, { kind = "p", name = 1 }) } },
        { "Rank 14, 12,000 Honor" })
    ns.cdb.upgradeLower = nil
    season(11)
    open()
    click(ns, "Head")
    local out = {}
    for _, row in ipairs(ns.UpgradeList.list.rows) do
        out[#out + 1] = row.piece.name .. (row.locked and " (grey)" or "")
    end
    equal(table.concat(out, ", "), "Ranked Helm (grey), Exalted Helm (grey), Plain Helm, Old Helm, Revered Helm (grey)")
    equal(ns.UpgradeList.list.rows[1].needs, "High Warlord (nobody can reach it yet: this week's limit is rank 11)", "the game's own words for it, once")
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "3 better pieces. Below the pick: 1 downgrade. In grey: 3 you cannot get yet.")
    equal(ns.Upgrades.Report().last.locked, 3)
end)

------------------------------------------------------------------------
-- Leveling: what you can wear, and in grey what the next five levels open
------------------------------------------------------------------------
scenario("while leveling the list holds what your level can wear, and in grey what the next five levels open", function()
    local function later(level, more)
        local lines = { { left = "Requires Level " .. level, red = true } }
        for _, words in ipairs(more or {}) do
            lines[#lines + 1] = { left = words, red = true }
        end
        return { minLevel = level, lines = lines }
    end
    local ns = start({ level = 30 }, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 10 })
        item(state, 1002, "Helm For 32", "INVTYPE_HEAD", { [AP] = 25 }, later(32))
        item(state, 1003, "Helm For 40", "INVTYPE_HEAD", { [AP] = 99 }, later(40))
        item(state, 1004, "Plate For 32", "INVTYPE_HEAD", { [AP] = 99 }, later(32, { "Plate" }))
        item(state, 2001, "Helm Now", "INVTYPE_HEAD", { [AP] = 20 }, { minLevel = 30 })
        item(state, 2002, "Helm At 33", "INVTYPE_HEAD", { [AP] = 40 }, later(33))
        item(state, 2003, "Helm At 35", "INVTYPE_HEAD", { [AP] = 50 }, later(35))
        item(state, 2004, "Helm At 36", "INVTYPE_HEAD", { [AP] = 60 }, later(36))
        item(state, 2005, "Helm The List Got Wrong", "INVTYPE_HEAD", { [AP] = 30 }, later(34))
        item(state, 2006, "Helm Unread", "INVTYPE_HEAD", { [AP] = 35 }) -- the game told no level: the list's counts
        item(state, 2007, "Defilers Helm At 33", "INVTYPE_HEAD", { [AP] = 45 }, later(33, { "Requires The Defilers - Exalted" }))
        item(state, 2008, "Priest Helm At 33", "INVTYPE_HEAD", { [AP] = 99 }, later(33, { "Classes: Priest" }))
        item(state, 2009, "Helm Wrongly Far", "INVTYPE_HEAD", { [AP] = 99 }, later(36))
        item(state, 2010, "Weak Helm At 31", "INVTYPE_HEAD", { [AP] = 5 }, later(31))
        item(state, 2011, "Helm Far, No Red Line", "INVTYPE_HEAD", { [AP] = 99 }, { minLevel = 36 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
        Mock.carry(0, 3, 1004)
    end)
    gear(ns, { [1] = {
        entry(2001, { need = 30 }), entry(2002, { need = 33 }), entry(2003, { need = 35 }), entry(2004, { need = 36 }),
        entry(2005, { need = 0 }), entry(2006, { need = 31 }), entry(2007, { need = 33, kind = "v" }), entry(2008, { need = 33 }),
        entry(2009, { need = 30 }), entry(2010, { need = 31 }), entry(2011, { need = 30 }),
    } })
    ns.cdb.upgradeLower = nil
    open()
    click(ns, "Head")
    equal(table.concat(listed(ns), "\n"), table.concat({
        "Helm At 35 +40 World drop - needs level 35",
        "Defilers Helm At 33 +35 Vendor - needs level 33, The Defilers - Exalted",
        "Helm At 33 +30 World drop - needs level 33",
        "Helm Unread +25 World drop - needs level 31",
        "Helm The List Got Wrong +20 World drop - needs level 34",
        "Helm For 32 +15 Yours: in your bags - needs level 32",
        "Helm Now +10 World drop",
        "Worn Helm pick The set's pick: on you",
        "Weak Helm At 31 -5 World drop - needs level 31",
    }, "\n"), "nothing of level 36 and up, whatever the list said of it; nothing another class wears")
    equal(ns.UpgradeList.list.looked, 10, "the game is not even asked about the helm the list puts at 36")
    local grey = {}
    for _, row in ipairs(ns.UpgradeList.list.rows) do
        grey[#grey + 1] = row.locked and "grey" or "plain"
    end
    equal(table.concat(grey, " "), "grey grey grey grey grey grey plain plain grey")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "attack power"),
        "6 better pieces, in attack power. Below the pick: 1 downgrade. In grey: 7 you cannot get yet.")
    equal(rowOf(ns, "Head").pick.piece.name, "Worn Helm", "what you cannot wear yet is never the set's pick")
    -- with the downgrades hidden, your own piece leaves with them; what you could go and get stays
    _G.LoadoutLabForeverUpgradesLower:Click()
    equal(#listed(ns), 6)
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "6 better pieces. In grey: 5 you cannot get yet.")
end)

-- The level it takes to GET a piece (the user, 2026-12-20: "it is saying i can get nana's cherished necklace
-- but it is from blackmaw hold and there is a level restriction to get in there" / "and other quests that
-- are too high level"): a quest's own level, and the level the group finder asks to enter the place.
scenario("a quest's reward is left out until your level can take the quest, in grey within five levels", function()
    local ns = start({ level = 30 }, function(state)
        item(state, 1001, "Worn Neck", "INVTYPE_NECK", { [AP] = 10 })
        item(state, 2001, "Neck Of A Quest At 30", "INVTYPE_NECK", { [AP] = 20 })
        item(state, 2002, "Neck Of A Quest At 33", "INVTYPE_NECK", { [AP] = 30 })
        item(state, 2003, "Neck Of A Quest At 36", "INVTYPE_NECK", { [AP] = 99 })
        item(state, 2004, "Neck Worn At 34, Quest At 32", "INVTYPE_NECK", { [AP] = 40 }, { minLevel = 34 })
        item(state, 2005, "Neck Worn At 31, Quest At 35", "INVTYPE_NECK", { [AP] = 50 }, { minLevel = 31 })
        item(state, 2006, "Neck Of An Old List", "INVTYPE_NECK", { [AP] = 15 })
        Mock.wear(2, 1001)
    end)
    gear(ns, { [2] = {
        entry(2001, { kind = "q", get = 30 }), entry(2002, { kind = "q", get = 33 }), entry(2003, { kind = "q", get = 36 }),
        entry(2004, { kind = "q", need = 34, get = 32 }), entry(2005, { kind = "q", need = 31, get = 35 }),
        entry(2006, { kind = "q" }),
    } })
    open()
    click(ns, "Neck")
    equal(table.concat(listed(ns), "\n"), table.concat({
        "Neck Worn At 31, Quest At 35 +40 Quest - needs level 35 for the quest",
        "Neck Worn At 34, Quest At 32 +30 Quest - needs level 34",
        "Neck Of A Quest At 33 +20 Quest - needs level 33 for the quest",
        "Neck Of A Quest At 30 +10 Quest",
        "Neck Of An Old List +5 Quest",
    }, "\n"), "the quest at 36 is six levels off: not listed")
    equal(ns.UpgradeList.list.looked, 5, "the game is not asked about a reward six levels off")
    local grey = {}
    for _, row in ipairs(ns.UpgradeList.list.rows) do
        grey[#grey + 1] = row.locked and "grey" or "plain"
    end
    equal(table.concat(grey, " "), "grey grey grey plain plain")
    equal(ns.Upgrades.stats.unread, nil, "a list with and without the level to get a piece is read all the same")
end)

scenario("gear from a place the group finder will not let your level into is grey within five levels, else left out", function()
    local function necks(level, finder, instances)
        local ns = start({ level = level }, function(state)
            item(state, 1001, "Worn Neck", "INVTYPE_NECK", { [AP] = 10 })
            item(state, 2001, "Hold Quest Neck", "INVTYPE_NECK", { [AP] = 20 })
            item(state, 2002, "Hold Boss Neck", "INVTYPE_NECK", { [AP] = 30 })
            item(state, 2003, "Monastery Neck", "INVTYPE_NECK", { [AP] = 40 })
            item(state, 2004, "Field Neck", "INVTYPE_NECK", { [AP] = 50 })
            Mock.wear(2, 1001)
            state.finder, state.instances = finder, instances
        end)
        gear(ns, { [2] = {
            entry(2001, { kind = "q", zone = 16554, get = 45 }), entry(2002, { kind = "d", zone = 16554 }),
            entry(2003, { kind = "d", zone = 796 }), entry(2004, { kind = "m", zone = 16 }),
        } }, {}, { [16554] = "Blackmaw Hold", [796] = "Scarlet Monastery", [16] = "Azshara" })
        open()
        click(ns, "Neck")
        return table.concat(listed(ns), "\n"), ns
    end
    local finder = {
        [901] = { mapID = 2974, fullName = "Blackmaw Hold", minLevel = 55, minLevelSuggestion = 57 },
        [902] = { mapID = 189, fullName = "Scarlet Monastery - Graveyard", minLevel = 28 },
        [903] = { mapID = 189, fullName = "Scarlet Monastery - Cathedral", minLevel = 34 },
        [905] = { mapID = 189, fullName = "Scarlet Monastery - Library", minLevel = 31 },
        [904] = { mapID = 30, fullName = "Azshara", minLevel = 60, isPvpActivity = true },
    }
    local instances = { [2974] = "Blackmaw Hold", [189] = "Scarlet Monastery" }
    local text, ns = necks(50, finder, instances)
    equal(text, table.concat({
        "Field Neck +40 Drop: Azshara",
        "Monastery Neck +30 Dungeon: Scarlet Monastery",
        "Hold Boss Neck +20 Dungeon: Blackmaw Hold - needs level 55 to enter",
        "Hold Quest Neck +10 Quest: Blackmaw Hold - needs level 55 to enter",
    }, "\n"))
    equal(ns.UpgradeList.list.rows[3].locked, true)
    local places = ns.Upgrades.Report().places
    equal(places["blackmaw hold"], 55)
    equal(places["scarlet monastery"], 28, "an instance of several wings opens with its first")
    equal(places["azshara"], nil, "a battleground's level is no door")
    equal((necks(49, finder, instances)), "Field Neck +40 Drop: Azshara\nMonastery Neck +30 Dungeon: Scarlet Monastery", "six levels off: not listed")
    equal((necks(55, finder, instances)), "Field Neck +40 Drop: Azshara\nMonastery Neck +30 Dungeon: Scarlet Monastery\nHold Boss Neck +20 Dungeon: Blackmaw Hold\nHold Quest Neck +10 Quest: Blackmaw Hold")
    equal((necks(30, finder, instances)), "Field Neck +40 Drop: Azshara\nMonastery Neck +30 Dungeon: Scarlet Monastery", "the Monastery opens with its first wing, at 28")
    equal((necks(26, finder, instances)), "Field Neck +40 Drop: Azshara\nMonastery Neck +30 Dungeon: Scarlet Monastery - needs level 28 to enter")
    -- the quest's own level where it is the higher of the two
    equal((necks(42, { [901] = { mapID = 2974, fullName = "Blackmaw Hold", minLevel = 40 } }, instances)),
        "Field Neck +40 Drop: Azshara\nMonastery Neck +30 Dungeon: Scarlet Monastery\nHold Boss Neck +20 Dungeon: Blackmaw Hold\nHold Quest Neck +10 Quest: Blackmaw Hold - needs level 45 for the quest")
    -- a finder that names no level, or none at all, or a client without the instance's name: nothing is held back
    local all = "Field Neck +40 Drop: Azshara\nMonastery Neck +30 Dungeon: Scarlet Monastery\nHold Boss Neck +20 Dungeon: Blackmaw Hold\nHold Quest Neck +10 Quest: Blackmaw Hold"
    local open0, ns0 = necks(50, { [901] = { mapID = 2974, fullName = "Blackmaw Hold", minLevel = 0, minLevelSuggestion = 57 } }, instances)
    equal(open0, all, "a suggested level is no door")
    equal(ns0.Upgrades.Report().places["blackmaw hold"], nil)
    equal((necks(50, nil, nil)), all)
    equal((necks(50, { [901] = { mapID = 2974, fullName = "Blackmaw Hold", minLevel = 55 } }, nil)),
        "Field Neck +40 Drop: Azshara\nMonastery Neck +30 Dungeon: Scarlet Monastery\nHold Boss Neck +20 Dungeon: Blackmaw Hold - needs level 55 to enter\n"
            .. "Hold Quest Neck +10 Quest: Blackmaw Hold - needs level 55 to enter", "the finder's own name of it will do")
    _G.C_LFGList = nil
    local ns2 = start({ level = 50 }, function(state)
        item(state, 1001, "Worn Neck", "INVTYPE_NECK", { [AP] = 10 })
        Mock.wear(2, 1001)
    end)
    _G.C_LFGList = nil
    equal(next(ns2.Upgrades.Report().places), nil, "a client without the finder")
    -- a finder that has nothing yet at login is asked again; one that answered is kept until the list is read anew
    local ns3, state3 = start({ level = 50 })
    equal(next(ns3.Upgrades.PlaceLevels()), nil)
    state3.finder = { [901] = { mapID = 2974, fullName = "Blackmaw Hold", minLevel = 55 } }
    equal(ns3.Upgrades.PlaceLevels()["blackmaw hold"], 55, "an empty answer is not kept")
    state3.finder = { [901] = { mapID = 2974, fullName = "Blackmaw Hold", minLevel = 50 } }
    equal(ns3.Upgrades.PlaceLevels()["blackmaw hold"], 55, "a full one is")
    ns3.Upgrades.Forget()
    equal(ns3.Upgrades.PlaceLevels()["blackmaw hold"], 50)
end)

-- Random enchantments (the user, 2026-12-20: "it is missing greens of the tiger / of agility / of shadow
-- power etc"; his pick: "Best suffix per item"): a suffix is a bonus id on the item's link
local SUFFIXES = { [12718] = "of the Eagle", [12721] = "of the Monkey", [12727] = "of the Tiger", [12733] = "of Power",
    [12798] = "of Twins", [12799] = "of Nothing" }
local function bandit(state)
    item(state, 1001, "Worn Boots", "INVTYPE_FEET", { [AP] = 10 })
    item(state, 2001, "Plain Boots", "INVTYPE_FEET", { [AP] = 25 })
    item(state, 3001, "Bandit Boots", "INVTYPE_FEET", { [AP] = 2 })
    item(state, 3101, "Bandit Boots of the Monkey", "INVTYPE_FEET", { [AP] = 30 })
    item(state, 3102, "Bandit Boots of the Eagle", "INVTYPE_FEET", {}) -- worth nothing to this role
    item(state, 3103, "Bandit Boots of Power", "INVTYPE_FEET", { [AP] = 22 })
    item(state, 3104, "Bandit Boots", "INVTYPE_FEET", { [AP] = 14 }) -- a client that leaves the suffix out of the name
    state.variants = { ["3001:12721"] = 3101, ["3001:12718"] = 3102, ["3001:12733"] = 3103, ["3001:12727"] = 3104 }
    Mock.wear(8, 1001)
end
local BANDIT_TREE = { [5655] = "12718,12721,12727,12733,12799,12798" } -- the last two: suffixes the game makes nothing of

scenario("a green of random enchantments is one row: the suffix worth most to you, the next ones on its tooltip", function()
    local ns, state = start(nil, bandit)
    gear(ns, { [8] = { entry(2001), entry(3001, { tree = 5655 }) } }, nil, nil, BANDIT_TREE, SUFFIXES)
    open()
    click(ns, "Feet")
    equal(table.concat(listed(ns), "\n"), "Bandit Boots of the Monkey +20 World drop\nPlain Boots +15 World drop")
    local row = ns.UpgradeList.list.rows[1]
    equal(row.bonus, 12721)
    equal(row.piece.link, "item:3001::::::::60::::1:12721", "the game is asked about the item with the suffix's bonus id on its link")
    local others = {}
    for _, other in ipairs(row.suffixes) do
        others[#others + 1] = other.name .. " " .. math.floor(other.gain + 0.5)
    end
    equal(table.concat(others, ", "), "of Power 12, of the Tiger 4, of Twins -8", "the three next best, with what they gain; of two alike the lower id")
    ns.UpgradeList.rows[1].scripts.OnEnter(ns.UpgradeList.rows[1])
    local lines = table.concat(_G.GameTooltip.lines, "\n")
    check(lines:find("Other suffixes: of Power +12, of the Tiger +4, of Twins -8", 1, true), lines)
    equal(_G.GameTooltip.link, "item:3001::::::::60::::1:12721")
    equal(ns.Upgrades.Report().last.rows[1].bonus, 12721)
    local report = ns.Upgrades.Report()
    equal(report.suffixes, 6, "the report says how many suffixes were read")
    equal(report.suffixNone, 0)
    equal(report.suffixSample.link, "item:3001::::::::60::::1:12718", "and what the game made of the first")
    equal(report.suffixSample.name, "Bandit Boots of the Eagle")
    equal(report.suffixSample.plain, "Bandit Boots")
    equal(report.suffixSample.adds, 1, "it changed one number of the plain piece")
    equal(ns.UpgradeList.list.rows[2].bonus, nil)
    equal(ns.UpgradeList.list.rows[2].suffixes, nil)
    -- below the pick: its best suffix all the same
    state.items[1001].stats = { [AP] = 40 }
    ns.Pool.Forget()
    ns:Fire("GEAR_CHANGED")
    Mock.frame()
    ns.cdb.upgradeLower = true
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    check(table.concat(listed(ns), "\n"):find("Bandit Boots of the Monkey -10 World drop", 1, true), table.concat(listed(ns), "\n"))
    equal(#Mock.violations, 0)
end)

scenario("a suffix the game leaves out of the name is named from the list; a green you hold one of is still listed with its other suffixes", function()
    local ns, state = start(nil, function(state)
        bandit(state)
        state.items[3101].stats = { [AP] = 12 } -- the Monkey is no longer the best: the nameless Tiger is
        state.items[3103].stats = { [AP] = 13 }
    end)
    gear(ns, { [8] = { entry(3001, { tree = 5655 }) } }, nil, nil, BANDIT_TREE, SUFFIXES)
    open()
    click(ns, "Feet")
    equal(table.concat(listed(ns), "\n"), "Bandit Boots of the Tiger +4 World drop")
    equal(ns.UpgradeList.list.rows[1].suffixes[1].name, "of Power")
    local reads = ns.Items.stats.read
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    equal(ns.Items.stats.read, reads, "a suffix is read once")
    ns.Upgrades.Forget()
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    equal(ns.Items.stats.read, reads + 6, "and anew when the list is")
    ns.Pool.Forget() -- the plain piece is read anew (its tooltip filled in, say): so are its suffixes
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    check(ns.Items.stats.read >= reads + 13, "the plain piece and its six suffixes: " .. (ns.Items.stats.read - reads))
    -- the Tiger in your bags: the green is not left out for that - its next suffix is what you could get
    equal(table.concat(ns.Items.Bonuses("|cff1eff00|Hitem:3001::::::::60:1489::1:2:12727:777:1:28:5248:::::|h[Bandit Boots]|h|r"), " "), "12727 777")
    equal(#ns.Items.Bonuses("|cff1eff00|Hitem:3001::::::::60:::::|h[Bandit Boots]|h|r"), 0)
    equal(#ns.Items.Bonuses(nil), 0)
    state.bags[0] = { { link = "|cff1eff00|Hitem:3001::::::::60::::1:12727:|h[Bandit Boots]|h|r", bound = true } }
    state.bagSize[0] = 1
    ns.Pool.Forget()
    ns:Fire("GEAR_CHANGED")
    Mock.frame()
    ns.cdb.upgradeLower = true
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    local text = table.concat(listed(ns), "\n")
    equal(rowOf(ns, "Feet").pick.piece.id, 3001, "the Tiger you carry is the pick now")
    check(text:find("Bandit Boots of Power -1 World drop", 1, true), text)
    check(not text:find("of the Tiger", 1, true), "the suffix you hold is not offered again: " .. text)
end)

scenario("a green's suffix that is worth nothing to you is not named among the others", function()
    local ns = start(nil, function(state)
        bandit(state)
        state.items[3101].name = "Monkey's Bandit Boots" -- the game's own name of it stands, whatever its form
    end)
    gear(ns, { [8] = { entry(3001, { tree = 5655 }) } }, nil, nil, { [5655] = "12718,12721" }, SUFFIXES)
    open()
    click(ns, "Feet")
    equal(table.concat(listed(ns), "\n"), "Monkey's Bandit Boots +20 World drop")
    equal(#ns.UpgradeList.list.rows[1].suffixes, 0)
    ns.UpgradeList.rows[1].scripts.OnEnter(ns.UpgradeList.rows[1])
    check(not table.concat(_G.GameTooltip.lines, "\n"):find("Other suffixes", 1, true), "no line for none")
end)

scenario("a green's suffixes are weighed with the enchant of the piece to beat, like any bare piece", function()
    local ns = start(nil, function(state)
        state.enchants[77] = "+7 Strength"
        item(state, 1001, "Old Gloves", "INVTYPE_HAND", { [STR] = 10 })
        item(state, 3001, "Green Gloves", "INVTYPE_HAND", { [STR] = 1 })
        item(state, 3101, "Green Gloves of Strength", "INVTYPE_HAND", { [STR] = 12 })
        state.variants = { ["3001:12732"] = 3101 }
        Mock.wear(10, 1001, 77)
    end)
    gear(ns, { [10] = { entry(3001, { tree = 5655 }) } }, nil, nil, { [5655] = "12732" }, { [12732] = "of Strength" })
    open()
    click(ns, "Hands")
    equal(table.concat(listed(ns), "\n"), "Green Gloves of Strength +4 World drop", "12 Strength bare against 10 + 7: 2 more with the enchant on it")
    equal(ns.UpgradeList.list.rows[1].carried, "+7 Strength")
end)

scenario("with a two-hander picked, a green off hand stands beside a one-hander with its best suffix", function()
    local function hands(prepare, tree)
        local ns, state = start({ level = 50 }, function(state)
            item(state, 1001, "Great Maul", "INVTYPE_2HWEAPON", { [AP] = 50 })
            item(state, 2001, "New Sword", "INVTYPE_WEAPONMAINHAND", { [AP] = 38 })
            item(state, 3001, "Green Orb", "INVTYPE_HOLDABLE", { [AP] = 1 })
            item(state, 3101, "Green Orb of Power", "INVTYPE_HOLDABLE", { [AP] = 20 })
            item(state, 3102, "Green Orb of the Eagle", "INVTYPE_HOLDABLE", { [AP] = 5 })
            state.variants = { ["3001:12733"] = 3101, ["3001:12718"] = 3102 }
            Mock.wear(16, 1001)
            if prepare then
                prepare(state)
            end
        end)
        gear(ns, { [21] = { entry(2001, { class = 2 }) }, [23] = { entry(3001, { tree = 5655 }) } }, nil, nil,
            { [5655] = tree or "12718,12733" }, SUFFIXES)
        ladder(ns)
        open()
        click(ns, "Main hand")
        return ns, state
    end
    local ns = hands()
    equal(table.concat(listed(ns), "\n"), "New Sword +8 World drop - with Green Orb of Power (not yours)\nGreat Maul pick The set's pick: on you")
    -- the Eagle one in your bags: the orb is still looked at for the suffix you do not hold
    ns = hands(function(state)
        state.bags[0] = { { link = "|cff1eff00|Hitem:3001::::::::50::::1:12718:|h[Green Orb of the Eagle]|h|r", bound = true } }
        state.bagSize[0] = 1
    end)
    equal(listed(ns)[1], "New Sword +8 World drop - with Green Orb of Power (not yours)")
    -- more suffixes than one moment reads: the orb is waited for, not taken as the bare piece it is
    local timers, many = {}, {}
    for bonus = 1, 130 do
        many[bonus] = 20000 + bonus
    end
    many[131] = 12733
    _G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    local state
    ns, state = hands(nil, table.concat(many, ","))
    check(table.concat(listed(ns), "\n"):find("New Sword -12 World drop", 1, true), "nothing beside it yet: " .. table.concat(listed(ns), " / "))
    check(ns.UpgradeList.list.waiting >= 1, "the orb's suffixes are waited for")
    state.now = (state.now or 0) + 0.05
    for _, timer in ipairs(timers) do
        if timer.delay == ns.Upgrades.SUFFIX_WAIT then
            timer.fn()
        end
    end
    Mock.frame()
    equal(listed(ns)[1], "New Sword +8 World drop - with Green Orb of Power (not yours)")
    _G.C_Timer = nil
end)

scenario("a green whose tree the list does not know, or whose suffixes the game makes nothing of, is listed as it is", function()
    local ns = start(nil, bandit)
    gear(ns, { [8] = { entry(3001, { tree = 5655 }) } }, nil, nil, {}, SUFFIXES)
    open()
    click(ns, "Feet")
    equal(table.concat(listed(ns), "\n"), "", "worth less than the pick, as the bare piece it is")
    equal(ns.UpgradeList.list.looked, 1)
    equal(ns.Upgrades.Suffixes({ tree = 5655 }), nil)
    equal(ns.Upgrades.Suffixes({ tree = 0 }), nil)
    gear(ns, { [8] = { entry(3001, { tree = 5655 }) } }, nil, nil, { [5655] = "12718,x,12721" }, SUFFIXES)
    equal(table.concat(ns.Upgrades.Suffixes({ tree = 5655 }), " "), "12718 12721")
    equal(ns.Upgrades.SuffixLink(3001, 12721, 37), "item:3001::::::::37::::1:12721")
end)

scenario("the suffixes of many greens are read a share at a time, a frame apart", function()
    local timers = {}
    local ns, state = start(nil, bandit)
    _G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    local many, tree = {}, {}
    for index = 1, 4 do
        item(state, 4000 + index, "Green " .. index, "INVTYPE_FEET", { [AP] = 10 + index })
        many[index] = entry(4000 + index, { tree = 7000, level = 50 - index })
    end
    for bonus = 1, 50 do
        tree[bonus] = 20000 + bonus
    end
    gear(ns, { [8] = many }, nil, nil, { [7000] = table.concat(tree, ",") }, {})
    equal(ns.Upgrades.SUFFIXES_PER_PASS, 120)
    open()
    click(ns, "Feet")
    equal(table.concat(listed(ns), "\n"), "Green 2 +2 World drop\nGreen 1 +1 World drop", "two greens' fifty suffixes each are read; the third stops at twenty")
    equal(ns.UpgradeList.list.waiting, 2)
    local mine = {}
    for _, timer in ipairs(timers) do
        if timer.delay == ns.Upgrades.SUFFIX_WAIT then
            mine[#mine + 1] = timer
        end
    end
    equal(#mine, 1, "one timer for what is left")
    state.now = (state.now or 0) + 0.05
    mine[1].fn()
    Mock.frame()
    equal(table.concat(listed(ns), "\n"), "Green 4 +4 World drop\nGreen 3 +3 World drop\nGreen 2 +2 World drop\nGreen 1 +1 World drop")
    equal(ns.UpgradeList.list.waiting, 0)
    equal(#Mock.violations, 0)
    _G.C_Timer = nil
end)

scenario("the five levels stop at the highest level there is", function()
    local function helms(level, highest)
        local ns = start({ level = level }, function(state)
            item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 10 })
            item(state, 2001, "Helm At 60", "INVTYPE_HEAD", { [AP] = 20 }, { minLevel = 60 })
            item(state, 2002, "Helm At 61", "INVTYPE_HEAD", { [AP] = 30 }, { minLevel = 61 })
            Mock.wear(1, 1001)
        end)
        _G.GetMaxPlayerLevel = highest and function() return highest end or nil
        gear(ns, { [1] = { entry(2001, { need = 60 }), entry(2002, { need = 61 }) } })
        open()
        click(ns, "Head")
        return table.concat(listed(ns), "\n")
    end
    equal(helms(58, 60), "Helm At 60 +10 World drop - needs level 60")
    equal(helms(58, nil), "Helm At 60 +10 World drop - needs level 60", "a client that does not say: 60")
    equal(helms(58, 70), "Helm At 61 +20 World drop - needs level 61\nHelm At 60 +10 World drop - needs level 60")
    equal(helms(60, 60), "Helm At 60 +10 World drop")
end)

scenario("a piece whose effect the client had not loaded when it was read is looked at again, and the list fills in", function()
    local timers = {}
    local ns, state = start(nil, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 10 })
        item(state, 2001, "Helm of Late Words", "INVTYPE_HEAD", {}, { lines = {} })
        item(state, 2002, "Plain Helm", "INVTYPE_HEAD", { [AP] = 20 })
        item(state, 2003, "Helm of Slow Words", "INVTYPE_HEAD", {}, { lines = { "Equip:" } })
        Mock.wear(1, 1001)
    end)
    _G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    gear(ns, { [1] = { entry(2001), entry(2002), entry(2003) } })
    open()
    equal(#timers, 0, "what is on you is read whole: nothing to look at again")
    click(ns, "Head")
    equal(table.concat(listed(ns), "\n"), "Plain Helm +10 World drop", "the first helm's tooltip has no line yet")
    equal(#timers, 1, "one timer for the three pieces")
    equal(timers[1].delay, 1.5)
    timers[1].fn()
    equal(#timers, 2, "nothing new: it looks again later")
    equal(ns.Pool.stats.filledIn, 0)
    state.items[2001].lines = { "Equip: +40 Attack Power." }
    state.items[2003].lines = { "Equip: +50 Attack Power." } -- a line that was there, and empty
    local reads = state.tooltipReads
    timers[2].fn()
    Mock.frame()
    equal(table.concat(listed(ns), "\n"), "Helm of Slow Words +40 World drop\nHelm of Late Words +30 World drop\nPlain Helm +10 World drop")
    equal(ns.Pool.stats.filledIn, 2)
    check(state.tooltipReads > reads)
    -- four looks without a change, and a piece is left alone
    for index = 3, 12 do
        if timers[index] then
            timers[index].fn()
        end
    end
    equal(#timers, 6, "the plain helm had four looks, the filled-in ones four more of their own")
    equal(ns.Pool.stats.filledIn, 2)
    equal(#Mock.violations, 0)
    _G.C_Timer = nil
end)

------------------------------------------------------------------------
-- A slot the number cannot weigh: every option
------------------------------------------------------------------------
local ODD = "Equip: Does something nobody can price."

scenario("a slot the number cannot weigh - a shaman's totem - lists every option, the highest item level first", function()
    local function totems(wear, hide)
        local ns = start(nil, function(state)
            item(state, 1001, "My Totem", "INVTYPE_RELIC", {}, { subclassID = 9, level = 65, lines = { ODD } })
            item(state, 1002, "Spare Totem", "INVTYPE_RELIC", {}, { subclassID = 9, level = 30, lines = { ODD } })
            item(state, 2001, "Totem of Rage", "INVTYPE_RELIC", {}, { subclassID = 9, lines = { ODD } })
            item(state, 2002, "Totem of the Storm", "INVTYPE_RELIC", {}, { subclassID = 9, lines = { ODD } })
            item(state, 2003, "Low Totem", "INVTYPE_RELIC", {}, { subclassID = 9, lines = { ODD } })
            item(state, 2004, "Libram", "INVTYPE_RELIC", {}, { subclassID = 7, lines = { ODD } })
            item(state, 2005, "Blank Totem", "INVTYPE_RELIC", {}, { subclassID = 9 }) -- its words did not load
            item(state, 2006, "Blank Helm", "INVTYPE_HEAD", {})
            if wear then
                Mock.wear(18, 1001)
                Mock.carry(0, 1, 1002)
            end
        end)
        gear(ns, { [28] = {
            entry(2001, { sub = 9, level = 65, kind = "v", name = 1 }), entry(2002, { sub = 9, level = 62, kind = "d", name = 2 }),
            entry(2003, { sub = 9, level = 25, kind = "c", name = 3 }), entry(2004, { sub = 7, level = 65 }),
            entry(2005, { sub = 9, level = 22 }),
        }, [1] = { entry(2006) } }, { "Pix Xizzix", "Isalien", "Enchanting" })
        if not hide then
            ns.cdb.upgradeLower = nil
        end
        open()
        click(ns, "Ranged")
        return ns
    end
    local all = table.concat({
        "My Totem pick The set's pick: on you",
        "Totem of Rage ? Vendor: Pix Xizzix",
        "Totem of the Storm ? Dungeon: Isalien",
        "Spare Totem ? Yours: in your bags",
        "Low Totem ? Crafted: Enchanting",
        "Blank Totem ? World drop",
    }, "\n")
    local ns = totems(true)
    equal(table.concat(listed(ns), "\n"), all, "no libram; item level 25 too, forty under the pick; a totem is listed whatever was read off it")
    equal(ns.Upgrades.Status(ns.UpgradeList.list, "damage per second"),
        "The number cannot weigh this slot: every option is listed (5), the highest item level first.")
    check(ns.UpgradeList.RowText(ns.UpgradeList.list.rows[2]):find("^|cff1eff00"), "nothing locked: the name keeps its colour")
    local widget = ns.UpgradeList.rows[2]
    widget:GetScript("OnEnter")(widget)
    check(table.concat(_G.GameTooltip.lines, "\n"):find("Not in the number: " .. ODD, 1, true), "the tooltip names the effect")
    check(not table.concat(_G.GameTooltip.lines, "\n"):find("Worth here", 1, true))
    -- hiding the downgrades does not hide them: they are all there is
    ns = totems(true, true)
    equal(table.concat(listed(ns), "\n"), all)
    -- nothing worn there
    ns = totems(false)
    equal(table.concat(listed(ns), "\n"),
        "Totem of Rage ? Vendor: Pix Xizzix\nTotem of the Storm ? Dungeon: Isalien\nLow Totem ? Crafted: Enchanting\nBlank Totem ? World drop")
    click(ns, "Head")
    equal(#listed(ns), 0, "any other piece that does nothing is no option")
    click(ns, "Ranged")
    -- the sources ticked narrow them
    fromOnly(ns, "Dungeons")
    equal(table.concat(listed(ns), "\n"), "Totem of the Storm ? Dungeon: Isalien")
end)

scenario("where the pick is weighed, pieces the number cannot weigh follow the downgrades, thirty at most, and hide with them", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Plain Charm", "INVTYPE_TRINKET", { [STR] = 20 })
        item(state, 1002, "Other Charm", "INVTYPE_TRINKET", { [STR] = 30 })
        item(state, 1003, "Odd Charm of Mine", "INVTYPE_TRINKET", {}, { lines = { ODD }, level = 90 })
        item(state, 1004, "Old Odd Charm of Mine", "INVTYPE_TRINKET", {}, { lines = { ODD }, level = 40 })
        item(state, 2001, "Weak Charm", "INVTYPE_TRINKET", { [STR] = 10 }, { lines = { ODD } })
        item(state, 2002, "Far Charm", "INVTYPE_TRINKET", {}, { lines = { ODD } })
        for index = 1, 32 do
            item(state, 3000 + index, "Odd Charm " .. index, "INVTYPE_TRINKET", {}, { lines = { ODD } })
        end
        Mock.wear(13, 1001)
        Mock.wear(14, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
    end)
    local entries = { entry(2001), entry(2002, { level = 20 }) }
    for index = 1, 32 do
        entries[#entries + 1] = entry(3000 + index, { level = 80 - index })
    end
    gear(ns, { [12] = entries })
    ns.cdb.upgradeLower = nil
    open()
    click(ns, "Trinket 1")
    local rows = listed(ns)
    equal(#rows, 34)
    equal(rows[34], "Old Odd Charm of Mine ? Yours: in your bags", "nor is it cut for being low")
    equal(rows[1], "Plain Charm pick The set's pick: on you")
    equal(rows[2], "Weak Charm -20 World drop", "worth something: a downgrade with its number, whatever else it does")
    equal(rows[3], "Odd Charm of Mine ? Yours: in your bags", "your own does not count towards the thirty")
    equal(rows[4], "Odd Charm 1 ? World drop")
    equal(rows[33], "Odd Charm 30 ? World drop")
    equal(ns.Upgrades.Status(ns.UpgradeList.list),
        "Nothing listed beats what the set picks here. Below the pick: 1 downgrade. Not weighed: 32 with an effect the number leaves out (2 more of a lower item level). Looked at item level 35 and up.")
    _G.LoadoutLabForeverUpgradesLower:Click()
    equal(#listed(ns), 0)
end)

scenario("with the downgrades hidden, a slot whose pick is worth nothing shows what cannot be weighed and no more", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Blank Helm", "INVTYPE_HEAD", {})
        item(state, 1002, "Helm For Sale", "INVTYPE_HEAD", { [STR] = 30 }, { bind = 2 })
        item(state, 1003, "Blank Legs", "INVTYPE_LEGS", {})
        item(state, 2001, "Odd Helm", "INVTYPE_HEAD", {}, { lines = { ODD } })
        item(state, 2002, "Blank Leggings", "INVTYPE_LEGS", {})
        Mock.wear(1, 1001)
        Mock.wear(7, 1003)
        Mock.carry(0, 1, 1002, { bound = false })
    end)
    gear(ns, { [1] = { entry(2001) }, [7] = { entry(2002) } })
    open()
    click(ns, "Head")
    equal(table.concat(listed(ns), "\n"), "Blank Helm pick The set's pick: on you\nOdd Helm ? World drop",
        "your unbound helm is a row of the ladder, and that is hidden")
    click(ns, "Legs")
    equal(#listed(ns), 0, "nothing to choose from: no mark either")
    equal(ns.Upgrades.Status(ns.UpgradeList.list), "Nothing listed beats what the set picks here.")
end)

scenario("the week's PvP rank limit: no limit, an unreadable one and a client without it leave every piece in the list", function()
    local ns = start()
    local ranked = { kind = "p", name = 1 }
    ns.GearData = { pieces = 1, names = { "Rank 14, 12,000 Honor" }, zones = {}, slots = {} }
    _G.C_MajorFactions = nil
    equal(ns.Upgrades.RankCap(), nil, "a client without the call")
    equal(ns.Upgrades.RankLocked(ranked), nil)
    _G.C_MajorFactions = { GetMajorFactionProgressionInfo = function() return nil end }
    equal(ns.Upgrades.RankCap(), nil, "not told yet")
    _G.C_MajorFactions = { GetMajorFactionProgressionInfo = function() return 7 end }
    equal(ns.Upgrades.RankCap(), nil, "something else than a table")
    _G.C_MajorFactions = { GetMajorFactionProgressionInfo = function() error("no") end }
    equal(ns.Upgrades.RankCap(), nil, "an error")
    _G.C_MajorFactions = { GetMajorFactionProgressionInfo = function() return Mock.secret() end }
    equal(ns.Upgrades.RankCap(), nil, "a secret")
    season(Mock.secret(), Mock.secret())
    equal(ns.Upgrades.RankCap(), nil, "a secret inside")
    season(0, 3)
    equal(ns.Upgrades.RankCap(), nil, "0 is the game's word for no limit")
    season(13, Mock.secret())
    equal(ns.Upgrades.RankCap(), 13)
    equal(ns.Upgrades.RankLocked(ranked), 14)
    equal(ns.Upgrades.RankLocked(nil), nil)
    equal(ns.Upgrades.Report().rankCap, 13)
end)

scenario("a piece whose quest or recipe needs a raid that is not open is left out, though it names another place", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "Scepter Helm", "INVTYPE_HEAD", { [STR] = 60 })
        item(state, 2002, "Desert Helm", "INVTYPE_HEAD", { [STR] = 50 })
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = { entry(2001, { kind = "q", zone = 1377 }), entry(2002, { kind = "q", zone = 1377 }) } },
        nil, { [1377] = "Silithus", [3428] = "Ahn'Qiraj" })
    equal(ns.Upgrades.Closed({ id = 2001, zone = 1377 }), nil, "a list without the table")
    ns.GearData.behind = { [3428] = "2000,2001,20021" }
    ns.Upgrades.Forget()
    open()
    click(ns, "Head")
    equal(#listed(ns), 1)
    equal(listed(ns)[1], "Desert Helm +80 Quest: Silithus")
    equal(ns.UpgradeList.list.closed, 1)
    equal(ns.Upgrades.Closed({ id = 2001, zone = 1377 }), "Ahn'Qiraj")
    -- the raid opens: one line less, and the piece is there
    ns.Upgrades.CLOSED[3428] = nil
    ns.UpgradeList.Draw()
    equal(#listed(ns), 2)
end)

scenario("the shipped list leaves out what waits behind a closed raid, and pieces Forever replaced or never had", function()
    local holder = {}
    local chunk = assert(loadfile("Data/Gear.lua", "t", {}))
    chunk("LoadoutLabForever", holder)
    local ns = start()
    ns.GearData = holder.GearData
    ns.Upgrades.Forget()
    local byId = {}
    for invType in pairs(holder.GearData.slots) do
        for _, piece in ipairs(ns.Upgrades.Entries(invType)) do
            byId[piece.id] = piece
        end
    end
    local function closed(id, name, place)
        equal(ns.Upgrades.Closed(byId[id] or error("no piece " .. name)), place, name)
    end
    closed(21523, "Fang of Korialstrasz", "Ahn'Qiraj")
    closed(21205, "Signet Ring of the Bronze Dragonflight", "Ahn'Qiraj")
    closed(19019, "Thunderfury", "Molten Core")
    closed(19384, "Master Dragonslayer's Ring", "Blackwing Lair")
    closed(22589, "Atiesh", "Naxxramas")
    closed(22657, "Amulet of the Dawn", "Naxxramas")
    closed(19682, "Bloodvine Vest", "Zul'Gurub")
    closed(22652, "Glacial Vest, a craft and a quest", "Naxxramas")
    closed(18282, "Core Marksman Rifle", "Molten Core")
    closed(18348, "Quel'Serrar", nil)
    closed(18404, "Onyxia Tooth Pendant", nil)
    closed(18203, "Eskhandar's Right Claw", nil)
    equal(byId[22097], nil, "the old Coif of The Five Thunders")
    check(byId[227002] ~= nil, "Forever's own")
    equal(byId[240027], nil, "Inquisition Helmet: Season of Discovery")
    -- every id behind a raid is a piece of the list, and every raid is one of the closed ones
    local count = 0
    for zone, ids in pairs(holder.GearData.behind) do
        check(ns.Upgrades.CLOSED[zone], "not a closed raid: " .. zone)
        check(holder.GearData.zones[zone], "no name: " .. zone)
        for id in ids:gmatch("%d+") do
            count = count + 1
            check(byId[tonumber(id)], "not in the list: " .. id)
        end
    end
    check(count > 90, "behind a raid: " .. count)
    -- the pieces Wowhead names no source for and the game has (tools/extra_sources.json)
    local function from(id, what, tag, words, classes)
        local piece = byId[id] or error("no piece " .. what)
        local gotTag, gotWords = ns.Upgrades.Source(piece)
        equal(gotTag .. ": " .. gotWords, tag .. ": " .. words, what)
        equal(piece.classes, classes, what .. ": whose")
        equal(ns.Upgrades.Closed(piece), nil, what .. ": its raid is open")
    end
    from(280950, "Spiritcaller Breastplate", "Raid", "The Wild King (Tier 1 token: Heart of Flesh, Heart of Stone), Hyjal Summit", 64)
    from(280455, "Manaflare Crown", "Raid", "Onyxia (Tier 1 token: The Eyes of the Spire), Onyxia's Lair", 128)
    from(278224, "Yjn'raathma, Sword of the Still Wind", "Raid", "Tracker Stillwind, Hyjal Summit", 0)
    from(278441, "Dreamless Sky Epaulets: two addons, two bosses", "Raid", "Hyjal Summit", 0)
    from(275981, "Warden's Signet of Ferocity", "Vendor", "The Watchers - Exalted", 0)
    equal(byId[278224].boss, true)
    equal(byId[278441].boss, false)
    equal(byId[266153], nil, "Taldramir: a legendary whose chain nobody has to its end")
    -- item levels are the game's, where its table has the piece; what it took out is not listed
    equal(byId[278537].level, 70, "Great-Horn Gauntlets: 65 on Wowhead's page")
    equal(byId[278539].level, 68, "Astral Veil")
    equal(byId[22395].level, 57, "Totem of Rage: as it was")
    equal(byId[271923], nil, "Expeditionary's Cape: taken out by a hotfix")
    equal(byId[272078], nil, "Darkspear Raider's Cloak")
    -- the ranks are read from the shipped words
    season(11)
    equal(ns.Upgrades.RankLocked(byId[272452]), 14, "Premier High Warlord's Blade")
    equal(ns.Upgrades.RankLocked(byId[272543]), 13, "Premier Warlord's Linked Helm")
    equal(ns.Upgrades.RankLocked(byId[272541]), nil, "rank 8")
    equal(ns.Upgrades.RankLocked(byId[272647]), nil, "no rank at all")
end)

scenario("the shipped list of gear reads whole: every entry has its fields and a known kind", function()
    local holder = {}
    local chunk = loadfile("Data/Gear.lua", "t", {})
    check(chunk ~= nil, "Data/Gear.lua loads")
    chunk("LoadoutLabForever", holder)
    local data = holder.GearData
    check(type(data) == "table" and data.pieces > 500, "it holds pieces")
    local ns = start()
    ns.GearData = data
    ns.Upgrades.Forget()
    local total, rolled = 0, 0
    for invType, text in pairs(data.slots) do
        local wanted = select(2, string.gsub(text, ";", ";")) + 1
        local entries = ns.Upgrades.Entries(invType)
        equal(#entries, wanted, "inventory type " .. invType)
        total = total + #entries
        for _, piece in ipairs(entries) do
            if not ns.Upgrades.KINDS[piece.kind] then
                error("kind " .. tostring(piece.kind) .. " of item " .. piece.id)
            end
            if piece.name > #data.names then
                error("name " .. piece.name .. " of item " .. piece.id)
            end
            if piece.tree > 0 then
                rolled = rolled + 1
                local suffixes = ns.Upgrades.Suffixes(piece)
                if not suffixes or #suffixes == 0 then
                    error("tree " .. piece.tree .. " of item " .. piece.id)
                end
                for _, bonus in ipairs(suffixes) do
                    if type(data.suffixes[bonus]) ~= "string" then
                        error("suffix " .. bonus .. " of tree " .. piece.tree)
                    end
                end
            end
        end
    end
    equal(total, data.pieces)
    check(rolled > 1000, "the greens of random enchantments are in it: " .. rolled)
    equal(ns.Upgrades.stats.unread, nil)
end)

------------------------------------------------------------------------
-- The model: damage and healing a second
------------------------------------------------------------------------
local function modelState(more)
    local state = {
        level = 60, ap = 1400, crit = 20, hit = 9, haste = 0,
        main = { dps = 50, speed = 3, extra = 0, mod = 1 },
        rap = 0, rangedCrit = 0, rangedHit = 0, rangedHaste = 0,
        spellPower = { holy = 200, fire = 200, nature = 200, frost = 200, shadow = 200, arcane = 200 },
        healing = 500, spellCrit = 10, spellHit = 0, spellHasteMore = 0, manaMax = 0, mp5Casting = 0,
    }
    for key, value in pairs(more or {}) do
        state[key] = value
    end
    return state
end

local STORMSTRIKE = { name = "Stormstrike", kind = "damage", school = "physical", weapon = 1.5, flat = 0, over = 0, cast = 0, cooldown = 10, cost = 0 }
local EARTH_SHOCK = { name = "Earth Shock", kind = "damage", school = "nature", flat = 500, over = 0, cast = 0, cooldown = 6, cost = 100, power = "mana" }
local BOLT = { name = "Lightning Bolt", kind = "damage", school = "nature", flat = 400, over = 0, cast = 2.5, cooldown = 0, cost = 0 }

local function partOf(result, name)
    for _, part in ipairs(result.parts) do
        if part.name == name then
            return part
        end
    end
end

scenario("a boss lets a swing, a strike and a shot land by the client's own table: 9% miss, 19% more with two weapons", function()
    local ns = start()
    local tables = ns.Model.Tables(modelState({ hit = 0 }))
    near(tables.white, 0.925, "1 - 9% miss - 6.5% dodge - 40% glancing at 70% + 20% crit")
    near(tables.yellow, 1.045, "a strike does not glance")
    near(ns.Model.Tables(modelState({ hit = 0, off = { dps = 30, speed = 2, extra = 0, mod = 1 } })).white, 0.735, "a second weapon: 19% more miss")
    tables = ns.Model.Tables(modelState())
    near(tables.white, 1.015, "9% hit: no swing misses")
    near(tables.yellow, 1.135)
    near(ns.Model.Tables(modelState({ hit = 30 })).white, 1.015, "hit over the cap adds nothing")
    near(ns.Model.Tables(modelState({ hit = 0, crit = 60 })).white, 1.17, "crit past what the table has room for is lost: 44.5% of 60%")
    near(ns.Model.Tables(modelState({ rangedHit = 4, rangedCrit = 10 })).shot, 1.05, "a shot: 5% miss left, 10% crit")
end)

scenario("white damage a second is the swing over its speed, the boss's table and armor counted", function()
    local ns = start()
    local result = ns.Model.Dps("melee", modelState(), {})
    near(result.total, 106.575, "(50 + 1400 / 14) x 3 a swing, x 1.015, every 3 sec, 30% stopped by armor")
    equal(result.parts[1].name, "Swings")
    near(ns.Model.Dps("melee", modelState({ haste = 10 }), {}).total, 106.575 * 1.1, "10% haste: 10% more swings")
    equal(ns.Model.Dps("tank", modelState(), {}), nil, "no model for a tank")
    -- an off hand swings for half
    local dual = ns.Model.Dps("melee", modelState({ hit = 28, off = { dps = 50, speed = 2, extra = 0, mod = 1 } }), {})
    near(partOf(dual, "Off-hand swings").amount, (50 + 100) * 2 * 0.5 * 1.015 / 2 * 0.7)
end)

scenario("a strike off the weapon is used every cooldown, and Windfury and Flurry ride on the hits", function()
    local ns = start()
    local result = ns.Model.Dps("melee", modelState(), { STORMSTRIKE })
    local strike = partOf(result, "Stormstrike")
    near(strike.each, 536.2875, "150% of a 450 swing, x 1.135, x 0.7")
    near(strike.uses, 0.1, "every 10 sec")
    near(result.total, 106.575 + 53.62875)

    local windy = ns.Model.Dps("melee", modelState({ procs = { windfury = { chance = 20, attacks = 2, ap = 333 } } }), { STORMSTRIKE })
    near(partOf(windy, "Windfury").amount, 0.2 * (0.935 / 3 + 0.1 * 0.935) * 2 * (50 + 1733 / 14) * 3 * 1.015 * 0.7,
        "20% of the hits that land (swings and strikes): two attacks with 333 more attack power")
    near(windy.total, result.total + partOf(windy, "Windfury").amount)

    local fast = ns.Model.Dps("melee", modelState({ procs = { flurry = { haste = 30, swings = 3 } } }), {})
    near(fast.total, 106.575 * (1 + 0.3 * (1 - 0.8 ^ 3)), "30% faster while one of the last three swings was a crit")
end)

scenario("a spell adds spell power by its cast time, crits for half more, misses a boss 17 times in a hundred - and mana paces it", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1 -- the half of a fight that mana paces, alone
    local value = (500 + 1.5 / 3.5 * 200) * 1.05 * 0.83
    near(ns.Model.Value(modelState(), EARTH_SHOCK, ns.Model.Tables(modelState())), value)
    equal(partOf(ns.Model.Dps("melee", modelState(), { EARTH_SHOCK }), "Earth Shock"), nil, "no mana: no shock")
    local thin = ns.Model.Dps("melee", modelState({ manaMax = 1800 }), { EARTH_SHOCK })
    near(partOf(thin, "Earth Shock").uses, 0.1, "1800 mana over a three-minute fight pays for one every 10 sec")
    local rich = ns.Model.Dps("melee", modelState({ manaMax = 18000 }), { EARTH_SHOCK })
    near(partOf(rich, "Earth Shock").uses, 1 / 6, "mana to spare: every cooldown")
    near(rich.total, 106.575 + value / 6)
    near(partOf(ns.Model.Dps("melee", modelState({ manaMax = 900, mp5Casting = 25 }), { EARTH_SHOCK }), "Earth Shock").uses, 0.1,
        "what comes back while casting pays too: 5 a second from the bar, 5 from regen")
    near(ns.Model.Value(modelState({ spellHit = 30 }), EARTH_SHOCK, ns.Model.Tables(modelState())), (500 + 1.5 / 3.5 * 200) * 1.05 * 0.99,
        "one spell in a hundred always misses")
end)

scenario("short of mana, it goes where it does the most a point: a strike before a shock, its Windfury counted", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    local function strike(weapon)
        return { name = "Stormstrike", kind = "damage", school = "physical", weapon = weapon, flat = 0, over = 0, cast = 0, cooldown = 8,
            cost = 122, power = "mana" }
    end
    local shock = { name = "Earth Shock", kind = "damage", school = "nature", flat = 632.5, over = 0, cast = 0, cooldown = 6, cost = 248,
        power = "mana", group = "shock" }
    -- 3600 mana over three minutes: 20 a second, where the two on cooldown would take 56.6
    local every = math.ceil(180 / 8) / 180 -- at once, then each time it is back: 23 times in three minutes
    local left = (20 - 122 * every) / 248
    -- a strike lands 357 for 122 mana, the shock 626 for 248: the strike every cooldown, the shock with what is left
    local result = ns.Model.Dps("melee", modelState({ manaMax = 3600 }), { strike(1), shock })
    near(partOf(result, "Stormstrike").uses, every)
    near(partOf(result, "Earth Shock").uses, left)
    local shockFirst = 106.575 + 20 / 248 * 625.9029 -- the plan that shocks first: less
    check(result.total > shockFirst + 5, "more than shocking first: " .. result.total .. " against " .. shockFirst)
    -- half the strike: now the shock does more a point of mana, and takes all of it
    local weak = ns.Model.Dps("melee", modelState({ manaMax = 3600 }), { strike(0.5), shock })
    near(partOf(weak, "Earth Shock").uses, 20 / 248)
    equal(partOf(weak, "Stormstrike"), nil)
    -- with Windfury a strike is a chance of two more swings: that is counted for it, and it goes first again
    local windy = ns.Model.Dps("melee", modelState({ manaMax = 3600, procs = { windfury = { chance = 20, attacks = 2, ap = 333 } } }),
        { strike(0.5), shock })
    near(partOf(windy, "Stormstrike").uses, every)
    near(partOf(windy, "Earth Shock").uses, left)
    local each = 2 * (50 + 1733 / 14) * 3 * 1.015 * 0.7
    near(partOf(windy, "Windfury").amount, 0.2 * (0.935 / 3 + 0.935 * every) * each)
    -- mana to spare: everything on its cooldown, as before
    local rich = ns.Model.Dps("melee", modelState({ manaMax = 18000 }), { strike(1), shock })
    near(partOf(rich, "Stormstrike").uses, every)
    near(partOf(rich, "Earth Shock").uses, 1 / 6)
end)

scenario("a healer short of mana casts what heals the most a point of mana", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    local big = { name = "Big Heal", kind = "heal", school = "nature", flat = 2000, over = 0, cast = 2.5, cooldown = 0, cost = 500, power = "mana" }
    local small = { name = "Small Heal", kind = "heal", school = "nature", flat = 900, over = 0, cast = 2.5, cooldown = 0, cost = 150, power = "mana" }
    -- 9000 mana over three minutes: 50 a second. Big Heal heals more a cast, Small Heal more a point of mana.
    local state = modelState({ manaMax = 9000, healing = 0, spellCrit = 0 })
    local result = ns.Model.Dps("healer", state, { big, small })
    near(partOf(result, "Small Heal").uses, 50 / 150, "all of the mana, a third of the time")
    equal(partOf(result, "Big Heal"), nil)
    near(result.total, 300, "not the 200 of casting the big one until the mana is gone")
    -- only a little short (190 a second, where the big one all the time takes 200): the big one as often as
    -- the mana pays - the cheap one all the time would heal less than half of that
    local nearly = ns.Model.Dps("healer", modelState({ manaMax = 34200, healing = 0, spellCrit = 0 }), { big, small })
    near(partOf(nearly, "Big Heal").uses, 190 / 500)
    near(nearly.total, 760)
    -- mana to spare: the big one, all the time
    local rich = ns.Model.Dps("healer", modelState({ manaMax = 90000, healing = 0, spellCrit = 0 }), { big, small })
    near(partOf(rich, "Big Heal").uses, 1 / 2.5)
    near(rich.total, 800)
end)

scenario("a caster uses the best for its time first and fills the rest; what lands over time is cast once it has run out", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    local state = modelState({ manaMax = 0 })
    local shock = { name = "Shock", kind = "damage", school = "nature", flat = 500, over = 0, cast = 0, cooldown = 6, cost = 0 }
    local result = ns.Model.Dps("caster", state, { BOLT, shock })
    local boltValue = (400 + 2.5 / 3.5 * 200) * 1.05 * 0.83
    local shockValue = (500 + 1.5 / 3.5 * 200) * 1.05 * 0.83
    near(partOf(result, "Shock").uses, 1 / 6)
    near(partOf(result, "Lightning Bolt").uses, (1 - 1.5 / 6) / 2.5, "the time the shock leaves")
    near(result.total, shockValue / 6 + boltValue * 0.3)
    equal(result.parts[1].name, "Lightning Bolt", "the biggest part first")

    local curse = { name = "Curse", kind = "damage", school = "shadow", flat = 0, over = 600, duration = 12, cast = 0, cooldown = 0, cost = 0 }
    local cursed = ns.Model.Dps("caster", state, { curse })
    near(partOf(cursed, "Curse").uses, 1 / 12, "once every 12 sec")
    near(partOf(cursed, "Curse").each, (600 + 12 / 15 * 200) * 1.05 * 0.83, "over time: spell power by its length over 15")
    -- haste shortens a cast
    near(partOf(ns.Model.Dps("caster", modelState({ spellHasteMore = 25 }), { BOLT }), "Lightning Bolt").uses, 1 / 2, "25% haste: a 2.5 sec cast in 2")
    -- a mana-bound caster casts less
    local paid = { name = "Bolt", kind = "damage", school = "nature", flat = 400, over = 0, cast = 2.5, cooldown = 0, cost = 100, power = "mana" }
    near(partOf(ns.Model.Dps("caster", modelState({ manaMax = 3600 }), { paid }), "Bolt").uses, 0.2, "20 mana a second pays for one every 5 sec")
end)

scenario("a heal counts your healing by its cast time and crits for half more; nothing misses", function()
    local ns = start()
    local wave = { name = "Healing Wave", kind = "heal", flat = 1700, over = 0, cast = 3, cooldown = 0, cost = 0 }
    local result = ns.Model.Dps("healer", modelState(), { wave })
    near(result.parts[1].each, (1700 + 3 / 3.5 * 500) * 1.05)
    near(result.total, (1700 + 3 / 3.5 * 500) * 1.05 / 3)
end)

scenario("energy and rage pace what costs them", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    local sinister = { name = "Sinister Strike", kind = "damage", school = "physical", weapon = 1, flat = 68, over = 0, cast = 0, cooldown = 0, cost = 45, power = "energy" }
    near(partOf(ns.Model.Dps("melee", modelState(), { sinister }), "Sinister Strike").uses, 10 / 45, "ten energy a second")
    local jab = { name = "Jab", kind = "damage", school = "physical", weapon = 1, flat = 0, over = 0, cast = 0, cooldown = 0, cost = 5, power = "energy" }
    near(partOf(ns.Model.Dps("melee", modelState(), { jab }), "Jab").uses, 1, "energy to spare: one a second, an energy user's global cooldown")
    -- two that drink from one bar: the second gets what the first leaves
    local big = { name = "Big", kind = "damage", school = "nature", flat = 900, over = 0, cast = 0, cooldown = 10, cost = 60, power = "mana" }
    local small = { name = "Small", kind = "damage", school = "nature", flat = 300, over = 0, cast = 0, cooldown = 10, cost = 60, power = "mana" }
    local both = ns.Model.Dps("melee", modelState({ manaMax = 1800 }), { small, big })
    near(partOf(both, "Big").uses, 0.1, "10 mana a second: 6 of them for the better one, every cooldown")
    near(partOf(both, "Small").uses, 4 / 60, "the 4 left pay for the other, less often")
    local mortal = { name = "Mortal Strike", kind = "damage", school = "physical", weapon = 1, flat = 160, over = 0, cast = 0, cooldown = 6, cost = 30, power = "rage" }
    local divisor = 0.0091107836 * 3600 + 3.225598133 * 60 + 4.2652911
    near(partOf(ns.Model.Dps("melee", modelState(), { mortal }), "Mortal Strike").uses, 7.5 * 106.575 / divisor / 30,
        "rage comes from the white damage dealt")
end)

scenario("a point's worth is what it adds to the number; a chance to hit counts up to the cap and no further", function()
    local ns = start()
    local found = ns.Model.Weights("melee", modelState(), { STORMSTRIKE })
    equal(found.unit, "DPS")
    near(found.total, 106.575 + 53.62875)
    near(found.weights.ap, 1 / 14 * 1.015 * 0.7 + 1.5 * 3 / 14 * 1.135 * 0.7 * 0.1, "attack power: in the swings and in the strike")
    near(found.weights.meleeCrit, 450 / 3 * 0.7 * 0.01 + 1.5 * 450 * 0.7 * 0.1 * 0.01)
    check(found.weights.meleeHit > 1, "at the cap: the points you have are worth what the last one added")
    near(ns.Model.Weights("melee", modelState({ hit = 12 }), {}).weights.meleeHit, 0, "well over the cap: nothing")
    near(found.weights.spellDamage, 0, "no spell in the rotation: spell damage does nothing")
    local healer = ns.Model.Weights("healer", modelState(), { { name = "Wave", kind = "heal", flat = 1700, over = 0, cast = 3, cooldown = 0, cost = 0 } })
    equal(healer.unit, "HPS")
    near(healer.weights.healing, 3 / 3.5 * 1.05 / 3)
    equal(healer.weights.meleeHit, nil)
    equal(ns.Model.Weights("tank", modelState(), {}), nil)
end)

scenario("a weapon is worth its damage - and a slow one more where a strike lands off it", function()
    local ns = start()
    local state = modelState()
    near(ns.Model.WeaponWorth("melee", state, {}, "main", 50, 3), 106.575, "against an empty hand: all the white damage")
    near(ns.Model.WeaponWorth("melee", state, {}, "main", 50, 2), 106.575, "white damage does not care for speed")
    local slow = ns.Model.WeaponWorth("melee", state, { STORMSTRIKE }, "main", 50, 3)
    local fast = ns.Model.WeaponWorth("melee", state, { STORMSTRIKE }, "main", 50, 2)
    near(slow - fast, 1.5 * 150 * 1 * 1.135 * 0.7 * 0.1, "the strike hits for a second more of the weapon")
    equal(ns.Model.WeaponWorth("melee", state, {}, "main", 0, 3), 0, "no damage of its own: nothing")
    equal(ns.Model.WeaponWorth("tank", state, {}, "main", 50, 3), 0)
    near(ns.Model.WeaponWorth("melee", modelState({ hit = 0 }), {}, "off", 5, 2),
        150 * 0.735 * 0.7 + (5 + 100) * 2 * 0.5 / 2 * 0.735 * 0.7 - 150 * 0.925 * 0.7,
        "an off hand: its own swings, less what the main hand now misses")
    equal(ns.Model.HitCap("meleeHit", modelState()), 9)
    equal(ns.Model.HitCap("meleeHit", modelState({ off = { dps = 5, speed = 2 } })), 28)
    equal(ns.Model.HitCap("spellHit", modelState()), 16)
    equal(ns.Model.HitCap("rangedHit", modelState()), 9)
end)

scenario("the state takes a piece's outputs and a hand's new weapon; the sheet's swing is the model's swing for what you hold", function()
    local ns = start()
    local state = modelState()
    local with = ns.Model.Apply(state, { ap = 40, meleeCrit = 2, meleeHit = 1, spellDamage = 30, healing = 20, mana = 300, mp5Casting = 4, armor = 500 },
        { main = { dps = 60, speed = 3.6 } })
    equal(with.ap, 1440)
    equal(with.crit, 22)
    equal(with.hit, 10)
    equal(with.spellPower.nature, 230)
    equal(with.spellPower.fire, 230)
    equal(with.healing, 520)
    equal(with.manaMax, 300)
    equal(with.mp5Casting, 4)
    equal(with.main.dps, 60)
    equal(with.main.speed, 3.6)
    equal(state.ap, 1400, "the state it came from is as it was")
    equal(state.main.dps, 50)
    equal(ns.Model.Apply(state, nil, { main = false }).main, nil, "an empty hand")
    equal(ns.Model.Apply(state, nil, { off = { dps = 20, speed = 2 } }).off.extra, 0, "a hand that was empty: nothing extra")

    -- the sheet says 400-500 every 3 sec with 1400 attack power; the maul's own 50 a second accounts for all of it
    local sheet = { ap = 1400, crit = 20, haste = 0, mod = 1, main = { low = 400, high = 500, speed = 3 }, spellPower = { nature = 200 },
        healing = 300, spellCrit = 10, manaMax = 5000, mp5Casting = 30 }
    local made, checked = ns.Model.StateOf(sheet, { level = 60, hit = { meleeHit = 9, spellHit = 3 } }, { main = { dps = 50, speed = 3 } })
    near(made.main.extra, 0)
    equal(made.hit, 9)
    equal(made.spellHit, 3)
    equal(made.spellPower.nature, 200)
    equal(made.spellPower.fire, 0, "a school the sheet did not name")
    near(ns.Model.Swing(made, "main", made.ap), 450, "the model's swing is the sheet's")
    near(checked.main.sheet, 450)
    -- a sharpening stone's damage is in the sheet's swing and in no tooltip: it stays with the hand
    sheet.main = { low = 424, high = 524, speed = 3 }
    made = ns.Model.StateOf(sheet, { level = 60 }, { main = { dps = 50, speed = 3 } })
    near(made.main.extra, 8)
    near(ns.Model.Swing(ns.Model.Apply(made, nil, { main = { dps = 60, speed = 3 } }), "main", made.ap), (60 + 8 + 100) * 3, "and with the next weapon")
    -- haste is in the sheet's speed, not in the weapon's: no tooltip to go by, the speed is taken back
    sheet.main, sheet.haste = { low = 400, high = 500, speed = 2.5 }, 20
    made = ns.Model.StateOf(sheet, { level = 60 }, {})
    near(made.main.speed, 3)
    equal(made.off, nil)
    -- the sheet shows an off-hand swing, but a shield is there: nothing swings
    sheet.off = { low = 50, high = 60, speed = 2 }
    equal(ns.Model.StateOf(sheet, {}, { main = { dps = 50, speed = 3 } }).off, nil)
    near(ns.Model.StateOf(sheet, {}, { main = { dps = 50, speed = 3 }, off = { dps = 5, speed = 2 } }).off.dps, 5)
end)

------------------------------------------------------------------------
-- Spells: an ability's own words
------------------------------------------------------------------------
scenario("a spell's words give its damage, its school, what lands over time, a heal, a strike off the weapon", function()
    local ns = start()
    local shock = ns.Spells.Parse("Instantly shocks the target with concussive force, causing 517 to 545 Nature damage.")
    near(shock.damage.flat, 531)
    equal(shock.damage.over, 0)
    equal(shock.damage.school, "nature")
    equal(shock.weapon, nil)
    local flame = ns.Spells.Parse("Instantly sears the target with fire, causing 292 Fire damage immediately and 320 Fire damage over 12 sec.")
    equal(flame.damage.flat, 292)
    equal(flame.damage.over, 320)
    equal(flame.damage.duration, 12)
    equal(flame.damage.school, "fire")
    local curse = ns.Spells.Parse("Curses the target with agony, causing 1,044 Shadow damage over 24 sec.")
    equal(curse.damage.over, 1044)
    equal(curse.damage.duration, 24)
    local wave = ns.Spells.Parse("Heals a friendly target for 1620 to 1850.")
    near(wave.heal.flat, 1735)
    equal(wave.damage, nil)
    local strike = ns.Spells.Parse("Instantly strike for 150% weapon damage. In addition, the next 2 sources of Nature damage dealt to the target are increased by 20%.")
    equal(strike.weapon, 1.5)
    equal(strike.damage, nil, "20% is no amount")
    local mortal = ns.Spells.Parse("A vicious strike that deals weapon damage plus 160 and wounds the target.")
    equal(mortal.weapon, 1)
    equal(mortal.weaponPlus, 160)
    equal(mortal.ranged, nil)
    equal(ns.Spells.Parse("An aimed shot that deals ranged weapon damage plus 70.").ranged, true)
    local plus = ns.Spells.Parse("Strikes for weapon damage plus 160 damage.")
    equal(plus.weaponPlus, 160)
    equal(plus.damage, nil, "the strike's own extra is counted once, with the strike")
    local sinister = ns.Spells.Parse("An instant strike that causes 68 damage in addition to your normal weapon damage.")
    equal(sinister.weapon, 1, "the swing")
    equal(sinister.damage.flat, 68, "and 68 on top")
    equal(ns.Spells.Parse("Increases your armor by 40 for 10 min."), nil, "no amount promised")
    equal(ns.Spells.Parse(""), nil)
    equal(ns.Spells.Parse(nil), nil)
    local drain = ns.Spells.Parse("Transfers 10 health every 1 sec from the target to the caster. Lasts 5 sec.")
    equal(drain.damage.over, 50)
    equal(drain.damage.duration, 5)
end)

scenario("a tooltip's own lines give the cooldown and the cast; Windfury's and Flurry's words give their numbers", function()
    local ns = start()
    local facts = ns.Spells.Facts({ "Earth Shock", "Instant", "6 sec cooldown", "Rank 7" })
    equal(facts.cooldown, 6)
    equal(facts.instant, true)
    equal(ns.Spells.Facts({ "2.5 sec cast" }).cast, 2.5)
    equal(ns.Spells.Facts({ "2 min cooldown" }).cooldown, 120)
    equal(ns.Spells.Facts({ "Channeled" }).channel, true)
    equal(ns.Spells.Facts(nil).cooldown, nil)

    local fury = ns.Spells.Windfury("Imbue the Shaman's weapon with wind. Each hit has a 20% chance of dealing additional damage equal to two extra attacks with 333 extra attack power. Lasts 5 minutes.")
    equal(fury.chance, 20)
    equal(fury.attacks, 2)
    equal(fury.ap, 333)
    equal(ns.Spells.Windfury("Imbue the Shaman's weapon with wind."), nil, "a number missing: not counted, never a guess")
    local flurry = ns.Spells.Flurry("Increases your attack speed by 30% for your next 3 swings after dealing a critical strike.")
    equal(flurry.haste, 30)
    equal(flurry.swings, 3)
    equal(ns.Spells.Flurry("Increases your attack speed by 5%."), nil)

    local procs = ns.Spells.Procs({
        { name = "Windfury Weapon", text = "Each hit has a 20% chance of dealing additional damage equal to two extra attacks with 333 extra attack power." },
        { name = "Earth Shock", text = "causing 500 Nature damage." },
    }, {
        "Increases the melee attack power bonus of your Rockbiter Weapon by 20%, your Windfury Weapon effect by 40% and increases the damage caused by your Flametongue Weapon and Frostbrand Weapon by 15%.",
        "Increases your attack speed by 30% for your next 3 swings after dealing a critical strike.",
    })
    near(procs.windfury.ap, 333 * 1.4, "the talent's 40% more")
    equal(procs.flurry.swings, 3)
    equal(ns.Spells.Procs({}, {}).windfury, nil)
end)

scenario("of your spells a role presses only what suits it, and every one left out has its reason", function()
    local ns = start()
    local function spell(name, text, more)
        local entry = { name = name, text = text, parsed = ns.Spells.Parse(text), cast = 0, cooldown = 0 }
        for key, value in pairs(more or {}) do
            entry[key] = value
        end
        return entry
    end
    local book = {
        spell("Stormstrike", "Instantly strike for 150% weapon damage.", { cooldown = 10 }),
        spell("Earth Shock", "Instantly shocks the target, causing 500 Nature damage.", { cooldown = 6, cost = 100, power = "mana" }),
        spell("Lightning Bolt", "Casts a bolt of lightning at the target for 400 Nature damage.", { cast = 2.5, cost = 50, power = "mana" }),
        spell("Lightning Shield", "The caster is surrounded by 3 balls of lightning. When a spell, melee or ranged attack hits the caster, the attacker will be struck for 13 Nature damage. Any attackers are struck."),
        spell("Searing Totem", "Summons a Searing Totem that repeatedly attacks an enemy for 40 to 54 Fire damage."),
        spell("Fire Nova", "Causes 300 Fire damage to all enemies within 10 yards.", { cooldown = 15 }),
        spell("Healing Wave", "Heals a friendly target for 1620 to 1850.", { cast = 3, cost = 400, power = "mana" }),
        spell("Purge", "Purges the enemy target, removing 2 beneficial magic effects."),
        spell("Flame Shock", "Instantly sears the target with fire, causing 292 Fire damage immediately and 320 Fire damage over 12 sec.", { cooldown = 6 }),
    }
    local used, skipped = ns.Spells.For("melee", book, {})
    local names, why = {}, {}
    for _, ability in ipairs(used) do names[#names + 1] = ability.name end
    for _, entry in ipairs(skipped) do why[entry.name] = entry.why end
    equal(table.concat(names, ", "), "Stormstrike, Earth Shock, Flame Shock")
    equal(used[1].weapon, 1.5)
    equal(used[1].school, "physical")
    equal(used[2].school, "nature")
    equal(used[2].cost, 100)
    equal(used[3].duration, 12)
    equal(why["Lightning Bolt"], "a cast stops your swings")
    equal(why["Lightning Shield"], "it answers a hit you take")
    equal(why["Searing Totem"], "a totem's")
    equal(why["Fire Nova"], "it hits everything around")
    equal(why["Healing Wave"], nil, "a heal is no damage: not even looked at")
    equal(why["Purge"], nil)

    used, skipped = ns.Spells.For("caster", book, { ["Flame Shock"] = true })
    names, why = {}, {}
    for _, ability in ipairs(used) do names[#names + 1] = ability.name end
    for _, entry in ipairs(skipped) do why[entry.name] = entry.why end
    equal(table.concat(names, ", "), "Earth Shock, Lightning Bolt")
    equal(why["Stormstrike"], "a strike, not a spell")
    equal(why["Flame Shock"], "you switched it off")

    used = ns.Spells.For("healer", book, {})
    equal(#used, 1)
    equal(used[1].name, "Healing Wave")
    equal(used[1].kind, "heal")
    near(used[1].flat, 1735)
    -- an instant with nothing to pace it is no rotation
    local free = { spell("Poke", "Pokes the target for 50 Nature damage.") }
    used, skipped = ns.Spells.For("caster", free, {})
    equal(#used, 0)
    equal(skipped[1].why, "nothing paces it: an instant without a cooldown")
    used, skipped = ns.Spells.For("melee", free, {})
    equal(skipped[1].why, "nothing paces it: no cooldown, no rage or energy cost")
end)

------------------------------------------------------------------------
-- The window, by the model
------------------------------------------------------------------------
local AP = "ITEM_MOD_ATTACK_POWER_SHORT"
-- the target the window starts on, a boss of level 63 against a level 60: its 3731 armor lets K of a
-- physical hit through, the 24 resistance of its three levels lets R of a spell through
local K = 1 - 3731 / (3731 + 400 + 85 * 60)
local R = 1 - 24 * 0.75 / (5 * 60)
local MAUL_LINES = { { leftText = "400 - 500 Damage", rightText = "Speed 3.00" } }

-- an enhancement shaman the sheet and the spellbook tell everything about
local function enhancement(state, more)
    state.model = { ap = 1400, crit = 20, haste = 0, spellPower = 200, healing = 300, spellCrit = 10, manaMax = 18000, regenCasting = 0 }
    for key, value in pairs(more or {}) do
        state.model[key] = value
    end
    state.sheet.swing = { 400, 500, 3 }
    state.sheet.hit.melee = 9
    state.spells = {
        { id = 17364, name = "Stormstrike", text = "Instantly strike for 150% weapon damage.", cooldown = 10 },
        { id = 10414, name = "Earth Shock", text = "Instantly shocks the target with concussive force, causing 500 Nature damage.", cooldown = 6, cost = 100 },
        { id = 10392, name = "Lightning Bolt", text = "Casts a bolt of lightning at the target for 400 Nature damage.", cast = 2.5, cost = 50 },
        { id = 16362, name = "Windfury Weapon", text = "Imbue the Shaman's weapon with wind. Each hit has a 20% chance of dealing additional damage equal to two extra attacks with 333 extra attack power. Lasts 5 minutes." },
        { id = 10432, name = "Lightning Shield", text = "The caster is surrounded by 3 balls of lightning. When a spell, melee or ranged attack hits the caster, the attacker will be struck for 13 Nature damage." },
        { id = 99999, name = "Thunder", text = "Your strikes hit for 300% weapon damage.", cooldown = 5, passive = true },
    }
    item(state, 900, "Maul", "INVTYPE_2HWEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 50 }, { lines = MAUL_LINES })
    Mock.wear(16, 900)
end

scenario("where the sheet and the spellbook tell enough, a set is weighed in damage a second - the model's", function()
    local ns = start(nil, function(state)
        enhancement(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [AP] = 20 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [AP] = 60 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    local view = ns.Window.view
    check(view.model ~= nil, "the model spoke: " .. tostring(view.noModel))
    equal(view.role.unit, "DPS")
    equal(view.model.unit, "DPS")
    -- what you do as you stand: swings + Stormstrike + Earth Shock + Windfury
    local swings = 150 * 1.015 * K
    local strike = 1.5 * 450 * 1.135 * K * 0.1
    local shock = (500 + 1.5 / 3.5 * 200) * 1.05 * 0.83 * R / 6
    local fury = 0.2 * (0.935 / 3 + 0.1 * 0.935) * 2 * (50 + 1733 / 14) * 3 * 1.015 * K
    near(view.model.now, swings + strike + shock + fury)
    -- a point of attack power, in all three physical parts
    local apiece = 1 / 14 * 1.015 * K + 1.5 * 3 / 14 * 1.135 * K * 0.1 + 0.2 * (0.935 / 3 + 0.1 * 0.935) * 2 * 3 / 14 * 1.015 * K
    near(view.model.weights.ap, apiece)
    local row, what, gain = rowOf(ns, "Head")
    equal(what, "New Helm")
    near(row.gain, 40 * apiece, "40 more attack power")
    equal(gain, "+" .. ns.Window.Number(40 * apiece))
    near(view.model.set - view.model.now, 40 * apiece, "the whole set worked out says the same")
    local summary = Mock.plain(ns.Window.Summary(view))
    equal(summary, "1 change: " .. ns.Window.Number(view.model.now) .. " -> " .. ns.Window.Number(view.model.set) .. " DPS (+"
        .. ns.Window.Number(view.model.set - view.model.now) .. ")")
    check(Mock.plain(ns.Window.Footer(view)):find("By the model, against a boss: Swings, Earth Shock, Windfury, Stormstrike.", 1, true),
        "the footer names the parts: " .. Mock.plain(ns.Window.Footer(view)))
    -- the sheet's swing is the model's: nothing unexplained in the hand
    near(view.model.check.main.extra, 0)
    -- the maul itself: all the white damage, the strike and Windfury hang on it
    local main = rowOf(ns, "Main hand")
    check(main.pickScore > 150, "the weapon carries the white damage: " .. tostring(main.pickScore))
    equal(#Mock.errors, 0)
end)

scenario("'/ll model' says what the number is made of and what was left out; an ability can be switched off", function()
    local ns = start(nil, function(state)
        enhancement(state)
        state.talents[1] = { "Increases your attack speed by 30% for your next 3 swings after dealing a critical strike." }
    end)
    open()
    local before = ns.Window.view.model.now
    equal(ns.Window.view.model.procs.flurry.haste, 30, "Flurry, from the talent's words")
    Mock.slash("model")
    check(printed("Melee damage, against a boss:"), "the head line")
    check(printed("Stormstrike  (every 10 sec, " .. ns.Window.Number(1.5 * 450 * 1.135 * K) .. " a use)"), "a part with its pace")
    check(printed("Windfury: 20% a hit, 2 attacks with 333 more attack power."), "Windfury's numbers")
    check(printed("Flurry: 30% faster for 3 swings after a crit."), "Flurry's")
    check(printed("not used: Lightning Bolt - a cast stops your swings"), "what is left out, and why")
    check(printed("not used: Lightning Shield - it answers a hit you take"), "the shield")
    check(printed("A point, in DPS: attack power"), "what a point is worth")

    Mock.slash("ability earth shock off")
    Mock.frame()
    check(printed("Earth Shock: left out of the model."), "said")
    local shock = (500 + 1.5 / 3.5 * 200) * 1.05 * 0.83 * R / 6
    near(before - ns.Window.view.model.now, shock, "the shock's part is gone")
    equal(ns.cdb.abilityOff["Earth Shock"], true, "kept with the character")
    Mock.slash("ability windfury off")
    Mock.frame()
    equal(ns.Window.view.model.procs.windfury, nil)
    Mock.slash("ability earth shock on")
    Mock.slash("ability windfury on")
    Mock.frame()
    near(ns.Window.view.model.now, before)
    Mock.slash("ability moonfire off")
    check(printed("no ability 'moonfire' among yours."), "an unknown name")
    Mock.slash("ability")
    check(printed("'/ll ability <name> off' or '... on'"), "the usage")
    Mock.slash("weights")
    check(printed("Melee damage is weighed by the model, in DPS"), "the weights are the model's")

    Mock.slash("diag")
    local report = _G.LoadoutLabForeverDB.report
    equal(report.model.unit, "DPS")
    near(report.model.now, before)
    equal(report.model.skipped[1].name, "Lightning Bolt")
    equal(report.spells.spells[1].name, "Stormstrike")
    equal(report.spells.spells[1].weapon, 1.5)
    equal(report.spells.spells[2].cooldown, 6)
    check(ns.cdb.rates.sheet.told, "the sheet's numbers are kept with the character")
end)

scenario("a chance to hit over the cap is worth nothing: the model picks attack power over more hit", function()
    local HIT = "ITEM_MOD_HIT_MELEE_RATING_SHORT"
    local ns = start(nil, function(state)
        enhancement(state)
        -- 9% hit on the sheet, 4 of it from the ring that is on: taking it off costs swings
        item(state, 1001, "Ring of Aim", "INVTYPE_FINGER", { [HIT] = 40 })
        item(state, 1002, "Ring of More Aim", "INVTYPE_FINGER", { [HIT] = 80 })
        item(state, 1003, "Ring of Might", "INVTYPE_FINGER", { [AP] = 30 })
        item(state, 1004, "Ring of Small Might", "INVTYPE_FINGER", { [AP] = 10 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1004)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    open()
    local view = ns.Window.view
    local picked = {}
    for _, row in ipairs(view.rows) do
        if row.pick and (row.slotName == "Ring 1" or row.slotName == "Ring 2") then
            picked[row.pick.piece.name] = true
        end
    end
    check(picked["Ring of Might"], "one finger: attack power, not hit past the cap")
    check(picked["Ring of Aim"] or picked["Ring of More Aim"], "the other: the hit you need stays on")
    check(not (picked["Ring of Aim"] and picked["Ring of More Aim"]), "12% hit where 4% is all that lands: not both")
    equal(view.hit, nil, "the cap is the model's demand, not a wish of yours: the summary says nothing of it")
    check(view.model.set > view.model.now, "and the whole set is worth more than what is on")
    near(view.model.set - view.model.now, 20 * view.model.weights.ap, "20 more attack power, nothing else changed")
end)

scenario("hit that also lands your shocks keeps its worth past the swings' cap", function()
    local HIT = "ITEM_MOD_HIT_RATING_SHORT" -- melee, ranged and spell alike
    local ns = start(nil, function(state)
        enhancement(state)
        item(state, 1001, "Ring of Small Might", "INVTYPE_FINGER", { [AP] = 10 })
        item(state, 1002, "Ring of Aim", "INVTYPE_FINGER", { [HIT] = 40 })
        item(state, 1003, "Ring of Might", "INVTYPE_FINGER", { [AP] = 30 })
        Mock.wear(11, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    open()
    local view = ns.Window.view
    -- 4% more of the shocks land (17% of them miss a boss): more than 10 attack power is worth
    local shock = (500 + 1.5 / 3.5 * 200) * 1.05 * R / 6
    near(view.model.set - view.model.now, 20 * view.model.weights.ap + shock * 0.04, "Might for Small Might, Aim in the empty finger")
    near(view.model.weights.spellHit, shock * 0.01)
end)

scenario("a role the model cannot speak for is weighed as before, and the window says why there is no number", function()
    -- the sheet tells nothing about damage: the old weights, the old unit
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        Mock.wear(1, 1001)
    end)
    open()
    equal(ns.Window.view.model, nil)
    equal(ns.Window.view.role.unit, "attack power")
    equal(ns.Window.view.noModel, "the sheet did not tell its damage numbers")
    check(Mock.plain(ns.Window.Footer(ns.Window.view)):find("No DPS number: the sheet did not tell its damage numbers.", 1, true), "the footer says why")
    Mock.slash("model")
    check(printed("no model here (the sheet did not tell its damage numbers)"), "'/ll model' says it too")

    -- a caster whose spellbook gives nothing to cast
    ns = start(nil, function(state)
        enhancement(state)
        state.spells = nil
    end)
    ns.Loadout.SetRole("caster")
    open()
    equal(ns.Window.view.model, nil)
    equal(ns.Window.view.role.unit, "spell damage")
    check(ns.Window.view.noModel:find("the spellbook gave nothing to cast", 1, true), tostring(ns.Window.view.noModel))
    -- melee needs no spellbook: the swings are a number already
    ns.Loadout.SetRole("melee")
    Mock.frame()
    near(ns.Window.view.model.now, 150 * 1.015 * K, "white damage alone")
    -- a tank has no number of this kind
    ns = start({ class = "WARRIOR" }, function(state)
        enhancement(state)
    end)
    ns.Loadout.SetRole("tank")
    open()
    equal(ns.Window.view.model, nil)
    equal(ns.Window.view.role.unit, "health")
    equal(ns.Window.view.noModel, "no model for this role")
    check(not Mock.plain(ns.Window.Footer(ns.Window.view)):find("number:", 1, true), "nothing to explain for a tank")
end)

scenario("a healer's set is weighed in healing a second, and mana counts once the bar runs dry in a fight", function()
    local HEAL = "ITEM_MOD_SPELL_HEALING_DONE_SHORT"
    local ns = start(nil, function(state)
        enhancement(state, { manaMax = 3600 })
        state.spells = {
            { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 400 },
        }
    end)
    ns.Model.PACED_SHARE = 1 -- paced by mana alone
    ns.Loadout.SetRole("healer")
    open()
    local view = ns.Window.view
    equal(view.model.unit, "HPS")
    local each = (1735 + 3 / 3.5 * 300) * 1.05
    near(view.model.now, each * (3600 / 180 / 400), "20 mana a second pays for a wave every 20 sec")
    near(view.model.weights.mana, each / 180 / 400, "a point of mana: its share of a wave")
    near(view.model.weights.mp5Casting, each / 5 / 400)
    check(view.model.weights.healing > 0, "healing counts")
    equal(view.role.hit, nil, "no hit box for a healer")
    equal(HEAL, HEAL)

    -- no bar to speak of, 4 mana a second coming back while casting: that is what pays
    ns = start(nil, function(state)
        enhancement(state, { manaMax = 0, regenCasting = 4 })
        state.spells = { { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 400 } }
    end)
    ns.Model.PACED_SHARE = 1
    ns.Loadout.SetRole("healer")
    open()
    equal(ns.cdb.rates.sheet.mp5Casting, 20, "a second's regen, said per five")
    near(ns.Window.view.model.now, each * 4 / 400)
end)

scenario("what the sheet multiplies a swing by (a talent's more damage) is told apart from the weapon", function()
    local ns = start(nil, function(state)
        enhancement(state, { mod = 1.1 })
        state.sheet.swing = { 440, 550, 3 }
    end)
    open()
    local view = ns.Window.view
    near(view.model.check.main.extra, 0, "10% more of (50 + 100) x 3: nothing unexplained")
    equal(ns.cdb.rates.sheet.mod, 1.1)
end)

scenario("a hand whose pick is no weapon is an empty hand to the model", function()
    local ns = start()
    local state = modelState({ off = { dps = 30, speed = 2, extra = 0, mod = 1 } })
    local sword = { key = "worn:17", piece = { flat = { dps = 30 }, speed = 2 } }
    local shield = { key = "bags:0:1", piece = { flat = { armor = 2000 } } }
    local helm, better = { key = "worn:1", piece = { flat = {} } }, { key = "bags:0:2", piece = { flat = {} } }
    local outs = { [sword] = {}, [shield] = {}, [helm] = { ap = 10 }, [better] = { ap = 35 } }
    local function worth(candidate)
        return { out = outs[candidate] }
    end
    local hand = { [16] = "main", [17] = "off", [18] = "ranged" }
    local with = ns.Loadout.StateWith(state, {
        current = { [17] = { candidate = sword }, [1] = { candidate = helm } },
        slots = { [17] = { candidate = shield }, [1] = { candidate = better } },
    }, worth, hand)
    equal(with.off, nil, "the shield swings at nothing")
    equal(with.main.dps, 50, "a hand no pick touches keeps its weapon")
    equal(with.ap, 1425, "35 for 10")
    equal(state.off.dps, 30)
end)

scenario("the spellbook is read once, and a spell whose words were not loaded is read again when they are", function()
    local ns, state = start(nil, function(state)
        enhancement(state)
        state.spells[1].unloaded = true
    end)
    open()
    equal(partOf(ns.Window.view.model, "Stormstrike"), nil, "no words yet: no strike")
    check(ns.Spells.pending, "waiting for the words")
    state.spells[1].unloaded = nil
    Mock.fire("SPELL_TEXT_UPDATE", 17364)
    Mock.frame()
    check(partOf(ns.Window.view.model, "Stormstrike") ~= nil, "the strike is in once its words came")
    local reads = state.spellReads
    Mock.fire("SPELL_TEXT_UPDATE", 17364)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(state.spellReads, reads, "read once: drawing again asks for no spell")
    Mock.fire("SPELLS_CHANGED")
    Mock.frame()
    check(state.spellReads > reads, "a changed spellbook is read again")
end)

scenario("in a fight the sheet keeps its numbers to itself: the model stands on what it was told before", function()
    local ns, state = start(nil, function(state)
        enhancement(state)
    end)
    open()
    local before = ns.Window.view.model.now
    state.secretSheet = true
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    near(ns.Window.view.model.now, before, "the numbers kept with the character")
    equal(#Mock.errors, 0)
end)

------------------------------------------------------------------------
-- The target: a level, an armor, a resistance to each school
------------------------------------------------------------------------
scenario("a target is a level above you, an armor and its resistances: the model's numbers for each", function()
    local ns = start()
    local boss = ns.Model.Target({ offset = 3, armor = 3731 }, 60)
    equal(boss.meleeMiss, 9)
    equal(boss.spellMiss, 17)
    equal(boss.dodge, 6.5)
    equal(boss.glance, 40)
    near(boss.armor, 3731 / (3731 + 400 + 85 * 60), "its armor against a level 60's swing")
    equal(boss.armorValue, 3731)
    equal(boss.levelResist, 24, "8 a level, whatever you wear")
    equal(boss.resist.fire, 0)
    local same = ns.Model.Target({ offset = 0, armor = 3075, resist = { fire = 150 } }, 60)
    equal(same.meleeMiss, 5)
    equal(same.spellMiss, 4)
    equal(same.dodge, 5)
    equal(same.glance, 10)
    equal(same.glanceHit, 0.95)
    equal(same.levelResist, 0)
    equal(same.resist.fire, 150)
    equal(same.resist.nature, 0)
    equal(ns.Model.Target({ offset = 2 }, 60).meleeMiss, 5.4)
    equal(ns.Model.Target({ offset = 1 }, 60).spellMiss, 5)
    equal(ns.Model.Target({ offset = 9 }, 60).offset, 3, "never more than a boss")
    equal(ns.Model.Target({ offset = -2 }, 60).offset, 0, "a mob below you counts as your level")
    equal(ns.Model.Target(nil, nil).offset, 3, "nothing said: a boss")
    near(ns.Model.ArmorShare(3075, 60), 3075 / 8575)
    near(ns.Model.ArmorShare(3075, 30), 3075 / (3075 + 400 + 85 * 30), "a lower attacker meets more of it")
    equal(ns.Model.ArmorShare(100000, 60), 0.75, "three quarters at most")
    equal(ns.Model.ArmorShare(0, 60), 0)
    -- the client's own rule, where it has one
    near(ns.Model.Target({ offset = 3, armor = 3731 }, 60, function(armor, level)
        return armor == 3731 and level == 60 and 0.5 or nil
    end).armor, 0.5)
    near(ns.Model.Target({ offset = 3, armor = 3731 }, 60, function() return nil end).armor, 3731 / 9231, "no answer: Classic's rule")

    -- the swing's table against a mob of your level: 5% miss, 5% dodge, 10% glancing at 95%
    near(ns.Model.Tables(modelState({ hit = 0, target = same })).white, 1 - 0.05 - 0.05 - 0.1 * 0.05 + 0.2)
    near(ns.Model.Dps("melee", modelState({ hit = 5, target = same }), {}).total, 150 * (1 - 0.05 - 0.005 + 0.2) * (1 - 3075 / 8575))
    equal(ns.Model.HitCap("meleeHit", modelState({ target = same })), 5)
    equal(ns.Model.HitCap("spellHit", modelState({ target = same })), 3)
    equal(ns.Model.HitCap("meleeHit", modelState({ target = boss })), 9)
end)

scenario("a resistance stops its share of a spell of that school; spell penetration takes it away, but not the level's part", function()
    local ns = start()
    local fiery = ns.Model.Target({ offset = 3, armor = 3731, resist = { fire = 150 } }, 60)
    near(ns.Model.Resisted(modelState({ target = fiery }), "fire"), (150 + 24) * 0.75 / 300)
    near(ns.Model.Resisted(modelState({ target = fiery, spellPen = 50 }), "fire"), (100 + 24) * 0.75 / 300)
    near(ns.Model.Resisted(modelState({ target = fiery, spellPen = 400 }), "fire"), 24 * 0.75 / 300, "the level's 24 stay")
    near(ns.Model.Resisted(modelState({ target = fiery }), "nature"), 24 * 0.75 / 300, "another school: the level alone")
    near(ns.Model.Resisted(modelState({ target = ns.Model.Target({ offset = 0, resist = { fire = 900 } }, 60) }), "fire"), 0.75, "three quarters at most")
    near(ns.Model.Resisted(modelState(), "fire"), 0, "a state with no target of its own: nothing resisted")
    near(ns.Model.Resisted(modelState({ target = ns.Model.Target({ offset = 0, resist = { fire = 60 } }, 30) }), "fire"), 60 * 0.75 / 150, "by YOUR level")

    local blast = { name = "Fire Blast", kind = "damage", school = "fire", flat = 500, over = 0, cast = 0, cooldown = 8, cost = 0 }
    local plain = (500 + 1.5 / 3.5 * 200) * 1.05 * 0.83
    near(ns.Model.Value(modelState({ target = fiery }), blast, ns.Model.Tables(modelState())), plain * (1 - 174 * 0.0025))
    local heal = { name = "Wave", kind = "heal", flat = 1700, over = 0, cast = 3, cooldown = 0, cost = 0 }
    near(ns.Model.Value(modelState({ target = fiery }), heal, ns.Model.Tables(modelState())), (1700 + 3 / 3.5 * 500) * 1.05, "nobody resists a heal")

    -- what a point of spell penetration is worth: its share of the spell, while there is resistance left
    local weights = ns.Model.Weights("caster", modelState({ target = fiery }), { blast }).weights
    local blasts = math.ceil(180 / 8) / 180
    near(weights.spellPen, plain * 0.0025 * blasts, "0.25% of the blast a point, one blast every 8 sec")
    near(ns.Model.Weights("caster", modelState({ target = fiery, spellPen = 150 }), { blast }).weights.spellPen, plain * 0.0025 * blasts,
        "all of it penetrated: the points you have are still worth what the last one took")
    near(ns.Model.Weights("caster", modelState({ target = fiery, spellPen = 180 }), { blast }).weights.spellPen, 0, "past that: nothing")
    near(ns.Model.Weights("caster", modelState({ target = ns.Model.Target({ offset = 3 }, 60) }), { blast }).weights.spellPen, 0,
        "no resistance of its own: spell penetration is worth nothing")
    local bolt = { name = "Bolt", kind = "damage", school = "nature", flat = 500, over = 0, cast = 0, cooldown = 8, cost = 0 }
    near(ns.Model.Weights("caster", modelState({ target = fiery }), { bolt }).weights.spellPen, 0, "it resists fire, you cast nature")
    equal(ns.Model.Apply(modelState(), { spellPen = 20 }).spellPen, 20)
end)

scenario("a piece's spell penetration is read from its stat and from its green line", function()
    local ns = start()
    local lines = { { leftText = "Band" }, { leftText = "Equip: Decreases the magical resistances of your spell targets by 20." } }
    equal(ns.Items.Build({ equipLoc = "INVTYPE_FINGER" }, { ITEM_MOD_SPELL_PENETRATION_SHORT = 20 }, lines).flat.spellPen, 20,
        "the stat table has it: the line is not counted on top")
    local read = ns.Items.Build({ equipLoc = "INVTYPE_FINGER" }, {}, lines)
    equal(read.flat.spellPen, 20, "the table says nothing: the line's own number")
    equal(#(read.uncounted or {}), 0, "the line is counted, not set aside")
    equal(ns.Worth.Outputs(read, {}, nil, false).spellPen, 20)
    equal(ns.Worth.LABELS.spellPen, "spell penetration")
end)

scenario("the window starts against a boss; a preset, a typed armor and a typed resistance each change the number", function()
    local PEN = "ITEM_MOD_SPELL_PENETRATION_SHORT"
    local ns = start(nil, function(state)
        enhancement(state)
        item(state, 1001, "Ring of Small Might", "INVTYPE_FINGER", { [AP] = 4 })
        item(state, 1002, "Ring of Piercing", "INVTYPE_FINGER", { [PEN] = 40 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    local view = ns.Window.view
    local target = view.model.target
    equal(target.key, "boss")
    equal(target.label, "a boss")
    equal(target.offset, 3)
    equal(target.armor, 3731)
    equal(target.armorFrom, "preset")
    near(target.armorShare, 3731 / 9231)
    equal(target.armorRule, "Classic's")
    equal(_G.LoadoutLabForeverArmor:GetText(), "3731", "the armor box shows the preset's")
    equal(_G.LoadoutLabForeverResist:GetText(), "")
    equal(_G.LoadoutLabForeverTarget:IsShown(), true)
    local menu = Mock.menu(_G.LoadoutLabForeverTarget)
    equal(#menu, 8, "seven targets, and the raids' branch")
    equal(menu[1].text, "A boss, 3 levels above you")
    equal(menu[1].selected, true)
    equal(menu[2].text, "An enemy 2 levels above you")
    equal(menu[3].text, "An enemy 1 level above you")
    equal(menu[4].text, "An enemy of your level")
    equal(menu.title, "Your target: the enemy this set is for", "the menu says what is picked in it")
    equal(menu[5].text, "A player (PvP)")
    equal(menu[6].text, "A player, survival first")
    equal(menu[7].text, "The enemy you have targeted now (read it)")
    equal(ns.Window.TopWords().prefix, "Target: ", "and the row says what it names")
    equal(_G.LoadoutLabForeverTarget.words:GetText(), "Target: A boss, 3 levels above you")
    near(view.model.weights.spellPen, 0, "a boss with no resistance of its own: spell penetration is worth nothing")
    local _, what = rowOf(ns, "Ring 2")
    equal(what, "Ring of Small Might", "the piercing ring stays in the bag")
    local boss = view.model.now

    -- a mob of your level: fewer misses and glancing blows, less armor, no level resistance
    menu[4].pick()
    Mock.frame()
    view = ns.Window.view
    equal(view.model.target.key, "same")
    equal(view.model.target.armor, 3075)
    check(view.model.now > boss * 1.1, "more lands on a mob of your level: " .. view.model.now .. " against " .. boss)
    equal(_G.LoadoutLabForeverArmor:GetText(), "3075")
    check(Mock.plain(ns.Window.Footer(view)):find("By the model, against a mob of your level:", 1, true), Mock.plain(ns.Window.Footer(view)))
    local same = view.model.now

    -- leaving the armor box as it was changes nothing: the armor is still the preset's
    _G.LoadoutLabForeverArmor.scripts.OnEditFocusLost(_G.LoadoutLabForeverArmor)
    Mock.frame()
    equal(ns.Window.view.model.target.armorFrom, "preset")
    -- an armor of your own: sundered to 1000
    _G.LoadoutLabForeverArmor:SetText("1000")
    _G.LoadoutLabForeverArmor.scripts.OnEnterPressed(_G.LoadoutLabForeverArmor)
    Mock.frame()
    view = ns.Window.view
    equal(view.model.target.armor, 1000)
    equal(view.model.target.armorFrom, "typed")
    near(view.model.target.armorShare, 1000 / 6500)
    check(view.model.now > same, "less armor: more physical damage")
    equal(ns.cdb.targets.all.armor, 1000, "kept with the character")
    -- emptied: the preset's again
    _G.LoadoutLabForeverArmor:SetText("")
    _G.LoadoutLabForeverArmor.scripts.OnEnterPressed(_G.LoadoutLabForeverArmor)
    Mock.frame()
    equal(ns.Window.view.model.target.armor, 3075)
    near(ns.Window.view.model.now, same)

    -- a resistance of your own, to every school: the shocks land for less, and spell penetration is worth something
    _G.LoadoutLabForeverResist:SetText("120")
    _G.LoadoutLabForeverResist.scripts.OnEnterPressed(_G.LoadoutLabForeverResist)
    Mock.frame()
    view = ns.Window.view
    equal(view.model.target.resist.nature, 120)
    equal(view.model.target.resist.fire, 120)
    equal(view.model.target.typedResist, 120)
    equal(_G.LoadoutLabForeverResist:GetText(), "120")
    local shock = (500 + 1.5 / 3.5 * 200) * 1.05 * 0.96 / 6 -- 4% of spells miss a mob of your level
    near(same - view.model.now, shock * 120 * 0.0025, "30% of the shock resisted")
    near(view.model.weights.spellPen, shock * 0.0025, "a point takes a quarter of a per cent of it back")
    _, what = rowOf(ns, "Ring 2")
    equal(what, "Ring of Piercing", "40 spell penetration now beats 4 attack power")
    near(view.model.set - view.model.now, shock * 40 * 0.0025 - 4 * view.model.weights.ap)

    -- another preset: what was typed for the last target goes with it
    Mock.menu(_G.LoadoutLabForeverTarget)[1].pick()
    Mock.frame()
    view = ns.Window.view
    equal(view.model.target.key, "boss")
    equal(view.model.target.resist.nature, 0)
    equal(view.model.target.typedResist, nil)
    near(view.model.now, boss)
    equal(#Mock.errors, 0)
end)

scenario("'/ll target' names the target, takes a preset, an armor and a resistance, and says what spell penetration is worth", function()
    local ns = start(nil, function(state)
        enhancement(state)
    end)
    open()
    Mock.slash("target")
    check(printed("Against a boss:"), "the head line")
    check(printed("Target: 3 levels above you - 9% of swings and 17% of spells miss."), "its level")
    check(printed("Armor 3731 (the usual for its level): stops 40.4% of physical damage (Classic's rule)."), "its armor")
    check(printed("No resistance of its own - its level alone resists 6% of a spell, which no spell penetration removes: spell penetration is worth nothing here."),
        "its resistance")
    Mock.slash("target +1")
    equal(ns.Loadout.Target(60).key, "up1")
    check(printed("Target: 1 level above you - 5.2% of swings and 5% of spells miss."), "one level up")
    Mock.slash("target same")
    check(printed("Target: your level - 5% of swings and 4% of spells miss."), "your level")
    Mock.slash("target armor 500")
    equal(ns.Loadout.Target(60).armor, 500)
    check(printed("Armor 500 (typed): stops 8.3% of physical damage"), "a typed armor")
    Mock.slash("target armor reset")
    equal(ns.Loadout.Target(60).armor, 3075)
    Mock.slash("target resist nature 100")
    equal(ns.Loadout.Target(60).resist.nature, 100)
    equal(ns.Loadout.Target(60).resist.fire, 0)
    check(printed("Resistance: nature 100 (25% of a spell resisted). Your spell penetration: 0."), "the school it resists")
    check(printed("A point of spell penetration: "), "what a point is worth")
    Mock.slash("target resist 60")
    equal(ns.Loadout.Target(60).resist.fire, 60, "every school")
    equal(ns.Loadout.Target(60).resist.nature, 60, "the one number replaces the one school's")
    Mock.slash("target resist reset")
    equal(ns.Loadout.Target(60).resist.nature, 0)
    Mock.slash("target resist fire 80")
    check(printed("Spell penetration adds nothing: no spell you use is of a school it resists"), "it resists fire, you shock with nature")
    Mock.slash("target armor lots")
    check(printed("'/ll target armor <number>' or '... armor reset'."), "a wrong armor")
    Mock.slash("target resist lots")
    check(printed("'/ll target resist <number>' (every school)"), "a wrong resistance")
    Mock.slash("target dragon")
    check(printed("'/ll target boss | +2 | +1 | same | pvp | survival | mine'"), "the usage")
    Mock.slash("target boss")
    Mock.slash("model")
    check(printed("Melee damage, against a boss:"), "'/ll model' names the target")
    check(printed("Target: 3 levels above you"), "and its numbers")
    Mock.slash("diag")
    local report = _G.LoadoutLabForeverDB.report
    equal(report.model.target.key, "boss")
    equal(report.model.targetNumbers.meleeMiss, 9)
    -- a role with no model: the target is said, and that it changes nothing
    ns.Loadout.SetRole("regen")
    Mock.slash("target +2")
    check(printed("No model for the role in use: the target changes nothing there."), "no model")
end)

scenario("'your target' is what the client tells of the enemy you have targeted - and the usual where it tells nothing", function()
    local ns, state = start(nil, function(state)
        enhancement(state)
    end)
    local target
    _G.UnitExists = function(unit) return unit == "target" and target ~= nil end
    _G.UnitCanAttack = function() return target ~= nil and not target.friend end
    _G.UnitName = function(unit) return unit == "target" and target.name or state.name end
    _G.UnitLevel = function(unit) return unit == "target" and target.level or state.level end
    _G.UnitArmor = function() return target.armor, target.armor end
    _G.UnitResistance = function(_, school)
        if target.resist == nil then
            return nil
        end
        return 0, target.resist[school] or 0
    end
    open()
    Mock.slash("target mine")
    check(printed("Target an enemy first."), "no target")
    equal(ns.Loadout.Target(60).key, "boss", "nothing changed")

    target = { name = "Ragnaros", level = -1, armor = 4000, resist = { [2] = 200 } }
    Mock.slash("target mine")
    Mock.frame()
    check(printed("Target read: Ragnaros. Armor 4000. Its resistances were told."), "what was read")
    local spec = ns.Window.view.model.target
    equal(spec.key, "mine")
    equal(spec.label, "Ragnaros")
    equal(spec.offset, 3, "a skull: three levels up")
    equal(spec.armor, 4000)
    equal(spec.armorFrom, "target")
    equal(spec.resist.fire, 200)
    equal(spec.resist.nature, 0)
    local menu = Mock.menu(_G.LoadoutLabForeverTarget)
    equal(menu[7].text, "Your target: Ragnaros")
    equal(menu[7].selected, true)
    check(Mock.plain(ns.Window.Footer(ns.Window.view)):find("against Ragnaros:", 1, true), "the footer names it")
    Mock.slash("target")
    check(printed("Armor 4000 (told by the client): stops"), "where the armor is from")
    -- your own number still goes over what was told
    Mock.slash("target armor 1500")
    equal(ns.Loadout.Target(60).armor, 1500)
    equal(ns.Loadout.Target(60).resist.fire, 200, "the rest stays the target's")

    -- the client tells a level and nothing else: the usual armor of that level, no resistance
    target = { name = "Defias Thug", level = 62, armor = 0 }
    menu[7].pick()
    Mock.frame()
    spec = ns.Window.view.model.target
    equal(spec.label, "Defias Thug")
    equal(spec.offset, 2)
    equal(spec.armor, math.floor(51.25 * 62 + 0.5), "not told: the usual for two levels up")
    equal(spec.armorFrom, "preset")
    equal(spec.resist.fire, 0)
    equal(ns.cdb.targets.all.mine.told.armor, false)
    equal(ns.cdb.targets.all.mine.told.resist, false)
    Mock.slash("target read")
    check(printed("The client did not tell its armor: the usual for its level is assumed"), "said so")
    check(printed("The client did not tell its resistances: none assumed"), "and the resistances")

    -- a mob below you counts as your level; a secret name gets a plain label
    target = { name = Mock.secret(), level = 40, armor = 900, resist = {} }
    Mock.slash("target mine")
    equal(ns.Loadout.Target(60).offset, 0)
    equal(ns.Loadout.Target(60).label, "your target, level 40")
    equal(ns.Loadout.Target(60).armor, 900)

    -- a friend, or a fight: nothing is read
    target = { name = "Thrall", level = 60, armor = 100, friend = true }
    Mock.slash("target mine")
    equal(ns.Loadout.Target(60).armor, 900, "a friend is no target")
    target.friend = nil
    state.combat = true
    Mock.slash("target mine")
    check(printed("Out of combat only"), "not in a fight")
    equal(ns.Loadout.Target(60).armor, 900)
    state.combat = false
    equal(#Mock.errors, 0)
    _G.UnitExists, _G.UnitCanAttack, _G.UnitArmor, _G.UnitResistance = nil, nil, nil, nil
end)

scenario("the client's own armor rule and your spell penetration from the sheet are used where the client has them", function()
    local ns = start(nil, function(state)
        enhancement(state)
    end)
    _G.C_PaperDollInfo = { GetArmorEffectiveness = function(armor, level)
        return armor / (armor + 5000 + level) -- not Classic's
    end }
    _G.GetSpellPenetration = function() return 35 end
    open()
    local view = ns.Window.view
    near(view.model.target.armorShare, 3731 / (3731 + 5060))
    near(view.model.target.classicShare, 3731 / 9231)
    equal(view.model.target.armorRule, "the client's")
    equal(view.model.state.spellPen, 35)
    equal(ns.cdb.rates.sheet.spellPen, 35)
    _G.C_PaperDollInfo, _G.GetSpellPenetration = nil, nil
end)

scenario("a role without a model shows no target: nothing there is against one", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        Mock.wear(1, 1001)
    end)
    open()
    equal(ns.Window.view.model, nil)
    equal(_G.LoadoutLabForeverTarget:IsShown(), true, "the row is there, and names the role")
    equal(ns.Window.TopWords().target, "Melee")
    equal(_G.LoadoutLabForeverArmor:IsShown(), false)
    equal(_G.LoadoutLabForeverResist:IsShown(), false)
end)


------------------------------------------------------------------------
-- Mana: half paced, half flat out
------------------------------------------------------------------------
scenario("the number is half what mana lets you do over a fight and half what you do flat out", function()
    local ns = start()
    equal(ns.Model.PACED_SHARE, 0.5)
    local value = (500 + 1.5 / 3.5 * 200) * 1.05 * 0.83
    -- no mana at all: nothing in the paced half, every cooldown in the other
    local dry = ns.Model.Dps("melee", modelState(), { EARTH_SHOCK })
    near(partOf(dry, "Earth Shock").uses, (0 + 1 / 6) / 2)
    near(dry.total, 106.575 + value / 12)
    near(partOf(dry, "Swings").amount, 106.575, "what costs no mana is the same in both halves")
    -- mana to spare: both halves the same
    near(ns.Model.Dps("melee", modelState({ manaMax = 18000 }), { EARTH_SHOCK }).total, 106.575 + value / 6)
    -- a healer short of mana: a point of healing counts in the flat-out half in full
    local wave = { name = "Healing Wave", kind = "heal", flat = 1700, over = 0, cast = 3, cooldown = 0, cost = 600, power = "mana" }
    local state = modelState({ manaMax = 3600, mp5Casting = 50 }) -- 30 mana a second: a wave every 20 sec
    local each = (1700 + 3 / 3.5 * 500) * 1.05
    local found = ns.Model.Weights("healer", state, { wave })
    near(found.total, each * (30 / 600 + 1 / 3) / 2)
    near(found.weights.healing, 3 / 3.5 * 1.05 * (30 / 600 + 1 / 3) / 2)
    near(found.weights.mp5Casting, each / 5 / 600 / 2, "regen counts in the paced half alone")
    check(found.weights.mp5Casting / found.weights.healing < 3, "a point of mana per 5 is worth about two of healing, not twelve: "
        .. found.weights.mp5Casting / found.weights.healing)
    ns.Model.PACED_SHARE = 1
    check(ns.Model.Weights("healer", state, { wave }).weights.mp5Casting / ns.Model.Weights("healer", state, { wave }).weights.healing > 10,
        "paced by mana alone, regen is worth twelve of healing: what made the wrong pick")
end)

scenario("a healer short of mana still takes +21 healing over 11 Spirit", function()
    local HEAL, SPI = "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_SPIRIT_SHORT"
    local function healer(pacedShare)
        local ns = start(nil, function(state)
            enhancement(state, { manaMax = 4000, regenCasting = 13.4, healing = 200 })
            state.sheet.castingShare = 0.58 -- his: more than half of Spirit's regen runs on while casting
            state.spells = { { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 560 } }
            item(state, 1001, "Charm of Might and Spirit", "INVTYPE_TRINKET", { [STR] = 11, [SPI] = 11 })
            item(state, 1002, "Charm of Mending", "INVTYPE_TRINKET", { [HEAL] = 21 })
            item(state, 1003, "Dull Charm", "INVTYPE_TRINKET", {})
            Mock.wear(13, 1003)
            Mock.wear(14, 1003)
            Mock.carry(0, 1, 1001)
            Mock.carry(0, 2, 1002)
        end)
        if pacedShare then
            ns.Model.PACED_SHARE = pacedShare
        end
        ns.Loadout.SetRole("healer")
        open()
        local worth = {}
        for _, row in ipairs(ns.Window.view.rows) do
            if row.pick and row.slot >= 13 and row.slot <= 14 then
                worth[row.pick.piece.name] = row.pickScore
            end
        end
        return worth
    end
    local worth = healer()
    check(worth["Charm of Mending"] and worth["Charm of Might and Spirit"], "both are better than a dull charm")
    check(worth["Charm of Mending"] > 2 * worth["Charm of Might and Spirit"],
        "21 healing is worth well more than 11 Spirit: " .. tostring(worth["Charm of Mending"]) .. " against " .. tostring(worth["Charm of Might and Spirit"]))
    -- (paced by mana alone it was the other way round: his report)
    worth = healer(1)
    check(worth["Charm of Might and Spirit"] > worth["Charm of Mending"], "mana alone: Spirit first")
end)

scenario("the healing-and-damage wording of a green line gives both", function()
    local ns = start()
    local read = ns.Items.Build({ equipLoc = "INVTYPE_TRINKET" }, {},
        { { leftText = "Charm" }, { leftText = "Equip: Increases healing done by up to 21 and damage done by up to 7 for all magical spells and effects." } })
    equal(read.flat.healing, 21)
    equal(read.flat.spellDamage, 7)
    equal(#(read.uncounted or {}), 0)
end)

------------------------------------------------------------------------
-- Against a player: what you do before you die
------------------------------------------------------------------------
scenario("your effective health is your health over what your armor lets through of the half that is physical", function()
    local ns = start()
    local state = modelState({ health = 5000, armor = 3000 })
    near(ns.Model.Ehp(state), 5000 / (1 - 0.5 * 3000 / 8500))
    near(ns.Model.Ehp(modelState({ health = 5000, armor = 0 })), 5000)
    equal(ns.Model.Ehp(modelState()), 0, "health not told: nothing to measure")
    equal(ns.Model.Apply(state, { health = 300, armor = 200 }).health, 5300)
    equal(ns.Model.Apply(state, { health = 300, armor = 200 }).armor, 3200)

    -- the measure: damage x effective health; survival first: x effective health again
    local ehp = ns.Model.Ehp(state)
    near(ns.Model.Measure("melee", state, {}).measure, 106.575, "survival not counted: the damage alone")
    near(ns.Model.Measure("melee", state, {}, 1).measure / 1000, 106.575 * ehp / 1000)
    near(ns.Model.Measure("melee", state, {}, 2).measure / 1e6, 106.575 * ehp * ehp / 1e6)
    near(ns.Model.Measure("melee", modelState(), {}, 1).measure, 106.575, "no health told: the damage alone")
    equal(ns.Model.Measure("tank", state, {}, 1), nil)

    -- a point of health: its share of your health, of your damage
    local weights = ns.Model.Weights("melee", state, {}, 1).weights
    near(weights.health, 106.575 / 5000, "1% more health = 1% more of the number")
    near(weights.armor, 106.575 * (ns.Model.Ehp(ns.Model.Apply(state, { armor = 100 })) - ehp) / (100 * ehp))
    check(weights.armor > 0 and weights.armor < weights.health, "a point of armor is worth less than a point of health")
    near(ns.Model.Weights("melee", state, {}, 2).weights.health, 2 * 106.575 / 5000, "survival first: double")
    equal(ns.Model.Weights("melee", state, {}).weights.health, nil, "against a mob health is not weighed")
    equal(ns.Model.Weights("melee", modelState(), {}, 1).weights.health, nil, "nor where your health was not told")

    -- a player takes no glancing blows
    local player = ns.Model.Target({ offset = 0, armor = 2500, player = true }, 60)
    equal(player.glance, 0)
    equal(player.player, true)
    near(ns.Model.Tables(modelState({ hit = 0, target = player })).white, 1 - 0.05 - 0.05 + 0.2)
end)

scenario("against a player a set is what you do before you die: stamina beats attack power there, and not against a boss", function()
    local STA = "ITEM_MOD_STAMINA_SHORT"
    local ns = start(nil, function(state)
        enhancement(state, { health = 5000, armor = 3000 })
        item(state, 1001, "Ring of Small Might", "INVTYPE_FINGER", { [AP] = 4 })
        item(state, 1002, "Ring of Might", "INVTYPE_FINGER", { [AP] = 100 })
        item(state, 1003, "Ring of the Ox", "INVTYPE_FINGER", { [STA] = 20 })
        item(state, 1004, "Ring of the Mule", "INVTYPE_FINGER", { [STA] = 10 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
        Mock.carry(0, 3, 1004)
    end)
    open()
    local function rings()
        local names = {}
        for _, row in ipairs(ns.Window.view.rows) do
            if row.pick and (row.slot == 11 or row.slot == 12) then
                names[#names + 1] = row.pick.piece.name
            end
        end
        table.sort(names)
        return table.concat(names, " + ")
    end
    -- a boss: damage alone - the attack power ring, and the next best thing for damage
    equal(rings(), "Ring of Might + Ring of Small Might")
    equal(ns.Window.view.model.survival, nil)
    equal(ns.Window.view.model.weights.health, nil)

    Mock.menu(_G.LoadoutLabForeverTarget)[5].pick()
    Mock.frame()
    local view = ns.Window.view
    equal(view.model.target.key, "player")
    equal(view.model.target.label, "a player")
    equal(view.model.target.player, true)
    equal(view.model.target.armor, 2500, "a guess between cloth and plate")
    equal(_G.LoadoutLabForeverArmor:GetText(), "2500")
    equal(view.model.survival.power, 1)
    near(view.model.survival.ehpNow, 5000 / (1 - 0.5 * 3000 / 8500))
    near(view.model.weights.health, view.model.now / 5000)
    -- 20 Stamina = 200 health (10 a point on this sheet) = 4% more of what you do, 10 Stamina 2%; 100 attack power about 3%
    equal(rings(), "Ring of Might + Ring of the Ox", "Stamina in one finger, attack power still in the other")
    local dps, s = view.model, view.model.survival
    near(s.ehpSet / s.ehpNow, 5200 / 5000)
    near(s.gain, (dps.set / dps.now) * (5200 / 5000) - 1, "what the two together come to")
    equal(Mock.plain(ns.Window.Summary(view)), "2 changes: " .. ns.Window.Number(dps.now) .. " -> " .. ns.Window.Number(dps.set) .. " DPS, effective health "
        .. ns.Window.Number(s.ehpNow) .. " -> " .. ns.Window.Number(s.ehpSet) .. ": +" .. ns.Window.Number(s.gain * 100) .. "% damage before you die")
    check(Mock.plain(ns.Window.Footer(view)):find("against a player:", 1, true), "the footer names the target")

    -- survival first: health counts double - both fingers go to Stamina
    Mock.menu(_G.LoadoutLabForeverTarget)[6].pick()
    Mock.frame()
    view = ns.Window.view
    equal(view.model.survival.power, 2)
    near(view.model.weights.health, 2 * view.model.now / 5000)
    equal(rings(), "Ring of the Mule + Ring of the Ox")
    check(view.model.set < view.model.now, "less damage a second")
    check(view.model.survival.gain > 0, "and still more done before you die")

    Mock.slash("target")
    check(printed("Against a player, survival first:"), "the head line")
    check(printed("Target: a player of your level - 5% of swings and 4% of spells miss; no glancing blows."), "a player's numbers")
    check(printed("Armor 2500 (a guess between cloth and plate - type the one you fight): stops"), "the armor is a guess, said so")
    check(printed("Survival counts double: the set is measured by what you do before you die. 1% more effective health is worth 2% more damage."), "how survival counts")
    check(printed("Yours: 5000 health, 3000 armor = "), "your own numbers")
    Mock.slash("target pvp")
    equal(ns.Loadout.Target(60).key, "player")
    Mock.slash("target survival")
    equal(ns.Loadout.Target(60).key, "player2")
    Mock.slash("target armor 5000")
    equal(ns.Loadout.Target(60).armor, 5000, "the plate wearer you fight")
    Mock.slash("diag")
    equal(_G.LoadoutLabForeverDB.report.model.survival.power, 2)
    equal(ns.cdb.rates.sheet.health, 5000)
    equal(ns.cdb.rates.sheet.armor, 3000)
    equal(#Mock.errors, 0)
end)

scenario("against a player with your health untold, damage alone is weighed and the target says so", function()
    local ns = start(nil, function(state)
        enhancement(state)
    end)
    ns.Loadout.SetTargetKey("player")
    open()
    equal(ns.Window.view.model.survival, nil)
    equal(ns.Window.view.model.weights.health, nil)
    equal(ns.Window.view.model.target.player, true)
    Mock.slash("target")
    check(printed("Survival is not counted: the client did not tell your health."), "said so")
end)


------------------------------------------------------------------------
-- Consumables
------------------------------------------------------------------------
scenario("a consumable's 'Use:' line gives what it adds and for how long, and what kind it is", function()
    local ns = start()
    local P = ns.Consumes.Parse
    local mongoose = P("Elixir of the Mongoose", { "Elixir of the Mongoose", "Use: Increases Agility by 25 and chance to get a critical hit by 2% for 1 hour." })
    equal(mongoose.kind, "elixir")
    equal(mongoose.flat.agi, 25)
    equal(mongoose.percent.physCrit, 2)
    equal(mongoose.minutes, 60)
    equal(P("Elixir of Giants", { "Use: Increases your Strength by 25 for 1 hour." }).flat.str, 25)
    equal(P("Greater Arcane Elixir", { "Use: Increases spell damage by up to 35 for 1 hour." }).flat.spellDamage, 35)
    local supreme = P("Flask of Supreme Power", { "Use: Increases damage done by magical spells and effects by up to 150 for 2 hours. You can only have the effect of one flask at a time. This effect persists through death." })
    equal(supreme.kind, "flask")
    equal(supreme.flat.spellDamage, 150)
    equal(supreme.minutes, 120)
    equal(P("Flask of Distilled Wisdom", { "Use: Increases the player's maximum mana by 2,000 for 2 hours." }).flat.mana, 2000)
    equal(P("Flask of the Titans", { "Use: Increases the player's maximum health by 1200 for 2 hours." }).flat.health, 1200)
    equal(P("Mageblood Potion", { "Use: Regenerate 12 mana per 5 sec for 1 hour." }).flat.mp5, 12)
    equal(P("Winterfall Firewater", { "Use: Increases your melee attack power by 35 and size for 20 min." }).flat.ap, 35)
    -- food: what being well fed gives, not what the meal restores
    local dumplings = P("Smoked Desert Dumplings", { "Use: Restores 2148 health over 30 sec. Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 20 Strength for 15 min." })
    equal(dumplings.kind, "food")
    equal(dumplings.flat.str, 20)
    equal(dumplings.flat.health, nil, "the meal's own health is not a buff")
    equal(dumplings.minutes, 15)
    local sagefish = P("Sagefish Delight", { "Use: Restores 840 health and 1260 mana over 30 sec. Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 6 Mana every 5 seconds for 15 min." })
    equal(sagefish.flat.mp5, 6)
    local both = P("Spiced Chili Crab", { "Use: Restores 1 health. If you spend at least 10 seconds eating you will become well fed and gain 12 Stamina and Spirit for 15 min." })
    equal(both.flat.sta, 12)
    equal(both.flat.spi, 12)
    equal(P("Dry Bread", { "Use: Restores 61 health over 18 sec. Must remain seated while eating." }, 5), nil, "food with no buff")
    local stew = P("Odd Stew", { "Use: Restores 1200 health over 30 sec and 20 mana every 5 sec while eating. If you spend at least 10 seconds eating you will become well fed and gain 10 Stamina for 15 min." })
    equal(stew.flat.sta, 10)
    equal(stew.flat.mp5, nil, "what the meal itself restores is not the buff")
    equal(P("Odd Pie", { "Use: Restores 500 health over 20 sec. Also increases your Spirit by 9 for 20 min." }, 5).flat.spi, 9,
        "a food that words its bonus another way is read whole")
    equal(P("Quick Tonic", { "Use: Increases your Strength by 30 for 2 min." }), nil, "under five minutes: not a kit")
    -- on the weapon
    local oil = P("Brilliant Wizard Oil", { "Use: While applied to target weapon it increases spell damage by up to 36 and increases the chance to get a critical strike with spells by 1%. Lasts for 30 minutes." })
    equal(oil.kind, "weapon")
    equal(oil.flat.spellDamage, 36)
    equal(oil.percent.spellCrit, 1)
    equal(oil.minutes, 30)
    local mana = P("Brilliant Mana Oil", { "Use: While applied to target weapon it restores 12 mana to the caster every 5 seconds and increases the effect of healing spells by up to 25. Lasts for 30 minutes." })
    equal(mana.flat.mp5, 12)
    equal(mana.flat.healing, 25)
    local stone = P("Dense Sharpening Stone", { "Use: Increase sharp weapon damage by 8 for 30 minutes." })
    equal(stone.kind, "weapon")
    equal(stone.flat.weaponDamage, 8)
    equal(P("Elemental Sharpening Stone", { "Use: Increase critical chance on a melee weapon by 2% for 30 minutes." }).percent.physCrit, 2)
    local scroll = P("Scroll of Agility IV", { "Use: Increases the target's Agility by 17 for 30 min." })
    equal(scroll.kind, "scroll")
    equal(scroll.flat.agi, 17)
    equal(P("Oil of Odd Name", { "Use: Increases Agility by 5 for 30 min." }, 9).kind, "weapon", "Wowhead's kind decides where the words do not")
    equal(P("Odd Draught", { "Use: Increases all stats by 10 for 1 hour." }).flat.spi, 10)
    equal(P("Odd Draught", { "Use: Increases Strength and Stamina by 15 for 1 hour." }).flat.sta, 15)
    -- not a lasting bonus
    local heal = P("Major Healing Potion", { "Use: Restores 1050 to 1750 health. (2 Min Cooldown)" }, 1)
    equal(heal.kind, "healing", "a healing potion: something to carry, no lasting bonus")
    equal(heal.health, 1400)
    equal(heal.cooldown, 120)
    equal(next(heal.flat), nil)
    equal(P("Odd Healing Potion", { "Use: Restores 700 health." }, 1).health, 700)
    local slow = P("Troll's Blood", { "Use: Restores 600 health over 1 min." }, 1)
    check(not slow or slow.kind ~= "healing", "health over a while is no healing potion")
    local slower = P("Odd Salve", { "Use: Restores 700 to 900 health over 21 sec." }, 1)
    check(not slower or slower.kind ~= "healing", "nor a range of it over a while")
    local both = P("Major Rejuvenation Potion", { "Use: Restores 1440 to 1760 mana and health." }, 1)
    equal(both.kind, "potion", "mana and health: the mana potion's side of it, as before")
    local stone = P("Odd Stone", { "Use: Restores 800 to 1200 health at the cost of your next breath." }, 1)
    check(not stone or stone.kind ~= "healing", "paid for: none")
    equal(P("Major Mana Potion", { "Use: Restores 1350 to 2250 mana." }).kind, "potion", "a mana potion is the model's")
    equal(P("Mighty Rage Potion", { "Use: Increases Rage by 45 to 75 and increases Strength by 60 for 20 sec." }), nil, "20 seconds is no kit")
    equal(P("Hearthstone", { "Use: Returns you to Orgrimmar. Speak to an Innkeeper in a different place to change your home location." }), nil)
    equal(P("Odd Thing", { "Use: Makes you glow for 1 hour." }), nil, "nothing this file reads: nothing counted")
    equal(P("Helm", { "Equip: Increases Agility by 25 for 1 hour." }), nil, "no 'Use:' line")
    equal(P("x", nil), nil)
end)

scenario("of the consumables one food, one flask, one weapon buff - and no two elixirs that raise the same stat", function()
    local ns = start()
    local function one(id, kind, flat, gain, on)
        return { id = id, parsed = { kind = kind, flat = flat, percent = {} }, gain = gain, on = on }
    end
    local picks = ns.Consumes.Choose({
        one(1, "food", { str = 20 }, 4),
        one(2, "food", { agi = 10 }, 2),
        one(3, "flask", { health = 1200 }, 0),            -- adds nothing: not picked
        one(4, "elixir", { agi = 25 }, 6),
        one(5, "elixir", { agi = 15 }, 3),                -- Agility again: does not stack
        one(6, "elixir", { str = 25 }, 5),
        one(7, "scroll", { agi = 17 }, 3.5),              -- a scroll is its own kind: with the elixir
        one(8, "scroll", { agi = 10 }, 2),
        one(9, "weapon", { weaponDamage = 8 }, 1),
        one(10, "weapon", { weaponDamage = 6 }, 0.5),
        one(11, "elixir", { ap = 35, str = 1 }, 4.5),     -- shares Strength with the one taken before it
        one(12, "scroll", { str = 17 }, 0.75),            -- a second scroll, of another stat: with the first
    })
    local ids = {}
    for _, pick in ipairs(picks) do ids[#ids + 1] = pick.id end
    equal(table.concat(ids, ","), "4,6,1,7,9,12", "the best first")
    -- what is on already keeps its place: a better food is not proposed over the one you ate
    picks = ns.Consumes.Choose({ one(1, "food", { str = 20 }, 4), one(2, "food", { agi = 10 }, 0, true) })
    equal(#picks, 1)
    equal(picks[1].id, 2)
end)

-- the list of the game's consumables, as Data\Consumes.lua has it: { id, sub, need, kind, name index, zone }
local function consumables(ns, list, names, zones)
    local entries = {}
    for _, one in ipairs(list) do
        entries[#entries + 1] = table.concat({ one[1], one.sub or 2, one.need or 0, one.side or 0, one.classes or 0, one.kind or "c", one.name or 0, one.zone or 0 }, ",")
    end
    ns.ConsumeData = { count = #entries, names = names or {}, zones = zones or {}, items = table.concat(entries, ";") }
    ns.Consumes.Forget()
end

local function potion(state, id, name, use, more)
    return item(state, id, name, "", {}, { classID = 0, lines = { use }, unknown = more and more.unknown or nil })
end

local KIT = {
    { 13452, name = 1 }, { 9187, name = 1 }, { 9206, name = 1 }, { 20452, sub = 5, name = 2 }, { 13928, sub = 5, name = 2 },
    { 13510, sub = 3, name = 1 }, { 12404, sub = 9, name = 3 }, { 13444, sub = 1 }, { 99001, need = 61 }, { 99002, side = 2 },
    { 99003, classes = 16 }, { 99999 }, { 99004, kind = "r", zone = 2717 },
}
local function kit(state)
    potion(state, 13452, "Elixir of the Mongoose", "Use: Increases Agility by 25 and chance to get a critical hit by 2% for 1 hour.")
    potion(state, 9187, "Elixir of Greater Agility", "Use: Increases Agility by 25 for 1 hour.")
    potion(state, 9206, "Elixir of Giants", "Use: Increases your Strength by 25 for 1 hour.")
    potion(state, 20452, "Smoked Desert Dumplings", "Use: Restores 2148 health over 30 sec. If you spend at least 10 seconds eating you will become well fed and gain 20 Strength for 15 min.")
    potion(state, 13928, "Grilled Squid", "Use: Restores 874 health over 27 sec. If you spend at least 10 seconds eating you will become well fed and gain 10 Agility for 10 min.")
    potion(state, 13510, "Flask of the Titans", "Use: Increases the player's maximum health by 1200 for 2 hours.")
    potion(state, 12404, "Dense Sharpening Stone", "Use: Increase sharp weapon damage by 8 for 30 minutes.")
    potion(state, 13444, "Major Mana Potion", "Use: Restores 1350 to 2250 mana.")
    potion(state, 99001, "Elixir of Later", "Use: Increases your Strength by 900 for 1 hour.")
    potion(state, 99002, "Horde Brew", "Use: Increases your Strength by 900 for 1 hour.")
    potion(state, 99003, "Priest's Brew", "Use: Increases your Strength by 900 for 1 hour.")
    potion(state, 99004, "Brew of the Core", "Use: Increases your Strength by 900 for 1 hour.") -- from Molten Core: not open
end

scenario("the kit's consumables: each weighed by what it adds on top of the set, the best of each kind, and the number with them all", function()
    local ns, state = start(nil, function(state)
        enhancement(state)
        kit(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [AP] = 20 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [AP] = 60 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 5, 9206, { count = 3 })
        Mock.carry(0, 6, 9206, { count = 2 })
    end)
    consumables(ns, KIT, { "Alchemy", "Cooking", "Blacksmithing" })
    open()
    local view = ns.Window.view
    local consumes = view.consumes
    local names = {}
    for _, pick in ipairs(consumes.picks) do names[#names + 1] = pick.name end
    -- 25 Strength is 50 attack power on this sheet, 20 is 40; 25 Agility gives no attack power here, its crit does
    equal(table.concat(names, ", "), "Elixir of the Mongoose, Elixir of Giants, Smoked Desert Dumplings", "the one that adds the most first")
    local apiece, percrit = view.model.weights.ap, view.model.weights.meleeCrit
    -- (the weights are a point's worth as you stand; the kit is weighed with the set on, a shade more)
    local function about(actual, expected, message)
        check(actual >= expected * 0.999 and actual < expected * 1.04, message .. ": " .. tostring(actual) .. " against " .. tostring(expected))
    end
    about(consumes.picks[1].gain, (25 * 0.05 + 2) * percrit, "25 Agility's crit and 2% more")
    about(consumes.picks[2].gain, 50 * apiece, "25 Strength")
    about(consumes.picks[3].gain, 40 * apiece, "the food's 20 Strength")
    equal(consumes.picks[2].have, 5, "five of them in the bags")
    equal(consumes.picks[3].have, nil)
    equal(consumes.picks[2].source, "Crafted: Alchemy")
    equal(consumes.picks[3].source, "Crafted: Cooking")
    equal(consumes.picks[3].kind, "food")
    -- all on together, worked out whole
    check(view.model.set > view.model.now, "the set changes a helm")
    near(consumes.base, view.model.set, "weighed on top of the SET, not of what is on")
    -- all three on: a little more than their sum, since crit and attack power feed each other
    local sum = 90 * apiece + 3.25 * percrit
    check(consumes.total - consumes.base > sum and consumes.total - consumes.base < sum * 1.06,
        "worked out whole: " .. (consumes.total - consumes.base) .. " against a sum of " .. sum)
    -- not in the kit: the other Agility elixir, the lesser food, a flask of health against a boss, a stone
    -- that would take Windfury's place, a mana potion, and what is not yours to use
    equal(#consumes.picks, 3)
    equal(consumes.waiting, 0)
    equal(_G.LoadoutLabForeverDB.consumes.items[13444].kind, "potion", "the mana potion is the model's, not a pick")
    equal(_G.LoadoutLabForeverDB.consumes.items[99999], false, "an id the game does not have")
    equal(_G.LoadoutLabForeverDB.consumes.items[99001], nil, "above your level: not even asked")
    equal(_G.LoadoutLabForeverDB.consumes.items[99004], nil, "from a raid that is not open: not in the game, not asked")
    equal(_G.LoadoutLabForeverDB.consumes.items[13452].flat.agi, 25, "what was read is kept with the settings")

    -- the strip
    equal(ns.Window.consumes[1]:IsShown(), true)
    equal(ns.Window.consumes[2].icon.alpha, 1, "one you carry")
    equal(ns.Window.consumes[1].icon.alpha, 0.6, "one you do not: stepped back")
    equal(ns.Window.consumes[4]:IsShown(), false)
    equal(Mock.plain(ns.Window.ConsumeNote(view)), ns.Window.Number(consumes.total) .. " DPS (+" .. ns.Window.Number(consumes.total - consumes.base) .. ")")
    local first = ns.Window.consumes[2]
    first.scripts.OnEnter(first)
    equal(_G.GameTooltip.link, "item:9206")
    local lines = table.concat(_G.GameTooltip.lines, " / ")
    check(lines:find("Adds " .. ns.Window.Number(consumes.picks[2].gain) .. " DPS", 1, true), lines)
    check(lines:find("You carry 5.", 1, true), lines)
    local second = ns.Window.consumes[3]
    second.scripts.OnEnter(second)
    check(table.concat(_G.GameTooltip.lines, " / "):find("You carry none. Crafted: Cooking", 1, true), "where to get one")

    Mock.slash("consumes")
    check(printed("With these on top of the set:"), "the head line")
    check(printed("Elixir of Giants (elixir) - you carry 5"), "what you carry")
    check(printed("Smoked Desert Dumplings (food) - Crafted: Cooking"), "where one comes from")
    Mock.slash("diag")
    local report = _G.LoadoutLabForeverDB.report.consumes
    equal(report.entries, 13)
    equal(report.picks[2].name, "Elixir of Giants")
    equal(report.picks[2].flat.str, 25)
    equal(#Mock.errors, 0)

    -- what is on you already is in your numbers: named, counted for nothing more
    state.auras = { "Elixir of the Mongoose", "Well Fed" }
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    consumes = ns.Window.view.consumes
    names = {}
    for _, pick in ipairs(consumes.picks) do names[#names + 1] = pick.name .. (pick.on and " (on)" or "") end
    table.sort(names)
    equal(table.concat(names, ", "), "Elixir of Giants, Elixir of the Mongoose (on)", "well fed already: no food is proposed")
    for _, pick in ipairs(consumes.picks) do
        if pick.on then
            equal(pick.gain, 0, "what is on adds nothing more")
        end
    end
    equal(consumes.fed, true)
    about(consumes.total - consumes.base, 50 * ns.Window.view.model.weights.ap, "only the elixir you have not drunk adds")
    local on
    for _, button in ipairs(ns.Window.consumes) do
        if button.pick and button.pick.on then on = button end
    end
    on.scripts.OnEnter(on)
    check(table.concat(_G.GameTooltip.lines, " / "):find("On you already: it is in your numbers.", 1, true), "said on its tooltip")
end)

scenario("a stone on the weapon is picked only where it beats Windfury; a caster's oil is simply the best one", function()
    local ns = start(nil, function(state)
        enhancement(state)
        potion(state, 12404, "Dense Sharpening Stone", "Use: Increase sharp weapon damage by 8 for 30 minutes.")
        potion(state, 99100, "Stone of Legend", "Use: Increase sharp weapon damage by 900 for 30 minutes.")
    end)
    consumables(ns, { { 12404, sub = 9 } })
    open()
    equal(#ns.Window.view.consumes.picks, 0, "8 damage a swing is no match for Windfury")
    equal(Mock.plain(ns.Window.ConsumeNote(ns.Window.view)), "no consumable adds to this")
    consumables(ns, { { 12404, sub = 9 }, { 99100, sub = 9 } })
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    local consumes = ns.Window.view.consumes
    equal(consumes.picks[1].name, "Stone of Legend")
    local view = ns.Window.view
    local fury = partOf(view.model, "Windfury").amount
    check(consumes.picks[1].gain > 0, "it adds more than Windfury did")
    near(consumes.total - consumes.base, consumes.picks[1].gain, "one pick: the total is its gain")
    check(fury > 0, "Windfury was in the set's number")
    -- with Windfury switched off there is nothing to give up
    Mock.slash("ability windfury off")
    Mock.frame()
    names = {}
    for _, pick in ipairs(ns.Window.view.consumes.picks) do names[#names + 1] = pick.name end
    equal(names[1], "Stone of Legend")
    check(ns.Window.view.consumes.picks[1].gain > consumes.picks[1].gain, "worth more with no Windfury to lose")
end)

scenario("the game is asked about consumables it does not know yet, a few at a time, and the kit fills in", function()
    local ns, state = start(nil, function(state)
        enhancement(state)
        potion(state, 9206, "Elixir of Giants", "Use: Increases your Strength by 25 for 1 hour.", { unknown = true })
        for id = 5001, 5040 do
            potion(state, id, "Brew " .. id, "Use: Increases your Strength by 1 for 1 hour.", { unknown = true })
        end
    end)
    local list = { { 9206 } }
    for id = 5001, 5040 do list[#list + 1] = { id } end
    consumables(ns, list)
    open()
    local consumes = ns.Window.view.consumes
    equal(#consumes.picks, 0)
    equal(state.infoAsks, 30, "thirty in one go, not all forty-one")
    check(consumes.waiting >= 30, "waiting for the game")
    check(Mock.plain(ns.Window.ConsumeNote(ns.Window.view)):find("asking the game about", 1, true), "said beside the strip")
    Mock.slash("consumes")
    check(printed("Asking the game about"), "and by the command")
    Mock.answer(9206)
    Mock.frame()
    equal(ns.Window.view.consumes.picks[1].name, "Elixir of Giants", "its answer came: it is in the kit")
    equal(_G.LoadoutLabForeverDB.consumes.build, "1.60.1 71309", "kept under the game's build")
    -- an item the game says it cannot tell about is set aside
    Mock.fire("GET_ITEM_INFO_RECEIVED", 5001, false)
    equal(_G.LoadoutLabForeverDB.consumes.items[5001], false)
    equal(#Mock.errors, 0)
end)

scenario("a round of answers about consumables makes one new kit, half a second after the first - not one for each", function()
    local timers = {}
    _G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    local ns, state = start(nil, function(state)
        enhancement(state)
        for id = 5001, 5010 do
            potion(state, id, "Brew " .. id, "Use: Increases your Strength by " .. (id - 5000) .. " for 1 hour.", { unknown = true })
        end
    end)
    local list = {}
    for id = 5001, 5010 do list[#list + 1] = { id } end
    consumables(ns, list)
    open()
    local computes = ns.Loadout.stats.computes
    for id = 5001, 5010 do
        Mock.answer(id)
    end
    Mock.frame()
    equal(#timers, 1, "one timer for the ten answers")
    equal(timers[1].delay, 0.5)
    equal(ns.Loadout.stats.computes, computes, "nothing worked out again yet")
    timers[1].fn()
    Mock.frame()
    equal(ns.Loadout.stats.computes, computes + 1, "once, when they have come")
    equal(ns.Window.view.consumes.picks[1].name, "Brew 5010", "the best of the ten")
    equal(#ns.Window.view.consumes.picks, 1, "ten Strength brews do not stack")
    -- the next round gets a timer of its own
    state.items[5001].unknown = true
    Mock.fire("GET_ITEM_INFO_RECEIVED", 5001, true)
    equal(#timers, 1, "(an answer nobody waits for starts nothing)")
    _G.C_Timer = nil
end)

scenario("what a consumable gives is read once and kept: the next session asks nothing, a new build reads again", function()
    local saved = { schema = 1, consumes = { build = "1.60.1 71309", format = 5, items = {
        [9206] = { kind = "elixir", flat = { str = 25 }, percent = {}, minutes = 60, name = "Elixir of Giants", icon = 134400 },
    } } }
    local ns, state = start({ saved = saved }, function(state)
        enhancement(state)
        potion(state, 9206, "Elixir of Giants", "Use: Increases your Strength by 99 for 1 hour.")
    end)
    consumables(ns, { { 9206 } })
    open()
    equal(ns.Window.view.consumes.picks[1].parsed.flat.str, 25, "the kept reading, not the tooltip's 99")
    equal(state.infoAsks or 0, 0, "and the game was asked nothing")
    -- a new build: read afresh
    saved.consumes.build = "1.60.0 70000"
    ns = start({ saved = saved }, function(state)
        enhancement(state)
        potion(state, 9206, "Elixir of Giants", "Use: Increases your Strength by 99 for 1 hour.")
    end)
    consumables(ns, { { 9206 } })
    open()
    equal(ns.Window.view.consumes.picks[1].parsed.flat.str, 99)
end)

scenario("against a player a flask of health is in the kit; a role without a model has no kit", function()
    local ns = start(nil, function(state)
        enhancement(state, { health = 5000, armor = 3000 })
        kit(state)
    end)
    consumables(ns, KIT, { "Alchemy", "Cooking", "Blacksmithing" })
    ns.Loadout.SetTargetKey("player")
    open()
    local view = ns.Window.view
    local names = {}
    for _, pick in ipairs(view.consumes.picks) do names[pick.name] = pick end
    check(names["Flask of the Titans"], "1200 health is 24% more to get through")
    near(names["Flask of the Titans"].gain, 1200 / 5000 * view.model.set, "said as damage: its share of your health, of your number")
    check(Mock.plain(ns.Window.ConsumeNote(view)):find("% before you die", 1, true), Mock.plain(ns.Window.ConsumeNote(view)))
    check(view.consumes.measureGain > 0.24, "all together: more than the flask alone")
    Mock.slash("consumes")
    check(printed("% more before you die"), "the command says it too")

    ns.Loadout.SetRole("regen")
    Mock.frame()
    equal(ns.Window.view.consumes, nil)
    equal(ns.Window.consumes[1]:IsShown(), false)
    Mock.slash("consumes")
    check(printed("Consumables are weighed by the model, and there is none for Mana regen (in combat) here"), "said so")
end)

------------------------------------------------------------------------
-- 2026-12-19: "suggesting brilliant mana oil (Not in game yet - zg itme)" and "i don't think the healing
-- consume suggestions are right, there is a 44 healing food, spirit drink/alchohol, +healing elixirs and
-- such, +25 spirit + 2% crit". His saved file: every elixir and flask down as giving nothing - the client
-- writes an hour as "1 |4hour:hrs;" - and "gain 44 Healing Power" among the lines nothing was read from.
------------------------------------------------------------------------
scenario("the client's own wording: an hour written '|4hour:hrs;', a cooldown in brackets, 'gain 44 Healing Power'", function()
    local ns = start()
    local P = ns.Consumes.Parse
    local mongoose = P("Elixir of the Mongoose", { "Use: Increases Agility by 25 and chance to get a critical hit by 2% for 1 |4hour:hrs;." }, 2)
    check(mongoose, "an elixir that lasts '1 |4hour:hrs;' is read")
    equal(mongoose.minutes, 60)
    equal(mongoose.flat.agi, 25)
    equal(mongoose.percent.physCrit, 2)
    equal(P("Flask of Supreme Power", { "Use: Increases damage done by magical spells and effects by up to 150 for 2 |4hour:hrs;. You can only have the effect of one flask at a time." }, 3).minutes, 120)
    equal(P("Odd Tonic", { "Use: Increases Strength by 8 for 1.5 |4hour:hrs;." }).minutes, 90, "a length with a point in it")
    -- the cooldown is not how long it lasts
    local short, why = P("Odd Idol", { "Use: Increases Spirit by 72 for 15 sec. (6 |4Min:Min; Cooldown)" })
    equal(short, nil, "fifteen seconds, whatever the cooldown")
    equal(why, "short")
    local stone = P("Dense Weightstone", { "Use: Increase the damage of a blunt weapon by 6 for 30 minutes. (1 |4Sec:Sec; Cooldown)" })
    equal(stone.kind, "weapon")
    equal(stone.flat.weaponDamage, 6)
    equal(stone.minutes, 30)
    -- Forever's meals
    local healing = P("Sunrise Omelette", { "Use: Restores 3,525 mana over 30 sec.  Must remain seated while drinking. If you spend at least 10 sec eating, you will become well fed and gain 44 Healing Power for 15 min. Additionally, experience gained from kills is increased." }, 8)
    equal(healing.kind, "food")
    equal(healing.flat.healing, 44)
    equal(healing.flat.mana, nil, "what the meal restores is not the buff")
    equal(P("Odd Steak", { "Use: Restores 1,673 health over 30 sec.  Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 22 Spell Damage for 15 min." }, 5).flat.spellDamage, 22)
    equal(P("Odd Ribs", { "Use: Restores 1,054 health over 27 sec.  Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 20 Attack Power for 15 min." }, 5).flat.ap, 20)
    equal(P("Odd Soup", { "Use: Restores 1 health. If you spend at least 10 sec eating, you will become well fed and gain 18 Spell Power for 15 min." }, 5).flat.spellPower, 18)
    equal(P("Cleric's Draught", { "Use: Increases Healing Power by 40 for 1 |4hour:hrs;." }, 2).flat.healing, 40)
    local sages = P("Elixir of Sages", { "Use: Increases Spirit by 25 and spell critical strike chance by 2% for 1 |4hour:hrs;." }, 2)
    equal(sages.flat.spi, 25)
    equal(sages.percent.spellCrit, 2)
    equal(sages.kind, "elixir")
    -- nothing read, though it lasts: said so, for the saved file
    local none, reason = P("Odd Thing", { "Use: Makes you glow for 1 |4hour:hrs;." })
    equal(none, nil)
    equal(reason, "nothing")
end)

scenario("a drink is not a meal and not an elixir; a stat it lowers is taken off; Blasted Lands' are one at a time", function()
    local ns = start()
    local P = ns.Consumes.Parse
    local kreeg = P("Kreeg's Stout Beatdown", { "Use: Increases Spirit by 25, but decreases Intelligence by 5 for 15 min.  Smoooooth." }, 8)
    equal(kreeg.kind, "other")
    equal(kreeg.flat.spi, 25)
    equal(kreeg.flat.int, -5, "what it lowers is taken off, not added")
    local stout = P("Stormstout", { "Use: Increases Strength by 4, but decreases Intellect by 5 for 5 min." }, 8)
    equal(stout.flat.str, 4)
    equal(stout.flat.int, -5)
    equal(P("Rumsey Rum Dark", { "Use: Increases Stamina by 10 for 15 min and gets you drunk to boot!" }, 5).kind, "other", "a drink of the food list is no meal")
    equal(P("Odd Pie", { "Use: Restores 500 health over 20 sec. Also increases your Spirit by 9 for 20 min." }, 5).kind, "food")
    equal(P("Gizzard Gum", { "Use: Increases Spirit by 25 when consumed. Effect lasts for 60 minutes." }, 2).kind, "blasted")
    equal(P("Elixir of the Whale", { "Use: Increases Spirit by 25 for 1 |4hour:hrs;." }, 2).kind, "elixir")
    equal(P("Winterfall Firewater", { "Use: Increases your melee attack power by 35 and size for 20 min." }, 8).kind, "other")
    local function one(id, kind, flat, gain)
        return { id = id, parsed = { kind = kind, flat = flat, percent = {} }, gain = gain }
    end
    local picks = ns.Consumes.Choose({
        one(1, "elixir", { spi = 25 }, 5),
        one(2, "other", { spi = 25, int = -5 }, 4),    -- a drink: with the elixir of the same stat
        one(3, "other", { spi = 10 }, 2),              -- a second drink of Spirit: not with the first
        one(4, "blasted", { spi = 25 }, 4.5),          -- one of Blasted Lands' ...
        one(5, "blasted", { int = 25 }, 4.4),          -- ... and never a second, whatever it raises
        one(6, "elixir", { healing = 40 }, 9),
        one(7, "other", { sta = 15 }, 1),              -- another drink, of another stat
        one(8, "other", { int = 10 }, 0.5),            -- Intellect, which the first drink LOWERS: no clash
    })
    local ids = {}
    for _, pick in ipairs(picks) do ids[#ids + 1] = pick.id end
    equal(table.concat(ids, ","), "6,1,4,2,7,8")
end)

scenario("a consumable whose recipe waits for a closed raid is not in the kit", function()
    local ns = start(nil, function(state)
        enhancement(state)
        potion(state, 20748, "Brilliant Mana Oil", "Use: Increases your Strength by 900 for 1 |4hour:hrs;.")
        potion(state, 9206, "Elixir of Giants", "Use: Increases your Strength by 25 for 1 |4hour:hrs;.")
    end)
    consumables(ns, { { 20748 }, { 9206 } })
    ns.ConsumeData.behind = { [1977] = "20748" }
    ns.Upgrades.Forget()
    open()
    local picks = ns.Window.view.consumes.picks
    equal(#picks, 1, "the Zandalar recipe's oil is left out")
    equal(picks[1].name, "Elixir of Giants")
    -- the day Zul'Gurub opens it is back, with nothing to regenerate
    ns.Upgrades.CLOSED[1977] = nil
    ns:Fire("CONSUMES_CHANGED")
    Mock.frame()
    equal(#ns.Window.view.consumes.picks, 1)
    equal(ns.Window.view.consumes.picks[1].name, "Brilliant Mana Oil")
    ns.Upgrades.CLOSED[1977] = true
end)

scenario("readings kept by an older build of the addon are thrown away; a lasting line nothing was read from is kept for the report", function()
    local saved = { schema = 1, consumes = { build = "1.60.1 71309", format = 2, items = { [13452] = false } } }
    local ns = start({ saved = saved }, function(state)
        enhancement(state)
        potion(state, 13452, "Elixir of the Mongoose", "Use: Increases Agility by 25 and chance to get a critical hit by 2% for 1 |4hour:hrs;.")
        potion(state, 5001, "Odd Thing", "Use: Makes you glow for 1 |4hour:hrs;.")
        potion(state, 5002, "Shiny Bauble", "Use: When applied to your fishing pole, increases Fishing by 25 for 10 min.")
    end)
    consumables(ns, { { 13452 }, { 5001 }, { 5002 } })
    open()
    equal(ns.Window.view.consumes.picks[1].name, "Elixir of the Mongoose", "'gives nothing' of the old reading does not stand")
    equal(#ns.Consumes.unread, 1, "the glow is kept, the fishing lure is not")
    equal(ns.Consumes.unread[1].name, "Odd Thing")
end)

scenario("the shipped list of consumables reads whole", function()
    local holder = {}
    local chunk = loadfile("Data/Consumes.lua", "t", {})
    check(chunk ~= nil, "Data/Consumes.lua loads")
    chunk("LoadoutLabForever", holder)
    local ns = start()
    ns.ConsumeData = holder.ConsumeData
    ns.Consumes.Forget()
    local entries = ns.Consumes.Entries()
    equal(#entries, holder.ConsumeData.count, "every entry has its eight fields")
    check(#entries > 100, "it holds consumables")
    local byId = {}
    for _, entry in ipairs(entries) do
        byId[entry.id] = entry
        check(entry.name <= #holder.ConsumeData.names, "a name in the list")
    end
    check(byId[13452], "Elixir of the Mongoose is in it")
    equal(byId[13452].sub, 2)
    check(byId[20749] and byId[20749].sub == 9, "Brilliant Wizard Oil: on the weapon")
    -- the six mana potions: no number that lasts, but the model counts the best one (subclass 1: a potion)
    for id, need in pairs({ [2455] = 5, [3385] = 14, [3827] = 22, [6149] = 31, [13443] = 41, [13444] = 49 }) do
        check(byId[id] and byId[id].sub == 1, "a mana potion is in it: " .. id)
        equal(byId[id].need, need)
    end
    equal(byId[18841], nil, "not the battleground's Combat Mana Potion")
    check(ns.Consumes.Source(byId[13512]):find("Crafted: Alchemy", 1, true), "Flask of Supreme Power: " .. ns.Consumes.Source(byId[13512]))
    -- the Zandalar Tribe's recipes: the standing comes from Zul'Gurub alone
    ns.Upgrades.Forget()
    for _, id in ipairs({ 20002, 20004, 20007, 20748, 20749 }) do
        check(byId[id], id .. " is in the list")
        equal(ns.Upgrades.Closed(byId[id]), "Zul'Gurub", id .. " waits for Zul'Gurub")
    end
    equal(ns.Upgrades.Closed(byId[20750]), nil, "Wizard Oil's recipe is a vendor's")
    equal(ns.Upgrades.Closed(byId[13452]), nil)
end)


------------------------------------------------------------------------
-- 2026-12-15: "why is the hanging thread simming well for healing?" and "healing stuff simming higher
-- than defias enforcer's mask (with expertise) in melee"
------------------------------------------------------------------------
local STA, HEALING, INT = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_INTELLECT_SHORT"
-- his own sheet in healing gear, from the saved file of 2026-12-15
local function hisHealer(state)
    enhancement(state, { healing = 623, spellCrit = 22.07, manaMax = 4585, regenCasting = 23.32, health = 6088, armor = 4455, spellPower = 273 })
    state.sheet.castingShare, state.sheet.hpPerSta = 0.58, 15
    state.spells = {
        { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 2.5, cost = 620 },
        { id = 8004, name = "Lesser Healing Wave", text = "Heals a friendly target for 832 to 928.", cast = 1.5, cost = 380 },
    }
    item(state, 278939, "The Hanging Thread", "INVTYPE_TRINKET", { [STA] = 10, [AP] = 30 })
    item(state, 1002, "Charm of Mending", "INVTYPE_TRINKET", { [HEALING] = 21 })
    item(state, 1003, "Dull Charm", "INVTYPE_TRINKET", {})
    Mock.wear(13, 1003)
    Mock.wear(14, 1003)
    Mock.carry(0, 1, 278939)
    Mock.carry(0, 2, 1002)
end
local function scoreIn(ns, id)
    return ns.Window.view.worth({ piece = ns.Pool.Piece(Mock.link(id)), source = "upgrade", key = "t:" .. id }).score
end

scenario("The Hanging Thread is worth nothing to a healer; healing, Intellect, crit and mana per 5 all are", function()
    local ns = start(nil, hisHealer)
    ns.Loadout.SetRole("healer")
    open()
    near(scoreIn(ns, 278939), 0, "10 Stamina and 30 attack power heal nobody")
    check(scoreIn(ns, 1002) > 3, "+21 healing does")
    local w = ns.Window.view.model.weights
    for _, output in ipairs({ "healing", "spellCrit", "mana", "mp5Casting" }) do
        check(w[output] > 0, output .. " counts")
    end
    equal(w.health, nil)
    for _, row in ipairs(ns.Window.view.rows) do
        check(not (row.pick and row.pick.piece.name == "The Hanging Thread"), "not picked")
    end
end)

scenario("the target is one for every role - to a healer a fight or players: an enemy of some level is healing alone", function()
    local ns = start(nil, hisHealer)
    ns.Loadout.SetRole("melee")
    ns.Loadout.SetTargetKey("up1")
    equal(ns.Loadout.TargetKey(), "up1")
    equal(ns.cdb.targets.all.key, "up1", "one for every role")
    equal(ns.cdb.targets.melee, nil)
    ns.Loadout.SetRole("healer")
    equal(ns.Loadout.TargetKey(), "boss", "an enemy that is no player: healing alone")
    equal(ns.cdb.targets.all.key, "up1", "the pick itself stands")
    open()
    equal(ns.Window.view.model.survival, nil)
    equal(scoreIn(ns, 278939), 0)
    check(Mock.plain(ns.Window.Footer(ns.Window.view)):find("By the model, healing alone (PvE):", 1, true), Mock.plain(ns.Window.Footer(ns.Window.view)))
    -- a healer is asked only whether health counts: no enemy's level, armor or resistance
    local menu = Mock.menu(_G.LoadoutLabForeverTarget)
    equal(#menu, 4, "three targets, and the raids' branch")
    equal(menu[1].text, "Healing alone (PvE)")
    equal(menu[2].text, "Players (PvP): health counts")
    equal(_G.LoadoutLabForeverArmor:IsShown(), false)
    equal(_G.LoadoutLabForeverResist:IsShown(), false)
    equal(_G.LoadoutLabForeverTarget:IsShown(), true)
    -- asked for, PvP still counts it, and the last line says so
    menu[2].pick()
    Mock.frame()
    check(scoreIn(ns, 278939) > scoreIn(ns, 1002), "there 150 health is worth more than 21 healing")
    check(Mock.plain(ns.Window.Footer(ns.Window.view)):find("your own health counted (PvP)", 1, true))
    ns.Loadout.SetRole("melee")
    equal(ns.Loadout.TargetKey(), "player", "the one target, on every tab: players")
    Mock.frame()
    equal(_G.LoadoutLabForeverArmor:GetText(), "2500", "a player's armor, as the preset has it")
    -- the one target all roles shared before is dropped
    ns.cdb.target = { key = "player" }
    ns.Loadout.SetRole("caster")
    equal(ns.Loadout.TargetKey(), "player", "the one target stands; that old record is not read")
    equal(ns.cdb.target, nil)
    -- the enemy you read off your target is no player either: healing alone to a healer, itself to the rest
    ns.cdb.targets.all = { key = "mine", mine = { offset = 1, label = "a wolf", armor = 900 } }
    equal(ns.Loadout.TargetKey(), "mine")
    equal(ns.Loadout.Target(60).armor, 900)
    ns.Loadout.SetRole("healer")
    equal(ns.Loadout.TargetKey(), "boss")
    equal(ns.Loadout.Target(60).label, "a boss")
end)

scenario("Expertise is read and takes dodges away, down to none", function()
    local ns = start()
    local mask = ns.Items.Build({ equipLoc = "INVTYPE_HEAD" }, { ITEM_MOD_EXPERTISE_RATING_SHORT = 10, [AP] = 30 },
        { { leftText = "Mask" }, { leftText = "Equip: Reduces your chance to be Dodged or Parried by 1.0%." } })
    near(ns.Worth.Outputs(mask, {}, nil, false).expertise, 1, "10 points are 1%, counted once")
    equal(#(mask.uncounted or {}), 0)
    local words = ns.Items.Build({ equipLoc = "INVTYPE_HEAD" }, {}, { { leftText = "Mask" }, { leftText = "Equip: Reduces your chance to be Dodged or Parried by 1.0%." } })
    near(ns.Worth.Outputs(words, {}, nil, false).expertise, 1, "from the line alone")
    near(ns.Model.Tables(modelState({ expertise = 2 })).white, 1.015 + 0.02)
    near(ns.Model.Tables(modelState({ expertise = 20 })).white, 1.015 + 0.065, "no more than it dodges")
    local w = ns.Model.Weights("melee", modelState(), { STORMSTRIKE }).weights
    near(w.expertise, 450 / 3 * 0.7 * 0.01 + 1.5 * 450 * 0.7 * 0.1 * 0.01, "1%: a hundredth of the swings and strikes")
    near(ns.Model.Weights("melee", modelState({ expertise = 9 }), {}).weights.expertise, 0, "past the cap: nothing")
end)

scenario("the shocks share one cooldown: three of them are no better than the best use of one", function()
    local ns = start()
    local function shock(name, flat)
        return { name = name, kind = "damage", school = "nature", flat = flat, over = 0, cast = 0, cooldown = 6, cost = 0, group = "shock" }
    end
    local rich = modelState({ manaMax = 1e6 })
    local one = ns.Model.Dps("melee", rich, { shock("Earth Shock", 500) })
    local three = ns.Model.Dps("melee", rich, { shock("Earth Shock", 500), shock("Flame Shock", 400), shock("Frost Shock", 450) })
    near(three.total, one.total)
    near(ns.Model.Weights("melee", rich, { shock("Earth Shock", 500), shock("Frost Shock", 500) }).weights.spellDamage,
        ns.Model.Weights("melee", rich, { shock("Earth Shock", 500) }).weights.spellDamage, "nor is spell damage worth more")
    -- one that burns for 12 sec leaves every other cooldown to the next
    local flame = { name = "Flame Shock", kind = "damage", school = "fire", flat = 400, over = 400, duration = 12, cast = 0, cooldown = 6, cost = 0, group = "shock" }
    local both = ns.Model.Dps("melee", rich, { flame, shock("Earth Shock", 500) })
    near(partOf(both, "Flame Shock").uses, 1 / 12)
    near(partOf(both, "Earth Shock").uses, 1 / 12)
    -- the spellbook's are marked by name
    local used = ns.Spells.For("melee", {
        { name = "Earth Shock", text = "x", parsed = { damage = { flat = 500, over = 0, school = "nature" } }, cooldown = 6, cast = 0 },
        { name = "Stormstrike", text = "x", parsed = { weapon = 1.5 }, cooldown = 10, cast = 0 } }, {})
    equal(used[1].group, "shock")
    equal(used[2].group, nil)
end)

scenario("a melee set is weighed at the set itself, not at the gear that happens to be on", function()
    -- as you stand: a weak swing (a healing set is on). In the bags: a chest with a melee set's attack
    -- power, a helm with 1% Expertise and a helm with 20 attack power. A per cent of Expertise is a per cent
    -- of your damage: at the weak swing the attack power helm looks better, with the chest on it is not.
    local function run(rounds)
        local ns = start(nil, function(state)
            enhancement(state, { ap = 200 })
            state.sheet.swing = { 150, 250, 3 }
            item(state, 1010, "Chest of Might", "INVTYPE_CHEST", { [AP] = 1200 })
            item(state, 1011, "Helm of the Edge", "INVTYPE_HEAD", { ITEM_MOD_EXPERTISE_RATING_SHORT = 10 })
            item(state, 1012, "Helm of Power", "INVTYPE_HEAD", { [AP] = 20 })
            Mock.carry(0, 1, 1010)
            Mock.carry(0, 2, 1011)
            Mock.carry(0, 3, 1012)
        end)
        if rounds then
            ns.Loadout.ROUNDS = rounds
        end
        open()
        local _, what = rowOf(ns, "Head")
        return what, ns.Window.view
    end
    local what, view = run()
    equal(what, "Helm of the Edge", "by the weights of the set itself")
    check(view.rounds >= 2, "the weights were taken again at the set: " .. tostring(view.rounds))
    local there = view.model.weights.expertise
    local one, first = run(1)
    equal(one, "Helm of Power", "one round alone follows what is on")
    equal(first.rounds, 1)
    -- the weights the window shows are those the set was found with
    check(there > 2 * first.model.weights.expertise, "a per cent of Expertise is worth more at the set: " .. tostring(there))
    near(first.model.weights.ap, view.model.weights.ap, "a point of attack power is worth the same at both")
end)

scenario("a weapon too is weighed at the set: its damage is worth more with the set's crit", function()
    -- the Maul (50 damage a second) against one with 46 and 94 spell damage: 4 damage a second are worth
    -- 4.8 as you stand and 6.2 with the chest's 30% crit on, the spell damage 5.5 either way
    local function run(rounds)
        local ns = start(nil, function(state)
            enhancement(state)
            item(state, 1010, "Crit Chest", "INVTYPE_CHEST", {}, { lines = { "Equip: Improves your chance to get a critical strike by 30%." } })
            item(state, 901, "Shock Maul", "INVTYPE_2HWEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 46, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 94 },
                { lines = MAUL_LINES })
            Mock.carry(0, 1, 1010)
            Mock.carry(0, 2, 901)
        end)
        if rounds then
            ns.Loadout.ROUNDS = rounds
        end
        open()
        local _, what = rowOf(ns, "Main hand")
        return what
    end
    equal(run(), "Maul")
    equal(run(1), "Shock Maul", "one round alone follows what is on")
end)

scenario("Defias Enforcer's Mask beats a healing helm in melee", function()
    local ns = start(nil, function(state)
        enhancement(state, { manaMax = 3600, regenCasting = 2, spellPower = 60 })
        state.talents[1] = { "Increases your Attack Power by an amount equal to 100% of your Intellect.", "Increases your spell damage and healing by up to 30% of your Intellect." }
        state.spells[#state.spells + 1] = { id = 29228, name = "Flame Shock", text = "Instantly sears the target with fire, causing 292 Fire damage immediately and 320 Fire damage over 12 sec.", cooldown = 6, cost = 410 }
        state.spells[#state.spells + 1] = { id = 10473, name = "Frost Shock", text = "Instantly shocks the target with frost, causing 486 to 513 Frost damage.", cooldown = 6, cost = 430 }
        state.spells[2].cost = 450
        item(state, 287019, "Defias Enforcer's Mask", "INVTYPE_HEAD", { [AP] = 30, [STA] = 20, ITEM_MOD_EXPERTISE_RATING_SHORT = 10 })
        item(state, 1005, "Coif of Mending", "INVTYPE_HEAD", { [INT] = 15, [STA] = 10, [HEALING] = 44, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 15 })
        Mock.wear(1, 1005)
        Mock.carry(0, 1, 287019)
    end)
    open()
    local row, what = rowOf(ns, "Head")
    equal(what, "Defias Enforcer's Mask")
    check(row.gain > 0)
end)

scenario("a consumable whose 'Use:' line has not loaded is asked for again, never set down as giving nothing", function()
    local asked = {}
    local ns, state = start(nil, function(state)
        enhancement(state)
        potion(state, 9206, "Elixir of Giants", "Use: Increases your Strength by 25 for 1 hour.")
        state.items[9206].lines = {}
    end)
    _G.C_Item.GetItemSpell = function(id) return "Elixir of Giants", 11405 end
    _G.C_Spell.RequestLoadSpellData = function(spell) asked[#asked + 1] = spell end
    consumables(ns, { { 9206 } })
    open()
    equal(#ns.Window.view.consumes.picks, 0)
    equal(ns.Window.view.consumes.waiting, 1, "waiting, not settled")
    equal(_G.LoadoutLabForeverDB.consumes.items[9206], nil, "nothing is kept about it")
    equal(asked[1], 11405, "its spell was asked for")
    state.items[9206].lines = { "Use: Increases your Strength by 25 for 1 hour." }
    Mock.fire("SPELL_DATA_LOAD_RESULT", 11405, true)
    Mock.frame()
    equal(ns.Window.view.consumes.picks[1].name, "Elixir of Giants")
    equal(#asked, 1)
    -- one that never gets a line: given up for the session after a few looks, and still not kept
    potion(state, 5002, "Mute Brew", "x")
    state.items[5002].lines = {}
    consumables(ns, { { 5002 } })
    for _ = 1, 10 do
        Mock.fire("BAG_UPDATE_DELAYED")
        Mock.frame()
    end
    equal(ns.Window.view.consumes.waiting, 0)
    equal(_G.LoadoutLabForeverDB.consumes.items[5002], nil)
    -- readings of the old kind are thrown away; a line nobody can read is kept with its words
    equal(_G.LoadoutLabForeverDB.consumes.format, 5)
    potion(state, 5003, "Odd Brew", "Use: Makes you very lucky for 1 hour.")
    consumables(ns, { { 5003 } })
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(_G.LoadoutLabForeverDB.consumes.items[5003], false)
    equal(_G.LoadoutLabForeverDB.consumes.unread[1].text, "Use: Makes you very lucky for 1 hour.")
    equal(ns.Consumes.Parse("Wizard Oil", { "Use: While applied to target weapon it increases spell damage and healing by up to 24. Lasts for 30 minutes." }).flat.spellPower, 24)
end)

scenario("readings kept before 2026-12-15 are thrown away: they set down as nothing what had not loaded", function()
    local ns = start({ saved = { schema = 1, consumes = { build = "1.60.1 71309", items = { [9206] = false } } } }, function(state)
        enhancement(state)
        potion(state, 9206, "Elixir of Giants", "Use: Increases your Strength by 25 for 1 hour.")
    end)
    consumables(ns, { { 9206 } })
    open()
    equal(ns.Window.view.consumes.picks[1].name, "Elixir of Giants")
end)

scenario("the report is taken when the window closes: at logout the client has already put your gear and spells away", function()
    local ns, state = start(nil, function(state) enhancement(state) end)
    open()
    _G.LoadoutLabForeverWindow:Hide()
    equal(_G.LoadoutLabForeverDB.report.auto, true, "taken at the close")
    local now = _G.LoadoutLabForeverDB.report.model.now
    check(now > 0)
    -- logging out: nothing is worn any more, and the report of the close stays
    state.worn = {}
    Mock.fire("PLAYER_LOGOUT")
    check(_G.LoadoutLabForeverDB.report.model ~= nil, "not written over with an empty one")
    equal(_G.LoadoutLabForeverDB.report.model.now, now)
    equal(#Mock.errors, 0)
end)

scenario("the report is saved on the way out once the window was open", function()
    local ns = start(nil, function(state) enhancement(state) end)
    Mock.fire("PLAYER_LOGOUT")
    equal(_G.LoadoutLabForeverDB.report, nil, "never opened: nothing to say")
    open()
    Mock.fire("PLAYER_LOGOUT")
    equal(_G.LoadoutLabForeverDB.report.auto, true)
    check(_G.LoadoutLabForeverDB.report.model.now > 0)
    equal(#Mock.errors, 0)
end)

scenario("an enemy whose armor and resistances come back as zeros was not told", function()
    local ns, state = start(nil, function(state) enhancement(state) end)
    _G.UnitExists = function() return true end
    _G.UnitCanAttack = function() return true end
    _G.UnitLevel = function(unit) return unit == "target" and 62 or 60 end
    _G.UnitArmor = function() return 0, 0 end
    _G.UnitResistance = function() return 0, 0 end
    Mock.slash("target mine")
    check(printed("The client did not tell its resistances: none assumed"), "zeros are no answer")
    _G.UnitExists, _G.UnitCanAttack, _G.UnitArmor, _G.UnitResistance = nil, nil, nil, nil
end)

------------------------------------------------------------------------
-- 2026-12-19: "the mana regen sim seems to completely discount spirit" (the Mana regen goal). His saved
-- files: the share of Spirit's regen that runs on while casting read 0.58 one time and 0.08 the next -
-- his talent "When you Stormstrike, you have a 100% chance to gain 50% mana regeneration while casting
-- spells for 15 sec" was on at the first reading and off at the second.
-- And: "I'd love for healers to be able to target a minimum 100 mp 5in combat".
------------------------------------------------------------------------
local STORMSTRIKE_REGEN = "When you Stormstrike, you have a 100% chance to gain 50% mana regeneration while casting spells for 15 sec, and Stormstrike's cooldown has a 100% chance to reset each time you Dodge or Parry."

scenario("a talent that lets regen run on while casting for a while after an ability is read, with its ability", function()
    local ns = start()
    local effects = ns.Talents.Parse(STORMSTRIKE_REGEN)
    equal(#effects, 1)
    equal(effects[1].kind, "castingFor")
    equal(effects[1].percent, 50)
    equal(effects[1].seconds, 15)
    equal(effects[1].chance, 100)
    equal(effects[1].by, "stormstrike")
    local sum = ns.Talents.Effects({ { text = STORMSTRIKE_REGEN, rank = 2 } })
    equal(sum.casting, 0, "it is not always on")
    equal(#sum.castingFor, 1)
    check(sum.said[1].read:find("50%% while casting for 15 sec after stormstrike"), "said in the report: " .. tostring(sum.said[1].read))
    equal(#ns.Talents.Parse("Allows 15% of your Mana regeneration to continue while casting."), 1, "the always-on kind stands")
    equal(ns.Talents.Parse("Allows 15% of your Mana regeneration to continue while casting.")[1].kind, "casting")
    equal(#ns.Talents.Parse("Gives you a 50% chance to gain 50% mana regeneration while casting for 15 sec."), 0, "no ability named: never a guess")
    equal(ns.Talents.Parse("When you Earth Shock, you have a 40% chance to gain 30% mana regeneration while casting spells for 10 sec.")[1].chance, 40)
    equal(ns.Talents.Parse("When you Earth Shock, you gain 30% mana regeneration while casting spells for 10 sec.")[1].chance, 100, "no chance named: always")
end)

scenario("the share of Spirit's regen that runs on in a fight is the same whether the buff was on at the reading or not", function()
    local ns = start()
    local F = ns.Rates.FightShare
    local timed = { casting = 0, castingFor = { { percent = 50, seconds = 15, chance = 100, by = "stormstrike" } } }
    local function every8(name) return name == "stormstrike" and 8 or nil end
    local function never() return nil end
    near(F(0.08, timed, every8), 0.58, "read with the buff off: the buff is added for a fight")
    near(F(0.58, timed, every8), 0.58, "read with the buff on: the same answer")
    near(F(0.08, timed, never), 0.08, "a role that does not press it: the base alone")
    near(F(0.58, timed, never), 0.08, "... also when the buff happened to be on at the reading")
    near(F(0.08, timed, function() return 30 end), 0.08 + 0.5 * 15 / 30, "pressed every 30 sec: on half the time")
    near(F(0.08, { casting = 0, castingFor = { { percent = 50, seconds = 15, chance = 40, by = "stormstrike" } } }, every8), 0.08 + 0.5 * 0.4 * 15 / 8)
    near(F(0.9, { casting = 0, castingFor = { { percent = 50, seconds = 15, chance = 100, by = "x" } } }, function() return 6 end), 0.9, "never over the whole, and 0.4 + 0.5 is 0.9")
    near(F(0.3, { casting = 15, castingFor = {} }, every8), 0.3, "no timed talent: the reading stands")
    near(F(0.3, { casting = 30, castingFor = { { percent = 50, seconds = 15, chance = 100, by = "stormstrike" } } }, never), 0.3,
        "the always-on talents alone explain the reading: the buff was not on")
    near(F(0.8, { casting = 40, castingFor = { { percent = 50, seconds = 15, chance = 100, by = "stormstrike" } } }, never), 0.8,
        "0.8 less the buff would be under the always-on 40%: the buff was not on")
    near(F(0.7, { casting = 70, castingFor = { { percent = 50, seconds = 15, chance = 100, by = "stormstrike" } } }, every8), 1,
        "never more than the whole")
    equal(F(nil, timed, every8), nil)
end)

scenario("the Mana regen goal counts Spirit by the share a fight gives it, buff on or off when the sheet was read", function()
    local function regen(readShare)
        local ns = start(nil, function(state)
            state.sheet.castingShare = readShare
            state.talents[1] = { STORMSTRIKE_REGEN }
            state.spells = { { id = 17364, name = "Stormstrike", text = "Instantly strike for 150% weapon damage.", cooldown = 8 } }
            item(state, 1001, "War Helm", "INVTYPE_HEAD", { [STR] = 30 })
            item(state, 1002, "Spirit Cowl", "INVTYPE_HEAD", { ITEM_MOD_SPIRIT_SHORT = 20 })
            item(state, 1003, "Wellspring Cap", "INVTYPE_HEAD", { ITEM_MOD_MANA_REGENERATION_SHORT = 4 })
            Mock.wear(1, 1001)
            Mock.carry(0, 1, 1002)
            Mock.carry(0, 2, 1003)
        end)
        Mock.slash("role regen")
        open()
        local _, what, gain = rowOf(ns, "Head")
        return what, gain, ns
    end
    -- 20 Spirit at 0.5 mana per 5 a point: 0.8 at an 8% share, 5.8 at 58%
    local what, gain, ns = regen(0.08)
    equal(what, "Spirit Cowl", "read with the buff off, Spirit still counts: 5.8 beats 4")
    equal(gain, "+5.9")
    near(ns.Window.view.castingShare, 0.58)
    what, gain = regen(0.58)
    equal(what, "Spirit Cowl")
    equal(gain, "+5.9", "and the same with the buff on at the reading")
end)

scenario("the model's regen is the fight's too: a healing set leaves the Stormstrike buff out, a melee set has it in", function()
    local function model(role, readShare, regenCasting)
        local ns = start(nil, function(state)
            enhancement(state, { manaMax = 3000, regenCasting = regenCasting, healing = 200 })
            state.stats.spi = 100
            state.sheet.castingShare = readShare
            state.talents[1] = { STORMSTRIKE_REGEN }
            state.spells[1].cooldown = 8
            state.spells[#state.spells + 1] = { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 400 }
        end)
        ns.Loadout.SetRole(role)
        open()
        return ns.Window.view.model.state.mp5Casting, ns
    end
    -- 100 Spirit: 10 mana a second idle = 50 per 5. At 8%: 4; at 58%: 29. Outright: 10 more.
    near(model("melee", 0.08, 14 / 5), 10 + 29, "melee, read with the buff off")
    near(model("melee", 0.58, 39 / 5), 10 + 29, "melee, read with the buff on")
    near(model("healer", 0.08, 14 / 5), 10 + 4, "healing: Stormstrike is not pressed")
    near(model("healer", 0.58, 39 / 5), 10 + 4, "healing, read with the buff on: taken out")
end)

scenario("a healing set can be told the mana per 5 it must reach while casting", function()
    local HEALING, MP5 = "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT"
    local ns = start(nil, function(state)
        enhancement(state, { manaMax = 6000, regenCasting = 8, healing = 300 })
        state.spells = { { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 400 } }
        item(state, 1001, "Plain Helm", "INVTYPE_HEAD", {})
        item(state, 1002, "Mender's Crown", "INVTYPE_HEAD", { [HEALING] = 60 })
        item(state, 1003, "Wellspring Cap", "INVTYPE_HEAD", { [MP5] = 12 })
        item(state, 1004, "Plain Robe", "INVTYPE_CHEST", {})
        item(state, 1005, "Mender's Robe", "INVTYPE_CHEST", { [HEALING] = 60 })
        item(state, 1006, "Wellspring Robe", "INVTYPE_CHEST", { [MP5] = 6 })
        Mock.wear(1, 1001)
        Mock.wear(5, 1004)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
        Mock.carry(0, 3, 1005)
        Mock.carry(0, 4, 1006)
    end)
    ns.Loadout.SetRole("healer")
    open()
    local _, head = rowOf(ns, "Head")
    equal(head, "Mender's Crown", "no wish: healing wins")
    equal(ns.Window.view.hit, nil)
    equal(_G.LoadoutLabForeverHit:IsShown(), false, "no chip until a wish is set")
    equal(ns.Window.AtLeastWords(), "mana per 5 at least")
    -- 40 on the sheet; 50 wanted: one piece of mana is enough - the one that reaches it, the rest stays healing
    Mock.slash("mp5 50")
    Mock.frame()
    check(printed("Healing: mana per 5 while casting at least 50."), "said")
    local _, headNow = rowOf(ns, "Head")
    local _, chestNow = rowOf(ns, "Chest")
    equal(headNow, "Wellspring Cap", "12 reaches 50; the robe's 6 would not")
    equal(chestNow, "Mender's Robe", "and no more healing is given up than that")
    equal(ns.Window.view.hit.kind, "mp5Casting")
    near(ns.Window.view.hit.have, 52)
    near(ns.Window.view.hit.base, 40)
    equal(ns.Window.view.hit.short, false)
    check(Mock.plain(ns.Window.Summary(ns.Window.view)):find("Mana per 5 while casting 52 (50 wanted).", 1, true),
        "the line under the slots says so: " .. Mock.plain(ns.Window.Summary(ns.Window.view)))
    -- more than everything gives: the most there is, and said
    Mock.slash("mp5 100")
    Mock.frame()
    near(ns.Window.view.hit.have, 58)
    equal(ns.Window.view.hit.short, true)
    check(Mock.plain(ns.Window.Summary(ns.Window.view)):find("100 cannot be reached with what you have", 1, true), "said in red")
    Mock.slash("mp5 off")
    Mock.frame()
    equal(ns.Window.view.hit, nil)
    local _, back = rowOf(ns, "Head")
    equal(back, "Mender's Crown")
    -- the hit command points a healer at it, and a melee role has no such wish
    Mock.slash("hit 8")
    check(printed("/ll mp5"), "a healer is pointed at the mana wish")
    ns.Loadout.SetRole("melee")
    Mock.frame()
    Mock.slash("mp5 50")
    check(printed("is for a healing set"), "no mana wish for melee")
    equal(ns.Window.AtLeastWords(), "hit at least")
    equal(#Mock.errors, 0)
end)

------------------------------------------------------------------------
-- Enchants: in the sums
------------------------------------------------------------------------
local function enchantRow(spell, slot, name, adds, more)
    local row = more or {}
    row.spell, row.slot, row.name, row.adds, row.skill, row.by = spell, slot, name, adds, 300, "Enchanting"
    row.how = "Enchanting 300: any Enchanting trainer"
    return row
end

scenario("an enchant row is read like an enchant line: what it adds, what it goes on, whether it is in the game", function()
    local ns = start()
    local E = ns.Enchants
    equal(E.AddsOf(enchantRow(1, "hands", "Enchant Gloves - Superior Agility", "+15 Agility")).flat.agi, 15)
    local both = E.AddsOf(enchantRow(2, "hands", "Enchant Gloves - Healing Power", "+35 Healing/+12 Spell Damage"))
    equal(both.flat.healing, 35)
    equal(both.flat.spellDamage, 12)
    equal(E.AddsOf(enchantRow(3, "wrist", "Enchant Bracer - Mana Regeneration", "+4 Mana per 5 sec")).flat.mp5, 4)
    equal(E.AddsOf(enchantRow(4, "shield", "Enchant Shield - Critical Strike", "+1% Critical Strike")).percent.physCrit, 1)
    equal(E.AddsOf(enchantRow(5, "counterweight", "Iron Counterweight", "+3% Attack Speed")).percent.physHaste, 3)
    equal(E.AddsOf(enchantRow(6, "cloak", "Enchant Cloak - Resistance", "", { says = "+3 All Resistances" })), nil, "nothing the number weighs")
    -- the two that go off by chance, by Classic's rates
    local crusader = E.AddsOf(enchantRow(7, "weapon", "Enchant Weapon - Crusader", "", { proc = { stat = "str", amount = 100, seconds = 15, perMinute = 1 } }))
    near(crusader.flat.str, 100 * (1 - math.exp(-0.25)), "Strength for the share of a fight it is up")
    equal(crusader.estimate, true)
    local fiery = E.AddsOf(enchantRow(8, "weapon", "Enchant Weapon - Fiery Weapon", "", { proc = { damage = 40, perMinute = 6 } }))
    near(fiery.flat.procDps, 4, "40 damage six times a minute")

    -- what a row goes on
    local kit = enchantRow(9, "kit", "Rugged Armor Kit", "+5 Stamina/+40 Armor", { minItem = 35 })
    check(E.Fits(kit, { equipLoc = "INVTYPE_LEGS", level = 40 }), "a kit goes on legs")
    check(not E.Fits(kit, { equipLoc = "INVTYPE_HEAD", level = 40 }), "not on a helm")
    check(not E.Fits(kit, { equipLoc = "INVTYPE_LEGS", level = 30 }), "nor on a piece under its item level")
    local scope = enchantRow(10, "scope", "Sniper Scope", "+7 Weapon Damage")
    check(E.Fits(scope, { equipLoc = "INVTYPE_RANGEDRIGHT", ranged = true, classID = 2, subclassID = 3 }), "a scope goes on a gun")
    check(not E.Fits(scope, { equipLoc = "INVTYPE_RANGEDRIGHT", ranged = true, classID = 2, subclassID = 19 }), "not on a wand")
    local weight = enchantRow(11, "counterweight", "Iron Counterweight", "+3% Attack Speed")
    check(E.Fits(weight, { equipLoc = "INVTYPE_2HWEAPON", classID = 2, subclassID = 8 }), "a counterweight goes on a two-handed sword")
    check(not E.Fits(weight, { equipLoc = "INVTYPE_2HWEAPON", classID = 2, subclassID = 10 }), "not on a staff")
    check(E.Fits(enchantRow(12, "weapon", "Enchant Weapon - Agility", "+15 Agility"), { equipLoc = "INVTYPE_2HWEAPON" }), "a weapon enchant goes on a two-hander")
    check(not E.Fits(enchantRow(13, "twohand", "Enchant 2H Weapon - Agility", "+25 Agility"), { equipLoc = "INVTYPE_WEAPON" }), "a two-hander's not on a one-hander")
    check(E.Fits(enchantRow(14, "chest", "Enchant Chest - Stats", "+3 All Stats"), { equipLoc = "INVTYPE_ROBE" }), "a robe is a chest piece")

    -- in the game for you
    check(E.Open(enchantRow(15, "hands", "x", "+1 Agility"), "A"))
    check(not E.Open(enchantRow(16, "hands", "x", "+1 Agility", { zone = 3428 }), "A"), "its recipe lies in a closed raid")
    check(E.Open(enchantRow(17, "hands", "x", "+1 Agility", { zone = 5 }), "A"), "a place that is open")
    check(not E.Open(enchantRow(18, "hands", "x", "+1 Agility", { side = "H" }), "A"), "only the other faction learns it")
end)

scenario("an enchant goes with the piece it is weighed against only where it would fit", function()
    local ns = start()
    local E = ns.Enchants
    local adds = { flat = { agi = 15 }, rating = {}, percent = {} }
    local sword = { equipLoc = "INVTYPE_WEAPON", flat = { str = 5 }, rating = {}, enchantPercent = {}, enchant = { "Enchanted: +15 Agility" }, enchantAdds = adds }
    local axe = { equipLoc = "INVTYPE_2HWEAPON", flat = { str = 9 }, rating = {}, enchantPercent = {} }
    local lent = E.Carry(axe, sword)
    equal(lent.flat.agi, 15, "a one-hander's enchant goes on a two-hander")
    equal(lent.flat.str, 9)
    equal(lent.carried, "+15 Agility")
    equal(axe.flat.agi, nil, "the piece itself is left as it is")
    local greatsword = { equipLoc = "INVTYPE_2HWEAPON", flat = {}, rating = {}, enchantPercent = {}, enchant = { "+25 Agility" }, enchantAdds = adds }
    equal(E.Carry({ equipLoc = "INVTYPE_WEAPON", flat = {}, rating = {} }, greatsword), nil, "a two-hander's may be a two-handed enchant")
    equal(E.Carry({ equipLoc = "INVTYPE_SHIELD", flat = {}, rating = {} }, sword), nil, "a weapon's does not go on a shield")
    local chest = { equipLoc = "INVTYPE_CHEST", flat = {}, rating = {}, enchantPercent = {}, enchant = { "+4 All Stats" }, enchantAdds = adds }
    check(E.Carry({ equipLoc = "INVTYPE_ROBE", flat = {}, rating = {} }, chest) ~= nil, "a chest's goes on a robe")
    equal(E.Carry({ equipLoc = "INVTYPE_LEGS", flat = {}, rating = {} }, chest), nil)
    equal(E.Carry({ equipLoc = "INVTYPE_CHEST", flat = {}, rating = {}, enchant = { "+3 Stamina" } }, chest), nil, "a piece with its own enchant keeps it")
    equal(E.Carry({ equipLoc = "INVTYPE_CHEST", flat = {}, rating = {}, enchantUnread = "Something" }, chest), nil)
    equal(E.Carry({ equipLoc = "INVTYPE_CHEST", flat = {}, rating = {} }, { equipLoc = "INVTYPE_CHEST" }), nil, "nothing to lend")
end)

scenario("a bare piece of the ladder is weighed as if it carried the enchant of the pick", function()
    local ns, state = start(nil, function(state)
        state.enchants[77] = "+7 Strength"
        item(state, 1001, "Old Gloves", "INVTYPE_HAND", { [STR] = 10 })
        item(state, 1002, "Spare Gloves", "INVTYPE_HAND", { [STR] = 11 })
        item(state, 2001, "Near Gloves", "INVTYPE_HAND", { [STR] = 12 })
        item(state, 2002, "Weak Gloves", "INVTYPE_HAND", { [STR] = 9 })
        Mock.wear(10, 1001, 77)
        Mock.carry(0, 1, 1002)
    end)
    gear(ns, { [10] = { entry(2001, { kind = "q", name = 1 }), entry(2002, { kind = "q", name = 1 }) } }, { "A Quest" })
    ns.cdb.upgradeLower = true
    open()
    local _, what = rowOf(ns, "Hands")
    equal(what, "Old Gloves", "the set is what you have, as it is: the enchanted pair")
    click(ns, "Hands")
    local rows = listed(ns)
    -- 12 Strength bare against 10 + 7: with the enchant on it, 2 Strength = 4 attack power more
    equal(rows[1], "Near Gloves +4 Quest: A Quest")
    equal(rows[2], "Spare Gloves +2 Yours: in your bags")
    equal(rows[3], "Old Gloves pick The set's pick: on you")
    equal(rows[4], "Weak Gloves -2 Quest: A Quest")
    local list = ns.UpgradeList.list
    equal(list.rows[1].carried, "+7 Strength")
    check(list.rows[1].note:find("Counted with your enchant on it: +7 Strength.", 1, true), tostring(list.rows[1].note))
    check(list.rows[2].note:find("Worth more than the pick once it has the same enchant.", 1, true), tostring(list.rows[2].note))
    equal(list.rows[3].carried, nil)
    check(ns.Upgrades.Status(list):find("Pieces without an enchant are counted with yours (+7 Strength).", 1, true), ns.Upgrades.Status(list))
    equal(list.rows[1].piece.flat.str, 12, "the row's piece is the piece itself")
end)

scenario("no enchant on the pick: the ladder is weighed as before", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Gloves", "INVTYPE_HAND", { [STR] = 10 })
        item(state, 2001, "Near Gloves", "INVTYPE_HAND", { [STR] = 12 })
        Mock.wear(10, 1001)
    end)
    gear(ns, { [10] = { entry(2001, { kind = "q", name = 1 }) } }, { "A Quest" })
    open()
    click(ns, "Hands")
    equal(listed(ns)[1], "Near Gloves +4 Quest: A Quest")
    equal(ns.UpgradeList.list.carried, nil)
    equal(ns.UpgradeList.list.rows[1].note, nil)
end)

scenario("for every slot of the set: the enchant that adds the most, and what it adds over the one that is on", function()
    local ns = start(nil, function(state)
        state.enchants[77] = "+7 Strength"
        state.enchants[78] = "+9 Strength"
        item(state, 1001, "Old Gloves", "INVTYPE_HAND", { [STR] = 10 })
        item(state, 1002, "Old Bracers", "INVTYPE_WRIST", { [STR] = 5 })
        item(state, 1003, "Old Cloak", "INVTYPE_CLOAK", { [STR] = 5 })
        item(state, 1004, "Old Boots", "INVTYPE_FEET", { [STR] = 5 })
        Mock.wear(10, 1001, 77)
        Mock.wear(9, 1002)
        Mock.wear(15, 1003)
        Mock.wear(8, 1004, 78)
    end)
    ns.EnchantData = { rows = {
        enchantRow(1, "hands", "Enchant Gloves - Greater Strength", "+10 Strength"),
        enchantRow(2, "hands", "Enchant Gloves - Superior Strength", "+17 Strength"),
        enchantRow(3, "hands", "Enchant Gloves - Raid Strength", "+40 Strength", { zone = 3428 }),
        enchantRow(4, "hands", "Enchant Gloves - Their Strength", "+30 Strength", { side = "H" }),
        enchantRow(5, "wrist", "Enchant Bracer - Superior Strength", "+9 Strength"),
        enchantRow(6, "wrist", "Enchant Bracer - Superior Spirit", "+9 Spirit"),
        enchantRow(7, "cloak", "Enchant Cloak - Resistance", "", { says = "+5 All Resistances" }),
        enchantRow(8, "feet", "Enchant Boots - Strength", "+9 Strength"),
    } }
    open()
    local view = ns.Window.view
    local found = ns.Enchants.Suggest(view)
    equal(#found.rows, 2)
    -- the biggest gain first - gloves: 17 Strength over 7 = 20 attack power; bracers: bare, 9 Strength = 18
    equal(found.rows[1].slotName, "Hands")
    equal(found.rows[1].best.name, "Enchant Gloves - Superior Strength", "not the closed raid's, not the other faction's")
    near(found.rows[1].gain, 20)
    equal(found.rows[1].now, "+7 Strength")
    equal(found.rows[2].slotName, "Wrist")
    equal(found.rows[2].best.name, "Enchant Bracer - Superior Strength")
    near(found.rows[2].gain, 18)
    equal(found.rows[2].now, nil)
    near(found.total, 38)
    equal(found.bare, 1)
    equal(found.kept, 1, "the boots have the best there is")
    check(ns.Enchants.Suggest(view) == found, "worked out once for a view")
    equal(ns.Enchants.ForSlot(view, 10).best.spell, 2)
    equal(ns.Enchants.ForSlot(view, 15), nil, "nothing weighed goes on the cloak")
    -- in words
    equal(Mock.plain(ns.Window.EnchantWords(found.rows[1], "attack power")),
        "Best enchant: Enchant Gloves - Superior Strength (+17 Strength): +20 attack power over +7 Strength")
    -- on the window: beside the slot and in a line of their own (the user, 2026-12-19: "not seeing where
    -- enchants are mentioned" - they stood at the end of a one-line summary that is cut off)
    equal(ns.Window.SlotEnchant, nil, "no words of it beside a slot")
    -- no line of their own (the user, 2026-12-22: "the enchants text and everything below the view of
    -- the consumes is kinda useless"): the slots' squares and '/ll enchants' say it
    equal(_G.LoadoutLabForeverEnchants, nil, "no enchants line on the window")
    equal(ns.Window.EnchantLine, nil)
    check(not Mock.plain(ns.Window.Summary(view)):find("Enchants", 1, true), "nor at the end of the summary")
    local hands, cloak
    for index, slot in ipairs(ns.Pool.SLOTS) do
        if slot.id == 10 then hands = ns.Window.slots[index] end
        if slot.id == 15 then cloak = ns.Window.slots[index] end
    end
    -- (the user, 2026-12-22, asked whether the light blue text beside each slot should go too: "Remove it" -
    -- the slot's square, with its green edge and its tooltip, says it)
    check(not Mock.plain(hands.gain:GetText()):find("enchant", 1, true), "nothing about enchants beside the gloves: " .. tostring(hands.gain:GetText()))
    local square = hands.enchant
    equal(square:IsShown(), true)
    equal(square.better, true, "the square's green edge says a better one exists")
    check(not Mock.plain(cloak.gain:GetText()):find("enchant", 1, true))
    Mock.printed = {}
    Mock.slash("enchants")
    check(printed("+38"), "the total")
    check(printed("+18  Wrist: Enchant Bracer - Superior Strength (+9 Strength)"), "the bracers' line")
    check(printed("+20  Hands: Enchant Gloves - Superior Strength (+17 Strength) - now +7 Strength"), "the gloves' line")
    equal(#Mock.errors, 0)
end)

scenario("with the best enchants on already, nothing is suggested", function()
    local ns = start(nil, function(state)
        state.enchants[78] = "+9 Strength"
        item(state, 1004, "Old Boots", "INVTYPE_FEET", { [STR] = 5 })
        Mock.wear(8, 1004, 78)
    end)
    ns.EnchantData = { rows = { enchantRow(8, "feet", "Enchant Boots - Strength", "+9 Strength") } }
    open()
    local found = ns.Enchants.Suggest(ns.Window.view)
    equal(#found.rows, 0)
    equal(found.kept, 1)
    check(not Mock.plain(ns.Window.Summary(ns.Window.view)):find("Enchants:", 1, true), "nothing about enchants in the summary")
    equal(_G.LoadoutLabForeverEnchants, nil)
    Mock.slash("enchants")
    check(printed("Every enchant on the set is the best there is"), "said so")
end)

scenario("an enchant line with no number in it that the list knows is counted by the list's rule", function()
    local ns = start()
    local lines = { { leftText = "Blade" }, { leftText = "Crusader", type = 15 } }
    local bare = ns.Items.Build({ equipLoc = "INVTYPE_WEAPON" }, {}, lines)
    equal(bare.enchantUnread, "Crusader", "without the list: not counted, and said so")
    ns.EnchantData = { rows = {
        enchantRow(7, "weapon", "Enchant Weapon - Crusader", "", { proc = { stat = "str", amount = 100, seconds = 15, perMinute = 1 } }),
        enchantRow(9, "weapon", "Enchant Weapon - Lifestealing", "", { says = "Often steal life from the enemy and give it to the wielder." }),
    } }
    local sword = ns.Items.Build({ equipLoc = "INVTYPE_WEAPON" }, {}, lines)
    near(sword.flat.str, 100 * (1 - math.exp(-0.25)))
    equal(sword.enchantUnread, nil)
    equal(sword.enchant[1], "Crusader")
    equal(sword.enchantEstimate, true)
    near(sword.enchantAdds.flat.str, 100 * (1 - math.exp(-0.25)), "and it goes with the piece it is weighed against")
    local other = ns.Items.Build({ equipLoc = "INVTYPE_WEAPON" }, {}, { { leftText = "Blade" }, { leftText = "Lifestealing", type = 15 } })
    equal(other.enchantUnread, "Lifestealing", "one the list cannot weigh either")
    -- Forever's healing enchant: both halves read
    local mace = ns.Items.Build({ equipLoc = "INVTYPE_WEAPON" }, {}, { { leftText = "Mace" }, { leftText = "Enchanted: Healing Spells +16, Damage Spells +6", type = 15 } })
    equal(mace.flat.healing, 16)
    equal(mace.flat.spellDamage, 6)
    equal(mace.enchantUnread, nil)
    equal(mace.enchantAdds.flat.healing, 16)
end)

scenario("Fiery Weapon's damage is in the model's number, and a weapon enchant is weighed in damage a second", function()
    local rows = {
        enchantRow(8, "weapon", "Enchant Weapon - Fiery Weapon", "", { proc = { damage = 40, perMinute = 6 } }),
        enchantRow(9, "twohand", "Enchant 2H Weapon - Feeble", "+1 Strength"),
    }
    local function run(enchant)
        local ns = start(nil, function(state)
            enhancement(state)
            state.enchants[80] = "Fiery Weapon"
            Mock.wear(16, 900, enchant)
        end)
        ns.EnchantData = { rows = rows }
        ns.Pool.Forget()
        open()
        return ns.Window.view, ns
    end
    local bare, ns = run(nil)
    local fiery = run(80)
    near(fiery.model.now - bare.model.now, 4, "40 damage six times a minute, on top of what you do")
    near(bare.model.weights.procDps, 1, "a point of it is a point of damage a second")
    -- on the bare weapon: Fiery Weapon is the best there is, an estimate
    local found = ns.Enchants.Suggest(bare)
    equal(#found.rows, 1)
    equal(found.rows[1].best.name, "Enchant Weapon - Fiery Weapon")
    near(found.rows[1].gain, 4)
    equal(found.rows[1].estimate, true)
    check(Mock.plain(ns.Window.EnchantWords(found.rows[1], "DPS")):find("+4 DPS - an estimate", 1, true), Mock.plain(ns.Window.EnchantWords(found.rows[1], "DPS")))
    -- and with it on, nothing better is offered
    equal(#ns.Enchants.Suggest(fiery).rows, 0)
end)

scenario("the shipped enchant list: every row reads, goes on something, and the closed ones are the closed raids'", function()
    local holder = {}
    local chunk = assert(loadfile("Data/Enchants.lua", "t", {}))
    chunk("LoadoutLabForever", holder)
    local ns = start()
    ns.EnchantData = holder.EnchantData
    local E = ns.Enchants
    local rows = E.Rows()
    check(#rows >= 190, "the rows: " .. #rows)
    local slots = { chest = 1, wrist = 1, cloak = 1, feet = 1, hands = 1, shield = 1, weapon = 1, twohand = 1, neck = 1, offhand = 1, kit = 1,
        scope = 1, counterweight = 1, headlegs = 1, shoulder = 1 }
    local weighed, closed, byName, byItem = 0, 0, {}, {}
    for _, row in ipairs(rows) do
        check(slots[row.slot], "a slot the addon knows: " .. tostring(row.slot) .. " (" .. tostring(row.name) .. ")")
        byName[row.name] = row
        if row.item then
            check(byItem[row.item] == nil, "an item once: " .. tostring(row.item))
            byItem[row.item] = row
        end
        if row.adds ~= "" then
            local adds, unread = ns.Items.ReadAdds(row.adds)
            check(adds ~= nil and #unread == 0, "every word of it is read: " .. row.name .. " - " .. row.adds)
            weighed = weighed + 1
        else
            check(type(row.says) == "string" and row.says ~= "", "its own words: " .. row.name)
        end
        if row.zone then
            check(ns.Upgrades.CLOSED[row.zone], "a closed raid: " .. row.name)
            check(not E.Open(row, "A") and not E.Open(row, "H"))
            closed = closed + 1
        end
    end
    check(weighed >= 140, "weighed: " .. weighed)
    check(closed >= 9, "closed: " .. closed)
    near(E.AddsOf(byName["Enchant Weapon - Crusader"]).flat.str, 100 * (1 - math.exp(-0.25)))
    near(E.AddsOf(byName["Enchant Weapon - Fiery Weapon"]).flat.procDps, 4)
    equal(E.AddsOf(byName["Enchant Weapon - Agility"]).flat.agi, 15)
    equal(E.AddsOf(byName["Enchant 2H Weapon - Mighty Healing Power"]).flat.healing, 100)
    equal(E.AddsOf(byName["Enchant 2H Weapon - Mighty Healing Power"]).flat.spellDamage, 34)
    equal(E.AddsOf(byName["Rugged Armor Kit"]).flat.sta, 5)
    equal(E.AddsOf(byName["Sniper Scope"]).flat.weaponDamage, 7)
    equal(E.AddsOf(byName["Enchant Weapon - Lifestealing"]), nil)
    check(not E.Open(byName["Enchant Gloves - Superior Agility"], "A"), "Ahn'Qiraj's gloves enchant is not in the game")
    check(E.Open(byName["Enchant Gloves - Superior Strength"], "A"))
    -- what no profession makes (the user, 2026-12-21: "missing head/shoulder options for arcanums and argent
    -- dawn"): a quest's arcanum on a helm or legs, the Argent Dawn's mantle on shoulders
    local helm, legs, mantle = { equipLoc = "INVTYPE_HEAD" }, { equipLoc = "INVTYPE_LEGS" }, { equipLoc = "INVTYPE_SHOULDER" }
    local arcanums = { [11645] = { "str", 8 }, [11646] = { "sta", 8 }, [11647] = { "agi", 8 }, [11648] = { "int", 8 }, [11649] = { "spi", 8 },
        [11642] = { "health", 150 }, [11622] = { "mana", 150 }, [11643] = { "armor", 125 } }
    for id, what in pairs(arcanums) do
        local row = byItem[id]
        check(row ~= nil, "the arcanum " .. id)
        equal(row.slot, "headlegs")
        equal(E.AddsOf(row).flat[what[1]], what[2], row.name .. " " .. id)
        check(E.Fits(row, helm) and E.Fits(row, legs) and not E.Fits(row, mantle), "a helm or legs: " .. id)
        check(E.Open(row, "A") and E.Open(row, "H"), "in the game for both sides: " .. id)
        check(string.find(row.how, "Quest: Libram of ", 1, true) == 1 and string.find(row.how, "Burning Steppes", 1, true), row.how)
        equal(row.by, "Quest")
    end
    local focus = E.AddsOf(byItem[18330])
    equal(focus.flat.spellPower, 8, "Arcanum of Focus: healing and damage from spells, as one")
    equal(byItem[18330].name, "Arcanum of Focus")
    check(string.find(byItem[18330].how, "Dire Maul", 1, true), byItem[18330].how)
    equal(E.AddsOf(byItem[18329]).percent.physHaste, 1, "Arcanum of Rapidity")
    equal(E.AddsOf(byItem[18329]).percent.spellHaste, 1)
    equal(E.AddsOf(byItem[18331]).percent.dodge, 1, "Arcanum of Protection")
    equal(E.AddsOf(byItem[11644]), nil, "fire resistance is not weighed")
    equal(byItem[11644].says, "Permanently adds 20 fire resistance to a leg or head slot item.")
    equal(byItem[282707], nil, "Arcanum of Binding is a quest's own, not a helm's")
    for _, id in ipairs({ 18169, 18170, 18171, 18172, 18173, 18182 }) do
        local row = byItem[id]
        check(row ~= nil, "the mantle " .. id)
        equal(row.slot, "shoulder")
        equal(row.by, "Argent Dawn")
        equal(E.AddsOf(row), nil)
        check(E.Fits(row, mantle) and not E.Fits(row, helm) and not E.Fits(row, legs), "shoulders only: " .. id)
        check(string.find(row.how, "Argent Dawn", 1, true) == 1, row.how)
    end
    equal(byItem[18169].says, "Permanently adds 5 fire resistance to a shoulder slot item.")
    check(string.find(byItem[18182].how, "Exalted", 1, true), byItem[18182].how)
    check(string.find(byItem[18173].how, "Revered", 1, true), byItem[18173].how)
end)

------------------------------------------------------------------------
-- Mana potions: in the model
------------------------------------------------------------------------
scenario("a mana potion is read: what it restores, how long until the next", function()
    local ns = start()
    local read = ns.Consumes.Parse("Major Mana Potion", { "Use: Restores 1350 to 2250 mana. (2 |4Min:Min; Cooldown)" }, 1)
    equal(read.kind, "potion")
    equal(read.mana, 1800)
    equal(read.cooldown, 120)
    local plain = ns.Consumes.Parse("Odd Mana Potion", { "Use: Restores 1,000 mana. (90 Sec Cooldown)" }, 1)
    equal(plain.mana, 1000)
    equal(plain.cooldown, 90)
    equal(ns.Consumes.Parse("Rejuvenation", { "Use: Restores 1440 to 1760 mana and health." }, 1).cooldown, 120, "no cooldown said: two minutes")
    -- not a potion: water, and a rune paid for in health
    local water = ns.Consumes.Parse("Morning Glory Dew", { "Use: Restores 4200 mana over 30 sec. Must remain seated while drinking." }, 5)
    check(not water or water.kind ~= "potion", "a drink is no potion")
    local slow = ns.Consumes.Parse("Slow Draught", { "Use: Restores 1000 to 2000 mana over 21 sec. (2 Min Cooldown)" }, 1)
    check(not slow or slow.kind ~= "potion", "mana over a while is not counted as a potion's")
    local rune = ns.Consumes.Parse("Demonic Rune", { "Use: Restores 900 to 1500 mana at the cost of 600 to 1000 life. (2 Min Cooldown)" }, 1)
    check(not rune or rune.kind ~= "potion", "a rune is on a cooldown of its own: not counted")
    -- how many in a fight: one once the first of the bar is spent, then one a cooldown
    equal(ns.Model.PotionUses(120, 180), 2)
    equal(ns.Model.PotionUses(120, 149), 1)
    equal(ns.Model.PotionUses(300, 180), 1)
    equal(ns.Model.PotionUses(60, 180), 3)
end)

scenario("what a potion restores is mana to spend in the fight", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    -- 900 mana over three minutes pays for a shock every 20 sec; with 5 a second more of potions, every 10
    near(partOf(ns.Model.Dps("melee", modelState({ manaMax = 900 }), { EARTH_SHOCK }), "Earth Shock").uses, 0.05)
    near(partOf(ns.Model.Dps("melee", modelState({ manaMax = 900, potionMana = 5 }), { EARTH_SHOCK }), "Earth Shock").uses, 0.1)
end)

scenario("the best mana potion you can drink is counted in the model, twice in a three-minute fight", function()
    local function run(prepare, after)
        local ns = start(nil, function(state)
            enhancement(state, { manaMax = 1800 })
            state.spells[2].cost = 300 -- Earth Shock: 50 mana a second on its cooldown, where the bar gives 10
            potion(state, 13444, "Major Mana Potion", "Use: Restores 1350 to 2250 mana. (2 Min Cooldown)")
            potion(state, 13443, "Superior Mana Potion", "Use: Restores 900 to 1500 mana. (2 Min Cooldown)")
            potion(state, 13446, "Major Healing Potion", "Use: Restores 1050 to 1750 health. (2 Min Cooldown)")
            potion(state, 13442, "Mighty Draught", "Use: Increases your Strength by 25 for 1 hour.")
            if prepare then
                prepare(state)
            end
        end)
        consumables(ns, { { 13442, sub = 1 }, { 13444, sub = 1, need = 49 }, { 13443, sub = 1, need = 41 }, { 13446, sub = 1, need = 45 } })
        if after then
            after(ns)
        end
        open()
        return ns.Window.view, ns
    end
    local view, ns = run()
    local potion = view.model.potion
    equal(potion.name, "Major Mana Potion", "the one that restores the most")
    equal(potion.uses, 2)
    equal(potion.mana, 1800)
    near(view.model.state.potionMana, 20, "2 x 1800 over three minutes")
    equal(#view.consumes.picks, 2, "it is no pick of the strip: the model has it")
    equal(view.consumes.picks[1].name, "Mighty Draught", "a potion that lasts is a pick like any other, and no mana potion")
    equal(view.consumes.picks[2].name, "Major Healing Potion", "the healing potion to carry stands last")
    -- '/ll ability mana potion off' leaves it out: the number is lower by what the mana paid for
    local with = view.model.now
    Mock.slash("ability mana potion off")
    check(printed("Mana Potion: left out of the model."), "said so")
    Mock.frame()
    equal(ns.Window.view.model.potion, nil)
    equal(ns.Window.view.model.state.potionMana, nil)
    check(with > ns.Window.view.model.now + 5, "more shocks with the potions: " .. with .. " against " .. ns.Window.view.model.now)
    Mock.slash("model")
    check(not printed("Mana potions:"), "not in the model's lines")
    Mock.slash("ability mana potion on")
    Mock.frame()
    near(ns.Window.view.model.now, with)
    Mock.slash("model")
    check(printed("Mana potions: Major Mana Potion, 2 a fight (1800 mana each)"), "the model says what it counts")
    -- at level 45 the major one is out of reach
    local low = run(function(state)
        state.level = 45
    end)
    equal(low.model.potion.name, "Superior Mana Potion")
    equal(low.model.potion.mana, 1200)
    -- the fight's length decides how many there is room for
    local short = run(nil, function(ns) ns.Loadout.SetFight(60) end)
    equal(short.model.potion.uses, 1)
    near(short.model.state.potionMana, 1800 / 60, "one potion in a minute")
    local long = run(nil, function(ns) ns.Loadout.SetFight(300) end)
    equal(long.model.potion.uses, 3)
    near(long.model.state.potionMana, 3 * 1800 / 300)
end)

-- the user, 2026-12-19: "on my warlock seeing 7 damage 20 healing boots out perform 13 shadow damage boots"
scenario("damage of one school is read from the stat table, the green line and an enchant's words", function()
    local ns = start()
    local LINE = "Equip: Increases damage done by Shadow spells and effects by up to 13."
    local told = ns.Items.Build({ equipLoc = "INVTYPE_FEET" }, { ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 13 }, { { leftText = "Boots" }, { leftText = LINE } })
    local out = ns.Worth.Outputs(told, {}, nil, false)
    equal(out.shadowDamage, 13, "counted once, table and line together")
    equal(out.spellDamage, 0, "not damage of every school")
    equal(out.fireDamage, 0)
    equal(#(told.uncounted or {}), 0, "the line is read: no 'an effect not counted'")
    local words = ns.Items.Build({ equipLoc = "INVTYPE_FEET" }, {}, { { leftText = "Boots" }, { leftText = LINE } })
    equal(ns.Worth.Outputs(words, {}, nil, false).shadowDamage, 13, "from the line alone")
    equal(#(words.uncounted or {}), 0)
    for key, field in pairs({ ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "holyDamage", ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "fireDamage",
        ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "natureDamage", ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "frostDamage",
        ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "arcaneDamage" }) do
        local piece = ns.Items.Build({ equipLoc = "INVTYPE_FEET" }, { [key] = 9 }, nil)
        equal(ns.Worth.Outputs(piece, {}, nil, false)[field], 9, key)
        equal(ns.Items.otherKeys[key], nil, key .. " is no longer a key nothing converts")
    end
    local odd = ns.Items.Build({ equipLoc = "INVTYPE_FEET" }, {}, { { leftText = "Boots" }, { leftText = "Equip: Increases damage done by Chaos spells and effects by up to 13." } })
    equal(#odd.uncounted, 1, "a school the game does not have is not read")
    -- an enchant's words
    equal(ns.Items.ReadAdds("Shadow Damage +20").flat.shadowDamage, 20)
    equal(ns.Items.ReadAdds("Frost Spell Damage +15").flat.frostDamage, 15)
    equal(ns.Items.ReadAdds("+20 Nature Damage").flat.natureDamage, 20)
    equal(ns.Items.ReadAdds("+7 Damage").flat.weaponDamage, 7, "plain damage is still the weapon's")
    equal(ns.Items.ReadAdds("+7 Damage").flat.shadowDamage, nil)
    check(ns.Worth.LABELS.shadowDamage == "shadow damage")
    local listed = {}
    for _, name in ipairs(ns.Worth.OUTPUTS) do
        listed[name] = true
    end
    for _, school in ipairs(ns.Model.SCHOOLS) do
        check(listed[school .. "Damage"], school .. "Damage is an output")
    end
end)

scenario("damage of one school moves that school alone, and is worth what your spells of it make of it", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    local after = ns.Model.Apply(modelState(), { shadowDamage = 13 })
    equal(after.spellPower.shadow, 213)
    equal(after.spellPower.fire, 200, "the other schools stay")
    equal(ns.Model.Apply(modelState(), { spellDamage = 13 }).spellPower.shadow, 213, "damage of every school still moves each")
    local shadowBolt = { name = "Shadow Bolt", kind = "damage", school = "shadow", flat = 500, over = 0, cast = 3, cooldown = 0, cost = 0 }
    local fireBlast = { name = "Fire Blast", kind = "damage", school = "fire", flat = 500, over = 0, cast = 0, cooldown = 8, cost = 0 }
    local w = ns.Model.Weights("caster", modelState(), { shadowBolt }).weights
    check(w.spellDamage > 0)
    near(w.shadowDamage, w.spellDamage, "all you cast is shadow: a point of shadow damage is a point of spell damage")
    equal(w.fireDamage, nil, "a school you cast nothing of is not weighed")
    equal(w.natureDamage, nil)
    local both = ns.Model.Weights("caster", modelState(), { shadowBolt, fireBlast }).weights
    check(both.shadowDamage > 0 and both.fireDamage > 0)
    near(both.shadowDamage + both.fireDamage, both.spellDamage, "the schools' shares make the whole")
    check(both.shadowDamage < both.spellDamage)
    -- melee too: a shaman's shocks
    local m = ns.Model.Weights("melee", modelState({ manaMax = 90000 }), { STORMSTRIKE, EARTH_SHOCK }).weights
    check(m.spellDamage > 0)
    near(m.natureDamage, m.spellDamage)
    -- a healer's number does not move with damage
    local heal = { name = "Wave", kind = "heal", flat = 1700, over = 0, cast = 3, cooldown = 0, cost = 0 }
    equal(ns.Model.Weights("healer", modelState(), { heal, shadowBolt }).weights.shadowDamage, nil)
end)

scenario("boots with 13 shadow damage beat boots with 7 damage and 20 healing for a shadow caster", function()
    local function run(spells)
        local ns = start(nil, function(state)
            enhancement(state, { manaMax = 90000 })
            state.spells = spells
            item(state, 2201, "Mender's Boots", "INVTYPE_FEET", { [HEALING] = 20, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 7 })
            item(state, 2202, "Shadow Boots", "INVTYPE_FEET", { ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 13 },
                { lines = { "Equip: Increases damage done by Shadow spells and effects by up to 13." } })
            Mock.wear(8, 2201)
            Mock.carry(0, 1, 2202)
        end)
        ns.Loadout.SetRole("caster")
        open()
        local row, what, _, note = rowOf(ns, "Feet")
        return what, row, note
    end
    local what, row, note = run({ { id = 25307, name = "Shadow Bolt", text = "Sends a shadowy bolt at the enemy, causing 455 to 507 Shadow damage.", cast = 3, cost = 370 } })
    equal(what, "Shadow Boots")
    check(row.gain > 0)
    check(not tostring(note):find("not counted", 1, true), "its line is counted: " .. tostring(note))
    -- a caster of another school has no use for them
    equal((run({ { id = 10392, name = "Lightning Bolt", text = "Casts a bolt of lightning at the target for 400 Nature damage.", cast = 2.5, cost = 50 } })), "Mender's Boots")
end)

scenario("an elixir of one school's damage is read as that school's", function()
    local ns = start()
    local P = ns.Consumes.Parse
    equal(P("Elixir of Shadow Power", { "Use: Increases spell shadow damage by up to 40 for 30 min." }).flat.shadowDamage, 40)
    equal(P("Elixir of Shadow Power", { "Use: Increases spell shadow damage by up to 40 for 30 min." }).flat.spellDamage, nil, "not every school's")
    equal(P("Elixir of Greater Firepower", { "Use: Increases spell fire damage by up to 40 for 30 min." }).flat.fireDamage, 40)
    equal(P("Elixir of Frost Power", { "Use: Increases frost spell damage by up to 15 for 30 min." }).flat.frostDamage, 15)
    equal(P("Odd Elixir", { "Use: Increases damage done by Arcane spells and effects by up to 20 for 30 min." }).flat.arcaneDamage, 20)
    equal(P("Greater Arcane Elixir", { "Use: Increases spell damage by up to 35 for 1 hour." }).flat.spellDamage, 35, "the plain one is still every school's")
    equal(P("Greater Arcane Elixir", { "Use: Increases spell damage by up to 35 for 1 hour." }).flat.arcaneDamage, nil)
end)

-- the user, 2026-12-19: "now it is simming a 13 fire damage boots as an upgarde, i am an affliction lock shadow is
-- definitely my best damage school" / "it should be simming for my char, my spec". His saved file: Drain Life and
-- Siphon Life left out as "a strike, not a spell", his talent for the drains not counted, Searing Pain the filler.
local DRAIN_TALENT = "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by 12% per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a maximum increase of 36%."

scenario("a drain is a shadow spell, and a talent's share for each of your effects on the target is counted", function()
    local ns = start()
    local function spell(name, text, more)
        local entry = { name = name, text = text, parsed = ns.Spells.Parse(text), cast = 0, cooldown = 0, cost = 100, power = "mana" }
        for key, value in pairs(more or {}) do
            entry[key] = value
        end
        return entry
    end
    local book = {
        spell("Corruption", "Corrupts the target, causing 483 Shadow damage over 18 sec."),
        spell("Bane of Agony", "Banes the target with agony, causing 528 Shadow damage over 24 sec."),
        spell("Siphon Life", "Transfers 15 health from the target to the caster every 3 sec. Lasts 30 sec."),
        spell("Drain Life", "Transfers 29 health every 1 sec from the target to the caster. Lasts 5 sec.", { cast = 5 }),
        spell("Shadow Bolt", "Sends a shadowy bolt at the enemy, causing 270 to 285 Shadow damage.", { cast = 3 }),
        spell("Sinister Strike", "An instant strike that causes 68 damage in addition to your normal weapon damage.", { cooldown = 6 }),
        spell("Gouge", "Causes 50 damage to the target.", { cooldown = 10 }),
    }
    local function run(off, talents)
        local used, skipped = ns.Spells.For("caster", book, off or {}, talents)
        local by, why = {}, {}
        for _, ability in ipairs(used) do by[ability.name] = ability end
        for _, entry in ipairs(skipped) do why[entry.name] = entry.why end
        return by, why
    end
    local by, why = run()
    equal(why["Drain Life"], nil)
    equal(why["Siphon Life"], nil)
    equal(why["Sinister Strike"], "a strike, not a spell", "a strike off the weapon is still none")
    equal(why["Gouge"], "a strike, not a spell", "damage with no school in its words, and nothing drained")
    equal(ns.Spells.Parse("Causes 50 damage to the target.").damage.drained, nil)
    equal(ns.Spells.Parse("Transfers 29 health every 1 sec from the target to the caster. Lasts 5 sec.").damage.drained, true)
    equal(by["Drain Life"].school, "shadow")
    equal(by["Drain Life"].over, 145)
    equal(by["Siphon Life"].school, "shadow")
    equal(by["Siphon Life"].over, 150)
    equal(by["Siphon Life"].duration, 30)
    equal(by["Drain Life"].boost, nil, "no talent: nothing more")
    -- the talent: 12% for each of the three that is among what you cast, 36% at most
    by = run(nil, { DRAIN_TALENT })
    near(by["Drain Life"].over, 145 * 1.36)
    near(by["Drain Life"].boost, 1.36)
    equal(by["Shadow Bolt"].flat, 277.5, "a spell it does not name stays")
    equal(by["Shadow Bolt"].boost, nil)
    equal(by["Corruption"].over, 483, "the effects it counts are not themselves raised")
    by = run({ ["Siphon Life"] = true }, { DRAIN_TALENT })
    near(by["Drain Life"].over, 145 * 1.24, "one of them switched off: two are on the target")
    by = run(nil, { (DRAIN_TALENT:gsub("36%%", "20%%")) })
    near(by["Drain Life"].over, 145 * 1.20, "no more than the most it says")
    by = run(nil, { (DRAIN_TALENT:gsub(", up to a maximum increase of 36%%", "")) })
    near(by["Drain Life"].over, 145 * 1.36, "no most said: all of them")
    by = run(nil, { DRAIN_TALENT, DRAIN_TALENT })
    near(by["Drain Life"].over, 145 * 1.36, "the same words twice are one talent")
    -- a plain raise is in the spellbook's own numbers already: never counted a second time
    by = run(nil, { "Increases the damage done by your Shadow Bolt and Drain Life spells by 10%." })
    equal(by["Shadow Bolt"].flat, 277.5)
    equal(by["Drain Life"].over, 145)
    -- a direct amount is raised too
    local bolt = { spell("Shadow Bolt", "Sends a shadowy bolt at the enemy, causing 270 to 285 Shadow damage.", { cast = 3 }),
        spell("Corruption", "Corrupts the target, causing 483 Shadow damage over 18 sec.") }
    local used = ns.Spells.For("caster", bolt, {}, { "Increases the damage done by your Shadow Bolt spell by 10% per each of your Corruption effects active on the target." })
    near(used[1].flat, 277.5 * 1.1)
    -- two names with no comma between them
    local pair = { "Increases the damage done by your Shadow Bolt and Drain Life spells by 10% per each of your Corruption and Siphon Life effects active on the target." }
    by = run(nil, pair)
    near(by["Shadow Bolt"].flat, 277.5 * 1.2)
    near(by["Drain Life"].over, 145 * 1.2)
    equal(by["Bane of Agony"].over, 528)
    -- a healer's list is not touched
    local heals = ns.Spells.For("healer", { spell("Drain Life", "Heals you for 100.", { cast = 5 }), spell("Corruption", "Heals a friendly target for 50.", { cast = 2 }) },
        {}, { DRAIN_TALENT })
    equal(heals[1].flat, 100)
end)

scenario("spell power's share goes by the cast's own length, not by what haste has made of it", function()
    local ns = start()
    local direct = ns.Model.Coefficients({ flat = 100, over = 0, cast = 2.609, baseCast = 3 })
    near(direct, 3 / 3.5)
    near((ns.Model.Coefficients({ flat = 100, over = 0, cast = 2.609 })), 2.609 / 3.5, "no length of its own known: the cast's")
    near((ns.Model.Coefficients({ flat = 100, over = 0, cast = 1.304, baseCast = 1.5 })), 1.5 / 3.5)
    near((ns.Model.Coefficients({ flat = 100, over = 0, cast = 0 })), 1.5 / 3.5, "an instant: a second and a half")
    -- the spellbook: the cast the client tells is the hasted one
    local hasted = start(nil, function(state)
        enhancement(state, { spellHaste = 15 })
        state.spells = { { id = 1106, name = "Shadow Bolt", text = "Sends a shadowy bolt at the enemy, causing 270 to 285 Shadow damage.", cast = 2.609, cost = 160 } }
    end)
    local known = hasted.Spells.Known()
    near(known[1].cast, 2.609)
    near(known[1].baseCast, 2.609 * 1.15)
    local used = hasted.Spells.For("caster", known, {})
    near(used[1].baseCast, 2.609 * 1.15, "handed on to the model")
    near(used[1].cast, 2.609, "the time it takes stays the hasted one")
    local plain = start(nil, function(state)
        enhancement(state)
        state.spells = { { id = 1106, name = "Shadow Bolt", text = "Sends a shadowy bolt at the enemy, causing 270 to 285 Shadow damage.", cast = 3, cost = 160 } }
    end)
    near(plain.Spells.Known()[1].baseCast, 3, "no haste told: the cast as it is")
end)

scenario("a point is weighed with what you cast now: more of one school does not swap the filler inside the sum", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    -- Shadow Bolt and Searing Pain do the same a second by design (half the damage in half the time):
    -- the one whose school you have more of is the filler, by a hair
    local bolt = { name = "Shadow Bolt", kind = "damage", school = "shadow", flat = 277.5, over = 0, cast = 3, cooldown = 0, cost = 0 }
    local pain = { name = "Searing Pain", kind = "damage", school = "fire", flat = 137.5, over = 0, cast = 1.5, cooldown = 0, cost = 0 }
    local state = modelState()
    local base = ns.Model.Dps("caster", state, { bolt, pain })
    check(partOf(base, "Shadow Bolt") and not partOf(base, "Searing Pain"), "the bolt is the filler")
    local w = ns.Model.Weights("caster", state, { bolt, pain }).weights
    equal(w.fireDamage, 0, "you cast nothing of fire: fire damage is worth nothing, not a swap to Searing Pain")
    check(w.shadowDamage > 0)
    near(w.shadowDamage, w.spellDamage, "all you cast is shadow")
    -- the number itself is free to choose: with that much more fire, Searing Pain it is
    local fiery = ns.Model.Dps("caster", ns.Model.Apply(state, { fireDamage = 50 }), { bolt, pain })
    check(partOf(fiery, "Searing Pain") and not partOf(fiery, "Shadow Bolt"))
    -- and the weights taken there are fire's
    local there = ns.Model.Weights("caster", ns.Model.Apply(state, { fireDamage = 50 }), { bolt, pain }).weights
    equal(there.shadowDamage, 0)
    check(there.fireDamage > 0)
    equal(state.hold, nil, "the state handed in is left as it was")
    -- each of the model's orders is kept apart: short of mana, the cheap one first is still the plan
    local cheap = { name = "Cheap", kind = "damage", school = "shadow", flat = 300, over = 0, cast = 3, cooldown = 0, cost = 10, power = "mana" }
    local dear = { name = "Dear", kind = "damage", school = "shadow", flat = 400, over = 0, cast = 3, cooldown = 0, cost = 100, power = "mana" }
    local short = modelState({ manaMax = 3600 })
    local plain = ns.Model.Dps("caster", short, { cheap, dear })
    check(partOf(plain, "Cheap") and not partOf(plain, "Dear"), "the cheap one, all the time")
    near(ns.Model.Weights("caster", short, { cheap, dear }).total, plain.total, "the weights' own sum is the plain one")
end)

scenario("an affliction warlock's sum is in shadow: drains with the talent, not Searing Pain", function()
    -- his own numbers (level 35, 15% haste, the casts as the client told them)
    local function run(more)
        local ns = start(nil, function(state)
            enhancement(state, { spellPower = 217, spellCrit = 15.851, manaMax = 2068, regenCasting = 10, haste = 15, spellHaste = 15 })
            state.level = 35
            state.talents[1] = { DRAIN_TALENT }
            state.spells = {
                { id = 6217, name = "Bane of Agony", text = "Banes the target with agony, causing 528 Shadow damage over 24 sec.", cost = 90 },
                { id = 7648, name = "Corruption", text = "Corrupts the target, causing 483 Shadow damage over 18 sec.", cost = 160 },
                { id = 8288, name = "Drain Soul", text = "Drains the soul of the target, causing 339 Shadow damage over 15 sec.", cost = 125, lines = { "Channeled" } },
                { id = 2941, name = "Immolate", text = "Burns the enemy for 107 Fire damage and then an additional 236 Fire damage over 15 sec.", cast = 1.739, cost = 155 },
                { id = 17920, name = "Searing Pain", text = "Inflict searing pain on the enemy target, causing 131 to 144 Fire damage.", cast = 1.304, cost = 91 },
                { id = 1106, name = "Shadow Bolt", text = "Sends a shadowy bolt at the enemy, causing 270 to 285 Shadow damage.", cast = 2.609, cost = 160 },
                { id = 709, name = "Drain Life", text = "Transfers 45 health every 1 sec from the target to the caster. Lasts 5 sec.", cost = 125, lines = { "Channeled" } },
                { id = 18265, name = "Siphon Life", text = "Transfers 22 health from the target to the caster every 3 sec. Lasts 30 sec.", cost = 150 },
            }
            item(state, 2201, "Mender's Boots", "INVTYPE_FEET", { [HEALING] = 20, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 7 })
            item(state, 2202, "Shadow Boots", "INVTYPE_FEET", { ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 13 })
            item(state, 2203, "Fire Boots", "INVTYPE_FEET", { ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = 13 })
            Mock.wear(8, 2201)
            Mock.carry(0, 1, 2203)
            if more then
                more(state)
            end
        end)
        ns.Loadout.SetRole("caster")
        open()
        local _, what = rowOf(ns, "Feet")
        return what, ns.Window.view.model
    end
    local what, model = run(function()
        Mock.carry(0, 2, 2202)
    end)
    equal(what, "Shadow Boots")
    local w = model.weights
    check(w.shadowDamage > 2 * (w.fireDamage or 0), "shadow " .. tostring(w.shadowDamage) .. " against fire " .. tostring(w.fireDamage))
    local names = {}
    for _, part in ipairs(model.parts) do
        names[part.name] = part
    end
    check(names["Siphon Life"], "Siphon Life is cast")
    for _, ability in ipairs(model.abilities) do
        if ability.name == "Drain Life" then
            near(ability.boost, 1.36, "the talent is counted in the set's own sum")
        end
        if ability.name == "Shadow Bolt" then
            near(ability.baseCast, 3, "three seconds of its own")
        end
    end
    check(names["Corruption"] and names["Bane of Agony"])
    equal(names["Searing Pain"], nil, "Searing Pain is not the filler")
end)

-- the user, 2026-12-19: "Count Life Tap"
local LIFE_TAP = "Converts 300 Health into 300 Mana for you. Spirit increases the amount converted."

scenario("Life Tap: the mana a warlock is short of costs time, not casts", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    local read = ns.Spells.LifeTap(LIFE_TAP)
    equal(read.mana, 300)
    equal(read.health, 300)
    equal(read.spirit, true)
    local classic = ns.Spells.LifeTap("Converts 1,424 health into 1,500 mana.")
    equal(classic.health, 1424)
    equal(classic.mana, 1500)
    equal(classic.spirit, nil)
    equal(ns.Spells.LifeTap("Sends a shadowy bolt at the enemy, causing 270 to 285 Shadow damage."), nil)
    equal(ns.Spells.LifeTap(nil), nil)

    local bolt = { name = "Bolt", kind = "damage", school = "shadow", flat = 400, over = 0, cast = 3, cooldown = 0, cost = 150, power = "mana" }
    local tap = { mana = 300, health = 300 }
    local value = ns.Model.Value(modelState(), bolt, ns.Model.Tables(modelState()))
    -- no mana at all and no Life Tap: nothing is cast
    near(ns.Model.Dps("caster", modelState({ manaMax = 0 }), { bolt }).total, 0)
    -- with it: half a tap (0.75 sec of a 1.5 sec tap) for every bolt
    local dry = ns.Model.Dps("caster", modelState({ manaMax = 0, lifeTap = tap }), { bolt })
    near(partOf(dry, "Bolt").uses, 1 / 3.75)
    near(partOf(dry, "Life Tap").uses, 0.5 / 3.75)
    near(partOf(dry, "Life Tap").amount, 0)
    near(dry.total, value / 3.75)
    -- the mana you have and get back is spent first: 20 a second pays for a tenth of a second of taps
    local some = ns.Model.Dps("caster", modelState({ manaMax = 3600, lifeTap = tap }), { bolt })
    near(partOf(some, "Bolt").uses, 1.1 / 3.75)
    near(partOf(some, "Life Tap").uses, (1.1 / 3.75 * 150 - 20) / 300)
    -- mana to spare: no tap at all
    local rich = ns.Model.Dps("caster", modelState({ manaMax = 90000, lifeTap = tap }), { bolt })
    near(partOf(rich, "Bolt").uses, 1 / 3)
    equal(partOf(rich, "Life Tap"), nil)
    -- ... and the time the mana "gives back" is no time to cast a second spell in
    local second = { name = "Second", kind = "damage", school = "shadow", flat = 390, over = 0, cast = 3, cooldown = 0, cost = 150, power = "mana" }
    local two = ns.Model.Dps("caster", modelState({ manaMax = 90000, lifeTap = tap }), { bolt, second })
    near(two.total, value / 3, "one spell at a time")
    equal(partOf(two, "Second"), nil)
    equal(partOf(two, "Life Tap"), nil)
    -- a bigger tap is less time
    near(partOf(ns.Model.Dps("caster", modelState({ manaMax = 0, lifeTap = { mana = 600, health = 600 } }), { bolt }), "Bolt").uses, 1 / 3.375)
    -- what a spell costs is time now: the dear one is worth its taps here, and is cast instead of the free one
    local dear = { name = "Dear", kind = "damage", school = "shadow", flat = 600, over = 0, cast = 1.5, cooldown = 0, cost = 150, power = "mana" }
    local free = { name = "Free", kind = "damage", school = "shadow", flat = 250, over = 0, cast = 1.5, cooldown = 0, cost = 0 }
    local both = ns.Model.Dps("caster", modelState({ manaMax = 0, lifeTap = tap }), { dear, free })
    near(partOf(both, "Dear").uses, 1 / 2.25)
    equal(partOf(both, "Free"), nil)
    local without = ns.Model.Dps("caster", modelState({ manaMax = 0 }), { dear, free })
    equal(partOf(without, "Dear"), nil, "without Life Tap there is nothing to pay it with")
    -- ... and not worth them here: 1.5 sec of taps for 300 against 250 for nothing
    local costly = { name = "Dear", kind = "damage", school = "shadow", flat = 300, over = 0, cast = 1.5, cooldown = 0, cost = 300, power = "mana" }
    local cheap = ns.Model.Dps("caster", modelState({ manaMax = 0, lifeTap = tap }), { costly, free })
    near(partOf(cheap, "Free").uses, 1 / 1.5)
    equal(partOf(cheap, "Dear"), nil)
    equal(partOf(cheap, "Life Tap"), nil)
    -- flat out, mana is no object either way
    ns.Model.PACED_SHARE = 0
    local flat = ns.Model.Dps("caster", modelState({ manaMax = 0, lifeTap = tap }), { bolt })
    near(partOf(flat, "Bolt").uses, 1 / 3)
    equal(partOf(flat, "Life Tap"), nil)
    -- a state with no Life Tap is as before, and a tap of nothing is none
    ns.Model.PACED_SHARE = 1
    near(ns.Model.Dps("caster", modelState({ manaMax = 0, lifeTap = { mana = 0, health = 0 } }), { bolt }).total, 0)
end)

scenario("Life Tap: mana back is worth the tap it saves, and Spirit makes the tap bigger", function()
    local ns = start()
    ns.Model.PACED_SHARE = 1
    local bolt = { name = "Bolt", kind = "damage", school = "shadow", flat = 400, over = 0, cast = 3, cooldown = 0, cost = 150, power = "mana" }
    local state = modelState({ manaMax = 3600, lifeTap = { mana = 300, health = 300 } })
    local value = ns.Model.Value(state, bolt, ns.Model.Tables(state))
    local w = ns.Model.Weights("caster", state, { bolt }).weights
    -- 5 mana per 5 sec = 1 mana a second = 0.005 sec of taps saved a second
    near(w.mp5Casting, value * 0.005 / 3.75 / 5)
    -- ten more mana a tap: 150 mana cost 150 / 310 of a tap
    local after = ns.Model.Apply(state, { tapMana = 10 })
    equal(after.lifeTap.mana, 310)
    equal(state.lifeTap.mana, 300, "the state handed in is left as it was")
    local more = ns.Model.Dps("caster", after, { bolt }).total
    near(w.tapMana, (more - ns.Model.Dps("caster", state, { bolt }).total) / 10)
    check(w.tapMana > 0)
    -- the order of the spells with their taps counted is its own, also inside the weights' sum: 600 for
    -- 150 mana is the best for its time alone, 500 for 30 the best with the taps
    local big = { name = "Big", kind = "damage", school = "shadow", flat = 600, over = 0, cast = 1.5, cooldown = 0, cost = 150, power = "mana" }
    local thrifty = { name = "Thrifty", kind = "damage", school = "shadow", flat = 500, over = 0, cast = 1.5, cooldown = 0, cost = 30, power = "mana" }
    local dry = modelState({ manaMax = 0, lifeTap = { mana = 300, health = 300 } })
    local plain = ns.Model.Dps("caster", dry, { big, thrifty })
    check(partOf(plain, "Thrifty") and not partOf(plain, "Big"))
    near(ns.Model.Weights("caster", dry, { big, thrifty }).total, plain.total)
    -- no Life Tap: no such weight, and nothing to add to
    equal(ns.Model.Weights("caster", modelState({ manaMax = 3600 }), { bolt }).weights.tapMana, nil)
    equal(ns.Model.Apply(modelState(), { tapMana = 10 }).lifeTap, nil)
    -- a piece's Spirit is mana a tap, where the tap's words say so
    local piece = ns.Items.Build({ equipLoc = "INVTYPE_HEAD" }, { ITEM_MOD_SPIRIT_SHORT = 10 }, nil)
    equal(ns.Worth.Outputs(piece, {}, { tapPerSpirit = 1 }, false).tapMana, 10)
    equal(ns.Worth.Outputs(piece, {}, nil, false).tapMana, 0)
    check(ns.Worth.LABELS.tapMana)
end)

scenario("a warlock who knows Life Tap is weighed with it; '/ll ability life tap off' leaves it out", function()
    local function run(more)
        local ns = start(nil, function(state)
            enhancement(state, { spellPower = 217, spellCrit = 15, manaMax = 2068, regenCasting = 10 })
            state.spells = {
                { id = 7648, name = "Corruption", text = "Corrupts the target, causing 483 Shadow damage over 18 sec.", cost = 160 },
                { id = 1106, name = "Shadow Bolt", text = "Sends a shadowy bolt at the enemy, causing 270 to 285 Shadow damage.", cast = 3, cost = 160 },
                { id = 1454, name = "Life Tap", text = "Converts 30 Health into 30 Mana for you. Spirit increases the amount converted." },
                { id = 1456, name = "Life Tap", text = LIFE_TAP },
            }
            item(state, 2301, "Spirit Hat", "INVTYPE_HEAD", { ITEM_MOD_SPIRIT_SHORT = 20 })
            Mock.carry(0, 1, 2301)
            if more then
                more(state)
            end
        end)
        ns.Loadout.SetRole("caster")
        open()
        return ns, ns.Window.view
    end
    local ns, view = run()
    local model = view.model
    equal(model.lifeTap.mana, 300)
    equal(model.lifeTap.health, 300)
    equal(model.state.lifeTap.mana, 300)
    local taps
    for _, part in ipairs(model.nowParts) do
        if part.name == "Life Tap" then
            taps = part
        end
    end
    check(taps and taps.uses > 0, "taps are in the sum")
    check((model.weights.tapMana or 0) > 0, "Spirit counts for the tap")
    local head, what = rowOf(ns, "Head")
    equal(what, "Spirit Hat", "its Spirit makes every tap bigger")
    local function tapPart(row)
        for _, part in ipairs(row.parts or {}) do
            if part.output == "tapMana" then
                return part
            end
        end
    end
    check(tapPart(head) and tapPart(head).amount > 0, "the hat's Spirit is counted as mana a tap")
    Mock.printed = {}
    Mock.slash("model")
    check(printed("Life Tap: 300 mana for 300 health"), "the model says what it counts")
    check(not printed("0  Life Tap"), "the taps are no line of damage")
    local with, withMp5 = model.now, model.weights.mp5Casting
    Mock.slash("ability life tap off")
    Mock.frame()
    local off = ns.Window.view.model
    equal(off.lifeTap, nil)
    equal(off.state.lifeTap, nil)
    equal(off.weights.tapMana, nil)
    equal(tapPart((rowOf(ns, "Head"))), nil, "no tap: its Spirit is no mana a tap")
    check(with > off.now + 5, "more is cast with the taps: " .. with .. " against " .. off.now)
    check(off.weights.mp5Casting > withMp5 * 1.5, "without the tap, mana back is worth far more: " .. off.weights.mp5Casting .. " against " .. withMp5)
    Mock.printed = {}
    Mock.slash("model")
    check(not printed("Life Tap:"))
    -- a class without it
    local other = select(2, run(function(state)
        table.remove(state.spells, 4)
        table.remove(state.spells, 3)
    end))
    equal(other.model.lifeTap, nil)
end)

-- the user, 2026-12-20: "i feel like we should see the ladder of dps impact on enchants just like gear"
local function enchantWorld(state)
    state.enchants[77] = "+7 Strength"
    state.enchants[78] = "+9 Strength"
    state.enchants[79] = "Minor Speed"
    item(state, 1001, "Old Gloves", "INVTYPE_HAND", { [STR] = 10 })
    item(state, 1002, "Old Bracers", "INVTYPE_WRIST", { [STR] = 5 })
    item(state, 1003, "Old Cloak", "INVTYPE_CLOAK", { [STR] = 5 })
    item(state, 1004, "Old Boots", "INVTYPE_FEET", { [STR] = 5 })
    item(state, 1005, "Old Helm", "INVTYPE_HEAD", { [STR] = 5 })
    Mock.wear(10, 1001, 77)
    Mock.wear(9, 1002)
    Mock.wear(15, 1003)
    Mock.wear(8, 1004, 78)
    Mock.wear(1, 1005)
end
local function enchantData(ns)
    ns.EnchantData = { rows = {
        enchantRow(1, "hands", "Enchant Gloves - Greater Strength", "+10 Strength"),
        enchantRow(2, "hands", "Enchant Gloves - Superior Strength", "+17 Strength"),
        enchantRow(3, "hands", "Enchant Gloves - Raid Strength", "+40 Strength", { zone = 3428 }),
        enchantRow(4, "hands", "Enchant Gloves - Their Strength", "+30 Strength", { side = "H" }),
        enchantRow(5, "wrist", "Enchant Bracer - Superior Strength", "+9 Strength"),
        enchantRow(6, "wrist", "Enchant Bracer - Superior Spirit", "+9 Spirit"),
        enchantRow(7, "cloak", "Enchant Cloak - Resistance", "", { says = "+5 All Resistances" }),
        enchantRow(8, "feet", "Enchant Boots - Strength", "+9 Strength"),
        enchantRow(9, "hands", "Enchant Gloves - Lesser Strength", "+7 Strength"),
        enchantRow(10, "hands", "Enchant Gloves - Minor Strength", "+3 Strength"),
        enchantRow(11, "hands", "Enchant Gloves - Riding Skill", "", { says = "Minor mount speed" }),
        enchantRow(12, "hands", "Enchant Gloves - Might", "+14 Attack Power"),
        enchantRow(13, "hands", "Heavy Armor Kit", "+13 Attack Power", { item = 4265 }),
    } }
end

-- the user, 2026-12-20: "i want the enchatns to be more connected to the slot" - asked how: a small enchant
-- square on each slot
local function square(ns, slotName)
    for index, slot in ipairs(ns.Pool.SLOTS) do
        if slot.name == slotName then
            return ns.Window.slots[index].enchant
        end
    end
    error("no slot " .. slotName, 2)
end

scenario("every slot has its enchant square: what is on, whether something better exists, a click for its ladder", function()
    local ns = start(nil, enchantWorld)
    enchantData(ns)
    ns.cdb.upgradeLower = nil
    open()
    local view = ns.Window.view
    -- what the square knows
    local hands = ns.Enchants.SlotState(view, 10)
    equal(hands.shown, true)
    equal(hands.on, "+7 Strength")
    equal(hands.better, 2)
    equal(hands.best.name, "Enchant Gloves - Superior Strength")
    near(hands.best.gain, 20)
    check(ns.Enchants.SlotState(view, 10) == hands, "worked out once for a view")
    local wrist = ns.Enchants.SlotState(view, 9)
    equal(wrist.shown, true)
    equal(wrist.on, nil, "a bare piece")
    equal(wrist.better, 1)
    local feet = ns.Enchants.SlotState(view, 8)
    equal(feet.on, "+9 Strength")
    equal(feet.better, 0)
    equal(feet.best, nil)
    equal(ns.Enchants.SlotState(view, 15).shown, true, "something goes on the cloak, weighed or not")
    equal(ns.Enchants.SlotState(view, 15).better, 0)
    equal(ns.Enchants.SlotState(view, 1).shown, false, "nothing in the list goes on a helm")
    equal(ns.Enchants.SlotState(view, 2).shown, false, "an empty slot")
    equal(ns.Enchants.SlotState(nil, 10).shown, false)
    -- on the window
    local h, w, f, head = square(ns, "Hands"), square(ns, "Wrist"), square(ns, "Feet"), square(ns, "Head")
    equal(h:IsShown(), true)
    equal(h.better, true, "a better one exists: the green edge")
    equal(h.icon:IsShown(), true, "something is on: its picture")
    equal(w:IsShown(), true)
    equal(w.better, true)
    equal(w.icon:IsShown(), false, "nothing on: an empty square")
    equal(f:IsShown(), true)
    equal(f.better, false)
    equal(f.icon:IsShown(), true)
    equal(head:IsShown(), false)
    -- hover
    h:GetScript("OnEnter")(h)
    local shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(shown:find("Enchant: Hands", 1, true), shown)
    check(shown:find("On Old Gloves: +7 Strength", 1, true), shown)
    check(shown:find("Best enchant: Enchant Gloves - Superior Strength (+17 Strength): +20 attack power over +7 Strength", 1, true), shown)
    check(shown:find("Enchanting 300: any Enchanting trainer", 1, true), shown)
    check(shown:find("Click: every enchant for this slot.", 1, true), shown)
    w:GetScript("OnEnter")(w)
    shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(shown:find("Nothing on Old Bracers.", 1, true), shown)
    check(shown:find("Best enchant: Enchant Bracer - Superior Strength", 1, true), shown)
    f:GetScript("OnEnter")(f)
    shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(shown:find("On Old Boots: +9 Strength", 1, true), shown)
    check(shown:find("No enchant in the list beats it.", 1, true), shown)
    check(not shown:find("Best enchant:", 1, true), shown)
    -- a click on the square: the slot's enchants; once more: closed
    h:Click()
    equal(ns.UpgradeList.IsShown(), true)
    equal(ns.UpgradeList.Mode(), "enchants")
    equal(Mock.plain(ns.UpgradeList.Title()), "Enchants for: Hands")
    h:Click()
    equal(ns.UpgradeList.IsShown(), false)
    -- the slot's picture: its pieces; then the square: the same slot's enchants, not closed
    click(ns, "Hands")
    equal(ns.UpgradeList.IsShown(), true)
    equal(ns.UpgradeList.Mode(), "pieces")
    h:Click()
    equal(ns.UpgradeList.IsShown(), true)
    equal(ns.UpgradeList.Mode(), "enchants")
    click(ns, "Hands")
    equal(ns.UpgradeList.IsShown(), true)
    equal(ns.UpgradeList.Mode(), "pieces", "and back")
    click(ns, "Hands")
    equal(ns.UpgradeList.IsShown(), false)
    -- another slot's square while one is open: that slot's enchants
    h:Click()
    w:Click()
    equal(ns.UpgradeList.IsShown(), true)
    equal(Mock.plain(ns.UpgradeList.Title()), "Enchants for: Wrist")
    equal(#Mock.errors, 0)
end)

scenario("a slot's enchants are a ladder like its pieces: better above yours, sidegrades and downgrades below", function()
    local ns = start(nil, enchantWorld)
    enchantData(ns)
    ns.cdb.upgradeLower = nil
    open()
    local view = ns.Window.view
    local ladder = ns.Enchants.Ladder(view, 10, true)
    local names = {}
    for _, row in ipairs(ladder.rows) do
        names[#names + 1] = row.name
    end
    equal(table.concat(names, " / "), "Enchant Gloves - Superior Strength / Enchant Gloves - Greater Strength / Enchant Gloves - Lesser Strength"
        .. " / Enchant Gloves - Might / Heavy Armor Kit / Enchant Gloves - Minor Strength / Enchant Gloves - Riding Skill",
        "the best first; the closed raid's and the other faction's are not in it")
    near(ladder.rows[1].gain, 20)
    near(ladder.rows[2].gain, 6)
    equal(ladder.rows[3].pick, true, "the one that is on, in its place")
    near(ladder.rows[3].gain, 0)
    equal(ladder.rows[4].side, true, "worth the same: a sidegrade")
    equal(ladder.rows[4].loses, nil, "and no loss")
    near(ladder.rows[4].gain, 0)
    equal(ladder.rows[5].side, true, "the gloves with it come to 33 for 34: within a twentieth")
    equal(ladder.rows[5].loses, true)
    equal(ladder.rows[6].loses, true)
    equal(ladder.rows[6].side, nil)
    near(ladder.rows[6].gain, -8)
    equal(ladder.rows[7].unweighed, true, "one the number cannot weigh comes last")
    equal(ladder.better, 2)
    equal(ladder.sides, 2)
    equal(ladder.downs, 1)
    equal(ladder.unweighed, 1)
    -- what is below yours, hidden
    local top = ns.Enchants.Ladder(view, 10, false)
    equal(#top.rows, 2)
    equal(top.better, 2)
    -- a bare piece: "no enchant" is the mark; what adds nothing for the role is left out and counted
    local wrist = ns.Enchants.Ladder(view, 9, true)
    equal(#wrist.rows, 2)
    equal(wrist.rows[1].name, "Enchant Bracer - Superior Strength")
    near(wrist.rows[1].gain, 18)
    equal(wrist.rows[2].pick, true)
    equal(wrist.rows[2].name, "No enchant")
    equal(wrist.rows[2].none, true)
    equal(wrist.nothing, 1, "9 Spirit adds nothing here")
    equal(ns.Enchants.LadderStatus(wrist), "1 better enchant, in attack power. 1 adds nothing for this role.")
    equal(ns.Enchants.LadderStatus(feet or ns.Enchants.Ladder(view, 8, true)), "No enchant in the list beats what is on.")
    -- the best is on: yours first
    local feet = ns.Enchants.Ladder(view, 8, true)
    equal(#feet.rows, 1)
    equal(feet.rows[1].pick, true)
    equal(feet.rows[1].name, "Enchant Boots - Strength")
    equal(feet.better, 0)
    -- only what cannot be weighed goes on the cloak; nothing at all on a helm; an empty slot
    local cloak = ns.Enchants.Ladder(view, 15, true)
    equal(#cloak.rows, 2)
    equal(cloak.rows[1].pick, true)
    equal(cloak.rows[2].unweighed, true)
    local head = ns.Enchants.Ladder(view, 1, true)
    equal(#head.rows, 0)
    equal(head.why, "No enchant in the list goes on this slot.")
    equal(ns.Enchants.Ladder(view, 2, true).why, "Nothing is picked for this slot.")
    equal(ns.Enchants.Ladder(nil, 10, true).why, "The set has not been worked out yet.")
end)

scenario("a piece with an enchant on a slot the list has nothing for still shows what is on", function()
    local ns = start(nil, function(state)
        enchantWorld(state)
        Mock.wear(1, 1005, 78)
    end)
    enchantData(ns)
    open()
    local head = ns.Enchants.Ladder(ns.Window.view, 1, true)
    equal(head.why, nil)
    equal(#head.rows, 1)
    equal(head.rows[1].pick, true)
    equal(head.rows[1].name, "+9 Strength")
    equal(head.rows[1].none, nil)
end)

scenario("an enchant on the piece that the list does not know is still the mark of its ladder", function()
    local ns = start(nil, function(state)
        enchantWorld(state)
        state.enchants[77] = "+8 Strength"
    end)
    enchantData(ns)
    open()
    local ladder = ns.Enchants.Ladder(ns.Window.view, 10, true)
    equal(ladder.rows[3].pick, true)
    equal(ladder.rows[3].name, "+8 Strength", "by its own words")
    equal(ladder.rows[3].enchant, nil)
    near(ladder.rows[1].gain, 18)
    equal(ladder.rows[4].name, "Enchant Gloves - Lesser Strength", "of two worth the same, by name")
    equal(ladder.rows[5].name, "Enchant Gloves - Might")
    equal(ladder.rows[5].side, nil, "the gloves with it come to 34 for 36: a downgrade")
    equal(ladder.rows[5].loses, true)
    -- one the number does not read (a speed enchant): the mark is worth nothing, and says so
    local odd = start(nil, function(state)
        enchantWorld(state)
        Mock.wear(10, 1001, 79)
    end)
    enchantData(odd)
    open()
    local unread = odd.Enchants.Ladder(odd.Window.view, 10, true)
    local mark
    for _, row in ipairs(unread.rows) do
        if row.pick then
            mark = row
        end
    end
    equal(mark.name, "Minor Speed")
    equal(mark.unread, true)
    near(unread.rows[1].gain, 34, "against nothing weighed")
end)

scenario("the slot's panel switches between its pieces and its enchants", function()
    local ns = start(nil, function(state)
        enchantWorld(state)
        item(state, 2001, "Fine Gloves", "INVTYPE_HAND", { [STR] = 30 })
    end)
    gear(ns, { [10] = { entry(2001, { kind = "q", name = 1 }) } }, { "A Quest" })
    enchantData(ns)
    ns.cdb.upgradeLower = nil
    open()
    click(ns, "Hands")
    local mode = _G.LoadoutLabForeverUpgradesMode
    equal(ns.UpgradeList.Mode(), "pieces")
    equal(mode:GetText(), "Enchants")
    check(Mock.plain(_G.LoadoutLabForeverUpgrades and ns.UpgradeList.Title()):find("Pieces for: Hands", 1, true))
    mode:Click()
    equal(ns.UpgradeList.Mode(), "enchants")
    equal(mode:GetText(), "Pieces")
    equal(Mock.plain(ns.UpgradeList.Title()), "Enchants for: Hands")
    local rows = listed(ns)
    equal(rows[1], "+17 Strength +20 Enchant Gloves - Superior Strength - Enchanting 300: any Enchanting trainer")
    equal(rows[2], "+10 Strength +6 Enchant Gloves - Greater Strength - Enchanting 300: any Enchanting trainer")
    equal(rows[3], "+7 Strength yours Enchant Gloves - Lesser Strength - on Old Gloves now")
    equal(rows[4], "+14 Attack Power 0 Enchant Gloves - Might - Enchanting 300: any Enchanting trainer")
    equal(rows[5], "+13 Attack Power -1 Heavy Armor Kit - Enchanting 300: any Enchanting trainer")
    equal(rows[6], "+3 Strength -8 Enchant Gloves - Minor Strength - Enchanting 300: any Enchanting trainer")
    equal(rows[7], "Riding Skill ? Enchant Gloves - Riding Skill - Minor mount speed - Enchanting 300: any Enchanting trainer")
    local list = ns.UpgradeList.list
    check(string.find(select(2, ns.UpgradeList.RowText(list.rows[1])), "|cff40e060", 1, true), "a gain is green")
    check(string.find(select(2, ns.UpgradeList.RowText(list.rows[4])), "|cffffd100", 1, true), "a sidegrade is yellow")
    check(string.find(select(2, ns.UpgradeList.RowText(list.rows[6])), "|cffff6060", 1, true), "a loss is red")
    equal(Mock.plain(ns.UpgradeList.StatusText()), "2 better enchants, in attack power. Below yours: 2 sidegrades, 1 downgrade. 1 the number cannot weigh, last.")
    equal(_G.LoadoutLabForeverUpgradesFrom:IsShown(), false, "no 'From' for enchants")
    equal(ns.UpgradeList.rows[3].mark:IsShown(), true, "yours is the shaded row")
    equal(ns.UpgradeList.rows[1].mark:IsShown(), false)
    -- hover: the worth and where it comes from
    local first = ns.UpgradeList.rows[1]
    first:GetScript("OnEnter")(first)
    local shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(shown:find("Enchant Gloves - Superior Strength", 1, true), shown)
    check(shown:find("Worth here: 34 attack power (+20 over yours)", 1, true), shown)
    check(shown:find("Enchanting 300: any Enchanting trainer", 1, true), shown)
    -- "Hide downgrades" hides from yours down here too
    _G.LoadoutLabForeverUpgradesLower:Click()
    equal(#listed(ns), 2)
    equal(Mock.plain(ns.UpgradeList.Title()), "Better enchants for: Hands")
    _G.LoadoutLabForeverUpgradesLower:Click()
    equal(#listed(ns), 7)
    -- another slot's picture opens its pieces; its enchants have their own words where nothing goes on it
    click(ns, "Head")
    equal(ns.UpgradeList.Mode(), "pieces")
    ns.UpgradeList.SetMode("enchants")
    equal(#listed(ns), 0)
    equal(Mock.plain(ns.UpgradeList.StatusText()), "No enchant in the list goes on this slot.")
    -- a bare piece's mark, in words
    square(ns, "Wrist"):Click()
    equal(listed(ns)[2], "No enchant yours nothing on Old Bracers")
    -- '/ll upgrades <slot>' lists the pieces, whatever the panel showed
    Mock.slash("upgrades hands")
    equal(ns.UpgradeList.Mode(), "pieces")
    mode:Click()
    equal(ns.UpgradeList.Mode(), "enchants")
    -- back to the pieces
    mode:Click()
    mode:Click()
    mode:Click()
    equal(ns.UpgradeList.Mode(), "pieces")
    equal(_G.LoadoutLabForeverUpgradesFrom:IsShown(), false, "gloves have no narrowing of their own: the Sources ticks say where from")
    check(listed(ns)[1]:find("Fine Gloves", 1, true), "the pieces again: " .. tostring(listed(ns)[1]))
    equal(#Mock.errors, 0)
end)

------------------------------------------------------------------------
-- Feedback: "the sim is off", as text to copy (the user, 2026-12-20)
------------------------------------------------------------------------
-- a details line read back: { key = body } and, for a body of records, a list of { key = value }
local function unpacked(text)
    local block = text:match("\n(LLF1![^\n]*)$")
    check(block ~= nil, "the last line is the details: " .. text)
    local sections = {}
    for part in block:gmatch("[^!]+") do
        local key, body = part:match("^(%w+)=(.*)$")
        if key then
            local rows = {}
            for record in body:gmatch("[^;]+") do
                local row = {}
                for pair in record:gmatch("[^,]+") do
                    local name, value = pair:match("^([^:]+):(.*)$")
                    if name then
                        row[name] = tonumber(value) or value
                    else
                        row[#row + 1] = pair
                    end
                end
                rows[#rows + 1] = row
            end
            sections[key] = { body = body, rows = rows, first = rows[1] or {} }
        end
    end
    return sections, block
end

local function reporter(more)
    local ns, state = start(nil, function(state)
        enhancement(state)
        state.talents[1] = { "Increases your attack speed by 30% for your next 3 swings after dealing a critical strike." }
        state.activeConfig = 1
        state.trees = { "Elemental", "Enhancement", "Restoration" }
        state.specPoints = { [1] = { 5, 41, 5 } }
        state.enchants[77] = "+7 Strength"
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [AP] = 20 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [AP] = 60 })
        Mock.wear(1, 1001, 77)
        Mock.carry(0, 1, 1002)
        if more then
            more(state)
        end
    end)
    open()
    return ns, state
end

scenario("a sim report is a few lines anybody can read and one line of details - and no name", function()
    local ns, state = reporter()
    local view = ns.Window.view
    check(view.model ~= nil, "the model spoke")
    local text, cut = ns.Feedback.Text(view, "198", "boss fight, 4 min, no potions")
    equal(cut, nil, "all of it fits one message")
    check(#text <= ns.Feedback.LIMIT, "under the limit: " .. #text)
    if os.getenv("LLF_SAMPLE") then
        Mock.realPrint("<<<sample\n" .. text .. "\nsample>>>") -- LLF_SAMPLE=1: a report for tools/read_report.py to read
    end
    local lines = {}
    for each in text:gmatch("[^\n]+") do
        lines[#lines + 1] = each
    end
    equal(lines[1], "Loadout Lab Forever " .. ns.version .. " - sim report")
    equal(lines[2], "Shaman 60 (Orc), Enhancement 5/41/5 - role: Melee damage")
    equal(lines[3], "Target: " .. view.model.target.label .. ", a fight of 180 sec")
    local set, now = ns.Feedback.Number(view.model.set), ns.Feedback.Number(view.model.now)
    local off = math.floor(math.abs(view.model.set / 198 - 1) * 100 + 0.5)
    equal(lines[4], "Sim: " .. set .. " DPS with the picked set, " .. now .. " as worn. Seen in game: 198 DPS. The sim is "
        .. (view.model.set >= 198 and "high" or "low") .. " by " .. off .. "%.")
    equal(lines[5], "Note: boss fight, 4 min, no potions")
    equal(#lines, 6)
    for _, word in ipairs({ state.name, state.surname, state.realm }) do
        check(not text:find(word, 1, true), "no name, no realm: " .. word)
    end
    local sections, block = unpacked(text)
    check(not block:find("[^%w%.:;,!=%+%-/'%(%)]"), "only characters Discord leaves alone: " .. tostring(block:match("[^%w%.:;,!=%+%-/'%(%)]")))
    local head = sections.h.first
    equal(head.cl, "SHAMAN")
    equal(head.rc, "Orc")
    equal(head.lv, 60)
    equal(head.sp, "Enhancement")
    equal(head.pt, "5/41/5")
    equal(head.ro, "melee")
    equal(head.un, "DPS")
    equal(head.g, "1.60.1.71309")
    equal(head.loc, "enUS")
    equal(tostring(head.sim), set)
    equal(tostring(head.now), now)
    equal(head.seen, 198)
    -- the parts the number is made of, and the abilities as they were read
    equal(#sections.pa.rows, #view.model.parts)
    equal(sections.pa.rows[1].n, ns.Feedback.Clean(view.model.parts[1].name))
    equal(tostring(sections.pa.rows[1].a), ns.Feedback.Number(view.model.parts[1].amount))
    local names = {}
    for _, row in ipairs(sections.ab.rows) do
        names[#names + 1] = row.n
    end
    local listed = table.concat(names, " ")
    check(listed:find("Stormstrike", 1, true) and listed:find("Earth+Shock", 1, true), listed)
    equal(sections.ab.rows[1].i, view.model.abilities[1].id)
    -- what it started from, the target, the weights
    equal(sections.st.first.ap, 1400)
    equal(sections.tg.first.fight, 180)
    check(sections.tg.first.key ~= nil, sections.tg.body)
    check(sections.w.body:find("ap:", 1, true), sections.w.body)
    -- the pieces: the picked helm, the worn one with its enchant where it differs, the maul once
    check((sections.it.body .. ","):find("1:1002,", 1, true), sections.it.body)
    check((sections.it.body .. ","):find("16:900,", 1, true), sections.it.body)
    equal(sections.wo.body, "1:1001/77")
    equal(sections.cut, nil)
end)

scenario("a report too long for one message leaves out its last sections and names them; 'whole' leaves nothing out", function()
    local ns = reporter()
    local view = ns.Window.view
    local whole = ns.Feedback.Text(view, nil, nil, true)
    ns.Feedback.LIMIT = 700
    local text, cut = ns.Feedback.Text(view)
    check(#text <= 700, "under the limit: " .. #text)
    check(cut and #cut > 0, "something was left out")
    local sections = unpacked(text)
    check(sections.h ~= nil, "the head always goes")
    equal(sections.cut.body, table.concat(cut, ","))
    for _, key in ipairs(cut) do
        equal(sections[key], nil, key .. " is not in it")
    end
    -- what was left out is the tail of the order, never something more telling than what stayed
    local order, kept = { "h", "tg", "pa", "ab", "st", "it", "wo", "w", "ot", "ra" }, {}
    for index, key in ipairs(order) do
        kept[index] = sections[key] and "in" or "out"
    end
    check(table.concat(kept, " "):match("^in[in ]*out"), table.concat(kept, " "))
    equal(ns.Feedback.Text(view, nil, nil, true), whole, "'whole' is not cut")
    check(#whole > 700 and not whole:find("!cut=", 1, true), "all of it")
    ns.Feedback.LIMIT = 300
    text, cut = ns.Feedback.Text(view)
    check(unpacked(text).h ~= nil, "even a limit below the head keeps the head")
end)

scenario("what was typed into a report is made plain: a number above zero, a note of one line", function()
    local ns = reporter()
    local F = ns.Feedback
    equal(F.Seen("1,234.5"), 1234.5)
    equal(F.Seen(" 198 "), 198)
    equal(F.Seen("abc"), nil)
    equal(F.Seen("0"), nil)
    equal(F.Seen("-5"), nil)
    equal(F.Seen(nil), nil)
    equal(F.Seen(77), 77)
    equal(F.Seen(-3), nil)
    equal(F.Seen(0), nil)
    equal(F.Note("  two\nlines |cffff0000red|r `code` | pipe  "), "two lines red code pipe")
    equal(F.Note(""), nil)
    equal(F.Note("   "), nil)
    equal(F.Note(nil), nil)
    equal(#F.Note(string.rep("x", 500)), F.NOTE_MOST)
    equal(F.Number(252), "252")
    equal(F.Number(252.349), "252.3")
    equal(F.Number(12.3456), "12.35")
    equal(F.Number(1.23456), "1.235")
    equal(F.Number(0.03912), "0.0391")
    equal(F.Number(12345.678), "12346")
    equal(F.Number(-0.00001), "0")
    equal(F.Number(2.50), "2.5")
    equal(F.Number(0 / 0), "0")
    equal(F.Number("x"), "0")
    equal(F.Clean("Earth Shock"), "Earth+Shock")
    equal(F.Clean("a!b;c,d:e=f*g_h~i|j`k"), "a+b+c+d+e+f+g+h+i+j+k")
    equal(F.Clean("|cff00ff00Green|r words "), "Green+words")
    equal(table.concat(F.Flat({ b = 2, a = "x y", zero = 0, off = false, on = true, deep = { low = 1.5, none = "" }, icon = 9 }), ","),
        "a:x+y,b:2,deep.low:1.5,on:T")
    equal(table.concat(F.Flat({ cooldown = 6, name = "Shock", other = 1 }, true), ","), "cd:6,n:Shock,other:1")
    local many, wanted = {}, {}
    for index = 1, 20 do
        many["k" .. string.char(96 + index)] = index
        wanted[index] = "k" .. string.char(96 + index) .. ":" .. index
    end
    equal(table.concat(F.Flat(many), ","), table.concat(wanted, ","), "keys in order, whatever order the table gives them in")
    equal(F.ItemOf({ link = "|cff1eff00|Hitem:3001:77:::::::60::::2:12727:5:|h[x]|h|r" }), "3001/77/12727/5")
    equal(F.ItemOf({ link = "|cff1eff00|Hitem:3001::::::::60:::::|h[x]|h|r" }), "3001")
    equal(F.ItemOf({ id = 44 }), "44")
    equal(F.ItemOf(nil), nil)
    -- without a number seen, and without a note
    local text = F.Text(ns.Window.view)
    check(text:find("Seen in game: not said.", 1, true), text)
    check(not text:find("\nNote:", 1, true), text)
    check(not text:find("seen:", 1, true), "no number, no field")
end)

scenario("a report on a role the model does not speak for still says who, what role and which pieces", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [AP] = 20 })
        Mock.wear(1, 1001)
    end)
    open()
    local view = ns.Window.view
    equal(view.model, nil)
    local text = ns.Feedback.Text(view, "50", "no model here")
    check(text:find("Sim: no number for this role", 1, true), text)
    check(text:find("Seen in game: 50.", 1, true), text)
    local sections = unpacked(text)
    equal(sections.h.first.cl, "SHAMAN")
    equal(sections.it.body, "1:1001")
    equal(sections.pa, nil)
    -- no set at all: nothing to report, and why
    local none, why = ns.Feedback.Text({ ready = false, why = "The sheet has not told its numbers." })
    equal(none, nil)
    equal(why, "The sheet has not told its numbers.")
    equal(select(2, ns.Feedback.Text(nil)), "No set has been worked out yet.")
end)

scenario("'/ll report' opens a window with the text to copy; what is typed there goes into it, and the text keeps its words", function()
    local ns = reporter()
    Mock.slash("report 198 boss fight, 4 min")
    equal(ns.Feedback.IsShown(), true)
    local w = ns.Feedback.widgets
    equal(w.seen:GetText(), "198")
    equal(w.note:GetText(), "boss fight, 4 min")
    check(w.text:GetText():find("Seen in game: 198 DPS.", 1, true), w.text:GetText())
    check(w.text:GetText():find("Note: boss fight, 4 min", 1, true), w.text:GetText())
    equal(w.unit:GetText(), "DPS")
    check(w.status:GetText():find("fits one Discord message", 1, true), w.status:GetText())
    check(w.how:GetText():find("#feedback on the AK Addons Discord", 1, true), w.how:GetText())
    -- typing a new number
    w.seen:SetText("150")
    w.seen.scripts.OnTextChanged(w.seen, true)
    check(w.text:GetText():find("Seen in game: 150 DPS.", 1, true), w.text:GetText())
    -- typing into the text itself changes nothing
    local words = w.text:GetText()
    w.text:SetText(words .. "x")
    w.text.scripts.OnTextChanged(w.text, true)
    equal(w.text:GetText(), words)
    w.text:SetText("set by the addon")
    w.text.scripts.OnTextChanged(w.text, false)
    equal(w.text:GetText(), "set by the addon", "its own writing is not undone")
    -- a note alone; 'whole'
    Mock.slash("report the shocks feel too strong")
    equal(w.note:GetText(), "the shocks feel too strong")
    equal(w.seen:GetText(), "150", "the number typed before stays")
    ns.Feedback.LIMIT = 500
    Mock.slash("report")
    check(w.status:GetText():find("Left out to fit", 1, true), w.status:GetText())
    Mock.slash("report whole")
    check(not w.text:GetText():find("!cut=", 1, true), "nothing left out")
    equal(ns.Feedback.whole, true)
    Mock.slash("report wholesome note")
    equal(w.note:GetText(), "wholesome note", "a note that begins like the word is a note")
    equal(ns.Feedback.whole, false)
    -- the button on the window opens it too
    _G.LoadoutLabForeverReport:Hide()
    equal(ns.Feedback.IsShown(), false)
    _G.LoadoutLabForeverReportButton:Click()
    equal(ns.Feedback.IsShown(), true, "the Report button on the window opens it")
    equal(w.note:GetText(), "wholesome note", "with what was typed before")
    equal(ns.Feedback.whole, false)
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil, "no error")
end)

------------------------------------------------------------------------
-- How long the fight lasts, and the bosses as targets (the user, 2026-12-20)
------------------------------------------------------------------------
scenario("the model counts mana and long cooldowns over the fight's length", function()
    local ns = start()
    local M = ns.Model
    equal(M.Target({ offset = 3 }, 60).fight, 180, "three minutes where nothing is said")
    equal(M.Target({ offset = 3, fight = 60 }, 60).fight, 60)
    equal(M.Target({ fight = 1 }, 60).fight, 15, "never under a quarter of a minute")
    equal(M.Target({ fight = 99999 }, 60).fight, 1800, "nor over half an hour")
    local function against(fight, more)
        local state = modelState(more)
        state.target = M.Target({ offset = 3, fight = fight }, 60)
        return state
    end
    -- a caster short of mana: the bar goes three times as far in a minute as in three
    local bolt = { name = "Bolt", kind = "damage", school = "fire", flat = 500, over = 0, cast = 2, cooldown = 0, cost = 200, power = "mana" }
    local minute = M.Dps("caster", against(60, { manaMax = 3000, manaFree = false }), { bolt })
    local three = M.Dps("caster", against(180, { manaMax = 3000 }), { bolt })
    local five = M.Dps("caster", against(300, { manaMax = 3000 }), { bolt })
    check(minute.total > three.total * 1.2 and three.total > five.total * 1.05,
        "a short fight spends the bar faster: " .. minute.total .. " > " .. three.total .. " > " .. five.total)
    -- a two-minute cooldown: once in a minute's fight, twice in three minutes, three times in five
    local nova = { name = "Nova", kind = "damage", school = "fire", flat = 2000, over = 0, cast = 0, cooldown = 120, cost = 0 }
    near(partOf(M.Dps("caster", against(60), { nova }), "Nova").uses, 1 / 60)
    near(partOf(M.Dps("caster", against(180), { nova }), "Nova").uses, 2 / 180)
    near(partOf(M.Dps("caster", against(300), { nova }), "Nova").uses, 3 / 300)
    near(partOf(M.Dps("caster", against(240), { nova }), "Nova").uses, 2 / 240, "back just as the fight ends: not used again")
    near(partOf(M.Dps("caster", modelState(), { nova }), "Nova").uses, 2 / 180, "a state without a target: three minutes")
    -- what is paced by its own cast is as before
    near(partOf(M.Dps("caster", against(60, { manaMax = 1e9 }), { bolt }), "Bolt").uses, partOf(M.Dps("caster", against(300, { manaMax = 1e9 }), { bolt }), "Bolt").uses)
end)

scenario("the fight's length is typed in minutes in the window or with '/ll fight', for the role in use", function()
    local ns = reporter(function(state)
        table.insert(state.spells, { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 400 })
    end)
    local L = ns.Loadout
    equal(L.Target(60).fight, 180)
    equal(L.Target(60).fightFrom, "preset")
    equal(_G.LoadoutLabForeverFight:GetText(), "3")
    equal(_G.LoadoutLabForeverFight:IsShown(), false, "the usual three minutes: no chip")
    local before = ns.Window.view.model.now
    -- typed in the box
    _G.LoadoutLabForeverFight:SetText("1.5")
    _G.LoadoutLabForeverFight.scripts.OnEnterPressed(_G.LoadoutLabForeverFight)
    Mock.frame()
    equal(L.Target(60).fight, 90)
    equal(L.Target(60).fightFrom, "typed")
    equal(ns.Window.view.model.state.target.fight, 90, "the model's target has it")
    equal(_G.LoadoutLabForeverFight:GetText(), "1.5")
    -- leaving the box as it was changes nothing; emptying it takes the typed one back
    _G.LoadoutLabForeverFight.scripts.OnEditFocusLost(_G.LoadoutLabForeverFight)
    equal(L.Target(60).fight, 90)
    _G.LoadoutLabForeverFight:SetText("")
    _G.LoadoutLabForeverFight.scripts.OnEnterPressed(_G.LoadoutLabForeverFight)
    Mock.frame()
    equal(L.Target(60).fightFrom, "preset")
    equal(_G.LoadoutLabForeverFight:GetText(), "3")
    _G.LoadoutLabForeverFight:SetText("3")
    _G.LoadoutLabForeverFight.scripts.OnEnterPressed(_G.LoadoutLabForeverFight)
    equal(L.Target(60).fightFrom, "preset", "the usual three, typed as it stood, is not 'typed'")
    -- by command
    Mock.slash("fight 5")
    equal(L.Target(60).fight, 300)
    check(printed("Against a boss: a fight of 5 min."), "said so")
    Mock.slash("fight 45s")
    equal(L.Target(60).fight, 45)
    check(printed("a fight of 45 sec."), "seconds")
    Mock.slash("fight 2 min")
    equal(L.Target(60).fight, 120)
    Mock.slash("fight 0.1")
    equal(L.Target(60).fight, 15, "no shorter than a quarter of a minute")
    Mock.slash("fight nonsense")
    check(printed("'/ll fight 5' (minutes), '/ll fight 90s' or '/ll fight off'."), "how to say it")
    equal(L.Target(60).fight, 15)
    Mock.slash("fight off")
    equal(L.Target(60).fight, 180)
    check(printed("a fight of 3 min (the usual)."), "back to the usual")
    equal(L.SetFight(5), 15, "what is kept is what counts")
    equal(L.SetFight(99999), 1800)
    equal(L.SetFight(-5), nil)
    equal(L.SetFight("x"), nil)
    equal(ns.Window.Minutes(90), "1 min 30 sec")
    equal(ns.Window.Minutes(180), "3 min")
    equal(ns.Window.Minutes(45), "45 sec")
    -- the target's, whatever the role: the healer's fight is the melee's
    Mock.slash("fight 1")
    Mock.slash("role healer")
    Mock.frame()
    equal(L.Target(60).fight, 60)
    equal(ns.Window.view.model ~= nil, true, "the healer's model speaks")
    equal(_G.LoadoutLabForeverFight:IsShown(), true, "the same typed fight: its chip is there")
    equal(ns.Window.chips.fight.def.state({ target = ns.Window.view.model.target, healer = true }), true, "the fight's length is set, for her too")
    equal(ns.Window.chips.armor.def.state({ target = ns.Window.view.model.target, healer = true }), nil, "no armor for a heal")
    equal(_G.LoadoutLabForeverArmor:IsShown(), false)
    Mock.slash("role melee")
    Mock.frame()
    equal(L.Target(60).fight, 60)
    Mock.slash("model")
    check(printed("A fight of 1 min (typed): the mana bar, the potions and the long cooldowns are counted over it."), "the model's lines say it")
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("every boss of an open raid is a target of its own: what is typed for it is kept for it, for every role", function()
    local ns = reporter(function(state)
        table.insert(state.spells, { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 400 })
    end)
    local L = ns.Loadout
    local bosses = L.Bosses()
    equal(#bosses, 22, "thirteen in Hyjal Summit, nine in the Barrow Deeps")
    equal(bosses[1].key, "enc:3337")
    equal(bosses[1].name, "Bandalar, Summit Guardian")
    equal(bosses[1].raid, "Hyjal Summit")
    equal(bosses[14].raid, "Barrow Deeps")
    -- the menu: "Raids", each raid a branch of it - the raid whole, then its bosses
    local menu = Mock.menu(_G.LoadoutLabForeverTarget)
    equal(menu[8].text, "Raids")
    equal(menu[9], nil, "no dungeon is known to this build: no such branch")
    local hyjal, deeps = menu[8].items[1], menu[8].items[2]
    equal(hyjal.text, "Hyjal Summit")
    equal(#hyjal.items, 14)
    equal(deeps.text, "Barrow Deeps")
    equal(#deeps.items, 10)
    equal(hyjal.items[1].text, "The whole raid")
    equal(hyjal.items[14].text, "The Wild King")
    equal(hyjal.items[14].selected, false)
    hyjal.items[14].pick()
    Mock.frame()
    local spec = L.Target(60)
    equal(spec.key, "enc:3349")
    equal(spec.label, "The Wild King")
    equal(spec.boss, 3349)
    equal(spec.raid, "Hyjal Summit")
    equal(spec.offset, 3, "three levels up, like any boss")
    equal(spec.armor, 3731)
    equal(spec.armorFrom, "preset")
    equal(spec.fight, 180)
    equal(ns.Window.view.model.target.label, "The Wild King")
    equal(Mock.menu(_G.LoadoutLabForeverTarget)[8].items[1].items[14].selected, true)
    equal(Mock.menu(_G.LoadoutLabForeverTarget)[1].selected, false)
    -- typed for the King
    L.SetTargetArmor(4200)
    L.SetTargetResist("nature", 150)
    L.SetFight(300)
    spec = L.Target(60)
    equal(spec.armor, 4200)
    equal(spec.armorFrom, "typed")
    equal(spec.resist.nature, 150)
    equal(spec.fight, 300)
    -- another boss: its own numbers
    Mock.slash("target chillhowl")
    spec = L.Target(60)
    equal(spec.label, "Chillhowl")
    equal(spec.armor, 3731)
    equal(spec.resist.nature, 0)
    equal(spec.fight, 180)
    L.SetFight(60)
    -- "a boss" has none of them
    Mock.slash("target boss")
    spec = L.Target(60)
    equal(spec.key, "boss")
    equal(spec.boss, nil)
    equal(spec.armor, 3731)
    equal(spec.fight, 180)
    -- back to the King: as it was left
    Mock.slash("target wild king")
    spec = L.Target(60)
    equal(spec.key, "enc:3349")
    equal(spec.armor, 4200)
    equal(spec.resist.nature, 150)
    equal(spec.fight, 300)
    check(printed("Against The Wild King:"), "the command says whom")
    -- another role stands against the same target, and a boss's numbers are the boss's
    Mock.slash("role healer")
    equal(L.Target(60).key, "enc:3349", "the one target, on every tab")
    local healer = Mock.menu(_G.LoadoutLabForeverTarget)
    equal(healer[4].text, "Raids")
    equal(healer[4].items[1].text, "Hyjal Summit")
    healer[4].items[1].items[14].pick()
    equal(L.Target(60).fight, 300, "five minutes for the King, whoever fights him")
    Mock.slash("target sonya")
    equal(L.Target(60).label, "Sonya Darkhallow")
    equal(L.Target(60).fight, 180)
    Mock.slash("role melee")
    equal(L.Target(60).label, "Sonya Darkhallow", "the one target, on every tab")
    -- a part of several names: the first of them
    Mock.slash("target the")
    equal(L.Target(60).label, "Priestess of the Eclipse")
    Mock.slash("target wild")
    -- a name nobody has, a key nobody has
    Mock.slash("target nobody at all")
    check(printed("'/ll target <a boss's, a raid's or a dungeon's name>'"), "how to say it")
    equal(L.Target(60).label, "The Wild King")
    equal(L.SetTargetKey("enc:1"), false)
    equal(L.SetTargetKey("enc:abc"), false)
    -- the report names the boss and the fight
    local text = ns.Feedback.Text(ns.Loadout.Compute())
    check(text:find("Target: The Wild King, a fight of 300 sec", 1, true), text)
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("a raid that is not open offers no boss", function()
    local ns = reporter()
    local L = ns.Loadout
    L.BOSSES[#L.BOSSES + 1] = { raid = "Molten Core", zone = 2717, bosses = { { 663, "Lucifron" } } }
    equal(#L.Bosses(), 22, "Molten Core is not open")
    equal(L.SetTargetKey("enc:663"), false)
    equal(#Mock.menu(_G.LoadoutLabForeverTarget)[8].items, 2, "the two raids that are open")
    L.BOSSES[#L.BOSSES].zone = 99999 -- a raid the closed list does not name
    equal(#L.Bosses(), 23)
    equal(L.SetTargetKey("enc:663"), true)
    equal(L.Target(60).label, "Lucifron")
    -- a client whose menu buttons take no choices: the bosses in the plain list
    local dropdown = _G.LoadoutLabForeverTarget
    local list = {}
    local root = {}
    function root:CreateRadio(text) list[#list + 1] = text end
    function root:CreateButton(text) list[#list + 1] = "[" .. text .. "]" end
    dropdown.menuGenerator(dropdown, root)
    equal(#list, 7 + 1 + 2 + 23, "seven targets, the branch's name, the two raids of several bosses whole, and every boss")
end)

------------------------------------------------------------------------
-- Kill times (the user, 2026-12-20: "Add kill times"): how long each boss took, as that boss's fight
------------------------------------------------------------------------
local KING = { 3349, "The Wild King" }
local function kill(state, boss, seconds, won, size)
    Mock.fire("ENCOUNTER_START", boss[1], boss[2], 1, size or 20)
    state.now = state.now + seconds
    Mock.fire("ENCOUNTER_END", boss[1], boss[2], 1, size or 20, won == false and 0 or 1)
    Mock.frame()
end

scenario("a boss kill's length is kept for that boss and is its fight's length - until you type your own", function()
    local ns, state = reporter()
    local L = ns.Loadout
    Mock.slash("target wild king")
    equal(L.Target(60).fight, 180)
    equal(L.Target(60).fightFrom, "preset")
    equal(L.Target(60).kills, nil)
    equal(L.KillTime(3349), nil)
    equal(#L.Kills(3349), 0)
    -- a wipe is no kill
    kill(state, KING, 95, false)
    equal(L.KillTime(3349), nil, "a wipe is not kept")
    equal(L.Target(60).fightFrom, "preset")
    -- the kill: 4 min 7 sec
    kill(state, KING, 247.4)
    local spec = L.Target(60)
    equal(spec.fight, 247)
    equal(spec.fightFrom, "kills")
    equal(spec.kills, 1)
    equal(spec.killTime, 247)
    check(printed("The Wild King down in 4 min 7 sec: kept as that fight's length."), "said once, in chat")
    equal(ns.Window.view.model.state.target.fight, 247, "the model counts over it")
    equal(ns.Window.view.model.target.fightFrom, "kills")
    equal(_G.LoadoutLabForeverFight:GetText(), "4.1")
    -- the box left as it stands is not 'typed'
    _G.LoadoutLabForeverFight.scripts.OnEnterPressed(_G.LoadoutLabForeverFight)
    _G.LoadoutLabForeverFight.scripts.OnEditFocusLost(_G.LoadoutLabForeverFight)
    equal(L.Target(60).fightFrom, "kills")
    equal(L.Target(60).fight, 247)
    Mock.slash("model")
    check(printed("A fight of 4 min 7 sec (your kill: '/ll fight 5' for your own): the mana bar, the potions and the long cooldowns are counted over it."), "the model's lines say where it is from")
    Mock.slash("fight")
    check(printed("Against The Wild King: a fight of 4 min 7 sec (your kill)."), "and the command")
    check(printed("Kills, the newest last: 4 min 7 sec."), "the kills are listed")
    -- more kills: the middle one of them
    kill(state, KING, 200)
    equal(L.KillTime(3349), 224, "two kills: halfway between them")
    equal(select(2, L.KillTime(3349)), 2)
    equal(L.Target(60).kills, 2)
    kill(state, KING, 300)
    equal(L.KillTime(3349), 247, "three kills: the middle one")
    equal(L.Target(60).kills, 3)
    Mock.slash("model")
    check(printed("A fight of 4 min 7 sec (the middle of your 3 kills: '/ll fight 5' for your own)"), "how many")
    Mock.slash("fight")
    check(printed("a fight of 4 min 7 sec (the middle of your 3 kills)."), "the command too")
    check(printed("Kills, the newest last: 4 min 7 sec, 3 min 20 sec, 5 min."), "in the order they came")
    -- only the last five count
    kill(state, KING, 100)
    kill(state, KING, 110)
    kill(state, KING, 120)
    local kills = L.Kills(3349)
    equal(#kills, 5)
    equal(kills[1], 200, "the oldest went")
    equal(kills[5], 120, "the newest last")
    equal(L.KillTime(3349), 120, "200 300 100 110 120: the middle one")
    equal(L.KILLS_KEPT, 5)
    -- typed wins, and is told what the kills say
    Mock.slash("fight 5")
    spec = L.Target(60)
    equal(spec.fight, 300)
    equal(spec.fightFrom, "typed")
    equal(spec.killTime, 120)
    equal(spec.kills, 5)
    check(printed("Against The Wild King: a fight of 5 min."), "typed")
    Mock.slash("model")
    check(printed("A fight of 5 min (typed; your kills say 2 min: '/ll fight off' takes that)"), "the kills are offered")
    kill(state, KING, 130)
    equal(L.Target(60).fight, 300, "a new kill does not take what was typed away")
    check(printed("The Wild King down in 2 min 10 sec (the 5 min you typed stays: '/ll fight off' takes your kills)."), "and says so")
    Mock.slash("fight off")
    equal(L.Target(60).fightFrom, "kills")
    equal(L.Target(60).fight, 120, "300 100 110 120 130")
    -- another boss and 'a boss' have none of it
    Mock.slash("target chillhowl")
    equal(L.Target(60).fight, 180)
    equal(L.Target(60).fightFrom, "preset")
    equal(L.Target(60).kills, nil)
    local lines = #Mock.printed
    Mock.slash("fight")
    equal(#Mock.printed, lines + 1, "one line: no kills of Chillhowl's to list")
    check(printed("Against Chillhowl: a fight of 3 min (the usual)."), "the usual")
    Mock.slash("target boss")
    equal(L.Target(60).fight, 180)
    equal(L.Target(60).killTime, nil)
    -- a kill of a boss that is not the target: kept for it, the window as it was
    kill(state, { 3491, "Chillhowl" }, 61)
    equal(L.Target(60).fight, 180)
    Mock.slash("target chillhowl")
    equal(L.Target(60).fight, 61)
    -- the boss's, whoever fights him: another role sees the same
    Mock.slash("role healer")
    Mock.slash("target wild king")
    equal(L.Target(60).fight, 120)
    equal(L.Target(60).fightFrom, "kills")
    Mock.slash("role melee")
    Mock.slash("target wild king")
    -- the report says it
    local text = ns.Feedback.Text(ns.Loadout.Compute())
    check(text:find("Target: The Wild King, a fight of 120 sec (your kills)", 1, true), text)
    -- forgotten on your word
    Mock.slash("fight forget")
    check(printed("The Wild King: 5 kill times forgotten."), "said so")
    equal(L.KillTime(3349), nil)
    equal(L.Target(60).fight, 180)
    equal(L.Target(60).fightFrom, "preset")
    Mock.slash("fight forget")
    check(printed("The Wild King: no kill times kept."), "nothing left")
    Mock.slash("target boss")
    Mock.slash("fight forget")
    check(printed("Kill times are kept for the bosses of a raid: pick one with '/ll target <a boss's name>'."), "not for 'a boss'")
    equal(L.ForgetKills(3349), 0)
    equal(L.ForgetKills(nil), 0)
    kill(state, KING, 75)
    Mock.slash("target wild king")
    Mock.slash("fight forget")
    check(printed("The Wild King: 1 kill time forgotten."), "one of them")
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("a kill is only kept when the client said where the fight began and ended, in numbers the addon may read", function()
    local ns, state = reporter()
    local L = ns.Loadout
    Mock.slash("target wild king")
    kill(state, KING, 10, false)
    kill(state, KING, 20, false)
    equal(ns.cdb.encounters[1].seconds, 10, "the first heard")
    equal(ns.cdb.encounters[1].won, false)
    -- an end without a beginning (logged in mid-fight)
    Mock.fire("ENCOUNTER_END", 3349, "The Wild King", 1, 20, 1)
    equal(L.KillTime(3349), nil)
    -- the beginning of one boss, the end of another
    Mock.fire("ENCOUNTER_START", 3348, "Nythus the Dreambound", 1, 20)
    state.now = state.now + 100
    Mock.fire("ENCOUNTER_END", 3349, "The Wild King", 1, 20, 1)
    equal(L.KillTime(3349), nil)
    equal(L.KillTime(3348), nil)
    -- ... and that end closed the fight: a late end of the first is no kill either
    Mock.fire("ENCOUNTER_END", 3348, "Nythus the Dreambound", 1, 20, 1)
    equal(L.KillTime(3348), nil)
    -- secrets: the id at the start, the id at the end, the outcome
    Mock.fire("ENCOUNTER_START", Mock.secret(), "The Wild King", 1, 20)
    state.now = state.now + 100
    Mock.fire("ENCOUNTER_END", 3349, "The Wild King", 1, 20, 1)
    equal(L.KillTime(3349), nil, "a secret id at the start")
    -- a fight that began, then one the addon may not know began: the first one's beginning is stale
    Mock.fire("ENCOUNTER_START", 3349, "The Wild King", 1, 20)
    state.now = state.now + 30
    Mock.fire("ENCOUNTER_START", Mock.secret(), Mock.secret(), 1, 20)
    state.now = state.now + 100
    Mock.fire("ENCOUNTER_END", 3349, "The Wild King", 1, 20, 1)
    equal(L.KillTime(3349), nil, "a secret beginning after a readable one")
    Mock.fire("ENCOUNTER_START", 3349, "The Wild King", 1, 20)
    state.now = state.now + 100
    Mock.fire("ENCOUNTER_END", Mock.secret(), Mock.secret(), 1, 20, 1)
    equal(L.KillTime(3349), nil, "a secret id at the end")
    Mock.fire("ENCOUNTER_START", 3349, "The Wild King", 1, 20)
    state.now = state.now + 100
    Mock.fire("ENCOUNTER_END", 3349, "The Wild King", 1, 20, Mock.secret())
    equal(L.KillTime(3349), nil, "a secret outcome")
    -- a kill in no time at all is no fight
    Mock.fire("ENCOUNTER_START", 3349, "The Wild King", 1, 20)
    state.now = state.now + 0.4
    Mock.fire("ENCOUNTER_END", 3349, "The Wild King", 1, 20, 1)
    equal(L.KillTime(3349), nil, "under a second")
    check(not printed("down in"), "and nothing is said of it")
    -- a pull, a wipe, a second pull: the second pull's own length
    Mock.fire("ENCOUNTER_START", 3349, "The Wild King", 1, 20)
    state.now = state.now + 50
    Mock.fire("ENCOUNTER_START", 3349, "The Wild King", 1, 20)
    state.now = state.now + 70
    Mock.fire("ENCOUNTER_END", 3349, "The Wild King", 1, 20, 1)
    equal(L.KillTime(3349), 70, "from the last beginning")
    -- a very short and a very long kill: kept as they were, the fight within the model's bounds
    L.ForgetKills(3349)
    kill(state, KING, 6)
    equal(L.KillTime(3349), 6)
    equal(L.Target(60).fight, 15)
    L.ForgetKills(3349)
    kill(state, KING, 4000)
    equal(L.KillTime(3349), 4000)
    equal(L.Target(60).fight, 1800)
    -- a boss the list does not have (a dungeon's): heard, not kept as a target's
    kill(state, { 1144, "Hogger" }, 33, true, 5)
    equal(L.KillTime(1144), nil)
    equal(#L.Kills(1144), 0)
    check(not printed("Hogger down"), "nothing said of it")
    -- what was heard is in the saved report, the newest last, twelve at most
    Mock.slash("diag")
    local heard = _G.LoadoutLabForeverDB.report.encounters
    equal(#heard, 12, "the last twelve")
    local last = heard[#heard]
    equal(last.id, 1144)
    equal(last.name, "Hogger")
    equal(last.seconds, 33)
    equal(last.won, true)
    equal(last.known, false)
    equal(heard[#heard - 1].id, 3349)
    equal(heard[#heard - 1].known, true)
    equal(heard[#heard - 1].seconds, 4000)
    equal(heard[1].seconds, false, "the first ones heard went: this is the end without a beginning")
    equal(heard[1].won, true)
    equal(heard[#heard - 5].won, false, "a secret outcome is no win")
    local secretEnd = heard[#heard - 6]
    equal(secretEnd.id, false, "a secret id is written as unreadable")
    equal(secretEnd.name, false)
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("kill times stay with the character: the saved table brings them back", function()
    local ns, state = reporter()
    local L = ns.Loadout
    kill(state, KING, 150)
    kill(state, KING, 170)
    local kept = ns.cdb.bosses[3349]
    equal(kept.kills[1], 150)
    equal(kept.kills[2], 170)
    -- a saved table that was tampered with: what is not a positive number is passed over
    kept.kills = { 150, "x", -4, 0, 170, false }
    equal(#L.Kills(3349), 2)
    equal(L.KillTime(3349), 160)
    kept.kills = "nonsense"
    equal(#L.Kills(3349), 0)
    kept.kills = 7
    equal(#L.Kills(3349), 0)
    equal(L.KillTime(3349), nil)
    kill(state, KING, 90)
    equal(L.KillTime(3349), 90, "and a new kill starts the list again")
    equal(next(ns.errors), nil)
end)

scenario("an arcanum is in the ladder of a helm and of legs, a mantle of the Dawn in the shoulders'", function()
    local ns = start(nil, function(state)
        enchantWorld(state)
        state.enchants[80] = "+8 Strength"
        item(state, 1006, "Old Legs", "INVTYPE_LEGS", { [STR] = 5 })
        item(state, 1007, "Old Shoulders", "INVTYPE_SHOULDER", { [STR] = 5 })
        Mock.wear(7, 1006, 80)
        Mock.wear(3, 1007)
    end)
    local function arcanum(name, adds, id, more)
        local row = enchantRow(0, "headlegs", name, adds, more)
        row.item, row.by, row.skill, row.how = id, "Quest", 0, "Quest: Libram of Voracity, Burning Steppes"
        return row
    end
    ns.EnchantData = { rows = {
        arcanum("Lesser Arcanum of Voracity", "+8 Strength", 11645),
        arcanum("Lesser Arcanum of Voracity", "+8 Spirit", 11649),
        arcanum("Lesser Arcanum of Tenacity", "+3 Strength", 11643),
        arcanum("Lesser Arcanum of Resilience", "", 11644, { says = "Permanently adds 20 fire resistance to a leg or head slot item." }),
        enchantRow(13, "kit", "Heavy Armor Kit", "+13 Attack Power", { item = 4265 }),
        enchantRow(0, "shoulder", "Flame Mantle of the Dawn", "", { item = 18169, says = "Permanently adds 5 fire resistance to a shoulder slot item." }),
        enchantRow(5, "wrist", "Enchant Bracer - Superior Strength", "+9 Strength"),
    } }
    ns.cdb.upgradeLower = nil
    open()
    local view = ns.Window.view
    local E = ns.Enchants
    local function names(ladder)
        local out = {}
        for _, row in ipairs(ladder.rows) do
            out[#out + 1] = row.name .. (row.words and row.words ~= row.name and (" " .. row.words) or "")
        end
        return table.concat(out, " / ")
    end
    -- a bare helm: the arcanums, no kit (a kit goes on chest, legs, hands and feet)
    local head = E.Ladder(view, 1, true)
    equal(names(head), "Lesser Arcanum of Voracity +8 Strength / Lesser Arcanum of Tenacity +3 Strength / No enchant / Lesser Arcanum of Resilience",
        "better first, the bare piece's mark, what cannot be weighed last")
    near(head.rows[1].gain, 16)
    equal(head.rows[1].how, "Quest: Libram of Voracity, Burning Steppes")
    equal(head.rows[3].none, true)
    equal(head.rows[4].unweighed, true)
    equal(head.rows[4].says, "Permanently adds 20 fire resistance to a leg or head slot item.")
    equal(head.nothing, 1, "8 Spirit adds nothing here")
    equal(head.better, 2)
    -- legs with the arcanum on: it is the mark, the kit is below it
    local legs = E.Ladder(view, 7, true)
    equal(names(legs), "Lesser Arcanum of Voracity +8 Strength / Heavy Armor Kit +13 Attack Power / Lesser Arcanum of Tenacity +3 Strength / Lesser Arcanum of Resilience")
    equal(legs.rows[1].pick, true, "the arcanum that is on")
    equal(legs.better, 0)
    -- shoulders: the mantle, which the number cannot weigh
    local shoulders = E.Ladder(view, 3, true)
    equal(names(shoulders), "No enchant / Flame Mantle of the Dawn")
    equal(shoulders.rows[2].unweighed, true)
    -- the squares and the suggestion
    equal(E.SlotState(view, 1).shown, true, "something goes on a helm now")
    equal(E.SlotState(view, 1).better, 2)
    equal(E.SlotState(view, 1).best.name, "Lesser Arcanum of Voracity")
    equal(E.SlotState(view, 3).shown, true)
    equal(E.SlotState(view, 3).better, 0)
    equal(E.SlotState(view, 7).on, "+8 Strength")
    local suggested = {}
    for _, row in ipairs(E.Suggest(view).rows) do
        suggested[row.slotName] = row
    end
    equal(suggested.Head.best.item, 11645)
    near(suggested.Head.gain, 16)
    equal(suggested.Legs, nil, "the best is on the legs already")
    equal(suggested.Shoulder or suggested.Shoulders, nil, "nothing weighed goes on shoulders")
    equal(E.Icon(head.rows[1]), E.ICON, "(the mock has no picture for the item)")
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- Crafted gear that binds to its maker (the user, 2026-12-21: "it's showing me BoP leatherworking patterns
-- although i'm not a leatherworker. i'd expect for professions i dont have this would be grey")
------------------------------------------------------------------------
local function crafts(professions, more)
    local ns = start(nil, function(state)
        state.professions = professions
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 2001, "Maker's Leather Helm", "INVTYPE_HEAD", { [STR] = 40 }, { bind = 1 })
        item(state, 2002, "Sold Leather Helm", "INVTYPE_HEAD", { [STR] = 30 }, { bind = 2 })
        item(state, 2003, "Maker's Mail Helm", "INVTYPE_HEAD", { [STR] = 20 }, { bind = 1 })
        item(state, 2004, "Dropped Helm", "INVTYPE_HEAD", { [STR] = 15 }, { bind = 1 })
        item(state, 2005, "Smith's Own Helm", "INVTYPE_HEAD", { [STR] = 12 },
            { bind = 1, lines = { { left = "Requires Blacksmithing (250)", red = true } } })
        Mock.wear(1, 1001)
        if more then
            more(state)
        end
    end)
    gear(ns, { [1] = {
        entry(2001, { kind = "c", name = 1 }), entry(2002, { kind = "c", name = 1 }), entry(2003, { kind = "c", name = 2 }),
        entry(2004, { kind = "m", name = 3 }), entry(2005, { kind = "c", name = 2 }),
    } }, { "Leatherworking", "Blacksmithing", "Some Ogre" })
    open()
    click(ns, "Head")
    return ns
end

scenario("crafted gear that binds to its maker is grey unless you have the profession", function()
    local ns = crafts({ "Blacksmithing", "Mining", "Cooking" })
    equal(table.concat(listed(ns), "\n"), table.concat({
        "Maker's Leather Helm +60 Crafted: Leatherworking - needs Leatherworking (it binds to its maker)",
        "Sold Leather Helm +40 Crafted: Leatherworking - BoE",
        "Maker's Mail Helm +20 Crafted: Blacksmithing",
        "Dropped Helm +10 Drop: Some Ogre",
        "Smith's Own Helm +4 Crafted: Blacksmithing - needs Blacksmithing (250)",
    }, "\n"), "bind on equip can be bought; your own craft is yours; a skill you are short of is said")
    equal(ns.UpgradeList.list.rows[1].locked, true)
    equal(ns.UpgradeList.list.rows[2].locked, nil)
    equal(ns.UpgradeList.list.rows[3].locked, nil)
    local have = ns.Upgrades.Professions()
    equal(have.blacksmithing, true)
    equal(have.leatherworking, nil)
    check(ns.Upgrades.Professions() == have, "read once")
    equal(ns.Upgrades.Report().professions, "blacksmithing, cooking, mining")
    -- a leatherworker: nothing of it is grey; the smith's own needs the skill and says which
    ns = crafts({ "Leatherworking", "Skinning" })
    equal(table.concat(listed(ns), "\n"), table.concat({
        "Maker's Leather Helm +60 Crafted: Leatherworking",
        "Sold Leather Helm +40 Crafted: Leatherworking - BoE",
        "Maker's Mail Helm +20 Crafted: Blacksmithing - needs Blacksmithing (it binds to its maker)",
        "Dropped Helm +10 Drop: Some Ogre",
        "Smith's Own Helm +4 Crafted: Blacksmithing - needs Blacksmithing (250)",
    }, "\n"))
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("a client that does not say which professions you have greys no crafted piece", function()
    local function names(ns)
        local out = {}
        for _, row in ipairs(ns.UpgradeList.list.rows) do
            out[#out + 1] = row.piece.name .. (row.locked and " (locked)" or "")
        end
        return table.concat(out, " / ")
    end
    local plain = "Maker's Leather Helm / Sold Leather Helm / Maker's Mail Helm / Dropped Helm / Smith's Own Helm (locked)"
    -- no such calls
    local ns = crafts(nil)
    equal(names(ns), plain, "(a skill a red line asks for is said whoever you are)")
    equal(ns.Upgrades.Professions(), nil)
    equal(ns.Upgrades.Report().professions, false)
    -- an empty book has not answered
    ns = crafts({})
    equal(names(ns), plain)
    -- secrets
    ns = crafts({ "Mining" }, function(state)
        state.secretProfessions = true
    end)
    equal(names(ns), plain)
    equal(#Mock.violations, 0)
    -- the book answers later: asked again, and the list follows when the professions change
    local late = crafts({})
    equal(names(late), plain)
    Mock.state.professions[1] = "Mining"
    Mock.fire("SKILL_LINES_CHANGED")
    Mock.frame()
    click(late, "Head")
    click(late, "Head")
    equal(names(late), "Maker's Leather Helm (locked) / Sold Leather Helm / Maker's Mail Helm (locked) / Dropped Helm / Smith's Own Helm (locked)")
    -- a profession learned later: the book that was read is read again
    Mock.state.professions[2] = "Leatherworking"
    equal(late.Upgrades.Professions().leatherworking, nil, "(kept until the skills change)")
    Mock.fire("SKILL_LINES_CHANGED")
    Mock.frame()
    equal(late.Upgrades.Professions().leatherworking, true)
    click(late, "Head")
    click(late, "Head")
    equal(names(late), "Maker's Leather Helm / Sold Leather Helm / Maker's Mail Helm (locked) / Dropped Helm / Smith's Own Helm (locked)")
    equal(next(late.errors), nil)
end)

------------------------------------------------------------------------
-- What a fight asks of the set (the user, 2026-12-21: "now lets consider resist gear and fights where
-- certain resistance/defense types have advantages" - asked how: a minimum per fight, typed per boss)
------------------------------------------------------------------------
local FIRE, NATURE = "RESISTANCE2_NAME", "RESISTANCE3_NAME"
local function resistWorld(state)
    item(state, 1001, "War Helm", "INVTYPE_HEAD", { [STR] = 40 })
    item(state, 1002, "Fire Helm", "INVTYPE_HEAD", { [STR] = 10, [FIRE] = 30 })
    item(state, 1011, "War Chest", "INVTYPE_CHEST", { [STR] = 40 })
    item(state, 1012, "Fire Chest", "INVTYPE_CHEST", { [STR] = 35, [FIRE] = 30 })
    Mock.wear(1, 1001)
    Mock.wear(5, 1011)
    Mock.carry(0, 1, 1002)
    Mock.carry(0, 2, 1012)
end

scenario("a resistance the fight asks for is reached with the pieces that cost the set least", function()
    local ns = start(nil, resistWorld)
    local L = ns.Loadout
    open()
    equal(#ns.Window.view.changes, 0, "nothing asked: resistance is worth nothing")
    equal(ns.Window.view.needs, nil)
    equal(L.Need("fire"), nil)
    equal(#L.Needs("melee"), 0)
    Mock.slash("need fire 30")
    Mock.frame()
    local view = ns.Window.view
    equal(#view.changes, 1, "the chest loses 5 Strength for its 30, the helm 30")
    equal(rowOf(ns, "Chest").pick.piece.name, "Fire Chest")
    equal(rowOf(ns, "Head").changed, false)
    equal(#view.needs, 1)
    equal(view.needs[1].kind, "fire")
    equal(view.needs[1].want, 30)
    equal(view.needs[1].have, 30)
    equal(view.needs[1].short, false)
    equal(view.needs[1].sheet, false, "(this client told no resistance of yours)")
    check(Mock.plain(ns.Window.Summary(view)):find("Fire resistance 30 (30 wanted).", 1, true), Mock.plain(ns.Window.Summary(view)))
    check(printed("Against a boss, the set must reach: fire resistance 30."), "the command answers")
    equal(L.Need("fire"), 30)
    equal(L.Needs("melee")[1].kind, "fire")
    -- more: both; more than there is: all there is, and it says so
    Mock.slash("need fire 60")
    Mock.frame()
    equal(#ns.Window.view.changes, 2)
    equal(ns.Window.view.needs[1].have, 60)
    Mock.slash("need fire 100")
    Mock.frame()
    equal(ns.Window.view.needs[1].short, true)
    equal(ns.Window.view.needs[1].have, 60)
    check(Mock.plain(ns.Window.Summary(ns.Window.view)):find("Fire resistance 60 - 100 cannot be reached with what you have.", 1, true), "said in the footer")
    -- what the sheet says you have counts: 12 of your own (a buff, your race), the pieces on top
    _G.UnitResistance = function(unit, index)
        if unit == "player" and index == 2 then
            return 0, 12, 12, 0
        end
        return 0, 0, 0, 0
    end
    Mock.slash("need fire 40")
    Mock.frame()
    view = ns.Window.view
    equal(#view.changes, 1, "12 and the chest's 30")
    equal(view.needs[1].have, 42)
    equal(view.needs[1].sheet, 12)
    equal(view.needs[1].base, 12)
    -- ... and what the worn pieces give is not counted twice
    Mock.wear(5, 1012)
    _G.UnitResistance = function(unit, index)
        return 0, (unit == "player" and index == 2) and 42 or 0, 0, 0
    end
    Mock.fire("PLAYER_EQUIPMENT_CHANGED", 5, true)
    Mock.frame()
    view = ns.Window.view
    equal(view.needs[1].base, 12, "42 on the sheet, 30 of it the chest's")
    equal(view.needs[1].have, 42)
    equal(#view.changes, 0)
    -- a secret answer is no answer
    _G.UnitResistance = function()
        return Mock.secret(), Mock.secret()
    end
    Mock.slash("need fire 30")
    Mock.frame()
    equal(ns.Window.view.needs[1].sheet, false)
    equal(ns.Window.view.needs[1].have, 30)
    _G.UnitResistance = nil
    -- two schools at once; taken back one by one
    Mock.slash("need nature 10")
    Mock.frame()
    equal(#ns.Window.view.needs, 2)
    equal(ns.Window.view.needs[1].kind, "fire", "in the schools' order")
    equal(ns.Window.view.needs[2].kind, "nature")
    equal(ns.Window.view.needs[2].short, true, "nothing you have resists nature")
    Mock.slash("need")
    check(printed("Against a boss, the set must reach: fire resistance 30, nature resistance 10."), "both said")
    Mock.slash("need nature off")
    Mock.slash("need fire 0")
    Mock.frame()
    equal(ns.Window.view.needs, nil)
    equal(L.Need("fire"), nil)
    Mock.slash("need")
    check(printed("Against a boss, the set must reach nothing. '/ll need fire 150', '/ll need defense 440', '/ll need fire off'."), "how to say it")
    -- what is not a need
    Mock.slash("need water 50")
    check(printed("'/ll need <fire | nature | frost | shadow | arcane | holy | defense> <number | off>'."), "the usage")
    Mock.slash("need fire lots")
    equal(L.Need("fire"), nil)
    Mock.slash("need defense 300")
    check(printed("A defense to reach is for a tank's set; Melee damage has none."), "defense is a tank's")
    equal(L.Need("defense"), nil)
    equal(L.SetNeed("water", 5), false)
    equal(L.SetNeed("fire", -3), true)
    equal(L.Need("fire"), nil)
    equal(ns.cdb.targets.all.need.fire, nil, "nothing is kept of it")
    equal(L.SetNeed("fire", "x"), true)
    equal(L.Need("fire"), nil)
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("what a fight asks is kept with the boss; with any other target, with the role", function()
    local ns = reporter(function(state)
        resistWorld(state)
        item(state, 1021, "Nature Ring", "INVTYPE_FINGER", { [NATURE] = 25 })
        Mock.carry(0, 3, 1021)
    end)
    local L = ns.Loadout
    Mock.slash("target wild king")
    Mock.slash("need nature 20")
    Mock.frame()
    equal(L.Need("nature"), 20)
    equal(ns.cdb.bosses[3349].need.nature, 20)
    equal(ns.Window.view.needs[1].have, 25, "the model's sets reach it too")
    equal(ns.Window.view.needs[1].short, false)
    check(printed("Against The Wild King, the set must reach: nature resistance 20."), "whose it is")
    Mock.slash("target chillhowl")
    Mock.frame()
    equal(L.Need("nature"), nil, "Chillhowl asks nothing")
    equal(ns.Window.view.needs, nil)
    Mock.slash("target boss")
    equal(L.Need("nature"), nil)
    Mock.slash("need fire 30")
    equal(L.Need("fire"), 30)
    Mock.slash("target +2")
    equal(L.Need("fire"), 30, "another level of the same sort of target: the role's wish stays")
    Mock.slash("role healer")
    equal(L.Need("fire"), 30, "the target's, whatever the role")
    Mock.slash("target wild king")
    equal(L.Need("nature"), 20, "the King asks it of every role")
    equal(L.Need("fire"), nil)
    Mock.slash("role melee")
    Mock.slash("target wild king")
    Mock.frame()
    equal(L.Need("nature"), 20)
    -- in the report and the feedback text
    Mock.slash("diag")
    equal(_G.LoadoutLabForeverDB.report.needs[1].kind, "nature")
    equal(_G.LoadoutLabForeverDB.report.needs[1].have, 25)
    local text = ns.Feedback.Text(ns.Loadout.Compute())
    check(text:find("Must reach: nature resistance 20 (has 25)", 1, true), text)
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("a tank's set reaches a defense, and a hit beside it", function()
    local ns = start({ class = "WARRIOR" }, function(state)
        item(state, 1001, "Stout Helm", "INVTYPE_HEAD", { [STA] = 30 })
        item(state, 1002, "Guarded Helm", "INVTYPE_HEAD", { [STA] = 20 }, { lines = { "Equip: Increased Defense +10." } })
        item(state, 1011, "Stout Gloves", "INVTYPE_HAND", { [STA] = 30 })
        item(state, 1012, "Guarded Gloves", "INVTYPE_HAND", { [STA] = 5 }, { lines = { "Equip: Increased Defense +10." } })
        item(state, 1021, "Stout Belt", "INVTYPE_WAIST", { [STA] = 30 })
        item(state, 1022, "Keen Belt", "INVTYPE_WAIST", { [STA] = 25 }, { lines = { HIT_LINE } })
        Mock.wear(1, 1001)
        Mock.wear(10, 1011)
        Mock.wear(6, 1021)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1012)
        Mock.carry(0, 3, 1022)
    end)
    local L = ns.Loadout
    Mock.slash("role tank")
    open()
    equal(ns.Window.view.roleKey, "tank")
    local before = #ns.Window.view.changes
    _G.UnitDefense = function(unit)
        return unit == "player" and 300 or 0, 0
    end
    Mock.slash("need defense 310")
    Mock.frame()
    local view = ns.Window.view
    equal(view.needs[1].kind, "defense")
    equal(view.needs[1].sheet, 300)
    equal(view.needs[1].have, 310)
    equal(view.needs[1].short, false)
    equal(rowOf(ns, "Head").pick.piece.name, "Guarded Helm", "the helm gives its 10 for less")
    equal(rowOf(ns, "Hands").pick.piece.name, "Stout Gloves")
    check(Mock.plain(ns.Window.Summary(view)):find("Defense 310 (310 wanted).", 1, true), Mock.plain(ns.Window.Summary(view)))
    check(printed("Against a boss, the set must reach: defense 310."), "said")
    -- a hit beside it: both are reached
    Mock.slash("hit 1")
    Mock.frame()
    view = ns.Window.view
    near(view.hit.have, 1)
    equal(view.hit.short, false)
    equal(view.needs[1].have, 310)
    equal(view.needs[1].short, false)
    equal(rowOf(ns, "Waist").pick.piece.name, "Keen Belt")
    -- more defense than there is, the hit still reached
    Mock.slash("need defense 400")
    Mock.frame()
    view = ns.Window.view
    equal(view.needs[1].short, true)
    equal(view.needs[1].have, 320)
    near(view.hit.have, 1)
    -- the same target for a melee set: the defense is the tank's alone
    Mock.slash("target wild king")
    Mock.slash("need defense 320")
    Mock.slash("role arms")
    Mock.slash("target wild king")
    Mock.frame()
    equal(L.RoleKey(), "arms")
    equal(L.Need("defense"), 320, "kept with the boss")
    equal(#L.Needs("arms"), 0)
    equal(ns.Window.view.needs, nil)
    check(not table.concat(ns.Window.TopWords().chips, " / "):find("Defense", 1, true), "no chip for it on a melee set")
    Mock.slash("need defense off")
    Mock.slash("role tank")
    Mock.slash("target boss")
    Mock.frame()
    _G.UnitDefense = nil
    Mock.slash("need defense off")
    Mock.slash("hit off")
    Mock.frame()
    equal(#ns.Window.view.changes, before)
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- The top of the window, as on the RuneLite plugin (the user, 2026-12-21: "the parameters section is
-- clunky, can we try to make it more like loadout lab in OSRS?" - his picks: a target row with the set's
-- number and chips for what is set, and a tab a role with its number)
------------------------------------------------------------------------
-- the chips that say what you set (the world buffs' chip is there with nothing ticked too - "World buffs..." -
-- and so are the sources' - "Sources" - and, for a melee role, "With a tank"; each has its own scenario: left out here)
local function chipsOf(ns)
    local said = {}
    for _, words in ipairs(ns.Window.TopWords().chips) do
        if words:sub(1, 11) ~= "World buffs" and words:sub(1, 13) ~= "Natural buffs" and words ~= "Sources" and words ~= "With a tank" then
            said[#said + 1] = words
        end
    end
    return table.concat(said, " / ")
end
local function pick(list, text)
    for _, entry in ipairs(list) do
        if entry.text == text then
            return entry
        end
    end
    error("no entry " .. text, 2)
end

scenario("the target is a row with the set's number on it; what you set is a chip, and '+' adds one", function()
    local ns = reporter()
    local L, W = ns.Loadout, ns.Window
    local top = W.TopWords()
    equal(top.target, "A boss, 3 levels above you")
    equal(top.number, W.Number(W.view.model.set) .. " DPS")
    equal(_G.LoadoutLabForeverTarget:IsShown(), true)
    equal(chipsOf(ns), "", "nothing set: no chip")
    equal(_G.LoadoutLabForeverAdd:IsShown(), true)
    equal(_G.LoadoutLabForeverFight:IsShown(), false)
    -- set by command: the chips come, in their order
    Mock.slash("need fire 30")
    Mock.slash("hit 8")
    Mock.slash("fight 5")
    Mock.frame()
    equal(chipsOf(ns), "Fight 5 min / Hit 8 % / Fire res 30")
    equal(_G.LoadoutLabForeverFight:IsShown(), true)
    equal(W.chips.fire.short, true, "nothing worn resists fire: the chip says it is not reached")
    equal(W.chips.fight.short, nil)
    -- typed in a chip's own box; emptied: taken back, the chip goes
    _G.LoadoutLabForeverNeedFire:SetText("45")
    _G.LoadoutLabForeverNeedFire.scripts.OnEnterPressed(_G.LoadoutLabForeverNeedFire)
    Mock.frame()
    equal(L.Need("fire"), 45)
    equal(chipsOf(ns), "Fight 5 min / Hit 8 % / Fire res 45")
    _G.LoadoutLabForeverNeedFire.scripts.OnEditFocusLost(_G.LoadoutLabForeverNeedFire)
    equal(L.Need("fire"), 45, "left as it stood")
    _G.LoadoutLabForeverNeedFire:SetText("")
    _G.LoadoutLabForeverNeedFire.scripts.OnEnterPressed(_G.LoadoutLabForeverNeedFire)
    Mock.frame()
    equal(L.Need("fire"), nil)
    equal(chipsOf(ns), "Fight 5 min / Hit 8 %")
    -- a chip's x takes it back
    W.chips.hit.clear:Click()
    Mock.frame()
    equal(L.MinHit("melee"), nil)
    W.chips.fight.clear:Click()
    Mock.frame()
    equal(L.Target(60).fightFrom, "preset")
    equal(chipsOf(ns), "")
    -- '+': what can be set
    local add = Mock.menu(_G.LoadoutLabForeverAdd)
    local texts = {}
    for _, entry in ipairs(add) do
        texts[#texts + 1] = entry.text .. (#entry.items > 0 and (" > " .. #entry.items) or "")
    end
    equal(table.concat(texts, " / "), "Fight length / Target's armor / Target's resistance / Hit at least / Resistance at least > 6 / World buffs > 12 / Natural buffs > 22 / Against > "
        .. #L.AgainstChoices(), "(no place without AKForeverBiomes, no defense for a melee set)")
    pick(add, "Target's armor").pick()
    Mock.frame()
    equal(chipsOf(ns), "Armor 3731", "added: the chip shows what holds now, to be typed over")
    _G.LoadoutLabForeverArmor:SetText("4200")
    _G.LoadoutLabForeverArmor.scripts.OnEnterPressed(_G.LoadoutLabForeverArmor)
    Mock.frame()
    equal(L.Target(60).armor, 4200)
    equal(chipsOf(ns), "Armor 4200")
    local nature = pick(pick(Mock.menu(_G.LoadoutLabForeverAdd), "Resistance at least").items, "Nature")
    equal(nature.selected, false)
    nature.pick()
    Mock.frame()
    equal(chipsOf(ns), "Armor 4200 / Nature res", "added with nothing in it yet")
    equal(L.Need("nature"), nil)
    W.chips.nature.clear:Click()
    W.chips.armor.clear:Click()
    Mock.frame()
    equal(chipsOf(ns), "")
    equal(L.Target(60).armorFrom, "preset")
    -- the kind of monster: a chip that is a menu
    local undead = pick(Mock.menu(_G.LoadoutLabForeverAdd), "Against").items[2]
    undead.pick()
    Mock.frame()
    equal(L.Against(), L.AgainstChoices()[2].key)
    equal(chipsOf(ns), "vs " .. L.AgainstChoices()[2].text)
    equal(Mock.menu(_G.LoadoutLabForeverAgainst)[2].selected, true)
    Mock.menu(_G.LoadoutLabForeverAgainst)[1].pick()
    Mock.frame()
    equal(chipsOf(ns), "")
    -- a boss on the row, its kills on the chip
    Mock.slash("target wild king")
    Mock.frame()
    equal(W.TopWords().target, "The Wild King - Hyjal Summit")
    equal(Mock.menu(_G.LoadoutLabForeverTarget)[8].items[1].items[14].selected, true)
    -- a healer: no armor or resistance of the target's, mana per 5 where the hit was
    Mock.slash("target boss")
    L.SetTargetArmor(4000)
    Mock.slash("role healer")
    Mock.slash("mp5 50")
    Mock.frame()
    equal(chipsOf(ns), "Mana per 5 50")
    local healer = {}
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        healer[#healer + 1] = entry.text
    end
    equal(table.concat(healer, " / "), "Mana per 5 at least / Resistance at least / Against", "(no healing spell here: no model, no fight)")
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("a tank's '+' offers a defense to reach; a client without menus shows every chip", function()
    local ns = start({ class = "WARRIOR" }, function(state)
        item(state, 1001, "Stout Helm", "INVTYPE_HEAD", { [STA] = 30 })
        Mock.wear(1, 1001)
    end)
    Mock.slash("role tank")
    open()
    local texts = {}
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        texts[#texts + 1] = entry.text
    end
    equal(table.concat(texts, " / "), "Hit at least / Resistance at least / Defense at least / Against", "no model here: no target's numbers")
    pick(Mock.menu(_G.LoadoutLabForeverAdd), "Defense at least").pick()
    Mock.frame()
    equal(chipsOf(ns), "Defense")
    _G.LoadoutLabForeverNeedDefense:SetText("320")
    _G.LoadoutLabForeverNeedDefense.scripts.OnEnterPressed(_G.LoadoutLabForeverNeedDefense)
    Mock.frame()
    equal(ns.Loadout.Need("defense"), 320)
    equal(chipsOf(ns), "Defense 320")
    equal(ns.Window.TopWords().target, "Tank")
    equal(ns.Window.TopWords().number, ns.Window.Number(ns.Window.view.total) .. " health")
    -- no menus on this client: nothing to add with, so every chip the role has is there
    local plain = start({ class = "WARRIOR", noDropdown = true }, function(state)
        item(state, 1001, "Stout Helm", "INVTYPE_HEAD", { [STA] = 30 })
        Mock.wear(1, 1001)
    end)
    Mock.slash("role tank")
    open()
    equal(chipsOf(plain), "Hit % / Fire res / Nature res / Frost res / Shadow res / Arcane res / Holy res / Defense / vs Anything")
    equal(plain.Window.top.menus, false, "no '+'")
    equal(ns.Window.top.menus, true)
    equal(next(plain.errors), nil)
end)

scenario("a tab a role, each with its number: the other roles' are worked out a moment later", function()
    local ns = reporter(function(state)
        table.insert(state.spells, { id = 331, name = "Healing Wave", text = "Heals a friendly target for 1620 to 1850.", cast = 3, cost = 400 })
    end)
    local L, W = ns.Loadout, ns.Window
    local roles = ns.Worth.RolesOf(ns.class)
    equal(#roles, 4, "a shaman's: melee, caster, healer, regen")
    local function tabs()
        local out = {}
        for index, tab in ipairs(W.tabs) do
            if tab:IsShown() then
                out[#out + 1] = (tab.lit and "[" or "") .. Mock.plain(tab.words:GetText()) .. (tab.lit and "]" or "")
            end
            equal(_G["LoadoutLabForeverRoleTab" .. index], tab)
        end
        return table.concat(out, " ")
    end
    local mine = W.Number(W.view.model.set)
    equal(tabs(), "[Melee " .. mine .. "] Caster Healer Regen", "the role shown has its number at once")
    local computes, last = L.stats.computes, L.last
    Mock.frame()
    equal(tabs(), "[Melee " .. mine .. "] Caster Healer Regen", "not in the frame the window was drawn in")
    for _ = 1, 80 do
        Mock.frame()
    end
    local healing = L.NumberFor("healer")
    check(type(healing) == "number" and healing > 0, "a healer's number: " .. tostring(healing))
    equal(W.roleNumbers.healer.number, healing)
    equal(W.roleNumbers.healer.unit, "HPS")
    check(tabs():find("Healer " .. W.Number(healing), 1, true), tabs())
    check(tabs():find("Regen " .. W.Number(L.NumberFor("regen")), 1, true), tabs())
    equal(L.stats.computes, computes, "the window's own sums are not counted for it")
    check(L.last == last, "nor is the view the report is of another role's")
    equal(L.RoleKey(), "melee")
    equal(W.view.roleKey, "melee")
    equal(L.NumberFor("nonsense"), nil)
    equal(W.roleNumbers.melee, nil, "the role shown is not worked out a second time")
    check(W.roleNumbers.regen ~= nil)
    -- a click on a tab: that role
    W.tabs[3]:Click()
    Mock.frame()
    equal(L.RoleKey(), "healer")
    check(tabs():find("[Healer " .. W.Number(W.view.model.set) .. "]", 1, true), tabs())
    check(not tabs():find("Melee %d"), "what changed is worked out again: " .. tabs())
    equal(W.roleNumbers.regen, nil, "what was worked out before the change is forgotten")
    -- never in a fight
    Mock.combat(true)
    for _ = 1, 80 do
        Mock.frame()
    end
    equal(W.roleNumbers.melee, nil)
    Mock.combat(false)
    for _ = 1, 80 do
        Mock.frame()
    end
    check(W.roleNumbers.melee ~= nil, "out of the fight: worked out")
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("two things to reach that want the same slot: the one that was pushed out is reached another way", function()
    local ns = start(nil, function(state)
        item(state, 1001, "War Belt", "INVTYPE_WAIST", { [STR] = 30 })
        item(state, 1002, "Keen Belt", "INVTYPE_WAIST", { [STR] = 25 }, { lines = { HIT_LINE } })
        item(state, 1003, "Fire Belt", "INVTYPE_WAIST", { [STR] = 28, [FIRE] = 30 })
        item(state, 1011, "War Gloves", "INVTYPE_HAND", { [STR] = 30 })
        item(state, 1012, "Keen Gloves", "INVTYPE_HAND", { [STR] = 10 }, { lines = { HIT_LINE } })
        Mock.wear(6, 1001)
        Mock.wear(10, 1011)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
        Mock.carry(0, 3, 1012)
    end)
    open()
    Mock.slash("hit 1")
    Mock.frame()
    equal(rowOf(ns, "Waist").pick.piece.name, "Keen Belt", "the hit alone: the belt is the cheap way")
    Mock.slash("need fire 30")
    Mock.frame()
    local view = ns.Window.view
    equal(rowOf(ns, "Waist").pick.piece.name, "Fire Belt", "the only fire there is")
    equal(rowOf(ns, "Hands").pick.piece.name, "Keen Gloves", "so the hit comes from the gloves")
    equal(view.hit.short, false)
    near(view.hit.have, 1)
    equal(view.needs[1].short, false)
    equal(view.needs[1].have, 30)
    equal(next(ns.errors), nil)
end)

scenario("a price is brought down only as far as everything asked still holds", function()
    -- the belt gives the hit AND the fire, and is worth its place only for both; the gloves give fire for little
    local ns = start(nil, function(state)
        item(state, 1001, "War Belt", "INVTYPE_WAIST", { [STR] = 30 })
        item(state, 1002, "Keen Fire Belt", "INVTYPE_WAIST", { [STR] = 5, [FIRE] = 30 }, { lines = { HIT_LINE } })
        item(state, 1011, "War Gloves", "INVTYPE_HAND", { [STR] = 30 })
        item(state, 1012, "Fire Gloves", "INVTYPE_HAND", { [STR] = 28, [FIRE] = 30 })
        Mock.wear(6, 1001)
        Mock.wear(10, 1011)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1012)
    end)
    open()
    Mock.slash("hit 1")
    Mock.slash("need fire 30")
    Mock.frame()
    local view = ns.Window.view
    equal(rowOf(ns, "Waist").pick.piece.name, "Keen Fire Belt")
    equal(view.hit.short, false, "the fire's price is not brought down past where the belt keeps the hit")
    near(view.hit.have, 1)
    equal(view.needs[1].short, false)
    equal(next(ns.errors), nil)
end)

scenario("something asked that nothing reaches does not make the rest cost more than it must", function()
    local ns = start(nil, function(state)
        resistWorld(state)
        item(state, 1021, "War Gloves", "INVTYPE_HAND", { [STR] = 45 })
        item(state, 1022, "Fire Gloves", "INVTYPE_HAND", { [FIRE] = 30 })
        Mock.wear(10, 1021)
        Mock.carry(0, 3, 1022)
    end)
    open()
    Mock.slash("need nature 10")
    Mock.slash("need fire 60")
    Mock.frame()
    local view = ns.Window.view
    equal(view.needs[1].kind, "fire")
    equal(view.needs[1].have, 60, "the chest and the helm: the gloves' 30 would cost 45 Strength for nothing")
    equal(rowOf(ns, "Hands").pick.piece.name, "War Gloves")
    equal(view.needs[1].short, false)
    equal(view.needs[2].short, true)
    equal(next(ns.errors), nil)
end)


------------------------------------------------------------------------
-- A tank's survival by the attack table; a fight marked physical or magic (2026-12-22: "Build both")
------------------------------------------------------------------------
local HEALTH = "ITEM_MOD_HEALTH_SHORT"
local DODGE_LINE = "Equip: Increases your chance to dodge an attack by 3%."
local function guarded(more)
    local tank = { health = 10000, armor = 5755, dodge = 10.6, parry = 5.6, block = 10.6, blockValue = 126, defense = 300,
        level = 60, offset = 3, shield = true }
    for key, value in pairs(more or {}) do
        tank[key] = value
    end
    return tank
end
local function tankWorld(state, more)
    state.model = { health = 10000, armor = 5755, dodge = 10.6, parry = 5.6, block = 10.6, blockValue = 126, defense = 300 }
    for key, value in pairs(more or {}) do
        state.model[key] = value
    end
    item(state, 1001, "Stout Helm", "INVTYPE_HEAD", { [HEALTH] = 250 })
    item(state, 1002, "Nimble Helm", "INVTYPE_HEAD", {}, { lines = { DODGE_LINE } })
    item(state, 1090, "Plain Shield", "INVTYPE_SHIELD", { RESISTANCE0_NAME = 100 })
    Mock.wear(1, 1001)
    Mock.wear(17, 1090)
    Mock.carry(0, 1, 1002)
end

scenario("a tank's attack table: one roll shared by miss, dodge, parry, block, crit and crushing blow", function()
    local ns = start()
    local M = ns.Model
    local t = M.TankTable(guarded())
    near(t.miss, 4.4, "5%, less 0.04 a point the boss's skill (315) is over your defense")
    near(t.dodge, 10, "the sheet's, less 0.2 a level the boss is above you")
    near(t.parry, 5)
    near(t.block, 10)
    near(t.crit, 5.6)
    near(t.crush, 15)
    near(t.hit, 50, "what is left")
    near(t.armor, 0.5)
    near(t.blockStops, 0.1, "126 of a hit of 2520 that armor halves")
    near(t.lands, 0.4635)
    near(M.TankEhp(guarded()), 10000 / 0.4635)
    t = M.TankTable(guarded({ shield = false }))
    near(t.block, 0, "nothing to block with")
    near(t.hit, 60)
    t = M.TankTable(guarded({ parry = 0, shield = false }))
    near(t.parry, 0, "a bear parries nothing: no level is taken off nothing")
    near(t.hit, 65)
    t = M.TankTable(guarded({ defense = 440 }))
    near(t.miss, 10)
    near(t.crit, 0, "125 points over the boss's skill: no crit")
    near(t.crush, 15, "defense past what your level can have does not stop a crushing blow")
    near(t.hit, 50)
    t = M.TankTable(guarded({ offset = 0 }))
    near(t.miss, 5)
    near(t.dodge, 10.6)
    near(t.crit, 5)
    near(t.crush, 0)
    t = M.TankTable(guarded({ offset = 2 }))
    near(t.miss, 4.6)
    near(t.crush, 0, "fewer than 15 points of skill over you: no crushing blow")
    t = M.TankTable(guarded({ dodge = 120 }))
    near(t.dodge, 95.6, "no more than the roll has room for")
    near(t.parry, 0)
    near(t.crit, 0)
    near(t.hit, 0)
    near(M.TankTable(guarded({ blockValue = 99999 })).blockStops, 1)
    near(M.TankTable(guarded({ blockValue = -5 })).blockStops, 0)
    equal(M.TankEhp(nil), 0)
    equal(M.TankEhp(guarded({ health = 0 })), 0)
    equal(M.TankEhp(guarded({ health = "much" })), 0)
    equal(M.TankWeights(guarded({ health = 0 })), nil)
    equal(next(ns.errors), nil)
end)

scenario("what is not physical lands whole; a point is worth what it adds to effective health", function()
    local ns = start()
    local M = ns.Model
    near(M.TankEhp(guarded({ physical = 0 })), 10000)
    near(M.TankEhp(guarded({ physical = 0.5 })), 10000 / (0.5 * 0.4635 + 0.5))
    near(M.TankEhp(guarded({ physical = 1 })), 10000 / 0.4635)
    near(M.TankEhp(guarded({ physical = 7 })), 10000 / 0.4635, "a share is 0 to 1")
    local w = M.TankWeights(guarded())
    near(w.ehp, 10000 / 0.4635)
    near(w.table.hit, 50)
    near(w.weights.health, 1 / 0.4635)
    near(w.weights.dodge, 10000 / 0.4585 - 10000 / 0.4635, "1% dodge: one ordinary hit in a hundred less")
    near(w.weights.parry, w.weights.dodge)
    near(w.weights.block, 10000 / 0.463 - 10000 / 0.4635, "a block lets nine tenths of the hit through")
    check(w.weights.armor > 0 and w.weights.blockValue > 0, "armor and block value")
    -- a point of defense: 0.04% each of miss, dodge, parry and block more, 0.04% of crit less
    local five = (10 * 0.9 + 0.2 * 0.9 + 5.4 * 2 + 15 * 1.5 + 49.4) / 100 * 0.5
    near(w.weights.defense, (10000 / five - 10000 / 0.4635) / 5)
    local magic = M.TankWeights(guarded({ physical = 0 }))
    near(magic.weights.health, 1)
    for _, output in ipairs({ "armor", "dodge", "parry", "block", "blockValue", "defense" }) do
        equal(magic.weights[output], 0, output .. " stops no spell")
    end
    local bear = M.TankWeights(guarded({ parry = 0, shield = false }))
    equal(bear.weights.parry, 0)
    equal(bear.weights.block, 0)
    equal(bear.weights.blockValue, 0)
    check(bear.weights.dodge > 0)
    local more = M.TankWith(guarded(), { defense = 25, health = 100, armor = 50, dodge = 1, blockValue = 4, ap = 99 })
    near(more.defense, 325)
    near(more.dodge, 12.6, "1 of its own, 1 by the 25 defense")
    near(more.parry, 6.6)
    near(more.block, 11.6)
    near(more.health, 10100)
    near(more.armor, 5805)
    near(more.blockValue, 130)
    equal(more.shield, true)
    equal(more.ap, nil)
    equal(guarded().defense, 300)
    near(M.TankWith(guarded({ parry = 0 }), { defense = 25, parry = 3 }).parry, 0, "who cannot parry gains none")
    -- against a player (any role): the share that is physical is the fight's own where it was marked
    local state = { health = 4000, armor = 5500, target = M.Target({ offset = 0, player = true }, 60) }
    local stopped = M.ArmorShare(5500, 60)
    near(M.Ehp(state), 4000 / (1 - 0.5 * stopped))
    state.target = M.Target({ offset = 0, player = true, physical = 1 }, 60)
    near(M.Ehp(state), 4000 / (1 - stopped))
    state.target = M.Target({ offset = 0, player = true, physical = 0 }, 60)
    near(M.Ehp(state), 4000)
    equal(M.Target({ physical = "all" }, 60).physical, nil)
    equal(next(ns.errors), nil)
end)

scenario("a tank's set is measured in effective health: dodge is worth what the attack table says", function()
    local ns = start({ class = "WARRIOR" }, tankWorld)
    local L = ns.Loadout
    Mock.slash("role tank")
    open()
    local view = ns.Window.view
    check(view.tank, "the sheet told its dodge: the table speaks")
    near(view.tank.now, 10000 / 0.4635)
    equal(rowOf(ns, "Head").pick.piece.name, "Nimble Helm", "3% dodge is worth more than 250 health to a tank of 10000")
    near(view.tank.set, 9750 / 0.4485)
    near(view.tank.table.dodge, 13)
    equal(view.tank.physical, 1)
    equal(view.role.unit, "effective health")
    local value, unit = L.NumberOf(view)
    near(value, 9750 / 0.4485)
    equal(unit, "effective health")
    equal(ns.Window.TopWords().number, ns.Window.Number(9750 / 0.4485) .. " effective health")
    equal(ns.Window.TopWords().target, "A boss, 3 levels above you")
    local summary = Mock.plain(ns.Window.Summary(view))
    check(summary:find("1 change: " .. ns.Window.Number(10000 / 0.4635) .. " -> " .. ns.Window.Number(9750 / 0.4485) .. " effective health", 1, true), summary)
    check(Mock.plain(ns.Window.Footer(view)):find("Classic's attack table", 1, true), Mock.plain(ns.Window.Footer(view)))
    -- the sim report says it too
    local lines = table.concat(ns.Feedback.Summary(view, nil, nil), " | ")
    check(lines:find("Target: a boss", 1, true), lines)
    check(lines:find("Sim: " .. ns.Feedback.Number(9750 / 0.4485) .. " effective health with the picked set, " .. ns.Feedback.Number(10000 / 0.4635) .. " as worn.", 1, true), lines)
    local keys = {}
    for _, section in ipairs(ns.Feedback.Details(view, nil)) do
        keys[section[1]] = section[2]
    end
    check(keys.tk and keys.tk:find("Tdodge:13", 1, true) and keys.tk:find("Whealth:", 1, true), tostring(keys.tk))
    check(keys.h:find("sim:2173", 1, true) and keys.h:find("now:2157", 1, true), keys.h)
    -- '/ll weights' lists what the set was found with
    Mock.slash("weights")
    check(printed("by the attack table ('/ll model'); the rest starting values:"), "the weights' heading")
    check(printed("dodge  " .. ns.Window.Number(view.role.weights.dodge) .. " a point"), "a per cent of dodge, by the table")
    -- threat keeps its share: what was said in health is said in effective health
    near(view.role.weights.ap, 0.2 * view.role.weights.health)
    equal(view.role.percent.dodge, nil, "no rule of thumb beside the table")
    -- a magic fight: dodge stops no spell
    Mock.slash("hits magic")
    Mock.frame()
    view = ns.Window.view
    equal(L.Hits(), "magic")
    equal(rowOf(ns, "Head").changed, false, "the health stays on")
    near(view.tank.now, 10000)
    near(view.tank.set, 10000)
    equal(view.tank.physical, 0)
    check(printed("Marked: the fight hits with magic."), "said")
    check(table.concat(ns.Feedback.Summary(view, 12000, nil), " | "):find("Target: a boss, marked magic", 1, true), "the report names the mark")
    check(chipsOf(ns):find("Magic hits", 1, true), chipsOf(ns))
    check(Mock.plain(ns.Window.Footer(view)):find("Marked a magic fight: health alone", 1, true), Mock.plain(ns.Window.Footer(view)))
    Mock.slash("model")
    check(printed("every point of health is one of effective health"), "the model's words on a magic fight")
    check(Mock.plain(ns.Window.Summary(view)):find("You wear the best you have for this.  " .. ns.Window.Number(10000) .. " effective health", 1, true), Mock.plain(ns.Window.Summary(view)))
    Mock.slash("hits physical")
    Mock.frame()
    equal(rowOf(ns, "Head").pick.piece.name, "Nimble Helm")
    check(chipsOf(ns):find("Physical hits", 1, true), chipsOf(ns))
    Mock.slash("hits off")
    Mock.frame()
    equal(L.Hits(), nil)
    equal(rowOf(ns, "Head").pick.piece.name, "Nimble Helm", "not marked: a tank is hit, as before")
    check(not chipsOf(ns):find("hits", 1, true), chipsOf(ns))
    Mock.slash("hits banana")
    check(printed("'/ll hits physical | magic | off'"), "the usage")
    equal(L.Hits(), nil)
    equal(L.SetHits("banana"), false)
    -- '/ll model' says what the table comes to
    Mock.slash("model")
    check(printed("effective health as you stand"), "the model's words")
    check(printed("dodged 13"), "the table")
    equal(next(ns.errors), nil)
end)

scenario("nothing in hand to block with: block counts for nothing in the number", function()
    local ns = start({ class = "WARRIOR" }, function(state)
        tankWorld(state)
        state.worn[17] = nil
    end)
    Mock.slash("role tank")
    open()
    near(ns.Window.view.tank.nowTable.block, 0)
    near(ns.Window.view.tank.nowTable.hit, 60)
    near(ns.Window.view.tank.table.block, 0, "nor with the set: it holds no shield either")
    near(ns.Window.view.tank.table.hit, 57, "the helm's 3% dodge on")
    near(ns.Window.view.tank.now, 10000 / (0.5 * (5.6 * 2 + 15 * 1.5 + 60) / 100))
    equal(next(ns.errors), nil)
end)

scenario("where the sheet keeps its dodge to itself a tank's set is weighed by the starting weights, as before", function()
    local ns = start({ class = "WARRIOR" }, function(state)
        tankWorld(state)
        state.model.dodge = nil
    end)
    Mock.slash("role tank")
    open()
    local view = ns.Window.view
    equal(view.tank, nil)
    equal(view.role.unit, "health")
    equal(rowOf(ns, "Head").changed, false, "250 health against 3 x 60")
    equal(ns.Window.TopWords().target, "Tank")
    Mock.slash("hits magic")
    Mock.frame()
    check(printed("Nothing in this set's number counts it"), "marked, and said to count for nothing here")
    check(not chipsOf(ns):find("hits", 1, true), "no chip for what counts for nothing")
    local texts = {}
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        texts[#texts + 1] = entry.text
    end
    check(not table.concat(texts, " / "):find("hits with", 1, true), table.concat(texts, " / "))
    -- a secret sheet: the same
    local hidden = start({ class = "WARRIOR" }, function(state)
        tankWorld(state)
        state.secretSheet = true
    end)
    Mock.slash("role tank")
    open()
    equal(hidden.Window.view.tank, nil)
    equal(next(hidden.errors), nil)
    equal(next(ns.errors), nil)
end)

scenario("physical or magic is the boss's own; '+' and the chip's own menu set it", function()
    local ns = start({ class = "WARRIOR" }, tankWorld)
    local L = ns.Loadout
    Mock.slash("role tank")
    Mock.slash("target wild king")
    Mock.slash("hits magic")
    equal(L.Target(60).hits, "magic")
    equal(L.Target(60).physical, 0)
    Mock.slash("target boss")
    equal(L.Hits(), nil, "another target: not marked")
    equal(L.Target(60).physical, nil)
    Mock.slash("hits physical")
    equal(L.Target(60).physical, 1)
    Mock.slash("target +2")
    equal(L.Hits(), nil, "a mark is of the target it was made for")
    Mock.slash("target wild king")
    equal(L.Hits(), "magic", "kept with the boss")
    open()
    equal(ns.Window.TopWords().target, "The Wild King - Hyjal Summit")
    local hits = pick(Mock.menu(_G.LoadoutLabForeverAdd), "The fight hits with")
    equal(pick(hits.items, "Magic").selected, true)
    pick(hits.items, "Physical").pick()
    Mock.frame()
    equal(L.Hits(), "physical")
    local own = Mock.menu(_G.LoadoutLabForeverHits)
    equal(#own, 3)
    equal(pick(own, "Physical hits").selected, true)
    pick(own, "Not marked").pick()
    Mock.frame()
    equal(L.Hits(), nil)
    check(not chipsOf(ns):find("hits", 1, true), chipsOf(ns))
    -- the saved report holds the table
    Mock.slash("diag")
    local report = _G.LoadoutLabForeverDB.report
    check(report.tank and report.tank.table and report.tank.table.dodge, "the report's tank")
    equal(next(ns.errors), nil)
end)

scenario("against a player the mark counts for any role: all physical, or none of it", function()
    local ns = start(nil, function(state)
        enhancement(state, { health = 4000, armor = 5500 })
    end)
    local L = ns.Loadout
    Mock.slash("target pvp")
    open()
    local stopped = ns.Model.ArmorShare(5500, 60)
    near(ns.Window.view.model.survival.ehpNow, 4000 / (1 - 0.5 * stopped))
    check(not chipsOf(ns):find("hits", 1, true), chipsOf(ns))
    local hits = pick(Mock.menu(_G.LoadoutLabForeverAdd), "The fight hits with")
    pick(hits.items, "Magic").pick()
    Mock.frame()
    near(ns.Window.view.model.survival.ehpNow, 4000)
    check(chipsOf(ns):find("Magic hits", 1, true), chipsOf(ns))
    Mock.slash("hits physical")
    Mock.frame()
    near(ns.Window.view.model.survival.ehpNow, 4000 / (1 - stopped))
    -- against a boss a damage set's number has no survival in it: nothing to mark
    Mock.slash("target boss")
    Mock.frame()
    local texts = {}
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        texts[#texts + 1] = entry.text
    end
    check(not table.concat(texts, " / "):find("hits with", 1, true), table.concat(texts, " / "))
    equal(next(ns.errors), nil)
end)

scenario("a shield's block value and a line that raises it are read; Strength is a twentieth of a point", function()
    local ns = start({ class = "WARRIOR" }, function(state)
        item(state, 1090, "Wall Shield", "INVTYPE_SHIELD", { RESISTANCE0_NAME = 2000 }, { lines = { "38 Block", "Equip: Increases the block value of your shield by 23." } })
        item(state, 1001, "Strong Helm", "INVTYPE_HEAD", { [STR] = 40 })
        Mock.wear(17, 1090)
        Mock.wear(1, 1001)
    end)
    Mock.slash("role tank")
    open()
    local view = ns.Window.view
    local shield, helm
    for _, candidate in ipairs(view.usable) do
        if candidate.piece.name == "Wall Shield" then
            shield = candidate
        elseif candidate.piece.name == "Strong Helm" then
            helm = candidate
        end
    end
    near(view.worth(shield, "off").out.blockValue, 61)
    near(view.worth(helm, nil).out.blockValue, 2)
    equal(ns.Worth.LABELS.blockValue, "block value")
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- A whole raid as the target (the user, 2026-12-22: "one key thing about LL osrs is to be able to sim
-- for a boss or raid ... be able to sim for a raid" - asked how the bosses come together: "one set for
-- raid w/ swaps just like osrs")
------------------------------------------------------------------------
local DEEPS = "raid:16871"
local function bossIn(view, name)
    for _, boss in ipairs(view.raid.bosses) do
        if boss.name == name then
            return boss
        end
    end
    error("no boss " .. name, 2)
end
local function slotsOf(list)
    local slots = {}
    for slot, key in pairs(list) do
        slots[slot] = { candidate = { key = key, piece = { name = key, equipLoc = slot == 16 and string.find(key, "^2h") and "INVTYPE_2HWEAPON" or "" } } }
    end
    return slots
end

scenario("a whole raid is one target: one set for all its bosses, and what one boss asks beside it is a swap to carry", function()
    local ns = start(nil, resistWorld)
    local L, W = ns.Loadout, ns.Window
    open()
    equal(L.Raid(), nil, "a boss three levels up: no raid")
    -- Chillhowl asks for fire resistance; nobody else asks for anything
    Mock.slash("target chillhowl")
    Mock.slash("need fire 30")
    Mock.frame()
    equal(rowOf(ns, "Chest").pick.piece.name, "Fire Chest")
    equal(W.view.raid, nil)
    -- the whole raid
    equal(L.SetTargetKey(DEEPS), true)
    Mock.frame()
    local view = W.view
    check(view.raid ~= nil, "a raid's view")
    equal(L.Raid().name, "Barrow Deeps")
    equal(L.TargetKey(), DEEPS)
    equal(view.raid.name, "Barrow Deeps")
    equal(#view.raid.bosses, 9)
    equal(view.raid.groups, 2, "eight bosses alike, and Chillhowl")
    equal(#view.changes, 0, "the set for the raid is the one that is on")
    equal(rowOf(ns, "Chest").pick.piece.name, "War Chest")
    local chill, other = bossIn(view, "Chillhowl"), bossIn(view, "Umbrinoth")
    equal(#chill.swaps, 1)
    equal(chill.swaps[1].slot, 5)
    equal(chill.swaps[1].slotName, "Chest")
    equal(chill.swaps[1].to.piece.name, "Fire Chest")
    equal(chill.swaps[1].from.piece.name, "War Chest")
    equal(chill.needs[1].kind, "fire")
    equal(chill.needs[1].have, 30)
    equal(chill.needs[1].short, false)
    equal(#other.swaps, 0)
    equal(#other.needs, 0)
    equal(chill.fight, 180)
    equal(view.raid.used, 1)
    -- (the user, 2026-12-22: "can we also just assume unlimited (infinity symbol) swaps unless specified lower")
    equal(L.SWAPS, math.huge, "no limit, where you typed none")
    equal(view.raid.budget, math.huge)
    equal(view.raid.typed, false)
    equal(L.Swaps(), math.huge)
    equal(select(2, L.Swaps()), false)
    equal(_G.LoadoutLabForeverSwaps:GetText(), "∞")
    equal(W.chips.swaps.tinted, nil, "not your own number: not lit")
    equal(ns.Loadout.RaidReport(view).budget, "no limit", "nothing endless goes into the saved file")
    check(Mock.plain(W.RaidLines(view.raid)[1]):find("1 swap carried (no limit: '/ll swaps <number>' sets one).", 1, true), Mock.plain(W.RaidLines(view.raid)[1]))
    equal(#view.raid.bag, 1)
    equal(view.raid.bag[1].candidate.piece.name, "Fire Chest")
    equal(table.concat(view.raid.bag[1].bosses, ", "), "Chillhowl")
    -- the number: every boss's own, by the length of its fight
    near(other.number, view.total, "the set as it is")
    check(chill.number < other.number, "the fire chest costs Chillhowl a little")
    near(chill.number, chill.ideal, "with its swap, Chillhowl has its own best set")
    near(view.raid.number, (8 * other.number + chill.number) / 9)
    near(view.raid.now, other.number, "what is on, on every boss")
    near(view.raid.ideal, view.raid.number)
    local value, unit = L.NumberOf(view)
    near(value, view.raid.number)
    equal(unit, view.role.unit)
    -- the window: the row, the chip, the slot's note, the lines under the set
    local top = W.TopWords()
    equal(top.target, "Barrow Deeps - the whole raid")
    equal(top.number, W.Number(view.raid.number) .. " " .. view.role.unit)
    equal(chipsOf(ns), "Swaps ∞", "what a boss asks is the boss's own: no chip of it here")
    local counted = L.stats.computes
    ns.Window.Refresh()
    Mock.frame()
    equal(L.stats.computes, counted + 1, "a raid drawn is one sum to the count, however many bosses it has")
    equal(L.last, W.view)
    local _, _, _, note = rowOf(ns, "Chest")
    check(note:find("swap for Chillhowl: Fire Chest", 1, true), note)
    local summary = Mock.plain(W.Summary(view))
    check(summary:find("You wear the best you have for Barrow Deeps (9 bosses).", 1, true), summary)
    check(summary:find("1 swap to carry.", 1, true), summary)
    check(Mock.plain(W.Footer(view)):find("To carry: Fire Chest (Chillhowl).", 1, true), Mock.plain(W.Footer(view)))
    -- '/ll raid': boss by boss
    Mock.printed = {}
    Mock.slash("raid")
    check(printed("Barrow Deeps, the whole raid: " .. W.Number(view.raid.number) .. " " .. view.role.unit .. " over its 9 bosses"), "the head")
    check(printed("Chillhowl, 3 min: " .. W.Number(chill.number) .. " " .. view.role.unit .. " - swap Chest: Fire Chest"), "Chillhowl's line")
    check(printed("Umbrinoth, 3 min: " .. W.Number(other.number) .. " " .. view.role.unit), "Umbrinoth's")
    -- nothing carried: the one set has to do for Chillhowl too - the fire chest is on all raid
    Mock.slash("swaps 0")
    Mock.frame()
    view = W.view
    chill, other = bossIn(view, "Chillhowl"), bossIn(view, "Umbrinoth")
    equal(L.Swaps(), 0)
    equal(view.raid.budget, 0)
    equal(view.raid.typed, true)
    equal(view.raid.used, 0)
    equal(#view.changes, 1)
    equal(rowOf(ns, "Chest").pick.piece.name, "Fire Chest")
    equal(#chill.swaps, 0)
    equal(chill.needs[1].short, false, "what a boss must have comes before what the others gain")
    check(other.number < other.ideal, "the others pay for it")
    check(view.raid.number < view.raid.ideal, "the raid's number says so")
    equal(#view.raid.short, 0)
    equal(chipsOf(ns), "Swaps 0")
    equal(W.chips.swaps.short, nil)
    summary = Mock.plain(W.Summary(view))
    check(summary:find("1 change: " .. W.Number(view.raid.now) .. " -> " .. W.Number(view.raid.number) .. " " .. view.role.unit
        .. " over Barrow Deeps (9 bosses)", 1, true), summary)
    check(not summary:find("to carry", 1, true), summary)
    check(not summary:find("wanted", 1, true), summary)
    check(Mock.plain(W.Footer(view)):find("One set does for every boss as their numbers stand.", 1, true), Mock.plain(W.Footer(view)))
    -- the chip's x: back to no limit
    W.chips.swaps.clear:Click()
    Mock.frame()
    equal(L.Swaps(), L.SWAPS)
    equal(W.view.raid.used, 1)
    Mock.slash("swaps 2")
    Mock.frame()
    equal(L.Swaps(), 2)
    equal(chipsOf(ns), "Swaps 2")
    Mock.printed = {}
    Mock.slash("swaps off")
    equal(L.Swaps(), math.huge)
    check(printed("as many pieces as the bosses want are carried for swaps"), "said")
    Mock.frame()
    -- the box as it stands, left alone or emptied, is no number of your own
    local box = _G.LoadoutLabForeverSwaps
    local computes = L.stats.computes
    box.scripts.OnEnterPressed(box)
    Mock.frame()
    equal(L.stats.computes, computes, "the sign in the box is not typed: nothing is worked out again")
    equal(select(2, L.Swaps()), false)
    Mock.slash("swaps many")
    check(printed("'/ll swaps <number>'"), "how to say it")
    equal(L.SetSwaps(-3), L.SWAPS, "less than none: taken back")
    equal(L.SetSwaps(99), L.SWAPS_MOST)
    L.SetSwaps(nil)
    -- a boss's own numbers are typed with that boss picked
    Mock.printed = {}
    Mock.slash("need fire 60")
    check(printed("A whole raid is the target: pick the boss it is for first"), "the command says so")
    Mock.slash("fight 5")
    Mock.slash("hits magic")
    Mock.slash("target armor 5000")
    Mock.slash("target resist 50")
    local told = 0
    for _, line in ipairs(Mock.printed) do
        told = told + (Mock.plain(line):find("A whole raid is the target: pick the boss it is for first", 1, true) and 1 or 0)
    end
    equal(told, 5, "each of the five")
    equal(L.Need("fire"), nil)
    equal(L.SetNeed("fire", 60), false)
    equal(L.SetFight(300), false)
    equal(L.SetHits("magic"), false)
    equal(L.SetTargetArmor(5000), false)
    equal(L.SetTargetResist(nil, 50), false)
    equal(L.Hits(), nil)
    Mock.slash("target chillhowl")
    equal(L.Need("fire"), 30, "Chillhowl's own stands as it was")
    equal(L.Target(60).fight, 180)
    equal(L.Target(60).armor, 3731)
    -- what the sheet says you resist as you stand counts for a boss's swap too
    _G.UnitResistance = function(unit, index)
        return 0, (unit == "player" and index == 2) and 12 or 0, 0, 0
    end
    Mock.slash("need fire 40")
    L.SetTargetKey(DEEPS)
    Mock.frame()
    chill = bossIn(W.view, "Chillhowl")
    equal(#chill.swaps, 1, "12 of your own and the chest's 30")
    equal(chill.needs[1].have, 42)
    equal(chill.needs[1].base, 12)
    _G.UnitResistance = function() return 0, 0, 0, 0 end
    -- two bosses ask for different amounts, nothing carried: the one set reaches the most that is asked
    Mock.slash("target chillhowl")
    Mock.slash("need fire 60")
    Mock.slash("target amethrax")
    Mock.slash("need fire 30")
    Mock.slash("swaps 0")
    L.SetTargetKey(DEEPS)
    Mock.frame()
    equal(#W.view.raid.short, 0)
    equal(rowOf(ns, "Head").pick.piece.name, "Fire Helm")
    equal(rowOf(ns, "Chest").pick.piece.name, "Fire Chest")
    Mock.slash("swaps off")
    Mock.slash("target amethrax")
    Mock.slash("need fire off")
    -- more than anything you have reaches: said, and whose it is
    Mock.slash("target chillhowl")
    Mock.slash("need fire 100")
    L.SetTargetKey(DEEPS)
    Mock.frame()
    view = W.view
    chill = bossIn(view, "Chillhowl")
    equal(#chill.swaps, 2, "both fire pieces")
    equal(chill.needs[1].have, 60)
    equal(chill.needs[1].short, true)
    equal(#view.raid.short, 1)
    equal(view.raid.short[1].name, "Chillhowl")
    equal(view.raid.short[1].never, true)
    equal(W.chips.swaps.short, true, "red: a boss goes without")
    summary = Mock.plain(W.Summary(view))
    check(summary:find("Chillhowl: fire resistance 60 - 100 cannot be reached with what you have.", 1, true), summary)
    Mock.printed = {}
    Mock.slash("raid")
    check(printed("fire resistance 60 - 100 not reached"), "said boss by boss too")
    equal(next(ns.errors), nil)
end)

scenario("a swap is carried once for every boss that wants it; with too little room the set itself takes what the bosses ask", function()
    local FROST = "RESISTANCE4_NAME"
    local ns = start(nil, function(state)
        resistWorld(state)
        item(state, 1003, "Nature Helm", "INVTYPE_HEAD", { [STR] = 10, [NATURE] = 30 })
        item(state, 1004, "Frost Helm", "INVTYPE_HEAD", { [STR] = 10, [FROST] = 30 })
        state.items[1002] = nil -- (no fire helm here: fire is the chest's)
        state.bags[0][1] = nil
        Mock.carry(0, 3, 1003)
        Mock.carry(0, 4, 1004)
    end)
    local L, W = ns.Loadout, ns.Window
    open()
    for _, ask in ipairs({ { "chillhowl", "fire" }, { "amethrax", "fire" }, { "umbrinoth", "nature" }, { "sonya", "frost" } }) do
        Mock.slash("target " .. ask[1])
        Mock.slash("need " .. ask[2] .. " 30")
    end
    L.SetTargetKey(DEEPS)
    Mock.frame()
    local view = W.view
    equal(view.raid.groups, 4, "Chillhowl and Amethrax ask the same")
    equal(#view.changes, 0, "five bosses ask nothing: their set is the one to wear")
    equal(view.raid.used, 3)
    equal(#view.raid.bag, 3)
    equal(view.raid.bag[1].candidate.piece.name, "Fire Chest", "two bosses' fights: first")
    equal(table.concat(view.raid.bag[1].bosses, ", "), "Chillhowl, Amethrax", "one chest for the two of them")
    equal(view.raid.bag[2].candidate.piece.name, "Frost Helm", "then as the bosses come")
    equal(view.raid.bag[3].candidate.piece.name, "Nature Helm")
    equal(bossIn(view, "Amethrax").swaps[1].to.piece.name, "Fire Chest")
    equal(bossIn(view, "Umbrinoth").swaps[1].to.piece.name, "Nature Helm")
    equal(#view.raid.short, 0)
    local _, _, _, note = rowOf(ns, "Chest")
    check(note:find("swap for Chillhowl, Amethrax: Fire Chest", 1, true), note)
    _, _, _, note = rowOf(ns, "Head")
    check(note:find("swap for Sonya Darkhallow: Frost Helm; swap for Umbrinoth: Nature Helm", 1, true), note)
    local footer = Mock.plain(W.Footer(view))
    check(footer:find("To carry: Fire Chest (Chillhowl, Amethrax), Frost Helm (Sonya Darkhallow), Nature Helm (Umbrinoth).", 1, true), footer)
    check(Mock.plain(W.Summary(view)):find("3 swaps to carry.", 1, true), Mock.plain(W.Summary(view)))
    L.SetSwaps(3)
    Mock.frame()
    check(Mock.plain(W.Summary(W.view)):find("3 swaps to carry (of 3).", 1, true), Mock.plain(W.Summary(W.view)))
    check(Mock.plain(W.RaidLines(W.view.raid)[1]):find("3 of 3 swaps carried: '/ll swaps <number>'.", 1, true), Mock.plain(W.RaidLines(W.view.raid)[1]))
    equal(ns.Loadout.RaidReport(W.view).budget, 3)
    -- room for one: the set itself takes the fire chest and one of the helms, the other helm is carried
    Mock.slash("swaps 1")
    Mock.frame()
    view = W.view
    equal(view.raid.used, 1)
    equal(#view.raid.short, 0, "all four have what they ask")
    equal(rowOf(ns, "Chest").pick.piece.name, "Fire Chest")
    local worn, carried = rowOf(ns, "Head").pick.piece.name, view.raid.bag[1].candidate.piece.name
    check((worn == "Nature Helm" and carried == "Frost Helm") or (worn == "Frost Helm" and carried == "Nature Helm"), worn .. " / " .. carried)
    check(bossIn(view, "Chillhowl").number < bossIn(view, "Chillhowl").ideal, "paid for with the number")
    -- room for none: one helm for two bosses - one of them goes without, and it is said
    Mock.slash("swaps 0")
    Mock.frame()
    view = W.view
    equal(view.raid.used, 0)
    equal(#view.raid.short, 1)
    local without = view.raid.short[1]
    check(without.name == "Umbrinoth" or without.name == "Sonya Darkhallow", without.name)
    equal(without.never, nil, "its own best set reaches it")
    equal(bossIn(view, "Chillhowl").needs[1].short, false)
    equal(W.chips.swaps.short, true)
    local summary = Mock.plain(W.Summary(view))
    check(summary:find(without.name .. ": " .. L.NEED_NAMES[without.need.kind] .. " 0 - 30 is not reached with the swaps you carry.", 1, true), summary)
    check(not summary:find("Chillhowl:", 1, true), summary)
    equal(next(ns.errors), nil)
end)

scenario("nothing carried, and no boss's own set reaches what another asks: the one set reaches the most asked of each kind", function()
    local ns = start(nil, function(state)
        resistWorld(state)
        item(state, 1021, "War Gloves", "INVTYPE_HAND", { [STR] = 40 })
        item(state, 1022, "Nature Gloves", "INVTYPE_HAND", { [STR] = 30, [NATURE] = 30 })
        Mock.wear(10, 1021)
        Mock.carry(0, 3, 1022)
    end)
    local L, W = ns.Loadout, ns.Window
    open()
    Mock.slash("target chillhowl")
    Mock.slash("need fire 60")
    Mock.slash("target amethrax")
    Mock.slash("need fire 30")
    Mock.slash("need nature 30")
    Mock.slash("swaps 0")
    L.SetTargetKey(DEEPS)
    Mock.frame()
    local view = W.view
    equal(#view.raid.short, 0, "60 fire for Chillhowl and 30 nature for Amethrax, in one set")
    equal(rowOf(ns, "Head").pick.piece.name, "Fire Helm")
    equal(rowOf(ns, "Chest").pick.piece.name, "Fire Chest")
    equal(rowOf(ns, "Hands").pick.piece.name, "Nature Gloves")
    equal(view.raid.used, 0)
    equal(next(ns.errors), nil)
end)

scenario("a raid's number is every boss's own, weighed by the length of its fight - the one you typed, or your kills", function()
    local ns, state = reporter()
    local L, W = ns.Loadout, ns.Window
    local function own(name, minutes, armor)
        Mock.slash("target " .. name)
        if minutes then
            Mock.slash("fight " .. minutes)
            Mock.slash("target armor " .. armor)
        end
        Mock.frame()
        return W.view.model.set, W.view.model.now
    end
    local short, shortNow = own("chillhowl", 1, 0)
    local long, longNow = own("umbrinoth", 5, 9000)
    local usual, usualNow = own("amethrax")
    check(short > usual and usual > long, "less armor, more damage")
    Mock.slash("target barrow")
    Mock.frame()
    local view = W.view
    equal(L.TargetKey(), DEEPS, "by a part of the raid's name")
    equal(view.raid.groups, 3)
    equal(view.raid.unit, "DPS")
    near(bossIn(view, "Chillhowl").number, short)
    near(bossIn(view, "Umbrinoth").number, long)
    near(bossIn(view, "Amethrax").number, usual)
    equal(bossIn(view, "Chillhowl").fight, 60)
    equal(bossIn(view, "Umbrinoth").fight, 300)
    near(view.raid.number, (60 * short + 300 * long + 7 * 180 * usual) / (60 + 300 + 7 * 180))
    near(view.raid.now, (60 * shortNow + 300 * longNow + 7 * 180 * usualNow) / (60 + 300 + 7 * 180))
    equal(view.raid.used, 0, "the same helm is the best on every one of them")
    equal(#view.changes, 1)
    equal(rowOf(ns, "Head").pick.piece.name, "New Helm")
    local summary = Mock.plain(W.Summary(view))
    check(summary:find("1 change: " .. W.Number(view.raid.now) .. " -> " .. W.Number(view.raid.number) .. " DPS over Barrow Deeps (9 bosses)", 1, true), summary)
    equal(W.TopWords().number, W.Number(view.raid.number) .. " DPS")
    check(printed("Against Barrow Deeps, the whole raid: "), "the command says whom")
    -- a kill of a boss nothing was typed for is its fight; a typed one stays
    kill(state, { 3484, "Amethrax" }, 240)
    kill(state, { 3491, "Chillhowl" }, 500)
    view = W.view
    equal(bossIn(view, "Amethrax").fight, 240)
    equal(bossIn(view, "Chillhowl").fight, 60)
    equal(view.raid.groups, 4)
    -- fights of nearly one length are worked out as one, of their middle length - each still weighs its own
    kill(state, { 3489, "Khalith the Dreadspinner" }, 250)
    view = W.view
    equal(view.raid.groups, 4, "4 min and 4 min 10 sec: one sum")
    equal(bossIn(view, "Khalith the Dreadspinner").fight, 250)
    equal(bossIn(view, "Amethrax").fight, 240)
    near(bossIn(view, "Khalith the Dreadspinner").number, bossIn(view, "Amethrax").number)
    equal(L.FightStep(240), L.FightStep(250))
    check(L.FightStep(180) ~= L.FightStep(240) and L.FightStep(60) ~= L.FightStep(75), "a quarter longer is another fight")
    local together = 60 * bossIn(view, "Chillhowl").number + 300 * bossIn(view, "Umbrinoth").number + 490 * bossIn(view, "Amethrax").number
        + 5 * 180 * bossIn(view, "Sonya Darkhallow").number
    near(view.raid.number, together / (60 + 300 + 490 + 5 * 180))
    -- another role's number is the raid's too, and the window's own view stays
    local last = L.last
    local healing, unit = L.NumberFor("healer")
    check(type(healing) == "number" and type(unit) == "string", "the healer's tab")
    equal(L.last, last)
    -- the reports name the raid
    local text = ns.Feedback.Text(view)
    check(text:find("Raid: Barrow Deeps, the whole raid (9 bosses, 0 swaps carried)", 1, true), text)
    Mock.slash("diag")
    local report = _G.LoadoutLabForeverDB.report
    equal(report.raid.name, "Barrow Deeps")
    equal(#report.raid.bosses, 9)
    equal(report.raid.bosses[1].name, "Chillhowl")
    equal(report.raid.bosses[1].fight, 60)
    -- the model's lines are one boss's: said
    Mock.printed = {}
    Mock.slash("model")
    check(printed("A whole raid is the target: these are the numbers of one of its fights"), "the model says whose")
    equal(#Mock.violations, 0)
    equal(next(ns.errors), nil)
end)

scenario("bosses alike in all but a little of their fights' length are one sum, made at the middle length; another armor is another sum", function()
    local ns, state = start(nil, function(state)
        enhancement(state, { manaMax = 600 })
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [AP] = 20 })
        Mock.wear(1, 1001)
    end)
    local L, W = ns.Loadout, ns.Window
    open()
    local function own(seconds)
        Mock.slash("target sonya")
        Mock.slash("fight " .. seconds .. "s")
        Mock.frame()
        local number = W.view.model.set
        Mock.slash("fight off")
        return number
    end
    local at240, at245, at250 = own(240), own(245), own(250)
    check(math.abs(at240 - at245) > 0.1 and math.abs(at245 - at250) > 0.1, "a little mana: the length of the fight is in the number")
    kill(state, { 3484, "Amethrax" }, 240)
    kill(state, { 3489, "Khalith the Dreadspinner" }, 250)
    L.SetTargetKey(DEEPS)
    Mock.frame()
    local view = W.view
    equal(view.raid.groups, 2)
    equal(bossIn(view, "Amethrax").sumAt, 245)
    equal(bossIn(view, "Khalith the Dreadspinner").sumAt, 245)
    equal(bossIn(view, "Sonya Darkhallow").sumAt, 180)
    near(bossIn(view, "Amethrax").number, at245)
    near(bossIn(view, "Khalith the Dreadspinner").number, at245)
    -- a boss with another armor is a sum of its own, whatever its fight's length
    Mock.slash("target sonya")
    Mock.slash("target armor 0")
    Mock.frame()
    local bare = W.view.model.set
    L.SetTargetKey(DEEPS)
    Mock.frame()
    view = W.view
    equal(view.raid.groups, 3)
    near(bossIn(view, "Sonya Darkhallow").number, bare)
    check(bossIn(view, "Sonya Darkhallow").number > bossIn(view, "Umbrinoth").number, "no armor: more damage")
    equal(next(ns.errors), nil)
end)

scenario("a swap that adds to one boss's number is carried when there is room for it: a tank's helm for a magic fight", function()
    local ns = start({ class = "WARRIOR" }, tankWorld)
    local L, W = ns.Loadout, ns.Window
    Mock.slash("role tank")
    open()
    Mock.slash("target chillhowl")
    Mock.slash("hits magic")
    Mock.frame()
    equal(rowOf(ns, "Head").pick.piece.name, "Stout Helm", "magic: health alone")
    local magic = W.view.tank.set
    L.SetTargetKey(DEEPS)
    Mock.frame()
    local view = W.view
    equal(rowOf(ns, "Head").pick.piece.name, "Nimble Helm", "eight bosses hit: the dodge")
    local chill, other = bossIn(view, "Chillhowl"), bossIn(view, "Umbrinoth")
    equal(#chill.swaps, 1)
    equal(chill.swaps[1].to.piece.name, "Stout Helm")
    near(chill.number, magic)
    near(other.number, view.tank.set)
    equal(view.raid.unit, "effective health")
    near(view.raid.number, (8 * other.number + chill.number) / 9)
    equal(view.raid.used, 1, "the helm that comes off is carried for Chillhowl")
    -- what a boss is marked with, and a defense to reach, are the boss's own: not offered for the raid
    local texts = {}
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        texts[#texts + 1] = entry.text
    end
    equal(table.concat(texts, " / "), "Hit at least / Against")
    equal(W.chips.hits.state(), nil)
    equal(chipsOf(ns), "Swaps ∞")
    near(view.raid.ideal, view.raid.number)
    Mock.slash("swaps 0")
    Mock.frame()
    chill = bossIn(W.view, "Chillhowl")
    equal(#chill.swaps, 0, "no room: Chillhowl is fought in the dodge helm")
    check(chill.number < chill.ideal, "and takes less to kill there than in its own best set")
    check(W.view.raid.number < W.view.raid.ideal, "the raid's number says so")
    equal(next(ns.errors), nil)
end)

scenario("the pieces two sets differ in: a ring keeps its finger, the hands go together when a two-hander is in it", function()
    local ns = start()
    local L = ns.Loadout
    local function said(units)
        local out = {}
        for _, unit in ipairs(units) do
            local parts = {}
            for _, slot in ipairs(unit.slots) do
                parts[#parts + 1] = slot .. "=" .. (unit.picks[slot] and unit.picks[slot].candidate.key or "-")
            end
            out[#out + 1] = table.concat(parts, "+")
        end
        return table.concat(out, " ")
    end
    equal(said(L.SwapUnits(slotsOf({ [1] = "a", [5] = "b" }), slotsOf({ [1] = "a", [5] = "b" }))), "")
    equal(said(L.SwapUnits(slotsOf({ [1] = "a", [5] = "b" }), slotsOf({ [1] = "c", [5] = "b" }))), "1=c")
    equal(said(L.SwapUnits(slotsOf({ [1] = "a" }), slotsOf({ [5] = "b" }))), "1=- 5=b", "a slot left empty, a slot filled")
    -- the same two rings on the other fingers: nothing to swap
    equal(said(L.SwapUnits(slotsOf({ [11] = "r1", [12] = "r2" }), slotsOf({ [11] = "r2", [12] = "r1" }))), "")
    equal(said(L.SwapUnits(slotsOf({ [11] = "r1", [12] = "r2" }), slotsOf({ [11] = "r2", [12] = "r3" }))), "11=r3", "r2 stays where it is")
    equal(said(L.SwapUnits(slotsOf({ [13] = "t1", [14] = "t2" }), slotsOf({ [13] = "t3", [14] = "t1" }))), "14=t3")
    equal(said(L.SwapUnits(slotsOf({ [13] = "t1", [14] = "t2" }), slotsOf({ [13] = "t3", [14] = "t4" }))), "13=t3 14=t4")
    -- the hands: each alone between one-handers, together when a two-hander comes or goes or a piece changes hands
    equal(said(L.SwapUnits(slotsOf({ [16] = "m1", [17] = "o1" }), slotsOf({ [16] = "m2", [17] = "o1" }))), "16=m2")
    equal(said(L.SwapUnits(slotsOf({ [16] = "m1", [17] = "o1" }), slotsOf({ [16] = "m2", [17] = "o2" }))), "16=m2 17=o2")
    equal(said(L.SwapUnits(slotsOf({ [16] = "m1", [17] = "o1" }), slotsOf({ [16] = "2h" }))), "16=2h+17=-")
    equal(said(L.SwapUnits(slotsOf({ [16] = "2h" }), slotsOf({ [16] = "m1", [17] = "o1" }))), "16=m1+17=o1")
    equal(said(L.SwapUnits(slotsOf({ [16] = "m1", [17] = "m2" }), slotsOf({ [16] = "m2", [17] = "m1" }))), "16=m2+17=m1")
    equal(said(L.SwapUnits(slotsOf({ [18] = "bow" }), slotsOf({ [18] = "gun" }))), "18=gun")
    equal(next(ns.errors), nil)
end)

scenario("the swaps to carry: what a boss must have first, then the most gained a piece - a piece of the set or already carried costs no room", function()
    local ns = start()
    local L = ns.Loadout
    -- a boss's number: the worth of each piece on it, as that boss counts it; what it asks: a sum of `res`
    local function group(names, weight, ideal, worths, want, res)
        local view = { result = { slots = slotsOf(ideal) } }
        view.measure = function(slots)
            local sum = 0
            for _, pick in pairs(slots) do
                sum = sum + (worths[pick.candidate.key] or 0)
            end
            return sum
        end
        view.reach = function(slots)
            if not want then
                return {}
            end
            local have = 0
            for _, pick in pairs(slots) do
                have = have + (res[pick.candidate.key] or 0)
            end
            return { { kind = "fire", want = want, have = have, short = have < want } }
        end
        return { view = view, weight = weight, names = names }
    end
    local base = slotsOf({ [1] = "helm", [5] = "chest", [10] = "gloves" })
    local function groups()
        return {
            group({ "Plain" }, 0.5, { [1] = "helm", [5] = "chest", [10] = "gloves" }, { helm = 10, chest = 10, gloves = 10 }),
            -- wants a better helm (+6) and better gloves (+2)
            group({ "Greedy" }, 0.3, { [1] = "helm2", [5] = "chest", [10] = "gloves2" }, { helm = 10, helm2 = 16, chest = 10, gloves = 10, gloves2 = 12 }),
            -- must have 30 fire: the fire chest (which costs it 4)
            group({ "Fiery" }, 0.2, { [1] = "helm", [5] = "firechest", [10] = "gloves" }, { helm = 10, chest = 10, firechest = 6, gloves = 10 }, 30, { firechest = 30 }),
        }
    end
    local plan = L.PlanSwaps(base, groups(), 4)
    equal(plan.used, 3)
    equal(plan.bag[1].candidate.key, "firechest", "what a boss asks comes first")
    equal(plan.bag[2].candidate.key, "helm2", "then the most gained")
    equal(plan.bag[3].candidate.key, "gloves2")
    near(plan.groups[1].number, 30)
    near(plan.groups[2].number, 38)
    near(plan.groups[3].number, 26)
    equal(plan.groups[3].reach[1].short, false)
    near(plan.number, 0.5 * 30 + 0.3 * 38 + 0.2 * 26)
    equal(plan.short, 0)
    equal(#plan.groups[2].swaps, 2)
    equal(plan.groups[2].swaps[1].slot, 1)
    equal(plan.groups[2].swaps[1].to.key, "helm2")
    equal(plan.groups[2].swaps[1].from.key, "helm")
    -- room for two: the gloves stay behind; for one: the chest alone; for none: Fiery goes without
    plan = L.PlanSwaps(base, groups(), 2)
    equal(plan.used, 2)
    near(plan.groups[2].number, 36)
    plan = L.PlanSwaps(base, groups(), 1)
    equal(plan.bag[1].candidate.key, "firechest")
    near(plan.groups[2].number, 30)
    plan = L.PlanSwaps(base, groups(), 0)
    equal(plan.used, 0)
    equal(plan.short, 1, "one group goes without what it asks")
    equal(plan.groups[3].reach[1].short, true)
    near(plan.number, 30)
    -- a piece that is carried already costs no more room: a second boss takes the helm too
    local shared = groups()
    shared[1] = group({ "Plain" }, 0.5, { [1] = "helm2", [5] = "chest", [10] = "gloves" }, { helm = 10, helm2 = 11, chest = 10, gloves = 10 })
    plan = L.PlanSwaps(base, shared, 2)
    equal(plan.used, 2)
    equal(table.concat(plan.bag[2].names, ", "), "Plain, Greedy")
    near(plan.groups[1].number, 31)
    -- two fights must have something, room for one: the one that is more of the raid has it
    local musts = {
        group({ "Short" }, 0.2, { [1] = "helm", [5] = "firechest", [10] = "gloves" }, { helm = 10, chest = 10, firechest = 6, gloves = 10 }, 30, { firechest = 30 }),
        group({ "Long" }, 0.8, { [1] = "frosthelm", [5] = "chest", [10] = "gloves" }, { helm = 10, frosthelm = 6, chest = 10, gloves = 10 }, 30, { frosthelm = 30 }),
    }
    plan = L.PlanSwaps(base, musts, 1)
    equal(plan.bag[1].candidate.key, "frosthelm")
    equal(plan.short, 1)
    near(plan.shortWeight, 0.2)
    -- what is gained counts by the fight's share of the raid: 2 on most of it beats 6 on a little
    local gains = {
        group({ "Little" }, 0.1, { [1] = "helm2", [5] = "chest", [10] = "gloves" }, { helm = 10, helm2 = 16, chest = 10, gloves = 10 }),
        group({ "Most" }, 0.9, { [1] = "helm", [5] = "chest", [10] = "gloves2" }, { helm = 10, chest = 10, gloves = 10, gloves2 = 12 }),
    }
    plan = L.PlanSwaps(base, gains, 1)
    equal(plan.bag[1].candidate.key, "gloves2")
    -- ... and by the room it takes: two pieces that add 3 each before a pair that adds 5 for two
    local hands = slotsOf({ [16] = "2hbase", [1] = "helm", [10] = "gloves" })
    local roomy = { group({ "Pair" }, 1, { [16] = "m9", [17] = "o9", [1] = "helm2", [10] = "gloves2" },
        { ["2hbase"] = 20, m9 = 15, o9 = 10, helm = 10, helm2 = 13, gloves = 10, gloves2 = 13 }) }
    plan = L.PlanSwaps(hands, roomy, 2)
    equal(plan.used, 2)
    near(plan.number, 46, "the helm and the gloves")
    plan = L.PlanSwaps(hands, roomy, 4)
    near(plan.number, 51, "room for the pair too")
    -- a piece of the set that only changes hands costs no room
    local crossed = { group({ "Lefty" }, 1, { [16] = "m2", [17] = "m1" }, { m1 = 10, m2 = 10 }) }
    crossed[1].view.measure = function(slots)
        return slots[16] and slots[16].candidate.key == "m2" and 25 or 20
    end
    plan = L.PlanSwaps(slotsOf({ [16] = "m1", [17] = "m2" }), crossed, 0)
    equal(plan.used, 0)
    near(plan.number, 25)
    equal(#plan.groups[1].swaps, 2)
    -- a swap that loses is never made, whatever room there is
    local loser = { group({ "Odd" }, 1, { [1] = "helm3", [5] = "chest", [10] = "gloves" }, { helm = 10, helm3 = 9, chest = 10, gloves = 10 }) }
    plan = L.PlanSwaps(base, loser, 4)
    equal(plan.used, 0)
    near(plan.number, 30)
    equal(next(ns.errors), nil)
end)

scenario("a raid whole is the first line of the raid's own branch, with its bosses - and the chips are the raid's", function()
    local ns = reporter()
    local L, W = ns.Loadout, ns.Window
    -- (the user, 2026-12-22: "the 'whole raid' options ... should be in the dropdown with the individual
    -- bosses not the level above")
    local menu = Mock.menu(_G.LoadoutLabForeverTarget)
    equal(#menu, 8, "nothing of a raid on the menu's first level but the branch")
    local deeps = menu[8].items[2]
    equal(deeps.text, "Barrow Deeps")
    equal(deeps.items[1].text, "The whole raid")
    equal(deeps.items[1].selected, false)
    equal(deeps.items[1].items, nil, "a line, not a branch")
    equal(deeps.items[2].text, "Chillhowl")
    Mock.slash("fight 5")
    Mock.slash("need fire 30")
    Mock.frame()
    equal(chipsOf(ns), "Fight 5 min / Fire res 30")
    -- (and chips opened with '+', nothing typed in them yet)
    local opened = Mock.menu(_G.LoadoutLabForeverAdd)
    pick(opened, "Fight length").pick()
    pick(opened, "Target's armor").pick()
    pick(opened, "Target's resistance").pick()
    pick(pick(opened, "Resistance at least").items, "Frost").pick()
    Mock.frame()
    equal(chipsOf(ns), "Fight 5 min / Armor 3731 / Resists / Fire res 30 / Frost res")
    deeps.items[1].pick()
    Mock.frame()
    equal(L.TargetKey(), DEEPS)
    equal(Mock.menu(_G.LoadoutLabForeverTarget)[8].items[2].items[1].selected, true)
    equal(W.TopWords().target, "Barrow Deeps - the whole raid")
    equal(chipsOf(ns), "Swaps ∞", "what was typed for 'a boss' is not the raid's")
    equal(L.Need("fire"), nil, "nor asked of it")
    equal(#L.Needs("melee"), 0)
    equal(W.chips.swaps.short, nil)
    local texts = {}
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        texts[#texts + 1] = entry.text .. (#entry.items > 0 and (" > " .. #entry.items) or "")
    end
    equal(table.concat(texts, " / "), "Hit at least / Natural buffs > 22 / Against > " .. #L.AgainstChoices(), "a boss's own numbers are not offered")
    -- typed in the chip
    _G.LoadoutLabForeverSwaps:SetText("6")
    _G.LoadoutLabForeverSwaps.scripts.OnEnterPressed(_G.LoadoutLabForeverSwaps)
    Mock.frame()
    equal(L.Swaps(), 6)
    equal(W.view.raid.budget, 6)
    equal(chipsOf(ns), "Swaps 6")
    -- back to a boss: its own chips, and no raid
    Mock.slash("target boss")
    Mock.frame()
    equal(W.view.raid, nil)
    equal(chipsOf(ns), "Fight 5 min / Armor 3731 / Resists / Fire res 30 / Frost res", "what was typed or opened for 'a boss' is there again")
    -- a raid that is not open is no target
    equal(L.SetTargetKey("raid:2717"), false)
    equal(L.SetTargetKey("raid:1"), false)
    equal(L.SetTargetKey("raid:x"), false)
    L.BOSSES[#L.BOSSES + 1] = { raid = "Molten Core", zone = 2717, bosses = { { 663, "Lucifron" } } }
    equal(L.SetTargetKey("raid:2717"), false, "Molten Core is not open")
    equal(#L.Raids(), 2)
    L.BOSSES[#L.BOSSES] = nil
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- The place of a raid (the user, 2026-12-22: "it seems to think jewel of the guard captain gets a bonus
-- in barrows deeps?")
------------------------------------------------------------------------
scenario("with a raid or one of its bosses as the target, a bonus of a place counts where the raid is - not where you stand", function()
    local api = biomes({ forest = true }, { [1002] = { { where = { "forest" } } } })
    function api.Biomes()
        return { { key = "forest", name = "Forest", short = "Forest" }, { key = "cave", name = "Cavernous or Underground", short = "Cavern" } }
    end
    function api.Area(area)
        return area == 16871 and { biomes = { cave = true }, zones = {} } or nil -- Barrow Deeps; Hyjal Summit: not told
    end
    local ns = start({ biomes = api }, function(state)
        item(state, 1001, "Plain Band", "INVTYPE_FINGER", { [STR] = 4 })
        item(state, 1002, "Wood Band", "INVTYPE_FINGER", { [STR] = 1 }, { lines = { "Equip: Strength increased by 6 in Forest areas." } })
        item(state, 1004, "Other Band", "INVTYPE_FINGER", { [STR] = 3 })
        Mock.wear(11, 1001)
        Mock.wear(12, 1004)
        Mock.carry(0, 1, 1002)
    end)
    local L, W = ns.Loadout, ns.Window
    open()
    equal(rowOf(ns, "Ring 2").pick.piece.name, "Wood Band", "against 'a boss', in the forest you stand in")
    equal(W.view.placeOf, nil)
    equal(Mock.menu(_G.LoadoutLabForeverPlace)[1].text, "Here (Forest)")
    -- Chillhowl is in Barrow Deeps, a cavern: the forest's bonus is not there
    Mock.slash("target chillhowl")
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, false, "no forest in Barrow Deeps")
    equal(W.view.placeOf, "Barrow Deeps")
    equal(W.view.place.biomes.cave, true)
    equal(L.Target(60).zone, 16871)
    equal(Mock.menu(_G.LoadoutLabForeverPlace)[1].text, "The target's: Barrow Deeps (Cavern)")
    equal(chipsOf(ns), "The target's: Barrow Deeps (Cavern)")
    -- the whole raid: the same
    L.SetTargetKey("raid:16871")
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, false)
    equal(W.view.placeOf, "Barrow Deeps")
    equal(Mock.menu(_G.LoadoutLabForeverPlace)[1].text, "The target's: Barrow Deeps (Cavern)")
    -- a raid whose place the other addon does not tell: no place's bonus counts
    Mock.slash("target wild king")
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, false)
    equal(W.view.place, nil)
    equal(W.view.placeOf, "Hyjal Summit")
    equal(Mock.menu(_G.LoadoutLabForeverPlace)[1].text, "The target's: Hyjal Summit (no bonus of a place)")
    -- a biome you pick yourself stands, whatever the target
    pick(Mock.menu(_G.LoadoutLabForeverPlace), "Forest").pick()
    Mock.frame()
    equal(rowOf(ns, "Ring 2").pick.piece.name, "Wood Band")
    equal(W.view.placeOf, nil)
    Mock.slash("place here")
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, false)
    -- an older AKForeverBiomes cannot be asked about an area: none counts, and the menu says why
    api.Area = nil
    Mock.slash("target chillhowl")
    Mock.frame()
    equal(rowOf(ns, "Ring 2").changed, false)
    equal(W.view.place, nil)
    equal(Mock.menu(_G.LoadoutLabForeverPlace)[1].text, "The target's: Barrow Deeps (its place is not told: update AKForeverBiomes)")
    equal(ns.Place.OfArea(16871), false)
    equal(ns.Place.OfArea("x"), nil)
    -- back to 'a boss': where you stand again
    Mock.slash("target boss")
    Mock.frame()
    equal(rowOf(ns, "Ring 2").pick.piece.name, "Wood Band")
    equal(next(ns.errors), nil)
end)

scenario("'tripled in Forest and Grassland areas' is the line's own amount twice more, in the place", function()
    local ns = start()
    local said = ns.Items.ReadLines({
        { leftText = "Jewel of the Guard Captain" },
        { leftText = "Equip: Increases damage and healing done by magical spells and effects by up to 8. This effect is tripled in Forest and Grassland areas." },
    })
    equal(said.flat.spellPower, 8, "always")
    equal(#said.boosts, 1)
    equal(said.boosts[1].unread, nil)
    equal(said.boosts[1].adds.flat.spellPower, 16, "twice more in the place")
    equal(#said.uncounted, 0)
    local twice = ns.Items.ReadLines({ { leftText = "Charm" }, { leftText = "Equip: Healing increased by 11. This effect is doubled in Snowy areas." } })
    equal(twice.boosts[1].adds.flat.healing, 11)
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- Set bonuses (the user, 2026-12-22: "are set bonuses being considered?  i get 44 hp from 2 set pvp
-- bonus and it seems to be ignoring that")
------------------------------------------------------------------------
local function setLines(name, have, total, ...)
    local lines = { name .. " (" .. have .. "/" .. total .. ")", "  A piece of it", "  Another piece of it", " " }
    for _, line in ipairs({ ... }) do
        lines[#lines + 1] = line
    end
    return { lines = lines }
end

scenario("a tooltip's set: its name, how many pieces are on, and each bonus with the pieces it takes", function()
    local ns = start()
    local said = ns.Items.ReadLines({
        { leftText = "Premier General's Ringmail Spaulders" },
        { leftText = "Equip: Increases healing done by spells and effects by up to 23." },
        { leftText = " " },
        { leftText = "Premier General's Earthshaker (2/6)" },
        { leftText = "  Premier General's Ringmail Spaulders" },
        { leftText = " " },
        { leftText = "Set: Increases healing done by spells and effects by up to 44." },
        { leftText = "(4) Set: Improves your chance to get a critical strike by 1%." },
        { leftText = "(6) Set: Your Chain Heal jumps to one more target." },
    })
    check(said.set ~= nil, "a set")
    equal(said.set.name, "Premier General's Earthshaker")
    equal(said.set.have, 2)
    equal(said.set.total, 6)
    equal(#said.set.bonuses, 3)
    equal(said.set.bonuses[1].need, 2, "on already, with two pieces on: it takes two")
    equal(said.set.bonuses[1].guessed, true, "(the words of a bonus that is on do not say how many)")
    equal(said.set.bonuses[1].adds.flat.healing, 44)
    equal(said.set.bonuses[2].need, 4)
    equal(said.set.bonuses[2].guessed, nil)
    equal(said.set.bonuses[2].adds.percent.physCrit, 1)
    equal(said.set.bonuses[3].need, 6)
    equal(said.set.bonuses[3].adds, nil, "words the number does not read")
    equal(said.set.bonuses[3].text, "Your Chain Heal jumps to one more target.")
    equal(said.flat.healing, 23, "the piece's own line alone: a set's bonus is not the piece's")
    equal(#said.uncounted, 0)
    -- a bonus seen once with its number is known by it afterwards, however many pieces are on
    local later = ns.Items.ReadLines({
        { leftText = "Premier General's Ringmail Leggings" },
        { leftText = "Premier General's Earthshaker (5/6)" },
        { leftText = "Set: Increases healing done by spells and effects by up to 44." },
        { leftText = "Set: Improves your chance to get a critical strike by 1%." },
        { leftText = "(6) Set: Your Chain Heal jumps to one more target." },
    })
    equal(later.set.bonuses[2].need, 4, "seen before as '(4) Set:'")
    equal(later.set.bonuses[2].guessed, nil)
    equal(later.set.bonuses[1].need, 2)
    -- a set never seen with fewer pieces on: the first bonus is taken to need two, the next four - never more than are on
    local fresh = ns.Items.ReadLines({
        { leftText = "Helm of Might" },
        { leftText = "Battlegear of Might (3/8)" },
        { leftText = "Set: +40 Attack Power." },
        { leftText = "Set: +10 Strength." },
        { leftText = "(5) Set: +20 Stamina." },
    })
    equal(fresh.set.bonuses[1].need, 2)
    equal(fresh.set.bonuses[2].need, 3, "four are not on: three")
    equal(fresh.set.bonuses[1].adds.flat.ap, 40)
    equal(fresh.set.bonuses[2].adds.flat.str, 10)
    equal(fresh.set.bonuses[3].adds.flat.sta, 20)
    equal(ns.Items.ReadLines({ { leftText = "Plain Helm" }, { leftText = "Equip: +40 Attack Power." } }).set, nil)
    equal(next(ns.errors), nil)
end)

local MIGHT2 = "(2) Set: +40 Attack Power."
local function mightWorld(state, bonus, plain)
    item(state, 1001, "Might Helm", "INVTYPE_HEAD", { [AP] = 20 }, setLines("Battlegear of Might", 0, 8, bonus or MIGHT2))
    item(state, 1002, "Might Chest", "INVTYPE_CHEST", { [AP] = 20 }, setLines("Battlegear of Might", 0, 8, bonus or MIGHT2))
    item(state, 1003, "Plain Helm", "INVTYPE_HEAD", { [AP] = plain or 30 })
    item(state, 1004, "Plain Chest", "INVTYPE_CHEST", { [AP] = plain or 30 })
end

scenario("a set's bonus counts for the set: two pieces that are worth less alone stay on for what they give together", function()
    local ns = start(nil, function(state)
        mightWorld(state)
        Mock.wear(1, 1001)
        Mock.wear(5, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
    end)
    local W = ns.Window
    open()
    local view = W.view
    equal(#view.changes, 0, "20 + 20 + 40 beats 30 + 30")
    equal(#view.sets, 1)
    local set = view.sets[1]
    equal(set.name, "Battlegear of Might")
    equal(set.count, 2)
    equal(set.was, 2)
    equal(set.total, 8)
    equal(set.bonuses[1].need, 2)
    equal(set.bonuses[1].on, true)
    equal(set.bonuses[1].wasOn, true)
    near(set.bonuses[1].score, 40, "attack power, a point each")
    near(view.total, 80, "the pieces and the bonus")
    near(view.currentTotal, 80)
    local summary = Mock.plain(W.Summary(view))
    check(summary:find("Set bonus counted: Battlegear of Might (2).", 1, true), summary)
    check(not Mock.plain(W.Footer(view)):find("Set bonuses are not counted", 1, true), Mock.plain(W.Footer(view)))
    local _, _, _, note = rowOf(ns, "Head")
    check(note:find("holds the bonus of 2 pieces of Battlegear of Might", 1, true), note)
    -- '/ll sets'
    Mock.printed = {}
    Mock.slash("sets")
    check(printed("Battlegear of Might: 2 of 8 in the set"), "the set")
    check(printed("(2) +40 Attack Power. - counted, worth 40"), "its bonus")
    -- the slot's list: a piece has to beat the helm AND the bonus that goes with it
    equal(view.rows[1].setLoss, 40)
    equal(view.rows[2].setLoss, nil, "the neck is no piece of it")
    equal(next(ns.errors), nil)
end)

scenario("a bonus worth less than what the plain pieces add is given up; one piece short of it, the piece that completes it is picked", function()
    -- +10 for the pair against +20 from the plain pieces: the plain ones
    local ns = start(nil, function(state)
        mightWorld(state, "(2) Set: +10 Attack Power.")
        Mock.wear(1, 1001)
        Mock.wear(5, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
    end)
    open()
    local view = ns.Window.view
    equal(#view.changes, 2)
    equal(view.sets[1].count, 0)
    equal(view.sets[1].was, 2)
    equal(view.sets[1].bonuses[1].on, false)
    equal(view.sets[1].bonuses[1].wasOn, true)
    near(view.currentTotal, 50, "what is on: the pieces and their bonus")
    near(view.total, 60)
    near(view.gain, 10, "20 more from the pieces, 10 less from the bonus")
    check(Mock.plain(ns.Window.Summary(view)):find("Set bonus given up: Battlegear of Might (2).", 1, true), Mock.plain(ns.Window.Summary(view)))
    -- one piece on, the other in the bag and worth less alone than the plain chest: it completes the pair
    ns = start(nil, function(state)
        mightWorld(state)
        Mock.wear(1, 1001)
        Mock.wear(5, 1004)
        Mock.carry(0, 1, 1002)
    end)
    open()
    view = ns.Window.view
    equal(rowOf(ns, "Chest").pick.piece.name, "Might Chest", "20 and the pair's 40 against 30")
    equal(rowOf(ns, "Head").changed, false)
    equal(view.sets[1].count, 2)
    equal(view.sets[1].was, 1)
    near(view.gain, 30)
    near(rowOf(ns, "Chest").gain, -10, "the piece alone is worth less: the bonus is the set's")
    check(Mock.plain(ns.Window.Summary(view)):find("Set bonus counted: Battlegear of Might (2).", 1, true), Mock.plain(ns.Window.Summary(view)))
    -- neither on, both in the bag, the plain ones on: both come on together or not at all
    ns = start(nil, function(state)
        mightWorld(state, nil, 35)
        Mock.wear(1, 1003)
        Mock.wear(5, 1004)
        Mock.carry(0, 1, 1001)
        Mock.carry(0, 2, 1002)
    end)
    open()
    view = ns.Window.view
    equal(#view.changes, 2, "40 + 40 for the pair against 70")
    equal(view.sets[1].count, 2)
    near(view.gain, 10)
    -- ... and not when the plain ones are too good for it
    ns = start(nil, function(state)
        mightWorld(state, nil, 45)
        Mock.wear(1, 1003)
        Mock.wear(5, 1004)
        Mock.carry(0, 1, 1001)
        Mock.carry(0, 2, 1002)
    end)
    open()
    equal(#ns.Window.view.changes, 0)
    equal(ns.Window.view.sets[1].count, 0)
    equal(next(ns.errors), nil)
end)

scenario("the pieces that cost least hold a set's bonus; a bonus whose words are not read is said and not counted; a slot's list counts the bonus that would go", function()
    -- three pieces of the set in the bag: the helm and the chest cost 10 each, the gloves 55 - two are enough
    local ns = start(nil, function(state)
        mightWorld(state)
        item(state, 1005, "Might Gloves", "INVTYPE_HAND", { [AP] = 5 }, setLines("Battlegear of Might", 0, 8, MIGHT2))
        item(state, 1006, "Plain Gloves", "INVTYPE_HAND", { [AP] = 60 })
        Mock.wear(1, 1003)
        Mock.wear(5, 1004)
        Mock.wear(10, 1006)
        Mock.carry(0, 1, 1001)
        Mock.carry(0, 2, 1002)
        Mock.carry(0, 3, 1005)
    end)
    open()
    local view = ns.Window.view
    equal(#view.changes, 2)
    equal(rowOf(ns, "Head").pick.piece.name, "Might Helm")
    equal(rowOf(ns, "Chest").pick.piece.name, "Might Chest")
    equal(rowOf(ns, "Hands").pick.piece.name, "Plain Gloves")
    near(view.gain, 20)
    -- words nothing reads: the bonus is on, and worth nothing to the number
    ns = start(nil, function(state)
        mightWorld(state, "(2) Set: Your shouts cost 10 less rage.")
        Mock.wear(1, 1001)
        Mock.wear(5, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
    end)
    open()
    view = ns.Window.view
    equal(#view.changes, 2, "nothing to keep the pair for")
    equal(view.sets[1].bonuses[1].counted, false)
    equal(view.sets[1].bonuses[1].wasOn, true)
    near(view.sets[1].bonuses[1].score, 0)
    check(not Mock.plain(ns.Window.Summary(view)):find("Set bonus", 1, true), Mock.plain(ns.Window.Summary(view)))
    Mock.printed = {}
    Mock.slash("sets")
    check(printed("(2) Your shouts cost 10 less rage. - not counted: words the number does not read"), "said in '/ll sets'")
    ns = start(nil, function(state)
        mightWorld(state, "(2) Set: Your shouts cost 10 less rage.", 5)
        Mock.wear(1, 1001)
        Mock.wear(5, 1002)
    end)
    open()
    check(not Mock.plain(ns.Window.Summary(ns.Window.view)):find("Set bonus", 1, true), "on, and not counted: not named as counted")
    -- the slot's list: a helm has to beat the set's helm and the 40 that go with it
    ns = start(nil, function(state)
        mightWorld(state)
        item(state, 2001, "Bold Helm", "INVTYPE_HEAD", { [AP] = 50 })
        item(state, 2002, "Great Helm", "INVTYPE_HEAD", { [AP] = 70 })
        Mock.wear(1, 1001)
        Mock.wear(5, 1002)
    end)
    gear(ns, { [1] = { entry(2001), entry(2002) } })
    open()
    click(ns, "Head")
    local rows = table.concat(listed(ns), " | ")
    check(rows:find("Great Helm +10", 1, true), rows)
    check(not rows:find("Bold Helm", 1, true), "30 more than the helm alone, 40 less with the bonus: " .. rows)
    equal(ns.UpgradeList.list.setLoss, 40)
    equal(next(ns.errors), nil)
end)

scenario("how many pieces a bonus takes is what any piece's tooltip ever said - not the guess made off a piece that had it on", function()
    local ns = start(nil, function(state)
        -- the helm shows the bonus as on (no number: taken to need two); the chest says it takes three
        item(state, 1001, "Might Helm", "INVTYPE_HEAD", { [AP] = 20 }, setLines("Battlegear of Might", 3, 8, "Set: +40 Attack Power."))
        item(state, 1002, "Might Chest", "INVTYPE_CHEST", { [AP] = 20 }, setLines("Battlegear of Might", 2, 8, "(3) Set: +40 Attack Power."))
        Mock.wear(1, 1001)
        Mock.wear(5, 1002)
    end)
    open()
    local bonus = ns.Window.view.sets[1].bonuses[1]
    equal(bonus.need, 3)
    equal(bonus.guessed, nil)
    equal(bonus.on, false, "two pieces: not enough")
    near(ns.Window.view.total, 40, "the two pieces, and no bonus")
    equal(ns.Items.SetNeed("Battlegear of Might", "+40 Attack Power."), 3)
    equal(ns.Items.SetNeed("Battlegear of Might", "something else"), nil)
    equal(ns.Items.SetNeed(nil, nil), nil)
    equal(next(ns.errors), nil)
end)

scenario("the model's number has a set's bonus in it: what is on is in the sheet already, what comes or goes is added or taken", function()
    local ns = start(nil, function(state)
        enhancement(state)
        mightWorld(state, nil, 100)
        Mock.wear(1, 1001)
        Mock.wear(5, 1002)
        Mock.carry(0, 1, 1003)
        Mock.carry(0, 2, 1004)
    end)
    local W = ns.Window
    open()
    local view = W.view
    check(view.model ~= nil, "the model speaks")
    equal(#view.changes, 2, "100 + 100 against 20 + 20 + 40")
    local function with(overrides)
        local slots = {}
        for slot, pick in pairs(view.result.slots) do
            slots[slot] = pick
        end
        for slot, pick in pairs(overrides) do
            slots[slot] = pick
        end
        return slots
    end
    near(view.measure(with({})), view.model.set, "the picks, measured again")
    near(view.measure(with({ [1] = view.result.current[1], [5] = view.result.current[5] })), view.model.now,
        "what is on: the sheet has the bonus in it already")
    -- the helm alone swapped: 80 attack power more from the piece, 40 less with the bonus that goes;
    -- both swapped: 160 more, the same 40 less
    local half = view.measure(with({ [5] = view.result.current[5] })) - view.model.now
    local whole = view.model.set - view.model.now
    check(whole > 0, "more damage")
    check(math.abs(half / whole - 40 / 120) < 0.01, "a third of it: " .. half / whole)
    equal(view.sets[1].bonuses[1].on, false)
    equal(next(ns.errors), nil)
end)

scenario("the window ends at the consumables: Equip tells on hover what it would change, and the chat what went on", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 2 })
        item(state, 1002, "New Helm", "INVTYPE_HEAD", { [STR] = 9 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    open()
    local view = ns.Window.view
    local button = _G.LoadoutLabForeverEquip
    equal(button:GetText(), "Equip 1")
    -- the summary and the fine print: no longer drawn under the consumables, told by the button
    button:GetScript("OnEnter")(button)
    equal(_G.GameTooltip.owner, button)
    local shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    local summary, footer = Mock.plain(ns.Window.Summary(view)), Mock.plain(ns.Window.Footer(view))
    check(summary:find("1 change", 1, true), summary)
    check(shown:find(summary, 1, true), shown)
    check(shown:find(footer, 1, true), shown)
    equal(#_G.GameTooltip.lines, 2, "the two of them, nothing more")
    -- what a press did: in the chat, the window has no line for it
    Mock.printed = {}
    button:Click()
    equal(Mock.wornId(1), 1002)
    equal(ns.Window.said, "Put on 1 of 1.")
    check(printed("Put on 1 of 1."), "said in the chat")
    Mock.frame()
    Mock.printed = {}
    ns.Window.EquipSlot(1)
    check(printed("Head: what is picked is on already."), "a slot's own press too")
    -- nothing to put on: the button still tells where the set stands
    button = _G.LoadoutLabForeverEquip
    equal(button:GetText(), "Equip")
    button:GetScript("OnEnter")(button)
    check(Mock.plain(table.concat(_G.GameTooltip.lines, "\n")):find("You wear the best you have for this.", 1, true), "said of a set that is on")
    equal(#Mock.errors, 0)
end)

------------------------------------------------------------------------
-- Onyxia and the dungeons as targets (the user, 2026-12-22: "we should also have options to search for
-- ony and all other dungeons based on the location and boss types")
------------------------------------------------------------------------
local function placeData(ns)
    ns.PlaceData = { places = {
        { kind = "raid", name = "Onyxia's Lair", zone = 2159, bosses = { { 1084, "Onyxia", 63, "dragonkin", "g" } } },
        { kind = "dungeon", name = "Low Cave", zone = 2437, levels = { 13, 18 }, bosses = {
            { 430, "Oggleflint", 16, "humanoid", "c", { 2732 } },
            { 431, "Taragaman", 16, false, false },
        } },
        { kind = "dungeon", name = "Test Hold: East", zone = 16554, levels = { 55, 60 }, wing = "east", zones = { 16560 }, bosses = {
            { 3315, "Withermaw", 58, false, false },
            { 3334, "Varrox Bleakhoof", 62, "undead", "c", { 9334 } },
        } },
        { kind = "dungeon", name = "Test Hold: West", zone = 16554, levels = { 56, 60 }, wing = "west", bosses = {
            { 3316, "Impaan", 61, "demon", "g" },
        } },
    } }
end

scenario("Onyxia and the dungeons are targets: under Raids and Dungeons, each place whole and then its bosses", function()
    local ns = reporter()
    local L, W = ns.Loadout, ns.Window
    placeData(ns)
    equal(#L.Bosses(), 22 + 6)
    local menu = Mock.menu(_G.LoadoutLabForeverTarget)
    equal(#menu, 9, "seven targets, Raids, Dungeons")
    equal(menu[8].text, "Raids")
    equal(#menu[8].items, 3)
    local lair = menu[8].items[3]
    equal(lair.text, "Onyxia's Lair")
    equal(#lair.items, 1, "one boss: no line for the raid whole")
    equal(lair.items[1].text, "Onyxia")
    equal(menu[9].text, "Dungeons")
    local low, east, west = menu[9].items[1], menu[9].items[2], menu[9].items[3]
    equal(low.text, "|cff808080Low Cave (13-18)|r", "not for a level 60: dimmed")
    equal(east.text, "Test Hold: East (55-60)")
    equal(west.text, "Test Hold: West (56-60)")
    equal(low.items[1].text, "The whole dungeon")
    equal(low.items[2].text, "Oggleflint")
    equal(east.items[3].text, "Varrox Bleakhoof")
    -- a boss of a dungeon: its level against yours, its kind, a minute's fight
    east.items[3].pick()
    Mock.frame()
    local spec = L.Target(60)
    equal(spec.key, "enc:3334")
    equal(spec.raid, "Test Hold: East")
    equal(spec.zone, 16554)
    equal(spec.zones[2], 16560)
    equal(spec.dungeon, true)
    equal(spec.offset, 2, "62 against 60")
    equal(L.Target(58).offset, 3, "no more than three: what the model knows")
    equal(spec.kind, "undead")
    equal(spec.kindFrom, "c")
    equal(spec.fight, 60, "a dungeon boss: a minute where nothing says otherwise")
    equal(spec.fightFrom, "preset")
    equal(W.TopWords().target, "Varrox Bleakhoof - Test Hold: East")
    equal(Mock.menu(_G.LoadoutLabForeverTarget)[9].items[2].items[3].selected, true)
    L.SetTargetKey("enc:3315")
    equal(L.Target(60).offset, 0, "58 against 60: never below your own level")
    equal(L.Target(60).kind, nil)
    L.SetTargetKey("enc:1084")
    spec = L.Target(60)
    equal(spec.offset, 3)
    equal(spec.kind, "dragonkin")
    equal(spec.kindFrom, "g")
    equal(spec.fight, 180, "a raid's boss: three minutes, as before")
    equal(spec.dungeon, nil)
    L.SetTargetKey("enc:3349")
    equal(L.Target(60).offset, 3, "a raid boss with no level told: three above, as before")
    -- the wings of one place are places of their own
    equal(L.SetTargetKey("raid:16554:east"), true)
    spec = L.Target(60)
    equal(spec.label, "Test Hold: East, the whole dungeon")
    equal(spec.whole, true)
    equal(spec.dungeon, true)
    Mock.frame()
    equal(W.TopWords().target, "Test Hold: East - the whole dungeon")
    equal(#W.view.raid.bosses, 2)
    equal(W.view.raid.kind, "dungeon")
    equal(W.view.raid.groups, 2, "two bosses of another level and kind: two sums")
    equal(L.SetTargetKey("raid:16554:west"), true)
    equal(L.SetTargetKey("raid:16554"), false, "no place of that key")
    -- by a part of its name
    Mock.printed = {}
    Mock.slash("target oggle")
    equal(L.TargetKey(), "enc:430")
    check(printed("Counted as Humanoids: Classic's kind for it, not checked on Forever."), "said where the kind comes from")
    Mock.slash("target low cave")
    equal(L.TargetKey(), "raid:2437")
    check(printed("Against Low Cave, the whole dungeon: "), "the command says whom")
    Mock.printed = {}
    Mock.slash("target onyxia")
    check(printed("Counted as Dragonkin: the game's own word for it."), "proven")
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

scenario("a boss's kind is what the set is against - unless you chose one; a kind the game says at the pull is kept", function()
    local ns, state = start(nil, function(state)
        item(state, 1001, "Plain Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
        item(state, 1002, "Seal of the Dawn", "INVTYPE_TRINKET", {}, { lines = { "Equip: +81 Attack Power when fighting Undead." } })
        item(state, 1003, "Small Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 5 })
        Mock.wear(13, 1001)
        Mock.carry(0, 1, 1002)
        Mock.carry(0, 2, 1003)
    end)
    local L, W = ns.Loadout, ns.Window
    placeData(ns)
    open()
    equal(W.view.against, nil)
    local row, what = rowOf(ns, "Trinket 2")
    equal(what, "Small Charm", "against anything the Seal counts for nothing")
    equal(L.AgainstFor(), nil)
    -- an Undead boss: the Seal
    L.SetTargetKey("enc:3334")
    Mock.frame()
    local kind, from = L.AgainstFor()
    equal(kind, "undead")
    equal(from, "c")
    equal(W.view.against, "undead")
    equal(W.view.againstFrom, "c")
    row, what = rowOf(ns, "Trinket 2")
    equal(what, "Seal of the Dawn")
    equal(row.pick and row.pickScore, 81)
    equal(chipsOf(ns), "vs Undead (the target's)")
    equal(W.chips.against.tinted, nil, "not your choice: not lit")
    equal(L.AgainstChoices()[1].text, "Undead (the target's)")
    -- your own choice goes before the boss's
    L.SetAgainst("demon")
    Mock.frame()
    kind, from = L.AgainstFor()
    equal(kind, "demon")
    equal(from, nil)
    equal(W.view.against, "demon")
    equal(chipsOf(ns), "vs Demons")
    equal(L.AgainstChoices()[1].text, "Anything")
    row, what = rowOf(ns, "Trinket 2")
    equal(what, "Small Charm")
    Mock.printed = {}
    Mock.slash("target varrox")
    check(not printed("Counted as"), "the kind counted is your own choice: the boss's is not said")
    L.SetAgainst("any")
    Mock.printed = {}
    Mock.slash("target varrox")
    check(printed("Counted as Undead: Classic's kind for it, not checked on Forever."), "said again")
    -- a boss of no known kind: anything
    L.SetTargetKey("enc:3315")
    Mock.frame()
    equal(L.AgainstFor(), nil)
    equal(chipsOf(ns), "")
    row, what = rowOf(ns, "Trinket 2")
    equal(what, "Small Charm")
    -- the game says its kind as the fight begins: kept, for good
    _G.UnitCreatureType = function(unit) return unit == "boss1" and "Undead" or nil end
    Mock.fire("ENCOUNTER_START", 3315, "Withermaw", 1, 5)
    Mock.frame()
    equal(ns.db.bossKinds[3315], "undead")
    kind, from = L.AgainstFor()
    equal(kind, "undead")
    equal(from, "seen")
    row, what = rowOf(ns, "Trinket 2")
    equal(what, "Seal of the Dawn")
    -- a word the addon may not read, or does not know, or a fight that is no boss of the list: nothing
    _G.UnitCreatureType = function() return Mock.secret("Demon") end
    Mock.fire("ENCOUNTER_START", 3316, "Impaan", 1, 5)
    _G.UnitCreatureType = function() return "Critter" end
    Mock.fire("ENCOUNTER_START", 431, "Taragaman", 1, 5)
    _G.UnitCreatureType = function() return "Demon" end
    Mock.fire("ENCOUNTER_START", 77777, "Somebody", 1, 5)
    equal(ns.db.bossKinds[3316], nil)
    equal(ns.db.bossKinds[431], nil)
    equal(ns.db.bossKinds[77777], nil)
    -- the fight's other id is the same boss
    L.SetTargetKey("enc:3334")
    Mock.fire("ENCOUNTER_START", 9334, "Varrox Bleakhoof", 1, 5)
    equal(ns.db.bossKinds[3334], "demon", "said under the other id: kept under the boss's own")
    equal(L.Target(60).kind, "demon")
    equal(L.Target(60).kindFrom, "seen")
    state.now = state.now + 47
    Mock.fire("ENCOUNTER_END", 9334, "Varrox Bleakhoof", 1, 5, 1)
    Mock.frame()
    equal(L.Kills(3334)[1], 47, "and its kill is the boss's")
    equal(L.Target(60).fight, 47)
    equal(L.Target(60).fightFrom, "kills")
    _G.UnitCreatureType = nil
    equal(#Mock.violations, 0)
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

scenario("a dungeon whole: a boss of another kind is another sum, and what only counts against it is a swap", function()
    local ns = start(nil, function(state)
        enhancement(state)
        item(state, 1001, "Plain Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
        item(state, 1004, "Other Charm", "INVTYPE_TRINKET", { ITEM_MOD_ATTACK_POWER_SHORT = 20 })
        item(state, 1002, "Seal of the Dawn", "INVTYPE_TRINKET", {}, { lines = { "Equip: +81 Attack Power when fighting Undead." } })
        Mock.wear(13, 1001)
        Mock.wear(14, 1004)
        Mock.carry(0, 1, 1002)
    end)
    local L, W = ns.Loadout, ns.Window
    placeData(ns)
    L.SetTargetKey("raid:16554:east")
    open()
    local view = W.view
    equal(view.raid.name, "Test Hold: East")
    equal(view.raid.groups, 2)
    local withermaw, varrox = bossIn(view, "Withermaw"), bossIn(view, "Varrox Bleakhoof")
    equal(withermaw.fight, 60)
    equal(#withermaw.swaps, 0, "nothing of his own kind to swap for")
    equal(#varrox.swaps, 1)
    equal(varrox.swaps[1].to.piece.name, "Seal of the Dawn")
    equal(view.raid.used, 1)
    -- your own choice of a kind is every boss's: nothing to swap for
    L.SetAgainst("demon")
    Mock.frame()
    equal(#bossIn(W.view, "Varrox Bleakhoof").swaps, 0, "against Demons the Seal counts for nothing")
    equal(W.view.raid.used, 0)
    L.SetAgainst("any")
    Mock.frame()
    equal(#bossIn(W.view, "Varrox Bleakhoof").swaps, 1)
    -- the place is the dungeon's, by any of the areas its gear is listed under
    _G.AKForeverBiomesAPI = biomes({ mountain = true }, {})
    _G.AKForeverBiomesAPI.Area = function(area)
        return area == 16560 and { biomes = { snowy = true }, zones = {} } or nil
    end
    local place, whose = L.PlaceFor("here")
    equal(whose, "Test Hold: East")
    equal(place and place.biomes.snowy, true, "told under the second area")
    _G.AKForeverBiomesAPI.Area = function(area)
        return area == 16554 and { biomes = { mountain = true }, zones = {} } or nil
    end
    place = L.PlaceFor("here")
    equal(place and place.biomes.mountain, true, "told under the first: the second's silence takes nothing back")
    check(L.PlaceChoices()[1].text:find("The target's: Test Hold: East (", 1, true), L.PlaceChoices()[1].text)
    _G.AKForeverBiomesAPI = nil
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

scenario("the shipped list of places loads: Onyxia and the dungeons, every boss fight once", function()
    local ns = reporter()
    local holder = {}
    local chunk = assert(loadfile("Data/Places.lua", "t", {}))
    chunk("LoadoutLabForever", holder)
    ns.PlaceData = holder.PlaceData
    local L = ns.Loadout
    local raids, dungeons, bosses, kinds, seen = 0, 0, 0, 0, {}
    for _, place in ipairs(L.Raids()) do
        raids = raids + (place.kind == "raid" and 1 or 0)
        dungeons = dungeons + (place.kind == "dungeon" and 1 or 0)
        check(#place.bosses > 0, place.name)
        for _, boss in ipairs(place.bosses) do
            bosses = bosses + 1
            check(not seen[boss.key], "twice: " .. boss.key)
            seen[boss.key] = true
            if boss.dungeon then
                check(type(place.levels) == "table" and type(place.levels[1]) == "number", place.name .. " has levels")
            end
            if boss.type then
                kinds = kinds + 1
                check(L.KIND_BY_WORD[boss.type] == boss.type, boss.name .. ": " .. tostring(boss.type))
                check(boss.typeFrom == "g" or boss.typeFrom == "c", boss.name)
            end
        end
    end
    equal(raids, 3, "Hyjal Summit, Barrow Deeps, Onyxia's Lair")
    equal(dungeons, 35)
    equal(bosses, 22 + 215)
    check(kinds >= 160, "most have a kind: " .. kinds)
    equal(L.SetTargetKey("enc:1084"), true)
    equal(L.Target(60).label, "Onyxia")
    equal(L.Target(60).kind, "dragonkin")
    equal(L.SetTargetKey("raid:2557:north"), true)
    equal(L.Target(60).label, "Dire Maul: North, the whole dungeon")
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- "Drops here" (the user, 2026-12-22: "let's brainstorm a way to show: upgrades IN this
-- dungeon/instance/raid" - his pick: one list, a chip under the target's row)
------------------------------------------------------------------------
local function hereWorld()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Helm", "INVTYPE_HEAD", { [STR] = 10 })
        item(state, 1002, "Old Gloves", "INVTYPE_HAND", { [STR] = 5 })
        item(state, 1003, "Old Ring", "INVTYPE_FINGER", { [STR] = 2 })
        item(state, 2001, "Bleakhoof Helm", "INVTYPE_HEAD", { [STR] = 30 })
        item(state, 2002, "Helm of Elsewhere", "INVTYPE_HEAD", { [STR] = 90 })
        item(state, 2003, "Weak Helm", "INVTYPE_HEAD", { [STR] = 4 })
        item(state, 3001, "Impaan's Grips", "INVTYPE_HAND", { [STR] = 40 })
        item(state, 3002, "Hold Mitts", "INVTYPE_HAND", { [STR] = 9 })
        item(state, 4001, "Hold Band", "INVTYPE_FINGER", { [STR] = 8 })
        item(state, 4002, "Standing Band", "INVTYPE_FINGER", { [STR] = 50 },
            { lines = { { left = "Requires The Watchers - Revered", red = true } } })
        Mock.wear(1, 1001)
        Mock.wear(10, 1002)
        Mock.wear(11, 1003)
    end)
    gear(ns, {
        [1] = {
            entry(2001, { kind = "d", name = 1, zone = 16554, marks = "b" }),
            entry(2002, { kind = "d", name = 4, zone = 796 }),                  -- another place's
            entry(2003, { kind = "d", name = 1, zone = 16554 }),                -- here, and no better
        },
        [10] = {
            entry(3001, { kind = "d", name = 2, zone = 16554 }),                -- the other wing's boss
            entry(3002, { kind = "d", name = 3, zone = 16560 }),                -- trash, under the place's second area
        },
        [11] = {
            entry(4001, { kind = "q", name = 5, zone = 16554 }),
            entry(4002, { kind = "v", name = 6, zone = 16554 }),                -- here, behind a standing
        },
    }, { "Varrox Bleakhoof", "Impaan", "Trash", "Scarlet Commander Mograine", "A Band for the Hold", "The Watchers" },
        { [16554] = "Test Hold", [16560] = "Test Hold", [796] = "Scarlet Monastery" })
    placeData(ns)
    return ns
end

scenario("with a place as the target, 'Drops here' lists what the place has that beats your set: every slot, the biggest gain first", function()
    local ns = hereWorld()
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    open()
    local chip = _G.LoadoutLabForeverHere
    equal(chip:IsShown(), false, "no place is the target: nothing to list")
    equal(W.TopWords().here, nil)
    equal(L.Here(), nil)
    L.SetTargetKey("raid:16554:east")
    Mock.frame()
    equal(chip:IsShown(), true)
    equal(W.TopWords().here, "Drops here")
    equal(chipsOf(ns), "Swaps ∞", "a button of its own, not one of the things you set")
    local here = L.Here()
    equal(here.name, "Test Hold: East")
    equal(here.zones[16554], true)
    equal(here.zones[16560], true)
    equal(here.others["impaan"], true, "a boss of the other wing: his drops are not here")
    equal(here.others["varrox bleakhoof"], nil)
    equal(here.others["oggleflint"], nil, "a boss of another place altogether is nothing to it")
    -- the list, as the numbers
    local lists, before = U.stats.lists, U.last
    local list = U.Here(W.view, here)
    equal(U.last, before, "the slots' own record is left as it was")
    equal(U.Here(W.view, nil).why, "No raid or dungeon is the target.")
    equal(#list.rows, 4)
    equal(list.rows[1].piece.name, "Standing Band")
    equal(list.rows[1].locked, true, "behind a standing: grey, in its place by what it gains - as in a slot's own list")
    equal(list.rows[2].piece.name, "Bleakhoof Helm")
    equal(list.rows[2].slot, 1)
    equal(list.rows[2].slotName, "Head")
    near(list.rows[2].gain, 40)
    equal(list.rows[3].piece.name, "Hold Band")
    near(list.rows[3].gain, 16, "once, though two fingers could take it")
    equal(list.rows[3].slot, 11)
    equal(list.rows[4].piece.name, "Hold Mitts")
    near(list.rows[4].gain, 8)
    equal(list.locked, 1)
    equal(list.better, 3)
    equal(U.HereStatus(list, "attack power"), "3 upgrades drop in Test Hold: East, in attack power. 1 more in grey: not yours to get yet.")
    check(U.stats.lists > lists, "made of the slots' own lists")
    -- the panel
    check(not ns.UpgradeList.IsShown())
    chip:Click()
    check(ns.UpgradeList.IsShown(), "the list is up")
    equal(ns.UpgradeList.slot, "here")
    equal(ns.UpgradeList.Title(), "Drops in Test Hold: East")
    local rows = listed(ns)
    equal(#rows, 4)
    check(rows[1]:find("Standing Band +100 Ring 1 - Vendor: The Watchers, Test Hold - needs ", 1, true), rows[1])
    equal(rows[2], "Bleakhoof Helm +40 Head - Dungeon: Varrox Bleakhoof, Test Hold")
    equal(rows[3], "Hold Band +16 Ring 1 - Quest: A Band for the Hold, Test Hold")
    equal(rows[4], "Hold Mitts +8 Hands - Dungeon: Trash, Test Hold")
    equal(ns.UpgradeList.StatusText(), "3 upgrades drop in Test Hold: East, in attack power. 1 more in grey: not yours to get yet.")
    equal(_G.LoadoutLabForeverUpgradesMode:IsShown(), false, "no enchants of a place")
    equal(_G.LoadoutLabForeverUpgradesLower:IsShown(), false)
    equal(_G.LoadoutLabForeverUpgradesFrom:IsShown(), false)
    -- the other wing: its own boss's drops, not this one's
    L.SetTargetKey("enc:3316")
    Mock.frame()
    equal(ns.UpgradeList.Title(), "Drops in Test Hold: West", "a boss of the place: the place's drops")
    rows = listed(ns)
    equal(#rows, 3, "the bands too; the trash under the east wing's second area is not listed here")
    equal(rows[2], "Impaan's Grips +70 Hands - Dungeon: Impaan, Test Hold")
    equal(rows[3], "Hold Band +16 Ring 1 - Quest: A Band for the Hold, Test Hold")
    -- a slot's own list takes the panel, with its buttons back; the chip brings the place's list again
    click(ns, "Head")
    equal(ns.UpgradeList.slot, 1)
    equal(_G.LoadoutLabForeverUpgradesMode:IsShown(), true)
    equal(_G.LoadoutLabForeverUpgradesLower:IsShown(), true)
    chip:Click()
    equal(ns.UpgradeList.slot, "here")
    chip:Click()
    check(not ns.UpgradeList.IsShown(), "the same click again closes it")
    -- in the chat
    Mock.printed = {}
    Mock.slash("drops")
    check(printed("Drops in Test Hold: West that beat your set: 2"), "the head")
    check(printed("(grey) Standing Band (Ring 1)"), "what is not yours to get yet is said as such")
    check(printed("+70  Impaan's Grips (Hands) - Dungeon: Impaan, Test Hold"), "a line a piece")
    -- no place: the chip goes, and so does its list
    chip:Click()
    check(ns.UpgradeList.IsShown())
    L.SetTargetKey("boss")
    Mock.frame()
    equal(chip:IsShown(), false)
    check(not ns.UpgradeList.IsShown(), "nothing to list of no place")
    Mock.printed = {}
    Mock.slash("drops")
    check(printed("No raid or dungeon is the target"), "said so")
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

scenario("'Drops here' with nothing better, and with no list of gear", function()
    local ns = hereWorld()
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    L.SetTargetKey("raid:2437")
    open()
    local list = U.Here(W.view, L.Here())
    equal(#list.rows, 0)
    equal(U.HereStatus(list, "attack power"), "Nothing that drops in Low Cave beats your set.")
    equal(U.Here(nil, L.Here()).why, "The set has not been worked out yet.")
    ns.GearData = nil
    U.Forget()
    Mock.frame()
    W.Refresh()
    Mock.frame()
    equal(_G.LoadoutLabForeverHere:IsShown(), false, "this build has no list of gear: no button")
    equal(U.Here(W.view, L.Here()).why, "This build has no list of gear.")
    equal(next(ns.errors), nil)
end)

scenario("the bosses of a dungeon are one sum where the model sees them alike: the same levels above you, the same kind counted", function()
    local ns = reporter()
    local L, W = ns.Loadout, ns.Window
    local function groups(bosses)
        ns.PlaceData = { places = { { kind = "dungeon", name = "Sum Hall", zone = 16554, levels = { 55, 60 }, bosses = bosses } } }
        L.SetTargetKey("raid:16554")
        Mock.frame()
        return W.view.raid.groups
    end
    equal(groups({ { 9001, "One", 58, "undead", "c" }, { 9002, "Two", 60, "undead", "c" } }), 1, "58 and 60 against a level 60: both no levels above")
    equal(groups({ { 9001, "One", 60, "undead", "c" }, { 9002, "Two", 62, "undead", "c" }, { 9003, "Three", 62, "undead", "c" } }), 2, "two levels above: another sum")
    equal(groups({ { 9001, "One", 60, "undead", "c" }, { 9002, "Two", 60, "demon", "c" }, { 9003, "Three", 60, false, false } }), 3, "each kind its own")
    L.SetAgainst("beast")
    Mock.frame()
    equal(W.view.raid.groups, 1, "a kind of your own choosing is every boss's: one sum")
    L.SetAgainst("any")
    equal(next(ns.errors), nil)
end)

scenario("a shield of the place that is only shown in the off hand's list because it is a shield is no upgrade, and a branch is its own under each parent", function()
    local ns = start(nil, function(state)
        item(state, 1001, "Old Tome", "INVTYPE_HOLDABLE", { [STR] = 10 })
        item(state, 1002, "Old Mace", "INVTYPE_WEAPONMAINHAND", { [STR] = 1 })
        item(state, 5001, "Hold Shield", "INVTYPE_SHIELD", { [STR] = 3 })
        Mock.wear(16, 1002)
        Mock.wear(17, 1001)
    end)
    gear(ns, { [14] = { entry(5001, { kind = "d", name = 1, zone = 16554, sub = 6 }) } }, { "Withermaw" }, { [16554] = "Test Hold" })
    placeData(ns)
    ns.Loadout.SetTargetKey("raid:16554:east")
    open()
    local off = ns.Upgrades.List(ns.Window.view, 17, nil, false)
    equal(#off.rows, 1, "the off hand's own list shows the best shield though it loses")
    equal(off.rows[1].loses, true)
    equal(#ns.Upgrades.Here(ns.Window.view, ns.Loadout.Here()).rows, 0, "what loses is no upgrade of the place")
    -- the menu: a name under two parents is two branches
    local dropdown = ns.Window.Menu("LoadoutLabForeverTestMenu", 100, function()
        return { { key = 1, text = "one", under = { "A", "X" } }, { key = 2, text = "two", under = { "B", "X" } }, { key = 3, text = "three", under = "A" } }
    end, function() return 2 end, function() end)
    local menu = Mock.menu(dropdown)
    equal(#menu, 2)
    equal(menu[1].text, "A")
    equal(menu[1].items[1].text, "X")
    equal(menu[1].items[1].items[1].text, "one")
    equal(menu[1].items[2].text, "three", "a plain name is a path of one")
    equal(menu[2].items[1].text, "X")
    equal(menu[2].items[1].items[1].text, "two")
    equal(menu[2].items[1].items[1].selected, true)
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- A level to stop at (the user, 2026-12-22: "can we allow a 'max level' for <60 so that twinks aren't seeing
-- lvl 20 gear or something. maybe a way to show nothing overleveled")
------------------------------------------------------------------------
scenario("below the highest level you can set a max level: nothing that needs more is listed, not even in grey", function()
    local function later(level)
        return { minLevel = level, lines = { { left = "Requires Level " .. level, red = true } } }
    end
    local ns = start({ level = 19 }, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 10 })
        item(state, 1002, "Own Helm For 21", "INVTYPE_HEAD", { [AP] = 25 }, later(21))
        item(state, 2001, "Helm Now", "INVTYPE_HEAD", { [AP] = 20 }, { minLevel = 19 })
        item(state, 2002, "Helm At 20", "INVTYPE_HEAD", { [AP] = 40 }, later(20))
        item(state, 2003, "Helm At 24", "INVTYPE_HEAD", { [AP] = 50 }, later(24))
        item(state, 2004, "Helm Of A Quest At 22", "INVTYPE_HEAD", { [AP] = 30 })
        item(state, 2005, "Helm At 27", "INVTYPE_HEAD", { [AP] = 60 }, later(27))
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    local L, W = ns.Loadout, ns.Window
    gear(ns, { [1] = {
        entry(2001, { need = 19 }), entry(2002, { need = 20 }), entry(2003, { need = 24 }),
        entry(2004, { kind = "q", get = 22 }), entry(2005, { need = 27 }),
    } })
    ns.cdb.upgradeLower = nil -- (your own pieces are listed too)
    open()
    click(ns, "Head")
    local function names()
        local out = {}
        for _, row in ipairs(ns.UpgradeList.list.rows) do
            out[#out + 1] = row.piece.name .. (row.locked and " (grey)" or "")
        end
        return table.concat(out, " / ")
    end
    -- nothing set: the next five levels, in grey
    equal(L.CanCapLevel(), true)
    equal(L.MaxLevel(), nil)
    equal(names(), "Helm At 24 (grey) / Helm At 20 (grey) / Helm Of A Quest At 22 (grey) / Own Helm For 21 (grey) / Helm Now / Worn Helm")
    equal(chipsOf(ns), "")
    check(pick(Mock.menu(_G.LoadoutLabForeverAdd), "Max level") ~= nil, "offered under '+'")
    -- your own level: nothing overleveled, and the game is not asked about it
    Mock.printed = {}
    Mock.slash("maxlevel 19")
    Mock.frame()
    equal(L.MaxLevel(), 19)
    equal(ns.cdb.maxLevel, 19, "kept with the character")
    equal(names(), "Helm Now / Worn Helm")
    equal(ns.UpgradeList.list.looked, 1)
    equal(chipsOf(ns), "Max level 19")
    equal(_G.LoadoutLabForeverMaxLevel:GetText(), "19")
    check(printed("Nothing that needs more than level 19 is listed."), "said")
    -- a level ahead of you: up to it in grey - further than the five levels, or less far
    L.SetMaxLevel(22)
    Mock.frame()
    equal(names(), "Helm At 20 (grey) / Helm Of A Quest At 22 (grey) / Own Helm For 21 (grey) / Helm Now / Worn Helm")
    L.SetMaxLevel(27)
    Mock.frame()
    equal(names(), "Helm At 27 (grey) / Helm At 24 (grey) / Helm At 20 (grey) / Helm Of A Quest At 22 (grey) / Own Helm For 21 (grey) / Helm Now / Worn Helm")
    -- one below your own is your own; what is no level is refused
    equal(L.SetMaxLevel(5), true)
    Mock.frame()
    equal(names(), "Helm Now / Worn Helm")
    equal(L.SetMaxLevel(0), false)
    equal(L.SetMaxLevel(19.5), false)
    equal(L.SetMaxLevel("19"), false)
    equal(L.MaxLevel(), 5)
    equal(L.SetMaxLevel(99), true)
    equal(L.MaxLevel(), 60, "no higher than the highest there is")
    -- typed in the chip; its x takes it back
    local box = _G.LoadoutLabForeverMaxLevel
    box:SetText("20")
    box:GetScript("OnEnterPressed")(box)
    Mock.frame()
    equal(L.MaxLevel(), 20)
    equal(names(), "Helm At 20 (grey) / Helm Now / Worn Helm")
    Mock.printed = {}
    Mock.slash("maxlevel off")
    Mock.frame()
    equal(L.MaxLevel(), nil)
    equal(ns.cdb.maxLevel, nil)
    check(printed("up to five levels above yours"), "back to the five levels")
    equal(names(), "Helm At 24 (grey) / Helm At 20 (grey) / Helm Of A Quest At 22 (grey) / Own Helm For 21 (grey) / Helm Now / Worn Helm")
    Mock.printed = {}
    Mock.slash("maxlevel many")
    check(printed("'/ll maxlevel <level>' or '/ll maxlevel off'"), "how")
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

scenario("at the highest level there is no max level to set", function()
    local ns = reporter()
    local L = ns.Loadout
    equal(L.CanCapLevel(), false)
    ns.cdb.maxLevel = 19 -- (kept from the days below it)
    equal(L.MaxLevel(), nil, "nothing is above you: it does nothing")
    equal(L.SetMaxLevel(40), false)
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        check(entry.text ~= "Max level", "not offered")
    end
    Mock.frame()
    check(not chipsOf(ns):find("Max level", 1, true), chipsOf(ns))
    Mock.printed = {}
    Mock.slash("maxlevel 19")
    check(printed("You are at the highest level"), "said")
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- World buffs (the user, 2026-12-22: "can you specify with specific world buffs too, for dps calcualtions
-- (works in dungeons not raids)" - his picks: a tick per buff; read in game, Classic's numbers until then)
------------------------------------------------------------------------
local ONY_TEXT = "Increases critical chance of spells and attacks by 4%, increases Attack Power by 200, and increases spell damage and healing by up to 60. Lasts 2 hrs. No effect while in a raid instance."
local buffReads = 0
local function buffTexts(texts)
    local real = _G.C_Spell.GetSpellDescription
    _G.C_Spell.GetSpellDescription = function(id)
        if texts[id] ~= nil then
            buffReads = buffReads + 1
            return texts[id]
        end
        return real(id)
    end
end

scenario("a world buff's own words are read into what it gives", function()
    local ns = reporter()
    local B = ns.WorldBuffs
    local ony = B.Parse(ONY_TEXT)
    equal(ony.percent.physCrit, 4)
    equal(ony.percent.spellCrit, 4)
    equal(ony.flat.ap, 200)
    equal(ony.flat.spellPower, 60)
    local rend = B.Parse("Increases hitpoints by 300. 15% haste to all spells and attacks. 10 mana regen every 5 seconds. No effect while in a raid instance.")
    equal(rend.flat.health, 300)
    equal(rend.percent.physHaste, 15)
    equal(rend.percent.spellHaste, 15)
    equal(rend.flat.mp5, 10)
    local flower = B.Parse("Increases chance for a melee, ranged, or spell critical by 5% and all attributes by 15. No effect while in a raid instance.")
    equal(flower.percent.physCrit, 5)
    equal(flower.percent.spellCrit, 5)
    equal(flower.flat.str, 15)
    equal(flower.flat.spi, 15)
    equal(next(flower.of), nil)
    local savvy = B.Parse("Chance for a critical hit with all spells and attacks increased by 3%. No effect while in a raid instance.")
    equal(savvy.percent.physCrit, 3)
    equal(savvy.percent.spellCrit, 3)
    local old = B.Parse("Chance for a critical hit with a spell increased by 3%.")
    equal(old.percent.spellCrit, 3)
    equal(old.percent.physCrit, nil)
    equal(B.Parse("Attack power increased by 200.").flat.ap, 200)
    equal(B.Parse("Increases the melee attack speed by 15%.").percent.physHaste, 15)
    equal(B.Parse("Increases damage by 10%. No effect while in a raid instance.").damage, 10)
    equal(B.Parse("Increases agility by 10%. No effect while in a raid instance.").of.agi, 10)
    equal(B.Parse("Increases intelligence by 10%.").of.int, 10)
    equal(B.Parse("Overall Stamina increased by 15%.").of.sta, 15)
    local spirit = B.Parse("Increases movement speed by 10% and all stats by 15% for 2 hours.")
    equal(spirit.of.str, 15)
    equal(spirit.of.spi, 15)
    equal(next(spirit.flat), nil, "a per cent of every stat is no fifteen points of each")
    equal(B.Parse("Increases armor by 10%."), nil, "nothing the number counts")
    equal(B.Parse(""), nil)
    equal(B.Parse(nil), nil)
    equal(B.Parse(Mock.secret()), nil)
    -- in words
    equal(ns.Window.BuffEffects(ony), "+200 attack power, +60 spell damage and healing, 4% crit, 4% spell crit")
    equal(ns.Window.BuffEffects(flower), "+15 all stats, 5% crit, 5% spell crit")
    equal(ns.Window.BuffEffects(B.Find("moldar").classic), "15% more Stamina")
    equal(ns.Window.BuffEffects(B.Find("sayge-damage").classic), "10% more damage")
    equal(#B.LIST, 12)
    equal(#Mock.violations, 0)
end)

scenario("a world buff you tick is in the number - by Classic's amounts until the game gives its own words - and never twice", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    placeData(ns)
    local asks = {}
    _G.C_Spell.RequestLoadSpellData = function(id) asks[#asks + 1] = id end
    local base = W.view.model
    local ap, crit, spellCrit, nature, now = base.state.ap, base.state.crit, base.state.spellCrit, base.state.spellPower.nature, base.now
    equal(#base.buffs.rows, 0)
    equal(base.buffs.outputs, nil)
    equal(W.BuffLines(base.buffs), nil)
    equal(chipsOf(ns), "")
    -- ticked: Classic's amounts, and the game is asked for the buff's own words
    equal(B.Set("ony", true), true)
    Mock.frame()
    local with = W.view.model
    near(with.state.ap - ap, 140)
    near(with.state.crit - crit, 5)
    near(with.state.spellCrit - spellCrit, 10)
    check(with.now > now, "more damage with it")
    equal(#with.buffs.rows, 1)
    equal(with.buffs.rows[1].key, "ony")
    equal(with.buffs.rows[1].sign, 1)
    equal(with.buffs.rows[1].from, "classic")
    equal(with.buffs.rows[1].picked, true)
    equal(with.buffs.counted, 1)
    equal(ns.cdb.worldBuffs.ony, true, "kept with the character")
    equal(chipsOf(ns), "World: +Ony", "counted though it is not on you: a what-if, marked")
    equal(W.chips.buffs.tinted, "lit")
    equal(table.concat(asks, " "), "22888", "asked once")
    equal(table.concat(W.BuffLines(with.buffs), " "), "World buffs counted: Ony. By Classic's numbers - the game has not given its own words yet: Ony.")
    W.Refresh()
    Mock.frame()
    equal(#asks, 1, "worked out again: not asked again")
    -- the game answers: its words stand from then on
    buffTexts({ [22888] = ONY_TEXT })
    local computes = L.stats.computes
    Mock.fire("SPELL_DATA_LOAD_RESULT", 22888, true)
    Mock.frame()
    check(L.stats.computes > computes, "worked out again")
    with = W.view.model
    near(with.state.ap - ap, 200)
    near(with.state.crit - crit, 4)
    near(with.state.spellCrit - spellCrit, 4)
    near(with.state.spellPower.nature - nature, 60)
    equal(with.buffs.rows[1].from, "game")
    equal(table.concat(W.BuffLines(with.buffs), " "), "World buffs counted: Ony.")
    local reads = buffReads
    W.Refresh()
    Mock.frame()
    equal(buffReads, reads, "read once: the game's words are kept")
    computes = L.stats.computes
    Mock.fire("SPELL_DATA_LOAD_RESULT", 22888, true)
    Mock.fire("SPELL_DATA_LOAD_RESULT", 4242, true)
    Mock.fire("SPELL_DATA_LOAD_RESULT", Mock.secret(), true)
    Mock.frame()
    equal(L.stats.computes, computes, "told once: nothing more to work out")
    check(ns.Feedback.Text(L.Compute()):find("World buffs counted: Ony.", 1, true), "in the report")
    -- on you: it is in the sheet already - ticked or not
    state.auras = { "Rallying Cry of the Dragonslayer" }
    W.Refresh()
    Mock.frame()
    with = W.view.model
    near(with.state.ap, ap, "not a second time")
    equal(with.buffs.rows[1].sign, 0)
    equal(with.buffs.rows[1].on, true)
    equal(with.buffs.counted, 0)
    equal(W.BuffLines(with.buffs), nil, "as the sheet has it: nothing to say")
    -- (and one that is on you by Classic's numbers is no line either: nothing was done by them)
    state.auras[2] = "Warchief's Blessing"
    W.Refresh()
    Mock.frame()
    equal(W.view.model.buffs.rows[2].from, "classic")
    equal(W.view.model.buffs.rows[2].sign, 0)
    equal(W.BuffLines(W.view.model.buffs), nil)
    state.auras[2] = nil
    W.Refresh()
    Mock.frame()
    equal(B.Choices().ony, nil, "the tick says what is so: no choice of yours stands")
    equal(chipsOf(ns), "World: Ony", "as you have it: named, and not lit")
    equal(W.chips.buffs.tinted, nil)
    -- unticked though it is on you: a what-if - it is taken out of the number
    B.Set("ony", false)
    Mock.frame()
    equal(#W.view.model.buffs.rows, 1, "on you: still named")
    equal(W.view.model.buffs.rows[1].picked, false)
    equal(W.view.model.buffs.rows[1].chosen, false)
    equal(W.view.model.buffs.rows[1].sign, -1)
    near(W.view.model.state.ap, ap - 200)
    equal(ns.cdb.worldBuffs.ony, false)
    equal(chipsOf(ns), "World: no Ony")
    equal(W.chips.buffs.tinted, "lit")
    equal(table.concat(W.BuffLines(W.view.model.buffs), " "), "World buffs taken out (on you now, and unticked: a what-if): Ony.")
    -- against a raid it has no effect: what is on you is taken out
    B.Set("ony", true)
    equal(ns.cdb.worldBuffs, nil, "ticked again: as you have it")
    L.SetTargetKey("enc:3349")
    Mock.frame()
    with = W.view.model
    near(with.state.ap, ap - 200)
    near(with.state.crit, crit - 4)
    equal(with.buffs.rows[1].sign, -1)
    equal(with.buffs.removed, 1)
    equal(with.buffs.raid, true)
    equal(W.BuffWords(), "World buffs: none in a raid")
    equal(W.chips.buffs.tinted, nil)
    equal(table.concat(W.BuffLines(with.buffs), " "), "World buffs taken out (on you now, and of no effect in a raid): Ony.")
    -- ... unless you stand in a raid: the game has taken it out of the sheet itself
    _G.IsInInstance = function() return true, "raid" end
    W.Refresh()
    Mock.frame()
    near(W.view.model.state.ap, ap)
    equal(W.view.model.buffs.rows[1].sign, 0)
    _G.IsInInstance = function() return true, "party" end
    W.Refresh()
    Mock.frame()
    near(W.view.model.state.ap, ap - 200, "a dungeon is no raid")
    _G.IsInInstance = function() return Mock.secret(), Mock.secret() end
    equal(B.InRaid(), false)
    _G.IsInInstance = nil
    -- ticked, not on you, against a raid: nothing
    state.auras = {}
    B.Set("ony", true)
    Mock.frame()
    near(W.view.model.state.ap, ap)
    equal(W.view.model.buffs.rows[1].sign, 0)
    -- a dungeon's boss: it counts (and a whole dungeon too)
    L.SetTargetKey("enc:3334")
    Mock.frame()
    near(W.view.model.state.ap - ap, 200)
    equal(chipsOf(ns):find("World: +Ony", 1, true) ~= nil, true)
    L.SetTargetKey("raid:16554:east")
    Mock.frame()
    near(W.view.model.state.ap - ap, 200)
    equal(#Mock.violations, 0)
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

scenario("Sayge gives one fortune at a time: more damage is on all the damage, a per cent of a stat is of what the sheet shows", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    local now = W.view.model.now
    local function partsOf()
        local sum = 0
        for _, part in ipairs(W.view.model.nowParts) do
            sum = sum + part.amount
        end
        return sum
    end
    local parts = partsOf()
    B.Set("sayge-damage", true)
    Mock.frame()
    near(W.view.model.now / now, 1.1)
    near(partsOf() / parts, 1.1, "every part of it")
    near(W.view.model.buffs.damage, 10)
    equal(chipsOf(ns), "World: +Sayge damage")
    -- another fortune takes its place
    B.Set("sayge-agility", true)
    Mock.frame()
    local picked = B.Picked()
    equal(picked["sayge-damage"], nil)
    equal(picked["sayge-agility"], true)
    near(W.view.model.buffs.damage, 0)
    local agility = ns.Number(_G.UnitStat, "player", 2)
    local out = B.Adjust({ rates = ns.Rates.known, talents = {}, raid = false })
    local alone = ns.Worth.Outputs({ flat = { agi = agility * 0.1 }, rating = {}, textPercent = {}, enchantPercent = {} }, ns.Rates.known, {}, false, nil)
    for output, amount in pairs(alone) do
        if type(amount) == "number" then
            near(out.outputs[output], amount, output)
        end
    end
    -- on you, against a raid: a tenth more is taken out of what holds it
    state.auras = { "Sayge's Dark Fortune of Agility" }
    out = B.Adjust({ rates = ns.Rates.known, talents = {}, raid = true })
    alone = ns.Worth.Outputs({ flat = { agi = -agility * 10 / 110 }, rating = {}, textPercent = {}, enchantPercent = {} }, ns.Rates.known, {}, false, nil)
    for output, amount in pairs(alone) do
        if type(amount) == "number" then
            near(out.outputs[output], amount, output)
        end
    end
    state.auras = { "Sayge's Dark Fortune of Damage" }
    near(B.Adjust({ rates = ns.Rates.known, talents = {}, raid = true }).damage, -100 * 10 / 110)
    state.auras = {}
    -- a stat the sheet keeps to itself: said, and not guessed
    local real = _G.UnitStat
    _G.UnitStat = function() return Mock.secret() end
    out = B.Adjust({ rates = ns.Rates.known, talents = {}, raid = false })
    equal(out.rows[1].partly, true)
    _G.UnitStat = real
    -- healing is no damage
    local wave = { name = "Healing Wave", kind = "heal", flat = 1700, over = 0, cast = 3, cooldown = 0, cost = 0 }
    local plain = ns.Model.Copy(W.view.model.state)
    plain.damageMore = nil
    local more = ns.Model.Copy(plain)
    more.damageMore = 10
    check(ns.Model.Dps("healer", plain, { wave }).total > 0, "a healing number")
    near(ns.Model.Dps("healer", more, { wave }).total, ns.Model.Dps("healer", plain, { wave }).total, "a healer's number is not damage")
    near(ns.Model.Dps("melee", more, W.view.model.abilities).total / ns.Model.Dps("melee", plain, W.view.model.abilities).total, 1.1)
    -- two that are no group stand together; an unknown one is none
    B.Set("ony", true)
    B.Set("rend", true)
    Mock.frame()
    equal(chipsOf(ns), "World: +Ony, +Rend, +Sayge agility", "in the list's order")
    equal(B.Set("zandalar", true), false)
    B.Clear()
    Mock.frame()
    equal(next(B.Picked()), nil)
    equal(chipsOf(ns), "")
    equal(next(ns.errors), nil)
end)

scenario("world buffs are ticked under '+', on their own chip, or by '/ll buffs'", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    state.auras = { "Songflower Serenade" }
    local branch = pick(Mock.menu(_G.LoadoutLabForeverAdd), "World buffs")
    equal(#branch.items, 12)
    check(branch.items[1].text:find("^Rallying Cry of the Dragonslayer: %+[%d%.]+ DPS$"), "what it would add: " .. branch.items[1].text)
    equal(branch.items[1].checkbox, true, "a tick: several stand together")
    equal(branch.items[1].selected, false)
    check(branch.items[3].text:find("^Songflower Serenade %(on you: %+[%d%.]+ DPS, in the number already%)$"), branch.items[3].text)
    check(branch.items[7].text:find("^Sayge's Dark Fortune of Damage: %+[%d%.]+ DPS$"), branch.items[7].text)
    branch.items[2].pick()
    Mock.frame()
    equal(B.Picked().rend, true)
    equal(chipsOf(ns), "World: +Rend, Songflower", "what you added, and what is on you")
    -- the chip's own menu: the same ticks; a ticked one unticks
    local own = Mock.menu(_G.LoadoutLabForeverBuffs)
    equal(#own, 12)
    equal(own[2].selected, true)
    equal(own[3].selected, true, "the one that is on you is ticked without your doing")
    own[1].pick()
    Mock.frame()
    equal(chipsOf(ns), "World: +Ony, +Rend, Songflower")
    Mock.menu(_G.LoadoutLabForeverBuffs)[2].pick()
    Mock.frame()
    equal(chipsOf(ns), "World: +Ony, Songflower")
    -- the command
    Mock.printed = {}
    Mock.slash("buffs")
    check(printed("World buffs counted in the number - ticked as you have them, unless you chose otherwise:"), "the head")
    check(printed("[x] Ony - Rallying Cry of the Dragonslayer: +140 attack power, 5% crit, 10% spell crit (Classic's numbers, not read yet)"), "ticked")
    check(printed("counted: a what-if (it is not on you)"), "and said to be one")
    check(printed("[x] Songflower - Songflower Serenade: +15 all stats, 5% crit, 5% spell crit (Classic's numbers, not read yet) - on you"), "on you: ticked")
    check(printed("[ ] Rend - Warchief's Blessing: +300 health, +10 mana per 5, 15% attack speed"), "not ticked")
    Mock.slash("buffs rend")
    equal(B.Picked().rend, true)
    Mock.slash("buffs rend")
    equal(B.Picked().rend, nil, "said again: unticked")
    Mock.slash("buffs warchief on")
    Mock.slash("buffs warchief on")
    equal(B.Picked().rend, true, "'on' twice is on")
    Mock.slash("buffs ony off")
    equal(B.Picked().ony, nil)
    Mock.printed = {}
    Mock.slash("buffs zandalar")
    check(printed("'/ll buffs' lists them"), "no such buff: how")
    equal(B.Picked().rend, true)
    buffTexts({ [16609] = "Increases hitpoints by 300. 15% haste to all spells and attacks. 10 mana regen every 5 seconds. No effect while in a raid instance." })
    B.Forget()
    Mock.printed = {}
    Mock.slash("buffs")
    check(printed("[x] Rend - Warchief's Blessing: +300 health, +10 mana per 5, 15% attack speed, 15% spell haste (the game's words)"), "read")
    -- '/ll model' says what was counted
    Mock.printed = {}
    Mock.slash("model")
    check(printed("World buffs counted: Rend."), "in the model's lines")
    -- against a raid: said, and not offered under '+'
    L.SetTargetKey("enc:3349")
    Mock.frame()
    Mock.printed = {}
    Mock.slash("buffs")
    check(printed("NOT against this target: they have no effect in a raid"), "said")
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        check(entry.text ~= "World buffs", "not offered against a raid")
    end
    Mock.slash("buffs off")
    equal(next(B.Choices()), nil, "back to what you have")
    equal(B.Picked().songflower, true, "which is the one that is on you")
    equal(ns.cdb.worldBuffs, nil)
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- Mine / BiS (the user, 2026-12-22: "another signature thing missing is mine / bis buttons. to be able to see
-- bis (at this level/spec in this env against this type of monster)" - his picks: all he could get now; the
-- BiS set in the slots)
------------------------------------------------------------------------
local function bisWorld(more)
    local ns, state = reporter(function(state)
        item(state, 1003, "Old Gloves", "INVTYPE_HAND", { [AP] = 80 })
        item(state, 2001, "Best Helm", "INVTYPE_HEAD", { [AP] = 100 })
        item(state, 2002, "Good Helm", "INVTYPE_HEAD", { [AP] = 70 })
        item(state, 2003, "Helm Of A Closed Raid", "INVTYPE_HEAD", { [AP] = 999 })
        item(state, 2004, "Helm Behind A Standing", "INVTYPE_HEAD", { [AP] = 900 },
            { lines = { { left = "Requires The Watchers - Revered", red = true } } })
        item(state, 2005, "Helm For Level 61", "INVTYPE_HEAD", { [AP] = 800 })
        item(state, 2006, "Dawn Helm", "INVTYPE_HEAD", { [AP] = 10 }, { lines = { "Equip: +300 Attack Power when fighting Undead." } })
        item(state, 2007, "Helm Of Suffixes", "INVTYPE_HEAD", { [AP] = 700 })
        item(state, 3001, "Weak Gloves", "INVTYPE_HAND", { [AP] = 5 })
        item(state, 1004, "Bag Belt", "INVTYPE_WAIST", { [AP] = 30 })
        item(state, 4001, "List Belt", "INVTYPE_WAIST", { [AP] = 30 })
        Mock.wear(10, 1003)
        Mock.carry(0, 2, 1004)
        if more then
            more(state)
        end
    end)
    gear(ns, {
        [1] = {
            entry(1002, { kind = "q" }),                                       -- yours already (in your bags)
            entry(2001, { kind = "d", name = 1, zone = 16554, level = 62 }),
            entry(2002, { kind = "q", name = 2, level = 60 }),
            entry(2003, { kind = "r", zone = 2717, level = 70 }),              -- Molten Core: not open
            entry(2004, { kind = "v", level = 65 }),
            entry(2005, { need = 61, level = 66 }),
            entry(2006, { kind = "d", name = 1, zone = 16554, level = 58 }),
            entry(2007, { level = 64, tree = 7 }),                             -- random enchantments: which suffix is not known
        },
        [10] = { entry(3001, { level = 55 }) },
        [6] = { entry(4001, { level = 60 }) },
    }, { "Withermaw", "A Helm for Your Trouble" }, { [16554] = "Blackmaw Hold", [2717] = "Molten Core" })
    return ns, state
end

scenario("Mine and BiS: BiS is the best set out of everything you could get now, shown in the slots", function()
    local ns = bisWorld()
    local L, W = ns.Loadout, ns.Window
    local mine, bis = _G.LoadoutLabForeverMine, _G.LoadoutLabForeverBis
    equal(L.Mode(), "mine")
    equal(mine.tinted, "lit")
    equal(bis.tinted, nil)
    equal(W.view.bis, nil)
    local _, what = rowOf(ns, "Head")
    equal(what, "New Helm", "the best you have")
    local yours = W.view.model.set
    equal(W.TopWords().number, W.Number(yours) .. " DPS")
    equal(_G.LoadoutLabForeverEquip:GetText(), "Equip 2", "the helm and the belt in your bags")
    for _ = 1, 80 do
        Mock.frame()
    end
    local numbers = W.roleNumbers
    -- BiS: the button asks first (the first time: the game's list has to be read)
    bis:Click()
    Mock.frame()
    equal(L.Mode(), "mine", "not started yet")
    equal(_G.LoadoutLabForeverBisWarning:IsShown(), true)
    _G.LoadoutLabForeverBisStart:Click()
    Mock.frame()
    equal(_G.LoadoutLabForeverBisWarning:IsShown(), false)
    equal(L.Mode(), "bis")
    equal(bis.tinted, "lit")
    equal(mine.tinted, nil)
    local view = W.view
    local row, piece, gain, note = rowOf(ns, "Head")
    equal(piece, "Best Helm", "not the closed raid's, the standing's, the level 61 one, nor the one of unknown suffix")
    check(row.gain > 0 and gain == "+" .. W.Number(row.gain), gain)
    equal(row.toGet, true)
    check(note:find("get: Dungeon: Withermaw, Blackmaw Hold", 1, true), note)
    check(Mock.plain(note):find("enchant: +7 Strength", 1, true), "weighed as it would be worn: " .. note)
    equal(row.pick.source, "bis")
    equal(row.pick.carried, "+7 Strength")
    -- a piece of the list that is worth what yours is: yours
    row, piece = rowOf(ns, "Waist")
    equal(piece, "Bag Belt")
    equal(row.pick.source, "bags")
    equal(row.changed, true)
    for _ = 1, 80 do
        Mock.frame()
    end
    check(W.roleNumbers == numbers, "the other roles' numbers are not worked out of the whole list behind you")
    row, piece, gain, note = rowOf(ns, "Hands")
    equal(piece, "Old Gloves", "what you have is the best there is: it stays")
    equal(row.yours, true)
    check(note:find("yours", 1, true), note)
    equal(view.bis.toGet, 1)
    equal(view.bis.have, 3, "the gloves, the belt, the maul")
    equal(view.bis.waiting, 0)
    equal(view.bis.looked, 6, "four helms (the standing's is only known for one once its tooltip is read) and the gloves - not what is yours, closed, above your level or of random enchantments")
    equal(view.bis.pieces, 5, "of them, the ones you could get now")
    check(view.model.set > yours, "more than your own best")
    equal(W.TopWords().number, "BiS " .. W.Number(view.model.set) .. " DPS (yours " .. W.Number(yours) .. ")")
    equal(view.usable ~= nil and #view.usable, view.pieces, "what is yours is still told apart")
    for _, candidate in ipairs(view.usable) do
        check(candidate.source ~= "bis", "nothing of the game's among yours")
    end
    -- Equip is off: a set that is not yours is nothing to put on
    equal(_G.LoadoutLabForeverEquip:GetText(), "Equip")
    equal(_G.LoadoutLabForeverEquip:IsEnabled(), false)
    local plan = ns.Equip.Plan(view)
    local said = {}
    for _, step in ipairs(plan) do
        said[#said + 1] = tostring(step.change.to.piece.name) .. ": " .. tostring(step.why)
    end
    equal(table.concat(said, " / "), "Best Helm: not yours yet / Bag Belt: nil", "(the belt could go on - but not from this view)")
    check(Mock.plain(W.Summary(view)):find("BiS: 1 piece to get, 3 you already have.", 1, true), Mock.plain(W.Summary(view)))
    -- the slot's own list is measured against the BiS pick, which is not offered a second time
    ns.cdb.upgradeLower = nil
    click(ns, "Head")
    local names = {}
    for _, listedRow in ipairs(ns.UpgradeList.list.rows) do
        names[#names + 1] = listedRow.piece.name .. (listedRow.pick and " (pick)" or "") .. (listedRow.locked and " (grey)" or "")
    end
    equal(table.concat(names, " / "), "Helm Behind A Standing (grey) / Helm Of Suffixes / Best Helm (pick) / Good Helm / New Helm / Old Helm / Dawn Helm",
        "above the pick only what BiS leaves out: what is not yours to get yet, and a piece of random enchantments")
    -- against a kind of monster: the best for that
    L.SetAgainst("undead")
    Mock.frame()
    _, piece, gain = rowOf(ns, "Head")
    equal(piece, "Dawn Helm")
    L.SetAgainst("any")
    -- back to mine
    mine:Click()
    Mock.frame()
    equal(L.Mode(), "mine")
    equal(W.view.bis, nil)
    _, piece = rowOf(ns, "Head")
    equal(piece, "New Helm")
    equal(_G.LoadoutLabForeverEquip:GetText(), "Equip 2")
    equal(W.TopWords().number, W.Number(yours) .. " DPS")
    -- the commands
    Mock.printed = {}
    Mock.slash("bis")
    equal(L.Mode(), "bis")
    check(printed("BiS: the best set of everything you could get now"), "said")
    Mock.slash("mine")
    equal(L.Mode(), "mine")
    equal(L.SetMode("theirs"), false)
    equal(L.Mode(), "mine")
    equal(#Mock.errors, 0)
    equal(next(ns.errors), nil)
end)

scenario("BiS asks the game about the pieces it does not hold yet, and is worked out again as it answers", function()
    local ns, state = bisWorld(function(state)
        item(state, 2010, "Helm The Game Has Not Sent", "INVTYPE_HEAD", { [AP] = 300 }, { unknown = true })
    end)
    local L, W = ns.Loadout, ns.Window
    ns.GearData.slots[1] = ns.GearData.slots[1] .. ";" .. entry(2010, { level = 63 })
    ns.GearData.pieces = ns.GearData.pieces + 1
    ns.Upgrades.Forget()
    ns.EnchantData = { rows = { enchantRow(20, "headlegs", "Lesser Arcanum of Voracity", "+8 Strength") } }
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.waiting, 1)
    for _, row in ipairs(W.view.rows) do
        equal(row.bisEnchant, nil, "no BiS enchants on your own set while the list is read")
    end
    equal(W.view.bis.enchants, nil)
    check(not Mock.plain(W.Summary(W.view)):find("Still asking", 1, true), "one word on the reading is enough")
    -- (the user, 2026-12-23: "the bis calculation took a long time and locked my screen. is there a way to
    -- background this or show that some type of load is happening?") While the game still has pieces to
    -- tell, the set shown is your own and the row says how far the reading is - the search over the whole
    -- list is made once, at the end, not at every answer.
    equal(W.view.bis.loading, true)
    local row, piece = rowOf(ns, "Head")
    check(row.pick.source ~= "bis", "your own set meanwhile: " .. tostring(piece))
    equal(W.view.bis.toGet, 0)
    equal(W.TopWords().number, "BiS: read " .. (W.view.bis.looked - 1) .. " of " .. W.view.bis.looked .. " pieces")
    check(Mock.plain(W.Summary(W.view)):find("BiS is being worked out: the game has told " .. (W.view.bis.looked - 1) .. " of " .. W.view.bis.looked
        .. " pieces. Your own set is shown until it is done.", 1, true), Mock.plain(W.Summary(W.view)))
    local computes = L.stats.computes
    local asks, info = 0, _G.C_Item.GetItemInfo
    _G.C_Item.GetItemInfo = function(what, ...)
        if what == 2010 then
            asks = asks + 1
        end
        return info(what, ...)
    end
    Mock.frame()
    Mock.frame()
    equal(asks, 0, "a piece that is waited for is not asked about again every frame")
    equal(L.stats.computes, computes, "nothing is worked out while the list is read: the loader reads, a frame at a time")
    check(W.stats.loadSteps >= 2, "it does look")
    Mock.answer(2010)
    Mock.frame()
    equal(L.stats.computes, computes, "the answer is read by the loader's next pass")
    Mock.frame()
    equal(L.stats.computes, computes + 1, "and the set is worked out once, with the list whole")
    equal(W.view.bis.waiting, 0)
    equal(W.view.bis.loading, false)
    equal(_G.LoadoutLabForeverLoader:IsShown(), false, "the loader rests")
    _, piece = rowOf(ns, "Head")
    equal(piece, "Helm The Game Has Not Sent")
    check(W.TopWords().number:find("^BiS %d"), W.TopWords().number)
    computes = L.stats.computes
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    equal(L.stats.computes, computes, "nothing is waited for: an answer about some other piece changes nothing here")
    -- in Mine an answer about a piece is the slot lists' business alone
    L.SetMode("mine")
    Mock.frame()
    computes = L.stats.computes
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    equal(L.stats.computes, computes)
    -- of the highest item levels of a slot only so many are looked at
    equal(ns.Upgrades.BIS_MOST, 120)
    equal(next(ns.errors), nil)
end)

scenario("BiS at your level: the game is not even asked about what a level or a quest's level still stands before", function()
    local ns, state = start({ level = 30 }, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 10 })
        item(state, 2001, "Helm Now", "INVTYPE_HEAD", { [AP] = 20 }, { minLevel = 30 })
        item(state, 2002, "Helm At 32", "INVTYPE_HEAD", { [AP] = 90 }, { minLevel = 32, lines = { { left = "Requires Level 32", red = true } } })
        item(state, 2003, "Helm Of A Quest At 33", "INVTYPE_HEAD", { [AP] = 80 })
        Mock.wear(1, 1001)
    end)
    gear(ns, { [1] = { entry(2001, { need = 30 }), entry(2002, { need = 32 }), entry(2003, { kind = "q", get = 33 }) } })
    ns.Loadout.SetMode("bis")
    open()
    local view = ns.Window.view
    local _, piece = rowOf(ns, "Head")
    equal(piece, "Helm Now")
    equal(view.bis.looked, 1, "only what a level 30 could wear and get")
    equal(view.bis.pieces, 1)
    equal(state.infoAsks or 0, 0)
    equal(next(ns.errors), nil)
end)

scenario("BiS takes a green of random enchantments in the suffix that is best for the role - reading only the few its stats point to", function()
    local ns, state = bisWorld(function(state)
        item(state, 5001, "Helm Of Suffixes of Power", "INVTYPE_HEAD", { [AP] = 400 })
        item(state, 5002, "Helm Of Suffixes of the Whale", "INVTYPE_HEAD", { ITEM_MOD_SPIRIT_SHORT = 20, ITEM_MOD_STAMINA_SHORT = 20 })
        item(state, 5003, "Helm Of Suffixes of Strength", "INVTYPE_HEAD", { [STR] = 30 })
        item(state, 5004, "Helm Of Suffixes of Sorcery", "INVTYPE_HEAD", { ITEM_MOD_SPELL_POWER_SHORT = 5 })
        item(state, 5005, "Helm Of Suffixes of the Tiger", "INVTYPE_HEAD", { [STR] = 25, ITEM_MOD_AGILITY_SHORT = 25 })
        state.variants = { ["2007:501"] = 5001, ["2007:502"] = 5002, ["2007:503"] = 5003, ["2007:504"] = 5004, ["2007:505"] = 5005 }
    end)
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    ns.GearData.trees = { [7] = "501,502,503,504,505" }
    ns.GearData.suffixes = { [501] = "of Power", [502] = "of the Whale", [503] = "of Strength", [504] = "of Sorcery", [505] = "of the Tiger" }
    -- by the model's weights at what is worn (a point of spell power is worth a little to this shaman, Stamina
    -- nothing): Sorcery, the Tiger and Power do the most; Strength comes fourth; the Whale gives nothing
    ns.GearData.shapes = { [501] = "ap:20000", [502] = "spi:6666,sta:6666", [503] = "str:9000", [504] = "spellPower:40000", [505] = "str:6666,agi:6666" }
    U.Forget()
    equal(U.BIS_SUFFIXES, 3)
    local shape = U.SuffixShape(505)
    equal(shape.str, 6666)
    equal(shape.agi, 6666)
    equal(U.SuffixShape(999), nil)
    local read = U.stats.suffixes or 0
    L.SetMode("bis")
    Mock.frame()
    local view = W.view
    local row, piece, _, note = rowOf(ns, "Head")
    equal(piece, "Helm Of Suffixes of Power", "the suffix that does the most for a melee set")
    equal(row.pick.source, "bis")
    equal(row.pick.key, "all:2007:501")
    check(note:find("get: World drop", 1, true), note)
    equal((U.stats.suffixes or 0) - read, 3, "three of the five were read")
    equal(view.bis.picked[2007], true)
    equal(view.bis.waiting, 0)
    -- which three the window's own search read: by the model's weights, not the role's rule of thumb (by
    -- that, spell power is nothing to a melee set and Strength would have come third). Asked again in the
    -- same order, nothing more is read - so those three it was.
    local keys = {}
    U.ForgetJob() -- (a job keeps what it made of a piece: another ranking is another job; what was read stays read)
    for _, candidate in ipairs(ns.Upgrades.Bis(view, function(shape)
        return (shape.spellPower or 0) / 40000 * 4 + (shape.agi or 0) / 6666 * 3.5 + (shape.ap or 0) / 20000 * 3 + (shape.str or 0) / 9000
    end)) do
        keys[candidate.key] = candidate
    end
    check(keys["all:2007:504"] and keys["all:2007:505"] and keys["all:2007:501"], "the three that rank highest")
    check(not keys["all:2007:503"] and not keys["all:2007:502"], "not the fourth, nor the one worth nothing")
    equal(keys["all:2007:504"].bis.bonus, 504)
    equal((U.stats.suffixes or 0) - read, 3, "what was read is kept, and it was these three the window read")
    -- a suffix worth nothing to the role is never read, however few the others are
    local only = 0
    U.ForgetJob()
    for _, candidate in ipairs(ns.Upgrades.Bis(view, function(shape) return shape.ap or 0 end)) do
        if candidate.bis.entry.id == 2007 then
            only = only + 1
            equal(candidate.key, "all:2007:501")
        end
    end
    equal(only, 1)
    equal((U.stats.suffixes or 0) - read, 3)
    -- a suffix you hold already is yours, and is not offered as one to get
    Mock.carry(0, 3, 2007, { bonus = 501 })
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    row, piece = rowOf(ns, "Head")
    check(row.pick.source ~= "bis", "yours: " .. tostring(piece))
    for _, candidate in ipairs(ns.Upgrades.Bis(W.view, function() return 1 end)) do
        check(candidate.key ~= "all:2007:501", "not the one you hold")
    end
    local _, _, lookedWith = ns.Upgrades.Bis(W.view, function() return 1 end)
    -- a list without the shares of the suffixes: such pieces are left out unlooked-at, as before
    ns.GearData.shapes = nil
    U.Forget()
    local found, _, lookedWithout = ns.Upgrades.Bis(W.view, function() return 1 end)
    for _, candidate in ipairs(found) do
        check(candidate.bis.entry.id ~= 2007, "no telling which to read")
    end
    equal(lookedWithout, lookedWith - 1, "and not even looked at")
    -- and with no way to rank them (no role's weights): left out too. (The shares are read anew with the list.)
    ns.GearData.shapes = { [503] = "str:1" }
    U.Forget()
    equal(U.SuffixShape(503).str, 1)
    equal(U.SuffixShape(505), nil)
    for _, candidate in ipairs(ns.Upgrades.Bis(W.view)) do
        check(candidate.bis.entry.id ~= 2007)
    end
    equal(next(ns.errors), nil)
end)

scenario("BiS reads a share of the greens' suffixes a moment, and says how many pieces are still to come", function()
    local timers = {}
    local ns, state = bisWorld(function(state)
        for index = 1, 41 do
            item(state, 6000 + index, "Green Boots " .. index, "INVTYPE_FEET", { [AP] = index })
        end
    end)
    _G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    local boots = {}
    for index = 1, 41 do
        boots[index] = entry(6000 + index, { tree = 8, level = 20 + index })
    end
    gear(ns, { [8] = boots }, nil, nil, { [8] = "601,602,603" }, { [601] = "of Power", [602] = "of Strength", [603] = "of the Tiger" })
    ns.GearData.shapes = { [601] = "ap:20000", [602] = "str:9000", [603] = "str:6666,agi:6666" }
    U.Forget()
    equal(U.SUFFIXES_PER_PASS, 120)
    local read = U.stats.suffixes or 0
    L.SetMode("bis")
    Mock.frame()
    -- a pass reads 150 things: a green is four of them (itself and three suffixes)
    equal((U.stats.suffixes or 0) - read, 112, "thirty-seven greens' three suffixes and one of the next; the rest wait")
    equal(W.view.bis.waiting, 4)
    equal(W.view.bis.loading, true)
    Mock.frame() -- the loader's pass: the rest
    equal((U.stats.suffixes or 0) - read, 123)
    Mock.frame() -- the set
    equal(W.view.bis.waiting, 0)
    equal(W.view.bis.loading, false)
    local _, piece = rowOf(ns, "Feet")
    check(piece and piece:find("Green Boots 41", 1, true), "the best of them is in the set: " .. tostring(piece))
    equal(next(ns.errors), nil)
    _G.C_Timer = nil
end)

scenario("Mana regen is a role of its own only for a class that heals - a hunter, mage or warlock adds it if they want it", function()
    local ns = start({ class = "HUNTER" }, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { ITEM_MOD_AGILITY_SHORT = 10 })
        state.trees = { "Beast Mastery", "Marksmanship", "Survival" }
        Mock.wear(1, 1001)
    end)
    local L, W, Worth = ns.Loadout, ns.Window, ns.Worth
    equal(table.concat(Worth.RolesOf("HUNTER"), " "), "ranged melee weave")
    equal(table.concat(Worth.RolesOf("MAGE"), " "), "frost fire arcane")
    equal(table.concat(Worth.RolesOf("WARLOCK"), " "), "affliction demonology destruction")
    equal(table.concat(Worth.RolesOf("PRIEST"), " "), "healer shadow smite regen", "a healer's stays")
    equal(table.concat(Worth.RolesOf("HUNTER", { regen = true }), " "), "ranged melee weave regen")
    equal(table.concat(Worth.RolesOf("ROGUE", { regen = true }), " "), "combat assassination subtlety", "not a role a rogue can add")
    equal(table.concat(Worth.RolesOf("PRIEST", { regen = true }), " "), "healer shadow smite regen", "nor one a priest has twice")
    open()
    local function shownTabs()
        local out = {}
        for _, tab in ipairs(W.tabs) do
            if tab:IsShown() then
                out[#out + 1] = tab.key
            end
        end
        return table.concat(out, " ")
    end
    equal(shownTabs(), "ranged melee weave")
    equal(table.concat(L.Roles(), " "), "ranged melee weave")
    -- one kept from before the change is not a role any more: the spec's is
    ns.cdb.role = "regen"
    equal(L.RoleKey(), "ranged")
    ns.cdb.role = nil
    -- '+' offers it, unticked
    local offer = pick(Mock.menu(_G.LoadoutLabForeverAdd), "Role: Mana regen (in combat)")
    equal(offer.checkbox, true)
    equal(offer.selected, false)
    offer.pick()
    Mock.frame()
    equal(shownTabs(), "ranged melee weave regen")
    equal(L.RoleKey(), "ranged", "added, not chosen")
    equal(pick(Mock.menu(_G.LoadoutLabForeverAdd), "Role: Mana regen (in combat)").selected, true)
    equal(ns.cdb.addedRoles.regen, true, "kept with the character")
    for _ = 1, 80 do
        Mock.frame()
    end
    check(W.roleNumbers.regen ~= nil, "its tab gets its number like any other")
    Mock.printed = {}
    Mock.slash("role")
    check(printed("roles: ranged (Ranged damage), melee (Melee damage), weave (In and out (shots, and melee on Raptor Strike)), regen (Mana regen (in combat)). In use: ranged."), table.concat(Mock.printed, "\n"))
    check(not printed("Not shown"), "nothing left to add")
    L.SetRole("regen")
    Mock.frame()
    equal(L.RoleKey(), "regen")
    -- unticked again: the tab goes, and the set is the spec's role's
    pick(Mock.menu(_G.LoadoutLabForeverAdd), "Role: Mana regen (in combat)").pick()
    Mock.frame()
    equal(shownTabs(), "ranged melee weave")
    equal(L.RoleKey(), "ranged")
    equal(ns.cdb.addedRoles.regen, nil)
    -- by word: '/ll role regen' adds it and takes it; '/ll role regen off' takes it away
    Mock.slash("role")
    check(printed("roles: ranged (Ranged damage), melee (Melee damage), weave (In and out (shots, and melee on Raptor Strike)). In use: ranged. Not shown: regen (Mana regen (in combat)) - '/ll role regen' adds it."), table.concat(Mock.printed, "\n"))
    Mock.slash("role regen")
    Mock.frame()
    equal(L.RoleKey(), "regen")
    equal(shownTabs(), "ranged melee weave regen")
    check(printed("best for: Mana regen (in combat) - added to your roles ('/ll role regen off' takes it away)."), table.concat(Mock.printed, "\n"))
    Mock.slash("role regen off")
    Mock.frame()
    equal(shownTabs(), "ranged melee weave")
    equal(L.RoleKey(), "ranged")
    check(printed("Mana regen (in combat) is off your roles."), table.concat(Mock.printed, "\n"))
    -- a class that heals has it as before, and nothing to tick
    local shaman = reporter()
    for _, entry in ipairs(Mock.menu(_G.LoadoutLabForeverAdd)) do
        check(not entry.text:find("Role:", 1, true), entry.text)
    end
    equal(#shaman.Loadout.OptionalRoles(), 0)
    Mock.slash("role regen off")
    equal(table.concat(shaman.Loadout.Roles(), " "), "melee caster healer regen", "a shaman's own role is not one to take away")
    equal(next(shaman.errors), nil)
    equal(next(ns.errors), nil)
end)

-- (the user, 2026-12-23: a level 16 hunter's BiS took a helm out of an urn inside the Sunken Temple -
-- "because sunken temple has a minimum level requirement to enter, it is not appropriate to show this")
scenario("gear from inside a dungeon waits for the level its door asks - the list's own, where the game's finder tells none", function()
    local ns = start({ level = 16 }, function(state)
        item(state, 1001, "Worn Helm", "INVTYPE_HEAD", { [AP] = 5 })
        item(state, 2001, "Urn Helm", "INVTYPE_HEAD", { [AP] = 90 })
        item(state, 2002, "Cave Helm", "INVTYPE_HEAD", { [AP] = 40 })
        item(state, 2003, "New Hold Helm", "INVTYPE_HEAD", { [AP] = 50 })
        item(state, 2004, "Wing Helm", "INVTYPE_HEAD", { [AP] = 60 })
        item(state, 2005, "Urn Quest Helm", "INVTYPE_HEAD", { [AP] = 95 })
        item(state, 2006, "Raid Helm", "INVTYPE_HEAD", { [AP] = 10 })
        Mock.wear(1, 1001)
    end)
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    ns.PlaceData = { places = {
        { kind = "raid", name = "Onyxia's Lair", zone = 2159, levels = { 60, 60 }, door = 50, bosses = {} },
        { kind = "dungeon", name = "Sunken Temple", zone = 1477, levels = { 50, 60 }, door = 35, bosses = {} },
        { kind = "dungeon", name = "Low Cave", zone = 2437, levels = { 13, 18 }, door = 8, bosses = {} },
        { kind = "dungeon", name = "New Hold", zone = 16554, levels = { 20, 28 }, zones = { 16560 }, bosses = {} },
        { kind = "dungeon", name = "Wings: Late", zone = 796, levels = { 38, 46 }, door = 21, wing = "late", bosses = {} },
        { kind = "dungeon", name = "Wings: Early", zone = 796, levels = { 30, 38 }, door = 17, wing = "early", bosses = {} },
    } }
    gear(ns, { [1] = {
        entry(2001, { kind = "d", zone = 1477 }), entry(2002, { kind = "d", zone = 2437 }), entry(2003, { kind = "d", zone = 16560 }),
        entry(2004, { kind = "d", zone = 796 }), entry(2005, { kind = "q", zone = 1477, get = 10 }), entry(2006, { kind = "r", zone = 2159 }),
    } }, {}, { [1477] = "The Temple of Atal'Hakkar", [2437] = "Ragefire Chasm", [16560] = "New Hold", [796] = "Scarlet Monastery", [2159] = "Onyxia's Lair" })
    local doors = U.Doors()
    equal(doors[1477].level, 35)
    equal(doors[1477].from, "classic", "Classic's door")
    equal(doors[2437].level, 8)
    equal(doors[16554].level, 20, "a dungeon with no door known: where its level range starts")
    equal(doors[16554].from, "range")
    equal(doors[16560].level, 20, "its other areas too")
    equal(doors[796].level, 17, "a place of several wings opens with its first")
    equal(doors[2159], nil, "a raid's is not told")
    local helms = U.Entries(1)
    local level, why = U.GetLevel(helms[1])
    equal(level, 35)
    equal(why, "to enter")
    equal((U.GetLevel(helms[5])), 35, "a quest inside it: the door, where that is higher than the quest")
    equal((U.GetLevel(helms[6])), 0)
    open()
    click(ns, "Head")
    equal(table.concat(listed(ns), "\n"), table.concat({
        "Wing Helm +55 Dungeon: Scarlet Monastery - needs level 17 to enter",
        "New Hold Helm +45 Dungeon: New Hold - needs level 20 to enter",
        "Cave Helm +35 Dungeon: Ragefire Chasm",
        "Raid Helm +5 Raid: Onyxia's Lair",
    }, "\n"), "the temple's are 19 levels off: not listed")
    -- BiS is what you could go and get NOW: nothing from behind a door
    L.SetMode("bis")
    Mock.frame()
    local _, piece = rowOf(ns, "Head")
    equal(piece, "Cave Helm")
    -- the game's own word on a door, where its finder gives one, comes first
    U.Forget()
    U.places = { ["ragefire chasm"] = 18 }
    equal((U.GetLevel(helms[2])), 18)
    -- a list without the places: no door, as before
    ns.PlaceData = nil
    U.Forget()
    equal((U.GetLevel(helms[1])), 0)
    equal(next(U.Doors()), nil)
    equal(next(ns.errors), nil)
end)

-- (the user, 2026-12-23: "it's also recommending a "thrown" weapon for a hunter which does not activate auto
-- shot so while they can wield this weapon type it makes no sense to use")
scenario("a hunter is not offered a thrown weapon: it fires no Auto Shot", function()
    local function world(class)
        local ns = start({ class = class, level = 60 }, function(state)
            item(state, 1001, "Old Bow", "INVTYPE_RANGED", { [AP] = 5 })
            item(state, 1002, "Bag Knives", "INVTYPE_THROWN", { [AP] = 80 })
            item(state, 2001, "List Knives", "INVTYPE_THROWN", { [AP] = 90 })
            item(state, 2002, "List Bow", "INVTYPE_RANGED", { [AP] = 20 })
            Mock.wear(18, 1001)
            Mock.carry(0, 1, 1002)
        end)
        gear(ns, { [25] = { entry(2001, { class = 2, sub = 16 }) }, [15] = { entry(2002, { class = 2, sub = 2 }) } })
        open()
        return ns
    end
    local ns = world("HUNTER")
    local _, piece = rowOf(ns, "Ranged")
    equal(piece, "Old Bow", "the knives in the bag are not for the set")
    equal(ns.Window.view.leftOut.thrown, 1)
    click(ns, "Ranged")
    equal(table.concat(listed(ns), "\n"), "List Bow +15 World drop")
    ns.Loadout.SetMode("bis")
    Mock.frame()
    _, piece = rowOf(ns, "Ranged")
    equal(piece, "List Bow")
    equal(next(ns.errors), nil)
    -- what is on stays what is on, whatever it is
    local worn = start({ class = "HUNTER", level = 60 }, function(state)
        item(state, 1002, "Worn Knives", "INVTYPE_THROWN", { [AP] = 80 })
        Mock.wear(18, 1002)
    end)
    open()
    _, piece = rowOf(worn, "Ranged")
    equal(piece, "Worn Knives")
    -- a rogue throws them
    local rogue = world("ROGUE")
    _, piece = rowOf(rogue, "Ranged")
    equal(piece, "Bag Knives")
    equal(rogue.Window.view.leftOut.thrown, 0)
    click(rogue, "Ranged")
    equal(table.concat(listed(rogue), "\n"), "List Knives +10 World drop")
end)

scenario("BiS does not wait for ever on a piece the game never tells: after a while it goes on with what is known", function()
    local ns, state = bisWorld(function(state)
        item(state, 2010, "Helm The Game Never Sends", "INVTYPE_HEAD", { [AP] = 300 }, { unknown = true })
    end)
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    ns.GearData.slots[1] = ns.GearData.slots[1] .. ";" .. entry(2010, { level = 63 })
    ns.GearData.pieces = ns.GearData.pieces + 1
    U.Forget()
    state.now = 100
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.loading, true)
    state.now = 100 + U.BIS_GIVE_UP - 0.5
    Mock.frame()
    Mock.frame()
    equal(W.view.bis.loading, true, "not yet")
    state.now = 100 + U.BIS_GIVE_UP + 0.1
    Mock.frame()
    Mock.frame()
    equal(W.view.bis.loading, false)
    equal(W.view.bis.waiting, 1)
    local _, piece = rowOf(ns, "Head")
    equal(piece, "Best Helm", "the best of what is known")
    check(Mock.plain(W.Summary(W.view)):find("Still asking the game about 1 piece.", 1, true), Mock.plain(W.Summary(W.view)))
    -- and should the game tell it after all, it comes in
    Mock.answer(2010)
    Mock.frame()
    _, piece = rowOf(ns, "Head")
    equal(piece, "Helm The Game Never Sends")
    equal(next(ns.errors), nil)
end)

scenario("BiS reads the game's list a share a frame - by count and by the clock - and searches it once, at the end", function()
    local function world()
        local ns, state = bisWorld(function(state)
            for index = 1, 100 do
                item(state, 7000 + index, "List Boots " .. index, "INVTYPE_FEET", { [AP] = index })
                item(state, 7200 + index, "List Legs " .. index, "INVTYPE_LEGS", { [AP] = index })
            end
        end)
        local boots, legs = {}, {}
        for index = 1, 100 do
            boots[index] = entry(7000 + index, { level = 20 + index % 40 })
            legs[index] = entry(7200 + index, { level = 20 + index % 40 })
        end
        gear(ns, { [8] = boots, [7] = legs })
        return ns, state
    end
    local ns, state = world()
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    equal(U.BIS_PER_PASS, 150)
    local searches, outputs = 0, {}
    local best, out = ns.Search.Best, ns.Worth.Outputs
    ns.Search.Best = function(...)
        searches = searches + 1
        return best(...)
    end
    ns.Worth.Outputs = function(piece, ...)
        outputs[piece] = (outputs[piece] or 0) + 1
        return out(piece, ...)
    end
    L.SetMode("bis")
    Mock.frame()
    local view = W.view
    equal(view.bis.looked, 200)
    equal(view.bis.waiting, 50, "150 pieces read in the first pass")
    equal(view.bis.loading, true)
    equal(W.TopWords().number, "BiS: read 150 of 200 pieces")
    equal(_G.LoadoutLabForeverLoader:IsShown(), true)
    local _, piece = rowOf(ns, "Feet")
    equal(piece, "-", "nothing of the list in the set yet")
    local mineSearches, computes, jobs = searches, L.stats.computes, U.stats.bisJobs
    Mock.frame() -- the loader's pass: the other fifty
    equal(W.view.bis.waiting, 0)
    equal(L.stats.computes, computes, "read, not yet worked out")
    equal(searches, mineSearches)
    Mock.frame() -- the set
    equal(W.view.bis.loading, false)
    equal(L.stats.computes, computes + 1)
    equal(U.stats.bisJobs, jobs, "the list was sorted out once, not once a pass")
    _, piece = rowOf(ns, "Feet")
    equal(piece, "List Boots 100")
    _, piece = rowOf(ns, "Legs")
    equal(piece, "List Legs 100")
    check(searches > mineSearches, "searched now")
    -- a piece's outputs are worked out once a search round, not once every attempt of it
    local most = 0
    for _, count in pairs(outputs) do
        most = math.max(most, count)
    end
    check(most <= 3, "a piece was weighed " .. most .. " times")
    equal(U.BisWhole(), true)
    -- with the list read, nothing more is read or sorted for another look at BiS
    L.SetMode("mine")
    Mock.frame()
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.loading, false, "there in a moment")
    equal(U.stats.bisJobs, jobs)

    -- by the clock too: a pass stops reading when its share of a frame is spent
    ns, state = world()
    L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    local clock = 0
    _G.debugprofilestop = function()
        clock = clock + 1 -- every look at the clock: a millisecond on
        return clock
    end
    L.SetMode("bis")
    Mock.frame()
    check(W.view.bis.waiting > 150, "a pass of " .. U.BIS_MILLIS .. " ms read few: " .. (200 - W.view.bis.waiting))
    check(W.view.bis.waiting < 200, "but some")
    local passes = 0
    while W.view.bis.loading and passes < 400 do
        Mock.frame()
        passes = passes + 1
    end
    equal(W.view.bis.waiting, 0)
    check(passes > 5, "over many frames: " .. passes)
    _, piece = rowOf(ns, "Feet")
    equal(piece, "List Boots 100")
    equal(next(ns.errors), nil)
    _G.debugprofilestop = nil

    -- and however slow the clock says a reading is, a pass makes its ten: every pass gets somewhere
    ns, state = world()
    L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    clock = 0
    _G.debugprofilestop = function()
        clock = clock + 50
        return clock
    end
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.waiting, 190)
    _G.debugprofilestop = nil
end)

scenario("once the BiS set is up, a straggler the game tells late brings it up to date - seldom, however fast they come", function()
    local timers = {}
    local ns, state = bisWorld(function(state)
        item(state, 2010, "Slow Helm A", "INVTYPE_HEAD", { [AP] = 300 }, { unknown = true })
        item(state, 2011, "Slow Helm B", "INVTYPE_HEAD", { [AP] = 310 }, { unknown = true })
        item(state, 2012, "Slow Helm C", "INVTYPE_HEAD", { [AP] = 320 }, { unknown = true })
        item(state, 1005, "Spare Ring", "INVTYPE_FINGER", { [AP] = 1 })
    end)
    _G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    ns.GearData.slots[1] = ns.GearData.slots[1] .. ";" .. entry(2010, { level = 63 }) .. ";" .. entry(2011, { level = 63 }) .. ";" .. entry(2012, { level = 63 })
    ns.GearData.pieces = ns.GearData.pieces + 3
    U.Forget()
    state.now = 50
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.waiting, 3)
    equal(W.view.bis.loading, true)
    -- the game is slow: after a while the set goes up with what is known
    state.now = 50 + U.BIS_GIVE_UP + 0.1
    Mock.frame()
    Mock.frame()
    equal(W.view.bis.loading, false)
    equal(W.view.bis.waiting, 3)
    local _, piece = rowOf(ns, "Head")
    equal(piece, "Best Helm")
    equal(U.BisWhole(), false, "not whole: three are still waited for")
    L.SetMode("mine")
    Mock.frame()
    equal(W.AskBis(), "asked", "so the button asks again")
    W.HideBisWarning()
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.loading, false, "the set stays up for the stragglers")
    -- what you hold changes: the list is sorted out anew, and waited for anew - not given up on at once
    Mock.carry(0, 4, 1005)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(W.view.bis.loading, true)
    state.now = state.now + U.BIS_GIVE_UP + 0.1
    Mock.frame()
    Mock.frame()
    equal(W.view.bis.loading, false)
    timers = {}
    local computes = L.stats.computes
    Mock.answer(2010)
    Mock.frame()
    equal(L.stats.computes, computes + 1, "the first straggler: worked out again")
    equal(W.view.bis.waiting, 2)
    Mock.answer(2011)
    Mock.frame()
    equal(L.stats.computes, computes + 1, "the next, in the same moment: not yet")
    local mine = {}
    for _, timer in ipairs(timers) do
        if timer.delay == W.BIS_SLOW then
            mine[#mine + 1] = timer
        end
    end
    equal(#mine, 1, "one timer for it")
    Mock.answer(2012)
    Mock.frame()
    equal(L.stats.computes, computes + 1)
    state.now = state.now + W.BIS_SLOW
    mine[1].fn()
    Mock.frame()
    equal(L.stats.computes, computes + 2, "one working-out for both")
    equal(W.view.bis.waiting, 0)
    _, piece = rowOf(ns, "Head")
    equal(piece, "Slow Helm C")
    -- a list that changes (another level's, other gear's) is a job of its own: read anew, with its own wait
    item(state, 2013, "Slow Helm D", "INVTYPE_HEAD", { [AP] = 330 }, { unknown = true })
    ns.GearData.slots[1] = ns.GearData.slots[1] .. ";" .. entry(2013, { level = 63 })
    ns.GearData.pieces = ns.GearData.pieces + 1
    U.Forget()
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(W.view.bis.loading, true, "not given up on before its time")
    Mock.carry(0, 4, 1004)
    Mock.fire("BAG_UPDATE_DELAYED")
    Mock.frame()
    equal(W.view.bis.loading, true, "nor when what you hold changes")
    equal(next(ns.errors), nil)
    _G.C_Timer = nil
end)

-- (the user, 2026-12-23: "make it so that combat pauses/stops everything so screen lock goes away and closing
-- the window also pauses so we can immediately get rid of screen lock")
scenario("a fight and a closed window both stop BiS's reading at once; it goes on where it stopped", function()
    local ns, state = bisWorld(function(state)
        for index = 1, 200 do
            item(state, 7000 + index, "List Boots " .. index, "INVTYPE_FEET", { [AP] = index })
        end
    end)
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    local boots = {}
    for index = 1, 100 do
        boots[index] = entry(7000 + index, { level = 20 + index % 40 })
    end
    local legs = {}
    for index = 101, 200 do
        item(state, 7000 + index, "List Legs " .. index, "INVTYPE_LEGS", { [AP] = index })
        legs[#legs + 1] = entry(7000 + index, { level = 20 + index % 40 })
    end
    gear(ns, { [8] = boots, [7] = legs })
    local clock = 0
    _G.debugprofilestop = function()
        clock = clock + 1
        return clock
    end
    L.SetMode("bis")
    Mock.frame()
    Mock.frame()
    local waiting = W.view.bis.waiting
    check(waiting > 100 and waiting < 200, "under way: " .. waiting)
    -- a fight: nothing is read, nothing searched; the row says so
    local reads, searches = ns.Items.stats.read, 0
    local best = ns.Search.Best
    Mock.combat(true)
    for _ = 1, 20 do
        Mock.frame()
    end
    equal(ns.Items.stats.read, reads, "not a piece read in the fight")
    equal(W.view.bis.paused, true)
    equal(W.view.bis.waiting, waiting)
    equal(W.TopWords().number, "BiS: paused in combat")
    check(Mock.plain(W.Summary(W.view)):find("BiS is not worked out in a fight", 1, true), Mock.plain(W.Summary(W.view)))
    equal(_G.LoadoutLabForeverLoader:IsShown(), false)
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    equal(ns.Items.stats.read, reads)
    -- BiS is not started in a fight either: neither by the button, nor by word
    L.SetMode("mine")
    Mock.frame()
    Mock.printed = {}
    equal(W.AskBis(), "combat")
    equal(L.Mode(), "mine")
    check(printed("BiS is not started in a fight"), table.concat(Mock.printed, "\n"))
    Mock.printed = {}
    Mock.slash("bis")
    equal(L.Mode(), "mine")
    check(printed("BiS is not started in a fight"), table.concat(Mock.printed, "\n"))
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.paused, true, "and one that was on stays paused")
    -- the fight is over: it goes on where it stopped
    Mock.combat(false)
    Mock.frame()
    equal(W.view.bis.paused, nil)
    equal(W.view.bis.loading, true)
    Mock.frame()
    check(W.view.bis.waiting < waiting, "reading again: " .. W.view.bis.waiting)
    -- the window is closed: nothing is read; opened again: it goes on
    waiting, reads = W.view.bis.waiting, ns.Items.stats.read
    _G.LoadoutLabForeverWindow:Hide()
    for _ = 1, 20 do
        Mock.frame()
    end
    equal(ns.Items.stats.read, reads, "not a piece read behind a closed window")
    Mock.slash("")
    local passes = 0
    while (not W.view.bis or W.view.bis.loading) and passes < 400 do
        Mock.frame()
        passes = passes + 1
    end
    equal(W.view.bis.waiting, 0)
    local _, piece = rowOf(ns, "Feet")
    equal(piece, "List Boots 100")
    equal(next(ns.errors), nil)
    _G.debugprofilestop = nil
end)

scenario("the BiS button warns before the first reading - how long, how heavy, not in a fight - and starts on Start", function()
    local ns = bisWorld()
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    check(W.BIS_WARNING:find("30 to 60 seconds", 1, true), W.BIS_WARNING)
    check(W.BIS_WARNING:find("most of your computer", 1, true), W.BIS_WARNING)
    check(W.BIS_WARNING:find("out of combat", 1, true), W.BIS_WARNING)
    equal(W.AskBis(), "asked")
    local dialog = _G.LoadoutLabForeverBisWarning
    equal(dialog:IsShown(), true)
    equal(dialog.words:GetText(), W.BIS_WARNING)
    equal(L.Mode(), "mine")
    -- Not now: nothing happens
    _G.LoadoutLabForeverBisCancel:Click()
    Mock.frame()
    equal(dialog:IsShown(), false)
    equal(L.Mode(), "mine")
    equal(W.view.bis, nil)
    -- a fight begins while it asks: Start does not start
    _G.LoadoutLabForeverBis:Click()
    equal(dialog:IsShown(), true)
    Mock.combat(true)
    Mock.printed = {}
    _G.LoadoutLabForeverBisStart:Click()
    equal(L.Mode(), "mine")
    check(printed("BiS is not started in a fight"), table.concat(Mock.printed, "\n"))
    Mock.combat(false)
    -- Mine while it asks: the question goes
    _G.LoadoutLabForeverBis:Click()
    equal(dialog:IsShown(), true)
    _G.LoadoutLabForeverMine:Click()
    equal(dialog:IsShown(), false)
    -- Start
    _G.LoadoutLabForeverBis:Click()
    _G.LoadoutLabForeverBisStart:Click()
    Mock.frame()
    equal(L.Mode(), "bis")
    equal(W.AskBis(), "on")
    equal(dialog:IsShown(), false)
    -- the list is read: Mine and back again asks nothing
    equal(U.BisWhole(), true)
    L.SetMode("mine")
    Mock.frame()
    equal(W.AskBis(), "started")
    equal(dialog:IsShown(), false)
    equal(L.Mode(), "bis")
    -- by word: the warning is said, and it starts
    U.Forget()
    L.SetMode("mine")
    Mock.frame()
    Mock.printed = {}
    Mock.slash("bis")
    check(printed("expect 30 to 60 seconds"), table.concat(Mock.printed, "\n"))
    equal(L.Mode(), "bis")
    equal(next(ns.errors), nil)
end)

-- (the user, 2026-12-23: "this "bis" view doesn't seem to put enchants on the gear. i think bis should also
-- go as far to show bis enchants")
scenario("BiS goes as far as the enchants: each piece of the set with the best enchant for it, named on the slot and counted in the number", function()
    local ns, state = bisWorld(function(state)
        state.enchants[977] = "+7 Strength"
        item(state, 3002, "Great Gloves", "INVTYPE_HAND", { [AP] = 500 })
        Mock.wear(10, 1003, 977) -- the gloves that are on carry +7 Strength
    end)
    local L, W, E = ns.Loadout, ns.Window, ns.Enchants
    ns.GearData.slots[10] = ns.GearData.slots[10] .. ";" .. entry(3002, { level = 60 })
    ns.GearData.pieces = ns.GearData.pieces + 1
    ns.Upgrades.Forget()
    ns.EnchantData = { rows = {
        enchantRow(1, "hands", "Enchant Gloves - Superior Strength", "+17 Strength"),
        enchantRow(9, "hands", "Enchant Gloves - Lesser Strength", "+7 Strength"),
        enchantRow(20, "headlegs", "Lesser Arcanum of Voracity", "+8 Strength"),
    } }
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    for _, row in ipairs(W.view.rows) do
        equal(row.bisEnchant, nil, "Mine: the set as it is")
    end
    L.SetMode("bis")
    Mock.frame()
    local view = W.view
    local head, piece, _, note = rowOf(ns, "Head")
    equal(piece, "Best Helm")
    equal(head.bisEnchant.name, "Lesser Arcanum of Voracity")
    equal(head.bisEnchant.words, "+8 Strength")
    equal(head.bisEnchant.how, "Enchanting 300: any Enchanting trainer")
    equal(head.pick.piece.carried, "+7 Strength", "counted with the enchant of the helm that is on")
    near(head.bisEnchant.gain, view.addsWorth({ flat = { str = 1 } }, head.pick.piece, nil), "8 over the 7 it is counted with")
    equal(Mock.plain(note), "enchant: +8 Strength; get: Dungeon: Withermaw, Blackmaw Hold")
    -- a piece to get is counted with your enchant of the slot on it: the best one adds what it has over that
    local hands
    hands, piece, _, note = rowOf(ns, "Hands")
    equal(piece, "Great Gloves")
    equal(hands.pick.piece.carried, "+7 Strength")
    equal(hands.bisEnchant.name, "Enchant Gloves - Superior Strength")
    near(hands.bisEnchant.gain, view.addsWorth({ flat = { str = 10 } }, hands.pick.piece, nil), "17 over the 7 it is counted with")
    equal(Mock.plain(note), "enchant: +17 Strength; get: World drop")
    local waist = rowOf(ns, "Waist")
    equal(waist.bisEnchant, nil, "nothing in the list goes on a belt")
    -- where nothing beats the enchant a piece is counted with, that one is the set's: said, and nothing added
    ns.EnchantData.rows[3] = enchantRow(20, "headlegs", "Lesser Arcanum of Voracity", "+5 Strength")
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    local kept, _, _, keptNote = rowOf(ns, "Head")
    equal(kept.bisEnchant.kept, true)
    equal(kept.bisEnchant.gain, 0)
    equal(Mock.plain(keptNote), "enchant: +7 Strength; get: Dungeon: Withermaw, Blackmaw Hold")
    equal(W.view.bis.enchants, 1)
    Mock.printed = {}
    Mock.slash("bis")
    check(printed("Head: Best Helm - Dungeon: Withermaw, Blackmaw Hold - enchant: +7 Strength (yours)"), table.concat(Mock.printed, "\n"))
    ns.EnchantData.rows[3] = enchantRow(20, "headlegs", "Lesser Arcanum of Voracity", "+8 Strength")
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    view = W.view
    head, hands = rowOf(ns, "Head"), rowOf(ns, "Hands")
    equal(head.pick.piece.flat.str, 7, "lent your enchant once, however often the set is worked out")
    equal(view.bis.enchants, 2)
    near(view.bis.enchantGain, head.bisEnchant.gain + hands.bisEnchant.gain)
    check(view.bis.enchantGain > 0)
    -- in the number, and said
    local value, unit = L.NumberOf(view)
    equal(unit, "DPS")
    check(W.TopWords().number:find("BiS " .. W.Number(value + view.bis.enchantGain) .. " DPS", 1, true), W.TopWords().number)
    check(Mock.plain(W.Summary(view)):find("With the best enchant on 2 slots (+" .. W.Number(view.bis.enchantGain) .. " DPS, in the number).", 1, true),
        Mock.plain(W.Summary(view)))
    -- the slot's square is the BiS enchant's
    local square
    for index, slot in ipairs(ns.Pool.SLOTS) do
        if slot.name == "Head" then
            square = W.slots[index].enchant
        end
    end
    equal(square:IsShown(), true)
    equal(square.bis, true)
    equal(square.icon:IsShown(), true, "its picture, though the piece is bare")
    -- the ladder of a piece that is lent an enchant marks that one as what is on
    local ladder = E.Ladder(view, 10, true)
    local marked
    for _, row in ipairs(ladder.rows) do
        if row.pick then
            marked = row.name
        end
    end
    equal(marked, "Enchant Gloves - Lesser Strength")
    equal(ladder.better, 1)
    -- '/ll bis' again says the set, slot by slot, with its enchants
    Mock.printed = {}
    Mock.slash("bis")
    check(printed("Head: Best Helm - Dungeon: Withermaw, Blackmaw Hold - enchant: Lesser Arcanum of Voracity (+8 Strength)"), table.concat(Mock.printed, "\n"))
    check(printed("Hands: Great Gloves - World drop - enchant: Enchant Gloves - Superior Strength (+17 Strength)"), table.concat(Mock.printed, "\n"))
    -- Mine: as it was
    L.SetMode("mine")
    Mock.frame()
    for _, row in ipairs(W.view.rows) do
        equal(row.bisEnchant, nil)
    end
    equal(square.bis, false)
    equal(next(ns.errors), nil)
end)

-- (the user, 2026-12-23: "also not seeing the world buff section")
scenario("the world buffs have a chip of their own that is always there for a role with a number: the way in is seen", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    local chip = _G.LoadoutLabForeverBuffs
    local function said()
        for _, words in ipairs(W.TopWords().chips) do
            if words:sub(1, 5) == "World" then
                return words
            end
        end
        return nil
    end
    equal(said(), "World buffs", "nothing ticked, none on you")
    equal(chip:IsShown(), true)
    equal(chip.tinted, nil, "not lit")
    check(#Mock.menu(chip) >= 12, "its menu ticks them")
    -- one that is on you is named
    state.auras = { "Rallying Cry of the Dragonslayer" }
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(said(), "World: Ony", "the one on you is ticked without your doing")
    equal(chip.tinted, nil, "as you have it: not lit")
    equal(pick(Mock.menu(chip), "Rallying Cry of the Dragonslayer (on you: +" .. W.Number(W.BuffWorth(B.Known(B.Find("ony")).effects))
        .. " DPS, in the number already)").selected, true)
    state.auras = {}
    -- one you do not have, ticked: a what-if - marked, and the chip is lit
    B.Set("rend", true)
    Mock.frame()
    equal(said(), "World: +Rend")
    equal(chip.tinted, "lit")
    B.Clear()
    Mock.frame()
    -- against a raid they count for nothing, and the chip says so
    equal(L.SetTargetKey("enc:" .. L.Bosses()[1].id), true, "a boss of Hyjal Summit")
    Mock.frame()
    equal(said(), "World buffs: none in a raid")
    L.SetTargetKey("boss")
    -- a role without a number has no use for them
    L.SetRole("regen")
    Mock.frame()
    equal(said(), nil)
    equal(chip:IsShown(), false)
    equal(next(ns.errors), nil)
end)

scenario("pieces read from the list are looked at again a few at a time, not all in one frame - and not in a fight or behind a closed window", function()
    local timers = {}
    local ns, state = bisWorld(function(state)
        for index = 1, 100 do
            item(state, 7000 + index, "List Boots " .. index, "INVTYPE_FEET", { [AP] = index })
        end
        item(state, 7500, "Boots of Late Words", "INVTYPE_FEET", {}, { lines = {} })
    end)
    _G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    local L, W, U, P = ns.Loadout, ns.Window, ns.Upgrades, ns.Pool
    local boots = { entry(7500, { level = 70 }) }
    for index = 1, 100 do
        boots[#boots + 1] = entry(7000 + index, { level = 20 + index % 40 })
    end
    gear(ns, { [8] = boots })
    equal(P.LOOK_SHARE, 40)
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.loading, false, "101 pieces: one pass")
    local _, piece = rowOf(ns, "Feet")
    equal(piece, "List Boots 100")
    local function take(delay)
        for index, timer in ipairs(timers) do
            if timer.delay == delay then
                table.remove(timers, index)
                return timer
            end
        end
        return nil
    end
    local looks, drawn = P.stats.looksAgain, W.stats.draws
    -- a fight: the round does not look
    Mock.combat(true)
    take(1.5).fn()
    equal(P.stats.looksAgain, looks, "not in a fight")
    Mock.combat(false)
    Mock.frame()
    -- a closed window: neither
    _G.LoadoutLabForeverWindow:Hide()
    take(1.5).fn()
    equal(P.stats.looksAgain, looks, "not behind a closed window")
    Mock.slash("")
    Mock.frame()
    drawn = W.stats.draws
    -- the round: forty a tick
    state.items[7500].lines = { "Equip: +900 Attack Power." }
    take(1.5).fn()
    equal(P.stats.looksAgain - looks, 40)
    local tick = take(P.LOOK_TICK)
    check(tick ~= nil, "the round goes on a tick later")
    equal(take(1.5), nil, "and no second round beside it")
    tick.fn()
    equal(P.stats.looksAgain - looks, 80)
    Mock.frame()
    equal(W.stats.draws, drawn, "nothing is said of what grew before the round is over")
    take(P.LOOK_TICK).fn()
    equal(P.stats.looksAgain - looks, 101)
    equal(P.stats.filledIn, 1)
    equal(take(P.LOOK_TICK), nil)
    check(take(1.5) ~= nil, "the next round in its time")
    -- the piece that grew is made anew for BiS: the set has it
    Mock.frame()
    Mock.frame()
    Mock.frame()
    _, piece = rowOf(ns, "Feet")
    equal(piece, "Boots of Late Words")
    equal(W.view.bis.loading, false, "and the set was not taken down for it")
    equal(next(ns.errors), nil)
    _G.C_Timer = nil
end)

scenario("closing the window works nothing out, and another role's tab is never a search of the whole list", function()
    local ns = bisWorld()
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    L.SetMode("bis")
    Mock.frame()
    equal(W.view.bis.loading, false)
    local calls, real = 0, U.Bis
    U.Bis = function(...)
        calls = calls + 1
        return real(...)
    end
    -- another role's number, while BiS is up: your own set's
    local number = L.NumberFor("caster")
    check(type(number) == "number", tostring(number))
    equal(calls, 0, "the list was not touched for a tab")
    -- a fight with the list whole: still nothing of BiS - your own set, and the row says why
    Mock.combat(true)
    Mock.frame()
    equal(W.view.bis.paused, true)
    equal(W.view.bis.loading, true)
    equal(W.TopWords().number, "BiS: paused in combat")
    equal(calls, 0)
    local _, inFight = rowOf(ns, "Head")
    equal(inFight, "New Helm", "your own")
    -- and a slot's list is not read on in a fight
    click(ns, "Head")
    Mock.frame()
    local lists = U.stats.lists
    ns:Fire("UPGRADES_CHANGED")
    Mock.frame()
    equal(U.stats.lists, lists, "an answer of the game draws no list in a fight")
    Mock.combat(false)
    Mock.frame()
    Mock.frame()
    equal(W.view.bis.paused, nil)
    equal(W.view.bis.loading, false)
    local _, after = rowOf(ns, "Head")
    equal(after, "Best Helm", "the fight is over: BiS again")
    check(U.stats.lists > lists, "and the list is drawn again")
    calls = 0
    -- the window closes: the report is of the view it showed
    local computes = L.stats.computes
    _G.LoadoutLabForeverWindow:Hide()
    equal(L.stats.computes, computes, "nothing worked out at the close")
    equal(calls, 0)
    check(type(ns.db.report) == "table" and ns.db.report.bis ~= nil, "and the report is the BiS view's")
    equal(next(ns.errors), nil)
end)

-- (the user, 2026-12-23: "lets have an ability allow to select sources - BoE, BoP, dungeon, raid, pvp, etc as
-- filterable in bis and regular results"; his picks: one tick list for everything, the eight kinds the lists had)
scenario("the sources you tick are the same everywhere: BiS, every slot's list and 'Drops here' leave out what is unticked", function()
    local ns, state = bisWorld(function(state)
        item(state, 2020, "Raid Helm", "INVTYPE_HEAD", { [AP] = 500 })
        item(state, 2021, "Honor Helm", "INVTYPE_HEAD", { [AP] = 400 })
        item(state, 2022, "Auction Helm", "INVTYPE_HEAD", { [AP] = 300 }, { bind = 2 })
        item(state, 2023, "Fished Helm", "INVTYPE_HEAD", { [AP] = 250 })
    end)
    local L, W, U = ns.Loadout, ns.Window, ns.Upgrades
    ns.GearData.slots[1] = table.concat({ ns.GearData.slots[1], entry(2020, { kind = "r", zone = 16597, level = 70 }),
        entry(2021, { kind = "p", level = 68 }), entry(2022, { kind = "w", level = 66 }), entry(2023, { kind = "f", level = 65 }) }, ";")
    ns.GearData.pieces = ns.GearData.pieces + 4
    ns.GearData.zones[16597] = "Hyjal Summit"
    U.Forget()
    local chip = _G.LoadoutLabForeverSources
    local function said()
        for _, words in ipairs(W.TopWords().chips) do
            if words:sub(1, 7) == "Sources" then
                return words
            end
        end
        return nil
    end
    local function head()
        local _, piece = rowOf(ns, "Head")
        return piece
    end
    equal(said(), "Sources", "everything ticked: the chip is there, and not lit")
    equal(chip.tinted, nil)
    equal(U.SourcesAll(), true)
    equal(U.SourcesWords(), nil)
    -- its menu: a tick a source, then the two ways of binding, then Everything
    local menu = Mock.menu(chip)
    local texts = {}
    for _, choice in ipairs(menu) do
        texts[#texts + 1] = choice.text .. (choice.checkbox and (choice.selected and " [x]" or " [ ]") or "")
    end
    equal(table.concat(texts, " / "), "Quests [x] / Dungeons [x] / Raids [x] / PvP [x] / Vendors [x] / Crafted [x] / World drops [x] / Named drops [x] / "
        .. "Bind on pickup [x] / Bind on equip [x] / Everything")
    -- BiS: the raid's helm first; unticked, the next source's
    L.SetMode("bis")
    Mock.frame()
    equal(head(), "Raid Helm")
    local reads, jobs = ns.Items.stats.read, U.stats.bisJobs
    pick(Mock.menu(chip), "Raids").pick()
    Mock.frame()
    equal(head(), "Honor Helm")
    equal(said(), "Sources: no raids")
    equal(chip.tinted, "lit")
    equal(ns.cdb.sourcesOff.raid, true, "kept with the character")
    equal(pick(Mock.menu(chip), "Raids").selected, false)
    equal(ns.Items.stats.read, reads, "a tick reads nothing anew")
    equal(U.stats.bisJobs, jobs, "and sorts nothing out anew")
    -- the tick again: back
    pick(Mock.menu(chip), "Raids").pick()
    Mock.frame()
    equal(head(), "Raid Helm")
    equal(said(), "Sources")
    local computes = L.stats.computes
    equal(U.SetSource("raid", true), true)
    Mock.frame()
    equal(L.stats.computes, computes, "a tick that changes nothing works nothing out")
    U.SetSource("raid", false)
    U.SetSource("pvp", false)
    Mock.frame()
    equal(head(), "Auction Helm")
    equal(said(), "Sources: no raids, no PvP")
    -- a way of binding: no bind on equip
    U.SetSource("boe", false)
    Mock.frame()
    equal(head(), "Fished Helm", "a fished piece goes with the world's drops")
    equal(said(), "Sources: no raids, no PvP, no BoE")
    U.SetSource("world", false)
    Mock.frame()
    equal(head(), "Best Helm", "the dungeon's")
    -- more unticked than ticked: said the other way round
    U.SetSource("quest", false)
    U.SetSource("vendor", false)
    equal(U.SourcesWords(), "only dungeons, crafted, named drops, no BoE")
    U.SetSource("dungeon", false)
    U.SetSource("crafted", false)
    U.SetSource("named", false)
    equal(U.SourcesWords(), "none, no BoE")
    Mock.frame()
    equal(head(), "New Helm", "nothing of the list: your own")
    equal(W.view.bis.toGet, 0)
    -- what binds on pickup alone
    pick(Mock.menu(chip), "Everything").pick()
    Mock.frame()
    equal(U.SourcesAll(), true)
    equal(head(), "Raid Helm")
    U.SetSource("bop", false)
    Mock.frame()
    equal(head(), "Auction Helm", "the one piece that binds on equip")
    U.SetSourcesAll()
    -- a slot's list and 'Drops here' go by the same ticks
    L.SetMode("mine")
    Mock.frame()
    click(ns, "Head")
    check(table.concat(listed(ns), "\n"):find("Raid Helm", 1, true), table.concat(listed(ns), "\n"))
    U.SetSource("raid", false)
    Mock.frame()
    check(not table.concat(listed(ns), "\n"):find("Raid Helm", 1, true), "not in the list either")
    check(table.concat(listed(ns), "\n"):find("Honor Helm", 1, true), table.concat(listed(ns), "\n"))
    local view = W.view
    local here = U.Here(view, { name = "Hyjal Summit", key = "raid:16597", zones = { [16597] = true }, others = {} })
    equal(#here.rows, 0, "nor among what drops in the raid")
    U.SetSource("raid", true)
    Mock.frame()
    here = U.Here(W.view, { name = "Hyjal Summit", key = "raid:16597", zones = { [16597] = true }, others = {} })
    equal(here.rows[1].piece.name, "Raid Helm")
    -- by word
    Mock.printed = {}
    Mock.slash("sources raids off")
    check(printed("sources ticked: Quests, Dungeons, PvP, Vendors, Crafted, World drops, Named drops, Bind on pickup, Bind on equip. Left out: Raids."),
        table.concat(Mock.printed, "\n"))
    equal(U.SourcesOff().raid, true)
    Mock.slash("sources boe off")
    equal(U.SourcesOff().boe, true)
    Mock.slash("sources pvp on")
    equal(U.SourcesOff().pvp, nil)
    Mock.printed = {}
    Mock.slash("sources nonsense off")
    check(printed("no source 'nonsense'."), table.concat(Mock.printed, "\n"))
    Mock.printed = {}
    Mock.slash("sources raids")
    equal(U.SourcesOff().raid, true, "a name alone changes nothing")
    check(printed("'/ll sources <name> on' or '... off'"), table.concat(Mock.printed, "\n"))
    Mock.slash("sources all")
    equal(U.SourcesAll(), true)
    equal(U.SetSource("nonsense", false), false)
    equal(next(ns.errors), nil)
end)

-- (the user, 2026-12-23, on his level 16 hunter: "it is saying that warchief's blesing and dragonslayer are only a
-- 4 dps upgrade ... there is no way this is accurate". Dragonslayer was ON him - in the sheet, so in the number
-- already - and the 4 was Warchief's haste alone; and his 55 DPS held Raptor Strike and Mongoose Bite, from range.)
scenario("each world buff says what it is worth - and one that is on you says it is in the number already", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    local view = W.view
    local rend, ony = B.Find("rend"), B.Find("ony")
    local rendWorth = W.BuffWorth(B.Known(rend).effects)
    local onyWorth = W.BuffWorth(B.Known(ony).effects)
    check(rendWorth > 0 and onyWorth > 0, rendWorth .. " " .. onyWorth)
    near(onyWorth, view.addsWorth({ flat = { ap = 140 }, percent = { physCrit = 5, spellCrit = 10 } }, {}, nil), "by the weights the set was found with")
    -- a per cent more damage is of the number itself; a per cent of a stat, of what the sheet shows
    local number = L.NumberOf(view)
    near(W.BuffWorth({ flat = {}, percent = {}, of = {}, damage = 10 }), number / 10)
    state.stats = state.stats or {}
    local agility = ns.Number(_G.UnitStat, "player", 2) or 0
    near(W.BuffWorth({ flat = {}, percent = {}, of = { agi = 10 }, damage = 0 }), view.addsWorth({ flat = { agi = agility / 10 } }, {}, nil))
    -- the ticks' menu and '/ll buffs' say it
    local menu = Mock.menu(_G.LoadoutLabForeverBuffs)
    equal(pick(menu, "Warchief's Blessing: +" .. W.Number(rendWorth) .. " DPS").selected, false)
    Mock.printed = {}
    Mock.slash("buffs")
    check(printed("Rend - Warchief's Blessing: +300 health, +10 mana per 5, 15% attack speed (Classic's numbers, not read yet) - about +"
        .. W.Number(rendWorth) .. " DPS"), table.concat(Mock.printed, "\n"))
    -- on you: named so, and ticking it adds nothing - which the words say
    state.auras = { "Rallying Cry of the Dragonslayer" }
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    local before = L.NumberOf(W.view)
    local now = W.BuffWorth(B.Known(ony).effects)
    menu = Mock.menu(_G.LoadoutLabForeverBuffs)
    local entry = pick(menu, "Rallying Cry of the Dragonslayer (on you: +" .. W.Number(now) .. " DPS, in the number already)")
    equal(entry.selected, true, "ticked as you have it")
    Mock.printed = {}
    Mock.slash("buffs")
    check(printed("- on you: about +" .. W.Number(W.BuffWorth(B.Known(ony).effects)) .. " DPS of your number is its already"), table.concat(Mock.printed, "\n"))
    -- unticked: a what-if - the number without it
    entry.pick()
    Mock.frame()
    check(L.NumberOf(W.view) < before - 1, "taken off: " .. L.NumberOf(W.view) .. " of " .. before)
    equal(B.Choices().ony, false)
    local left
    for _, choice in ipairs(Mock.menu(_G.LoadoutLabForeverBuffs)) do
        if choice.text:find("^Rallying Cry of the Dragonslayer %(on you, left out: that %+[%d%.]+ DPS is taken off%)$") then
            left = choice
        end
    end
    check(left ~= nil and left.selected == false, "the menu says so")
    Mock.printed = {}
    Mock.slash("buffs")
    check(printed("- on you, left out: a what-if"), table.concat(Mock.printed, "\n"))
    -- the buff ends: what you chose says what is so now, and is no choice any more
    state.auras = {}
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(B.Choices().ony, nil)
    equal(B.Picked().ony, nil)
    -- '/ll buffs off': back to what you have
    B.Set("rend", true)
    Mock.slash("buffs off")
    equal(next(B.Choices()), nil)
    state.auras = { "Rallying Cry of the Dragonslayer" }
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    -- the report holds what each was read as
    local rows = W.view.model.buffs.rows
    equal(rows[1].key, "ony")
    equal(rows[1].effects.flat.ap, 140)
    -- a role without a number: no worth is said
    L.SetRole("regen")
    Mock.frame()
    equal(W.BuffWorth(B.Known(rend).effects), nil)
    equal(next(ns.errors), nil)
end)

scenario("a hunter's shots are the ranged number: a strike that needs the enemy at arm's length is no part of it", function()
    local ns = start()
    local function spell(name, text, more)
        local entry = { id = #name, name = name, text = text, parsed = ns.Spells.Parse(text) }
        for key, value in pairs(more or {}) do
            entry[key] = value
        end
        return entry
    end
    local book = {
        spell("Arcane Shot", "An instant shot that causes 33 Arcane damage.", { cooldown = 6, cost = 30, power = "mana" }),
        spell("Multi-Shot", "Fires a volley at the target, hitting for 100% ranged weapon damage plus 30.", { cooldown = 10, cost = 80, power = "mana" }),
        spell("Raptor Strike", "A strong melee attack that deals 100% weapon damage plus 35.", { cooldown = 6, cost = 15, power = "mana" }),
        spell("Mongoose Bite", "Counterattack the enemy for 45 damage. Can only be performed after you dodge.", { cooldown = 5, cost = 30, power = "mana" }),
        spell("Concussive Shot", "Dazes the target and deals 20 damage.", { cooldown = 12, cost = 25, power = "mana" }),
        -- (a volley that names the enemy's melee swings is still a volley)
        spell("Crippling Volley", "Fires a volley at the target, hitting for 80% ranged weapon damage plus 10 and slowing its melee attacks.", { cooldown = 20, cost = 40, power = "mana" }),
    }
    local used, skipped = ns.Spells.For("ranged", book, {})
    local names, why = {}, {}
    for _, ability in ipairs(used) do
        names[#names + 1] = ability.name
    end
    for _, entry in ipairs(skipped) do
        why[entry.name] = entry.why
    end
    table.sort(names)
    equal(table.concat(names, ", "), "Arcane Shot, Concussive Shot, Crippling Volley, Multi-Shot")
    equal(why["Raptor Strike"], "a melee strike: not from range")
    equal(why["Mongoose Bite"], "a melee strike: not from range")
    -- in the melee role they are strikes like any other
    used = ns.Spells.For("melee", book, {})
    names = {}
    for _, ability in ipairs(used) do
        names[#names + 1] = ability.name
    end
    local melee = " " .. table.concat(names, " | ") .. " "
    check(melee:find("Mongoose Bite", 1, true) and melee:find("Raptor Strike", 1, true), melee)
end)

-- (the user, 2026-12-23: "hunter should have a ranged model and a melee model, and a swapping model where they
-- go in and out"; his picks: weave on Raptor Strike; a minimum range like Classic's; Mongoose Bite by the dodge chance)
local function hunterWorld(state)
    state.model = { ap = 500, rap = 600, crit = 10, haste = 0, spellPower = 0, healing = 0, spellCrit = 5, manaMax = 3000, regenCasting = 0, dodge = 10 }
    state.trees = { "Beast Mastery", "Marksmanship", "Survival" }
    state.sheet.swing = { 100, 140, 3 }
    state.sheet.shot = { 80, 120, 2.5 }
    state.sheet.hit.melee = 9
    state.spells = {
        { id = 3044, name = "Arcane Shot", text = "An instant shot that causes 100 Arcane damage.", cooldown = 6, cost = 30 },
        { id = 2973, name = "Raptor Strike", text = "A strong melee attack that deals 100% weapon damage plus 50.", cooldown = 6, cost = 15 },
        { id = 1495, name = "Mongoose Bite", text = "Counterattack the enemy for 45 damage. Can only be performed after you dodge.", cooldown = 5, cost = 30 },
    }
    item(state, 900, "Old Axe", "INVTYPE_2HWEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 })
    item(state, 901, "Old Bow", "INVTYPE_RANGED", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 })
    Mock.wear(16, 900)
    Mock.wear(18, 901)
end

scenario("a hunter has three numbers: at range, in melee, and in and out of melee on Raptor Strike", function()
    local ns, state = start({ class = "HUNTER" }, hunterWorld)
    local L, W, M = ns.Loadout, ns.Window, ns.Model
    open()
    equal(table.concat(L.Roles(), " "), "ranged melee weave")
    equal(W.tabs[3].words:GetText():find("In/out", 1, true) ~= nil, true, W.tabs[3].words:GetText())
    local function parts()
        local view = W.view
        check(view.model ~= nil, "the model spoke: " .. tostring(L.modelWhy))
        local by, names = {}, {}
        for _, part in ipairs(view.model.parts) do
            by[part.name] = part
            names[#names + 1] = part.name
        end
        table.sort(names)
        local why = {}
        for _, skip in ipairs(view.model.skipped) do
            why[skip.name] = skip.why
        end
        return by, table.concat(names, ", "), why, view.model.set
    end
    -- at range: the shots alone
    equal(L.RoleKey(), "ranged")
    local ranged, names, why, rangedTotal = parts()
    equal(names, "Arcane Shot, Shots")
    equal(why["Raptor Strike"], "a melee strike: not from range")
    equal(why["Mongoose Bite"], "a melee strike: not from range")
    -- in melee: swings and strikes, no shot (a minimum range, like Classic's); Mongoose Bite as often as you dodge
    L.SetRole("melee")
    Mock.frame()
    local melee
    melee, names, why = parts()
    equal(names, "Mongoose Bite, Raptor Strike, Swings")
    equal(why["Arcane Shot"], "a shot")
    equal(M.ENEMY_SWING, 2)
    near(melee["Mongoose Bite"].uses, 10 / 100 / 2, "a dodge in ten, a swing at you every two seconds")
    check(melee["Raptor Strike"].uses > melee["Mongoose Bite"].uses, "Raptor Strike on its cooldown")
    -- in and out: the shots, less a trip's worth each time Raptor Strike is ready; the strike and one swing a trip
    L.SetRole("weave")
    Mock.frame()
    local weave, total
    weave, names, why, total = parts()
    equal(names, "Arcane Shot, Melee swings (one a trip), Raptor Strike, Shots")
    equal(why["Mongoose Bite"], "only after you dodge: counted when you are the one being hit ('/ll solo on')")
    equal(M.WEAVE_TRIP, 1)
    local trips = weave["Raptor Strike"].uses
    check(trips > 0.1 and trips < 0.2, "about one in six seconds: " .. trips)
    near(weave["Shots"].amount, ranged["Shots"].amount * (1 - trips * 1), "a second of shooting a trip")
    near(weave["Melee swings (one a trip)"].uses, trips)
    check(weave["Melee swings (one a trip)"].amount > 0)
    near(weave["Arcane Shot"].amount, ranged["Arcane Shot"].amount, "the shot with a cooldown of its own is fired all the same")
    near(total, weave["Shots"].amount + weave["Arcane Shot"].amount + weave["Raptor Strike"].amount + weave["Melee swings (one a trip)"].amount)
    check(total > rangedTotal, "worth the trip here: " .. total .. " over " .. rangedTotal)
    equal(W.view.model.unit, "DPS")
    -- what a point is worth in and out: of both kinds
    local weights = W.view.model.weights
    check(weights.rap > 0 and weights.ap > 0 and weights.rangedCrit > 0 and weights.meleeCrit > 0, "both kinds count: " .. weights.rap .. " " .. weights.ap)
    -- a longer trip costs more shooting ('/ll trip')
    Mock.printed = {}
    Mock.slash("trip 2")
    Mock.frame()
    equal(L.WeaveTrip(), 2)
    check(printed("in and out: a trip into melee and back costs 2 s of shooting."), table.concat(Mock.printed, "\n"))
    weave = parts()
    near(weave["Shots"].amount, ranged["Shots"].amount * (1 - trips * 2))
    Mock.slash("trip 99")
    equal(L.WeaveTrip(), 2, "out of bounds: as it was")
    Mock.slash("trip off")
    equal(L.WeaveTrip(), 1)
    equal(ns.cdb.weaveTrip, nil)
    -- you are the one being hit: Mongoose Bite counts in and out too; and not in melee when you say you are not
    Mock.slash("tanking on")
    Mock.frame()
    weave, names = parts()
    equal(names, "Arcane Shot, Melee swings (one a trip), Mongoose Bite, Raptor Strike, Shots")
    near(weave["Mongoose Bite"].uses, 0.05)
    Mock.printed = {}
    Mock.slash("tanking off")
    check(printed("with a tank: you stand behind the enemy (your choice: '/ll solo auto' takes it back) - no parries, and what answers a dodge of yours is not counted."),
        table.concat(Mock.printed, "\n"))
    L.SetRole("melee")
    Mock.frame()
    melee, names, why = parts()
    equal(names, "Raptor Strike, Swings")
    equal(why["Mongoose Bite"], "only after you dodge: counted when you are the one being hit ('/ll solo on')")
    Mock.slash("tanking auto")
    Mock.frame()
    equal(L.BeingHit("melee"), true)
    equal(L.BeingHit("weave"), false)
    equal(ns.cdb.tanking, nil)
    -- nothing to shoot with: no number at range or in and out
    equal(next(ns.errors), nil)
    local bare = start({ class = "HUNTER" }, function(world)
        hunterWorld(world)
        world.worn[18] = nil
        world.sheet.shot = nil
    end)
    open()
    bare.Loadout.SetRole("weave")
    Mock.frame()
    equal(bare.Window.view.model, nil)
    equal(bare.Loadout.modelWhy, "nothing to shoot with")
end)

-- (the user, 2026-12-23: "same for other classes - warlocks should have a per spec model i guess, same with mages,
-- rogues etc"; his picks: a rotation per spec with the talents you really have; all classes at once)
scenario("a spec is a tab of its own: the spells that spec plays, by the model of its kind, with the talents you have", function()
    local Worth
    local function book(ns, list)
        local out = {}
        for index, row in ipairs(list) do
            local entry = { id = 1000 + index, name = row[1], text = row[2], parsed = ns.Spells.Parse(row[2]), line = row.line }
            for key, value in pairs(row[3] or {}) do
                entry[key] = value
            end
            out[index] = entry
        end
        return out
    end
    local function names(ns, role, spells)
        local used, skipped = ns.Spells.For(role, spells, {})
        local list, why = {}, {}
        for _, ability in ipairs(used) do
            list[#list + 1] = ability.name
        end
        for _, skip in ipairs(skipped) do
            why[skip.name] = skip.why
        end
        table.sort(list)
        return table.concat(list, ", "), why
    end
    local ns = start({ class = "WARLOCK" })
    Worth = ns.Worth
    -- the classes' tabs
    equal(table.concat(Worth.RolesOf("WARLOCK"), " "), "affliction demonology destruction")
    equal(table.concat(Worth.RolesOf("MAGE"), " "), "frost fire arcane")
    equal(table.concat(Worth.RolesOf("ROGUE"), " "), "combat assassination subtlety")
    equal(table.concat(Worth.RolesOf("WARRIOR"), " "), "arms fury tank")
    equal(table.concat(Worth.RolesOf("PRIEST"), " "), "healer shadow smite regen")
    equal(table.concat(Worth.RolesOf("SHAMAN"), " "), "melee caster healer regen", "a class whose roles were its specs already stays as it was")
    -- a style is worked out by the model of its kind
    equal(Worth.BaseOf("affliction"), "caster")
    equal(Worth.BaseOf("arms"), "melee")
    equal(Worth.BaseOf("melee"), "melee")
    equal(Worth.BaseOf("tank"), "tank")
    equal(ns.Model.UNITS.fire, "DPS")
    equal(Worth.ROLES.fire.name, "Fire")
    equal(Worth.ROLES.fire.hit, "spellHit")
    equal(Worth.Role("combat").hit, "meleeHit")
    -- the spec in use is the tab the window opens on
    equal(Worth.RoleOfSpec("WARLOCK", "Destruction"), "destruction")
    equal(Worth.RoleOfSpec("MAGE", "Fire"), "fire")
    equal(Worth.RoleOfSpec("ROGUE", "Subtlety"), "subtlety")
    equal(Worth.RoleOfSpec("WARRIOR", "Fury"), "fury")
    equal(Worth.RoleOfSpec("WARRIOR", "Protection"), "tank")
    equal(Worth.RoleOfSpec("PRIEST", "Shadow"), "shadow")
    equal(Worth.RoleOfSpec("PRIEST", "Discipline"), "healer")
    equal(Worth.RoleOfSpec("WARLOCK", "Something New"), "affliction", "a spec it does not know: the class's first")
    -- a warlock's three
    local lock = book(ns, {
        { "Shadow Bolt", "Sends a shadowy bolt at the enemy, causing 500 Shadow damage.", { cast = 3, cost = 300 }, line = "Destruction" },
        { "Corruption", "Corrupts the target, causing 600 Shadow damage over 18 sec.", { cost = 250 }, line = "Affliction" },
        { "Drain Life", "Transfers 70 health every 1 sec from the target to the caster. Lasts 5 sec.", { cast = 5, cost = 200 }, line = "Affliction" },
        { "Immolate", "Burns the enemy for 200 Fire damage and then an additional 400 Fire damage over 15 sec.", { cast = 2, cost = 300 }, line = "Destruction" },
        { "Searing Pain", "Inflict searing pain on the enemy target, causing 250 Fire damage.", { cast = 1.5, cost = 150 }, line = "Destruction" },
        { "Unstable Rot", "Rots the target for 300 Shadow damage over 12 sec.", { cost = 200 }, line = "Affliction" },
    })
    local used, why = names(ns, "affliction", lock)
    equal(used, "Corruption, Drain Life, Shadow Bolt, Unstable Rot", "shadow alone")
    equal(why["Immolate"], "not a spell of Affliction's school")
    used, why = names(ns, "destruction", lock)
    equal(used, "Immolate, Searing Pain, Shadow Bolt", "the bolts and the fire: no curse, no drain")
    equal(why["Corruption"], "another spec's: not Destruction's")
    equal(why["Unstable Rot"], "another spec's: not Destruction's", "one it knows no name of: by the spellbook's own tab")
    equal((names(ns, "demonology", lock)), "Corruption, Drain Life, Immolate, Searing Pain, Shadow Bolt, Unstable Rot", "everything")
    equal(Worth.STYLES.demonology.note, nil, "the demon is in the number (Pet.lua)")
    -- a mage's three, and a priest's two that do damage
    local mage = book(ns, {
        { "Frostbolt", "Launches a bolt of frost at the enemy, causing 500 Frost damage.", { cast = 3, cost = 260 } },
        { "Fireball", "Hurls a fiery ball that causes 600 Fire damage.", { cast = 3.5, cost = 400 } },
        { "Scorch", "Scorch the enemy for 230 Fire damage.", { cast = 1.5, cost = 150 } },
        { "Arcane Missiles", "Launches Arcane Missiles at the enemy, causing 230 Arcane damage each second for 5 sec.", { cast = 5, cost = 600 } },
    })
    equal((names(ns, "frost", mage)), "Frostbolt")
    equal((names(ns, "fire", mage)), "Fireball, Scorch")
    equal((names(ns, "arcane", mage)), "Arcane Missiles")
    local priest = book(ns, {
        { "Mind Blast", "Blasts the target for 500 Shadow damage.", { cast = 1.5, cooldown = 8, cost = 350 } },
        { "Smite", "Smite an enemy for 400 Holy damage.", { cast = 2.5, cost = 280 } },
    })
    equal((names(ns, "shadow", priest)), "Mind Blast")
    equal((names(ns, "smite", priest)), "Smite")
    -- a rogue's builder is its spec's; a warrior's big strike likewise
    local rogue = book(ns, {
        { "Sinister Strike", "An instant strike that causes 100% weapon damage plus 68.", { cost = 45, power = "energy" } },
        { "Backstab", "Backstab the target, causing 150% weapon damage plus 210.", { cost = 60, power = "energy" } },
        { "Hemorrhage", "An instant strike that deals 110% weapon damage.", { cost = 35, power = "energy" } },
    })
    equal((names(ns, "combat", rogue)), "Sinister Strike")
    equal((names(ns, "assassination", rogue)), "Backstab")
    equal((names(ns, "subtlety", rogue)), "Hemorrhage")
    local warrior = book(ns, {
        { "Mortal Strike", "A vicious strike that deals 100% weapon damage plus 160.", { cooldown = 6, cost = 30, power = "rage" } },
        { "Bloodthirst", "Instantly attack the target causing 300 damage.", { cooldown = 6, cost = 30, power = "rage" } },
        { "Whirlwind", "In a whirlwind of steel you attack for 100% weapon damage.", { cooldown = 10, cost = 25, power = "rage" } },
    })
    equal((names(ns, "arms", warrior)), "Mortal Strike, Whirlwind")
    equal((names(ns, "fury", warrior)), "Bloodthirst, Whirlwind")
    equal((names(ns, "melee", warrior)), "Bloodthirst, Mortal Strike, Whirlwind", "a role that is no style uses everything")
end)

scenario("a warlock's spec tabs each have their own number; Arms holds no second weapon", function()
    local ns, state = start({ class = "WARLOCK" }, function(state)
        state.model = { ap = 0, crit = 5, haste = 0, spellPower = 300, healing = 0, spellCrit = 10, manaMax = 6000, regenCasting = 0 }
        state.trees = { "Affliction", "Demonology", "Destruction" }
        state.specPoints = { [1] = { 31, 0, 20 } }
        state.spells = {
            { id = 1, name = "Shadow Bolt", text = "Sends a shadowy bolt at the enemy, causing 500 Shadow damage.", cast = 3, cost = 300 },
            { id = 2, name = "Corruption", text = "Corrupts the target, causing 600 Shadow damage over 18 sec.", cost = 250 },
            { id = 3, name = "Immolate", text = "Burns the enemy for 200 Fire damage and then an additional 400 Fire damage over 15 sec.", cast = 2, cost = 300 },
            { id = 4, name = "Searing Pain", text = "Inflict searing pain on the enemy target, causing 250 Fire damage.", cast = 1.5, cost = 150 },
            { id = 5, name = "Life Tap", text = "Converts 300 Health into 300 Mana for you." },
        }
        item(state, 1001, "Shadow Hood", "INVTYPE_HEAD", { ITEM_MOD_SHADOW_DAMAGE_SHORT = 40 })
        item(state, 1002, "Fire Hood", "INVTYPE_HEAD", { ITEM_MOD_FIRE_DAMAGE_SHORT = 60 })
        Mock.wear(1, 1001)
        Mock.carry(0, 1, 1002)
    end)
    local L, W = ns.Loadout, ns.Window
    open()
    equal(L.RoleKey(), "affliction", "the spec with the most points")
    local shown = {}
    for _, tab in ipairs(W.tabs) do
        if tab:IsShown() then
            shown[#shown + 1] = (Mock.plain(tab.words:GetText()):gsub(" [%d%.,]+$", ""))
        end
    end
    equal(table.concat(shown, " | "), "Affl | Demo | Destro")
    local function parts()
        local list = {}
        for _, part in ipairs(W.view.model.parts) do
            list[#list + 1] = part.name
        end
        table.sort(list)
        return table.concat(list, ", ")
    end
    check(W.view.model ~= nil, "the model spoke: " .. tostring(L.modelWhy))
    equal(parts(), "Corruption, Life Tap, Shadow Bolt")
    equal(W.view.role.name, "Affliction")
    -- worked out like any caster: haste and a Life Tap count, as they do in the caster's model
    check(W.view.model.weights.spellHaste ~= nil, "spell haste is weighed")
    check(type(W.view.model.lifeTap) == "table" and W.view.model.lifeTap.mana == 300, "a warlock's Life Tap, in its spec's tab too")
    equal(W.TopWords().target, "A boss, 3 levels above you")
    local _, piece = rowOf(ns, "Head")
    equal(piece, "Shadow Hood", "shadow damage is the one that counts here")
    local affliction = W.view.model.set
    -- Destruction: the fire too - and the hood of fire damage is worth something now
    L.SetRole("destruction")
    Mock.frame()
    equal(L.RoleKey(), "destruction")
    check(parts():find("Immolate", 1, true) and not parts():find("Corruption", 1, true), "the fire is cast, the curse is not: " .. parts())
    check(W.view.model.weights.fireDamage > 0, "a point of fire damage counts")
    check(W.view.model.set ~= affliction, "a number of its own")
    -- Demonology: everything, and the row of what is left out says the demon is
    L.SetRole("demonology")
    Mock.frame()
    check(parts():find("Corruption", 1, true) and parts():find("Immolate", 1, true), "both kinds: " .. parts())
    Mock.printed = {}
    Mock.slash("model")
    check(printed("Demonology: only the spells this spec plays, with the talents you have now."), table.concat(Mock.printed, "\n"))
    check(printed("Pet: not in the number (no pet seen yet: call it once with the window open)."), table.concat(Mock.printed, "\n"))
    -- a role kept from before the specs had tabs ("caster") is none now: the spec's own is taken
    ns.cdb.role = "caster"
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(L.RoleKey(), "affliction")
    equal(next(ns.errors), nil)

    -- Arms holds no second weapon; Fury does
    local function warrior(role)
        local world = start({ class = "WARRIOR", dualWield = true }, function(state)
            item(state, 900, "Main Sword", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40, [AP] = 10 })
            item(state, 901, "Second Sword", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 38, [AP] = 10 })
            Mock.wear(16, 900)
            Mock.wear(17, 901)
        end)
        world.Loadout.SetRole(role)
        open()
        Mock.frame()
        local _, off = rowOf(world, "Off hand")
        return off, world.Window.view
    end
    local off, view = warrior("fury")
    equal(off, "Second Sword")
    equal(view.dualWield, true)
    off, view = warrior("arms")
    check(off ~= "Second Sword", "no second weapon: " .. tostring(off))
    equal(view.dualWield, false)
    equal(view.dualWieldFrom, "Arms: no second weapon")
end)

-- (the user, 2026-12-23: "pets and demons absolutely need to be modeled"; "pets get stats from their owner")
scenario("a hunter's pet is in the number: its swings and its own abilities, and your ranged attack power feeds it", function()
    local ns, state = start({ class = "HUNTER" }, function(state)
        hunterWorld(state)
        state.pet = { name = "Fluffy", family = "Cat", level = 60, damage = { 60, 80 }, speed = 2, ap = 200, spells = {
            { id = 9001, name = "Claw", text = "Claw the enemy, causing 30 damage.", cost = 25, powerType = 2 },
            { id = 9002, name = "Bite", text = "Bite the enemy, causing 90 damage.", cooldown = 10, cost = 35, powerType = 2 },
            { id = 9003, name = "Growl", text = "Taunt the target, increasing the likelihood the creature will focus attacks on you." },
        } }
    end)
    local L, W, M, P = ns.Loadout, ns.Window, ns.Model, ns.Pet
    open()
    local view = W.view
    check(view.model ~= nil, "the model spoke: " .. tostring(L.modelWhy))
    local by = {}
    for _, part in ipairs(view.model.parts) do
        by[part.name] = part
    end
    check(by["Cat: swings"] and by["Cat: swings"].amount > 0, "its swings are a part")
    check(by["Cat: Bite"] and by["Cat: Claw"], "and its abilities")
    equal(by["Cat: Growl"], nil, "what does no damage is none")
    near(by["Cat: Bite"].uses, 0.1, "once a cooldown")
    equal(P.FOCUS_PER_SECOND, 6)
    near(by["Cat: Claw"].uses, (6 - 0.1 * 35) / 25, "as often as the focus left pays for")
    -- the swings by the hand: what a swing does, how often, what lands, what armor stops
    local target = view.model.state.target
    local lands = 1 - target.meleeMiss / 100 - target.dodge / 100
    local strike = lands + 0.05 * (target.weaponCrit - 1)
    near(by["Cat: swings"].amount, 70 / 2 * strike * (1 - target.armor))
    near(by["Cat: Bite"].each, 90 * strike * (1 - target.armor))
    -- the number is yours and the pet's together
    local own = 0
    for name, part in pairs(by) do
        if name:sub(1, 5) ~= "Cat: " then
            own = own + part.amount
        end
    end
    near(view.model.set, own + by["Cat: swings"].amount + by["Cat: Bite"].amount + by["Cat: Claw"].amount)
    -- your ranged attack power feeds it: Classic's 22% until the game has shown its own
    local pet = view.model.pet
    equal(pet.shares.owner, "rap")
    near(pet.shares.ap, 0.22)
    equal(pet.shares.from, "Classic's rule")
    equal(pet.shares.learned, nil)
    equal(pet.out, true)
    near(pet.ownerAt, 600)
    local base = M.PetDps(view.model.state)
    local more = M.PetDps(M.Apply(view.model.state, { rap = 140 }))
    near(more - base, 140 * 0.22 / 14 * 2 / 2 * strike * (1 - target.armor), "22% of it as attack power on the swings")
    local alone = M.Copy(view.model.state)
    alone.pet = nil
    local without = M.Weights("ranged", alone, view.model.abilities).weights.rap
    check(view.model.weights.rap > without + 1e-6, "so a point of ranged attack power is worth more with a pet: " .. view.model.weights.rap .. " over " .. without)
    -- '/ll model' says it
    Mock.printed = {}
    Mock.slash("model")
    check(printed("Pet: Cat - a swing of 70 every 2 s, 2 abilities."), table.concat(Mock.printed, "\n"))
    check(printed("It takes 22% of your ranged attack power as attack power - Classic's rule (not measured yet: 1 look; change a piece with the pet out)."),
        table.concat(Mock.printed, "\n"))
    -- the pet is put away: the number keeps it as it was last seen
    equal(ns.cdb.pet.family, "Cat", "kept with the character")
    state.pet = nil
    Mock.fire("UNIT_PET", "player")
    Mock.frame()
    check(W.view.model.pet ~= nil and W.view.model.pet.out == false, "as it was last seen")
    near(W.view.model.set, view.model.set)
    Mock.printed = {}
    Mock.slash("model")
    check(printed("Pet: Cat (not out: as it was last seen)"), table.concat(Mock.printed, "\n"))
    -- switched off: no part of the number
    Mock.slash("ability pet off")
    Mock.frame()
    equal(W.view.model.pet, nil)
    near(W.view.model.set, own)
    Mock.slash("ability pet on")
    -- a healer's number holds no pet
    equal(M.PetDps({}), 0)
    equal(next(ns.errors), nil)
end)

scenario("what a pet takes of your stats is learned from the game: your stat and the pet's, seen to move together", function()
    local ns, state = start({ class = "HUNTER" }, function(state)
        hunterWorld(state)
        state.pet = { name = "Fluffy", family = "Cat", level = 60, damage = { 60, 80 }, speed = 2, ap = 200, spells = {} }
    end)
    local L, W, P = ns.Loadout, ns.Window, ns.Pet
    open()
    equal(#ns.cdb.petLooks.Cat, 1, "a look: your ranged attack power, its attack power")
    equal(ns.cdb.petLooks.Cat[1].owner, 600)
    equal(ns.cdb.petLooks.Cat[1].ap, 200)
    -- the same again: not a second look
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(#ns.cdb.petLooks.Cat, 1)
    -- a little more of your stat: a look, but not far enough apart to take a share from
    state.model.rap, state.pet.ap = 610, 203
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(#ns.cdb.petLooks.Cat, 2)
    equal(W.view.model.pet.shares.learned, nil, "ten apart: not yet")
    near(W.view.model.pet.shares.ap, 0.22)
    -- you changed a piece: 100 more of yours, 30 more of the pet's - it takes 30%, not Classic's 22
    state.model.rap, state.pet.ap = 700, 230
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(#ns.cdb.petLooks.Cat, 3)
    local shares = W.view.model.pet.shares
    equal(shares.learned, true)
    near(shares.ap, 0.3)
    equal(shares.from, "measured in the game, over 3 looks")
    Mock.printed = {}
    Mock.slash("model")
    check(printed("It takes 30% of your ranged attack power as attack power - measured in the game, over 3 looks."), table.concat(Mock.printed, "\n"))
    -- nothing absurd is believed, and a share is never less than nothing
    ns.cdb.petLooks.Cat = { { owner = 100, ap = 0, cast = 0, level = 60 }, { owner = 200, ap = 900, cast = 0, level = 60 } }
    near(P.Shares({ family = "Cat" }, "HUNTER").ap, P.MOST)
    ns.cdb.petLooks.Cat = { { owner = 100, ap = 500, cast = 0, level = 60 }, { owner = 200, ap = 100, cast = 0, level = 60 } }
    near(P.Shares({ family = "Cat" }, "HUNTER").ap, 0)
    -- the pet grew a level: what was seen of it is of another pet
    state.pet.level = 61
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(#ns.cdb.petLooks.Cat, 1)
    equal(W.view.model.pet.shares.learned, nil)
    -- the report has the pet, the looks and the shares
    local report = P.Report("HUNTER")
    equal(report.pet.family, "Cat")
    equal(#report.looks, 1)
    equal(report.shares.owner, "rap")
    equal(next(ns.errors), nil)
end)

scenario("a warlock's demon: an imp casts and does not swing, and your spell damage feeds its casts", function()
    local ns, state = start({ class = "WARLOCK" }, function(state)
        state.model = { ap = 0, crit = 5, haste = 0, spellPower = 300, healing = 0, spellCrit = 10, manaMax = 6000, regenCasting = 0 }
        state.trees = { "Affliction", "Demonology", "Destruction" }
        state.specPoints = { [1] = { 0, 41, 10 } }
        state.spells = {
            { id = 1, name = "Shadow Bolt", text = "Sends a shadowy bolt at the enemy, causing 500 Shadow damage.", cast = 3, cost = 300 },
        }
        state.pet = { name = "Zigtip", family = "Imp", level = 60, damage = { 10, 20 }, speed = 2, ap = 50, spells = {
            { id = 9101, name = "Firebolt", text = "Deals 100 Fire damage to a target.", cast = 2, cost = 40 },
        } }
    end)
    local L, W, M = ns.Loadout, ns.Window, ns.Model
    open()
    equal(L.RoleKey(), "demonology")
    local view = W.view
    check(view.model ~= nil, "the model spoke: " .. tostring(L.modelWhy))
    local by = {}
    for _, part in ipairs(view.model.parts) do
        by[part.name] = part
    end
    equal(by["Imp: swings"], nil, "a demon that casts does not swing")
    near(by["Imp: Firebolt"].uses, 0.5, "a cast every two seconds")
    local target = view.model.state.target
    local lands = 1 - math.max(target.spellMissFloor, target.spellMiss) / 100
    near(by["Imp: Firebolt"].each, 100 * lands * (1 - M.Resisted(view.model.state, "fire")))
    -- the starting rule for a demon, said to be a guess; your spell damage is the stat it feeds on
    local pet = view.model.pet
    equal(pet.shares.owner, "spell")
    near(pet.shares.spell, 0.15)
    near(pet.ownerAt, 300)
    local base = M.PetDps(view.model.state)
    local more = M.PetDps(M.Apply(view.model.state, { spellDamage = 100 }))
    near(more - base, 100 * 0.15 * 0.5 * lands * (1 - M.Resisted(view.model.state, "fire")), "15% of it on every cast")
    Mock.printed = {}
    Mock.slash("model")
    check(printed("It takes 57% of your spell damage as attack power and 15% on a cast of its own - the later games' rule - a guess for Forever"),
        table.concat(Mock.printed, "\n"))
    -- a class with no rule known: the pet is counted as it is, and takes nothing
    equal(ns.Pet.Shares({ family = "Wolf" }, "SHAMAN").ap, 0)
    equal(ns.Pet.Shares({ family = "Wolf" }, "SHAMAN").owner, "ap")
    equal(next(ns.errors), nil)
end)

-- (the user, 2026-12-23: "maybe have rogue (solo) and rogue (w tank)")
scenario("solo or with a tank: solo the enemy faces you - it parries, Backstab is out; with a tank you stand behind it", function()
    local function rogueWorld(state)
        state.model = { ap = 800, crit = 20, haste = 0, spellPower = 0, healing = 0, spellCrit = 0, manaMax = 0, regenCasting = 0 }
        state.trees = { "Assassination", "Combat", "Subtlety" }
        state.specPoints = { [1] = { 31, 20, 0 } }
        state.sheet.swing = { 80, 120, 1.8 }
        state.sheet.hit.melee = 0
        state.spells = {
            { id = 1, name = "Sinister Strike", text = "An instant strike that causes 100% weapon damage plus 68.", cost = 45, powerType = 3 },
            { id = 2, name = "Backstab", text = "Backstab the target, causing 150% weapon damage plus 210. Must be behind the target.", cost = 60, powerType = 3 },
        }
        item(state, 900, "Old Dagger", "INVTYPE_WEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 })
        Mock.wear(16, 900)
    end
    local ns, state = start({ class = "ROGUE" }, rogueWorld)
    local L, W, M = ns.Loadout, ns.Window, ns.Model
    open()
    equal(L.RoleKey(), "assassination")
    local function look()
        local view = W.view
        check(view.model ~= nil, "the model spoke: " .. tostring(L.modelWhy))
        local names, why = {}, {}
        for _, part in ipairs(view.model.parts) do
            names[#names + 1] = part.name
        end
        table.sort(names)
        for _, skip in ipairs(view.model.skipped) do
            why[skip.name] = skip.why
        end
        return table.concat(names, ", "), why, view.model.set, view.model.state
    end
    local function chip()
        for _, words in ipairs(W.TopWords().chips) do
            if words == "Solo" or words == "With a tank" then
                return words
            end
        end
        return nil
    end
    -- unsaid: with a tank - behind the enemy, Backstab is the builder, nothing is parried
    local names, why, behind, state1 = look()
    equal(names, "Backstab, Swings")
    equal(state1.solo, nil)
    equal(chip(), "With a tank")
    equal(_G.LoadoutLabForeverSolo.tinted, nil, "as the role has it: not lit")
    equal(L.BeingHit("assassination"), false)
    equal(L.CanSolo("assassination"), true)
    equal(L.CanSolo("fire"), false)
    local tablesBehind = M.Tables(state1)
    -- its menu has both, side by side
    local menu = Mock.menu(_G.LoadoutLabForeverSolo)
    equal(menu[1].text, "Solo: it faces you (parries; no Backstab)")
    equal(menu[2].text, "With a tank: you stand behind it")
    equal(menu[3].text, "As the role has it")
    equal(menu[3].selected, true)
    menu[1].pick()
    Mock.frame()
    -- solo: it faces you - no Backstab (the tab has no other builder), and it parries
    local solo, state2
    names, why, solo, state2 = look()
    equal(names, "Swings")
    equal(why["Backstab"], "must be behind the enemy: not solo, when it faces you ('/ll solo off')")
    equal(state2.solo, true)
    equal(chip(), "Solo")
    equal(_G.LoadoutLabForeverSolo.tinted, "lit")
    equal(ns.cdb.tanking, true)
    local tablesFront = M.Tables(state2)
    near(tablesBehind.whiteLands - tablesFront.whiteLands, 0.14, "a boss parries 14 swings in a hundred from the front")
    check(solo < behind, "less of a number: " .. solo .. " under " .. behind)
    -- Combat, solo: Sinister Strike needs no back
    L.SetRole("combat")
    Mock.frame()
    names = look()
    equal(names, "Sinister Strike, Swings")
    -- by word, and back to what the role has
    Mock.printed = {}
    Mock.slash("solo off")
    check(printed("with a tank: you stand behind the enemy (your choice: '/ll solo auto' takes it back)"), table.concat(Mock.printed, "\n"))
    equal(ns.cdb.tanking, false)
    Mock.frame()
    equal(chip(), "With a tank")
    equal(_G.LoadoutLabForeverSolo.tinted, "lit", "your choice, though it says what the role would")
    Mock.printed = {}
    Mock.slash("solo auto")
    check(printed("with a tank: you stand behind the enemy (as the role has it: '/ll solo on' or 'off' says otherwise)"), table.concat(Mock.printed, "\n"))
    equal(ns.cdb.tanking, nil)
    Mock.slash("solo sideways")
    equal(ns.cdb.tanking, nil)
    -- against a player nothing is parried by this rule (it has its own), and a role with no front has no chip
    local player = M.Copy(state2)
    player.target = M.Copy(state2.target)
    player.target.player = true
    near(M.Tables(player).whiteLands, tablesBehind.whiteLands)
    equal(next(ns.errors), nil)
    local mage = start({ class = "MAGE" })
    open()
    for _, words in ipairs(mage.Window.TopWords().chips) do
        check(words ~= "Solo" and words ~= "With a tank", "no such chip for a caster")
    end
end)

------------------------------------------------------------------------
-- Natural buffs (from players) and debuffs on the enemy; the disclaimer on the number
------------------------------------------------------------------------
scenario("a natural buff's own words are read into what it gives", function()
    local ns = reporter()
    local B = ns.WorldBuffs
    equal(B.Parse("Power infuses the target, increasing their Stamina by 54 for 30 min.").flat.sta, 54)
    equal(B.Parse("Increases the target's Intellect by 31 for 30 min.").flat.int, 31)
    equal(B.Parse("Holy power infuses the target, increasing their Spirit by 40 for 30 min.").flat.spi, 40)
    equal(B.Parse("The warrior shouts, increasing the melee attack power of all party members within 20 yards by 185.  Lasts 2 min.").flat.ap, 185)
    equal(B.Parse("Increases the attack power of party members within 45 yards by 100.  Lasts 30 min.").flat.ap, 100)
    local mark = B.Parse("Increases the friendly target's armor by 285, all attributes by 12 and all resistances by 20 for 30 min.")
    equal(mark.flat.armor, 285)
    equal(mark.flat.str, 12)
    equal(mark.flat.spi, 12)
    equal(mark.flat.sta, 12, "the attributes once - not the resistances' number too")
    local kings = B.Parse("Places a Blessing on the friendly target, increasing total stats by 10% for 5 min.")
    equal(kings.of.str, 10)
    equal(kings.of.spi, 10)
    equal(next(kings.flat), nil)
    equal(B.Parse("Places a Blessing on the friendly target, restoring 33 mana every 5 seconds for 5 min.").flat.mp5, 33)
    near(B.Parse("Summons a Mana Spring Totem with 5 health at the feet of the caster for 1 min that restores 10 mana every 2 seconds to group members within 20 yards.").flat.mp5, 25)
    local earth = B.Parse("Summons a Strength of Earth Totem with 5 health at the feet of the caster.  The totem increases the strength of party members within 20 yards by 61.  Lasts 2 min.")
    equal(earth.flat.str, 61)
    equal(earth.flat.health, nil, "the totem's own health is not yours")
    local pack = B.Parse("While in Cat Form, Bear Form, or Dire Bear Form, the Leader of the Pack increases the Critical Strike chance of all party or raid members within 45 yards by 3%.")
    equal(pack.percent.physCrit, 3)
    equal(pack.percent.spellCrit, 3, "the game's words name no kind: both")
    local old = B.Parse("Increases ranged and melee critical strike chance by 3%.")
    equal(old.percent.physCrit, 3)
    equal(old.percent.spellCrit, nil)
    equal(B.Parse("Increases spell critical strike chance by 3%.").percent.spellCrit, 3)
    local both = B.Parse("Increases melee and ranged critical strike chance by 2%.")
    equal(both.percent.physCrit, 2)
    equal(both.percent.spellCrit, nil)
    equal(B.Parse("Increases Stamina by 10%.").of.sta, 10, "a per cent of a stat is still one")
    -- on the enemy
    local sunder = B.ParseEnemy("Sunders the target's armor, reducing it by 450 per Sunder Armor and causes a high amount of threat.  Can be applied up to 5 times.  Lasts 30 sec.")
    equal(sunder.armor, 2250, "at its five")
    equal(B.ParseEnemy("Decrease the armor of the target by 505 for 40 sec.  While affected, the target cannot stealth or turn invisible.").armor, 505)
    local reckless = B.ParseEnemy("Curses the target with recklessness, increasing melee attack power by 90 but reducing armor by 640 for 2 min.")
    equal(reckless.armor, 640, "its armor - not the attack power it gains")
    local elements = B.ParseEnemy("Curses the target for 5 min, reducing Fire and Frost resistances by 75 and increasing Fire and Frost damage taken by 10%.")
    equal(elements.resist.fire, 75)
    equal(elements.resist.frost, 75)
    equal(elements.resist.shadow, nil)
    equal(elements.taken.fire, 10)
    equal(elements.taken.frost, 10)
    equal(elements.armor, 0)
    local every = B.ParseEnemy("Curses the target for 5 min, increasing magic damage taken by 8%.")
    equal(every.taken.all, 8, "no school named: all of them")
    equal(B.ParseEnemy("Taking 15% increased Shadow damage from the caster."), nil, "the caster's own: no help to you")
    equal(B.ParseEnemy("Stuns the target for 3 sec."), nil)
    equal(B.ParseEnemy(""), nil)
    equal(B.ParseEnemy(nil), nil)
end)

scenario("a natural buff comes at the rank your level can receive; a debuff at the rank a caster of your level has", function()
    local ns = reporter()
    local B = ns.WorldBuffs
    local might, spirit, sunder, ony = B.Find("might"), B.Find("divine spirit"), B.Find("sunder"), B.Find("ony")
    equal(might.section, "natural")
    equal(B.RankOf(might, 60).spell, 19838)
    equal(B.RankOf(might, 16).spell, 19835, "the rank of level 22: ten levels above you at most")
    equal(B.RankOf(might, 11).spell, 19834)
    equal(B.RankOf(might, 1).spell, 19740)
    equal(B.RankOf(spirit, 19), nil, "its first rank is level 30: not for a level 19")
    equal(B.RankOf(spirit, 20).spell, 14752)
    equal(sunder.enemy, true)
    equal(B.RankOf(sunder, 21).spell, 7386, "a caster of your level: no ten levels of reach")
    equal(B.RankOf(sunder, 22).spell, 7405)
    equal(B.RankOf(sunder, 60).spell, 11597)
    equal(B.RankOf(sunder, 9), nil)
    equal(B.RankOf(ony, 5).spell, 22888, "a world buff has no ranks")
    equal(B.Find("fort").key, "fort")
    equal(B.Find("prayer of fortitude").key, "fort", "by the name of its group form too")
    equal(B.Find("faerie").key, "ff")
end)

scenario("a natural buff you tick is in the number with the caster's talent - against a raid too", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    placeData(ns)
    _G.C_Spell.RequestLoadSpellData = function() end
    local base = W.view.model
    local ap, now = base.state.ap, base.now
    equal(B.Set("might", true), true)
    Mock.frame()
    local with = W.view.model
    near(with.state.ap - ap, 155 * 1.2, "Classic's 155, and the caster's Improved Blessing of Might")
    check(with.now > now, "more damage with it")
    equal(#with.buffs.rows, 1)
    local row = with.buffs.rows[1]
    equal(row.key, "might")
    equal(row.section, "natural")
    equal(row.sign, 1)
    equal(row.from, "classic")
    equal(row.level, 52, "the rank it was counted at")
    equal(ns.cdb.worldBuffs.might, true)
    equal(chipsOf(ns), "Natural: +Might")
    equal(W.chips.natural.tinted, "lit")
    equal(table.concat(W.BuffLines(with.buffs), " "), "Natural buffs counted: Might. By Classic's numbers - the game has not given its own words yet: Might.")
    -- the game's own words stand once it gives them
    buffTexts({ [19838] = "Places a Blessing on the friendly target, increasing attack power by 200 for 5 min." })
    Mock.fire("SPELL_DATA_LOAD_RESULT", 19838, true)
    Mock.frame()
    near(W.view.model.state.ap - ap, 240)
    equal(W.view.model.buffs.rows[1].from, "game")
    -- a raid takes no natural buff away
    local before = L.TargetKey()
    L.SetTargetKey("enc:3349")
    Mock.frame()
    equal(W.view.model.buffs.rows[1].sign, 1, "counted against a raid boss")
    equal(chipsOf(ns):find("Natural: +Might", 1, true) ~= nil, true)
    -- a per cent of your stats, and a stat
    L.SetTargetKey(before)
    B.Set("might", false)
    B.Set("fort", true)
    B.Set("kings", true)
    Mock.frame()
    local rows = W.view.model.buffs.rows
    equal(#rows, 2)
    equal(rows[1].key, "fort")
    near(rows[1].effects.flat.sta, 54 * 1.3)
    equal(rows[2].key, "kings")
    equal(rows[2].effects.of.agi, 10)
    equal(chipsOf(ns), "Natural: +Fort, +Kings")
    -- back to what you have
    B.Clear()
    Mock.frame()
    equal(#W.view.model.buffs.rows, 0)
    near(W.view.model.state.ap, ap)
    equal(chipsOf(ns), "")
    -- a rank new in Forever that the game has not told of, and Classic never had: named, and not counted
    state.level = 25
    B.Set("trueshot", true)
    W.Refresh()
    Mock.frame()
    local row = W.view.model.buffs.rows[1]
    equal(row.key, "trueshot")
    equal(row.level, 32)
    equal(row.unread, true)
    equal(row.sign, 0)
    equal(W.view.model.buffs.outputs, nil, "nothing added")
    equal(table.concat(W.BuffLines(W.view.model.buffs), " "), "Not counted - the game has not told what it does yet: Trueshot.")
end)

scenario("a natural buff that is on you is ticked and in your numbers already - unticked, it is taken out", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    local ap = W.view.model.state.ap
    state.auras = { "Greater Blessing of Might", "Strength of Earth" }
    ns:Fire("CHOICE_CHANGED")
    Mock.frame()
    equal(B.On().might, true, "by its greater form's name")
    equal(B.On().soe, true, "a totem's buff has the totem's name less the word")
    equal(B.Picked().might, true)
    equal(B.Choices().might, nil)
    local rows = W.view.model.buffs.rows
    equal(#rows, 2)
    equal(rows[1].sign, 0, "in the sheet: not added again")
    near(W.view.model.state.ap, ap)
    equal(chipsOf(ns), "", "as you have them: no what-if")
    equal(W.chips.natural.said, "Natural buffs: 2 on you")
    equal(W.chips.natural.tinted, nil)
    equal(W.BuffLines(W.view.model.buffs), nil)
    B.Set("might", false)
    Mock.frame()
    equal(W.view.model.buffs.rows[1].sign, -1)
    near(W.view.model.state.ap, ap - 155 * 1.2)
    equal(chipsOf(ns), "Natural: no Might")
    equal(table.concat(W.BuffLines(W.view.model.buffs), " "),
        "Natural buffs taken out (on you now, and unticked: a what-if): Might. By Classic's numbers - the game has not given its own words yet: Might.")
    -- in a raid instance it is still in your numbers: nothing like a world buff's rule
    B.Set("might", true)
    _G.IsInInstance = function() return true, "raid" end
    W.Refresh()
    Mock.frame()
    equal(W.view.model.buffs.rows[1].sign, 0)
    near(W.view.model.state.ap, ap)
end)

scenario("debuffs on the enemy lower its armor and its resistance and raise what it takes", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    _G.C_Spell.RequestLoadSpellData = function() end
    local base = W.view.model
    local armor, now = base.state.target.armorValue, base.now
    check(armor > 2250, "a boss has armor to lose: " .. tostring(armor))
    equal(base.buffs.enemy.armor, 0)
    equal(#base.buffs.enemy.rows, 0)
    B.Set("sunder", true)
    Mock.frame()
    local with = W.view.model
    equal(with.state.target.armorValue, armor - 2250)
    check(with.state.target.armor < base.state.target.armor, "less of a hit stopped")
    check(with.now > now, "more damage")
    equal(#with.buffs.rows, 0, "not a buff of yours")
    equal(with.buffs.enemy.rows[1].key, "sunder")
    equal(with.buffs.enemy.rows[1].from, "classic")
    equal(chipsOf(ns), "Natural: +Sunder")
    equal(table.concat(W.BuffLines(with.buffs), " "),
        "On the enemy: Sunder Armor (-2250 armor). By Classic's numbers - the game has not given its own words yet: Sunder.")
    -- Faerie Fire beside it; Expose Armor in its place (one of the two stands)
    B.Set("ff", true)
    Mock.frame()
    equal(W.view.model.state.target.armorValue, armor - 2250 - 505)
    B.Set("expose", true)
    Mock.frame()
    equal(B.Picked().sunder, nil, "Expose Armor and Sunder Armor do not stand together")
    equal(W.view.model.state.target.armorValue, armor - 1700 - 505)
    -- never below none
    L.SetTargetArmor(300)
    Mock.frame()
    equal(W.view.model.state.target.armorValue, 0)
    L.SetTargetArmor(nil)
    B.Clear()
    -- a curse whose words the game has not given, and Classic has none for: named, and not counted
    B.Set("elements", true)
    Mock.frame()
    local row = W.view.model.buffs.enemy.rows[1]
    equal(row.key, "elements")
    equal(row.unread, true)
    equal(W.view.model.state.target.taken.fire, nil)
    equal(table.concat(W.BuffLines(W.view.model.buffs), " "), "Not counted - the game has not told what it does yet: Elements.")
    buffTexts({ [1311680] = "Curses the target for 5 min, reducing Fire and Frost resistances by 75 and increasing Fire and Frost damage taken by 10%." })
    Mock.fire("SPELL_DATA_LOAD_RESULT", 1311680, true)
    Mock.frame()
    with = W.view.model
    equal(with.buffs.enemy.rows[1].unread, nil)
    equal(with.state.target.taken.fire, 10)
    equal(with.state.target.taken.frost, 10)
    equal(with.buffs.enemy.resist.fire, 75)
    -- what it takes more of is in the damage of that school: a fire spell does 10% more, a nature one the same
    local M = ns.Model
    local fire = { school = "fire", flat = 100, cast = 1.5 }
    local nature = { school = "nature", flat = 100, cast = 1.5 }
    local plain = { }
    for key, value in pairs(with.state) do plain[key] = value end
    plain.target = {}
    for key, value in pairs(with.state.target) do plain.target[key] = value end
    plain.target.taken = {}
    near(M.Value(with.state, fire, M.Tables(with.state)) / M.Value(plain, fire, M.Tables(plain)), 1.1)
    near(M.Value(with.state, nature, M.Tables(with.state)) / M.Value(plain, nature, M.Tables(plain)), 1)
    -- one that names no school is on magic: every school, and no swing
    near(M.Taken({ target = { taken = { all = 8 } } }, "shadow"), 1.08)
    near(M.Taken({ target = { taken = { all = 8, shadow = 10 } } }, "shadow"), 1.18)
    near(M.Taken({ target = { taken = { all = 8 } } }, "physical"), 1)
    near(M.Taken({ target = {} }, "fire"), 1)
end)

scenario("natural buffs have a section of their own: a chip, a branch under '+', and '/ll buffs'", function()
    local ns, state = reporter()
    local L, W, B = ns.Loadout, ns.Window, ns.WorldBuffs
    local chip = _G.LoadoutLabForeverNatural
    equal(chip:IsShown(), true)
    equal(chip.said, "Natural buffs")
    equal(chip.tinted, nil)
    equal(_G.LoadoutLabForeverBuffs.said, "World buffs", "the world buffs keep their own")
    local own = Mock.menu(chip)
    equal(own[1].text, "Tick all: a full group's buffs")
    equal(own[2].text, "Back to what you have")
    local might = pick(own, "Blessing of Might: +" .. W.Number(W.BuffWorth(B.Known(B.Find("might")).effects)) .. " DPS")
    equal(might.checkbox, true)
    equal(might.selected, false)
    pick(own, "Sunder Armor (on the enemy): -2250 armor")
    pick(own, "Curse of the Elements (on the enemy): not read yet")
    for _, entry in ipairs(own) do
        check(not entry.text:find("Rallying Cry", 1, true), "no world buff among them")
    end
    equal(#Mock.menu(_G.LoadoutLabForeverBuffs), 12, "and no natural buff among the world buffs")
    might.pick()
    Mock.frame()
    equal(B.Picked().might, true)
    equal(chip.said, "Natural: +Might")
    -- under '+', a branch of its own - against a raid too, where the world buffs' branch is gone
    local branch = pick(Mock.menu(_G.LoadoutLabForeverAdd), "Natural buffs")
    equal(branch.items[1].text, "Tick all: a full group's buffs")
    -- all of them: every buff on you your level can have - not the enemy's debuffs
    own[1].pick()
    Mock.frame()
    equal(B.Picked().fort, true)
    equal(B.Picked().kings, true)
    equal(B.Picked().spring, true)
    equal(B.Picked().sunder, nil)
    equal(chip.said, "Natural: +Fort, +Spirit, +Might +12 more")
    -- back to what you have: this section's ticks - a world buff you ticked stays
    B.Set("ony", true)
    own[2].pick()
    Mock.frame()
    equal(B.Picked().ony, true)
    equal(B.Picked().fort, nil)
    equal(chip.said, "Natural buffs")
    B.Clear("world")
    equal(next(B.Picked()), nil)
    -- the command lists both sections, and ticks either
    Mock.printed = {}
    Mock.slash("buffs")
    check(printed("World buffs counted in the number - ticked as you have them, unless you chose otherwise:"), "the world buffs' head")
    check(printed("Natural buffs - from players; they count against a raid too. At the rank your level can receive, with the caster's talent:"), "the natural buffs' head")
    check(printed("[ ] Fort - Power Word: Fortitude: +70.2 Stamina (Classic's numbers, not read yet)"), "a buff, by its rank and talent")
    check(printed("On the enemy:"), "the debuffs' head")
    check(printed("[ ] Sunder - Sunder Armor: -2250 armor (Classic's numbers, not read yet)"), "a debuff")
    check(printed("[ ] Elements - Curse of the Elements: not read yet - the game has not told what it does"), "one with no numbers")
    Mock.slash("buffs fort")
    equal(B.Picked().fort, true)
    Mock.slash("buffs sunder on")
    equal(B.Picked().sunder, true)
    Mock.slash("buffs all")
    equal(B.Picked().wisdom, true, "'all': a full group's buffs")
    Mock.slash("buffs off")
    equal(next(B.Picked()), nil, "'off': both sections back to what you have")
    -- a low character is offered what it can receive
    state.level = 12
    local low = {}
    for _, entry in ipairs(Mock.menu(chip)) do
        low[#low + 1] = entry.text
    end
    local all = table.concat(low, " / ")
    check(not all:find("Divine Spirit", 1, true), "Divine Spirit starts at 30: not for a level 12 - " .. all)
    check(all:find("Blessing of Kings", 1, true), "Kings is a level 20 spell: within reach of a level 12")
    check(all:find("Power Word: Fortitude", 1, true), "Fortitude is")
    check(all:find("Sunder Armor", 1, true), "Sunder Armor's first rank is a level 10 warrior's")
    check(not all:find("Faerie Fire", 1, true), "Faerie Fire is a level 18 druid's: not yet")
end)

scenario("the number says what it is: made to compare gear, an average with an optimal rotation", function()
    local ns = reporter()
    local W = ns.Window
    equal(W.Disclaimer("DPS"), "This DPS number is made to show relative improvements between gear. Yours may be lower or higher on any given fight; "
        .. "on average it will come out to this with an optimal rotation.")
    check(W.Disclaimer("HPS"):find("This HPS number", 1, true), "in the role's unit")
    -- on the number's row
    local row = _G.LoadoutLabForeverTarget
    row.scripts.OnEnter(row)
    equal(_G.GameTooltip.shown, true)
    check(table.concat(_G.GameTooltip.lines, " / "):find(W.Disclaimer("DPS"), 1, true), "said on the target's row: " .. table.concat(_G.GameTooltip.lines, " / "))
    row.scripts.OnLeave(row)
    equal(_G.GameTooltip.shown, false)
    -- and in the model's lines
    Mock.printed = {}
    Mock.slash("model")
    check(printed(W.Disclaimer("DPS")), "said with the model")
end)

scenario("the target's row and its menu say what is picked there: the enemy the set is for - a healer's, the fight", function()
    local ns = reporter()
    local W = ns.Window
    equal(W.TopWords().prefix, "Target: ")
    equal(Mock.menu(_G.LoadoutLabForeverTarget).title, "Your target: the enemy this set is for")
    Mock.slash("role healer")
    Mock.frame()
    -- (this healer has no model here: the row names the role, and says "Target" of nothing)
    equal(W.TopWords().prefix, "")
    equal(W.TopWords().target, "Healer")
    equal(_G.LoadoutLabForeverTarget.words:GetText(), "Healer")
    equal(Mock.menu(_G.LoadoutLabForeverTarget).title, "The fight this set is for")
end)

scenario("every tab's number is against the one target that is selected - a hunter's Ranged and In/out alike", function()
    local ns = start({ class = "HUNTER" }, function(world)
        hunterWorld(world)
    end)
    local L, W = ns.Loadout, ns.Window
    open()
    L.SetRole("ranged")
    Mock.frame()
    equal(L.TargetKey(), "boss")
    local boss = L.NumberFor("weave")
    L.SetTargetKey("same")
    Mock.frame()
    equal(W.TopWords().target, "An enemy of your level")
    local same = L.NumberFor("weave")
    check(same > boss, "the In/out tab's number is against the enemy of your level too: " .. tostring(same) .. " over " .. tostring(boss))
    L.SetRole("weave")
    Mock.frame()
    equal(L.TargetKey(), "same", "the same target on the other tab")
    equal(W.TopWords().target, "An enemy of your level")
    near(L.NumberOf(W.view), same)
    L.SetRole("melee")
    equal(L.TargetKey(), "same")
    -- a target kept for one role before this (each role had its own): the one of the role in use carries over
    ns.cdb.targets = { ranged = { key = "boss" }, weave = { key = "up2" } }
    ns.cdb.role = "weave"
    equal(L.TargetKey(), "up2")
    equal(ns.cdb.targets.all.key, "up2")
    equal(ns.cdb.targets.ranged, nil, "the others are dropped")
    L.SetRole("ranged")
    equal(L.TargetKey(), "up2")
    equal(next(ns.errors), nil)
end)

------------------------------------------------------------------------
-- A hunter's ammunition and quiver (the user, 2026-12-23: "is LL modeling the ammo slot for hunters?" - "Add both")
------------------------------------------------------------------------
scenario("the search: a ranged weapon is chosen with the best ammunition and quiver of its kind", function()
    local ns = start()
    local S = ns.Search
    local function one(key, loc, score, shoots, more)
        local candidate = { piece = { equipLoc = loc, shoots = shoots, id = key }, source = "bags", key = key, score = score }
        for field, value in pairs(more or {}) do
            candidate[field] = value
        end
        return candidate
    end
    local function scoreOf(candidate)
        return candidate.score
    end
    local function names(result)
        local out = {}
        for _, slot in ipairs({ 18, 0, 20 }) do
            out[#out + 1] = result.slots[slot] and result.slots[slot].candidate.key or "-"
        end
        return table.concat(out, " ")
    end
    equal(S.AMMO, 0)
    equal(S.QUIVER, 20)
    local bow = one("bow", "INVTYPE_RANGED", 50, "arrow", { source = "worn", invSlot = 18 })
    local gun = one("gun", "INVTYPE_RANGEDRIGHT", 53, "bullet")
    local arrows = one("arrows", "INVTYPE_AMMO", 10, "arrow", { source = "worn", invSlot = 0 })
    local fine = one("fine arrows", "INVTYPE_AMMO", 14, "arrow")
    local bullets = one("bullets", "INVTYPE_AMMO", 20, "bullet")
    local quiver = one("quiver", "INVTYPE_QUIVER", 8, "arrow", { source = "worn", invSlot = 20 })
    local pouch = one("pouch", "INVTYPE_QUIVER", 12, "bullet")
    -- the bow with the better arrows; bullets are nothing to it, however good
    local result = S.Best({ bow, arrows, fine, bullets, quiver }, scoreOf)
    equal(names(result), "bow fine arrows quiver")
    equal(result.total, 50 + 14 + 8)
    equal(result.currentTotal, 50 + 10 + 8)
    equal(#result.changes, 1)
    equal(result.changes[1].slot, 0)
    equal(result.changes[1].gain, 4)
    -- a gun that is only a little better, with bullets and a pouch that are a lot better: the three together decide
    equal(names(S.Best({ bow, gun, arrows, fine, bullets, quiver, pouch }, scoreOf)), "gun bullets pouch")
    -- the better gun, and nothing to shoot from it: passed over, where any ammunition is known at all
    equal(names(S.Best({ bow, gun, arrows, quiver }, scoreOf)), "bow arrows quiver")
    -- no ammunition known (a client that does not tell the slot): the best weapon, as before
    equal(names(S.Best({ bow, gun }, scoreOf)), "gun - -")
    -- nothing that could shoot what you carry: the best of them stays the pick, with nothing in the slot
    equal(names(S.Best({ gun, arrows }, scoreOf)), "gun - -")
    -- a weapon that shoots nothing (a thrown one, a wand): no ammunition, no quiver
    local wand = one("wand", "INVTYPE_RANGEDRIGHT", 90, false)
    -- WHAT IT SHOOTS NOT TOLD (the game did not say): nothing is left empty for that. A quiver or arrows of
    -- no known kind go with any weapon; a weapon of no known kind takes the best there is.
    local oddQuiver = one("odd quiver", "INVTYPE_QUIVER", 8, nil, { source = "worn", invSlot = 20 })
    local oddArrows = one("odd arrows", "INVTYPE_AMMO", 10, nil, { source = "worn", invSlot = 0 })
    local oddBow = one("odd bow", "INVTYPE_RANGED", 50, nil, { source = "worn", invSlot = 18 })
    equal(names(S.Best({ bow, arrows, oddQuiver }, scoreOf)), "bow arrows odd quiver")
    equal(names(S.Best({ bow, oddArrows, quiver }, scoreOf)), "bow odd arrows quiver")
    equal(names(S.Best({ oddBow, arrows, quiver }, scoreOf)), "odd bow arrows quiver")
    equal(names(S.Best({ oddBow, oddArrows, oddQuiver }, scoreOf)), "odd bow odd arrows odd quiver")
    equal(names(S.Best({ oddBow, arrows, bullets, quiver, pouch }, scoreOf)), "odd bow bullets pouch", "the best there is")
    -- a kind that IS told still decides: the better bullets are nothing to a bow
    equal(names(S.Best({ bow, oddArrows, bullets, oddQuiver, pouch }, scoreOf)), "bow odd arrows odd quiver")
    -- of a known and an unknown kind, the better one
    equal(names(S.Best({ bow, oddArrows, fine, quiver }, scoreOf)), "bow fine arrows quiver")
    local swift = one("swift odd quiver", "INVTYPE_QUIVER", 11, nil)
    equal(names(S.Best({ bow, arrows, quiver, swift }, scoreOf)), "bow arrows swift odd quiver")
    -- a weapon that is KNOWN to shoot nothing takes none, whatever kind they are
    equal(names(S.Best({ wand, oddArrows, oddQuiver }, scoreOf)), "wand - -")
    equal(names(S.Best({ wand, arrows, quiver }, scoreOf)), "wand - -")
    -- the three together decide, not the weapon alone: a better gun with poor bullets and no pouch loses
    local strong = one("strong gun", "INVTYPE_RANGEDRIGHT", 55, "bullet")
    local duds = one("duds", "INVTYPE_AMMO", 2, "bullet")
    equal(names(S.Best({ bow, strong, fine, duds, quiver }, scoreOf)), "bow fine arrows quiver", "55 + 2 against 50 + 14 + 8")
    -- ... and the quiver is one of the three: 50 + 10 + 8 beats 53 + 10 with no pouch
    local plain = one("plain bullets", "INVTYPE_AMMO", 10, "bullet")
    equal(names(S.Best({ bow, gun, arrows, plain, quiver }, scoreOf)), "bow arrows quiver")
    -- a far better gun and not one bullet: it would not shoot
    local cannon = one("cannon", "INVTYPE_RANGEDRIGHT", 80, "bullet")
    equal(names(S.Best({ bow, cannon, arrows }, scoreOf)), "bow arrows -")
    -- as good as what is on: what is on stays
    local same = one("same arrows", "INVTYPE_AMMO", 10, "arrow")
    equal(names(S.Best({ bow, same, arrows }, scoreOf)), "bow arrows -")
end)

scenario("the model: ammunition is damage a second on every shot, and a quiver's speed comes on top of the haste", function()
    local ns = start()
    local M = ns.Model
    local state = modelState({ rap = 1400, rangedHaste = 20, ranged = { dps = 50, speed = 2.8, extra = 0, mod = 1 } })
    local function shots(at)
        return partOf(M.Dps("ranged", at, {}), "Shots").amount
    end
    local base = shots(state)
    check(base > 0, "the shots: " .. tostring(base))
    -- 10 damage a second of arrows on a weapon of 50 with 1400 attack power (100 a second): 160 for 150
    near(shots(M.Apply(state, { ammoDps = 10 })) / base, 160 / 150)
    -- it stays on when the weapon changes hands in the same step, and comes off again
    near(M.Apply(state, { ammoDps = 10 }, { ranged = { dps = 60, speed = 3 } }).ranged.extra, 10)
    near(M.Apply(M.Apply(state, { ammoDps = 10 }), { ammoDps = -10 }).ranged.extra, 0)
    equal(M.Apply(modelState(), { ammoDps = 10 }).ranged, nil, "nothing to shoot with: nothing to add to")
    -- a quiver of 15%: 15% more shots, whatever the haste is (1.2 x 1.15, not 1.35)
    near(shots(M.Apply(state, { quiverHaste = 15 })) / base, 1.15)
    near(M.ShotHaste({ rangedHaste = 20, quiverHaste = 15 }), 1.2 * 1.15)
    near(M.ShotHaste({}), 1)
    -- both are weighed, for the shots and for a hunter in and out of melee
    for _, role in ipairs({ "ranged", "weave" }) do
        equal(M.STEPS[role].ammoDps, 1, role)
        equal(M.STEPS[role].quiverHaste, 1, role)
    end
    local weighed = M.Weights("ranged", state, {})
    check(weighed.weights.ammoDps > 0 and weighed.weights.quiverHaste > 0, "a point of each is worth something")
    near(weighed.weights.ammoDps, weighed.weights.rap * 14, "a damage a second is fourteen attack power")
    equal(M.STEPS.melee.ammoDps, nil, "nothing to a swing")
    -- THE SHEET: the quiver is in the time between two shots and not in the sheet's haste
    local sheet = { rap = 400, rangedHaste = 15, shot = { low = 80, high = 90, speed = 1.9 / 1.15 / 1.10 } }
    local read, said = M.StateOf(sheet, { level = 16 }, { ranged = { dps = 9, speed = 1.9 } })
    near(read.quiverHaste, 10, "a 1.9 bow, 15% haste, a shot every 1.502 s")
    near(said.ranged.quiver, 10)
    -- none on: nothing; a weapon whose speed is not known: nothing claimed
    sheet.shot.speed = 1.9 / 1.15
    equal(M.StateOf(sheet, { level = 16 }, { ranged = { dps = 9, speed = 1.9 } }).quiverHaste, nil)
    sheet.shot.speed = 1.9 / 1.15 / 1.10
    equal(M.StateOf(sheet, { level = 16 }, {}).quiverHaste, nil)
    -- a share that is no quiver's (the numbers disagree): left out
    sheet.shot.speed = 0.9
    equal(M.StateOf(sheet, { level = 16 }, { ranged = { dps = 9, speed = 1.9 } }).quiverHaste, nil)
end)

local hunterHeight -- the hunter's window, for the warrior's scenario below: a line taller
local function shootingWorld(state, more)
    more = more or {}
    hunterWorld(state)
    item(state, 901, "Old Bow", "INVTYPE_RANGED", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 },
        { classID = 2, subclassID = 2, lines = { { left = "Bow", right = "Speed 2.80" } } })
    item(state, 902, "Big Gun", "INVTYPE_RANGEDRIGHT", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = more.gun or 38 },
        { classID = 2, subclassID = 3, lines = { { left = "Gun", right = "Speed 2.80" } } })
    item(state, 910, "Sharp Arrow", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 2, lines = { "Adds 3.5 damage per second" } })
    item(state, 911, "Razor Arrow", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 2, lines = { "Adds 7.5 damage per second" } })
    item(state, 912, "Solid Shot", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 3, lines = { "Adds 9 damage per second" } })
    item(state, 920, "Small Quiver", "INVTYPE_QUIVER", {}, { classID = 11, subclassID = 2, lines = { "Equip: Increases ranged attack speed by 10%." } })
    item(state, 921, "Quick Quiver", "INVTYPE_QUIVER", {}, { classID = 11, subclassID = 2,
        lines = { "Equip: Increases ranged attack speed by 15%.", "Equip: Improves your chance to get a critical strike by 1%." } })
    item(state, 922, "Big Pouch", "INVTYPE_QUIVER", {}, { classID = 11, subclassID = 3, lines = { "Equip: Increases ranged attack speed by 15%." } })
    state.sheet.shot = { 80, 120, 2.8 / 1.1 } -- the small quiver's 10% is in the time between shots
    Mock.wear(18, 901)
    Mock.wear(0, 910)
    Mock.hang(4, 920)
    Mock.carry(0, 1, 910, { count = 200 }) -- the stack of what is on
    Mock.carry(0, 2, 911, { count = 200 })
    Mock.carry(0, 3, 911, { count = 57 })
    Mock.carry(0, 4, 921)
    Mock.carry(0, 5, 912, { count = 200 })
    Mock.carry(0, 6, 922)
    Mock.carry(0, 7, 902)
end

scenario("a hunter's ammunition and quiver are slots of the set: read, picked for the weapon, and in the number", function()
    local ns, state = start({ class = "HUNTER" }, shootingWorld)
    local L, W, P = ns.Loadout, ns.Window, ns.Pool
    open()
    local view = W.view
    check(view.model ~= nil, "the model spoke: " .. tostring(L.modelWhy))
    -- the pieces as they are read
    local arrows = P.Piece(Mock.link(911))
    equal(arrows.flat.ammoDps, 7.5)
    equal(arrows.shoots, "arrow")
    equal(P.Piece(Mock.link(912)).shoots, "bullet")
    local quick = P.Piece(Mock.link(921))
    equal(quick.flat.quiverHaste, 15)
    equal(quick.shoots, "arrow")
    equal(next(quick.textPercent), nil, "its speed is the quiver's own number, not haste like a piece's")
    equal(P.Piece(Mock.link(922)).shoots, "bullet")
    equal(P.Piece(Mock.link(901)).shoots, "arrow")
    equal(P.Piece(Mock.link(902)).shoots, "bullet")
    -- what the pool has: what is on, and one candidate a kind of ammunition (not one a stack, not the worn one's stack)
    local ammo, on = {}, {}
    for _, candidate in ipairs(P.Gather()) do
        if candidate.piece.equipLoc == "INVTYPE_AMMO" then
            ammo[#ammo + 1] = candidate.piece.name .. ":" .. candidate.source
        end
        if candidate.source == "worn" then
            on[candidate.invSlot] = candidate.piece.name
        end
    end
    equal(table.concat(ammo, ", "), "Sharp Arrow:worn, Razor Arrow:bags, Solid Shot:bags")
    equal(on[0], "Sharp Arrow")
    equal(on[20], "Small Quiver")
    -- two quivers hanging: the faster one is the one that counts
    Mock.hang(3, 920)
    Mock.hang(4, 921)
    for _, candidate in ipairs(P.Gather()) do
        if candidate.invSlot == 20 then
            equal(candidate.piece.name, "Quick Quiver")
            equal(candidate.inBag, 4, "not the first one found")
        end
    end
    Mock.hang(4, 920)
    state.worn[33] = nil
    -- the window: two more slots, on a line of their own under the weapons
    equal(#W.slots, 19)
    equal(#P.Slots(), 19)
    hunterHeight = _G.LoadoutLabForeverWindow.height
    equal(P.SLOT_NAMES[0], "Ammo")
    equal(P.SLOT_NAMES[20], "Quiver")
    local anchor, _, y = W.PlaceOf(P.Slots()[18])
    local _, _, handsY = W.PlaceOf(P.Slots()[17])
    equal(anchor, "TOPLEFT")
    check(y < handsY - 36, "under the weapons and their words: " .. y .. " under " .. handsY)
    equal((W.PlaceOf(P.Slots()[19])), "TOPRIGHT")
    -- the picks: the better arrows and the faster quiver - not the bullets, not the pouch
    local row, what, gain = rowOf(ns, "Ammo")
    equal(row.current.piece.name, "Sharp Arrow")
    equal(row.pick.piece.name, "Razor Arrow")
    equal(row.changed, true)
    check(row.gain > 0, "the better arrows add: " .. tostring(row.gain))
    equal(what, "Razor Arrow")
    check(gain:find("+", 1, true) ~= nil, gain)
    equal(row.parts[1].label, "damage per second on every shot")
    near(row.parts[1].amount, 7.5)
    local quiver = rowOf(ns, "Quiver")
    equal(quiver.current.piece.name, "Small Quiver")
    equal(quiver.pick.piece.name, "Quick Quiver")
    equal(quiver.parts[1].label, "% faster shots")
    equal(rowOf(ns, "Ranged").pick.piece.name, "Old Bow", "the gun's bullets are better, the gun with them is not")
    equal(view.shoots, "arrow")
    -- the number: the quiver that is on is in what you do now (10%), and the set has the better two
    near(view.model.state.quiverHaste, 10)
    local now, set = view.model.state, L.StateWith(view.model.state, view.result, view.worth, { [16] = "main", [17] = "off", [18] = "ranged" })
    near(set.quiverHaste, 15)
    near(set.ranged.extra - now.ranged.extra, 7.5 - 3.5)
    check(view.model.set > view.model.now, "the set shoots more: " .. view.model.set .. " over " .. view.model.now)
    check(view.model.weights.ammoDps > 0 and view.model.weights.quiverHaste > 0, "both are weighed")
    -- no enchant goes on either
    equal(ns.Enchants.SlotState(view, 0).shown, false)
    equal(ns.Enchants.SlotState(view, 20).shown, false)
    -- putting it on: the arrows go on the ammo slot; the quiver hangs in a bag's place - that swap is yours
    local plan = {}
    for _, step in ipairs(ns.Equip.Plan(view)) do
        plan[step.change.slot] = step.why or "yes"
    end
    equal(plan[0], "yes")
    equal(plan[20], "a bag's place: swap it yourself")
    Mock.printed = {}
    W.EquipSlot(0)
    equal(Mock.wornId(0), 911)
    check(printed("Put on Razor Arrow."), "said so")
    equal(Mock.bagId(0, 2), 911, "the stack stays in its bag")
end)

scenario("a gun that is better with its bullets and pouch takes all three slots", function()
    local ns = start({ class = "HUNTER" }, function(state)
        shootingWorld(state, { gun = 60 })
    end)
    open()
    equal(rowOf(ns, "Ranged").pick.piece.name, "Big Gun")
    equal(rowOf(ns, "Ammo").pick.piece.name, "Solid Shot")
    equal(rowOf(ns, "Quiver").pick.piece.name, "Big Pouch")
    equal(ns.Window.view.shoots, "bullet")
end)

scenario("ammunition and quivers are a hunter's alone: another class has neither slot, and arrows in its bags are no gear", function()
    local ns = start({ class = "WARRIOR" }, function(state)
        item(state, 900, "Old Axe", "INVTYPE_2HWEAPON", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 })
        item(state, 911, "Razor Arrow", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 2, lines = { "Adds 7.5 damage per second" } })
        item(state, 921, "Quick Quiver", "INVTYPE_QUIVER", {}, { classID = 11, subclassID = 2, lines = { "Equip: Increases ranged attack speed by 15%." } })
        Mock.wear(16, 900)
        Mock.wear(0, 911)
        Mock.hang(4, 921)
        Mock.carry(0, 1, 911, { count = 200 })
        Mock.carry(0, 2, 921)
    end)
    open()
    equal(#ns.Window.slots, 17)
    equal(#ns.Pool.Slots(), 17)
    equal(hunterHeight - _G.LoadoutLabForeverWindow.height, 42, "a hunter's window is a line taller")
    for _, candidate in ipairs(ns.Pool.Gather()) do
        check(candidate.piece.equipLoc ~= "INVTYPE_AMMO" and candidate.piece.equipLoc ~= "INVTYPE_QUIVER", tostring(candidate.piece.name))
    end
    equal(ns.Items.Read(Mock.link(911)), nil)
    gear(ns, { [24] = { entry(911, { class = 6, sub = 2 }) } })
    Mock.frame()
    equal(ns.Upgrades.List(ns.Window.view, 0, nil, false).why, "No such slot.")
    -- BiS does not so much as ask the game about them
    Mock.slash("bis")
    for _ = 1, 40 do
        Mock.frame()
    end
    check(ns.Window.view.bis ~= nil and not ns.Window.view.bis.loading, "BiS is up")
    equal(ns.Window.view.bis.looked, 0, "nothing of the list is a warrior's")
end)

scenario("the ammo slot's list: the game's ammunition for the weapon in the set, by what it adds", function()
    local ns, state = start({ class = "HUNTER" }, function(state)
        shootingWorld(state)
        item(state, 930, "Jagged Arrow", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 2, lines = { "Adds 13 damage per second" } })
        item(state, 931, "Doomshot", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 2, lines = { "Adds 20 damage per second" } })
        item(state, 932, "Accurate Slugs", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 3, lines = { "Adds 13 damage per second" } })
        item(state, 940, "Harpy Quiver", "INVTYPE_QUIVER", {}, { classID = 11, subclassID = 2, lines = { "Equip: Increases ranged attack speed by 20%." } })
        item(state, 941, "Gnoll Bandolier", "INVTYPE_QUIVER", {}, { classID = 11, subclassID = 3, lines = { "Equip: Increases ranged attack speed by 20%." } })
    end)
    open()
    gear(ns, {
        [24] = { entry(930, { class = 6, sub = 2, kind = "v" }), entry(931, { class = 6, sub = 2, kind = "d" }), entry(932, { class = 6, sub = 3, kind = "v" }) },
        [27] = { entry(940, { class = 11, sub = 2, kind = "p" }), entry(941, { class = 11, sub = 3, kind = "p" }) },
    })
    Mock.frame()
    local function names(slot)
        local out = {}
        for _, row in ipairs(ns.Upgrades.List(ns.Window.view, slot, nil, false).rows) do
            if not row.own and not row.pick then
                out[#out + 1] = row.piece.name
                check(row.gain > 0, row.piece.name .. " adds: " .. tostring(row.gain))
            end
        end
        return table.concat(out, ", ")
    end
    equal(names(0), "Doomshot, Jagged Arrow", "arrows for a bow, the most first; the slugs are nothing to it")
    equal(names(20), "Harpy Quiver")
    -- the place's list ("Drops here") goes over a hunter's two slots too
    local seen = {}
    for _, slot in ipairs(ns.Pool.Slots()) do
        seen[slot.id] = true
    end
    check(seen[0] and seen[20], "both are slots of the lists")
end)

scenario("BiS takes the game's best ammunition and quiver for the weapon it picks", function()
    local ns = start({ class = "HUNTER" }, function(state)
        shootingWorld(state)
        item(state, 931, "Doomshot", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 2, lines = { "Adds 20 damage per second" } })
        item(state, 932, "Cannon Balls", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 3, lines = { "Adds 20.5 damage per second" } })
        item(state, 940, "Harpy Quiver", "INVTYPE_QUIVER", {}, { classID = 11, subclassID = 2, lines = { "Equip: Increases ranged attack speed by 20%." } })
        item(state, 933, "Arrow For Level 61", "INVTYPE_AMMO", {}, { classID = 6, subclassID = 2, lines = { "Adds 99 damage per second" } })
    end)
    gear(ns, {
        [24] = { entry(931, { class = 6, sub = 2, kind = "d" }), entry(932, { class = 6, sub = 3, kind = "d" }), entry(933, { class = 6, sub = 2, need = 61 }) },
        [27] = { entry(940, { class = 11, sub = 2, kind = "p" }) },
    })
    open()
    Mock.slash("bis")
    for _ = 1, 80 do
        Mock.frame()
    end
    local view = ns.Window.view
    check(view.bis ~= nil and not view.bis.loading, "BiS is up")
    local ammo = rowOf(ns, "Ammo")
    equal(ammo.pick.piece.name, "Doomshot", "the bow's: the cannon balls are a gun's, and the gun with them is no better")
    equal(ammo.toGet, true)
    equal(rowOf(ns, "Quiver").pick.piece.name, "Harpy Quiver")
    equal(rowOf(ns, "Ranged").pick.piece.name, "Old Bow")
end)

scenario("supplies: the strongest healing potion your level can drink stands last, to carry - it is not in the number", function()
    local function run(level)
        local ns = start({ level = level }, function(state)
            enhancement(state, { manaMax = 1800 })
            potion(state, 13446, "Major Healing Potion", "Use: Restores 1050 to 1750 health. (2 Min Cooldown)")
            potion(state, 3928, "Superior Healing Potion", "Use: Restores 700 to 900 health. (2 Min Cooldown)")
            potion(state, 929, "Healing Potion", "Use: Restores 280 to 360 health. (2 Min Cooldown)")
            potion(state, 13442, "Mighty Draught", "Use: Increases your Strength by 25 for 1 hour.")
            Mock.carry(0, 9, 3928, { count = 5 })
        end)
        consumables(ns, { { 13442, sub = 1 }, { 13446, sub = 1, need = 45 }, { 3928, sub = 1, need = 35 }, { 929, sub = 1, need = 12 } })
        open()
        return ns.Window.view, ns
    end
    local view, ns = run(60)
    local picks = view.consumes.picks
    equal(#picks, 2)
    equal(picks[1].name, "Mighty Draught")
    local heal = picks[2]
    equal(heal.name, "Major Healing Potion", "the one that restores the most")
    equal(heal.kind, "healing")
    equal(heal.supply, true)
    equal(heal.health, 1400)
    equal(heal.gain, 0, "nothing in the number")
    equal(heal.have, nil, "none carried")
    -- the number with the supplies is the draught's alone
    local alone = ns.Consumes.Pick({ roleKey = "melee", state = view.model.state, abilities = {}, level = 1 })
    equal(#alone.picks, 0, "nothing a level 1 can drink")
    -- its words in the strip
    local button = ns.Window.consumes[2]
    equal(button.pick, heal)
    ns.Window.ConsumeTooltip(button)
    local said = table.concat(_G.GameTooltip.lines, " | ")
    check(said:find("Restores 1400 health: the strongest healing potion your level can drink.", 1, true) ~= nil, said)
    check(said:find("it is not counted in the DPS", 1, true) ~= nil, said)
    check(said:find("Adds", 1, true) == nil, said)
    -- a level 40: the one for that level, and the ones you carry are counted
    view = run(40)
    heal = view.consumes.picks[#view.consumes.picks]
    equal(heal.name, "Superior Healing Potion")
    equal(heal.have, 5)
    -- a level 20: the plain one
    view = run(20)
    equal(view.consumes.picks[#view.consumes.picks].name, "Healing Potion")
end)

scenario("a quiver in any of the four bag places is the Quiver slot's - told by its item class where the game calls it a bag - and what each place answered is kept", function()
    local ns, state = start({ class = "HUNTER" }, function(state)
        shootingWorld(state)
        -- (the user, 2026-12-23: "the quiver slot is in one of the 4 bag slots")
        item(state, 923, "Odd Quiver", "INVTYPE_BAG", {}, { classID = 11, subclassID = 2,
            lines = { "Equip: Increases ranged attack speed by 12%." } })
        item(state, 924, "Linen Bag", "INVTYPE_BAG", {}, { classID = 1, subclassID = 0, lines = { "6 Slot Bag" } })
        item(state, 925, "Odd Arrow", "INVTYPE_NON_EQUIP_IGNORE", {}, { classID = 6, subclassID = 2,
            lines = { "Adds 5 damage per second" } })
    end)
    local P = ns.Pool
    state.worn[34] = nil
    local function hungNow()
        for _, candidate in ipairs(P.Gather()) do
            if candidate.invSlot == 20 then
                return candidate
            end
        end
    end
    -- each of the four places in turn: the same quiver, the same slot
    for bag = 1, 4 do
        Mock.hang(bag, 920)
        local found = hungNow()
        check(found ~= nil, "found in bag place " .. bag)
        equal(found and found.piece.name, "Small Quiver")
        equal(found and found.inBag, bag)
        state.worn[30 + bag] = nil
    end
    equal(hungNow(), nil, "no quiver hanging: none")
    -- one the game calls a bag: its class (11) tells it
    Mock.hang(1, 924)
    Mock.hang(2, 923)
    local odd = hungNow()
    check(odd ~= nil, "the quiver the game calls a bag is found")
    equal(odd and odd.piece.equipLoc, "INVTYPE_QUIVER")
    equal(odd and odd.piece.flat.quiverHaste, 12)
    equal(odd and odd.piece.shoots, "arrow")
    equal(odd and odd.inBag, 2)
    equal(P.Piece(Mock.link(924)), nil, "a bag is no gear")
    -- ammunition the same way: its class (6) tells it
    local arrow = P.Piece(Mock.link(925))
    equal(arrow and arrow.equipLoc, "INVTYPE_AMMO")
    equal(arrow and arrow.flat.ammoDps, 5)
    -- what each place answered, for the saved report
    local places = P.stats.places
    equal(places[1].loc, "INVTYPE_BAG")
    equal(places[1].class, 1)
    equal(places[1].quiver, false)
    equal(places[2].class, 11)
    equal(places[2].quiver, true)
    equal(places[2].haste, 12)
    equal(places[2].at, 32)
    equal(places[3].empty, true)
    equal(P.stats.ammoOn, "INVTYPE_AMMO")
    state.worn[0] = nil
    P.Gather()
    equal(P.stats.ammoOn, false)
end)

scenario("a quiver told by its class is still a hunter's alone", function()
    local ns = start({ class = "WARRIOR" }, function(state)
        item(state, 923, "Odd Quiver", "INVTYPE_BAG", {}, { classID = 11, subclassID = 2,
            lines = { "Equip: Increases ranged attack speed by 12%." } })
        item(state, 925, "Odd Arrow", "INVTYPE_NON_EQUIP_IGNORE", {}, { classID = 6, subclassID = 2,
            lines = { "Adds 5 damage per second" } })
    end)
    equal(ns.Pool.Piece(Mock.link(923)), nil)
    equal(ns.Pool.Piece(Mock.link(925)), nil)
    ns.Pool.Gather()
    equal(ns.Pool.stats.places, nil)
end)

scenario("what a weapon, ammunition or a quiver shoots: by the item's subclass, by the game's word for it where no subclass is told - and the slots fill either way", function()
    local ns, state = start({ class = "HUNTER" }, function(state)
        shootingWorld(state)
        local function kind(id, name, loc, classID, word, line)
            item(state, id, name, loc, loc ~= "INVTYPE_AMMO" and loc ~= "INVTYPE_QUIVER" and { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 30 } or {},
                { classID = classID, noSubclass = true, subType = word, lines = { line } })
        end
        kind(931, "Word Bow", "INVTYPE_RANGED", 2, "Bows", { left = "Bow", right = "Speed 2.80" })
        kind(932, "Word Gun", "INVTYPE_RANGEDRIGHT", 2, "Guns", { left = "Gun", right = "Speed 2.80" })
        kind(933, "Word Crossbow", "INVTYPE_RANGEDRIGHT", 2, "Crossbows", { left = "Crossbow", right = "Speed 2.80" })
        kind(934, "Word Arrow", "INVTYPE_AMMO", 6, "Arrow", "Adds 4 damage per second")
        kind(935, "Word Bullet", "INVTYPE_AMMO", 6, "Bullet", "Adds 4 damage per second")
        kind(936, "Word Quiver", "INVTYPE_QUIVER", 11, "Quiver", "Equip: Increases ranged attack speed by 10%.")
        kind(937, "Word Pouch", "INVTYPE_QUIVER", 11, "Ammo Pouch", "Equip: Increases ranged attack speed by 10%.")
        kind(938, "Mute Bow", "INVTYPE_RANGED", 2, nil, { left = "Bow", right = "Speed 2.80" })
        kind(939, "Mute Arrow", "INVTYPE_AMMO", 6, nil, "Adds 4 damage per second")
        kind(940, "Mute Quiver", "INVTYPE_QUIVER", 11, nil, "Equip: Increases ranged attack speed by 10%.")
        item(state, 941, "Old Wand", "INVTYPE_RANGEDRIGHT", { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 30 },
            { classID = 2, subclassID = 19, lines = { { left = "Wand", right = "Speed 1.50" } } })
    end)
    local P = ns.Pool
    local function shoots(id)
        local piece = P.Piece(Mock.link(id))
        return piece and piece.shoots
    end
    equal(shoots(931), "arrow")
    equal(shoots(932), "bullet")
    equal(shoots(933), "arrow")
    equal(shoots(934), "arrow")
    equal(shoots(935), "bullet")
    equal(shoots(936), "arrow")
    equal(shoots(937), "bullet")
    equal(shoots(938), nil, "neither a subclass nor a word: not known")
    equal(shoots(939), nil)
    equal(shoots(940), nil)
    equal(shoots(941), false, "a wand's subclass is told: it shoots nothing")
    equal(shoots(901), "arrow", "the subclass, where it is told")
    -- nothing told at all about bow, arrows and quiver: the three slots are filled all the same
    Mock.wear(18, 938)
    Mock.wear(0, 939)
    Mock.hang(4, 940)
    state.bags = { [0] = {} }
    Mock.carry(0, 1, 939, { count = 200 })
    open()
    equal(rowOf(ns, "Ranged").pick.piece.name, "Mute Bow")
    equal(rowOf(ns, "Ammo").pick.piece.name, "Mute Arrow")
    equal(rowOf(ns, "Quiver").pick.piece.name, "Mute Quiver")
    equal(P.stats.places[4].quiver, true)
    equal(P.stats.places[4].name, "Mute Quiver")
    equal(P.stats.places[4].shoots, false, "kept as 'not told'")
    equal(P.stats.ammoName, "Mute Arrow")
end)

scenario("a bag place's inventory id: by the container call, and by the place's own slot name where that call is silent", function()
    local ns, state = start({ class = "HUNTER" }, shootingWorld)
    local P = ns.Pool
    state.noBagIds = true
    local found
    for _, candidate in ipairs(P.Gather()) do
        found = candidate.invSlot == 20 and candidate or found
    end
    check(found ~= nil, "the quiver in bag place 4 is found")
    equal(found and found.piece.name, "Small Quiver")
    equal(found and found.inBag, 4)
    equal(P.stats.places[4].at, 34)
    equal(P.stats.places[4].by, "slot name")
    state.noBagIds = nil
    P.Gather()
    equal(P.stats.places[4].by, "container")
end)

scenario("the ammunition that is on: by the slot's link, its item id, its tooltip, the slot's own number - and where the game says nothing, the one kind you carry", function()
    local ns, state = start({ class = "HUNTER" }, shootingWorld)
    local L, W, P = ns.Loadout, ns.Window, ns.Pool
    local function on()
        for _, candidate in ipairs(P.Gather()) do
            if candidate.invSlot == 0 and candidate.source == "worn" then
                return candidate
            end
        end
    end
    equal(on().piece.name, "Sharp Arrow")
    equal(P.stats.ammoSlot.by, "link")
    equal(P.stats.ammoSlot.link, "string")
    equal(P.stats.ammoSlot.count, 200)
    equal(P.stats.ammoSlot.uses, true)
    -- (the user's client, 2026-12-23: the slot's link was nil with arrows on)
    state.ammoSilent = { link = true }
    equal(on().piece.name, "Sharp Arrow")
    equal(P.stats.ammoSlot.by, "id")
    equal(P.stats.ammoSlot.link, "nil")
    equal(P.stats.ammoSlot.id, 910)
    state.ammoSilent = { link = true, id = true }
    equal(on().piece.name, "Sharp Arrow")
    equal(P.stats.ammoSlot.by, "tooltip")
    equal(P.stats.ammoSlot.id, false)
    -- the slot's number is the game's to tell: not 0 on this one
    state.ammoSilent = nil
    state.ammoSlotId = 40
    state.worn[40], state.worn[0] = state.worn[0], nil
    equal(on().piece.name, "Sharp Arrow")
    equal(P.stats.ammoSlot.named, 40)
    equal(P.stats.ammoSlot.slot, 40)
    state.worn[0], state.worn[40] = state.worn[40], nil
    state.ammoSlotId = nil
    -- what stands in another slot is no ammunition, whatever number the game names
    local arrowsOn = state.worn[0]
    state.worn[0] = nil
    state.ammoSlotId = 1
    Mock.wear(1, 901)
    equal(on(), nil, "a bow in the slot the game named: not ammunition")
    equal(P.stats.ammoSlot.by, false)
    state.worn[1], state.worn[0] = nil, arrowsOn
    state.ammoSlotId = nil
    state.ammoSilent = { link = true, id = true, tip = true }
    -- NOTHING SAID, two kinds of arrow carried: which one is on is not known
    equal(on(), nil)
    equal(P.stats.ammoSlot.by, false)
    equal(P.stats.ammoName, false)
    -- nothing said, one kind that fits the bow (the bullets are nothing to it): that is the one that is on
    state.bags[0][2], state.bags[0][3] = nil, nil
    state.bags[0][7] = nil -- (and no gun in the bags, which would take the bullets and be the better set)
    local guessed = on()
    check(guessed ~= nil, "the one kind carried is taken for what is on")
    equal(guessed and guessed.piece.name, "Sharp Arrow")
    equal(guessed and guessed.key, "worn:0")
    equal(P.stats.ammoSlot.by, "the one kind carried")
    equal(P.stats.ammoName, "Sharp Arrow")
    local kinds = 0
    for _, candidate in ipairs(P.Gather()) do
        kinds = kinds + (candidate.piece.name == "Sharp Arrow" and 1 or 0)
    end
    equal(kinds, 1, "once in the list, not as a second stack in the bags")
    -- ... and the window: nothing to change, the arrows not counted a second time
    local function ammoRow(view)
        for _, row in ipairs(view.rows) do
            if row.slot == 0 then
                return row
            end
        end
    end
    local view = L.Compute()
    local row = ammoRow(view)
    equal(row.current and row.current.piece.name, "Sharp Arrow")
    equal(row.changed, false)
    local guessedNumber = view.model.set
    check(type(guessedNumber) == "number" and guessedNumber > 0, "a number: " .. tostring(guessedNumber))
    state.ammoSilent = nil
    view = L.Compute()
    equal(P.stats.ammoSlot.by, "link")
    near(view.model.set, guessedNumber, "the same number as where the slot answers")
    equal(ammoRow(view).changed, false)
end)

scenario("a quiver's one line is counted: its row says nothing of an effect left out", function()
    local ns = start({ class = "HUNTER" }, shootingWorld)
    local small = ns.Pool.Piece(Mock.link(920))
    equal(#small.uncounted, 0)
    equal(#ns.Pool.Piece(Mock.link(911)).uncounted, 0)
    open()
    local row = rowOf(ns, "Quiver")
    equal(row.current.piece.name, "Small Quiver")
    equal(row.note, nil)
end)

-- (the user, 2026-12-23: "can we show the materials it takes for enchants?" - asked where: in tooltips;
-- and whether with what you have: yes, bags and bank)
local function matsWorld(state)
    enchantWorld(state)
    item(state, 14344, "Large Brilliant Shard", "", {})
    item(state, 16204, "Illusion Dust", "", {})
    item(state, 4265, "Heavy Armor Kit", "", {})
    Mock.carry(0, 1, 14344, { count = 3 })
    Mock.carry(0, 2, 14344, { count = 1 })
    Mock.carry(0, 3, 16204, { count = 20 })
    Mock.carry(0, 4, 4265, { count = 2 })
    Mock.carry(20, 1, 14344, { count = 5 }) -- (in the bank)
    Mock.carry(20, 2, 16204, { count = 1 })
end
local function matsData(ns)
    enchantData(ns)
    local rows = ns.EnchantData.rows
    rows[2].mats = { { 14344, 10, "Large Brilliant Shard" }, { 16204, 14, "Illusion Dust" }, { 7082, 4, "Essence of Air" } }
    rows[13].mats = { { 4234, 5, "Heavy Leather" }, { 2321, 1, "Fine Thread" } }
    return rows
end
local function texts(lines)
    local out = {}
    for _, line in ipairs(lines) do
        out[#out + 1] = line.text
    end
    return table.concat(out, "\n")
end

scenario("how many of an item you have: the bags as they are, the bank as it was when you last stood at it", function()
    local ns, state = start(nil, matsWorld)
    local P = ns.Pool
    local bags, bank, known = P.Count(14344)
    equal(bags, 4, "two stacks in the bags")
    equal(bank, 0)
    equal(known, false, "the bank has not been looked at")
    Mock.fire("BANKFRAME_OPENED")
    bags, bank, known = P.Count(14344)
    equal(bags, 4)
    equal(bank, 5)
    equal(known, true)
    Mock.fire("BANKFRAME_CLOSED")
    bags, bank, known = P.Count(14344)
    equal(bank, 5, "kept with the character")
    equal(known, true)
    equal(ns.cdb.bank.counts[14344], 5)
    equal(ns.cdb.bank.counts[16204], 1)
    equal(select(2, P.Count(7082)), 0, "none of it there")
    -- the bags change, the bank's count stays as it was seen
    state.bags[0][2] = nil
    bags, bank = P.Count(14344)
    equal(bags, 3)
    equal(bank, 5)
    -- two stacks of it in the bank are counted together, the next time you stand at it
    Mock.carry(20, 3, 14344, { count = 2 })
    equal(select(2, P.Count(14344)), 5, "not before the bank is open again")
    Mock.fire("BANKFRAME_OPENED")
    equal(select(2, P.Count(14344)), 7)
    Mock.fire("BANKFRAME_CLOSED")
    -- a bank kept by an older version (no counts): not known
    ns.cdb.bank.counts = nil
    equal(select(3, P.Count(14344)), false)
    -- nothing asked of the game for no item
    bags, bank, known = P.Count(nil)
    equal(bags, 0)
    equal(bank, 0)
end)

scenario("an enchant's materials: what one takes, and what you have of each", function()
    local ns = start(nil, matsWorld)
    local rows = matsData(ns)
    local E, W = ns.Enchants, ns.Window
    equal(E.Mats(rows[1]), nil, "none named: none said")
    equal(#W.MatsLines(rows[1]), 0)
    local mats, about = E.Mats(rows[2])
    equal(#mats, 3)
    equal(mats[1].id, 14344)
    equal(mats[1].count, 10)
    equal(mats[1].name, "Large Brilliant Shard")
    equal(mats[1].bags, 4)
    equal(mats[1].bank, 0)
    equal(mats[1].have, 4)
    equal(mats[1].enough, false)
    equal(mats[2].have, 20)
    equal(mats[2].enough, true)
    equal(mats[3].have, 0)
    equal(about.bankKnown, false)
    equal(about.all, false)
    equal(texts(W.MatsLines(rows[2])), table.concat({
        "Materials:",
        "  10x Large Brilliant Shard - you have 4",
        "  14x Illusion Dust - you have 20",
        "  4x Essence of Air - you have none",
        "The bank is not counted until you have opened it once.",
    }, "\n"))
    Mock.fire("BANKFRAME_OPENED")
    Mock.fire("BANKFRAME_CLOSED")
    mats, about = E.Mats(rows[2])
    equal(mats[1].bank, 5)
    equal(mats[1].have, 9)
    equal(mats[1].enough, false, "nine of ten")
    equal(about.bankKnown, true)
    local lines = W.MatsLines(rows[2])
    equal(texts(lines), table.concat({
        "Materials:",
        "  10x Large Brilliant Shard - you have 9 (5 in the bank)",
        "  14x Illusion Dust - you have 21 (1 in the bank)",
        "  4x Essence of Air - you have none",
    }, "\n"))
    equal(lines[2].enough, false)
    equal(lines[3].enough, true)
    check(lines[3].g > lines[3].r, "enough of it: green")
    check(lines[4].r == lines[4].g and lines[4].r < 1, "none of it: grey")
    -- exactly enough is enough; all of them: said
    rows[2].mats = { { 14344, 9, "Large Brilliant Shard" }, { 16204, 21, "Illusion Dust" } }
    mats, about = E.Mats(rows[2])
    equal(mats[1].enough, true)
    equal(about.all, true)
    check(texts(W.MatsLines(rows[2])):find("You have all of them.", 1, true), texts(W.MatsLines(rows[2])))
    -- one short, whichever it is: not all
    rows[2].mats = { { 7082, 4, "Essence of Air" }, { 16204, 21, "Illusion Dust" } }
    mats, about = E.Mats(rows[2])
    equal(about.all, false)
    check(not texts(W.MatsLines(rows[2])):find("You have all of them.", 1, true), "one is missing")
    -- a kit, a scope: an item of its own - how many of it you have, and what its maker needs for one
    local kit = W.MatsLines(rows[13])
    equal(texts(kit), table.concat({
        "You have 2 of it.",
        "Materials to make one:",
        "  5x Heavy Leather - you have none",
        "  1x Fine Thread - you have none",
    }, "\n"))
    rows[13].item = 99999
    check(not texts(W.MatsLines(rows[13])):find("of it", 1, true), "none of the kit: no line for it")
end)

scenario("the materials stand in the enchant square's tooltip, the ladder's rows and '/ll enchants'", function()
    local ns = start(nil, matsWorld)
    matsData(ns)
    ns.cdb.upgradeLower = nil
    open()
    local h = square(ns, "Hands")
    h:GetScript("OnEnter")(h)
    local shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(shown:find("Best enchant: Enchant Gloves - Superior Strength", 1, true), shown)
    check(shown:find("Materials:", 1, true), shown)
    check(shown:find("10x Large Brilliant Shard - you have 4", 1, true), shown)
    check(shown:find("4x Essence of Air - you have none", 1, true), shown)
    check(shown:find("Materials:", 1, true) < shown:find("Click: every enchant for this slot.", 1, true), "before the hint")
    -- a slot whose best enchant names none: no such lines
    local w = square(ns, "Wrist")
    w:GetScript("OnEnter")(w)
    shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(shown:find("Best enchant: Enchant Bracer - Superior Strength", 1, true), shown)
    check(not shown:find("Materials", 1, true), shown)
    -- the ladder: each row its own
    h:Click()
    local first = ns.UpgradeList.rows[1]
    first:GetScript("OnEnter")(first)
    shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(shown:find("Enchant Gloves - Superior Strength", 1, true), shown)
    check(shown:find("14x Illusion Dust - you have 20", 1, true), shown)
    local second = ns.UpgradeList.rows[2]
    second:GetScript("OnEnter")(second)
    shown = Mock.plain(table.concat(_G.GameTooltip.lines, "\n"))
    check(not shown:find("Materials", 1, true), "a row that names none: " .. shown)
    -- chat
    Mock.printed = {}
    Mock.slash("enchants")
    check(printed("needs: 10x Large Brilliant Shard (have 4), 14x Illusion Dust (have 20), 4x Essence of Air (have 0)"), table.concat(Mock.printed, "\n"))
end)

Mock.realPrint(string.format("\n%d passed, %d failed", passed, #failures))
if #failures > 0 then
    os.exit(1)
end
