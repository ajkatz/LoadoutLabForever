-- Job: long sums in the background (the user, 2026-12-28: "there's just so much lag" / "we need to urgently
-- learn how to background processes and not have them take up the main ui"). The game runs an addon on the
-- one thread that also draws the screen: a sum that takes half a second IS half a second of frozen game.
-- A job is such a sum cut into slices: it runs for a few milliseconds of a frame (Job.BUDGET), gives the
-- frame back, and goes on in the next one - until it is done, and only then is its answer shown.
--
--   Job.Run(name, fn, done, abandon, budget)
--                                      fn runs as a coroutine; done(ok, ...) gets what it returned (or
--                                      false and the error) once, when it has finished. One job a name:
--                                      a new one of the same name drops the old one unfinished. budget:
--                                      this job's own milliseconds a frame (a sum nobody waits for takes
--                                      less of each frame), Job.BUDGET without one.
--   Job.Breathe(tag)                   called from inside fn's sums, between two pieces of work: where the
--                                      slice has had its time, the job stops here until the next frame.
--                                      Outside a job it does nothing - the same code runs whole when it is
--                                      called straight (a slash command, the tests). tag: a word for the
--                                      place, for the record of the longest slices (below).
--   Job.Cancel(name)                   drops a job; abandon() tidies up what it left half done.
--
-- The first slice runs at once, inside Job.Run: a sum that fits one slice is done before Run returns.
-- No slice runs in a fight (the frames are the fight's), nor while the game has no clock to cut by.
--
-- WHERE A JOB MAY BREATHE. The game's Lua is 5.1: a coroutine cannot stop inside pcall / xpcall, inside
-- table.sort's comparison or string.gsub's function - "attempt to yield across metamethod/C-call
-- boundary", and inside a pcall that error is swallowed and the sum goes wrong silently. So Breathe is
-- called only from plain Lua loops with none of those between it and the job's own function (ns.SafeCall,
-- ns.Number, ns.First are pcalls too). The tests run every job under a guard that fails on such a stop
-- (Job.onYield, tests/wowmock.lua).
local _, ns = ...

local Job = { stats = { runs = 0, slices = 0, yields = 0, dropped = 0, failed = 0, most = 0, sum = 0, over = 0 } }
ns.Job = Job

