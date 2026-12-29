-- Loadout Lab Forever: your pet - a hunter's beast, a warlock's demon - in the number.
--
-- (The user, 2026-12-23: "pets and demons absolutely need to be modeled"; "pets get stats from their
-- owner".) While a pet is out, its own sheet is read - what a swing of it does, how fast it swings, its
-- attack power - and its own spellbook: Claw, Bite, Firebolt, Lash of Pain, with what their words say.
-- That is kept with the character, so the number holds while the pet is away (mounted, dismissed).
--
-- A pet takes stats from you. How much is LEARNED: every look notes your stat and the pet's, and once
-- the two have been seen to move together (you changed a piece with the pet out) the share is the one
-- the game showed. Until then a starting rule stands, the open-source WoWSims Forever engine's (counted
-- on Forever's logs and pet sheets, 2026-12): a hunter's pet takes a tenth of your HIGHER attack power
-- (melee or ranged) as attack power; a demon 17% of your spell damage as attack power and a tenth of
-- it on a cast of its own (that tenth read on one demon only).
-- '/ll model' says which is in use.
--
-- The model (Model.PetDps) takes the pet as it was read and adds what your gear adds through that share:
-- so a point of your attack power or spell damage is worth what it does for you AND for the pet.
local _, ns = ...

local Pet = {}
ns.Pet = Pet
Pet.stats = { reads = 0, samples = 0 }

Pet.FOCUS_PER_SECOND = 6 -- a beast's focus: 24 every four seconds (Classic's; an assumption for Forever)
Pet.CRIT = 5             -- a pet's chance to crit (the client tells none)
Pet.GCD = 1.5            -- between two instants of a pet's
Pet.SAMPLES = 12         -- looks kept for a pet
Pet.APART = 5            -- of your stat: a look is kept when it is this far from every one kept
Pet.SPREAD = 20          -- of your stat: the looks must span this much before a share is taken from them
Pet.MOST = 2             -- no share above this is believed

-- the stat of yours a pet feeds on, and the starting shares
Pet.START = {
    HUNTER = { owner = "power", ap = 0.10, spell = 0, from = "WoWSims Forever's rule" },
    WARLOCK = { owner = "spell", ap = 0.17, spell = 0.10, from = "WoWSims Forever's rule" },
}
local OTHER = { owner = "ap", ap = 0, spell = 0, from = "no rule known" }

local function startOf(class)
    return Pet.START[class or ""] or OTHER
end

-- your stat a pet feeds on, out of the model's state: "power" (the higher of your melee and ranged
-- attack power), "rap", "ap", or "spell" (the most of your schools)
function Pet.OwnerOf(state, key)
    if type(state) ~= "table" then
        return 0
    end
    if key == "spell" then
        local most = 0
        for _, amount in pairs(type(state.spellPower) == "table" and state.spellPower or {}) do
            if type(amount) == "number" and amount > most then
                most = amount
            end
        end
        return most
    end
    if key == "power" then
        return math.max(type(state.ap) == "number" and state.ap or 0, type(state.rap) == "number" and state.rap or 0)
    end
    return type(state[key]) == "number" and state[key] or 0
end

------------------------------------------------------------------------
-- Reading the pet
------------------------------------------------------------------------
-- The pet as the game shows it now: { name, family, level, low, high, speed, ap, spells = { ... } } - nil
-- with no pet out, or where the client keeps its numbers to itself (a fight in an instance).
function Pet.Read()
    if ns.First(_G.UnitExists, "pet") ~= true then
        return nil
    end
    local damage = ns.Readable(_G.UnitDamage, "pet")
    local speed = ns.Number(_G.UnitAttackSpeed, "pet")
    if not damage or type(damage[1]) ~= "number" or type(damage[2]) ~= "number" or damage[2] <= 0 or not speed or speed <= 0 then
        return nil
    end
    Pet.stats.reads = Pet.stats.reads + 1
    local power = ns.Readable(_G.UnitAttackPower, "pet")
    local ap = 0
    for index = 1, 3 do
        ap = ap + (power and type(power[index]) == "number" and power[index] or 0)
    end
    local pet = {
        name = ns.ReadableString(ns.First(_G.UnitName, "pet")), family = ns.ReadableString(ns.First(_G.UnitCreatureFamily, "pet")),
        level = ns.Number(_G.UnitLevel, "pet"), low = damage[1], high = damage[2], speed = speed, ap = ap, spells = {},
    }
    -- its own spellbook
    local book = type(C_SpellBook) == "table" and C_SpellBook or nil
    local count = book and ns.Number(book.HasPetSpells) or 0
    local bank = type(Enum) == "table" and type(Enum.SpellBookSpellBank) == "table" and Enum.SpellBookSpellBank.Pet or 1
    for slot = 1, math.min(count, 40) do
        local item = ns.First(book.GetSpellBookItemInfo, slot, bank)
        if type(item) == "table" and not ns.AnySecret(item.spellID, item.name, item.isPassive)
            and type(item.spellID) == "number" and type(item.name) == "string" and not item.isPassive then
            local spell = ns.Spells and ns.Spells.ReadOne(item.spellID, item.name) or nil
            local parsed = spell and spell.parsed
            if parsed and (parsed.damage or parsed.weapon) then
                local dealt = parsed.damage or { flat = 0, over = 0 }
                pet.spells[#pet.spells + 1] = {
                    id = spell.id, name = spell.name, flat = (dealt.flat or 0) + (parsed.weaponPlus or 0), over = dealt.over or 0,
                    duration = dealt.duration, school = (not parsed.weapon and dealt.school) or "physical", weapon = parsed.weapon,
                    cast = spell.cast or 0, cooldown = spell.cooldown or 0, cost = spell.cost or 0, power = spell.power,
                }
            end
        end
    end
    return pet
