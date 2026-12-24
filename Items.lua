-- Items: one piece of gear, read into plain numbers.
--
--   * its stat table: C_Item.GetItemStats of its link (so that a random suffix counts);
--   * its own green lines, where the stat table has no entry ("Equip: Improves your chance to get a
--     critical strike with spells by 1%", "Equip: +30 Attack Power");
--   * its enchant: the enchant's line on the tooltip ("+7 Strength", "Agility +15");
--   * a weapon's speed and damage a second, its armor;
--   * what stops you wearing it: a red line ("Requires Level 50", "Plate");
--   * a bonus that counts only in one kind of place ("Strength increased by 6 in Mountainous areas",
--     "... This effect is doubled in Snowy areas"): kept apart as piece.boosts, counted only where the
--     place counts (Place.lua);
--   * what is NOT counted: a "Use:" or "Chance on hit:" line, an "Equip:" line nothing here reads -
--     piece.uncounted says so, and the window says so on the row.
--
-- The reading of the stat table, the lines and the enchant is AKForeverTooltip's (its Stats.Read,
-- Stats.ReadLines, Stats.ReadEnchant), copied so this addon stands alone.
local _, ns = ...

local Items = {}
ns.Items = Items
Items.otherKeys = {}  -- stat table entries nothing here converts: [key] = a value seen
Items.stats = { read = 0, noInfo = 0, noStats = 0, noLines = 0, enchants = 0 }

local STAT_WORDS, STAT_ORDER = ns.Talents.STAT_WORDS, ns.Talents.STAT_ORDER

local PRIMARY = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi",
}
local RATING_KEYS = {
    ITEM_MOD_CRIT_RATING_SHORT = { "meleeCrit", "rangedCrit", "spellCrit" },
    ITEM_MOD_CRIT_MELEE_RATING_SHORT = { "meleeCrit" },
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = { "rangedCrit" },
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = { "spellCrit" },
    ITEM_MOD_HIT_RATING_SHORT = { "meleeHit", "rangedHit", "spellHit" },
    ITEM_MOD_EXPERTISE_RATING_SHORT = { "expertise" },
    ITEM_MOD_HIT_MELEE_RATING_SHORT = { "meleeHit" },
    ITEM_MOD_HIT_RANGED_RATING_SHORT = { "rangedHit" },
    ITEM_MOD_HIT_SPELL_RATING_SHORT = { "spellHit" },
    ITEM_MOD_HASTE_RATING_SHORT = { "meleeHaste", "rangedHaste", "spellHaste" },
    ITEM_MOD_HASTE_MELEE_RATING_SHORT = { "meleeHaste" },
    ITEM_MOD_HASTE_RANGED_RATING_SHORT = { "rangedHaste" },
    ITEM_MOD_HASTE_SPELL_RATING_SHORT = { "spellHaste" },
    ITEM_MOD_DODGE_RATING_SHORT = { "dodge" },
    ITEM_MOD_PARRY_RATING_SHORT = { "parry" },
    ITEM_MOD_BLOCK_RATING_SHORT = { "block" },
}
local FLAT = {
    ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feralAp",
    ITEM_MOD_SPELL_POWER_SHORT = "spellPower", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spellDamage",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "healing",
    ITEM_MOD_HEALTH_SHORT = "health", ITEM_MOD_MANA_SHORT = "mana",
    RESISTANCE0_NAME = "armor", ITEM_MOD_EXTRA_ARMOR_SHORT = "armor",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
    ITEM_MOD_SPELL_PENETRATION_SHORT = "spellPen",
    ITEM_MOD_BLOCK_VALUE_SHORT = "blockValue",
}
-- Damage of one school alone ("Increases damage done by Shadow spells and effects by up to 13"): a field
-- of its own a school, "<school>Damage" - never damage of every school, and never nothing (the user,
-- 2026-12-19: "on my warlock seeing 7 damage 20 healing boots out perform 13 shadow damage boots" - the
-- stat table names it ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT, which nothing here converted).
local SCHOOLS = { "holy", "fire", "nature", "frost", "shadow", "arcane" }
local SCHOOL_FIELD = {}
for _, school in ipairs(SCHOOLS) do
    SCHOOL_FIELD[school] = school .. "Damage"
    FLAT["ITEM_MOD_" .. string.upper(school) .. "_DAMAGE_DONE_SHORT"] = SCHOOL_FIELD[school]
end
Items.SCHOOL_FIELD = SCHOOL_FIELD
local RESIST = {
    RESISTANCE1_NAME = "holy", RESISTANCE2_NAME = "fire", RESISTANCE3_NAME = "nature",
    RESISTANCE4_NAME = "frost", RESISTANCE5_NAME = "shadow", RESISTANCE6_NAME = "arcane",
}