-- THE SLICES WERE FAR TOO LONG (the user, 2026-12-30: "it's still using up a lot of brainpower and sending the
-- game into a slow loop"). His saved file: 33 seconds of sums in 1,193 slices - 28 ms a slice where 6 was
-- meant, one of 198 ms: a slice ends only where the sum calls Breathe, and the sums called it between
-- whole stages. So: the sums breathe between every piece of work now (Loadout.lua, Model.Weights); a slice
-- takes less of a frame; and the longest slices are KEPT with the places they began and ended at, so the
-- next saved file names whatever still runs too long (Job.Report: long, over, sum).
Job.BUDGET = 4 -- milliseconds of a frame a slice may take before it gives the frame back
Job.LONG = 6   -- how many of the longest slices are kept
Job.OVER = 3   -- a slice this many times its budget is counted as one that ran over

local jobs, order = {}, {} -- [name] = job; the names in the order they were started
Job.long = {}              -- the longest slices: { took, job, from, to }
local running              -- the job whose slice is running now
local began                -- the clock when that slice began
local driver               -- the frame whose OnUpdate runs the next slices

local function clock()
    return type(_G.debugprofilestop) == "function" and ns.Number(_G.debugprofilestop) or nil
end

-- Is this code running inside a job's slice?
function Job.Inside()
    return running ~= nil and coroutine.running() == running.co
end

function Job.Breathe(tag)
    if not running or coroutine.running() ~= running.co then
        return
    end
    local now = clock()
    if not now or not began or now - began < (running.budget or Job.BUDGET) then
        return
    end
    running.at = tag or "?" -- (where this slice ends, and the next one begins)
    if Job.onYield then
        Job.onYield(running) -- (the tests: is this a place a 5.1 coroutine may stop at?)
    end
    Job.stats.yields = Job.stats.yields + 1
    coroutine.yield()
end

local function forget(job)
    if jobs[job.name] == job then
        jobs[job.name] = nil
    end
    for index, name in ipairs(order) do
        if name == job.name and not jobs[name] then
            table.remove(order, index)
            break
        end
    end
end

-- one slice of a job; its answer when that was the last one
local function slice(job)
    local before = clock()
    local from = job.at or "start"
    job.at = nil
    running, began = job, before
    local results = { coroutine.resume(job.co) }
    running, began = nil, nil
    Job.stats.slices = Job.stats.slices + 1
    job.slices = job.slices + 1
    local after = clock()
    if before and after then
        local took = after - before
        Job.stats.most = math.max(Job.stats.most, took)
        Job.stats.sum = Job.stats.sum + took
        if took >= Job.OVER * (job.budget or Job.BUDGET) then
            Job.stats.over = Job.stats.over + 1
        end
        -- the longest slices, the longest first: which job, from which place to which ("end": it finished)
        local long = Job.long
        if #long < Job.LONG or took > long[#long].took then
            local entry = { took = took, job = job.name, from = from, to = job.at or "end" }
            local at = #long + 1
            while at > 1 and long[at - 1].took < took do
                at = at - 1
            end
            table.insert(long, at, entry)
            long[Job.LONG + 1] = nil
        end
    end
    if coroutine.status(job.co) ~= "dead" then
        return
    end
    forget(job)
    if job.dropped then
        return
    end
    if results[1] then
        job.done(true, unpack(results, 2))
    else
        Job.stats.failed = Job.stats.failed + 1
        if job.abandon then
            ns.SafeCall(job.abandon)
        end
        -- (the error is the addon's like any other: counted, and shown once)
        ns.SafeCall(error, tostring(results[2]), 0)
        job.done(false, results[2])
    end
end

local function drive()
    if ns.inCombat or not clock() then
        return
    end
    -- one slice a frame, the oldest job first (two jobs never share a frame's budget)
    local name = order[1]
    local job = name and jobs[name] or nil
    if job then
        slice(job)
    end
    if driver and #order == 0 then
        driver:Hide()
    end
end

function Job.Cancel(name)
    local job = jobs[name]
    if not job then
        return false
    end
    job.dropped = true
    forget(job)
    Job.stats.dropped = Job.stats.dropped + 1
    if job.abandon then
        ns.SafeCall(job.abandon)
    end
    return true
end

function Job.Running(name)
    return jobs[name] ~= nil
end

-- any job at all
function Job.Busy()
    return #order > 0
end

function Job.Run(name, fn, done, abandon, budget)
    Job.Cancel(name)
    local job = { name = name, co = coroutine.create(fn), done = done, abandon = abandon, slices = 0,
        budget = type(budget) == "number" and budget > 0 and budget or nil }
    jobs[name] = job
    order[#order + 1] = name
    Job.stats.runs = Job.stats.runs + 1
    slice(job)
    if jobs[name] == job then
        if not driver and type(CreateFrame) == "function" then
            driver = CreateFrame("Frame")
            driver:SetScript("OnUpdate", function()
                ns.SafeCall(drive)
            end)
        end
        if driver then
            driver:Show()
        end
    end
    return job
end

-- the next slice now (the tests; and a caller that cannot wait)
function Job.Step()
    drive()
end

-- for '/ll diag'
function Job.Report()
    local out = { budget = Job.BUDGET, waiting = #order, long = {} }
    for key, value in pairs(Job.stats) do
        out[key] = value
    end
    for index, entry in ipairs(Job.long) do
        out.long[index] = { took = entry.took, job = entry.job, from = entry.from, to = entry.to }
    end
    return out
end
