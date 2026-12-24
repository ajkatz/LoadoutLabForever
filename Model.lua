-- Model: what a set DOES, in damage or healing a second - worked out from formulas, no fight played out
-- (the user, 2026-12-14: "can we make the output simmed dps/hps/or mp5 instead of attack/spell power?";
-- of three depths he chose "Formula model, all classes", Chain Rain's enhancement shaman first).
--
-- Plain numbers in, plain numbers out - nothing here asks the client anything:
--
--   state      the character as the sheet told it (Rates.Sheet): attack power, crit, hit, haste, the
--              weapon in each hand, spell power, mana and what comes back while casting
--   abilities  what the spellbook's words promise (Spells.lua): a strike off the weapon, a spell with a
--              cooldown, a spell to fill the time with, a heal
--
--   Model.Dps(role, state, abilities)      -> { total, parts = { { name, amount, uses }, ... } }
--   Model.Apply(state, outputs, weapons)   -> the state with a piece's outputs added (Worth.Outputs)
--   Model.Weights(role, state, abilities)  -> what one point of each output adds, at this state
--
-- THE TARGET (the user, 2026-12-14: "being able to see your dps vs any mob ... how much spell
-- resistance per se a boss has to know whether or not spell pen is a useful stat. we want to maximize
-- dps") is a level, an armor and a resistance to each school - Model.Target(spec, yourLevel):
--   * by how many levels it is above you (0 to 3; a boss is 3): how often a swing or a spell misses -
--     5 / 5.2 / 5.4 / 9% and 4 / 5 / 6 / 17%, the client's own table (Camelot PaperDollFrameStats,
--     meleeMissChances / spellMissChances); one spell in a hundred always misses; a second weapon in the
--     off hand costs 19% more (DUAL_WIELD_HIT_PENALTY);
--   * its armor stops armor / (armor + 400 + 85 x your level) of physical damage, 75% at most (Classic's
--     rule; in the game the client's own C_PaperDollInfo.GetArmorEffectiveness is asked instead);
--   * its resistance to a school, less your spell penetration, stops on average resistance x 0.75 /
--     (5 x your level) of a spell of that school, 75% at most - the rule of the client's own spell
--     penetration tooltip (PaperDollFrame_SetSpellPenetration). Every level it is above you adds 8 that
--     no penetration removes (Classic's rule);
--   * Classic's rules for the rest, NOT measured on Forever: 5 / 5.5 / 6 / 6.5% of swings dodged, 10 / 20
--     / 30 / 40% glance for 95 / 95 / 85 / 70%, a spell's crit x1.5, a weapon's x2.
-- A state without a target of its own stands against Model.TARGET: the boss, with 30% stopped by armor
-- and no resistance.
--
-- AGAINST A PLAYER (the user, 2026-12-14: "can you give pvp options which favor like stam and stuff?";
-- of three ways to trade stamina against damage he chose "Damage before you die"): a player is your
-- level and takes no glancing blows, and a set is measured by what you do BEFORE YOU DIE - your damage
-- (or healing) a second times your effective health, Model.Measure. So 1% more effective health is
-- worth 1% more damage; with "survival first" health counts double (the measure is damage x health^2).
-- Effective health = health / (1 - what your armor stops of the half of the damage that is physical):
-- Model.Ehp. Half is a guess: a fight marked physical or magic (target.physical: 1 or 0) is all or none.
-- Dodge, parry, block and resistances are not in it; a TANK's survival has them (Model.TankTable below).
--   * spell power is added to a spell by Classic's rule: cast time / 3.5 (an instant: 1.5 / 3.5), what
--     lands over time by its seconds / 15.
-- MANA. A fight lasts three minutes: that is how far a full bar of mana goes, and what you cannot pay
-- for, you do less often. But a fight is not three minutes of casting until the bar is dry: there are
-- stretches where you give all you have and mana is no object. So the number is HALF what you do paced
-- by your mana, HALF what you do flat out (Model.PACED_SHARE). (The user, 2026-12-14, on the number
-- paced by mana alone: "for healing it is picking an 11 str + 11 spi trinket when i have a +21 healing
-- trinket" - a healer who is always dry gains more from regen than from anything; half and half, a
-- point of mana per 5 comes to about two of healing, which is what healers go by.)
-- Where the mana does not pay for everything, it goes where it does the most a point (`plan`): a
-- Stormstrike - its chance of Windfury counted - before a shock, a cheap heal before a dear one, unless
-- what does the most for its time comes to more. (The user, 2026-12-19, runs dry in dungeons without
-- mana potions; before this the dry half of a fight spent all on Earth Shock and never struck, which
-- took a third off what attack power, crit, hit and Expertise were worth.)
--
-- NOT in it: procs other than Windfury and Flurry, set bonuses, trinkets you press, totems, pets, more
-- than one target, the order of a rotation (every ability is used as often as its cooldown, the time
-- and your mana, rage or energy allow - the best damage for its time first).
local _, ns = ...

local Model = {}
ns.Model = Model

Model.TARGET = {
    offset = 3, meleeMiss = 9, dualMiss = 19, spellMiss = 17, spellMissFloor = 1,
    dodge = 6.5, parry = 14, glance = 40, glanceHit = 0.7, armor = 0.3,
    resist = {}, levelResist = 0, level = 60,
    spellCrit = 1.5, weaponCrit = 2,
    fight = 180,
}
-- what a target's level above yours changes ([0] = your level ... [3] = a boss)
Model.LEVELS = {
    -- (parry: what it turns aside of a swing from the FRONT - counted only solo, state.solo; Classic's)
    [0] = { meleeMiss = 5.0, spellMiss = 4, dodge = 5.0, parry = 5.0, glance = 10, glanceHit = 0.95 },
    [1] = { meleeMiss = 5.2, spellMiss = 5, dodge = 5.5, parry = 5.5, glance = 20, glanceHit = 0.95 },
    [2] = { meleeMiss = 5.4, spellMiss = 6, dodge = 6.0, parry = 6.0, glance = 30, glanceHit = 0.85 },
    [3] = { meleeMiss = 9.0, spellMiss = 17, dodge = 6.5, parry = 14, glance = 40, glanceHit = 0.7 },
}
Model.RESIST_PER_LEVEL = 8
Model.MOST_STOPPED = 0.75
Model.PHYSICAL_SHARE = 0.5 -- of what hits you in PvP: half is taken to be physical (a guess)
Model.PACED_SHARE = 0.5    -- of a fight: the part where mana paces you; the rest you cast flat out
-- HOW LONG A FIGHT LASTS is the target's (the user, 2026-12-20: "can we add fight duration as a part of the
-- calculation? ... makes a huge difference whether you are going for a 1m kill or a 5m kill"). It decides
-- how far the mana bar goes (the whole bar is spent over the fight), how many potions there is room for,
-- and how often an ability on a long cooldown comes round: it is used at once and then as it comes back,
-- so a two-minute cooldown is used once in a fight of one minute, not half a time.
Model.FIGHT_MIN, Model.FIGHT_MAX = 15, 1800
-- the roles the model speaks for, and the unit of each
Model.UNITS = { melee = "DPS", ranged = "DPS", weave = "DPS", caster = "DPS", healer = "HPS" }
Model.ENEMY_SWING = 2.0 -- seconds between an enemy's swings at you (Classic's usual boss: an assumption)
Model.WEAVE_TRIP = 1.0  -- seconds of shooting a trip into melee and back costs (yours to say: '/ll trip')
Model.GCD, Model.GCD_FLOOR, Model.GCD_ENERGY = 1.5, 1, 1
Model.ENERGY_PER_SECOND = 10

local SCHOOLS = { "holy", "fire", "nature", "frost", "shadow", "arcane" }
Model.SCHOOLS = SCHOOLS
-- the output that is damage of one school alone ("shadowDamage") -> its school
local SCHOOL_OF = {}
for _, school in ipairs(SCHOOLS) do
    SCHOOL_OF[school .. "Damage"] = school
end
Model.SCHOOL_OF = SCHOOL_OF

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- the target a state stands against
local function targetOf(state)
    return type(state) == "table" and type(state.target) == "table" and state.target or Model.TARGET
end

-- The share of physical damage an armor stops for an attacker of a level (Classic's rule).
function Model.ArmorShare(armor, level)
    armor = math.max(0, armor or 0)
    return math.min(Model.MOST_STOPPED, armor / (armor + 400 + 85 * (level or 60)))
end

-- A target's numbers, from what is known of it:
--   spec = { offset = levels above you (0..3), armor = its armor, resist = { [school] = points } }
--   level = yours; armorShare = function(armor, level) -> share, to ask the client's own rule (optional)
function Model.Target(spec, level, armorShare)
    spec = type(spec) == "table" and spec or {}
    level = type(level) == "number" and level > 0 and level or 60
    local offset = clamp(math.floor((spec.offset or 3) + 0.5), 0, 3)
    local target = {}
    for key, value in pairs(Model.TARGET) do
        target[key] = value
    end
    for key, value in pairs(Model.LEVELS[offset]) do
        target[key] = value
    end
    target.offset, target.level = offset, level
    target.armorValue = math.max(0, spec.armor or 0)
    local share = type(armorShare) == "function" and armorShare(target.armorValue, level) or nil
    target.armor = type(share) == "number" and clamp(share, 0, 1) or Model.ArmorShare(target.armorValue, level)
    target.resist = {}
    for _, school in ipairs({ "holy", "fire", "nature", "frost", "shadow", "arcane" }) do
        target.resist[school] = math.max(0, type(spec.resist) == "table" and spec.resist[school] or 0)
    end
    target.levelResist = Model.RESIST_PER_LEVEL * offset
    target.fight = clamp(type(spec.fight) == "number" and spec.fight or Model.TARGET.fight, Model.FIGHT_MIN, Model.FIGHT_MAX)
    if spec.player then
        target.player, target.glance = true, 0 -- a player takes no glancing blows
    end
    if type(spec.physical) == "number" then
        target.physical = clamp(spec.physical, 0, 1) -- the fight was marked: all of what hits you, or none of it
    end
    return target
end

-- Your effective health: how much has to be dealt to you before you die, your armor counted against
-- the part of it that is physical. 0 when your health was not told.
function Model.Ehp(state)
    local health = type(state) == "table" and state.health or 0
    if type(health) ~= "number" or health <= 0 then
        return 0
    end
    local stopped = Model.ArmorShare(state.armor or 0, targetOf(state).level or 60)
    local physical = targetOf(state).physical
    return health / (1 - (type(physical) == "number" and physical or Model.PHYSICAL_SHARE) * stopped)
end

------------------------------------------------------------------------
-- A tank's survival (the user, 2026-12-21, on what a fight's set should count: "Dodge, parry and block",
-- "Physical vs magic fights"; 2026-12-22: "Build both")
------------------------------------------------------------------------
-- tank = { health, armor, dodge, parry, block (per cents, as the sheet shows them), blockValue, defense,
--          level (yours), offset (the attacker's levels above you, 0..3), shield (true: something to
--          block with), physical (the share of what hits you that is physical: 1, 0 on a magic fight) }
-- CLASSIC'S ATTACK TABLE, NOT MEASURED ON FOREVER. One roll a swing: miss, dodge, parry, block, crit,
-- crushing blow, plain hit - each as far as the roll has room left.
--   * the attacker's skill is 5 a level. A point your defense is over it: 0.04% more misses and 0.04%
--     fewer crits (5% each at par);
--   * the sheet's dodge, parry and block are against an attacker of your level: 0.2% less a level above;
--   * an attacker whose skill is 15 or more over what your level can have crushes: 2% a point, less 15
--     (15% for a boss three levels up), for half as much again. A crit lands twice;
--   * a block stops your block value of a hit. What a hit is before your armor is A GUESS: 40 a level
--     of the attacker (2520 for a level 63 boss).
-- Effective health = health / the share of the damage that lands. What is not physical lands whole:
-- armor, dodge, parry, block and defense stop none of it.
Model.TANK = { miss = 5, crit = 5, perSkill = 0.04, crushFrom = 15, crushPerSkill = 2, crushLands = 1.5, critLands = 2, hitPerLevel = 40 }
Model.TANK_LEAST = 0.02 -- of the damage lands whatever the table says: nobody is hit by nothing

local TANK_FIELDS = { "health", "armor", "dodge", "parry", "block", "blockValue", "defense" }
local function tankNumber(tank, field)
    return type(tank[field]) == "number" and tank[field] or 0
end

-- Of a hundred swings: { miss, dodge, parry, block, crit, crush, hit }; armor = the share it stops,
-- blockStops = the share of a blocked hit your block value stops, lands = the share of the attacker's
-- damage that reaches you.
function Model.TankTable(tank)
    tank = type(tank) == "table" and tank or {}
    local T = Model.TANK
    local level = type(tank.level) == "number" and tank.level > 0 and tank.level or 60
    local attacker = level + clamp(math.floor((type(tank.offset) == "number" and tank.offset or 3) + 0.5), 0, 3)
    local most = 5 * level -- the defense your level has of its own
    local defense = type(tank.defense) == "number" and tank.defense or most
    local over = (defense - 5 * attacker) * T.perSkill
    local above = (attacker - level) * 5 * T.perSkill
    local left = 100
    local function take(amount)
        amount = math.max(0, math.min(left, amount))
        left = left - amount
        return amount
    end
    local function own(field)
        return tankNumber(tank, field) - above -- (who cannot parry or block: less than nothing takes nothing)
    end
    local out = {}
    out.miss = take(T.miss + over)
    out.dodge = take(own("dodge"))
    out.parry = take(own("parry"))
    out.block = take(tank.shield and own("block") or 0)
    out.crit = take(T.crit - over)
    local skillOver = 5 * attacker - math.min(defense, most)
    out.crush = take(skillOver >= T.crushFrom and T.crushPerSkill * skillOver - T.crushFrom or 0)
    out.hit = left
    out.armor = Model.ArmorShare(tankNumber(tank, "armor"), attacker)
    local hit = T.hitPerLevel * attacker * (1 - out.armor)
    out.blockStops = hit > 0 and clamp(tankNumber(tank, "blockValue") / hit, 0, 1) or 1
    out.lands = (out.block * (1 - out.blockStops) + out.crit * T.critLands + out.crush * T.crushLands + out.hit) / 100 * (1 - out.armor)
    return out
end

-- How much has to be thrown at you before you die. 0 when your health was not told.
function Model.TankEhp(tank)
    local health = type(tank) == "table" and tank.health or 0
    if type(health) ~= "number" or health <= 0 then
        return 0
    end
    local physical = clamp(type(tank.physical) == "number" and tank.physical or 1, 0, 1)
    local lands = physical * Model.TankTable(tank).lands + (1 - physical)
    return health / math.max(Model.TANK_LEAST, lands)
end

-- The tank with outputs added (Worth.Outputs' names; what is not a tank's is left). A point of defense
-- is 0.04% of dodge - and of parry and block for who has them - on the sheet as well.
function Model.TankWith(tank, outputs)
    local out = { level = tank.level, offset = tank.offset, physical = tank.physical, shield = tank.shield }
    outputs = type(outputs) == "table" and outputs or {}
    for _, field in ipairs(TANK_FIELDS) do
        out[field] = tank[field]
    end
    local function add(field, amount)
        if type(amount) == "number" and amount ~= 0 then
            out[field] = tankNumber(out, field) + amount
        end
    end
    add("health", outputs.health)
    add("armor", outputs.armor)
    add("blockValue", outputs.blockValue)
    add("dodge", outputs.dodge)
    local more = type(outputs.defense) == "number" and outputs.defense or 0
    if more ~= 0 then
        out.defense = (type(tank.defense) == "number" and tank.defense or 5 * (type(tank.level) == "number" and tank.level or 60)) + more
        add("dodge", more * Model.TANK.perSkill)
    end
    for _, field in ipairs({ "parry", "block" }) do
        if tankNumber(tank, field) > 0 then
            add(field, outputs[field])
            add(field, more * Model.TANK.perSkill)
        end
    end
    return out
end

-- What a point is worth, in effective health, where the tank stands: { ehp, table, weights = { health,
-- armor, dodge, parry, block (a per cent), blockValue, defense } }. Nil when the health was not told.
Model.TANK_STEPS = { health = 100, armor = 100, dodge = 1, parry = 1, block = 1, blockValue = 10, defense = 5 }
function Model.TankWeights(tank)
    local ehp = Model.TankEhp(tank)
    if ehp <= 0 then
        return nil
    end
    local weights = {}
    for output, step in pairs(Model.TANK_STEPS) do
        local more = Model.TankEhp(Model.TankWith(tank, { [output] = step }))
        local each = (more - ehp) / step
        weights[output] = math.max(0, each)
    end
    return { ehp = ehp, table = Model.TankTable(tank), weights = weights }
end

-- What a set is measured by: its damage or healing a second - and, where survival counts (`survival`:
-- 1, or 2 for "survival first"), times your effective health to that power.
--   { total = the role's number, ehp, measure }
function Model.Measure(roleKey, state, abilities, survival)
    local done = Model.Dps(roleKey, state, abilities)
    if not done then
        return nil
    end
    local ehp = Model.Ehp(state)
    local counts = type(survival) == "number" and survival > 0 and ehp > 0
    return { total = done.total, parts = done.parts, ehp = ehp, measure = done.total * (counts and ehp ^ survival or 1) }
end

-- The share of a spell of a school the target resists on average, your spell penetration counted.
-- (and, first: what a target takes MORE of a school for a debuff on it - Buffs.Enemy's `taken`, a factor)
function Model.Taken(state, school)
    local taken = targetOf(state).taken
    if type(taken) ~= "table" then
        return 1
    end
    -- (a debuff that names no school is one on magic: "all" is every school but the physical one)
    return 1 + ((taken[school] or 0) + (school ~= "physical" and taken.all or 0)) / 100
end

function Model.Resisted(state, school)
    local target = targetOf(state)
    local own = math.max(0, (type(target.resist) == "table" and target.resist[school] or 0) - math.max(0, state.spellPen or 0))
    local points = own + (target.levelResist or 0)
    return math.min(Model.MOST_STOPPED, points * 0.75 / (5 * (target.level or 60)))
end

local function powerPerDamage()
    return ns.Worth and ns.Worth.PowerPerDamage() or 14
end

------------------------------------------------------------------------
-- The state
------------------------------------------------------------------------
local function copyHand(hand)
    if type(hand) ~= "table" then
        return nil
    end
    return { dps = hand.dps or 0, speed = hand.speed or 2, extra = hand.extra or 0, mod = hand.mod or 1 }
end

local function copy(state)
    local out = {}
    for key, value in pairs(state) do
        out[key] = value
    end
    out.main, out.off, out.ranged = copyHand(state.main), copyHand(state.off), copyHand(state.ranged)
    out.spellPower = {}
    for school, amount in pairs(type(state.spellPower) == "table" and state.spellPower or {}) do
        out.spellPower[school] = amount
    end
    if type(state.lifeTap) == "table" then
        out.lifeTap = { mana = state.lifeTap.mana or 0, health = state.lifeTap.health or 0 }
    end
    return out
end
Model.Copy = copy

local ADDS = {
    ap = "ap", rap = "rap", meleeCrit = "crit", meleeHit = "hit", meleeHaste = "haste",
    rangedCrit = "rangedCrit", rangedHit = "rangedHit", rangedHaste = "rangedHaste",
    healing = "healing", spellCrit = "spellCrit", spellHit = "spellHit", spellHaste = "spellHasteMore",
    mana = "manaMax", mp5Casting = "mp5Casting", spellPen = "spellPen", health = "health", armor = "armor",
    expertise = "expertise", procDps = "procDps", quiverHaste = "quiverHaste",
}
Model.ADDS = ADDS

-- The state with outputs added (a piece's, a set's change, one point for a weight): outputs as
-- Worth.Outputs names them. weapons = { main = { dps, speed } | false, off = ..., ranged = ... }: the
-- weapon a hand holds instead (false: nothing); a hand not named keeps what it has. A new weapon keeps
-- the hand's `extra` and `mod` - what the sheet adds that is not the weapon's own.
function Model.Apply(state, outputs, weapons)
    local out = copy(state)
    for output, amount in pairs(type(outputs) == "table" and outputs or {}) do
        local field = ADDS[output]
        if field and type(amount) == "number" then
            out[field] = (out[field] or 0) + amount
        elseif output == "spellDamage" and type(amount) == "number" then
            for _, school in ipairs(SCHOOLS) do
                out.spellPower[school] = (out.spellPower[school] or 0) + amount
            end
        elseif output == "tapMana" and type(amount) == "number" then
            if out.lifeTap then -- Spirit's share of a Life Tap
                out.lifeTap.mana = out.lifeTap.mana + amount
            end
        elseif SCHOOL_OF[output] and type(amount) == "number" then
            out.spellPower[SCHOOL_OF[output]] = (out.spellPower[SCHOOL_OF[output]] or 0) + amount
        end
    end
    for _, hand in ipairs({ "main", "off", "ranged" }) do
        local weapon
        if type(weapons) == "table" then
            weapon = weapons[hand]
        end
        if weapon == false then
            out[hand] = nil
        elseif type(weapon) == "table" then
            local was = state[hand]
            out[hand] = { dps = weapon.dps or 0, speed = weapon.speed or (was and was.speed) or 2,
                extra = was and was.extra or 0, mod = was and was.mod or 1 }
        end
    end
    -- ammunition: damage a second on every shot, beside the weapon's own - whatever weapon shoots it
    local ammo = type(outputs) == "table" and outputs.ammoDps or nil
    if type(ammo) == "number" and out.ranged then
        out.ranged.extra = out.ranged.extra + ammo
    end
    return out
end

-- The state the sheet told (Rates.Sheet's numbers and the rates' hit), with each hand's weapon taken
-- apart: worn = { main = { dps, speed }, off = ..., ranged = ... } - the weapons' own numbers, from
-- their tooltips. What the sheet's swing holds beyond the weapon and your attack power (an enchant's
-- damage, a buff, arrows) is kept as the hand's `extra`, so that the model's swing IS the sheet's swing
-- for what you hold. Also returns that comparison, for '/ll diag': [hand] = { sheet, own, extra }.
function Model.StateOf(sheet, rates, worn)
    rates, worn = type(rates) == "table" and rates or {}, type(worn) == "table" and worn or {}
    local hit = type(rates.hit) == "table" and rates.hit or {}
    local state = {
        level = rates.level, ap = sheet.ap or 0, crit = sheet.crit or 0, hit = hit.meleeHit or 0, haste = sheet.haste or 0,
        rap = sheet.rap or 0, rangedCrit = sheet.rangedCrit or sheet.crit or 0, rangedHit = hit.rangedHit or 0,
        rangedHaste = sheet.rangedHaste or 0,
        spellPower = {}, healing = sheet.healing or 0, spellCrit = sheet.spellCrit or 0, spellHit = hit.spellHit or 0,
        spellHasteMore = 0, manaMax = sheet.manaMax or 0, mp5Casting = sheet.mp5Casting or 0, power = sheet.power,
        spellPen = sheet.spellPen or 0, health = sheet.health or 0, armor = sheet.armor or 0,
        expertise = sheet.expertise or 0,
    }
    for _, school in ipairs(SCHOOLS) do
        state.spellPower[school] = type(sheet.spellPower) == "table" and sheet.spellPower[school] or 0
    end
    local check = {}
    local function hand(name, told, power, hasteNow, mod)
        if type(told) ~= "table" or (told.high or 0) <= 0 or (told.speed or 0) <= 0 then
            return
        end
        local own = worn[name]
        if name == "off" and not own then
            return -- a shield, a book: nothing swings there
        end
        local speed = (own and own.speed) or told.speed * (1 + (hasteNow or 0) / 100)
        local average = (told.low + told.high) / 2
        local half = name == "off" and 0.5 or 1
        local dps = own and own.dps or 0
        local extra = average / (speed * mod * half) - dps - power / powerPerDamage()
        state[name] = { dps = dps, speed = speed, extra = extra, mod = mod }
        check[name] = { sheet = average, own = dps, speed = speed, extra = extra }
    end
    hand("main", sheet.main, state.ap, state.haste, sheet.mod or 1)
    hand("off", sheet.off, state.ap, state.haste, sheet.mod or 1)
    hand("ranged", sheet.shot, state.rap, state.rangedHaste, 1)
    -- THE QUIVER. Its "ranged attack speed" is in the sheet's time between two shots and NOT in the sheet's
    -- ranged haste (the user's hunter, 2026-12-23: a 1.9 bow, 15% haste by Warchief's Blessing, a shot every
    -- 1.502 s - 1.9 / 1.15 / 1.502 = 1.10, his quiver's 10%). So what the shots are faster than the weapon's
    -- speed and the haste explain is kept as state.quiverHaste, in per cent, and counted on top of the haste.
    -- Only where the weapon's own speed is known; a share too small or too big to be one is left out.
    local shot, bow = sheet.shot, worn.ranged
    if state.ranged and type(shot) == "table" and type(bow) == "table" and (bow.speed or 0) > 0 and (shot.speed or 0) > 0 then
        local more = bow.speed / (shot.speed * (1 + math.max(-50, state.rangedHaste) / 100)) - 1
        if more > Model.QUIVER_LEAST and more < Model.QUIVER_MOST then
            state.quiverHaste = more * 100
            check.ranged.quiver = state.quiverHaste
        end
    end
    return state, check
end

Model.QUIVER_LEAST, Model.QUIVER_MOST = 0.005, 0.5

-- how much faster than the weapon's speed the shots come: the haste, and the quiver's on top of it
local function shotHaste(state)
    return (1 + math.max(-50, state.rangedHaste or 0) / 100) * (1 + math.max(0, state.quiverHaste or 0) / 100)
end
Model.ShotHaste = shotHaste

-- what one swing of a hand lands before the target has its say
local function swing(state, hand, power, more)
    local weapon = state[hand]
    if not weapon then
        return 0
    end
    local each = (weapon.dps + weapon.extra + ((power or 0) + (more or 0)) / powerPerDamage()) * weapon.speed * weapon.mod
    return math.max(0, each) * (hand == "off" and 0.5 or 1)
end
Model.Swing = swing

------------------------------------------------------------------------
-- One use of an ability
------------------------------------------------------------------------
-- The time a use takes: a cast's seconds (shortened by haste gained since they were read), an instant's
-- global cooldown.
local function timeOf(state, ability)
    local faster = 1 + math.max(0, state.spellHasteMore or 0) / 100
    if (ability.cast or 0) > 0 then
        return ability.cast / faster
    end
    if ability.power == "energy" then
        return Model.GCD_ENERGY
    end
    if ability.school == "physical" then
        return Model.GCD
    end
    return math.max(Model.GCD_FLOOR, Model.GCD / faster)
end
Model.TimeOf = timeOf

-- How often it can be used at most, a second: once a cooldown; what lands over time, once it has run out.
local function ceilingOf(state, ability)
    local own = math.max(((ability.over or 0) > 0 and ability.duration) or 0, timeOf(state, ability))
    local cooldown = ability.cooldown or 0
    if cooldown > own then
        -- at once, then every time it comes back: so many uses in a fight of this length
        local fight = targetOf(state).fight or Model.TARGET.fight
        return math.min(math.ceil(fight / cooldown - 1e-9) / fight, type(ability.most) == "number" and ability.most or math.huge)
    end
    -- (ability.most: a pace of its own - one that answers a dodge is used as often as you dodge)
    return math.min(1 / own, type(ability.most) == "number" and ability.most or math.huge)
end

-- Spell power's share in a spell (Classic's rule): direct by the cast's seconds, over time by its length.
function Model.Coefficients(ability)
    local direct, over = ability.flat or 0, ability.over or 0
    local total = direct + over
    if total <= 0 then
        return 0, 0
    end
    -- by the cast's own length (Spells: baseCast), not by what haste has made of it
    local cast = math.max(ability.baseCast or ability.cast or 0, Model.GCD)
    local length = ability.duration or 15
    return math.min(cast / 3.5, 1) * direct / total, math.min(length / 15, 1) * over / total
end

-- What one use lands on the boss (or heals), on average: hit, crit and armor counted.
function Model.Value(state, ability, tables)
    local target = targetOf(state)
    if ability.kind == "heal" then
        local direct, over = Model.Coefficients(ability)
        local crit = clamp(state.spellCrit or 0, 0, 100) / 100
        return ((ability.flat or 0) + (ability.over or 0) + (direct + over) * (state.healing or 0)) * (1 + crit * (target.spellCrit - 1))
    end
    if ability.school == "physical" then
        local hand = ability.ranged and "ranged" or "main"
        local base = (ability.weapon or 0) * swing(state, hand, ability.ranged and state.rap or state.ap) + (ability.flat or 0)
        local lands = ability.ranged and tables.shot or tables.yellow
        return base * lands * (1 - target.armor) * Model.Taken(state, "physical")
    end
    local direct, over = Model.Coefficients(ability)
    local power = type(state.spellPower) == "table" and state.spellPower[ability.school] or 0
    local crit = clamp(state.spellCrit or 0, 0, 100) / 100
    local miss = clamp(target.spellMiss - (state.spellHit or 0), target.spellMissFloor, 100) / 100
    return ((ability.flat or 0) + (ability.over or 0) + (direct + over) * power) * (1 + crit * (target.spellCrit - 1)) * (1 - miss)
        * (1 - Model.Resisted(state, ability.school)) * Model.Taken(state, ability.school)
end

------------------------------------------------------------------------
-- The second
------------------------------------------------------------------------
-- Classic's rage from damage dealt: 7.5 a point of damage over a number that grows with your level.
local function rageDivisor(level)
    return 0.0091107836 * level * level + 3.225598133 * level + 4.2652911
end

-- Every ability, the best for its time first, as often as its cooldown, the time left and what pays for
-- it allow. timeLeft: the share of a second there is to act in. budget: [power] = a second.
-- byCost: the best for what it COSTS first instead (what costs nothing before all) - the order for a
-- second in which mana, not time, is what runs out. bonus(ability): what a use brings besides its own
-- value (a strike's chance of Windfury), counted for that order alone.
-- Also returns how many strikes of the main hand a second, and whether something was held back by what
-- pays for it.
--
-- state.hold (a table, Model.Weights'): the order is taken down the first time and kept after - a point
-- more of something is weighed with what you cast NOW, not with another rotation it would tip the sum
-- into. (Shadow Bolt and Searing Pain do the same a second by design, so ten points of fire swapped the
-- filler and fire came out worth more than shadow for an affliction warlock - the user, 2026-12-19.)
local function spend(state, abilities, tables, budget, byCost, bonus)
    local order = {}
    local hold = type(state.hold) == "table" and state.hold or nil
    local key = (byCost and "cost" or "time") .. (state.manaFree and " free" or "") .. (budget.tap and " tap" or "")
    local kept = hold and hold[key]
    local taken = hold and not kept and {} or nil
    for _, ability in ipairs(abilities) do
        local value, time = Model.Value(state, ability, tables), timeOf(state, ability)
        if budget.tap and (ability.cost or 0) > 0 and ability.power == "mana" then
            time = time + ability.cost * budget.tap -- the taps that pay for it (Life Tap, below)
        end
        if value > 0 and time > 0 then
            local pace = value / time
            local rank = pace
            if byCost then
                local cost = (ability.cost or 0) > 0 and ability.power and budget[ability.power] and ability.cost or 0
                rank = cost > 0 and (value + (bonus and bonus(ability) or 0)) / cost or math.huge
            end
            local was = kept and kept[ability]
            if was then
                rank, pace = was.rank, was.pace
            elseif taken then
                taken[ability] = { rank = rank, pace = pace }
            end
            order[#order + 1] = { ability = ability, value = value, time = time, rank = rank, pace = pace }
        end
    end
    if taken then
        hold[key] = taken
    end
    table.sort(order, function(a, b)
        if a.rank ~= b.rank then
            return a.rank > b.rank
        end
        if a.pace ~= b.pace then
            return a.pace > b.pace
        end
        return tostring(a.ability.name) < tostring(b.ability.name)
    end)
    local timeLeft, parts, total, strikes, short = budget.time or 1, {}, 0, 0, false
    local manaSpent = 0
    local groupLeft = {} -- [abilities on one cooldown] = the share of that cooldown still free
    for _, entry in ipairs(order) do
        local ability = entry.ability
        local uses = math.min(ceilingOf(state, ability), timeLeft / entry.time)
        local cost, power = ability.cost or 0, ability.power
        local group = (ability.cooldown or 0) > 0 and ability.group or nil
        if group then
            uses = math.min(uses, (groupLeft[group] or 1) / ability.cooldown)
        end
        if cost > 0 and power and budget[power] and budget[power] / cost < uses - 1e-12 then
            uses, short = budget[power] / cost, true
        end
        if uses > 0 then
            if group then
                groupLeft[group] = (groupLeft[group] or 1) - uses * ability.cooldown
            end
            timeLeft = timeLeft - uses * entry.time
            if cost > 0 and power and budget[power] then
                budget[power] = budget[power] - uses * cost
            end
            if cost > 0 and power == "mana" then
                manaSpent = manaSpent + uses * cost
            end
            total = total + uses * entry.value
            parts[#parts + 1] = { name = ability.name, amount = uses * entry.value, uses = uses, each = entry.value }
            if ability.school == "physical" and not ability.ranged and (ability.weapon or 0) > 0 then
                strikes = strikes + uses
            end
        end
    end
    return total, parts, strikes, short, manaSpent
end

-- Two plans for a second: the best for its time first - and, where that one was held back by what pays
-- for it, the best for its cost first. `whole(used, parts, strikes)` says what a plan comes to with all
-- that follows from it; the plan that comes to more is the one. (Neither is the best mix there can be:
-- the better of the two is what a player short of mana does - the cheap and good first.)
local function plan(state, abilities, tables, budgetOf, bonus, whole)
    local used, parts, strikes, short = spend(state, abilities, tables, budgetOf(), false, bonus)
    local total = whole and whole(used, parts, strikes) or used
    if short then
        local used2, parts2, strikes2 = spend(state, abilities, tables, budgetOf(), true, bonus)
        local total2 = whole and whole(used2, parts2, strikes2) or used2
        if total2 > total + 1e-9 then
            return used2, parts2, strikes2
        end
    end
    return used, parts, strikes
end

local function manaASecond(state)
    if state.manaFree then
        return math.huge -- the flat-out half: mana is no object
    end
    return math.max(0, (state.manaMax or 0) / (targetOf(state).fight or Model.TARGET.fight) + (state.mp5Casting or 0) / 5 + (state.potionMana or 0))
end

-- How many potions a fight has room for: one once the first of the bar is spent (Model.POTION_LEAD
-- seconds in), then one a cooldown.
Model.POTION_LEAD = 30
function Model.PotionUses(cooldown, fight)
    cooldown = type(cooldown) == "number" and cooldown > 0 and cooldown or 120
    fight = type(fight) == "number" and fight or Model.TARGET.fight
    return 1 + math.floor(math.max(0, fight - Model.POTION_LEAD) / cooldown)
end

-- The chances a boss gives a swing, a strike and a shot: each a factor on the damage (1 = every one
-- lands for its plain amount).
function Model.Tables(state)
    local target = targetOf(state)
    -- Expertise: per cents the target dodges less. With a tank you stand behind it and no swing is
    -- parried; SOLO (state.solo: the enemy faces you) it parries too - here the two are one "not landed".
    local expertise = math.max(0, state.expertise or 0)
    local dodge, glance = math.max(0, target.dodge - expertise) / 100, target.glance / 100
    if state.solo and not target.player then
        dodge = dodge + math.max(0, (target.parry or 0) - math.max(0, expertise - target.dodge)) / 100
    end
    local crit = clamp(state.crit or 0, 0, 100) / 100
    local missWhite = clamp(target.meleeMiss + (state.off and target.dualMiss or 0) - (state.hit or 0), 0, 100) / 100
    local missYellow = clamp(target.meleeMiss - (state.hit or 0), 0, 100) / 100
    local critWhite = math.min(crit, math.max(0, 1 - missWhite - dodge - glance))
    local landsYellow = math.max(0, 1 - missYellow - dodge)
    local rangedCrit = clamp(state.rangedCrit or 0, 0, 100) / 100
    local missShot = clamp(target.meleeMiss - (state.rangedHit or 0), 0, 100) / 100
    local bonus = target.weaponCrit - 1
    return {
        white = math.max(0, 1 - missWhite - dodge - glance * (1 - target.glanceHit)) + critWhite * bonus,
        whiteLands = math.max(0, 1 - missWhite - dodge), critWhite = critWhite,
        yellow = landsYellow + math.min(crit, landsYellow) * bonus, yellowLands = landsYellow,
        shot = (1 - missShot) + math.min(rangedCrit, 1 - missShot) * bonus,
    }
end

local function melee(state, abilities)
    local target, tables = targetOf(state), Model.Tables(state)
    local armor = 1 - target.armor
    local haste = 1 + math.max(-50, state.haste or 0) / 100
    local procs = type(state.procs) == "table" and state.procs or {}
    local parts, total = {}, 0
    -- Flurry: faster for the next swings after a crit - on for as long as one of them was a crit
    if type(procs.flurry) == "table" then
        local swings = math.max(1, procs.flurry.swings or 3)
        haste = haste * (1 + (procs.flurry.haste or 0) / 100 * (1 - (1 - tables.critWhite) ^ swings))
    end
    local white = 0
    for _, hand in ipairs({ "main", "off" }) do
        if state[hand] then
            local amount = swing(state, hand, state.ap) * tables.white * haste / state[hand].speed * armor
            white = white + amount
            total = total + amount
            parts[#parts + 1] = { name = hand == "main" and "Swings" or "Off-hand swings", amount = amount }
        end
    end
    local level = type(state.level) == "number" and state.level or 60
    -- Windfury: a hit of the main hand has a chance of extra attacks with more attack power
    local fury = type(procs.windfury) == "table" and state.main
        and (procs.windfury.chance or 0) / 100 * (procs.windfury.attacks or 2) * swing(state, "main", state.ap, procs.windfury.ap or 0)
            * tables.white * armor or 0
    local function furyOf(strikes)
        return state.main and fury * (haste / state.main.speed * tables.whiteLands + strikes * tables.yellowLands) or 0
    end
    local function isStrike(ability)
        return ability.school == "physical" and not ability.ranged and (ability.weapon or 0) > 0
    end
    local used, usedParts, strikes = plan(state, abilities, tables, function()
        return { mana = manaASecond(state), energy = Model.ENERGY_PER_SECOND, rage = 7.5 * white / rageDivisor(level) }
    end, function(ability)
        return isStrike(ability) and fury * tables.yellowLands or 0 -- a strike is a chance of Windfury too
    end, function(amount, _, struck)
        return amount + furyOf(struck)
    end)
    total = total + used
    for _, part in ipairs(usedParts) do
        parts[#parts + 1] = part
    end
    local amount = furyOf(strikes)
    if amount > 0 then
        total = total + amount
        parts[#parts + 1] = { name = "Windfury", amount = amount }
    end
    -- what a weapon's enchant lands by chance, as Enchants.lua counts it (Fiery Weapon)
    if (state.procDps or 0) > 0 then
        total = total + state.procDps
        parts[#parts + 1] = { name = "Weapon enchant", amount = state.procDps }
    end
    return total, parts
end

local function ranged(state, abilities)
    local tables = Model.Tables(state)
    local armor = 1 - targetOf(state).armor
    local parts, total = {}, 0
    if state.ranged then
        local haste = shotHaste(state)
        local amount = swing(state, "ranged", state.rap) * tables.shot * haste / state.ranged.speed * armor
        total = total + amount
        parts[#parts + 1] = { name = "Shots", amount = amount }
    end
    local used, usedParts = plan(state, abilities, tables, function()
        return { mana = manaASecond(state) }
    end)
    for _, part in ipairs(usedParts) do
        parts[#parts + 1] = part
    end
    return total + used, parts
end

-- IN AND OUT (a hunter; the user, 2026-12-23: "hunter should have a ranged model and a melee model, and a
-- swapping model where they go in and out" - his pick: weave on Raptor Strike). You shoot as in the
-- ranged model and step in each time a melee strike is ready: the strike and one swing of the weapon,
-- then out again. A trip costs state.weaveTrip seconds of shooting (the walk in and back); the shots with
-- a cooldown of their own are taken to be fired from range all the same. How often: as often as the
-- melee strike that is used most.
local function weave(state, abilities)
    local tables = Model.Tables(state)
    local armor = 1 - targetOf(state).armor
    local used, usedParts = plan(state, abilities, tables, function()
        return { mana = manaASecond(state) }
    end)
    local strikes, trips = {}, 0
    for _, ability in ipairs(abilities) do
        if ability.melee then
            strikes[ability.name] = true
        end
    end
    for _, part in ipairs(usedParts) do
        if strikes[part.name] then
            trips = math.max(trips, part.uses or 0)
        end
    end
    local trip = type(state.weaveTrip) == "number" and state.weaveTrip or Model.WEAVE_TRIP
    local parts, total = {}, used
    if state.ranged then
        local haste = shotHaste(state)
        local amount = swing(state, "ranged", state.rap) * tables.shot * haste / state.ranged.speed * armor * (1 - clamp(trips * trip, 0, 1))
        total = total + amount
        parts[#parts + 1] = { name = "Shots", amount = amount }
    end
    if state.main and trips > 0 then
        local amount = swing(state, "main", state.ap) * tables.white * armor * trips
        total = total + amount
        parts[#parts + 1] = { name = "Melee swings (one a trip)", amount = amount, uses = trips }
    end
    for _, part in ipairs(usedParts) do
        parts[#parts + 1] = part
    end
    return total, parts
end

-- Life Tap (state.lifeTap = { mana, health }: what one tap turns into mana; the user, 2026-12-19: "Count
-- Life Tap"). A warlock does not run out of mana: what the fight's own mana does not pay for is tapped,
-- and a tap is a global cooldown in which nothing else is cast. So mana short is TIME short: a spell
-- takes its own time and the taps that pay for it, and the mana you have and get back is time given
-- back. The health a tap takes is not counted against you (a healer's, or a drain's, to make good).
local TAP = { school = "shadow", cast = 0 }
local function caster(state, abilities)
    local tables = Model.Tables(state)
    local used, parts = plan(state, abilities, tables, function()
        return { mana = manaASecond(state) }
    end)
    local tap = state.lifeTap
    if not state.manaFree and type(tap) == "table" and (tap.mana or 0) > 0 then
        local income, each = manaASecond(state), timeOf(state, TAP) / tap.mana
        local used2, parts2, _, _, spent = spend(state, abilities, tables, { tap = each, time = 1 + income * each }, false)
        -- (spending no more than comes in, nothing was tapped: the plain plan above is the one)
        if spent > income + 1e-9 and used2 > used + 1e-9 then
            parts2[#parts2 + 1] = { name = "Life Tap", amount = 0, uses = (spent - income) / tap.mana, each = 0 }
            return used2, parts2
        end
    end
    return used, parts
end

local BY_ROLE = { melee = melee, ranged = ranged, weave = weave, caster = caster, healer = caster }

-- YOUR PET (state.pet, from Pet.lua: the pet as the game showed it, and the shares it takes of your
-- stat). What it does a second, and the parts: its swings - unless it is one that casts (an imp) - and
-- its own abilities: one with a cast as often as the cast allows, one with a cooldown once a cooldown,
-- an instant without either once a global cooldown - and a beast's no faster than its focus pays for.
-- What your gear adds since the pet was read comes in through the shares: your stat now, less your stat
-- then (pet.ownerAt), times the share - as attack power on its swings and strikes, as damage on a cast.
function Model.PetDps(state)
    local pet = type(state) == "table" and state.pet or nil
    if type(pet) ~= "table" or type(pet.speed) ~= "number" or pet.speed <= 0 then
        return 0, {}
    end
    local target = targetOf(state)
    local armor = 1 - target.armor
    local shares = type(pet.shares) == "table" and pet.shares or {}
    local grown = (ns.Pet and ns.Pet.OwnerOf(state, pet.ownerKey) or 0) - (pet.ownerAt or 0)
    local moreAp, moreCast = (shares.ap or 0) * grown, (shares.spell or 0) * grown
    local lands = math.max(0, 1 - target.meleeMiss / 100 - target.dodge / 100)
    local strike = lands + math.min(clamp(pet.crit or 0, 0, 100) / 100, lands) * (target.weaponCrit - 1)
    local spellLands = 1 - clamp(target.spellMiss, target.spellMissFloor, 100) / 100
    local label = tostring(pet.family or pet.name or "Pet")
    local parts, total = {}, 0
    local casts = false
    for _, spell in ipairs(pet.spells or {}) do
        casts = casts or (spell.cast or 0) > 0
    end
    local average = (pet.low + pet.high) / 2 + moreAp / powerPerDamage() * pet.speed
    if not casts and average > 0 then
        local amount = average / pet.speed * strike * armor
        total = total + amount
        parts[#parts + 1] = { name = label .. ": swings", amount = amount }
    end
    -- its abilities: the ones a cooldown paces first, then the rest - a beast's focus goes round once
    local order = {}
    for _, spell in ipairs(pet.spells or {}) do
        order[#order + 1] = spell
    end
    table.sort(order, function(a, b)
        local ca, cb = (a.cooldown or 0) > 0, (b.cooldown or 0) > 0
        if ca ~= cb then
            return ca
        end
        return tostring(a.name) < tostring(b.name)
    end)
    local focus = ns.Pet and ns.Pet.FOCUS_PER_SECOND or 6
    local time = 1 -- of a second, for the ones with a cast
    for _, spell in ipairs(order) do
        local each
        if spell.school == "physical" then
            each = ((spell.weapon or 0) * average + (spell.flat or 0) + (spell.over or 0)) * strike * armor
        else
            each = ((spell.flat or 0) + (spell.over or 0) + moreCast) * spellLands * (1 - Model.Resisted(state, spell.school))
                * Model.Taken(state, spell.school)
        end
        local rate
        if (spell.cast or 0) > 0 then
            rate = time / spell.cast
            time = 0 -- (one cast fills the pet's time: the first of them)
        elseif (spell.cooldown or 0) > 0 then
            rate = 1 / spell.cooldown
        else
            rate = 1 / (ns.Pet and ns.Pet.GCD or 1.5)
        end
        if spell.power == "focus" and (spell.cost or 0) > 0 then
            rate = math.min(rate, math.max(0, focus) / spell.cost)
            focus = focus - rate * spell.cost
        end
        if each > 0 and rate > 0 then
            total = total + each * rate
            parts[#parts + 1] = { name = label .. ": " .. tostring(spell.name), amount = each * rate, uses = rate, each = each }
        end
    end
    return total, parts
end

-- What the role does a second with this state and these abilities: { total, parts } - the parts the
-- biggest first. Nil for a role the model does not speak for.
function Model.Dps(roleKey, state, abilities)
    local how = BY_ROLE[roleKey]
    if not how or type(state) ~= "table" then
        return nil
    end
    abilities = type(abilities) == "table" and abilities or {}
    local total, parts = how(state, abilities)
    -- half paced by mana, half flat out: each part's amount and pace the two halves' mean
    local paced = clamp(Model.PACED_SHARE, 0, 1)
    if paced < 1 and not state.manaFree then
        local free = copy(state)
        free.manaFree = true
        local freeTotal, freeParts = how(free, abilities)
        if math.abs(freeTotal - total) > 1e-9 then
            local byName, merged = {}, {}
            for _, part in ipairs(parts) do
                local entry = { name = part.name, amount = part.amount * paced, uses = part.uses and part.uses * paced or nil, each = part.each }
                byName[part.name], merged[#merged + 1] = entry, entry
            end
            for _, part in ipairs(freeParts) do
                local entry = byName[part.name]
                if not entry then
                    entry = { name = part.name, amount = 0, uses = part.uses and 0 or nil, each = part.each }
                    byName[part.name], merged[#merged + 1] = entry, entry
                end
                entry.amount = entry.amount + part.amount * (1 - paced)
                if part.uses then
                    entry.uses = (entry.uses or 0) + part.uses * (1 - paced)
                end
            end
            total, parts = total * paced + freeTotal * (1 - paced), {}
            for _, entry in ipairs(merged) do
                -- (a part of the half that does not count here - Life Tap's taps, flat out - is none)
                if entry.amount ~= 0 or (entry.uses or 0) > 0 then
                    parts[#parts + 1] = entry
                end
            end
        end
    end
    -- a per cent more damage on everything (a world buff: Sayge's fortune) - damage, not healing
    local more = roleKey ~= "healer" and type(state.damageMore) == "number" and state.damageMore or 0
    if more ~= 0 then
        total = total * (1 + more / 100)
        for _, part in ipairs(parts) do
            part.amount = part.amount * (1 + more / 100)
        end
    end
    -- your pet's own damage, beside yours (not in a healer's number)
    if Model.UNITS[roleKey] == "DPS" and state.pet then
        local petTotal, petParts = Model.PetDps(state)
        total = total + petTotal
        for _, part in ipairs(petParts) do
            parts[#parts + 1] = part
        end
    end
    table.sort(parts, function(a, b)
        if a.amount ~= b.amount then
            return a.amount > b.amount
        end
        return tostring(a.name) < tostring(b.name)
    end)
    return { total = total, parts = parts }
end

------------------------------------------------------------------------
-- What a point is worth
------------------------------------------------------------------------
-- the outputs a role's number moves with, and the step each is tried at
local STEPS = {
    melee = { ap = 10, meleeCrit = 1, meleeHit = 1, meleeHaste = 1, expertise = 1, spellDamage = 10, spellCrit = 1, spellHit = 1, spellPen = 10,
        mana = 100, mp5Casting = 5, procDps = 1 },
    ranged = { rap = 10, rangedCrit = 1, rangedHit = 1, rangedHaste = 1, mana = 100, mp5Casting = 5, ammoDps = 1, quiverHaste = 1 },
    weave = { rap = 10, rangedCrit = 1, rangedHit = 1, rangedHaste = 1, ap = 10, meleeCrit = 1, meleeHit = 1, expertise = 1,
        mana = 100, mp5Casting = 5, ammoDps = 1, quiverHaste = 1 },
    caster = { spellDamage = 10, spellCrit = 1, spellHit = 1, spellHaste = 1, spellPen = 10, mana = 100, mp5Casting = 5, tapMana = 10 },
    healer = { healing = 10, spellCrit = 1, spellHaste = 1, mana = 100, mp5Casting = 5 },
}
-- a chance to hit stops counting at the cap: at the cap one more point adds nothing, yet the points you
-- have are worth what the last of them added - so these are weighed by the better of one more and one less
local CAPPED = { meleeHit = true, rangedHit = true, spellHit = true, spellPen = true, expertise = true }
Model.STEPS = STEPS
-- a spec's way of playing (Worth.STYLES) is worked out by the model of its base
for key, style in pairs(type(ns.Worth) == "table" and type(ns.Worth.STYLES) == "table" and ns.Worth.STYLES or {}) do
    Model.UNITS[key], BY_ROLE[key], STEPS[key] = Model.UNITS[style.base], BY_ROLE[style.base], STEPS[style.base]
end

-- One point of each output, in the role's unit, at this state - and the number itself:
--   { unit, total, parts, weights = { [output] = a point } }
-- `survival` (1, or 2 for "survival first"): health and armor get a weight too - what a point adds to
-- your effective health, said in the role's unit: 1% more effective health = `survival`% more of the number.
function Model.Weights(roleKey, state, abilities, survival)
    if type(state) == "table" then
        state = copy(state)
        state.hold = {} -- the order of the abilities as it is now, kept through every step below
    end
    local base = Model.Dps(roleKey, state, abilities)
    if not base then
        return nil
    end
    local weights = {}
    for output, step in pairs(STEPS[roleKey]) do
        if output ~= "tapMana" or type(state.lifeTap) == "table" then -- (mana a Life Tap: only with one)
            local more = Model.Dps(roleKey, Model.Apply(state, { [output] = step }), abilities).total
            local each = (more - base.total) / step
            if CAPPED[output] then
                local less = Model.Dps(roleKey, Model.Apply(state, { [output] = -step }), abilities).total
                each = math.max(each, (base.total - less) / step)
            end
            weights[output] = math.max(0, each)
        end
    end
    -- damage of one school alone: weighed like spell damage, for the schools your abilities are of (a
    -- school you cast nothing of gets no weight, and no turn of the model)
    if STEPS[roleKey].spellDamage then
        local cast = {}
        for _, ability in ipairs(type(abilities) == "table" and abilities or {}) do
            if type(ability) == "table" and ability.school then
                cast[ability.school] = true
            end
        end
        local step = STEPS[roleKey].spellDamage
        for output, school in pairs(SCHOOL_OF) do
            if cast[school] then
                local more = Model.Dps(roleKey, Model.Apply(state, { [output] = step }), abilities).total
                weights[output] = math.max(0, (more - base.total) / step)
            end
        end
    end
    local ehp = Model.Ehp(state)
    if type(survival) == "number" and survival > 0 and ehp > 0 then
        for output, step in pairs({ health = 100, armor = 100 }) do
            local more = Model.Ehp(Model.Apply(state, { [output] = step }))
            weights[output] = math.max(0, survival * base.total * (more - ehp) / (step * ehp))
        end
    end
    return { unit = Model.UNITS[roleKey], total = base.total, parts = base.parts, weights = weights, ehp = ehp }
end

-- The chance to hit past which a boss is never missed: kind = "meleeHit" | "rangedHit" | "spellHit".
-- (With a second weapon the swings go on missing up to 28%; one spell in a hundred misses whatever you wear.)
function Model.HitCap(kind, state)
    local target = targetOf(state)
    if kind == "spellHit" then
        return target.spellMiss - target.spellMissFloor
    end
    if kind == "meleeHit" and type(state) == "table" and state.off then
        return target.meleeMiss + target.dualMiss
    end
    return target.meleeMiss
end

-- What a weapon in a hand adds over an empty hand, the rest of the state as it is: its own damage and
-- speed alone (its stats are weighed like any piece's).
function Model.WeaponWorth(roleKey, state, abilities, hand, dps, speed)
    if not BY_ROLE[roleKey] or type(dps) ~= "number" or dps <= 0 then
        return 0
    end
    local with = Model.Dps(roleKey, Model.Apply(state, nil, { [hand] = { dps = dps, speed = speed } }), abilities).total
    local without = Model.Dps(roleKey, Model.Apply(state, nil, { [hand] = false }), abilities).total
    return with - without
end