end

-- which pet a look is of: its family where the game names one (a demon's kind, a beast's), else its name
local function keyOf(pet)
    return tostring(pet.family or pet.name or "pet")
end

-- A look: your stat and the pet's, side by side - kept when your stat is not one already seen.
local function note(pet, owner)
    if type(ns.cdb) ~= "table" or type(owner) ~= "number" then
        return
    end
    ns.cdb.petLooks = type(ns.cdb.petLooks) == "table" and ns.cdb.petLooks or {}
    local key = keyOf(pet)
    local looks = type(ns.cdb.petLooks[key]) == "table" and ns.cdb.petLooks[key] or {}
    ns.cdb.petLooks[key] = looks
    for _, look in ipairs(looks) do
        if look.level ~= pet.level then
            ns.cdb.petLooks[key] = {} -- the pet grew: what was seen of it is of another pet
            looks = ns.cdb.petLooks[key]
            break
        end
    end
    for _, look in ipairs(looks) do
        if math.abs(look.owner - owner) < Pet.APART then
            return
        end
    end
    local cast = 0
    for _, spell in ipairs(pet.spells) do
        if spell.school ~= "physical" then
            cast = math.max(cast, spell.flat + spell.over)
        end
    end
    if #looks >= Pet.SAMPLES then
        table.remove(looks, 1)
    end
    looks[#looks + 1] = { owner = owner, ap = pet.ap, cast = cast, level = pet.level }
    Pet.stats.samples = Pet.stats.samples + 1
end

-- the slope of the pet's number over your stat, by least squares; nil where the looks do not span enough
local function slope(looks, field)
    local low, high = math.huge, -math.huge
    for _, look in ipairs(looks) do
        low, high = math.min(low, look.owner), math.max(high, look.owner)
    end
    if #looks < 2 or high - low < Pet.SPREAD then
        return nil
    end
    local n, sx, sy, sxx, sxy = #looks, 0, 0, 0, 0
    for _, look in ipairs(looks) do
        local x, y = look.owner, look[field] or 0
        sx, sy, sxx, sxy = sx + x, sy + y, sxx + x * x, sxy + x * y
    end
    local under = n * sxx - sx * sx
    if under <= 0 then
        return nil
    end
    return math.max(0, math.min(Pet.MOST, (n * sxy - sx * sy) / under))
end

-- What a pet takes of your stat: { owner (which stat), ap, spell (shares), from (words), looks }.
function Pet.Shares(pet, class)
    local start = startOf(class)
    local shares = { owner = start.owner, ap = start.ap, spell = start.spell, from = start.from, looks = 0 }
    local looks = type(ns.cdb) == "table" and type(ns.cdb.petLooks) == "table" and pet and ns.cdb.petLooks[keyOf(pet)] or nil
    if type(looks) == "table" then
        shares.looks = #looks
        local ap, cast = slope(looks, "ap"), slope(looks, "cast")
        if ap then
            shares.ap, shares.spell = ap, cast or 0
            shares.from = "measured in the game, over " .. #looks .. " looks"
            shares.learned = true
        end
    end
    return shares
end

------------------------------------------------------------------------
-- For the model
------------------------------------------------------------------------
-- The pet for the model's state (state.pet), or nil: the one that is out, else the one last seen.
--   state  the model's state as you stand (your stat is read from it, for the look and as the mark the
--          pet's numbers were read at)
function Pet.State(state, class)
    if ns.Spells and ns.Spells.Off()["Pet"] then
        return nil, "you switched it off"
    end
    local start = startOf(class)
    local owner = Pet.OwnerOf(state, start.owner)
    local pet = Pet.Read()
    local seen = true
    if pet then
        pet.ownerAt = owner
        note(pet, owner)
        if type(ns.cdb) == "table" then
            ns.cdb.pet = pet
        end
    else
        pet, seen = type(ns.cdb) == "table" and type(ns.cdb.pet) == "table" and ns.cdb.pet or nil, false
    end
    if not pet or type(pet.low) ~= "number" or type(pet.speed) ~= "number" then
        return nil, "no pet seen yet: call it once with the window open"
    end
    local shares = Pet.Shares(pet, class)
    return {
        name = pet.name, family = pet.family, low = pet.low, high = pet.high, speed = pet.speed, ap = pet.ap, crit = Pet.CRIT,
        spells = type(pet.spells) == "table" and pet.spells or {}, ownerKey = shares.owner,
        ownerAt = type(pet.ownerAt) == "number" and pet.ownerAt or owner, shares = shares, out = seen,
    }
end

-- for the saved report: the pet as it was read, the looks, the shares in use
function Pet.Report(class)
    local pet = type(ns.cdb) == "table" and ns.cdb.pet or nil
    if type(pet) ~= "table" then
        return nil
    end
    local looks = type(ns.cdb.petLooks) == "table" and ns.cdb.petLooks[keyOf(pet)] or nil
    return { pet = pet, looks = looks, shares = Pet.Shares(pet, class), stats = Pet.stats }
end

-- the pet came, went or changed: the set is worked out again
ns:On("UNIT_PET", function(_, unit)
    if ns.IsSecret(unit) or unit ~= "player" or ns.inCombat then
        return
    end
    ns:Fire("GEAR_CHANGED")
end)
