-- Use separate, physically 18x18 textures for vanilla trait list rendering.
local T = require "VSMTraits"
local icons
local warned = false
local function applyIcons()
    local ok, err = pcall(function()
        if not icons then
            local pocket = getTexture("media/textures/VSM_Pocket.png")
            local bigfoot = getTexture("media/textures/VSM_Bigfoot.png")
            if not pocket or not bigfoot then return end
            -- Physical PNG dimensions also fix getWidthOrig/getHeightOrig used
            -- by vanilla UI; resizing atlas regions changed only some dimensions.
            for _, icon in ipairs({pocket, bigfoot}) do
                assert(icon:getWidth() == 18 and icon:getHeight() == 18, "invalid trait icon size")
            end
            icons = {pocket, bigfoot}
        end
        for i, id in ipairs({T.POCKET, T.BIGFOOT}) do
            local definition = CharacterTraitDefinition.getCharacterTraitDefinition(id)
            if definition then definition:setTexture(icons[i]) end
        end
    end)
    if not ok and not warned then
        warned = true
        print("[VSM Traits] icon load failed: " .. tostring(err))
    end
end
local previous = T.registerDefinitions
function T.registerDefinitions()
    local ready = previous()
    if ready then applyIcons() end
    return ready
end
-- Definitions may already exist at boot, or be recreated on entering the editor.
Events.OnGameBoot.Add(applyIcons)
return applyIcons
