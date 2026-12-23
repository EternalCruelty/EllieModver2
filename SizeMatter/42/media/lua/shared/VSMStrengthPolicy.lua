local Morph = require "VSMMorphPolicy"
local M = {}
function M.enabled()
    return SandboxVars and SandboxVars.ViewpointSizeMatters
        and SandboxVars.ViewpointSizeMatters.MuscleFromStrength == true
end
function M.read(player)
    local level = player and player:getPerkLevel(Perks.Strength)
    if type(level) == "number" and level == math.floor(level) and level >= 0 and level <= 10 then return level end
end
function M.update(state, muscle, level)
    if not M.enabled() then
        if state.active then
            muscle = Morph.character(state.manual, "Muscular")
            state.active, state.manual = nil, nil
        end
        return muscle
    end
    if type(level) ~= "number" or level ~= math.floor(level) or level < 0 or level > 10 then return muscle end
    if not state.active then
        state.manual = Morph.character(muscle, "Muscular")
        state.active = true
    end
    return Morph.character(level * 10, "Muscular")
end
return M
