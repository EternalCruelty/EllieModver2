-- Outfits indicate likely occupations, not actual survivor professions.
-- Exact names avoid treating costumes (FiremanStripper, etc.) as uniforms.
local M = {}
local profiles = {
    physical = {shape=0, muscle=80},
    athletic = {shape=-15, muscle=85},
    active = {shape=0, muscle=65},
    civilian = {shape=0, muscle=35},
}
local outfits = {
    Fireman="physical", ConstructionWorker="physical", Mechanic="physical",
    FitnessInstructor="athletic", ArmyInstructor="athletic",
    ArmyCamoGreen="active", ArmyCamoDesert="active", Police="active",
    PoliceState="active", Ranger="active", Farmer="active",
    OfficeWorker="civilian", OfficeWorkerSkirt="civilian", Doctor="civilian", Nurse="civilian",
}
function M.enabled()
    return SandboxVars and SandboxVars.ViewpointSizeMatters
        and SandboxVars.ViewpointSizeMatters.ZombieBodyByProfession == true
end
function M.profile(zombie)
    if not zombie.getOutfitName then return "unknown", true end
    local name = zombie:getOutfitName()
    if not name or name == "" then return nil, false end -- outfit not loaded yet
    return outfits[name] or "unknown", true
end
function M.slot(profile, seed, fallback)
    local p = profiles[profile]
    if not p then return fallback end
    -- Reweight the same 16 existing mesh pairs; do not expand the GPU cache.
    -- A minimum weight of 1 keeps every body type possible for every job.
    local weights, total = {}, 0
    for slot=0,15 do
        local shape = -100 + 200 * slot / 15
        local muscle = 100 * ((slot * 7 + 3) % 16) / 15
        local proximity = math.max(0, 1 - math.abs(shape-p.shape)/120)
            * math.max(0, 1 - math.abs(muscle-p.muscle)/75)
        local w = 1 + math.floor(20 * proximity)
        weights[slot], total = w, total + w
    end
    local pick = math.floor(seed / 2147483647 * total)
    for slot=0,15 do
        pick = pick - weights[slot]
        if pick < 0 then return slot end
    end
    return fallback
end
return M
