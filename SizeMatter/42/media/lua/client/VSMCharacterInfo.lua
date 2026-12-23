local getText=require('VSMText').get
require "XpSystem/ISUI/ISCharacterScreen"
local P = require "VSMPolicy"

local originalRender = ISCharacterScreen.render

-- Insert read-only height after weight, retaining the vanilla renderer and
-- other mods' existing render hooks. Move the remaining text AND its controls.
function ISCharacterScreen:render()
    for child, y in pairs(self.vsmOriginalChildY or {}) do child:setY(y) end
    self.vsmOriginalChildY = {}
    local fontHeight = getTextManager():getFontHeight(UIFont.Small)
    local spacing = fontHeight + 4
    local reserve = spacing
    if self.vsmLiveHeight then self.vsmLiveHeight:setVisible(false) end
    if self.vsmHeightLimits then self.vsmHeightLimits:setVisible(false) end
    local cm = self.char and self.char:getModData()[P.KEY]
    if self.avatarPanel and P.nonnegative(cm) then self.avatarPanel.vsmHeightCm = cm end
    local weightY
    local originals, own = {}, {}
    for _, name in ipairs({ "drawText", "drawTextRight", "drawTexture", "drawRect", "drawRectBorder", "setHeightAndParentHeight" }) do
        originals[name], own[name] = self[name], rawget(self, name)
    end
    local function shifted(y)
        return weightY and y >= weightY + fontHeight and y + reserve or y
    end
    self.drawTextRight = function(panel, text, x, y, ...)
        if not weightY and text == getText("IGUI_char_Weight") then
            weightY = y
            local cm = panel.char and panel.char:getModData()[P.KEY]
            originals.drawTextRight(panel, "Height:", x, y + spacing, 1, 1, 1, 1, UIFont.Small)
            originals.drawText(panel, P.nonnegative(cm) and tostring(cm) or "--", x + 10,
                y + spacing, 1, 1, 1, 0.5, UIFont.Small)
        end
        return originals.drawTextRight(panel, text, x, shifted(y), ...)
    end
    self.drawText = function(panel, text, x, y, ...)
        return originals.drawText(panel, text, x, shifted(y), ...)
    end
    self.drawTexture = function(panel, texture, x, y, ...)
        return originals.drawTexture(panel, texture, x, shifted(y), ...)
    end
    for _, name in ipairs({"drawRect", "drawRectBorder"}) do
        local draw = originals[name]
        if draw then
            self[name] = function(panel, x, y, width, height, ...)
                return draw(panel, x, shifted(y), width, height, ...)
            end
        end
    end
    self.setHeightAndParentHeight = function(panel, height)
        return originals.setHeightAndParentHeight(panel, height + (weightY and reserve or 0))
    end
    local ok, err = pcall(originalRender, self)
    for name in pairs(originals) do self[name] = own[name] end
    if not ok then error(err) end
    if weightY then
        for _, child in pairs(self:getChildren()) do
            if child ~= self.avatarPanel and child ~= self.vsmLiveHeight and child ~= self.vsmHeightLimits and child:getY() >= weightY + fontHeight then
                self.vsmOriginalChildY[child] = child:getY()
                child:setY(child:getY() + reserve)
            end
        end

    end
end
