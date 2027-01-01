-- Worth: what a piece gives THIS character, and what that is worth for a role.
--
-- Two steps, both plain sums:
--
--   1. Worth.Outputs(piece, rates, talents, boosted): the piece's stats turned into what they give you -
--      health, mana, attack power, spell damage, healing, per cents of crit / hit / haste / dodge, armor,
--      mana every five seconds - by the character's own rates (Rates.lua) and talents (Talents.lua). The
--      maths is AKForeverTooltip's stat block. `boosted`: the piece's bonus of a place counts too.
--
--   2. Worth.Score(outputs, role, context): every output times the role's weight, added up into one
--      number in the role's unit ("attack power", "spell damage", "healing", "health").
--        * a per cent of melee or ranged crit, hit or haste is weighed as 1% of your white damage a
--          second, said as attack power (14 attack power = one damage a second, the sheet's own number):
--          a swing's worth only - no ability is in it;
--        * a caster's and a tank's per cents are weighed by a rule of thumb that grows with your level;
--        * a weapon's own damage a second counts as 14 attack power a point in the main hand (half in
--          the off hand) for a role that swings it, in the ranged slot for one that shoots.
--      THE WEIGHTS ARE STARTING VALUES, chosen by the author and not measured on Forever. '/ll weights'
--      shows them, '/ll weight <output> <number>' changes one for the role in use.
--
--      Since 2026-12-14 these weights are the fallback: melee, ranged, caster and healer are weighed by
--      the model (Model.lua, Worth.ModelRole) in damage or healing a second wherever the sheet and the
--      spellbook told enough; tank, bear, cat and regen - and a role the model could not speak for -
--      are weighed as above.
local _, ns = ...

local Worth = {}
ns.Worth = Worth

local STAT_ORDER = ns.Talents.STAT_ORDER
local ARMOR_PER_AGILITY = 2
local BLOCK_PER_STRENGTH = 1 / 20

-- the name a kind of per cent has in the green lines' and the enchants' words
local TEXT_OF = {
    spellCrit = "spellCrit", meleeCrit = "physCrit", rangedCrit = "physCrit",
    spellHit = "spellHit", meleeHit = "physHit", rangedHit = "physHit",
    dodge = "dodge", parry = "parry", block = "block",
    meleeHaste = "physHaste", rangedHaste = "physHaste", spellHaste = "spellHaste",
    expertise = "expertise",
}
-- 10 points of Expertise = 1% fewer dodges and parries: the item's own line divides its points by ten
local EXPERTISE_PER_POINT = 0.1

-- the attack power the sheet counts as one damage a second (ATTACK_POWER_MAGIC_NUMBER: 14)
local function powerPerDamage()
    local each = _G.ATTACK_POWER_MAGIC_NUMBER
    return type(each) == "number" and each > 0 and each or 14
end
Worth.PowerPerDamage = powerPerDamage

local function merged(into, from)
    for key, amount in pairs(type(from) == "table" and from or {}) do
        into[key] = (into[key] or 0) + amount
    end
    return into
end

