-- A registry error must not abort the rest of game startup.
local ok, err = pcall(function()
    CharacterTrait.register("viewpointsizematters:pocket_sized")
    CharacterTrait.register("viewpointsizematters:bigfoot")
end)
if not ok then print("[VSM Traits] registry initialization failed: " .. tostring(err)) end
