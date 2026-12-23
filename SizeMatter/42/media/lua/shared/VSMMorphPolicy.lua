local ALife = require "VSMALife"
local Profession = require "VSMZombieProfession"
local Performance = require "VSMZombiePerformance"
local M = {}
function M.valid(n, lo, hi)
    return type(n) == "number" and n == n and n >= lo and n <= hi and n == math.floor(n)
end
function M.clamp(n, lo, hi)
    n = tonumber(n)
    if not n or n ~= n or n == math.huge or n == -math.huge then n = 0 end
    return math.max(lo, math.min(hi, math.floor(n + 0.5)))
end
function M.range(kind, axis)
    local absoluteMin = axis == "BodyShape" and -100 or 0
    local vars = SandboxVars and SandboxVars.ViewpointSizeMatters or {}
    local low = vars[kind .. "Min" .. axis]
    local high = vars[kind .. "Max" .. axis]
    if low == nil then low = absoluteMin end
    if high == nil then high = 100 end
    low, high = M.clamp(low, absoluteMin, 100), M.clamp(high, absoluteMin, 100)
    if low > high then low, high = high, low end
    return low, high
end
function M.character(n, axis)
    local lo, hi = M.range("Character", axis)
    return M.clamp(n, lo, hi)
end
-- ISSliderPanel divides by max-min. A fixed range must still have a safe track.
function M.slider(slider, axis, value)
    local lo, hi = M.range("Character", axis)
    slider:setValues(lo, lo == hi and hi + 1 or hi, 1, 10, true)
    -- B42 setCurrentValue returns immediately when disabled, including silent
    -- programmatic updates. Unlock only for this synchronous assignment; callers
    -- reapply automatic-mode locks and fixed ranges remain locked below.
    slider.disabled = false
    slider:setCurrentValue(M.clamp(value, lo, hi), true)
    slider.disabled = lo == hi
end
function M.assignZombie(zombie)
    local npcHeight = ALife.assign(zombie)
    if npcHeight ~= nil then return npcHeight end
    if not Performance.enabled() then return nil end
    local profileHeight = Performance.assign(zombie)
    if profileHeight ~= nil then return profileHeight end
    if not zombie or zombie:getPersistentOutfitID() == 0 then return end
    local data = zombie:getModData()
    local id = zombie:getPersistentOutfitID()
    if id < 0 then id = id + 4294967296 end
    if math.floor(id / 32768) % 2 == 1 then id = id - 32768 end -- fallen hat is not a new zombie
    local token = tostring(id) .. (zombie:isFemale() and ":F" or ":M")
    local saved = data.VSM_MorphZombieToken == token and M.valid(data.VSM_BodyShape, -100, 100)
        and M.valid(data.VSM_Muscular, 0, 100)
    local byProfession = Profession.enabled()
    if saved and (not byProfession or data.VSM_ProfessionMorphToken == token) then return end
    local profile, ready
    if byProfession then
        profile, ready = Profession.profile(zombie)
        if saved and not ready then return end
    end
    local seed = ((id + 104729) % 2147483646) + 1
    for i = 1, 3 do seed = (seed * 48271) % 2147483647 end
    -- Sixteen deterministic pairs share meshes across a crowd. Each endpoint is
    -- reachable; never allocate one expensive geometry variant per individual.
    local slot = math.floor(seed / 2147483647 * 16)
    if byProfession and ready then slot = Profession.slot(profile, seed, slot) end
    local lo, hi = M.range("Zombie", "BodyShape")
    data.VSM_BodyShape = lo + math.floor((hi - lo) * slot / 15 + 0.5)
    lo, hi = M.range("Zombie", "Muscular")
    data.VSM_Muscular = lo + math.floor((hi - lo) * ((slot * 7 + 3) % 16) / 15 + 0.5)
    data.VSM_MorphZombieToken = token
    if byProfession and ready then
        data.VSM_ProfessionMorphToken = token
        data.VSM_MorphProfession = profile
    elseif not saved then
        data.VSM_ProfessionMorphToken = nil
        data.VSM_MorphProfession = nil
    end
    if not M.reportedAssignment then
        M.reportedAssignment = true
        print("[Size Matter] Zombie body assigned: shape=" .. tostring(data.VSM_BodyShape)
            .. ", muscle=" .. tostring(data.VSM_Muscular))
    end
end
return M