-- A green line's sentence, in lower case -> the field it feeds. Per cents first, then the flat ones (the
-- stat table usually has those; the words count only where it has not). Classic's wording: a plain
-- critical strike or hit is the weapon's kind, "with spells" the caster's.
local PERCENT_TEXTS = {
    { "critical strike with spells by ([%d%.]+)%%", "spellCrit" },
    { "critical strike by ([%d%.]+)%%", "physCrit" },
    { "chance to hit with spells by ([%d%.]+)%%", "spellHit" },
    { "chance to hit by ([%d%.]+)%%", "physHit" },
    { "chance to be dodged or parried by ([%d%.]+)%%", "expertise" }, -- Expertise, as Forever words it
    { "chance to dodge an attack by ([%d%.]+)%%", "dodge" },
    { "chance to parry an attack by ([%d%.]+)%%", "parry" },
    { "chance to block attacks with a shield by ([%d%.]+)%%", "block" },
}
local FLAT_TEXTS = {
    { "([%d%.]+) mana per 5 sec", "mp5" },
    { "([%d%.]+) mana every 5 sec", "mp5" },
    { "%+([%d%.]+) weapon damage", "weaponDamage" },
    { "weapon damage by ([%d%.]+)", "weaponDamage" },
    { "%+([%d%.]+) ranged attack power", "rap" },
    { "%+([%d%.]+) attack power in ", "feralAp" }, -- "... in Cat, Bear, and Dire Bear forms only"
    { "%+([%d%.]+) attack power", "ap" },
    { "damage and healing done by magical spells and effects by up to ([%d%.]+)", "spellPower" },
    { "healing done by spells and effects by up to ([%d%.]+)", "healing" },
    { "increased defense %+([%d%.]+)", "defense" },
    { "block value of your shield by ([%d%.]+)", "blockValue" },
}

