-- Model: what a set DOES, in damage or healing a second - worked out from formulas, no fight played out
-- (the user, 2026-12-14: "can we make the output simmed dps/hps/or mp5 instead of attack/spell power?";
-- of three depths he chose "Formula model, all classes", his enhancement shaman first).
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
--   * its resistance R to a school, less your Spell Piercing, stops on average R / (R + 8 x your level
--     + 19) of a spell of that school, 75% at most; its level adds nothing; and piercing PAST its
--     resistance adds damage by the same rule (1% or more of it: less adds nothing). Holy meets no
--     resistance and takes no piercing. FOREVER'S OWN RULE, as the open-source WoWSims Forever engine
--     fitted it to combat logs (its evidence notes EV-0091 and EV-0142) - not Classic's;
--   * Classic's rules for the rest, NOT measured on Forever: 5 / 5.5 / 6 / 6.5% of swings dodged, 10 / 20
--     / 30 / 40% glance for 95 / 95 / 85 / 65% (a boss's glance: 55 to 75%), a spell's crit x1.5, a
--     weapon's x2, and a swing's or a shot's crit 1 / 2 / 3% less against a target 1 / 2 / 3 levels
--     above - with 1.8% more off against a boss, taken from the crit that gear, talents and buffs give
--     (WoWSims' EV-0090, counted on Classic Era logs; here taken in full, which holds for anyone with
--     1.8% of such crit).
-- A state without a target of its own stands against Model.TARGET: the boss, with 30% stopped by armor
-- and no resistance.
--
-- AGAINST A PLAYER (the user, 2026-12-14: "can you give pvp options which favor like stam and stuff?";
-- of three ways to trade stamina against damage he chose "Damage before you die"): a player is your
-- level and takes no glancing blows, and a set is measured by what you do BEFORE YOU DIE - your damage
-- (or healing) a second times your effective health, Model.Measure. So 1% more effective health is
-- worth 1% more damage. That full measure is "survival first" since 2026-12-25; the plain "A player"
-- counts health half as much (damage x health^0.5: Loadout.TARGETS says why).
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
-- NOT in it: procs other than Windfury (the weapon's and your own totem's), Flurry, Maelstrom Weapon and
-- a piece's chance on hit (state.itemProcs, melee alone), trinkets you press, totems other than a fire totem that pulses (Spells.OfTotem), more
-- than one target, the order of a rotation (every ability is used as often as its cooldown, the time
-- and your mana, rage or energy allow - the best damage for its time first).
local _, ns = ...

local Model = {}
ns.Model = Model

Model.TARGET = {
    offset = 3, meleeMiss = 9, dualMiss = 19, spellMiss = 17, spellMissFloor = 1,
    dodge = 6.5, parry = 14, glance = 40, glanceHit = 0.65, critLess = 4.8, armor = 0.3,
    resist = {}, level = 60,
    spellCrit = 1.5, weaponCrit = 2,
    fight = 180,
}
-- what a target's level above yours changes ([0] = your level ... [3] = a boss)
Model.LEVELS = {
    -- (parry: what it turns aside of a swing from the FRONT - counted only solo, state.solo; Classic's)
    -- (critLess: per cents a swing's or a shot's crit loses to the target's level)
    [0] = { meleeMiss = 5.0, spellMiss = 4, dodge = 5.0, parry = 5.0, glance = 10, glanceHit = 0.95, critLess = 0 },
    [1] = { meleeMiss = 5.2, spellMiss = 5, dodge = 5.5, parry = 5.5, glance = 20, glanceHit = 0.95, critLess = 1 },
    [2] = { meleeMiss = 5.4, spellMiss = 6, dodge = 6.0, parry = 6.0, glance = 30, glanceHit = 0.85, critLess = 2 },
    [3] = { meleeMiss = 9.0, spellMiss = 17, dodge = 6.5, parry = 14, glance = 40, glanceHit = 0.65, critLess = 4.8 },
}
-- resistance: R / (R + RESIST_LEVEL x your level + RESIST_BASE); piercing past it under PIERCE_LEAST adds nothing
Model.RESIST_LEVEL, Model.RESIST_BASE, Model.PIERCE_LEAST = 8, 19, 0.01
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
-- What hits an area takes a third of the spell power a spell for one enemy would (Classic's rule; the
-- game's files say the same of Fire Nova, 0.143, and of Magma Totem, 0.033 a pulse): ability.area
Model.AREA_SHARE = 1 / 3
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
-- 0.5 against a player, 1 for "survival first"), times your effective health to that power.
--   { total = the role's number, ehp, measure }
function Model.Measure(roleKey, state, abilities, survival)
    local done = Model.Dps(roleKey, state, abilities)
    if not done then
        return nil
    end
    local ehp = Model.Ehp(state)
    local counts = type(survival) == "number" and survival > 0 and ehp > 0
    return { total = done.total, parts = done.parts, devastation = done.devastation, ehp = ehp,
        measure = done.total * (counts and ehp ^ survival or 1) }
end

-- The share of a spell of a school the target resists on average, your Spell Piercing counted: under
-- nothing where the piercing goes past its resistance (that share is ADDED to the spell).
-- (and, first: what a target takes MORE of a school for a debuff on it - Buffs.Enemy's `taken`, a factor)
function Model.Taken(state, school)
    local taken = targetOf(state).taken
    if type(taken) ~= "table" then
        return 1
    end
    -- (a debuff that names no school is one on magic: "all" is every school but the physical one)
    return 1 + ((taken[school] or 0) + (school ~= "physical" and taken.all or 0)) / 100
end

local PIERCED = { fire = true, nature = true, frost = true, shadow = true, arcane = true }
function Model.Resisted(state, school)
    if not PIERCED[school or ""] then
        return 0 -- (holy, a strike, a heal)
    end
    local target = targetOf(state)
    local left = math.max(0, type(target.resist) == "table" and target.resist[school] or 0) - math.max(0, state.spellPen or 0)
    if left == 0 then
        return 0
    end
    local share = left / (math.abs(left) + Model.RESIST_LEVEL * (target.level or 60) + Model.RESIST_BASE)
    if share < 0 and share > -Model.PIERCE_LEAST then
        return 0
    end
    return clamp(share, -Model.MOST_STOPPED, Model.MOST_STOPPED)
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
    mana = "manaMax", mp5Casting = "mp5Casting", mp5 = "mp5Idle", spellPen = "spellPen", health = "health", armor = "armor",
    expertise = "expertise", procDps = "procDps", quiverHaste = "quiverHaste", energy = "energyMore",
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
        mp5Idle = math.max(sheet.mp5Idle or 0, sheet.mp5Casting or 0),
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
    if type(ability.gcd) == "number" then
        return ability.gcd -- a global cooldown of its own (a totem's second)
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
-- (tables.maelstrom: Maelstrom Weapon's stacks a second - its spell is cast once the stacks are full)
local function ceilingOf(state, ability, tables)
    if type(ability.maelstrom) == "table" then
        local stacks = type(tables) == "table" and tables.maelstrom or 0
        return math.min(stacks / math.max(1, ability.maelstrom.stacks or 1), 1 / timeOf(state, ability),
            type(ability.most) == "number" and ability.most or math.huge)
    end
    if ability.opener then
        -- from stealth: once a fight (Vanish to open again is not counted)
        return math.min(1 / (targetOf(state).fight or Model.TARGET.fight), type(ability.most) == "number" and ability.most or math.huge)
    end
    local own = math.max(((ability.over or 0) > 0 and ability.duration) or 0, ability.lasts or 0, timeOf(state, ability))
    local cooldown = ability.cooldown or 0
    if (ability.delay or 0) > 0 then
        -- one hit, so long after the cast (Bane of Doom): only the casts that land before the fight is over
        local fight = targetOf(state).fight or Model.TARGET.fight
        local every = math.max(ability.delay, cooldown, own)
        return math.min(math.floor(fight / every + 1e-9) / fight, type(ability.most) == "number" and ability.most or math.huge)
    end
    if cooldown > own then
        -- at once, then every time it comes back: so many uses in a fight of this length
        local fight = targetOf(state).fight or Model.TARGET.fight
        return math.min(math.ceil(fight / cooldown - 1e-9) / fight, type(ability.most) == "number" and ability.most or math.huge)
    end
    -- (ability.most: a pace of its own - one that answers a dodge is used as often as you dodge)
    return math.min(1 / own, type(ability.most) == "number" and ability.most or math.huge)
end

-- YOUR ROTATION (the user, 2026-12-24: "can it show me the rotation it is simming for? can i adjust/create
-- my own rotation to sim for?" - his pick: a priority list you can edit). state.rotation =
-- { order = { [name, lower case] = its place }, most = { [name] = uses a second at most } }: an ability
-- with a place is used before every one without, in the order of the places; one with a cap never more
-- often than it. With neither, the order is the model's own: the best for its time first.
local function toldOf(state, ability)
    local told = type(state.rotation) == "table" and state.rotation or nil
    local name = told and type(ability.name) == "string" and string.lower(ability.name) or nil
    if not name then
        return nil, nil
    end
    return type(told.order) == "table" and told.order[name] or nil, type(told.most) == "table" and told.most[name] or nil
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
    -- (ability.coef: a rank trained under level 20 takes less of it - Spells.For)
    local scale = (type(ability.coef) == "number" and ability.coef or 1) * (ability.area and Model.AREA_SHARE or 1)
    return math.min(cast / 3.5, 1) * direct / total * scale, math.min(length / 15, 1) * over / total * scale
end

-- RAID HEALING (state.hurt = how many players are hurt at once, 2 or more; nil: healing one target). A
-- heal whose words reach several players (ability.many = { targets, falloff } - Spells.Many) lands on as
-- many of the hurt as it reaches, each jump so many per cent weaker than the one before: the factor on
-- what one cast heals (Chain Heal on three: 1 + 0.5 + 0.25). A heal on one player: 1, always.
function Model.Many(state, ability)
    local many = type(ability) == "table" and ability.many or nil
    local hurt = type(state) == "table" and state.hurt or nil
    if type(many) ~= "table" or type(hurt) ~= "number" or hurt < 2 then
        return 1
    end
    local keep, each, sum = 1 - clamp(many.falloff or 0, 0, 100) / 100, 1, 0
    for _ = 1, math.floor(math.min(many.targets or 1, hurt)) do
        sum, each = sum + each, each * keep
    end
    return math.max(1, sum)
end

-- ENEMIES IN REACH (state.enemies = how many, 2 or more; nil: one enemy). A spell or strike whose words reach
-- several enemies (ability.several = { targets, falloff } - Spells.Several) lands on as many of them as it
-- reaches, each jump so many per cent weaker than the one before: the factor on what one use lands (Chain
-- Lightning on three: 1 + 0.7 + 0.49). A spell on one enemy: 1, always.
function Model.Several(state, ability)
    local several = type(ability) == "table" and ability.several or nil
    local enemies = type(state) == "table" and state.enemies or nil
    if type(several) ~= "table" or type(enemies) ~= "number" or enemies < 2 then
        return 1
    end
    local keep, each, sum = 1 - clamp(several.falloff or 0, 0, 100) / 100, 1, 0
    for _ = 1, math.floor(math.min(several.targets or 1, enemies)) do
        sum, each = sum + each, each * keep
    end
    return math.max(1, sum)
end

-- What one use lands on the boss (or heals), on average: hit, crit and armor counted.
function Model.Value(state, ability, tables)
    local target = targetOf(state)
    -- (ability.morePower, .moreCrit, .more: what a piece does to this spell alone - Model.Mods)
    local more = type(ability.more) == "number" and ability.more or 1
    if ability.kind == "heal" then
        local direct, over = Model.Coefficients(ability)
        local crit = clamp((state.spellCrit or 0) + (ability.moreCrit or 0), 0, 100) / 100
        return ((ability.flat or 0) + (ability.over or 0) + (direct + over) * ((state.healing or 0) + (ability.morePower or 0)))
            * (1 + crit * (target.spellCrit - 1)) * more * Model.Many(state, ability)
    end
    if ability.school == "physical" then
        local hand = ability.ranged and "ranged" or "main"
        local power = ability.ranged and state.rap or state.ap
        -- (ability.apShare / .apOver: attack power's share in a finisher - Spells.FINISHER_AP)
        local base = (ability.weapon or 0) * swing(state, hand, power) + (ability.flat or 0) + (ability.apShare or 0) * (power or 0)
        local lands = ability.ranged and tables.shot or tables.yellow
        local value = base * lands * (1 - target.armor) * Model.Taken(state, "physical") * more
        -- WHAT LANDS OVER TIME OFF A PHYSICAL ABILITY IS A BLEED (Rake, Garrote, Rupture, Rip, Rend): armor does
        -- not lower it and it does not crit - it runs where the ability landed. (Until 2026-12-27 it was not
        -- counted at all: a Rake was its first hit, a Rend nothing. WoWSims Forever, sim/druid/rake.go: "the
        -- ticks are periodic physical damage, which core keeps out of armor".)
        if (ability.over or 0) > 0 then
            local landed = (ability.ranged and tables.shotLands or tables.yellowLands) or 1
            value = value + ((ability.over or 0) + (ability.apOver or 0) * (power or 0)) * landed * Model.Taken(state, "physical") * more
        end
        value = value * Model.Several(state, ability) -- (Cleave, Whirlwind: on every enemy they reach)
        -- Slice and Dice (ability.haste, .lasts): so many per cent more of your swings for as long as it lasts
        -- (tables.whiteDps: what the swings do a second - Model's melee)
        if (ability.haste or 0) > 0 and (ability.lasts or 0) > 0 then
            value = value + ability.haste / 100 * (tables.whiteDps or 0) * ability.lasts
        end
        return value
    end
    local direct, over = Model.Coefficients(ability)
    local power = (type(state.spellPower) == "table" and state.spellPower[ability.school] or 0) + (ability.morePower or 0)
    local crit = clamp((state.spellCrit or 0) + (ability.moreCrit or 0), 0, 100) / 100
    local miss = clamp(target.spellMiss - (state.spellHit or 0), target.spellMissFloor, 100) / 100
    return ((ability.flat or 0) + (ability.over or 0) + (direct + over) * power) * (1 + crit * (target.spellCrit - 1)) * (1 - miss)
        * (1 - Model.Resisted(state, ability.school)) * Model.Taken(state, ability.school) * more * Model.Several(state, ability)
end

------------------------------------------------------------------------
-- What pieces do to spells they name (Items: a totem's "Increases healing done by Lesser Healing Wave by
-- up to 80"). state.spellMods = Model.Mods(the pieces' entries): by a spell's name, lower case, what all
-- of them together do to it. "shocks" / "shock" stands for every spell of that last word.
------------------------------------------------------------------------
local MOD_FIELDS = { "power", "flat", "percent", "crit", "cost", "costPercent", "cast", "cooldown" }
function Model.Mods(entries)
    local mods, any = {}, false
    for _, entry in ipairs(type(entries) == "table" and entries or {}) do
        for _, name in ipairs(type(entry) == "table" and type(entry.names) == "table" and entry.names or {}) do
            if type(name) == "string" then
                local mod = mods[name] or {}
                mods[name] = mod
                for _, field in ipairs(MOD_FIELDS) do
                    if type(entry[field]) == "number" then
                        mod[field], any = (mod[field] or 0) + entry[field], true
                    end
                end
            end
        end
    end
    return any and mods or nil
end

local function modOf(mods, name)
    local lower = string.lower(name)
    local found = mods[lower]
    if found then
        return found
    end
    local last = string.match(lower, "(%a+)$")
    return last and (mods[last .. "s"] or mods[last]) or nil
end

-- The abilities as the pieces' effects leave them: one a mod names is a changed copy, the rest are
-- themselves. The copies are kept by the mods they were made for, so that the same state gives the same
-- tables every time (the order kept through a weighing - state.hold - goes by them).
local MODDED = setmetatable({}, { __mode = "k" })
function Model.Modded(state, abilities)
    local mods = type(state) == "table" and type(state.spellMods) == "table" and state.spellMods or nil
    if not mods then
        return abilities
    end
    local made = MODDED[mods]
    if not made then
        made = setmetatable({}, { __mode = "k" })
        MODDED[mods] = made
    end
    local out = {}
    for index, ability in ipairs(abilities) do
        -- (a lower rank goes by "Healing Wave (Rank 5)": what names the spell names every rank of it)
        local called = ability.spell or ability.name
        local mod = type(called) == "string" and modOf(mods, called) or nil
        if mod then
            local copy = made[ability]
            if not copy then
                copy = {}
                for key, value in pairs(ability) do
                    copy[key] = value
                end
                if ability.school == "physical" then
                    copy.flat = (copy.flat or 0) + (mod.power or 0) + (mod.flat or 0)
                else
                    copy.morePower = (copy.morePower or 0) + (mod.power or 0)
                    copy.flat = (copy.flat or 0) + (mod.flat or 0)
                end
                copy.more = (copy.more or 1) * (1 + (mod.percent or 0) / 100)
                copy.moreCrit = (copy.moreCrit or 0) + (mod.crit or 0)
                if (copy.cost or 0) > 0 then
                    copy.cost = math.max(0, (copy.cost - (mod.cost or 0)) * (1 - (mod.costPercent or 0) / 100))
                end
                if (copy.cast or 0) > 0 then
                    copy.cast = math.max(0, copy.cast - (mod.cast or 0))
                end
                if (copy.cooldown or 0) > 0 then
                    copy.cooldown = math.max(0, copy.cooldown - (mod.cooldown or 0))
                end
                made[ability] = copy
            end
            out[index] = copy
        else
            out[index] = ability
        end
    end
    return out
end

-- What a piece's effects on spells are worth: the number with them, less the number with none at all.
-- (Counted apart from whatever else is worn: two pieces naming one spell each get the first share.)
function Model.ModsWorth(roleKey, state, abilities, entries, survival)
    local mods = Model.Mods(entries)
    if not mods or type(state) ~= "table" then
        return 0
    end
    local bare, with = copy(state), copy(state)
    bare.spellMods, with.spellMods = nil, mods
    local less, more = Model.Dps(roleKey, bare, abilities), Model.Dps(roleKey, with, abilities)
    return less and more and (more.total - less.total) or 0
end

-- What a piece's chances on hit are worth: the number with them alone, less the number with none.
-- entries = Loadout.ProcsIn's (Items.Procs' with the hand).
function Model.ProcsWorth(roleKey, state, abilities, entries)
    if type(state) ~= "table" or type(entries) ~= "table" or #entries == 0 then
        return 0
    end
    local bare, with = copy(state), copy(state)
    bare.itemProcs, with.itemProcs = nil, entries
    local less, more = Model.Dps(roleKey, bare, abilities), Model.Dps(roleKey, with, abilities)
    return less and more and (more.total - less.total) or 0
end

------------------------------------------------------------------------
-- The second
------------------------------------------------------------------------
-- Classic's rage from damage dealt: 7.5 a point of damage over a number that grows with your level.
local function rageDivisor(level)
    return 0.0091107836 * level * level + 3.225598133 * level + 4.2652911
end

-- MANA A HIT GIVES BACK (state.hitMana: the mana a hit that lands brings, on average - Judgement of Wisdom on
-- the target, which half the hits roll: WorldBuffs.HIT_MANA_CHANCE). It was on the boss in 96% of 472 top
-- kills of Forever's public logs (2026-12-27), so a raid is not the dry fight the bar alone makes it.
-- A swing or a shot that lands brings it in whatever you cast (melee / ranged below); a use of an ability
-- that lands pays that much of its own cost, and what is over goes into the bar. What does not roll: a
-- miss, a dodge, what lands over time after the first hit, a totem's hits (not yours), a heal (WoWSims
-- Forever, sim/core/buffs/paladin.go). Windfury's extra attacks are hits too and are left out: on the
-- safe side.
-- The share of an ability's uses that land on the enemy.
function Model.Lands(state, ability, tables)
    if type(ability) ~= "table" or ability.kind == "heal" or ability.totem then
        return 0
    end
    if ability.school == "physical" then
        return (ability.ranged and tables.shotLands or tables.yellowLands) or 0
    end
    local target = targetOf(state)
    return 1 - clamp(target.spellMiss - (state.spellHit or 0), target.spellMissFloor, 100) / 100
end

-- What a use costs once its own hit has paid, and the mana over where the hit brings more than the cost.
local function paidOf(state, ability, tables)
    local cost = ability.cost or 0
    local back = type(state.hitMana) == "number" and state.hitMana > 0 and state.hitMana * Model.Lands(state, ability, tables) or 0
    if back <= 0 then
        return cost, 0
    end
    if cost > 0 and ability.power ~= "mana" then
        return cost, back -- paid in rage or energy: the mana is all over
    end
    return math.max(0, cost - back), math.max(0, back - cost)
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
-- COMBO POINTS (the user, 2026-12-27: "does it account for stuff like starters out of stealth for rogues
-- and druids and can that be in the rotation" / "and premeditation and stuff").
--   * An ability that awards points (ability.points) makes them where it lands; Seal Fate adds one on its
--     crits (state.procs.combo: Spells.Combo's - the talents that feed the points).
--   * A FINISHING MOVE (ability.finisher) is taken to be used at FIVE points (Model.FINISHER_POINTS: its
--     words are read at five), so it takes five points made by the builders - less what Ruthlessness gives
--     back, and Relentless Strikes pays some of its energy. It is pressed with the builders that make its
--     points: so many of them to one of it, the time and the energy of the whole. Its place in the order
--     is that of the whole too - a finisher worth less for its energy than the strikes alone is left.
--   * AN OPENER (ability.opener: "must be stealthed" / "must be prowling") is used ONCE A FIGHT, before
--     the clock runs and off the bar you start with: no time and no energy of the fight's. Only one - you
--     leave stealth with the first - and what goes with it (ability.withOpener: Premeditation). Their
--     points wait in the pool for the first finisher.
-- Not counted: Vanish to open again, energy from shifting forms or Tiger's Fury, poisons, a finisher at
-- fewer than five points.
Model.FINISHER_POINTS = 5
local function comboOf(state)
    local procs = type(state.procs) == "table" and state.procs or nil
    return procs and type(procs.combo) == "table" and procs.combo or nil
end
-- the points a use of an ability makes, on average
local function givesOf(state, ability, tables)
    local points = type(ability.points) == "number" and ability.points or 0
    if points <= 0 or ability.finisher then
        return 0
    end
    if ability.withOpener then
        return points -- no attack: nothing to miss
    end
    local combo = comboOf(state)
    local lands = Model.Lands(state, ability, tables)
    if ability.opener and combo and type(combo.initiative) == "table" and type(combo.initiative.names) == "table"
        and type(ability.name) == "string" and combo.initiative.names[string.lower(ability.name)] then
        points = points + (combo.initiative.chance or 0) / 100
    end
    local gives = points * lands
    -- Seal Fate: a point more where the ability crits (what only lands over time does not)
    if combo and (combo.sealFate or 0) > 0 and ((ability.weapon or 0) > 0 or (ability.flat or 0) > 0) and not ability.ranged then
        gives = gives + combo.sealFate / 100 * (tables.critYellow or 0)
    end
    return gives
end

local function spend(state, abilities, tables, budget, byCost, bonus)
    local order = {}
    local hold = type(state.hold) == "table" and state.hold or nil
    local key = (byCost and "cost" or "time") .. (state.manaFree and " free" or "") .. (budget.tap and " tap" or "")
    local kept = hold and hold[key]
    local taken = hold and not kept and {} or nil
    local combo = comboOf(state)
    local function costOf(entry)
        return entry.paid > 0 and entry.ability.power and budget[entry.ability.power] and entry.paid or 0
    end
    for _, ability in ipairs(abilities) do
        local value, time = Model.Value(state, ability, tables), timeOf(state, ability)
        local paid, over = paidOf(state, ability, tables)
        if budget.tap and paid > 0 and ability.power == "mana" then
            time = time + paid * budget.tap -- the taps that pay for it (Life Tap, below)
        end
        local gives = givesOf(state, ability, tables)
        local needs
        if ability.finisher then
            needs = math.max(1, Model.FINISHER_POINTS - (combo and combo.ruthless or 0) / 100)
            local back = combo and type(combo.relentless) == "table" and combo.relentless or nil
            if back and ability.power == "energy" then
                paid = math.max(0, paid - math.min(1, (back.chance or 0) / 100 * Model.FINISHER_POINTS) * (back.energy or 0))
            end
        end
        -- (an opener that only gives points - Premeditation - does nothing itself and is used all the same)
        if (value > 0 or (ability.opener and gives > 0)) and time > 0 then
            order[#order + 1] = { ability = ability, value = value, time = time, first = (toldOf(state, ability)),
                paid = paid, over = over, gives = gives, needs = needs, opens = ability.opener and true or nil, used = 0 }
        end
    end
    -- its place: the best for its time (or its cost) first - a finisher with the builder that makes its points
    local function rankOf(entry, with, each)
        local value, time = entry.value, entry.time
        local cost, more = costOf(entry), bonus and bonus(entry.ability) or 0
        if with then
            value, time = value + each * with.value, time + each * with.time
            cost, more = cost + each * costOf(with), more + each * (bonus and bonus(with.ability) or 0)
        end
        local pace = value / time
        if byCost then
            return cost > 0 and (value + more) / cost or math.huge, pace
        end
        return pace, pace
    end
    local maker -- the builder a finisher's place is worked out with: the best of them
    for _, entry in ipairs(order) do
        if not entry.needs then
            entry.rank, entry.pace = rankOf(entry)
            if entry.gives > 0 and not entry.opens and (not maker or entry.rank > maker.rank
                or (entry.rank == maker.rank and entry.pace > maker.pace)) then
                maker = entry
            end
        end
    end
    for _, entry in ipairs(order) do
        if entry.needs then
            entry.rank, entry.pace = rankOf(entry, maker, maker and entry.needs / maker.gives or nil)
        end
        local was = kept and kept[entry.ability]
        if was then
            entry.rank, entry.pace = was.rank, was.pace
        elseif taken then
            taken[entry.ability] = { rank = entry.rank, pace = entry.pace }
        end
    end
    if taken then
        hold[key] = taken
    end
    table.sort(order, function(a, b)
        if (a.first or math.huge) ~= (b.first or math.huge) then
            return (a.first or math.huge) < (b.first or math.huge) -- your order, before the model's
        end
        if a.rank ~= b.rank then
            return a.rank > b.rank
        end
        if a.pace ~= b.pace then
            return a.pace > b.pace
        end
        return tostring(a.ability.name) < tostring(b.ability.name)
    end)
    local timeLeft, total, strikes, short = budget.time or 1, 0, 0, false
    local manaSpent = 0
    local groupLeft = {} -- [abilities on one cooldown] = the share of that cooldown still free
    local pool = 0       -- combo points a second that wait for a finisher
    -- so many uses of an entry: the time, what pays for it, what it does
    local function take(entry, uses)
        local ability = entry.ability
        local cost, power = entry.paid, ability.power
        local group = (ability.cooldown or 0) > 0 and ability.group or nil
        if group then
            groupLeft[group] = (groupLeft[group] or 1) - uses * ability.cooldown
        end
        if not entry.opens then
            timeLeft = timeLeft - uses * entry.time
            if cost > 0 and power and budget[power] then
                budget[power] = budget[power] - uses * cost
            end
            if cost > 0 and power == "mana" then
                manaSpent = manaSpent + uses * cost
            end
        end
        if entry.over > 0 and type(budget.mana) == "number" then
            budget.mana = budget.mana + uses * entry.over -- what its hits bring over its cost
        end
        total = total + uses * entry.value
        entry.used = entry.used + uses
        if ability.school == "physical" and not ability.ranged and (ability.weapon or 0) > 0 then
            strikes = strikes + uses
        end
    end
    -- how many more uses there is room for: its cooldown, your cap, the time and what pays - where a use
    -- takes `time` and costs `cost` (its own, or a finisher's with its builders'). Second: held back by what pays.
    local function room(entry, time, cost)
        local ability = entry.ability
        local _, cap = toldOf(state, ability)
        local uses = math.min(ceilingOf(state, ability, tables), type(cap) == "number" and cap or math.huge) - entry.used
        if entry.opens then
            return math.max(0, uses), false
        end
        uses = math.min(uses, timeLeft / (time or entry.time))
        local group = (ability.cooldown or 0) > 0 and ability.group or nil
        if group then
            uses = math.min(uses, (groupLeft[group] or 1) / ability.cooldown)
        end
        local power = ability.power
        cost = cost or entry.paid
        if cost > 0 and power and budget[power] and budget[power] / cost < uses - 1e-12 then
            return math.max(0, budget[power] / cost), true
        end
        return math.max(0, uses), false
    end
    -- THE OPENERS, before the clock: the first that breaks stealth, and what goes with it
    local opened = false
    for _, entry in ipairs(order) do
        if entry.opens and (entry.ability.withOpener or not opened) then
            local uses = room(entry)
            if uses > 0 then
                take(entry, uses)
                pool = pool + uses * entry.gives
                opened = opened or not entry.ability.withOpener
            end
        end
    end
    for _, entry in ipairs(order) do
        if entry.opens then
            -- (done above)
        elseif entry.needs then
            -- A FINISHER: the points in the pool first, then with the builders that make them
            local uses, held = room(entry)
            local free = math.min(uses, pool / entry.needs)
            if free > 1e-12 then
                take(entry, free)
                pool = pool - free * entry.needs
                entry.spent = (entry.spent or 0) + free * entry.needs
            end
            short = short or (held and free >= uses - 1e-12)
            for _, with in ipairs(order) do
                if with.gives > 0 and not with.opens and not with.needs then
                    local each = entry.needs / with.gives -- so many of the builder to one of this
                    local same = with.ability.power == entry.ability.power
                    local mine, heldMine = room(entry, entry.time + each * with.time, same and (entry.paid + each * with.paid) or nil)
                    local theirs, heldTheirs = room(with, with.time + entry.time / each, same and (with.paid + entry.paid / each) or nil)
                    local both = math.min(mine, theirs / each)
                    if both > 1e-12 then
                        take(with, both * each)
                        take(entry, both)
                        entry.spent = (entry.spent or 0) + both * entry.needs
                    end
                    short = short or heldMine or heldTheirs
                end
            end
        else
            local uses, held = room(entry)
            short = short or held
            if uses > 0 then
                take(entry, uses)
                pool = pool + uses * entry.gives -- (points nobody asked for yet: for a finisher further down)
            end
        end
    end
    local parts = {}
    for place, entry in ipairs(order) do
        if entry.used > 0 then
            local ability = entry.ability
            local cost, power = entry.paid, ability.power
            parts[#parts + 1] = { name = ability.name, amount = entry.used * entry.value, uses = entry.used, each = entry.value,
                paid = cost > 0 and power == "mana" or nil, rank = place, cost = cost > 0 and cost or nil,
                points = entry.gives > 0 and entry.used * entry.gives or nil, spends = entry.spent, opens = entry.opens }
        end
    end
    return total, parts, strikes, short, manaSpent
end

-- Two plans for a second: the best for its time first - and, where that one was held back by what pays
-- for it, the best for its cost first. `whole(used, parts, strikes)` says what a plan comes to with all
-- that follows from it; the plan that comes to more is the one. (Neither is the best mix there can be:
-- the better of the two is what a player short of mana does - the cheap and good first.)
--
-- THE FIVE-SECOND RULE (Model.RULE). For five seconds after a spell that costs mana only the share of your
-- regeneration that "continues while casting" runs (state.mp5Casting); the rest of the time all of it
-- does (state.mp5Idle). Flat out you never leave the rule. Short of mana you cast less often than you
-- could, and the wait between two casts is partly outside it: with c casts a second, evenly spread - the
-- least time outside there can be - a share 1 - 5c of the fight. What comes back there pays for more
-- casts, which shorten the wait: the plan is the one whose extra mana is what its own pace leaves.
-- (The user, 2026-12-24: "stormstout being recommended over the 20 spirit option" - until then Spirit
-- counted for the 8% his totem lets through, and for nothing else.)
Model.RULE = 5

-- THE MIX (a healer's: state.priced - the user, 2026-12-24: "Add lower ranks"). With many heals to choose
-- from - every rank of each - neither "the best for its time first" nor "the best for its mana first" is
-- what a healer short of mana does: the first runs dry, the second leaves mana unspent. The most healing
-- that a second's time AND its mana allow is a mix of two ways of casting. It is found with a price on
-- mana: at a price every heal is worth what it heals less what its mana costs, and the time is filled
-- with the best of them for their time. No price: the flat-out plan, and too much mana. A price high
-- enough: within the mana. Between the lowest price that keeps within it and the one just under, the two
-- plans are mixed so that the mana is spent to the last point.
-- mana: what a second has. Returns total, parts, or nil where it does not apply (an ability on a shared
-- cooldown, your own order of casting).
local function priced(state, abilities, tables, mana)
    local told = type(state.rotation) == "table" and type(state.rotation.order) == "table" and next(state.rotation.order) ~= nil
    if told then
        return nil
    end
    local entries = {}
    for _, ability in ipairs(abilities) do
        if ability.group then
            return nil
        end
        local value, time = Model.Value(state, ability, tables), timeOf(state, ability)
        if value > 0 and time > 0 then
            local _, cap = toldOf(state, ability)
            entries[#entries + 1] = { ability = ability, value = value, time = time,
                cost = (ability.cost or 0) > 0 and ability.power == "mana" and ability.cost or 0,
                most = math.min(ceilingOf(state, ability, tables), type(cap) == "number" and cap or math.huge) }
        end
    end
    local function fill(price)
        for _, entry in ipairs(entries) do
            entry.net = (entry.value - price * entry.cost) / entry.time
        end
        table.sort(entries, function(a, b)
            if a.net ~= b.net then
                return a.net > b.net
            end
            if a.cost ~= b.cost then
                return a.cost < b.cost
            end
            return tostring(a.ability.name) < tostring(b.ability.name)
        end)
        local timeLeft, total, spent, uses = 1, 0, 0, {}
        for place, entry in ipairs(entries) do
            if entry.net > 0 and timeLeft > 1e-12 then
                local each = math.min(entry.most, timeLeft / entry.time)
                uses[entry.ability] = { uses = each, place = place, entry = entry }
                timeLeft, total, spent = timeLeft - each * entry.time, total + each * entry.value, spent + each * entry.cost
            end
        end
        return { total = total, spent = spent, uses = uses }
    end
    local low = fill(0)
    if low.spent <= mana + 1e-9 then
        return nil -- flat out is paid for: nothing to mix
    end
    local top = 0
    for _, entry in ipairs(entries) do
        if entry.cost > 0 then
            top = math.max(top, entry.value / entry.cost)
        end
    end
    local lowPrice, highPrice = 0, top * 1.000001 + 1e-9
    local high = fill(highPrice)
    for _ = 1, 24 do
        local middle = (lowPrice + highPrice) / 2
        local plan = fill(middle)
        if plan.spent > mana + 1e-9 then
            lowPrice, low = middle, plan
        else
            highPrice, high = middle, plan
        end
    end
    local share = (low.spent - high.spent) > 1e-12 and math.max(0, math.min(1, (mana - high.spent) / (low.spent - high.spent))) or 0
    local parts, total, seen = {}, 0, {}
    for _, plan in ipairs({ { low, share }, { high, 1 - share } }) do
        for ability, used in pairs(plan[1].uses) do
            local part = seen[ability]
            if not part then
                part = { name = ability.name, amount = 0, uses = 0, each = used.entry.value, rank = used.place,
                    paid = used.entry.cost > 0 or nil, cost = used.entry.cost > 0 and used.entry.cost or nil }
                seen[ability] = part
                parts[#parts + 1] = part
            end
            part.uses = part.uses + used.uses * plan[2]
            part.amount = part.amount + used.uses * plan[2] * used.entry.value
            total = total + used.uses * plan[2] * used.entry.value
        end
    end
    local kept = {}
    for _, part in ipairs(parts) do
        if part.uses > 1e-12 then
            kept[#kept + 1] = part
        end
    end
    table.sort(kept, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        end
        return tostring(a.name) < tostring(b.name)
    end)
    return total, kept
end

local function planOnce(state, abilities, tables, budgetOf, bonus, whole)
    local used, parts, strikes, short = spend(state, abilities, tables, budgetOf(), false, bonus)
    local total = whole and whole(used, parts, strikes) or used
    if short then
        local used2, parts2, strikes2 = spend(state, abilities, tables, budgetOf(), true, bonus)
        local total2 = whole and whole(used2, parts2, strikes2) or used2
        if total2 > total + 1e-9 then
            used, parts, strikes, total = used2, parts2, strikes2, total2
        end
        if state.priced then
            local budget = budgetOf()
            local used3, parts3 = priced(state, abilities, tables, type(budget.mana) == "number" and budget.mana or 0)
            local total3 = used3 and (whole and whole(used3, parts3, 0) or used3) or nil
            if total3 and total3 > total + 1e-9 then
                used, parts, strikes = used3, parts3, 0
            end
        end
    end
    return used, parts, strikes, short
end

local function plan(state, abilities, tables, budgetOf, bonus, whole)
    local used, parts, strikes, short = planOnce(state, abilities, tables, budgetOf, bonus, whole)
    local gap = state.manaFree and 0 or math.max(0, (state.mp5Idle or 0) - (state.mp5Casting or 0)) / 5
    if not short or gap <= 1e-9 then
        return used, parts, strikes
    end
    -- mana a second that comes back outside the rule, at a plan's own pace
    local function outside(of)
        local casts = 0
        for _, part in ipairs(of) do
            if part.paid then
                casts = casts + (part.uses or 0)
            end
        end
        return math.max(0, 1 - Model.RULE * casts) * gap
    end
    local function with(extra)
        return planOnce(state, abilities, tables, function()
            local budget = budgetOf()
            if type(budget.mana) == "number" then
                budget.mana = budget.mana + extra
            end
            return budget
        end, bonus, whole)
    end
    local low, high = 0, outside(parts)
    if high <= 1e-9 then
        return used, parts, strikes
    end
    -- what the top of the range leaves (less than it took: more mana, more casts)
    local usedHigh, partsHigh, strikesHigh = with(high)
    local leftHigh = outside(partsHigh)
    if leftHigh >= high - 1e-9 then
        return usedHigh, partsHigh, strikesHigh -- still outside the rule all that time: all of it is yours
    end
    -- a straight line between the two ends first (it is one, as long as the same abilities are short)
    local guess = high * high / (2 * high - leftHigh)
    local usedAt, partsAt, strikesAt = with(guess)
    local leftAt = outside(partsAt)
    if math.abs(leftAt - guess) <= 1e-9 then
        return usedAt, partsAt, strikesAt
    end
    if leftAt >= guess then
        low, used, parts, strikes = guess, usedAt, partsAt, strikesAt
    else
        high = guess
    end
    for _ = 1, 12 do
        local middle = (low + high) / 2
        local usedMid, partsMid, strikesMid = with(middle)
        if outside(partsMid) >= middle then
            low, used, parts, strikes = middle, usedMid, partsMid, strikesMid
        else
            high = middle
        end
    end
    return used, parts, strikes
end

-- (hits: the swings or shots that land a second whatever you cast - each brings state.hitMana)
local function manaASecond(state, hits)
    if state.manaFree then
        return math.huge -- the flat-out half: mana is no object
    end
    local back = type(state.hitMana) == "number" and state.hitMana > 0 and state.hitMana * (hits or 0) or 0
    return math.max(0, (state.manaMax or 0) / (targetOf(state).fight or Model.TARGET.fight) + (state.mp5Casting or 0) / 5 + (state.potionMana or 0)
        + back)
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
    local critLess = target.critLess or 0
    local crit = clamp((state.crit or 0) - critLess, 0, 100) / 100
    local missWhite = clamp(target.meleeMiss + (state.off and target.dualMiss or 0) - (state.hit or 0), 0, 100) / 100
    local missYellow = clamp(target.meleeMiss - (state.hit or 0), 0, 100) / 100
    local critWhite = math.min(crit, math.max(0, 1 - missWhite - dodge - glance))
    local landsYellow = math.max(0, 1 - missYellow - dodge)
    local rangedCrit = clamp((state.rangedCrit or 0) - critLess, 0, 100) / 100
    local missShot = clamp(target.meleeMiss - (state.rangedHit or 0), 0, 100) / 100
    local bonus = target.weaponCrit - 1
    return {
        white = math.max(0, 1 - missWhite - dodge - glance * (1 - target.glanceHit)) + critWhite * bonus,
        whiteLands = math.max(0, 1 - missWhite - dodge), critWhite = critWhite,
        yellow = landsYellow + math.min(crit, landsYellow) * bonus, yellowLands = landsYellow, critYellow = math.min(crit, landsYellow),
        shot = (1 - missShot) + math.min(rangedCrit, 1 - missShot) * bonus, shotLands = 1 - missShot,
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
    local white, swingsLand = 0, 0
    for _, hand in ipairs({ "main", "off" }) do
        if state[hand] then
            local amount = swing(state, hand, state.ap) * tables.white * haste / state[hand].speed * armor
            swingsLand = swingsLand + haste / state[hand].speed * tables.whiteLands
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
    -- Your own Windfury TOTEM (procs.totemFury): an attack more, with more attack power, on a hit of the
    -- main hand - a swing or a strike. Windfury Weapon's extra attacks are no such hits, nor the totem's
    -- for the weapon, and the totem's attack gives Maelstrom Weapon no stack (WoWSims Forever's EV-0009).
    local totemFury = type(procs.totemFury) == "table" and state.main
        and (procs.totemFury.chance or 0) / 100 * (procs.totemFury.attacks or 1) * swing(state, "main", state.ap, procs.totemFury.ap or 0)
            * tables.white * armor or 0
    local function totemOf(strikes)
        return state.main and totemFury * (haste / state.main.speed * tables.whiteLands + strikes * tables.yellowLands) or 0
    end
    local function isStrike(ability)
        return ability.school == "physical" and not ability.ranged and (ability.weapon or 0) > 0
    end
    -- MAELSTROM WEAPON: a stack from a melee hit that lands, at a rate a minute - so a hit of a hand gives
    -- one by its speed x the rate / 60 (one a hit at most). The hits: each hand's swings; the main hand's
    -- strikes and, where Windfury Weapon is on it, the extra attacks (a Windfury TOTEM's give none). The
    -- spell is cast as the stacks fill - a stack won while they are full is lost, which is not counted.
    local maelstrom = type(procs.maelstrom) == "table" and type(procs.maelstrom.ppm) == "number" and procs.maelstrom or nil
    local function stacksOf(strikes)
        local stacks = 0
        for _, hand in ipairs({ "main", "off" }) do
            if state[hand] then
                local hits = haste / state[hand].speed * tables.whiteLands
                if hand == "main" then
                    hits = hits + strikes * tables.yellowLands
                    if type(procs.windfury) == "table" then
                        hits = hits * (1 + (procs.windfury.chance or 0) / 100 * (procs.windfury.attacks or 2) * tables.whiteLands)
                    end
                end
                stacks = stacks + math.min(1, maelstrom.ppm * state[hand].speed / 60) * hits
            end
        end
        return stacks
    end
    tables.maelstrom = maelstrom and stacksOf(0) or nil
    tables.whiteDps = white -- (what a per cent more attack speed adds: Slice and Dice)
    local function planned()
        return plan(state, abilities, tables, function()
            return { mana = manaASecond(state, swingsLand), energy = Model.ENERGY_PER_SECOND + (state.energyMore or 0), rage = 7.5 * white / rageDivisor(level) }
        end, function(ability)
            return isStrike(ability) and (fury + totemFury) * tables.yellowLands or 0 -- a strike is a chance of Windfury too
        end, function(amount, _, struck)
            return amount + furyOf(struck) + totemOf(struck)
        end)
    end
    local used, usedParts, strikes = planned()
    if maelstrom and strikes > 0 then
        -- the strikes are hits too: once more, with the stacks they give
        tables.maelstrom = stacksOf(strikes)
        used, usedParts, strikes = planned()
    end
    -- A SPELL CRIT THAT SHARPENS THE MELEE CRIT (Elemental Devastation: procs.devastation = { crit, lasts }).
    -- It is on for as long as one of your offensive spells critted in its last `lasts` seconds: with c such
    -- casts a second, each a crit by your spell crit where it lands, that is 1 - (1 - chance) ^ (c x lasts)
    -- of the fight - and the melee has so much of its crit more, all through (the sum once more with it).
    -- (The logs of 2026-12-30: up 44% of the fight on the top enhancement kills. Not counted: a spell's own
    -- crit bonus, and what the proc does to the luck range.)
    local devastation = type(procs.devastation) == "table" and not state.devastated and procs.devastation or nil
    if devastation and (devastation.crit or 0) > 0 then
        local offensive, casts = {}, 0
        for _, ability in ipairs(abilities) do
            if type(ability) == "table" and type(ability.name) == "string" and ability.kind ~= "heal"
                and ability.school ~= "physical" and not ability.totem then
                offensive[ability.name] = true
            end
        end
        for _, part in ipairs(usedParts) do
            if offensive[part.name] then
                casts = casts + (part.uses or 0)
            end
        end
        local lands = 1 - clamp(target.spellMiss - (state.spellHit or 0), target.spellMissFloor, 100) / 100
        local chance = clamp(state.spellCrit or 0, 0, 100) / 100 * lands
        local uptime = 1 - (1 - chance) ^ (casts * math.max(0, devastation.lasts or 0))
        if uptime > 0 then
            local keen = copy(state)
            keen.devastated, keen.crit = true, (state.crit or 0) + devastation.crit * uptime
            local keenTotal, keenParts = melee(keen, abilities)
            return keenTotal, keenParts, uptime
        end
    end
    -- A CHARGE ON THE TARGET (Stormstrike's: procs.next): each use of its ability that lands raises the
    -- next of the spells it names. So many of their casts as there are charges have it - shared among
    -- them by how often each is cast, for the next one is whichever comes.
    local charge = type(procs.next) == "table" and type(procs.next.spells) == "table" and procs.next or nil
    if charge then
        local charges, casts = 0, 0
        for _, part in ipairs(usedParts) do
            if part.name == charge.by then
                charges = charges + (part.uses or 0) * tables.yellowLands
            elseif type(part.name) == "string" and charge.spells[string.lower(part.name)] then
                casts = casts + (part.uses or 0)
            end
        end
        if charges > 0 and casts > 0 then
            local more = (charge.percent or 0) / 100 * math.min(1, charges / casts)
            for _, part in ipairs(usedParts) do
                if part.name ~= charge.by and type(part.name) == "string" and charge.spells[string.lower(part.name)] and (part.uses or 0) > 0 then
                    used = used + part.amount * more
                    part.amount = part.amount * (1 + more)
                    part.each = part.amount / part.uses
                    part.charged = more
                end
            end
        end
    end
    total = total + used
    for _, part in ipairs(usedParts) do
        parts[#parts + 1] = part
    end
    local amount = furyOf(strikes)
    if amount > 0 then
        total = total + amount
        parts[#parts + 1] = { name = "Windfury", amount = amount }
    end
    amount = totemOf(strikes)
    if amount > 0 then
        total = total + amount
        parts[#parts + 1] = { name = "Windfury Totem", amount = amount }
    end
    -- A PIECE'S CHANCE ON HIT (state.itemProcs: Items.Procs' entries, a weapon's with its hand). It goes off
    -- on a hit that lands - a swing, a strike, an extra attack of Windfury's (the weapon's or the totem's):
    --   "ppm":    so many times a minute at one hit a swing-time - a hit's chance is rate x speed / 60
    --   "chance": a per cent of the hits; icd: never two within so many seconds
    -- A weapon's on the hits of its own hand, any other piece's on every hit of both. What it lands: an
    -- amount (a spell without spell power: crit, the target's miss and resistance; physical: its armor, and
    -- what lands over time passes that too) or extra attacks (each one more swing of the main hand).
    -- (WoWSims Forever's sim gives the same count: 142 hits in three minutes, each 1.95 x 3.7 / 60 a chance.)
    if type(state.itemProcs) == "table" and #state.itemProcs > 0 then
        local windy = (type(procs.windfury) == "table" and (procs.windfury.chance or 0) / 100 * (procs.windfury.attacks or 2) or 0)
            + (type(procs.totemFury) == "table" and (procs.totemFury.chance or 0) / 100 * (procs.totemFury.attacks or 1) or 0)
        local hits = {}
        if state.main then
            hits.main = (haste / state.main.speed * tables.whiteLands + strikes * tables.yellowLands) * (1 + windy * tables.whiteLands)
        end
        if state.off then
            hits.off = haste / state.off.speed * tables.whiteLands
        end
        local crit = clamp(state.spellCrit or 0, 0, 100) / 100
        local miss = clamp(target.spellMiss - (state.spellHit or 0), target.spellMissFloor, 100) / 100
        for _, proc in ipairs(state.itemProcs) do
            local often = 0
            for _, hand in ipairs({ "main", "off" }) do
                if hits[hand] and (proc.hand == nil or proc.hand == hand) then
                    often = often + hits[hand] * (proc.kind == "ppm" and (proc.rate or 0) * state[hand].speed / 60 or (proc.rate or 0) / 100)
                end
            end
            if often > 0 and (proc.icd or 0) > 0 then
                often = 1 / (proc.icd + 1 / often)
            end
            local each = 0
            if (proc.attacks or 0) > 0 then
                each = proc.attacks * swing(state, "main", state.ap) * tables.white * armor
            elseif proc.school == "physical" then
                each = ((proc.flat or 0) * armor + (proc.over or 0)) * Model.Taken(state, "physical")
            elseif (proc.stacks or 0) > 0 and (proc.seconds or 0) > 0 and often > 0 then
                -- WHAT STACKS ON THE ENEMY (a poison: "108 Nature damage over 12 sec. Stacks up to 5 times"):
                -- every one that lands starts the time anew, so its worth is not a sum of the hits - it is the
                -- stacks, for as long as one more lands before the time is out (so many a second: the chance
                -- that none came for that long is e to the minus that), less the start of the fight, while the
                -- stacks are still coming. An estimate.
                local lands = often * (1 - miss)
                local held = 1 - math.exp(-lands * proc.seconds)
                local fight = target.fight or Model.TARGET.fight
                local coming = lands > 0 and math.min(1, proc.stacks / lands / fight) or 1
                each = proc.stacks * (proc.over or 0) / proc.seconds * held * (1 - coming / 2)
                    * (1 - Model.Resisted(state, proc.school)) * Model.Taken(state, proc.school) / often
            else
                -- (noCrit: a poison never crits)
                each = ((proc.flat or 0) + (proc.over or 0)) * (proc.noCrit and 1 or (1 + crit * (target.spellCrit - 1))) * (1 - miss)
                    * (1 - Model.Resisted(state, proc.school)) * Model.Taken(state, proc.school)
            end
            if often > 0 and each > 0 then
                total = total + often * each
                parts[#parts + 1] = { name = proc.name or "A chance on hit", amount = often * each, uses = often, each = each }
            end
        end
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
    local shotsLand = 0
    if state.ranged then
        local haste = shotHaste(state)
        local amount = swing(state, "ranged", state.rap) * tables.shot * haste / state.ranged.speed * armor
        shotsLand = haste / state.ranged.speed * tables.shotLands
        total = total + amount
        parts[#parts + 1] = { name = "Shots", amount = amount }
    end
    local used, usedParts = plan(state, abilities, tables, function()
        return { mana = manaASecond(state, shotsLand) }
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
    -- (the shots that land bring mana as at range: the trips' share of them is not taken off here)
    local shotsLand = state.ranged and shotHaste(state) / state.ranged.speed * tables.shotLands or 0
    local used, usedParts = plan(state, abilities, tables, function()
        return { mana = manaASecond(state, shotsLand) }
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

-- ONE OF A PLACE (ability.slot: a warlock's Banes - "Only one Bane per Warlock can be active on any one
-- target", WoWSims Forever): of the abilities that hold one place on the enemy, the one that does the most
-- a second where it is kept up in a fight of this length; the one you put first in your own rotation
-- before that. The others are left out.
local function oneOfASlot(state, abilities, tables)
    local best
    for _, ability in ipairs(abilities) do
        if ability.slot then
            local place = toldOf(state, ability)
            local pace = Model.Value(state, ability, tables) * ceilingOf(state, ability, tables)
            local was = best and best[ability.slot]
            local wins = not was
            if was and (place or math.huge) ~= (was.place or math.huge) then
                wins = (place or math.huge) < (was.place or math.huge)
            elseif was then
                wins = pace > was.pace
            end
            if wins then
                best = best or {}
                best[ability.slot] = { ability = ability, place = place, pace = pace }
            end
        end
    end
    if not best then
        return abilities
    end
    local out = {}
    for _, ability in ipairs(abilities) do
        if not ability.slot or best[ability.slot].ability == ability then
            out[#out + 1] = ability
        end
    end
    return out
end

local function caster(state, abilities)
    local tables = Model.Tables(state)
    abilities = oneOfASlot(state, abilities, tables)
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
    local unpierced = { target = state.target, spellPen = 0 } -- (a pet's cast takes none of your Spell Piercing)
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
            each = ((spell.flat or 0) + (spell.over or 0) + moreCast) * spellLands * (1 - Model.Resisted(unpierced, spell.school))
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
    abilities = Model.Modded(state, type(abilities) == "table" and abilities or {})
    if Model.UNITS[roleKey] == "HPS" and not state.priced then
        state = copy(state)
        state.priced = true -- a healer short of mana mixes its heals (the plan's `priced`)
    end
    -- (a third answer: the share of the fight a spell crit's melee crit is up - the melee model's)
    local total, parts, devastation = how(state, abilities)
    -- half paced by mana, half flat out: each part's amount and pace the two halves' mean
    local paced = clamp(Model.PACED_SHARE, 0, 1)
    if paced < 1 and not state.manaFree then
        local free = copy(state)
        free.manaFree = true
        local freeTotal, freeParts, freeDevastation = how(free, abilities)
        if devastation or freeDevastation then
            devastation = (devastation or 0) * paced + (freeDevastation or 0) * (1 - paced)
        end
        if math.abs(freeTotal - total) > 1e-9 then
            local byName, merged = {}, {}
            for _, part in ipairs(parts) do
                local entry = { name = part.name, amount = part.amount * paced, uses = part.uses and part.uses * paced or nil, each = part.each,
                    rank = part.rank, paid = part.paid, cost = part.cost, opens = part.opens,
                    points = part.points and part.points * paced or nil, spends = part.spends and part.spends * paced or nil }
                byName[part.name], merged[#merged + 1] = entry, entry
            end
            for _, part in ipairs(freeParts) do
                local entry = byName[part.name]
                if not entry then
                    entry = { name = part.name, amount = 0, uses = part.uses and 0 or nil, each = part.each,
                        rank = part.rank, paid = part.paid, cost = part.cost, opens = part.opens }
                    byName[part.name], merged[#merged + 1] = entry, entry
                end
                entry.amount = entry.amount + part.amount * (1 - paced)
                if part.uses then
                    entry.uses = (entry.uses or 0) + part.uses * (1 - paced)
                end
                if part.points then
                    entry.points = (entry.points or 0) + part.points * (1 - paced)
                end
                if part.spends then
                    entry.spends = (entry.spends or 0) + part.spends * (1 - paced)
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
    return { total = total, parts = parts, devastation = devastation }
end

------------------------------------------------------------------------
-- What a point is worth
------------------------------------------------------------------------
-- the outputs a role's number moves with, and the step each is tried at
local STEPS = {
    melee = { ap = 10, meleeCrit = 1, meleeHit = 1, meleeHaste = 1, expertise = 1, spellDamage = 10, spellCrit = 1, spellHit = 1, spellPen = 10,
        mana = 100, mp5Casting = 5, mp5 = 5, procDps = 1, energy = 1 },
    ranged = { rap = 10, rangedCrit = 1, rangedHit = 1, rangedHaste = 1, mana = 100, mp5Casting = 5, mp5 = 5, ammoDps = 1, quiverHaste = 1 },
    weave = { rap = 10, rangedCrit = 1, rangedHit = 1, rangedHaste = 1, ap = 10, meleeCrit = 1, meleeHit = 1, expertise = 1,
        mana = 100, mp5Casting = 5, mp5 = 5, ammoDps = 1, quiverHaste = 1 },
    caster = { spellDamage = 10, spellCrit = 1, spellHit = 1, spellHaste = 1, spellPen = 10, mana = 100, mp5Casting = 5, mp5 = 5, tapMana = 10 },
    healer = { healing = 10, spellCrit = 1, spellHaste = 1, mana = 100, mp5Casting = 5, mp5 = 5 },
}
-- a chance to hit stops counting at the cap: at the cap one more point adds nothing, yet the points you
-- have are worth what the last of them added - so these are weighed by the better of one more and one less
local CAPPED = { meleeHit = true, rangedHit = true, spellHit = true, expertise = true }
Model.STEPS = STEPS
-- a spec's way of playing (Worth.STYLES) is worked out by the model of its base
for key, style in pairs(type(ns.Worth) == "table" and type(ns.Worth.STYLES) == "table" and ns.Worth.STYLES or {}) do
    Model.UNITS[key], BY_ROLE[key], STEPS[key] = Model.UNITS[style.base], BY_ROLE[style.base], STEPS[style.base]
end

-- One point of each output, in the role's unit, at this state - and the number itself:
--   { unit, total, parts, weights = { [output] = a point } }
-- `survival` (0.5, or 1 for "survival first"): health and armor get a weight too - what a point adds to
-- your effective health, said in the role's unit: 1% more effective health = `survival`% more of the number.
-- breathe: the caller's own stop between two sums (a background job: Loadout.lua) - each output weighed is a
-- whole sum of the model, twenty of them in a row were one long slice. Only a caller that stands straight
-- in a job passes one; nil runs whole, as ever.
function Model.Weights(roleKey, state, abilities, survival, breathe)
    local function pause()
        if breathe then
            breathe("weights")
        end
    end
    if type(state) == "table" then
        state = copy(state)
        state.hold = {} -- the order of the abilities as it is now, kept through every step below
    end
    local base = Model.Dps(roleKey, state, abilities)
    if not base then
        return nil
    end
    local weights = {}
    local energy = false -- (energy a second: only for who spends it)
    for _, ability in ipairs(type(abilities) == "table" and abilities or {}) do
        energy = energy or (type(ability) == "table" and ability.power == "energy")
    end
    for output, step in pairs(STEPS[roleKey]) do
        if (output ~= "tapMana" or type(state.lifeTap) == "table") and (output ~= "energy" or energy) then -- (mana a Life Tap: only with one)
            pause()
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
                pause()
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

------------------------------------------------------------------------
-- Luck
------------------------------------------------------------------------
-- The number is the AVERAGE fight: every crit and every proc at its own rate. A real fight has only so
-- many rolls, and comes out above or below. (The user, 2026-12-27: "for procs and crits we need to model a
-- standard proc rate but also establish how 'lucky' someone got" / "sim to 50th percentile of luck but also
-- be able to achieve 100th (based on data not 100% crit rate)". The ten best logged enhancement kills of
-- one three-minute boss crit on 26% to 42% of their swings; of a ninety-second one, 17% to 47%.)
--
-- How far out: something that happens with chance p on each of n rolls happens on a share p of them, give
-- or take sqrt(p (1 - p) / n) - one SPREAD. Each gamble on its own is moved a spread up and a spread
-- down and the number worked out both ways: half the difference is what that gamble's luck is worth.
-- The gambles know nothing of each other, so the whole is the root of the sum of their squares.
-- The gambles (his pick: crits and procs - a miss, a dodge, a glancing blow stay at their average):
--   crit   swings of both hands and strikes: state.crit            (Windfury's extra attacks are not counted as rolls)
--   shot   shots and what is fired with the weapon: state.rangedCrit
--   spell  casts that land at once (damage, or a healer's heals): state.spellCrit - what lands over time has no crit
--   windfury, totemFury   a hit of the main hand that lands, by the chance its words give
--   maelstrom             a hit that lands, by its rate a minute
--   a piece's chance on hit, each on its own (state.itemProcs)
-- A pet's own crits are not in it. A fight's length is the target's: a short fight swings wider.
-- One fight in ten is luckier than ONE_IN_TEN spreads above the average, one in ten unluckier than as
-- many below (his pick). How lucky the luckiest LOGGED kill was is the logs' to say (Logs.lua).
Model.ONE_IN_TEN = 1.2816

local LUCK_NAMES = {
    crit = "crits of swings and strikes", shot = "crits of shots", spell = "crits of spells", heal = "crits of heals",
    windfury = "Windfury Weapon", totemFury = "Windfury Totem", maelstrom = "Maelstrom Weapon",
}

-- -> { average, sd (of the number, one spread of all the gambles together), fight (seconds),
--      sources = { { key, name, chance (a roll's), trials (rolls in the fight), spread (of the share), sd (of the number) }, ... } }
-- the biggest gamble first. `done`: Model.Dps's answer for this state, where it is at hand. Nil for a
-- role the model does not speak for.
function Model.Luck(roleKey, state, abilities, done)
    local how = BY_ROLE[roleKey]
    if not how or type(state) ~= "table" then
        return nil
    end
    abilities = type(abilities) == "table" and abilities or {}
    done = type(done) == "table" and type(done.parts) == "table" and done or Model.Dps(roleKey, state, abilities)
    if not done then
        return nil
    end
    local target, tables = targetOf(state), Model.Tables(state)
    local fight = target.fight or Model.TARGET.fight
    local used = {}
    for _, part in ipairs(done.parts) do
        if type(part.name) == "string" and type(part.uses) == "number" then
            used[part.name] = (used[part.name] or 0) + part.uses
        end
    end
    -- the rolls a second: strikes (and those that land), what is fired, casts that land at once
    local strikes, strikesLand, fired, casts = 0, 0, 0, 0
    for _, ability in ipairs(abilities) do
        local uses = type(ability.name) == "string" and used[ability.name] or 0
        if uses > 0 and not ability.totem then
            if ability.school == "physical" then
                if (ability.weapon or 0) > 0 or (ability.flat or 0) > 0 then
                    if ability.ranged then
                        fired = fired + uses
                    else
                        strikes, strikesLand = strikes + uses, strikesLand + uses * tables.yellowLands
                    end
                end
            elseif (ability.flat or 0) > 0 then
                casts = casts + uses
            end
        end
    end
    local haste = 1 + math.max(-50, state.haste or 0) / 100
    local swings, mainSwings = 0, 0
    if how == melee then
        for _, hand in ipairs({ "main", "off" }) do
            if state[hand] then
                swings = swings + haste / state[hand].speed
            end
        end
        mainSwings = state.main and haste / state.main.speed or 0
    end
    local sources = {}
    -- one gamble: a chance p on n rolls, and how the state is with the chance moved by `by` (a share)
    local function gamble(key, name, p, n, with)
        if p <= 0 or p >= 1 or n < 1 then
            return
        end
        local spread = math.sqrt(p * (1 - p) / n)
        local up, down = math.min(spread, 1 - p), math.min(spread, p)
        local high, low = Model.Dps(roleKey, with(up), abilities), Model.Dps(roleKey, with(-down), abilities)
        local sd = high and low and (high.total - low.total) / 2 or 0
        if sd > 1e-9 then
            sources[#sources + 1] = { key = key, name = name or LUCK_NAMES[key] or key, chance = p, trials = n, spread = spread, sd = sd }
        end
    end
    local function stateWith(field, by)
        local out = copy(state)
        out[field] = (state[field] or 0) + by * 100
        return out
    end
    local critLess = target.critLess or 0
    -- crits
    if how == melee or (how == weave and strikes > 0) then
        gamble("crit", nil, clamp((state.crit or 0) - critLess, 0, 100) / 100, (swings + strikes) * fight, function(by)
            return stateWith("crit", by)
        end)
    end
    if (how == ranged or how == weave) and state.ranged then
        gamble("shot", nil, clamp((state.rangedCrit or 0) - critLess, 0, 100) / 100, (shotHaste(state) / state.ranged.speed + fired) * fight, function(by)
            return stateWith("rangedCrit", by)
        end)
    end
    gamble(Model.UNITS[roleKey] == "HPS" and "heal" or "spell", nil, clamp(state.spellCrit or 0, 0, 100) / 100, casts * fight, function(by)
        return stateWith("spellCrit", by)
    end)
    -- what goes off by chance on a hit (melee)
    if how == melee and state.main then
        local procs = type(state.procs) == "table" and state.procs or {}
        local mainLands = mainSwings * tables.whiteLands + strikesLand
        local allLands = swings * tables.whiteLands + strikesLand
        local function procWith(key, change)
            local out = copy(state)
            out.procs = {}
            for name, value in pairs(procs) do
                out.procs[name] = value
            end
            local moved = {}
            for name, value in pairs(procs[key]) do
                moved[name] = value
            end
            change(moved)
            out.procs[key] = moved
            return out
        end
        for _, key in ipairs({ "windfury", "totemFury" }) do
            if type(procs[key]) == "table" and type(procs[key].chance) == "number" then
                gamble(key, nil, procs[key].chance / 100, mainLands * fight, function(by)
                    return procWith(key, function(moved)
                        moved.chance = procs[key].chance + by * 100
                    end)
                end)
            end
        end
        if type(procs.maelstrom) == "table" and type(procs.maelstrom.ppm) == "number" and procs.maelstrom.ppm > 0 then
            local each = math.min(1, procs.maelstrom.ppm * state.main.speed / 60)
            gamble("maelstrom", nil, each, allLands * fight, function(by)
                return procWith("maelstrom", function(moved)
                    moved.ppm = procs.maelstrom.ppm * (each + by) / each
                end)
            end)
        end
        -- a piece's chance on hit: by the hits of the hand it is in (a trinket's: of both)
        for index, proc in ipairs(type(state.itemProcs) == "table" and state.itemProcs or {}) do
            local lands, each = 0, 0
            for _, hand in ipairs({ "main", "off" }) do
                if state[hand] and (proc.hand == nil or proc.hand == hand) then
                    local hits = haste / state[hand].speed * tables.whiteLands + (hand == "main" and strikesLand or 0)
                    lands = lands + hits
                    each = each + hits * (proc.kind == "ppm" and math.min(1, (proc.rate or 0) * state[hand].speed / 60) or (proc.rate or 0) / 100)
                end
            end
            each = lands > 0 and each / lands or 0
            if each > 0 and (proc.rate or 0) > 0 then
                gamble("item" .. index, proc.name or "A chance on hit", each, lands * fight, function(by)
                    local out = copy(state)
                    out.itemProcs = {}
                    for at, other in ipairs(state.itemProcs) do
                        out.itemProcs[at] = other
                    end
                    local moved = {}
                    for name, value in pairs(proc) do
                        moved[name] = value
                    end
                    moved.rate = proc.rate * (each + by) / each
                    out.itemProcs[index] = moved
                    return out
                end)
            end
        end
    end
    local sum = 0
    for _, source in ipairs(sources) do
        sum = sum + source.sd * source.sd
    end
    table.sort(sources, function(a, b)
        if a.sd ~= b.sd then
            return a.sd > b.sd
        end
        return a.key < b.key
    end)
    return { average = done.total, sd = math.sqrt(sum), fight = fight, sources = sources }
end

-- The number a fight comes out at that is so many spreads lucky (below nothing: unlucky) - nil without luck
function Model.LuckAt(luck, spreads)
    if type(luck) ~= "table" or type(luck.average) ~= "number" or type(spreads) ~= "number" then
        return nil
    end
    return luck.average + spreads * (luck.sd or 0)
end
