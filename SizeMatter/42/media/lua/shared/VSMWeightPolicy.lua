local Morph = require "VSMMorphPolicy"
local M = {}
function M.enabled()
    return SandboxVars and SandboxVars.ViewpointSizeMatters
        and SandboxVars.ViewpointSizeMatters.BodyShapeFromWeight == true
end
function M.validWeight(weight)
    return type(weight) == "number" and weight == weight and weight > 0 and weight <= 1000
end
function M.read(player)
    local nutrition = player and player:getNutrition()
    local weight = nutrition and nutrition:getWeight()
    if M.validWeight(weight) then return weight end
end
-- Smoothstep: 50 kg -> thin, 80 kg -> neutral, 110 kg -> fat.
-- Clamp to the configured range rather than stretching it over these anchors.
function M.target(weight)
    if not M.validWeight(weight) then return nil end
    local t = math.max(0, math.min(1, (weight - 50) / 60))
    return Morph.character(-100 + 200 * t * t * (3 - 2 * t), "BodyShape")
end
-- State is saved alongside the body value so toggling/reconnecting cannot lose
-- the manually chosen shape. One point per update avoids abrupt visual jumps.
function M.update(state, shape, weight, initialize)
    if not M.enabled() then
        if state.active then
            shape = Morph.character(state.manual, "BodyShape")
            state.active, state.manual = nil, nil
        end
        return shape
    end
    local target = M.target(weight)
    if target == nil then return shape end
    if not state.active then
        state.manual = Morph.character(shape, "BodyShape")
        state.active = true
        initialize = true
    end
    if initialize then return target end
    shape = Morph.character(shape, "BodyShape")
    if shape < target then return shape + 1 end
    if shape > target then return shape - 1 end
    return shape
end
return M