------------------------------------------------------------------------
-- 1. What the piece gives
------------------------------------------------------------------------
Worth.OUTPUTS = {
    "health", "mana", "ap", "rap", "feralAp", "spellDamage", "healing",
    "meleeCrit", "rangedCrit", "spellCrit", "meleeHit", "rangedHit", "spellHit",
    "meleeHaste", "rangedHaste", "spellHaste", "dodge", "parry", "block", "armor", "defense", "blockValue",
    "mp5", "mp5Casting", "spellPen", "expertise", "procDps", "dps",
    -- damage of one school alone: weighed by the model, for the schools your spells are of
    "holyDamage", "fireDamage", "natureDamage", "frostDamage", "shadowDamage", "arcaneDamage",
    -- mana one Life Tap gives more (Spirit's share of it): weighed by the model, for who has the spell
    "tapMana",
    -- energy a second more (a set's "chance on melee attack to restore energy"): weighed by the model, for who spends energy
    "energy",
    -- a hunter's ammunition (damage a second on every shot) and quiver (% faster shots): weighed by the model
    "ammoDps", "quiverHaste",
}

function Worth.Outputs(piece, rates, talents, boosted, against)
    talents = type(talents) == "table" and talents or ns.Talents.NONE
    rates = type(rates) == "table" and rates or {}
    local flat = merged({}, piece.flat)
    local rating = merged({}, piece.rating)
    local named = merged({}, piece.enchantPercent) -- per cents named outright: an enchant's, a place's bonus
    if boosted then
        for _, boost in ipairs(piece.boosts or {}) do
            if type(boost.adds) == "table" then
                merged(flat, boost.adds.flat)
                merged(rating, boost.adds.rating)
                merged(named, boost.adds.percent)
            end
        end
    end
    local text = merged({}, piece.textPercent)
    if against then
        -- a bonus against one kind of monster counts only when the set is asked for against it
        for _, entry in ipairs(piece.versus or {}) do
            if type(entry.kinds) == "table" and entry.kinds[against] and type(entry.adds) == "table" then
                merged(flat, entry.adds.flat)
                merged(text, entry.adds.percent)
            end
        end
    end
    local out = {}

    local function part(kind)
        return type(talents[kind]) == "table" and talents[kind] or {}
    end
    local function factor(kind)
        return type(talents[kind]) == "number" and talents[kind] or 1
    end
    -- a stat a talent raises by a per cent ("Increases your Intellect by 10%") counts for that much more
    local points = {}
    for _, stat in ipairs(STAT_ORDER) do
        local raise = part("stat")[stat]
        points[stat] = (flat[stat] or 0) * (type(raise) == "number" and raise or 1)
    end

    -- the per cent a rating gives at your level; with no rate for it, what the piece's own line says;
    -- and a per cent named outright
    local function fromItem(kind)
        local outright = named[TEXT_OF[kind] or ""] or 0
        local have, rate = rating[kind], type(rates.rating) == "table" and rates.rating[kind]
        if have and rate then
            return have * rate + outright
        end
        return (text[TEXT_OF[kind] or ""] or 0) + outright
    end
    local function fromStat(stat, rate)
        return type(rates[rate]) == "number" and points[stat] * rates[rate] or 0
    end
    -- what a talent's share of the stats gives: "attack power by 100% of your Intellect"
    local function byWords(kind)
        local sum = 0
        for _, stat in ipairs(STAT_ORDER) do
            local each = part(kind)[stat]
            if type(each) == "number" then
                sum = sum + points[stat] * each
            end
        end
        return sum
    end
    -- attack power from the stats: the sheet's number for a point; a stat the sheet gives nothing for
    -- counts by a talent's words
    local function power(kind, sheet)
        local sum, words = 0, part(kind)
        for _, stat in ipairs(STAT_ORDER) do
            local each = rates[sheet[stat] or ""]
            if type(each) == "number" and each > 0 then
                sum = sum + points[stat] * each
            elseif type(words[stat]) == "number" then
                sum = sum + points[stat] * words[stat]
            end
        end
        return sum
    end

    out.mana = (flat.mana or 0)
    if type(rates.int) == "number" and points.int ~= 0 then
        out.mana = out.mana + ns.Rates.Stepped(points.int, rates.int, _G.INTELLECT_BREAK or 20, _G.MANA_PER_INTELLECT or 15) * factor("mana")
    end
    out.health = (flat.health or 0)
    if type(rates.sta) == "number" and points.sta ~= 0 then
        out.health = out.health + ns.Rates.Stepped(points.sta, rates.sta, _G.STAMINA_BREAK or 20, rates.hpPerSta or 10) * factor("health")
    end

    out.spellCrit = fromStat("int", "spellCritPerInt") + fromItem("spellCrit")
    out.meleeCrit = fromStat("agi", "critPerAgi") + fromItem("meleeCrit")
    out.rangedCrit = fromStat("agi", "critPerAgi") + fromItem("rangedCrit")
    out.meleeHit, out.rangedHit, out.spellHit = fromItem("meleeHit"), fromItem("rangedHit"), fromItem("spellHit")
    out.meleeHaste, out.rangedHaste, out.spellHaste = fromItem("meleeHaste"), fromItem("rangedHaste"), fromItem("spellHaste")
    out.ammoDps, out.quiverHaste = flat.ammoDps or 0, flat.quiverHaste or 0

    out.ap = (flat.ap or 0) + power("ap", { str = "apPerStr", agi = "apPerAgi", int = "apPerInt" })
    out.rap = (flat.ap or 0) + (flat.rap or 0) + power("rap", { agi = "rapPerAgi", int = "rapPerInt" })
    out.feralAp = flat.feralAp or 0
    -- weapon damage ("+5 Weapon Damage", a scope's "+7 Damage"): a point of damage a swing is 14 attack
    -- power over the weapon's speed - the piece's own speed when it is a weapon, else the one in hand
    if (flat.weaponDamage or 0) > 0 then
        local speed = piece.speed or rates[piece.ranged and "rangedSpeed" or "weaponSpeed"]
        if type(speed) == "number" and speed > 0 then
            local worth = flat.weaponDamage * powerPerDamage() / speed
            if piece.ranged then
                out.rap = out.rap + worth
            else
                out.ap = out.ap + worth
            end
        end
    end

    local shared = flat.spellPower or 0
    out.spellDamage = shared + (flat.spellDamage or 0) + byWords("spell")
    out.healing = shared + (flat.healing or 0) + byWords("heal")
    for _, field in pairs(ns.Items.SCHOOL_FIELD) do
        out[field] = flat[field] or 0
    end

    out.dodge = fromStat("agi", "dodgePerAgi") + fromItem("dodge")
    out.parry, out.block = fromItem("parry"), fromItem("block")
    out.armor = (flat.armor or 0) + points.agi * ARMOR_PER_AGILITY + byWords("armor")
    out.defense = flat.defense or 0
    -- what a block stops: the shield's and the lines', and a twentieth of a point for Strength (Classic's)
    out.blockValue = (flat.blockValue or 0) + points.str * BLOCK_PER_STRENGTH

    -- mana every five seconds: Spirit's while not casting, the share of it that runs on while casting,
    -- and what the piece gives outright
    local spirit = fromStat("spi", "mp5PerSpirit")
    -- (the fight's share where the set's maker worked one out - Rates.FightShare - else the sheet's)
    local share = type(talents.castingShare) == "number" and talents.castingShare or rates.castingShare
    share = type(share) == "number" and math.max(0, math.min(1, share)) or 0
    out.mp5 = spirit + (flat.mp5 or 0)
    out.mp5Casting = spirit * share + (flat.mp5 or 0)
    -- "Allows 8% of your Mana regeneration to continue while casting": that share of what your Spirit
    -- gives back a second when you are not casting (as the sheet had it), said per five
    local let = (type(text.castingShare) == "number" and text.castingShare or 0) + (type(named.castingShare) == "number" and named.castingShare or 0)
    if let ~= 0 and type(rates.spiritRegen) == "number" then
        out.mp5Casting = out.mp5Casting + let / 100 * rates.spiritRegen * 5
    end
    -- what the piece does to spells it names: the model's to count (Model.Mods), not a number of its own
    out.spellMods = type(piece.spellMods) == "table" and piece.spellMods or nil
    -- its chance on hit: the model's to count too (Model.ProcsWorth)
    out.procs = type(piece.procs) == "table" and piece.procs or nil

    out.spellPen = flat.spellPen or 0
    -- Forever's Life Tap: "Spirit increases the amount converted" - a point of Spirit, a point of mana a tap
    out.tapMana = points.spi * (type(talents.tapPerSpirit) == "number" and talents.tapPerSpirit or 0)
    out.expertise = rating.expertise and (rating.expertise * EXPERTISE_PER_POINT + (named.expertise or 0)) or fromItem("expertise")
    out.dps = flat.dps or 0
    out.energy = flat.energy or 0
    -- damage a second a weapon's enchant lands by chance (Enchants.lua: Fiery Weapon)
    out.procDps = flat.procDps or 0
    return out
end

------------------------------------------------------------------------
-- 2. What that is worth for a role
------------------------------------------------------------------------
-- weights: an output's worth a point, in the role's unit. percent: { how 1% is weighed, times }:
--   "melee" / "ranged"  1% of your white damage a second, as attack power
--   "level"             a rule of thumb at level 60, in step with your level
-- dps: a weapon's damage a second, a point, by the hand it sits in.
-- hit: the kind of hit the role lives by - the one a "hit at least" wish is about (none: a healer).
Worth.ROLES = {
    melee = {
        name = "Melee damage", unit = "attack power", hit = "meleeHit",
        weights = { ap = 1, health = 0.02 },
        percent = { meleeCrit = { "melee", 1 }, meleeHit = { "melee", 1 }, meleeHaste = { "melee", 1 } },
        dps = { main = 14, off = 7 },
    },
    cat = {
        name = "Cat", unit = "attack power", hit = "meleeHit",
        weights = { ap = 1, feralAp = 1, health = 0.02 },
        percent = { meleeCrit = { "melee", 1 }, meleeHit = { "melee", 1 }, meleeHaste = { "melee", 1 } },
        dps = {}, -- a form does not swing the weapon
    },
    ranged = {
        name = "Ranged damage", unit = "ranged attack power", hit = "rangedHit",
        weights = { rap = 1, mana = 0.02, mp5 = 0.5, health = 0.02, ammoDps = 14 },
        percent = { rangedCrit = { "ranged", 1 }, rangedHit = { "ranged", 1 }, rangedHaste = { "ranged", 1 }, quiverHaste = { "ranged", 1 } },
        dps = { ranged = 14 },
    },
    -- a hunter in and out of melee (Model: weave): the shots first, the strikes of a trip beside them
    weave = {
        name = "In and out (shots, and melee on Raptor Strike)", unit = "ranged attack power", hit = "rangedHit",
        weights = { rap = 1, ap = 0.25, mana = 0.02, mp5 = 0.5, health = 0.02, ammoDps = 14 },
        percent = { rangedCrit = { "ranged", 1 }, rangedHit = { "ranged", 1 }, rangedHaste = { "ranged", 1 }, quiverHaste = { "ranged", 1 } },
        dps = { ranged = 14, main = 3 },
    },
    caster = {
        name = "Spell damage", unit = "spell damage", hit = "spellHit",
        weights = { spellDamage = 1, mana = 0.03, mp5Casting = 2, health = 0.01 },
        percent = { spellCrit = { "level", 8 }, spellHit = { "level", 12 }, spellHaste = { "level", 10 } },
        dps = {},
    },
    -- atLeast: the output a "must reach" wish of this role is about (a healer: mana per 5 while casting -
    -- the user, 2026-12-19: "I'd love for healers to be able to target a minimum 100 mp 5in combat")
    healer = {
        name = "Healing", unit = "healing", atLeast = "mp5Casting",
        weights = { healing = 1, mana = 0.05, mp5Casting = 3.5, mp5 = 0.5, health = 0.01 },
        percent = { spellCrit = { "level", 6 }, spellHaste = { "level", 10 } },
        dps = {},
    },
    tank = {
        name = "Tank", unit = "health", hit = "meleeHit",
        weights = { health = 1, armor = 0.15, ap = 0.2, defense = 8 },
        percent = { dodge = { "level", 60 }, parry = { "level", 60 }, block = { "level", 20 }, meleeHit = { "level", 15 } },
        dps = { main = 3 },
    },
    -- the most mana coming back while you cast (the user, 2026-12-12: "max mp5/regen gear (in combat)"):
    -- what a piece gives outright, and the share of Spirit's regen that runs on while casting. What runs
    -- only between casts breaks a tie.
    regen = {
        name = "Mana regen (in combat)", unit = "mana per 5 sec while casting",
        weights = { mp5Casting = 1, mp5 = 0.01 },
        percent = {},
        dps = {},
    },
    bear = {
        name = "Bear", unit = "health", hit = "meleeHit",
        weights = { health = 1, armor = 0.15, ap = 0.2, feralAp = 0.2, defense = 8 },
        percent = { dodge = { "level", 60 }, meleeHit = { "level", 15 } },
        dps = {},
    },
}

Worth.CLASS_ROLES = {
    WARRIOR = { "arms", "fury", "tank" }, ROGUE = { "combat", "assassination", "subtlety" }, HUNTER = { "ranged", "melee", "weave" },
    MAGE = { "frost", "fire", "arcane" }, WARLOCK = { "affliction", "demonology", "destruction" },
    PRIEST = { "healer", "shadow", "smite", "regen" },
    SHAMAN = { "melee", "caster", "healer", "regen" }, PALADIN = { "healer", "tank", "melee", "regen" },
    DRUID = { "healer", "caster", "cat", "bear", "regen" },
}

-- the role a spec's name points at ("Enhancement" -> melee); nil: the class's first
local SPEC_ROLES = {
    enhancement = "melee", retribution = "melee", arms = "arms", fury = "fury", combat = "combat",
    assassination = "assassination", subtlety = "subtlety",
    restoration = "healer", holy = "healer", discipline = "healer",
    elemental = "caster", balance = "caster", shadow = "shadow", ["shadow magic"] = "shadow",
    affliction = "affliction", demonology = "demonology", destruction = "destruction",
    arcane = "arcane", fire = "fire", frost = "frost",
    protection = "tank", ["feral combat"] = "cat", feral = "cat",
}

-- A SPEC'S WAY OF PLAYING (the user, 2026-12-23: "warlocks should have a per spec model i guess, same with
-- mages, rogues etc"; his picks: a rotation per spec, with the talents you really have; all classes). A
-- style is a role of its own - its own tab, target, wishes - that is worked out by a model there is
-- already (`base`), with only the spells the spec plays:
--   schools  { [school] = true }: nothing but spells of these schools
--   never    { [name] = true }: these are another spec's (by name, and by the spellbook's own tab: notLines)
--   notLines { [the spellbook tab's name, small letters] = true }
--   always   { [name] = true }: its own all the same, whatever tab of the spellbook it stands on
--   noDualWield  a two-hander's spec: no second weapon
--   note     what the number leaves out
-- The talents are the ones you have: the tab of your own spec is the true one, the others say what that
-- way of playing would do with them.
Worth.STYLES = {
    affliction = { base = "caster", name = "Affliction", short = "Affl", schools = { shadow = true } },
    demonology = { base = "caster", name = "Demonology", short = "Demo" },
    -- (the Banes are every warlock's: Bane of Doom is in 86% of the top Destruction kills of Forever's
    -- logs and 7% of their damage, Bane of Agony in 58% - read 2026-12-27; his pick: "Destruction Banes fix")
    destruction = { base = "caster", name = "Destruction", short = "Destro", notLines = { affliction = true },
        always = { ["Bane of Agony"] = true, ["Bane of Doom"] = true, ["Curse of Agony"] = true, ["Curse of Doom"] = true },
        never = { ["Corruption"] = true,
            ["Siphon Life"] = true, ["Drain Life"] = true, ["Drain Soul"] = true, ["Wrack"] = true, ["Death Coil"] = true } },
    frost = { base = "caster", name = "Frost", short = "Frost", schools = { frost = true } },
    fire = { base = "caster", name = "Fire", short = "Fire", schools = { fire = true } },
    arcane = { base = "caster", name = "Arcane", short = "Arcane", schools = { arcane = true } },
    shadow = { base = "caster", name = "Shadow", short = "Shadow", schools = { shadow = true } },
    smite = { base = "caster", name = "Holy damage", short = "Smite", schools = { holy = true } },
    combat = { base = "melee", name = "Combat", short = "Combat",
        never = { ["Backstab"] = true, ["Hemorrhage"] = true, ["Mutilate"] = true, ["Ambush"] = true } },
    assassination = { base = "melee", name = "Assassination", short = "Assn",
        never = { ["Sinister Strike"] = true, ["Hemorrhage"] = true }, note = "Backstab takes a dagger in the main hand, behind the enemy" },
    subtlety = { base = "melee", name = "Subtlety", short = "Sub",
        never = { ["Sinister Strike"] = true, ["Backstab"] = true, ["Mutilate"] = true } },
    arms = { base = "melee", name = "Arms", short = "Arms", never = { ["Bloodthirst"] = true }, noDualWield = true },
    fury = { base = "melee", name = "Fury", short = "Fury", never = { ["Mortal Strike"] = true } },
}
for key, style in pairs(Worth.STYLES) do
    local base = Worth.ROLES[style.base]
    Worth.ROLES[key] = { name = style.name, unit = base.unit, hit = base.hit, atLeast = base.atLeast, weights = base.weights,
        percent = base.percent, dps = base.dps, base = style.base }
end

-- the role whose model works a role out: a style's base, any other role itself
function Worth.BaseOf(key)
    local style = Worth.STYLES[key or ""]
    return style and style.base or key
end

-- May a style use a spell? spell = { name, line (the spellbook tab's name) }, school = the ability's.
-- Second: why not. A role that is no style uses everything.
function Worth.StyleAllows(key, spell, school)
    local style = Worth.STYLES[key or ""]
    if not style or type(spell) ~= "table" then
        return true
    end
    if style.schools and not style.schools[school or ""] then
        return false, "not a spell of " .. style.name .. "'s school"
    end
    if style.never and style.never[spell.name or ""] then
        return false, "another spec's: not " .. style.name .. "'s"
    end
    local line = type(spell.line) == "string" and string.lower(spell.line) or nil
    if style.notLines and line and style.notLines[line] and not (style.always and style.always[spell.name or ""]) then
        return false, "another spec's: not " .. style.name .. "'s"
    end
    return true
end

-- A role a class could use and is not shown one by default: yours to add (Loadout.SetRoleAdded). Mana
-- regen is a set of its own for a class that heals; for the others with mana it is there for who wants it
-- (the user, 2026-12-23: "it's showing a mana regen set for my hunter but that probably isn't worth
-- showing. maybe if the user wanted to create a set/parameters that maximize mana recovery but not as a
-- default option for hunters").
Worth.OPTIONAL_ROLES = { HUNTER = { "regen" }, MAGE = { "regen" }, WARLOCK = { "regen" } }

-- a class's roles; `added` = { [role key] = true }: the optional ones you added, after its own
function Worth.RolesOf(class, added)
    local own = Worth.CLASS_ROLES[class or ""] or { "melee", "caster", "healer", "tank" }
    local optional = Worth.OPTIONAL_ROLES[class or ""]
    if not optional or type(added) ~= "table" then
        return own
    end
    local roles = {}
    for _, key in ipairs(own) do
        roles[#roles + 1] = key
    end
    for _, key in ipairs(optional) do
        if added[key] == true then
            roles[#roles + 1] = key
        end
    end
    return roles
end

function Worth.RoleOfSpec(class, specName)
    local wanted = type(specName) == "string" and SPEC_ROLES[string.lower(specName)] or nil
    local roles = Worth.RolesOf(class)
    for _, key in ipairs(roles) do
        if key == wanted then
            return key
        end
    end
    return roles[1]
end

-- The role with your own weights laid over the starting ones: overrides = { [output] = number }.
function Worth.Role(key, overrides)
    local base = Worth.ROLES[key]
    if not base then
        return nil
    end
    local role = { key = key, name = base.name, unit = base.unit, hit = base.hit, atLeast = base.atLeast, weights = {}, percent = {},
        dps = base.dps }
    for output, weight in pairs(base.weights) do
        role.weights[output] = weight
    end
    for output, rule in pairs(base.percent) do
        role.percent[output] = { rule[1], rule[2] }
    end
    for output, weight in pairs(type(overrides) == "table" and overrides or {}) do
        if type(weight) == "number" then
            if role.percent[output] then
                role.percent[output][2] = weight
            else
                role.weights[output] = weight
            end
        end
    end
    return role
end

-- The role as the model weighs it (Model.Weights): every output a point of which moves the role's own
-- number, in that number's unit ("DPS", "HPS"). Your own weights ('/ll weight') are for the roles the
-- model does not speak for: here a point is worth what the model says.
function Worth.ModelRole(role, modelled)
    local out = { key = role.key, name = role.name, unit = modelled.unit, hit = role.hit, atLeast = role.atLeast, weights = {},
        percent = {}, dps = {}, modelled = true }
    for output, weight in pairs(modelled.weights) do
        out.weights[output] = weight
    end
    return out
end

-- A tank's role as the attack table weighs it (Model.TankWeights): health, armor, dodge, parry, block,
-- block value and defense are worth what a point adds to your effective health where you stand - no
-- rule of thumb beside it. What the role counts besides (attack power, hit, the weapon: threat) was said
-- in health, so it is said in what a point of health is worth now. A weight of your own ('/ll weight')
-- stands, said the same way.
function Worth.TankRole(role, weighed, overrides)
    local out = { key = role.key, name = role.name, unit = "effective health", hit = role.hit, atLeast = role.atLeast, weights = {},
        percent = {}, dps = {}, table = true }
    local each = weighed.weights.health or 1
    for output, weight in pairs(role.weights) do
        out.weights[output] = weight * each
    end
    for output, rule in pairs(role.percent) do
        out.percent[output] = { rule[1], rule[2] * each }
    end
    for hand, weight in pairs(role.dps) do
        out.dps[hand] = weight * each
    end
    for output, weight in pairs(weighed.weights) do
        if not (type(overrides) == "table" and type(overrides[output]) == "number") then
            out.weights[output], out.percent[output] = weight, nil
        end
    end
    return out
end

-- what 1% is worth, by the way the role weighs it
local function percentUnit(how, context)
    local rates = context.rates or {}
    local level = type(rates.level) == "number" and rates.level or 60
    if how == "melee" or how == "ranged" then
        local dps = rates[how == "melee" and "swingDps" or "rangedDps"]
        if type(dps) ~= "number" or dps <= 0 then
            dps = level * 2.5 -- nothing in hand to measure: about what a character of that level swings
        end
        return dps * powerPerDamage() / 100
    end
    return level / 60
end
Worth.PercentUnit = percentUnit

local LABELS = {
    health = "health", mana = "mana", ap = "attack power", rap = "ranged attack power", feralAp = "attack power in forms",
    spellDamage = "spell damage", healing = "healing", meleeCrit = "% crit", rangedCrit = "% ranged crit",
    spellCrit = "% spell crit", meleeHit = "% hit", rangedHit = "% ranged hit", spellHit = "% spell hit",
    meleeHaste = "% haste", rangedHaste = "% ranged haste", spellHaste = "% spell haste",
    dodge = "% dodge", parry = "% parry", block = "% block", armor = "armor", defense = "defense",
    blockValue = "block value",
    mp5 = "mana per 5 sec", mp5Casting = "mana per 5 sec while casting", dps = "weapon damage per second",
    spellPen = "spell penetration", expertise = "% fewer dodges", procDps = "damage a second by the enchant (estimate)",
    holyDamage = "holy damage", fireDamage = "fire damage", natureDamage = "nature damage", frostDamage = "frost damage",
    shadowDamage = "shadow damage", arcaneDamage = "arcane damage", tapMana = "mana a Life Tap",
    ammoDps = "damage per second on every shot", quiverHaste = "% faster shots", energy = "energy a second (estimate)",
    spells = "effect on spells it names", procs = "chance on hit",
}
Worth.LABELS = LABELS

-- The piece's worth for the role, and what it is made of: { { output, label, amount, worth }, ... },
-- the biggest part first. context = { rates = the character's, hand = "main" | "off" | "ranged" | nil }.
function Worth.Score(out, role, context)
    context = context or {}
    local total, parts = 0, {}
    local function count(output, amount, each)
        local worth = amount * each
        if worth ~= 0 then
            total = total + worth
            parts[#parts + 1] = { output = output, label = LABELS[output] or output, amount = amount, worth = worth }
        end
    end
    for output, weight in pairs(role.weights) do
        count(output, out[output] or 0, weight)
    end
    for output, rule in pairs(role.percent) do
        count(output, out[output] or 0, percentUnit(rule[1], context) * rule[2])
    end
    local hand = context.hand and role.dps[context.hand]
    if hand then
        count("dps", out.dps or 0, hand)
    end
    -- by the model: what the weapon itself adds in that hand - its damage and its speed (a strike off a
    -- slow weapon lands more)
    -- by the model: what the piece does to spells it names (a totem)
    if role.modelled and type(context.mods) == "function" and type(out.spellMods) == "table" then
        local worth = context.mods(out.spellMods)
        if type(worth) == "number" and worth ~= 0 then
            total = total + worth
            parts[#parts + 1] = { output = "spells", label = LABELS.spells, amount = #out.spellMods, worth = worth }
        end
    end
    -- by the model: what the piece's chance on hit lands (a weapon's by the hand it would be in)
    if role.modelled and type(context.procs) == "function" and type(out.procs) == "table" then
        local worth = context.procs(out.procs, context.hand)
        if type(worth) == "number" and worth ~= 0 then
            total = total + worth
            parts[#parts + 1] = { output = "procs", label = LABELS.procs, amount = #out.procs, worth = worth }
        end
    end
    if role.modelled and context.hand and type(context.weapon) == "function" and (out.dps or 0) > 0 then
        local worth = context.weapon(context.hand, out.dps, type(context.piece) == "table" and context.piece.speed or nil)
        if worth ~= 0 then
            total = total + worth
            parts[#parts + 1] = { output = "dps", label = LABELS.dps, amount = out.dps, worth = worth }
        end
    end
    table.sort(parts, function(a, b)
        if math.abs(a.worth) ~= math.abs(b.worth) then
            return math.abs(a.worth) > math.abs(b.worth)
        end
        return a.output < b.output
    end)
    return total, parts
end
