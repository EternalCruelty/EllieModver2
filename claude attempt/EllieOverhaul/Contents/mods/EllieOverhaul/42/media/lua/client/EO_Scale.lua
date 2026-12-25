-- EllieOverhaul runtime character scaling.
-- The previous prototype attempted to assign model.scale on a Java model instance.
-- Build 42 does not expose that property as a writable Lua table field. Do not poll
-- OnTick or retry the unsupported assignment; this was generating an error every frame.
-- Height/body-shape integration should be handled by the Size Matters adapter instead.

EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul
EO.Scale = EO.Scale or {}
local Scale = EO.Scale

Scale.enabled = false

function Scale.apply(npc)
    -- Runtime model scaling is intentionally disabled until a supported API is used.
    return false
end
