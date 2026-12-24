-- reads the Dungeon Journal's data files in an empty environment and prints dungeon / boss facts
local dir = arg[1]
local function stub()
    return setmetatable({}, { __index = function(t, k) local v = stub(); rawset(t, k, v); return v end, __call = function() return stub() end })
end
local FDJ = stub()
local env = setmetatable({ pairs = pairs, ipairs = ipairs, type = type, tostring = tostring, tonumber = tonumber, string = string, table = table, math = math, select = select, next = next, unpack = table.unpack, setmetatable = setmetatable, getmetatable = getmetatable, rawget = rawget, rawset = rawset }, { __index = function() return stub() end })
env._G = env
for _, name in ipairs({ "Dungeons.lua", "Bosses.lua", "RunLogEncounters.lua" }) do
    local chunk, err = loadfile(dir .. "/" .. name, "t", env)
    if not chunk then io.stderr:write(err .. "\n") else
        local ok, why = pcall(chunk, "x", FDJ)
        if not ok then io.stderr:write(name .. ": " .. tostring(why) .. "\n") end
    end
end
local function plain(v) return type(v) == "string" or type(v) == "number" or type(v) == "boolean" end
local names = {}
for name, d in pairs(rawget(FDJ, "DB") or {}) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    local d = FDJ.DB[name]
    local level, location = rawget(d, "level"), rawget(d, "location")
    print("D\t" .. name .. "\t" .. tostring(plain(level) and level or "") .. "\t" .. tostring(plain(location) and location or ""))
    local bosses = rawget(d, "bosses")
    if type(bosses) == "table" then
        for _, b in ipairs(bosses) do
            local n, id, rare, opt = rawget(b, "name"), rawget(b, "npcID"), rawget(b, "rare"), rawget(b, "optional")
            print("B\t" .. name .. "\t" .. tostring(plain(n) and n or "?") .. "\t" .. tostring(plain(id) and id or "") .. "\t" .. tostring(rare == true) .. "\t" .. tostring(opt == true))
        end
    end
end
for dungeon, t in pairs(rawget(FDJ, "BOSS_LEVELS") or {}) do
    for boss, level in pairs(t) do print("L\t" .. dungeon .. "\t" .. boss .. "\t" .. tostring(level)) end
end
for id, t in pairs(rawget(FDJ, "RUNLOG_ENCOUNTERS") or {}) do
    print("E\t" .. tostring(id) .. "\t" .. tostring(t[1]) .. "\t" .. tostring(t[2]))
end