-- the words that make a bonus one of a place (the game's wording: "in Snowy areas", "in Strongholds
-- and Cities")
local function namesPlace(sentence)
    return string.find(sentence, " areas", 1, true) ~= nil or string.find(sentence, "strongholds and cities", 1, true) ~= nil
end

-- A bonus that holds only against one kind of monster ("+81 Attack Power when fighting Undead",
-- "Increases damage done to Undead and Demons by magical spells and effects by up to 85"): never part
-- of what the piece always gives (the user, 2026-12-13: "it is suggesting seal of the dawn, which only
-- holds against undead - this is being suggested as a general set"). Kept apart as piece.versus and
-- counted only when the set is asked for against that kind.
Items.KINDS = {
    { key = "undead", word = "undead", name = "Undead" },
    { key = "demon", word = "demons?", name = "Demons" },
    { key = "beast", word = "beasts?", name = "Beasts" },
    { key = "dragonkin", word = "dragonkin", name = "Dragonkin" },
    { key = "elemental", word = "elementals?", name = "Elementals" },
    { key = "giant", word = "giants?", name = "Giants" },
    { key = "humanoid", word = "humanoids?", name = "Humanoids" },
    { key = "mechanical", word = "mechanicals?", name = "Mechanicals" },
}
local VERSUS_WORDS = { " when fighting ", " against ", " versus ", " done to ", " damage to " }

-- the kinds of monster a sentence is about: { undead = true, demon = true } - nil when it names none
local function versusOf(sentence)
    local from
    for _, words in ipairs(VERSUS_WORDS) do
        local at = string.find(sentence, words, 1, true)
        if at and (not from or at < from) then
            from = at
        end
    end
    if not from then
        return nil
    end
    local rest, kinds = string.sub(sentence, from), nil
    for _, kind in ipairs(Items.KINDS) do
        if string.find(rest, "%f[%a]" .. kind.word .. "%f[%A]") then
            kinds = kinds or {}
            kinds[kind.key] = true
        end
    end
    return kinds
end

------------------------------------------------------------------------
-- The stat table
------------------------------------------------------------------------

-- The stat table, sorted into what converts: { flat = { str, agi, ..., ap, armor, dps }, rating =
-- { kind = points }, resist = { fire = n } }.
function Items.ReadStats(raw)
    local item = { flat = {}, rating = {}, resist = {} }
    if ns.IsSecret(raw) or type(raw) ~= "table" then
        return item
    end
    for key, value in pairs(raw) do
        if type(key) == "string" and not ns.IsSecret(value) and type(value) == "number" and value ~= 0 then
            if PRIMARY[key] then
                item.flat[PRIMARY[key]] = (item.flat[PRIMARY[key]] or 0) + value
            elseif FLAT[key] then
                item.flat[FLAT[key]] = (item.flat[FLAT[key]] or 0) + value
            elseif RESIST[key] then
                item.resist[RESIST[key]] = (item.resist[RESIST[key]] or 0) + value
            elseif RATING_KEYS[key] then
                for _, kind in ipairs(RATING_KEYS[key]) do
                    item.rating[kind] = (item.rating[kind] or 0) + value
                end
            else
                Items.otherKeys[key] = value
            end
        end
    end
    return item
end

------------------------------------------------------------------------
-- The enchant
------------------------------------------------------------------------
local ENCHANT_LINE = 15 -- Enum.TooltipDataLineType.ItemEnchantmentPermanent
local ALL_STATS = { ["all stats"] = true, ["stats"] = true, ["all attributes"] = true }
local ENCHANT_FLAT = {
    ["attack power"] = "ap", ["ranged attack power"] = "rap",
    ["spell power"] = "spellPower", ["spell damage"] = "spellDamage", ["healing"] = "healing", ["healing spells"] = "healing",
    ["damage spells"] = "spellDamage", -- "Healing Spells +16, Damage Spells +6", as Forever words a healing enchant
    ["weapon damage"] = "weaponDamage", ["damage"] = "weaponDamage",
    ["armor"] = "armor", ["health"] = "health", ["mana"] = "mana", ["defense"] = "defense",
}
-- "Shadow Damage +20", "Frost Spell Damage +15"
for school, field in pairs(SCHOOL_FIELD) do
    ENCHANT_FLAT[school .. " damage"], ENCHANT_FLAT[school .. " spell damage"] = field, field
end
local ENCHANT_PERCENT = {
    ["hit"] = { "physHit" }, ["chance to hit"] = { "physHit" }, ["spell hit"] = { "spellHit" },
    ["critical strike"] = { "physCrit" }, ["critical strike chance"] = { "physCrit" }, ["crit"] = { "physCrit" },
    ["spell critical strike"] = { "spellCrit" }, ["spell crit"] = { "spellCrit" }, ["dodge"] = { "dodge" },
    ["haste"] = { "physHaste", "spellHaste" }, ["spell haste"] = { "spellHaste" },
    ["attack speed"] = { "physHaste" }, ["casting speed"] = { "spellHaste" },
}
local ENCHANT_RATING = {
    ["critical strike rating"] = "ITEM_MOD_CRIT_RATING_SHORT", ["crit rating"] = "ITEM_MOD_CRIT_RATING_SHORT",
    ["spell critical strike rating"] = "ITEM_MOD_CRIT_SPELL_RATING_SHORT", ["spell crit rating"] = "ITEM_MOD_CRIT_SPELL_RATING_SHORT",
    ["hit rating"] = "ITEM_MOD_HIT_RATING_SHORT", ["spell hit rating"] = "ITEM_MOD_HIT_SPELL_RATING_SHORT",
    ["haste rating"] = "ITEM_MOD_HASTE_RATING_SHORT", ["spell haste rating"] = "ITEM_MOD_HASTE_SPELL_RATING_SHORT",
    ["dodge rating"] = "ITEM_MOD_DODGE_RATING_SHORT",
}

-- Words that add numbers ("+7 Strength", "Agility +15", "+4 All Stats", "+24 Attack Power/+10
-- Stamina/+1% Hit") -> { flat = {}, rating = {}, percent = {} } and the parts nothing here converts.
-- Nil when no part of it was read.
function Items.ReadAdds(text)
    if ns.IsSecret(text) or type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    lower = string.gsub(lower, "|c%x%x%x%x%x%x%x%x", "")
    lower = string.gsub(lower, "|r", "")
    lower = string.gsub(lower, "^%s*enchanted:%s*", "")
    lower = string.gsub(lower, "/%s*5 sec", " per 5 sec")
    lower = string.gsub(lower, "spell damage and healing", "spell power")
    lower = string.gsub(lower, "healing and spell damage", "spell power")
    lower = string.gsub(lower, " and ", "/")
    lower = string.gsub(lower, "[,&]", "/")
    local adds, unread, any = { flat = {}, rating = {}, percent = {} }, {}, false
    local function add(field, amount)
        adds.flat[field] = (adds.flat[field] or 0) + amount
        any = true
    end
    for part in string.gmatch(lower, "[^/]+") do
        part = string.gsub(part, "^%s+", "")
        part = string.gsub(part, "[%s%.]+$", "")
        part = string.match(part, "%((%+[%d%.]+%s+[%a ]+)%)$") or part -- "scope (+7 damage)"
        local amount, sign, name
        if string.find(part, "mana", 1, true) and string.find(part, "5 sec", 1, true) then
            amount = tonumber((string.match(part, "([%d%.]+)%s*mana"))) or tonumber((string.match(part, "regen%a*%s*%+?([%d%.]+)")))
            name = "mp5"
        else
            amount, sign, name = string.match(part, "^%+?([%d%.]+)(%%?)%s+(.+)$")
            if not amount then
                name, amount, sign = string.match(part, "^(.-)%s*%+([%d%.]+)(%%?)$")
            end
            amount = tonumber(amount)
            name = name and string.gsub(name, "^to ", "") or nil
        end
        if not amount or not name then
            unread[#unread + 1] = part
        elseif name == "mp5" then
            add("mp5", amount)
        elseif sign == "%" then
            if ENCHANT_PERCENT[name] then
                for _, kind in ipairs(ENCHANT_PERCENT[name]) do
                    adds.percent[kind] = (adds.percent[kind] or 0) + amount
                end
                any = true
            else
                unread[#unread + 1] = part
            end
        elseif STAT_WORDS[name] then
            add(STAT_WORDS[name], amount)
        elseif ALL_STATS[name] then
            for _, stat in ipairs(STAT_ORDER) do
                add(stat, amount)
            end
        elseif ENCHANT_FLAT[name] then
            add(ENCHANT_FLAT[name], amount)
        elseif ENCHANT_RATING[name] then
            for _, kind in ipairs(RATING_KEYS[ENCHANT_RATING[name]]) do
                adds.rating[kind] = (adds.rating[kind] or 0) + amount
            end
            any = true
        else
            unread[#unread + 1] = part
        end
    end
    return any and adds or nil, unread
end

------------------------------------------------------------------------
-- The lines
------------------------------------------------------------------------
local function textOf(value)
    return not ns.IsSecret(value) and type(value) == "string" and value ~= "" and value or nil
end

-- red: what the game paints a requirement you do not meet
local function isRed(color)
    if ns.IsSecret(color) or type(color) ~= "table" then
        return false
    end
    local r, g, b = color.r, color.g, color.b
    if ns.AnySecret(r, g, b) or type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
        return false
    end
    return r > 0.9 and g < 0.25 and b < 0.25
end

-- one plain sentence's numbers, added to `into` ({ percent = {}, flat = {} }); false when nothing read
local function readPlain(sentence, into)
    -- "Increases healing done by up to 21 and damage done by up to 7 for all magical spells and effects."
    local heals, hurts = string.match(sentence, "healing done by up to ([%d%.]+) and damage done by up to ([%d%.]+) for all magical spells")
    if heals then
        into.flat.healing = (into.flat.healing or 0) + tonumber(heals)
        into.flat.spellDamage = (into.flat.spellDamage or 0) + tonumber(hurts)
        return true
    end
    -- "Increases damage done by Shadow spells and effects by up to 13."
    local school, only = string.match(sentence, "damage done by (%a+) spells and effects by up to ([%d%.]+)")
    if school and SCHOOL_FIELD[school] then
        into.flat[SCHOOL_FIELD[school]] = (into.flat[SCHOOL_FIELD[school]] or 0) + tonumber(only)
        return true
    end
    -- "Decreases the magical resistances of your spell targets by 20."
    local pen = tonumber((string.match(sentence, "^decreases the magical resistances of your spell targets by (%d+)")))
    if pen then
        into.flat.spellPen = (into.flat.spellPen or 0) + pen
        return true
    end
    for _, pattern in ipairs(PERCENT_TEXTS) do
        local amount = tonumber((string.match(sentence, pattern[1])))
        if amount then
            into.percent[pattern[2]] = (into.percent[pattern[2]] or 0) + amount
            return true
        end
    end
    for _, pattern in ipairs(FLAT_TEXTS) do
        local amount = tonumber((string.match(sentence, pattern[1])))
        if amount then
            into.flat[pattern[2]] = (into.flat[pattern[2]] or 0) + amount
            return true
        end
    end
    -- "Healing increased by 11", "Increases your Strength by 6": a name and an amount
    local name, amount = string.match(sentence, "^(.-) increased by ([%d%.]+)%.?$")
    if not name then
        name, amount = string.match(sentence, "^increases y?o?u?r? ?(.-) by ([%d%.]+)%.?$")
    end
    local adds = name and amount and Items.ReadAdds("+" .. amount .. " " .. name)
    if adds then
        for field, value in pairs(adds.flat) do
            into.flat[field] = (into.flat[field] or 0) + value
        end
        return true
    end
    return false
end

-- a sentence about one kind of monster -> its numbers ({ percent, flat }), nil when not read
local function readVersus(sentence)
    local adds = { percent = {}, flat = {} }
    local spell = tonumber((string.match(sentence, "damage done to .- by magical spells and effects by up to ([%d%.]+)")))
        or tonumber((string.match(sentence, "spell damage .- by up to ([%d%.]+)")))
    if spell then
        adds.flat.spellDamage = spell
        return adds
    end
    local plain = sentence
    for _, words in ipairs(VERSUS_WORDS) do
        local at = string.find(plain, words, 1, true)
        if at then
            plain = string.sub(plain, 1, at - 1)
        end
    end
    plain = string.gsub(plain, "[%s%.]+$", "")
    if readPlain(plain, adds) then
        return adds
    end
    return nil
end

-- One green line -> what its plain sentences give (base), and the bonus of a place it names (boost):
--   base   = { percent = { physCrit = 1 }, flat = { ap = 30 } }
--   boost  = { flat/rating/percent adds } | { unread = true }   (nil: the line names no place)
--   read   = whether any sentence of it was read
--   versus = { { kinds = { undead = true }, adds = { percent, flat } | nil }, ... } (nil: none)
local function readGreen(lower)
    local base, boost, read, versus = { percent = {}, flat = {} }, nil, false, nil
    local body = string.gsub(lower, "^equip:%s*", "")
    body = string.gsub(body, "%.%s+", "\n") -- a full stop ends a sentence; the one in "1.0%" does not
    for sentence in string.gmatch(body, "[^\n]+") do
        sentence = string.gsub(sentence, "^%s+", "")
        if sentence ~= "" then
            if namesPlace(sentence) then
                boost = boost or {}
                if string.find(sentence, "doubled", 1, true) then
                    boost.doubled = true
                elseif string.find(sentence, "tripled", 1, true) then
                    boost.doubled, boost.times = true, 2 -- (the Jewel of the Guard Captain: "tripled in Forest and Grassland areas")
                else
                    local name, amount = string.match(sentence, "^(.-) increased by ([%d%.]+) in ")
                    if not name then
                        name, amount = string.match(sentence, "^increases y?o?u?r? ?(.-) by ([%d%.]+) in ")
                    end
                    if not name then
                        amount, name = string.match(sentence, "^%+([%d%.]+) (.-) in ")
                    end
                    local adds = name and amount and Items.ReadAdds("+" .. amount .. " " .. name)
                    if adds then
                        boost.adds = adds
                    else
                        boost.unread = true
                    end
                end
            elseif versusOf(sentence) then
                versus = versus or {}
                versus[#versus + 1] = { kinds = versusOf(sentence), adds = readVersus(sentence) }
            else
                read = readPlain(sentence, base) or read
            end
        end
    end
    if boost and boost.doubled then
        -- "... by 1%. This effect is doubled in Snowy areas": the line's own amounts, once more
        if next(base.percent) or next(base.flat) then
            boost.adds = { flat = {}, rating = {}, percent = {} }
            local times = boost.times or 1 -- doubled: the amounts once more; tripled: twice more
            for kind, amount in pairs(base.percent) do boost.adds.percent[kind] = amount * times end
            for field, amount in pairs(base.flat) do boost.adds.flat[field] = amount * times end
        else
            boost.unread = true
        end
    end
    return base, boost, read, versus
end

------------------------------------------------------------------------
-- A SET (the user, 2026-12-22: "are set bonuses being considered?  i get 44 hp from 2 set pvp bonus and it
-- seems to be ignoring that"). A piece of a set says so on its tooltip: the set's name with how many of
-- its pieces are on ("Battlegear of Might (2/8)"), and every bonus - "(4) Set: ..." while it is not on,
-- with the pieces it takes; plain "Set: ..." once it is, WITHOUT them. So how many a bonus takes is kept
-- from the time its numbered line was seen (with the settings: db.setNeeds[set][words]); a bonus never
-- seen that way is taken to need two pieces, the next one four - never more than are on - and marked
-- `guessed`. What a bonus gives is read like a green line of a piece; words that are not read are kept
-- as words alone.
------------------------------------------------------------------------
local sessionNeeds = {}
local function needsOf(name)
    local db = ns.db
    local all = sessionNeeds
    if type(db) == "table" then
        db.setNeeds = type(db.setNeeds) == "table" and db.setNeeds or {}
        all = db.setNeeds
    end
    all[name] = type(all[name]) == "table" and all[name] or {}
    return all[name]
end

-- how many pieces a bonus of a set takes, where its numbered line was ever seen; nil otherwise
function Items.SetNeed(name, text)
    if type(name) ~= "string" or type(text) ~= "string" then
        return nil
    end
    local need = needsOf(name)[string.lower(text)]
    return type(need) == "number" and need or nil
end

-- what a bonus's words give: { flat, rating, percent }, nil when they are not read (or name a place or
-- a kind of monster: not always there)
local function readBonus(text)
    local lower = string.lower(text)
    local base, boost, read, versus = readGreen("equip: " .. lower)
    if read and not boost and not versus and (next(base.flat) or next(base.percent)) then
        return { flat = base.flat, rating = {}, percent = base.percent }
    end
    local adds, unread = Items.ReadAdds((string.gsub(text, "%.%s*$", "")))
    if adds and not (unread and #unread > 0) then
        return adds
    end
    return nil
end

-- What a tooltip's lines say of the piece:
--   percent, flat  the green lines' own numbers          speed, dps, armor   a weapon's, an armor's
--   enchant        the enchant's adds                    unusable            the (first) red line's words
--   red            every red line's words, nil without one
--   unique         "Unique-Equipped"                     boosts              bonuses of a place
--   uncounted      green lines nothing here reads (the first three, for the row and the report)
function Items.ReadLines(lines)
    local found = { percent = {}, flat = {}, boosts = {}, uncounted = {}, versus = {} }
    if ns.IsSecret(lines) or type(lines) ~= "table" then
        return found
    end
    local types = type(Enum) == "table" and Enum.TooltipDataLineType
    local enchantType = type(types) == "table" and types.ItemEnchantmentPermanent or ENCHANT_LINE
    for index, line in ipairs(lines) do
        if not ns.IsSecret(line) and type(line) == "table" then
            local left, right = textOf(line.leftText), textOf(line.rightText)
            if index > 1 and ((left and isRed(line.leftColor)) or (right and isRed(line.rightColor))) then
                found.red = found.red or {}
                found.red[#found.red + 1] = (right and isRed(line.rightColor)) and right or left
                found.unusable = found.red[1]
            end
            local lower = left and string.lower(left) or ""
            local rightLower = right and string.lower(right) or ""
            local speed = tonumber((string.match(rightLower, "^speed%s+([%d%.]+)"))) or tonumber((string.match(lower, "^speed%s+([%d%.]+)")))
            if speed and speed > 0 then
                found.speed = speed
            end
            local dps = tonumber((string.match(lower, "^%(([%d%.]+) damage per second%)")))
            if dps then
                found.dps = dps
            end
            local armor = tonumber((string.match(lower, "^(%d+) armor$")))
            if armor then
                found.armor = armor
            end
            local block = tonumber((string.match(lower, "^(%d+) block$"))) -- a shield's own
            if block then
                found.flat.blockValue = (found.flat.blockValue or 0) + block
            end
            if string.find(lower, "^unique%-equipped") then
                found.unique = true
            end
            -- a set: its name and count, then its bonuses
            local setName, have, total = string.match(left or "", "^(.+) %((%d+)/(%d+)%)$")
            local need, words = string.match(left or "", "^%((%d+)%) Set: (.+)$")
            local on = not need and string.match(left or "", "^Set: (.+)$") or nil
            if setName and index > 1 then
                found.set = { name = setName, have = tonumber(have), total = tonumber(total), bonuses = {} }
            elseif found.set and (need or on) then
                found.set.bonuses[#found.set.bonuses + 1] = { need = tonumber(need), text = need and words or on, on = on ~= nil or nil,
                    adds = readBonus(need and words or on) }
            end
            local lineType = not ns.IsSecret(line.type) and line.type or nil
            if left and lineType == enchantType then
                local adds, unread = Items.ReadAdds(left)
                if adds then
                    found.enchant = found.enchant or { flat = {}, rating = {}, percent = {}, lines = {} }
                    for _, group in ipairs({ "flat", "rating", "percent" }) do
                        for key, amount in pairs(adds[group]) do
                            found.enchant[group][key] = (found.enchant[group][key] or 0) + amount
                        end
                    end
                    found.enchant.lines[#found.enchant.lines + 1] = left
                end
                if not adds or (unread and #unread > 0) then
                    found.enchantUnread = left
                end
            elseif string.sub(lower, 1, 6) == "equip:" then
                local base, boost, read, versus = readGreen(lower)
                for kind, amount in pairs(base.percent) do
                    found.percent[kind] = (found.percent[kind] or 0) + amount
                end
                for field, amount in pairs(base.flat) do
                    found.flat[field] = (found.flat[field] or 0) + amount
                end
                for _, entry in ipairs(versus or {}) do
                    entry.text = left
                    found.versus[#found.versus + 1] = entry
                end
                if versus then
                    read = true -- said on the row by its own note, not as "an effect not counted"
                end
                if boost then
                    found.boosts[#found.boosts + 1] = { adds = boost.adds, unread = boost.unread or nil, text = left }
                elseif not read and #found.uncounted < 3 then
                    found.uncounted[#found.uncounted + 1] = left
                end
            elseif string.sub(lower, 1, 4) == "use:" or string.sub(lower, 1, 14) == "chance on hit:" then
                if namesPlace(lower) then
                    found.boosts[#found.boosts + 1] = { unread = true, text = left }
                elseif #found.uncounted < 3 then
                    found.uncounted[#found.uncounted + 1] = left
                end
            end
        end
    end
    -- how many pieces each bonus takes: said, remembered, or - for one that is on - taken to be two, four ...
    if found.set then
        local known, nth = needsOf(found.set.name), 0
        for _, bonus in ipairs(found.set.bonuses) do
            local key = string.lower(bonus.text)
            if bonus.need then
                known[key] = bonus.need
            else
                nth = nth + 1
                bonus.need = type(known[key]) == "number" and known[key] or nil
                if not bonus.need then
                    bonus.need, bonus.guessed = math.max(2, math.min(2 * nth, found.set.have or 2)), true
                end
            end
        end
    end
    return found
end

------------------------------------------------------------------------
-- The piece
------------------------------------------------------------------------
local RANGED_LOCS = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }

-- info = { name, quality, level, minLevel, equipLoc, classID, subclassID, icon }; raw = the stat table;
-- lines = the tooltip's. Plain data in, the piece out - no client call.
function Items.Build(info, raw, lines)
    local stats, said = Items.ReadStats(raw), Items.ReadLines(lines)
    local piece = {
        name = info.name, quality = info.quality, level = info.level, minLevel = info.minLevel,
        equipLoc = info.equipLoc, classID = info.classID, subclassID = info.subclassID, icon = info.icon,
        flat = stats.flat, rating = stats.rating, resist = stats.resist,
        textPercent = said.percent, enchantPercent = {},
        speed = said.speed, unusable = said.unusable, red = said.red, unique = said.unique,
        boosts = said.boosts, uncounted = said.uncounted, versus = said.versus, set = said.set,
        ranged = RANGED_LOCS[info.equipLoc or ""] == true,
        noStats = type(raw) ~= "table" or nil,
    }
    -- the words count where the stat table has no entry
    for field, amount in pairs(said.flat) do
        if piece.flat[field] == nil then
            piece.flat[field] = amount
            piece.fromText = true
        end
    end
    if piece.flat.dps == nil and said.dps then
        piece.flat.dps = said.dps
    end
    if piece.flat.armor == nil and said.armor then
        piece.flat.armor = said.armor
    end
    if said.enchant then
        for field, amount in pairs(said.enchant.flat) do
            piece.flat[field] = (piece.flat[field] or 0) + amount
        end
        for kind, amount in pairs(said.enchant.rating) do
            piece.rating[kind] = (piece.rating[kind] or 0) + amount
        end
        piece.enchantPercent = said.enchant.percent
        piece.enchant = said.enchant.lines
        -- the enchant's own adds, apart: what a bare piece is lent when it is weighed against this one
        piece.enchantAdds = { flat = said.enchant.flat, rating = said.enchant.rating, percent = said.enchant.percent }
        Items.stats.enchants = Items.stats.enchants + 1
    end
    piece.enchantUnread = said.enchantUnread
    -- a line with no number in it that the enchant list knows ("Crusader"): counted by the list's rule
    local named = said.enchantUnread and not said.enchant and ns.Enchants and ns.Enchants.Named(said.enchantUnread) or nil
    if named then
        for field, amount in pairs(named.flat) do
            piece.flat[field] = (piece.flat[field] or 0) + amount
        end
        piece.enchant, piece.enchantUnread = { said.enchantUnread }, nil
        piece.enchantAdds = { flat = named.flat, rating = {}, percent = {} }
        piece.enchantEstimate = true
        Items.stats.enchants = Items.stats.enchants + 1
    end
    return piece
end

-- The item id of a link ("|Hitem:12345:...").
function Items.IdOf(link)
    if ns.IsSecret(link) or type(link) ~= "string" then
        return nil
    end
    return tonumber((string.match(link, "item:(%d+)")))
end

-- A piece from the client: its link (from a bag, a worn slot, the bank) and that tooltip's lines. Nil
-- while the client does not know the item yet, or for something that is not worn.
-- The bonus ids on an item's link ("item:id:enchant:gem:gem:gem:gem:suffix:unique:level:spec:mask:context:
-- count:bonus:bonus..."): a random enchantment is one of them. {} when there are none.
function Items.Bonuses(link)
    local found = {}
    local text = not ns.IsSecret(link) and type(link) == "string" and string.match(link, "item:[%-%d:]+") or nil
    if not text then
        return found
    end
    local fields = {}
    for field in string.gmatch(text .. ":", "([^:]*):") do
        fields[#fields + 1] = field
    end
    local count = tonumber(fields[14]) or 0
    for index = 15, 14 + count do
        found[#found + 1] = tonumber(fields[index])
    end
    return found
end

-- A HUNTER'S AMMUNITION AND QUIVER (the user, 2026-12-23: "is LL modeling the ammo slot for hunters?" -
-- "Add both"). Arrows and bullets are pieces of a slot of their own (the ammo slot, 0), a quiver or an ammo
-- pouch one that sits in a bag slot; both are read for a hunter only. What they give is in their words:
--   "Adds 17.5 damage per second"                  -> flat.ammoDps (on every shot, like the weapon's own)
--   "Increases ranged attack speed by 15%"         -> flat.quiverHaste (the shots come faster; it is NOT
--                                                     in the sheet's ranged haste - Model.StateOf)
-- piece.shoots = "arrow" | "bullet": what a bow, a crossbow, a gun shoots; what the ammunition is; what
-- the quiver (arrows) or the pouch (bullets) holds. By the game's own item classes: weapons 2 (bows 2,
-- guns 3, crossbows 18), projectiles 6 (arrows 2, bullets 3), quivers 11 (quivers 2, ammo pouches 3).
local AMMO_LOCS = { INVTYPE_AMMO = true, INVTYPE_QUIVER = true }
local SHOOTS = {
    [2] = { [2] = "arrow", [3] = "bullet", [18] = "arrow" },
    [6] = { [2] = "arrow", [3] = "bullet" },
    [11] = { [2] = "arrow", [3] = "bullet" },
}
Items.AMMO_LOCS = AMMO_LOCS
-- ... and by the game's own word for the kind of item, where it tells no subclass
local SHOOTS_WORD = {
    bow = "arrow", bows = "arrow", crossbow = "arrow", crossbows = "arrow", gun = "bullet", guns = "bullet",
    arrow = "arrow", arrows = "arrow", bullet = "bullet", bullets = "bullet",
    quiver = "arrow", quivers = "arrow", ["ammo pouch"] = "bullet", ["ammo pouches"] = "bullet",
}
local BY_CLASS = { [6] = "INVTYPE_AMMO", [11] = "INVTYPE_QUIVER" } -- projectiles, quivers

local function shooting(piece, lines)
    local loc = piece.equipLoc or ""
    if not (piece.ranged or AMMO_LOCS[loc]) then
        return
    end
    -- "arrow" | "bullet"; false = a weapon whose subclass is told and shoots nothing (a wand, a thrown
    -- one); nil = the game did not say, which rules nothing out (Search)
    local kinds = SHOOTS[piece.classID or 0]
    piece.shoots = kinds and kinds[piece.subclassID or -1] or SHOOTS_WORD[string.lower(piece.subType or "")]
    if piece.shoots == nil and kinds and piece.subclassID and not AMMO_LOCS[loc] then
        piece.shoots = false
    end
    if not AMMO_LOCS[loc] then
        return
    end
    local found
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        local left = not ns.IsSecret(line) and type(line) == "table" and textOf(line.leftText) or nil
        local lower = left and string.lower(left) or ""
        if loc == "INVTYPE_AMMO" then
            found = found or tonumber((string.match(lower, "adds ([%d%.]+) damage per second")))
        else
            found = found or tonumber((string.match(lower, "ranged attack speed by ([%d%.]+)%%")))
        end
    end
    -- nothing else of such a piece counts: its one number is its worth
    piece.flat, piece.rating, piece.textPercent = {}, {}, {}
    -- ... and the line that number stands in is a counted one (it was listed as "not counted": the user's
    -- Medium Quiver, 2026-12-23)
    if found and type(piece.uncounted) == "table" then
        local kept = {}
        for _, left in ipairs(piece.uncounted) do
            local lower = type(left) == "string" and string.lower(left) or ""
            if not (string.find(lower, "ranged attack speed by", 1, true) or string.find(lower, "damage per second", 1, true)) then
                kept[#kept + 1] = left
            end
        end
        piece.uncounted = kept
    end
    if loc == "INVTYPE_AMMO" then
        piece.flat.ammoDps = found
    else
        piece.flat.quiverHaste = found
    end
    piece.unread = found == nil or nil -- its words are not there (yet): it counts for nothing
end

function Items.Read(link, lines)
    local api = type(C_Item) == "table" and C_Item or nil
    local id = Items.IdOf(link)
    if not api or not id then
        return nil
    end
    local answer = ns.Readable(api.GetItemInfo, link)
    if not answer or type(answer[1]) ~= "string" then
        Items.stats.noInfo = Items.stats.noInfo + 1
        return nil
    end
    local instant = ns.Readable(api.GetItemInfoInstant, link) or {}
    -- (the subclass is the call's seventh answer, one more than Readable keeps: until 2026-12-23 no piece
    -- had one, and a bow was not told from a gun)
    local toldSub, sub = pcall(function()
        return (select(7, api.GetItemInfoInstant(link)))
    end)
    instant[7] = toldSub and not ns.IsSecret(sub) and type(sub) == "number" and sub or nil
    local equipLoc = type(instant[4]) == "string" and instant[4] or nil
    -- a quiver hangs in one of the four bag places (the user, 2026-12-23) and the game may well call it a
    -- bag, ammunition "not equippable": the item's class tells them whatever the place is called
    equipLoc = BY_CLASS[instant[6] or 0] or equipLoc
    if not equipLoc or equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP_IGNORE" or equipLoc == "INVTYPE_BAG"
        or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" or (AMMO_LOCS[equipLoc] and ns.class ~= "HUNTER") then
        return nil
    end
    local raw = ns.First(api.GetItemStats, link)
    if type(raw) ~= "table" then
        raw = nil
        Items.stats.noStats = Items.stats.noStats + 1
    end
    if type(lines) == "function" then
        lines = lines() -- asked only now that the item is known to be gear
    end
    if lines == nil and type(C_TooltipInfo) == "table" then
        local shown = ns.First(C_TooltipInfo.GetHyperlink, link)
        lines = type(shown) == "table" and shown.lines or nil
    end
    if ns.IsSecret(lines) or type(lines) ~= "table" then
        lines = nil
        Items.stats.noLines = Items.stats.noLines + 1
    end
    local piece = Items.Build({
        name = answer[1], quality = type(answer[3]) == "number" and answer[3] or 1,
        level = type(answer[4]) == "number" and answer[4] or 0, minLevel = type(answer[5]) == "number" and answer[5] or 0,
        equipLoc = equipLoc, classID = instant[6], subclassID = instant[7], icon = instant[5],
    }, raw, lines)
    piece.id, piece.link, piece.lines = id, link, lines
    piece.subType = type(instant[3]) == "string" and instant[3] or nil
    shooting(piece, lines)
    local told, bind = pcall(function()
        return (select(14, api.GetItemInfo(link)))
    end)
    piece.bind = told and not ns.IsSecret(bind) and type(bind) == "number" and bind or nil
    Items.stats.read = Items.stats.read + 1
    return piece
end
