local P = require 'VSMPolicy'
local Morph = require 'VSMMorphPolicy'
local W = require 'VSMWeightPolicy'
local S = require 'VSMStrengthPolicy'
local Detail=require 'VSMDetails'
local Body=require 'VSMPlayerBody'
local M = {}
M.defaults = {FunMode=false, BodyShapeFromWeight=false, MuscleFromStrength=false,
    HeightLimits=true, ItemsScaleWithHeight=false, ZombieTombBodies=false}
function M.options()
    SandboxVars = SandboxVars or {}
    SandboxVars.ViewpointSizeMatters = SandboxVars.ViewpointSizeMatters or {}
    return SandboxVars.ViewpointSizeMatters
end
function M.snapshot()
    local out,vars={},M.options()
    for k,default in pairs(M.defaults) do
        out[k]=vars[k]; if type(out[k])~='boolean' then out[k]=default end
    end
    return out
end
function M.applyOptions(options)
    local vars=M.options()
    for k in pairs(M.defaults) do if type(options[k])=='boolean' then vars[k]=options[k] end end
end
function M.admin(player)
    if not isClient() and not isServer() then return true end
    return player and player:getAccessLevel() == 'admin'
end
function M.heightRange(player)
    if M.snapshot().HeightLimits == false then return 1,P.MAX_CM end
    local lo,hi=P.characterRange()
    return require('VSMTraits').limit(lo,hi,require('VSMTraits').kind(player))
end
function M.edit(player, values, record)
    if not player or player:isDead() or type(values)~='table' then return false end
    local d=player:getModData()
    local changed=false
    if P.nonnegative(values.height) and values.height>0 then
        local lo,hi=M.heightRange(player)
        if lo then
            local value=math.max(lo,math.min(hi,values.height))
            d[P.KEY]=value;if record then record.cm=value end;changed=true
        end
    end
    if not W.enabled() and Morph.valid(values.shape,-100,100) then
        local value=Morph.character(values.shape,'BodyShape')
        local state=record and record.weightState or d.VSM_WeightState
        if state then state.active=nil;state.manual=nil end
        d.VSM_BodyShape=value;if record then record.shape=value end;changed=true
    end
    if not S.enabled() and Morph.valid(values.muscle,0,100) then
        local value=Morph.character(values.muscle,'Muscular')
        local state=record and record.strengthState or d.VSM_StrengthState
        if state then state.active=nil;state.manual=nil end
        d.VSM_Muscular=value;if record then record.muscle=value end;changed=true
    end
    if type(values.details)=='string' then
        local value=Detail.normalize(values.details);d[Detail.KEY]=value
        if record then record.details=value end;changed=true
    end
    local model=Body.normalize(values.bodyModel)
    if model then Body.apply(player,model);if record then record.bodyModel=model end;changed=true end
    return changed
end
-- Called when limits are enabled, using the server record when present.
function M.enforceHeight(player, record)
    if not player or player:isDead() then return false end
    local lo,hi=M.heightRange(player)
    -- Conflicting trait/sandbox ranges have no valid height to assign.
    if not lo then return false end
    local current=record and record.cm or player:getModData()[P.KEY]
    if not P.nonnegative(current) then return false end
    local bounded=math.max(lo,math.min(hi,current))
    if bounded==current then return false end
    return M.edit(player,{height=bounded},record)
end
function M.items(player)
    if player then player:getModData().VSM_ItemsScaleWithHeight=M.snapshot().ItemsScaleWithHeight end
end
-- Server/SP only. Store only explicitly changed switches, preserving sandbox defaults.
function M.saveOption(key,value)
    if M.defaults[key]==nil or type(value)~='boolean' then return false end
    ModData.getOrCreate('VSM_ControlOptions_v1')[key]=value
    M.options()[key]=value
    return true
end
function M.load()
    if not isClient() then M.applyOptions(ModData.getOrCreate('VSM_ControlOptions_v1')) end
end
return M
