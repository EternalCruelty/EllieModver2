local ALife = require "VSMALife"
local Performance = require "VSMZombiePerformance"
local M = {}
M.KEY = "ZomboidTest1_HeightCm_v1"
M.LIFE = "VSM_PlayerLife_v2"
M.MODULE = "ViewpointSizeMatters"
-- Leave one signed-int value for ZombRand's exclusive upper endpoint.
M.MAX_CM = 2147483646
function M.funMode()
    return SandboxVars and SandboxVars.ViewpointSizeMatters and SandboxVars.ViewpointSizeMatters.FunMode == true or false
end
function M.nonnegative(n)
    return type(n) == "number" and n == math.floor(n) and n >= 0 and n <= M.MAX_CM
end
function M.valid(n)
    return M.nonnegative(n) and (M.funMode() or (n >= 145 and n <= 220))
end
function M.bounds(name, fun)
    if fun then return 0, M.MAX_CM end
    if name == "ZombieMinHeight" or name == "ZombieMaxHeight" then return 155, 195 end
    return 145, 220
end
local function setting(value, fallback, lo, hi)
    if not M.nonnegative(value) then return fallback end
    return math.max(lo, math.min(hi, value))
end
function M.characterRange()
    local options = SandboxVars and SandboxVars.ViewpointSizeMatters or {}
    local minimum, maximum = M.bounds("CharacterMinHeight", M.funMode())
    local lo = setting(options.CharacterMinHeight, 145, minimum, maximum)
    local hi = setting(options.CharacterMaxHeight, 220, minimum, maximum)
    return math.min(lo, hi), math.max(lo, hi)
end
function M.clampCharacter(cm)
    local lo, hi = M.characterRange()
    return math.max(lo, math.min(hi, M.nonnegative(cm) and cm or 175))
end
function M.traitHeight(cm, player)
    local T = require "VSMTraits"
    local lo, hi = M.characterRange()
    lo, hi = T.limit(lo, hi, T.kind(player))
    if not lo then return nil end
    return math.max(lo, math.min(hi, M.nonnegative(cm) and cm or 175))
end
function M.zombieValid(n)
    return M.nonnegative(n) and (M.funMode() or (n >= 155 and n <= 195))
end
function M.range()
    local options = SandboxVars and SandboxVars.ViewpointSizeMatters or {}
    local minimum, maximum = M.bounds("ZombieMinHeight", M.funMode())
    local lo = setting(options.ZombieMinHeight, 155, minimum, maximum)
    local hi = setting(options.ZombieMaxHeight, 195, minimum, maximum)
    return math.min(lo, hi), math.max(lo, hi)
end
-- Both SP and host/admin settings use this after reading their checkbox/entries.
function M.normalizeOptions(options)
    local prefix = "ViewpointSizeMatters."
    local toggle = options:getOptionByName(prefix .. "FunMode")
    local fun = toggle and toggle:getValue() == true
    for _, name in ipairs({"ZombieMinHeight", "ZombieMaxHeight", "CharacterMinHeight", "CharacterMaxHeight", "NPCMinHeight", "NPCMaxHeight"}) do
        local option = options:getOptionByName(prefix .. name)
        if option then
            local lo, hi = M.bounds(name, fun)
            option:setValue(math.max(lo, math.min(hi, option:getValue())))
        end
    end
end
function M.token(zombie)
    local id = zombie:getPersistentOutfitID()
    -- Remove the fallen-hat bit without depending on a bitwise Lua library.
    if id < 0 then id = id + 4294967296 end
    if math.floor(id / 32768) % 2 == 1 then id = id - 32768 end
    return tostring(id) .. (zombie:isFemale() and ":F" or ":M"), id
end
local cache = {}
function M.sample(zombie, lo, hi)
    if M.funMode() then
        -- No table or loop proportional to a potentially huge configured interval.
        local _, id = M.token(zombie)
        local seed = (id % 2147483646) + 1
        for i = 1, 3 do seed = (seed * 16807) % 2147483647 end
        local q = seed / 2147483647
        -- Mirrored triangular distributions keep women shorter on average.
        q = zombie:isFemale() and (1 - math.sqrt(1 - q)) or math.sqrt(q)
        return math.min(hi, lo + math.floor(q * (hi - lo + 1)))
    end
    local female = zombie:isFemale()
    local key = tostring(lo) .. ":" .. tostring(hi) .. (female and ":F" or ":M")
    local weights = cache[key]
    if not weights then
        weights = { total = 0 }
        local mean = female and 168 or 182
        for cm = lo, hi do
            local x = (cm - mean) / 6
            weights.total = weights.total + math.exp(-0.5 * x * x)
            weights[cm] = weights.total
        end
        cache[key] = weights
    end
    local _, id = M.token(zombie)
    -- Park-Miller arithmetic stays exactly representable in Lua doubles.
    local seed = (id % 2147483646) + 1
    for i = 1, 3 do seed = (seed * 16807) % 2147483647 end
    local draw = (seed / 2147483647) * weights.total
    for cm = lo, hi do if draw < weights[cm] then return cm end end
    return hi
end
function M.assignZombie(zombie)
    local npcHeight = ALife.assign(zombie)
    if npcHeight ~= nil then return npcHeight end
    if not Performance.enabled() then return nil end
    local profileHeight = Performance.assign(zombie)
    if profileHeight ~= nil then return profileHeight end
    -- Dedicated servers can have an outfit ID without initializing its visual model.
    -- Never gate authoritative assignment on the client-side dressing flag.
    if zombie:getPersistentOutfitID() == 0 then return nil end
    local data = zombie:getModData()
    local lo, hi = M.range()
    local cm = data[M.KEY]
    if not M.valid(cm) then
        local legacy = data.ZomboidTest1_ZombieHeight
        cm = type(legacy) == "table" and legacy.schema == 1 and legacy.cm or nil
        if not M.valid(cm) then cm = M.sample(zombie, lo, hi) end
    end
    cm = math.max(lo, math.min(hi, cm))
    data[M.KEY] = cm
    return cm
end
return M
