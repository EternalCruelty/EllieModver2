-- EllieOverhaul runtime character model scaling prototype.
-- This is intentionally separate from wardrobe preview zoom.
-- Build 42 runtime behavior (especially attached clothing/accessory scaling) still needs in-game testing.

EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul

EO.Scale = EO.Scale or {}
local Scale = EO.Scale

Scale.value = Scale.value or 1.20
Scale.lastModel = nil

function Scale.apply(npc)
    if not npc then return false end

    local ok, model = pcall(function()
        return npc:getModelInstance()
    end)

    if not ok or not model then return false end

    if model ~= Scale.lastModel then
        local applied = pcall(function()
            model.scale = Scale.value
        end)

        if applied then
            Scale.lastModel = model
            print("[EllieOverhaul] Applied model scale: " .. tostring(Scale.value))
        end

        return applied
    end

    return true
end

Events.OnTick.Add(function()
    local npc = GirlfriendMod
        and GirlfriendMod.GF
        and GirlfriendMod.GF.npc

    if npc and not npc:isDead() then
        Scale.apply(npc)
    else
        Scale.lastModel = nil
    end
end)
