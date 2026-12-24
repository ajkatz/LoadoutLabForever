-- Spells: what your abilities do, read from their own words - the abilities the model (Model.lua) uses.
--
-- Read from the client for YOUR character, so a spell that is new or changed on Forever counts by what
-- it says (wow-ui-source forever, Blizzard_APIDocumentationGenerated: SpellBookDocumentation,
-- SpellDocumentation, TooltipInfoDocumentation):
--   * the spellbook: C_SpellBook.GetNumSpellBookSkillLines / GetSpellBookSkillLineInfo /
--     GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player) - the spells that are not passive and
--     not the other spec's;
--   * what a spell does: C_Spell.GetSpellDescription - "causing 20 to 22 Frost damage", "Heals ... for
--     47 to 58", "... and 12 Fire damage over 12 sec", "Instantly strike for 150% weapon damage". The
--     reading is AKForeverTooltip's (its Spell.Amounts, copied here so this addon stands alone; a fix in
--     one belongs in the other);
--   * how long a cast takes: C_Spell.GetSpellInfo(id).castTime; its cooldown: the tooltip's own
--     "6 sec cooldown" (C_TooltipInfo.GetSpellByID); what it costs: C_Spell.GetSpellPowerCost.
-- The words leave out what your gear adds: the model adds it.
--
-- Not every spell with a number is something to press on a boss. LEFT OUT, each with its reason
-- ('/ll model' lists them): what hits everything around, a totem's or a pet's damage, what answers a
-- hit you take, a number the words do not give. Never a guess.
--
-- Two effects that are not abilities are read too: Windfury Weapon's extra attacks (the imbue's words)
-- and Flurry (the talent's words).
local _, ns = ...

local Spells = {}
ns.Spells = Spells
Spells.stats = { reads = 0, spells = 0, empty = 0 }

local function number(text)
    return tonumber((string.gsub(text or "", ",", "")))
end

------------------------------------------------------------------------
-- The words (plain strings in, plain tables out)
------------------------------------------------------------------------
local SCHOOL_WORDS = { holy = true, fire = true, nature = true, frost = true, shadow = true, arcane = true, physical = true }

-- after an amount, how many times it lands and for how long: "each second for 3 sec", "every 2 sec for
-- 10 sec", "every 1 sec. Lasts 5 sec" -> times, seconds
local function ticks(after)
    local duration = string.match(after, "^[^%.]-each second for (%d+) sec")
    if duration then
        return tonumber(duration), tonumber(duration)
    end
    local every, rest = string.match(after, "^[^%.]-every (%d+) sec(.*)$")
    if not every then
        rest = string.match(after, "^[^%.]-every second(.*)$")
        every = rest and "1"
    end
    if every then
        local lasts = string.match(rest, "^[^%d]-for (%d+) sec") or string.match(rest, "^[^%d]-[Ll]asts (%d+) sec")
        if lasts and tonumber(every) > 0 then
            return tonumber(lasts) / tonumber(every), tonumber(lasts)
        end
    end
    return 1, nil
end

local DRAIN_WORDS = { "transfer", "drain", "steal", "siphon", "leech", "from the target", "from your target", "from an enemy" }

-- What a spell's words promise: { damage = { flat, over, duration, school }, heal = { flat, over,
-- duration }, weapon = share of a swing, ranged = true } - nil when they promise no amount.
--   * an amount is a number or "a to b" (the middle) followed by "<school> damage" / "damage" (damage -
--     unless its clause speaks of healing), or after "for" / "of" in a clause that speaks of healing
--     (a heal), or after "another" / "additional" (more of what came before), or "health" taken from
--     the target (damage);
--   * an amount "over N sec", or landing in ticks, is over time;
--   * "150% weapon damage", "weapon damage plus 160" and "68 damage in addition to your normal weapon
--     damage" are a strike off your weapon;
--   * percentages, seconds, yards and what a clause absorbs are no amounts.
function Spells.Parse(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local found, previous, from = {}, nil, 1
    local position = 1
    while true do
        local s, e, low, high = string.find(text, "(%d[%d,]*) to (%d[%d,]*)", position)
        local s1, e1, single = string.find(text, "(%d[%d,]*)", position)
        if not s1 then
            break
        end
        local amount
        if s and s == s1 then
            amount = (number(low) + number(high)) / 2
        else
            s, e, amount = s1, e1, number(single)
        end
        local before = string.lower(string.sub(text, from, s - 1))
        local after = string.sub(text, e + 1, e + 80)
        local afterLower = string.lower(after)
        local kind
        local schoolWord = string.match(afterLower, "^%s+(%a+)%s+damage")
        local damageWords = string.match(afterLower, "^%s+%a+%s+damage") or string.match(afterLower, "^%s+damage")
        local drained = false
        if not damageWords and string.match(afterLower, "^%s+health") then
            local clause = before .. (string.match(afterLower, "^[^%.]*") or "")
            for _, word in ipairs(DRAIN_WORDS) do
                if string.find(clause, word, 1, true) then
                    drained = true
                end
            end
            if drained then
                damageWords = string.match(afterLower, "^%s+health")
            end
        end
        local healClause = string.find((string.gsub(before, "health", "")), "heal", 1, true)
        if string.find(before, "absorb", 1, true) then
            kind = nil
        elseif damageWords then
            kind = (healClause and not drained) and "heal" or "damage"
        elseif healClause and (string.match(before, "for%s*$") or string.match(before, "of%s*$")) then
            kind = "heal"
        elseif previous and (string.match(before, "another%s*$") or string.match(before, "additional%s*$")) then
            kind = previous
        end
        if kind and (string.match(after, "^%%") or string.match(afterLower, "^%s*sec") or string.match(afterLower, "^%s*yard")
            or string.match(afterLower, "^%s*min") or string.match(afterLower, "^%s*hour")) then
            kind = nil
        end
        -- "weapon damage plus 160": the strike's own extra, counted with the strike below
        if string.match(before, "weapon damage plus%s*$") then
            kind = nil
        end
        if kind and amount then
            local stop = e + (damageWords and #damageWords or 0)
            local rest = string.sub(text, stop + 1, stop + 80)
            local times, seconds = ticks(rest)
            local over = string.match(string.lower(rest), "^%s*over (%d+) sec")
            local entry = found[kind] or { flat = 0, over = 0 }
            found[kind] = entry
            if times > 1 or over then
                entry.over = entry.over + amount * times
                entry.duration = math.max(entry.duration or 0, seconds or tonumber(over) or 0)
            else
                entry.flat = entry.flat + amount
            end
            if kind == "damage" and not entry.school and SCHOOL_WORDS[schoolWord or ""] then
                entry.school = schoolWord
            end
            if kind == "damage" and drained then
                entry.drained = true -- health taken from the target: its words name no school
            end
            previous = kind
            from = stop + 1
        end
        position = e + 1
    end
    local lower = string.lower(text)
    local share = tonumber(string.match(lower, "(%d+)%% weapon damage") or string.match(lower, "(%d+)%% of weapon damage")
        or string.match(lower, "(%d+)%% of your weapon damage"))
    local plus = number(string.match(lower, "weapon damage plus (%d[%d,]*)"))
    -- "causes 68 damage in addition to your normal weapon damage": the swing, and the amount read above
    local beside = string.find(lower, "in addition to your normal weapon damage", 1, true) or string.find(lower, "in addition to weapon damage", 1, true)
    if share or plus or beside then
        found.weapon = (share or 100) / 100
        found.weaponPlus = plus
        found.ranged = string.find(lower, "ranged", 1, true) ~= nil or string.find(lower, " shot", 1, true) ~= nil or nil
    end
    if found.damage and found.damage.duration == 0 then
        found.damage.duration = nil
    end
    if found.heal and found.heal.duration == 0 then
        found.heal.duration = nil
    end
    if not found.damage and not found.heal and not found.weapon then
        return nil
    end
    return found
end

-- Life Tap's words: "Converts 300 Health into 300 Mana for you. Spirit increases the amount converted."
-- -> { health, mana, spirit = true (its last sentence: a point of Spirit is a point more) } - nil for
-- any other spell.
function Spells.LifeTap(text)
    if type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    local health, mana = string.match(lower, "converts (%d[%d,]*) health into (%d[%d,]*) mana")
    health, mana = number(health), number(mana)
    if not health or not mana or mana <= 0 then
        return nil
    end
    return { health = health, mana = mana, spirit = string.find(lower, "spirit increases", 1, true) and true or nil }
end

-- why a spell with a number is not something to press on one boss; nil when it is
local SKIP = {
    { "totem", "a totem's" },
    { "your pet", "a pet's" }, { "pet's", "a pet's" },
    { "attackers", "it answers a hit you take" }, { "when struck", "it answers a hit you take" },
    { "the attacker", "it answers a hit you take" }, { "hits the caster", "it answers a hit you take" },
    { "attacks you", "it answers a hit you take" }, { "strikes you", "it answers a hit you take" },
    { "all enemies", "it hits everything around" }, { "enemies within", "it hits everything around" },
    { "nearby enemies", "it hits everything around" }, { "all targets", "it hits everything around" },
    { "trap", "a trap" },
}
function Spells.Skip(text)
    local lower = string.lower(text or "")
    for _, rule in ipairs(SKIP) do
        if string.find(lower, rule[1], 1, true) then
            return rule[2]
        end
    end
    return nil
end

-- What a spell tooltip's own lines say: { cooldown, cast, instant, channel } - lines = { "left", ... }
function Spells.Facts(lines)
    local facts = {}
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        if type(line) == "string" then
            local value, unit = string.match(line, "(%d+%.?%d*) (%a+) cooldown")
            value = tonumber(value)
            if value and not facts.cooldown then
                facts.cooldown = (unit == "min" and value * 60) or (unit == "hour" and value * 3600) or (unit == "sec" and value) or nil
            end
            local cast = tonumber(string.match(line, "^%s*(%d+%.?%d*) sec cast"))
            if cast and cast > 0 then
                facts.cast = facts.cast or cast
            end
            if line == "Instant" or line == "Instant cast" then
                facts.instant = true
            end
            if line == "Channeled" or line == "Channeled (Interruptible)" then
                facts.channel = true
            end
        end
    end
    return facts
end

local WORD_NUMBERS = { one = 1, two = 2, three = 3, four = 4, an = 1, a = 1 }

-- Windfury Weapon's words: "Each hit has a 20% chance of dealing additional damage equal to two extra
-- attacks with 333 extra attack power." -> { chance, attacks, ap }; nil when a number is missing.
function Spells.Windfury(text)
    local lower = string.lower(type(text) == "string" and text or "")
    local chance = tonumber(string.match(lower, "(%d+)%% chance"))
    local count = string.match(lower, "(%w+) extra attacks?")
    local attacks = tonumber(count) or WORD_NUMBERS[count or ""]
    local ap = number(string.match(lower, "(%d[%d,]*) extra attack power"))
    if not chance or not attacks or not ap then
        return nil
    end
    return { chance = chance, attacks = attacks, ap = ap }
end

-- Flurry's words: "Increases your attack speed by 30% for your next 3 swings after dealing a critical
-- strike." -> { haste, swings }
function Spells.Flurry(text)
    local lower = string.lower(type(text) == "string" and text or "")
    local haste, swings = string.match(lower, "attack speed by (%d+)%% for your next (%d+) swings")
    if not haste or not string.find(lower, "critical", 1, true) then
        return nil
    end
    return { haste = tonumber(haste), swings = tonumber(swings) }
end

-- The effects that are no abilities: { windfury = { chance, attacks, ap }, flurry = { haste, swings } }.
-- spells = the list of Spells.Known(); talentTexts = the words of the talents bought.
function Spells.Procs(spells, talentTexts)
    local procs = {}
    for _, spell in ipairs(type(spells) == "table" and spells or {}) do
        if type(spell.name) == "string" and string.find(spell.name, "^Windfury Weapon") then
            local read = Spells.Windfury(spell.text)
            if read and (not procs.windfury or read.ap > procs.windfury.ap) then
                procs.windfury = read
            end
        end
    end
    for _, text in ipairs(type(talentTexts) == "table" and talentTexts or {}) do
        procs.flurry = procs.flurry or Spells.Flurry(text)
        -- "increases ... your Windfury Weapon effect by 40%"
        local more = procs.windfury and tonumber(string.match(string.lower(text), "windfury weapon effect by (%d+)%%"))
        if more and not procs.windfury.raised then
            procs.windfury.ap, procs.windfury.raised = procs.windfury.ap * (1 + more / 100), more
        end
    end
    return procs
end

------------------------------------------------------------------------
-- Which of them a role presses
------------------------------------------------------------------------
-- The abilities of a role, in the model's shape, and the ones left out with the reason:
--   spells  { { id, name, text, parsed, cast, cooldown, cost, power }, ... } (Spells.Known)
--   off     { [name] = true } - the ones you switched off ('/ll ability <name> off')
--   talentTexts  the words of the talents bought (optional): a talent that raises spells it names for
--                each of your effects on the target is counted (Spells.PerEffect)
function Spells.For(roleKey, spells, off, talentTexts)
    local used, skipped = {}, {}
    -- a spec's way of playing: its base's rules, and only the spells the spec plays (Worth.STYLES)
    local style = roleKey
    roleKey = ns.Worth and ns.Worth.BaseOf(roleKey) or roleKey
    local function skip(spell, why)
        skipped[#skipped + 1] = { name = spell.name, why = why }
    end
    for _, spell in ipairs(type(spells) == "table" and spells or {}) do
        local parsed = spell.parsed
        local wanted = parsed and ((roleKey == "healer" and parsed.heal) or (roleKey ~= "healer" and (parsed.damage or parsed.weapon)))
        if wanted then
            local cast, cooldown, cost = spell.cast or 0, spell.cooldown or 0, spell.cost or 0
            local why = Spells.Skip(spell.text)
            local ability = { id = spell.id, name = spell.name, cast = cast, cooldown = cooldown, cost = cost, power = spell.power,
                baseCast = spell.baseCast }
            -- a shaman's shocks share one cooldown: one of them every six seconds, not one of each
            if type(spell.name) == "string" and string.find(spell.name, "^%a+ Shock$") then
                ability.group = "shock"
            end
            if roleKey == "healer" then
                ability.kind, ability.flat, ability.over, ability.duration = "heal", parsed.heal.flat, parsed.heal.over, parsed.heal.duration
            else
                local damage = parsed.damage or { flat = 0, over = 0 }
                ability.kind, ability.flat, ability.over, ability.duration = "damage", damage.flat, damage.over, damage.duration
                -- health drained from the target (Drain Life, Siphon Life) is a spell, and a shadow one:
                -- it was left out as "a strike, not a spell" (his warlock's saved file, 2026-12-19)
                ability.school = damage.school or (damage.drained and "shadow") or "physical"
                if parsed.weapon then
                    ability.school, ability.weapon, ability.ranged = "physical", parsed.weapon, parsed.ranged
                    ability.flat = ability.flat + (parsed.weaponPlus or 0)
                end
            end
            local paced = cooldown > 0 or (cost > 0 and (spell.power == "rage" or spell.power == "energy"))
            -- a hunter's two kinds: a shot (never from arm's length: Classic's minimum range, the user's word
            -- for Forever, 2026-12-23), and a strike that needs the enemy at arm's length - its words say
            -- "melee", or that it answers a dodge (Mongoose Bite: then only as often as you dodge)
            local words = string.lower(type(spell.text) == "string" and spell.text or "")
            local shot = ability.ranged or string.find(tostring(spell.name), "Shot", 1, true) ~= nil
            if roleKey ~= "healer" then
                ability.afterDodge = string.find(words, "after you dodge", 1, true) ~= nil or nil
                -- (Backstab, Ambush: "must be behind the target" - not for who the enemy faces: Loadout.Model)
                ability.behind = string.find(words, "behind the target", 1, true) ~= nil or nil
                ability.melee = (ability.school == "physical" and not shot
                    and (string.find(words, "melee", 1, true) ~= nil or ability.afterDodge == true)) or nil
            end
            if type(off) == "table" and off[spell.name] then
                why = "you switched it off"
            elseif why then -- the words' own reason stands
            elseif roleKey == "melee" then
                if shot then
                    why = "a shot"
                elseif cast > 0 then
                    why = "a cast stops your swings"
                elseif not paced then
                    why = "nothing paces it: no cooldown, no rage or energy cost"
                elseif (ability.over or 0) > 0 and (ability.flat or 0) <= 0 and not ability.weapon and not ability.duration then
                    why = "its length is not in the words"
                end
            elseif roleKey == "ranged" then
                -- a strike that needs the enemy at arm's length is no part of a ranged number (his level 16
                -- hunter's 55 DPS, 2026-12-23, was 24 of Raptor Strike and Mongoose Bite)
                if ability.melee then
                    why = "a melee strike: not from range"
                elseif not paced then
                    why = "nothing paces it: no cooldown"
                end
            elseif roleKey == "weave" then
                -- in and out: the shots, and the strikes of a trip into melee
                if not paced then
                    why = "nothing paces it: no cooldown"
                end
            elseif roleKey == "caster" then
                if ability.school == "physical" then
                    why = "a strike, not a spell"
                elseif cast <= 0 and cooldown <= 0 and (ability.over or 0) <= 0 then
                    why = "nothing paces it: an instant without a cooldown"
                end
            end
            if not why and style ~= roleKey then
                local allowed, whyNot = ns.Worth.StyleAllows(style, spell, ability.school)
                if not allowed then
                    why = whyNot
                end
            end
            if (ability.over or 0) > 0 and not ability.duration and not why then
                ability.duration = 15 -- "over time" with no length in the words: Classic's usual
            end
            if why then
                skip(spell, why)
            else
                used[#used + 1] = ability
            end
        end
    end
    if roleKey ~= "healer" then
        Spells.Raise(used, talentTexts)
    end
    return used, skipped
end

-- A talent that raises the spells it names for each of your effects on the target:
--   "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by 12%
--    per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a
--    maximum increase of 36%."
--   -> { spells = { ["drain life"] = true, ... }, percent = 12, effects = { ["corruption"] = true, ... }, most = 36 }
-- Nil for any other sentence. A PLAIN raise ("... by your Shadow Bolt spell by 10%") is not read, on
-- purpose: the spellbook's own numbers have it; this one hangs on the target, so they cannot.
-- (The user, 2026-12-19: "it should be simming for my char, my spec" - an affliction warlock, whose
-- drains this talent makes.)
local function namesOf(list)
    local names = {}
    list = string.gsub(list, ",? and ", ",")
    for name in string.gmatch(list, "[^,]+") do
        name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
        if name ~= "" then
            names[name] = true
        end
    end
    return names
end

function Spells.PerEffect(text)
    if type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    local spells, percent, effects, rest = string.match(lower,
        "damage done[^%.]- by your (.-) spells? by ([%d%.]+)%% per each of your (.-) effects? active on the target(.*)$")
    percent = tonumber(percent)
    if not spells or not percent or percent <= 0 then
        return nil
    end
    return { spells = namesOf(spells), percent = percent, effects = namesOf(effects),
        most = tonumber((string.match(rest, "^[^%.]-up to a maximum [%a ]-of ([%d%.]+)%%"))) }
end

-- The abilities (Spells.For's) with such talents counted: an effect is on the target when it is among
-- what you cast. Each raised ability says by how much (`boost`).
function Spells.Raise(abilities, talentTexts)
    local have, seen = {}, {}
    for _, ability in ipairs(abilities) do
        if type(ability.name) == "string" then
            have[string.lower(ability.name)] = true
        end
    end
    for _, text in ipairs(type(talentTexts) == "table" and talentTexts or {}) do
        local rule = not seen[text] and Spells.PerEffect(text) or nil
        seen[text] = true
        if rule then
            local on = 0
            for name in pairs(rule.effects) do
                if have[name] then
                    on = on + 1
                end
            end
            local more = math.min(rule.most or math.huge, rule.percent * on)
            if more > 0 then
                for _, ability in ipairs(abilities) do
                    if type(ability.name) == "string" and rule.spells[string.lower(ability.name)] then
                        local by = 1 + more / 100
                        ability.flat, ability.over = (ability.flat or 0) * by, (ability.over or 0) * by
                        ability.boost = (ability.boost or 1) * by
                    end
                end
            end
        end
    end
    return abilities
end

------------------------------------------------------------------------
-- Reading the spellbook
------------------------------------------------------------------------
local POWER_NAMES = { [0] = "mana", [1] = "rage", [2] = "focus", [3] = "energy" }
local RETRIES_MOST = 5
local cache
local retries = 0

local function textsOf(shown)
    local lines = type(shown) == "table" and shown.lines or nil
    local out = {}
    if ns.IsSecret(lines) or type(lines) ~= "table" then
        return out
    end
    for _, line in ipairs(lines) do
        if type(line) == "table" then
            for _, key in ipairs({ "leftText", "rightText" }) do
                local words = line[key]
                if not ns.IsSecret(words) and type(words) == "string" and words ~= "" then
                    out[#out + 1] = words
                end
            end
        end
    end
    return out
end

local function readOne(id, name)
    local text = ns.First(C_Spell.GetSpellDescription, id)
    if type(text) ~= "string" or text == "" then
        Spells.stats.empty = Spells.stats.empty + 1
        return nil
    end
    local spell = { id = id, name = name, text = text, parsed = Spells.Parse(text) }
    local info = ns.First(C_Spell.GetSpellInfo, id)
    local castTime = type(info) == "table" and info.castTime
    local facts = Spells.Facts(textsOf(type(C_TooltipInfo) == "table" and ns.First(C_TooltipInfo.GetSpellByID, id) or nil))
    if not ns.IsSecret(castTime) and type(castTime) == "number" and castTime > 0 then
        spell.cast = castTime / 1000
    else
        spell.cast = facts.cast or 0
    end
    -- the cast the client tells is what haste has made of it; spell power's share goes by its own length
    local haste = ns.Number(_G.UnitSpellHaste, "player")
    spell.baseCast = spell.cast * (1 + math.max(0, haste or 0) / 100)
    if facts.channel then
        -- a channel takes as long as its words say it lasts
        local parsed = spell.parsed
        local length = parsed and ((parsed.damage and parsed.damage.duration) or (parsed.heal and parsed.heal.duration))
        spell.cast = length or spell.cast
    end
    spell.cooldown = facts.cooldown or 0
    local costs = ns.First(C_Spell.GetSpellPowerCost, id)
    if type(costs) == "table" then
        for _, entry in ipairs(costs) do
            local kind, cost = type(entry) == "table" and entry.type, type(entry) == "table" and entry.cost
            if not ns.AnySecret(kind, cost) and POWER_NAMES[kind or -1] and type(cost) == "number" and cost > 0 then
                spell.cost, spell.power = cost, POWER_NAMES[kind]
                break
            end
        end
    end
    return spell
end

Spells.ReadOne = readOne -- (a pet's spells are read the same way: Pet.lua)

-- Your spells: { { id, name, text, parsed, cast, cooldown, cost, power }, ... } - of each name the rank
-- that promises the most. Read once, until the spellbook or the talents change. An empty list when the
-- client does not tell (then the model has no abilities, and says so).
function Spells.Known()
    if cache then
        return cache
    end
    Spells.stats.reads = Spells.stats.reads + 1
    local list = {}
    if type(C_SpellBook) ~= "table" or type(C_Spell) ~= "table" or type(C_Spell.GetSpellDescription) ~= "function" then
        Spells.why = "no spellbook API"
        return list
    end
    local bank = type(Enum) == "table" and type(Enum.SpellBookSpellBank) == "table" and Enum.SpellBookSpellBank.Player or 0
    local isSpell = type(Enum) == "table" and type(Enum.SpellBookItemType) == "table" and Enum.SpellBookItemType.Spell or 1
    local lines = ns.Number(C_SpellBook.GetNumSpellBookSkillLines) or 0
    local byName, pending = {}, false
    for index = 1, lines do
        local line = ns.First(C_SpellBook.GetSpellBookSkillLineInfo, index)
        local first, count = type(line) == "table" and line.itemIndexOffset, type(line) == "table" and line.numSpellBookItems
        if not ns.AnySecret(first, count) and type(first) == "number" and type(count) == "number"
            and not (type(line.offSpecID) == "number") then
            for slot = first + 1, first + count do
                local item = ns.First(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                if type(item) == "table" and not ns.AnySecret(item.itemType, item.spellID, item.name, item.isPassive, item.isOffSpec)
                    and item.itemType == isSpell and type(item.spellID) == "number" and type(item.name) == "string"
                    and not item.isPassive and not item.isOffSpec then
                    local spell = readOne(item.spellID, item.name)
                    if spell then
                        spell.line = ns.ReadableString(line.name) -- the spellbook's tab: the tree it is of
                    end
                    if not spell then
                        pending = true
                    else
                        local function promise(entry)
                            local parsed, sum = entry.parsed, 0
                            for _, kind in ipairs({ "damage", "heal" }) do
                                if parsed and parsed[kind] then
                                    sum = sum + parsed[kind].flat + parsed[kind].over
                                end
                            end
                            local tap = Spells.LifeTap(entry.text)
                            return sum + (parsed and parsed.weapon or 0) + (tap and tap.mana or 0)
                        end
                        local was = byName[item.name]
                        if not was then
                            byName[item.name] = spell
                            list[#list + 1] = spell
                        elseif promise(spell) > promise(was) then
                            for key in pairs(was) do was[key] = nil end
                            for key, value in pairs(spell) do was[key] = value end
                        end
                    end
                end
            end
        end
    end
    Spells.stats.spells = #list
    Spells.why = #list == 0 and "the spellbook told no spell" or nil
    -- a spell whose words were not loaded yet: read again when the client says they are (SPELL_TEXT_UPDATE),
    -- a few times at most - then the list stands as it is
    Spells.pending = pending and retries < RETRIES_MOST
    if #list > 0 and not Spells.pending then
        cache = list
    end
    return list
end

function Spells.Forget()
    cache, retries = nil, 0
    ns:Fire("SPELLS_CHANGED")
end

for _, event in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP" }) do
    ns:On(event, Spells.Forget)
end
ns:On("SPELL_TEXT_UPDATE", function()
    if Spells.pending then
        Spells.pending = false
        retries = retries + 1
        cache = nil
        ns:Fire("SPELLS_CHANGED")
    end
end)
ns:Listen("TALENTS_CHANGED", function()
    cache = nil
end)

-- the names you switched off, kept with the character
function Spells.Off()
    local cdb = ns.cdb
    if type(cdb) ~= "table" then
        return {}
    end
    if type(cdb.abilityOff) ~= "table" then
        cdb.abilityOff = {}
    end
    return cdb.abilityOff
end

-- for '/ll diag': every spell read, with what its words gave
function Spells.Report()
    local out = { why = Spells.why, reads = Spells.stats.reads, empty = Spells.stats.empty, spells = {} }
    for index, spell in ipairs(cache or {}) do
        if index > 80 then
            break
        end
        local parsed = spell.parsed
        if parsed or string.find(spell.name, "Weapon", 1, true) then
            out.spells[#out.spells + 1] = {
                id = spell.id, name = spell.name, text = string.sub(spell.text, 1, 300), cast = spell.cast, cooldown = spell.cooldown,
                cost = spell.cost, power = spell.power, skip = Spells.Skip(spell.text),
                damage = parsed and parsed.damage or nil, heal = parsed and parsed.heal or nil, weapon = parsed and parsed.weapon or nil,
                weaponPlus = parsed and parsed.weaponPlus or nil,
            }
        end
    end
    return out
end
