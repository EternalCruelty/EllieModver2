local W = require "VSMWeightPolicy"
local S = require "VSMStrengthPolicy"
local Controls = require "VSMControls"
local loaded=false
local ready = setmetatable({}, {__mode = "k"})
local last = 0
local function apply(player)
    if isClient() or isServer() or not player or player:isDead() then return end
    if not loaded then Controls.load(); loaded=true end
    Controls.items(player)
    local data = player:getModData()
    if W.enabled() or data.VSM_WeightState then
        data.VSM_WeightState = data.VSM_WeightState or {}
        local weight = W.enabled() and W.read(player) or nil
        data.VSM_BodyShape = W.update(data.VSM_WeightState, data.VSM_BodyShape, weight, not ready[player])
        if weight then ready[player] = true end
    end
    if S.enabled() or data.VSM_StrengthState then
        data.VSM_StrengthState = data.VSM_StrengthState or {}
        data.VSM_Muscular = S.update(data.VSM_StrengthState, data.VSM_Muscular, S.enabled() and S.read(player) or nil)
    end
end
-- Loaded after VSMMorphCreation: the manual selection is already saved.
Events.OnCreatePlayer.Add(function(index, player) apply(player) end)
Events.OnTick.Add(function()
    if isClient() or isServer() then return end
    local now = getTimestampMs()
    if now - last < 1000 then return end
    last = now
    for i = 0, getNumActivePlayers() - 1 do apply(getSpecificPlayer(i)) end
end)
