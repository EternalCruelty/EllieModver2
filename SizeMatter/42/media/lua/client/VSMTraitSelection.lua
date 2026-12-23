require "OptionScreens/CharacterCreationProfession"
local T = require "VSMTraits"
require "VSMTraitIcons"
local P = require "VSMPolicy"
local function available(trait)
    local kind = T.typeKind(trait:getType())
    if not kind then return true end
    if not T.ready then return false end
    local lo, hi = P.characterRange()
    return T.limit(lo, hi, kind) ~= nil
end
local oldEnabled = CharacterCreationProfession.isTraitEnabled
function CharacterCreationProfession:isTraitEnabled(trait)
    return available(trait) and oldEnabled(self, trait)
end
-- Use the vanilla positive-cost list; keep unavailable traits visible in grey.
local oldPopulate = CharacterCreationProfession.populateTraitList
function CharacterCreationProfession:populateTraitList(list)
    T.registerDefinitions()
    oldPopulate(self, list)
    if not T.ready then return end
    for _, id in ipairs({T.POCKET, T.BIGFOOT}) do
        local trait = CharacterTraitDefinition.getCharacterTraitDefinition(id)
        if trait and not self:isTraitExcluded(trait) and not list:contains(trait:getLabel()) then
            local description = trait:getDescription()
            if not available(trait) then description = description .. "\nUnavailable: no overlap with CharacterMinHeight / CharacterMaxHeight." end
            list:addItem(trait:getLabel(), trait, description)
        end
    end
end
local oldAdd = CharacterCreationProfession.addTrait
function CharacterCreationProfession:addTrait(trait)
    if not available(trait) or self:isTraitExcluded(trait) then return end
    -- Refund an independently selected native trait before granting it for free.
    local kind = T.typeKind(trait:getType())
    local granted = kind == "pocket" and CharacterTrait.DEXTROUS or kind == "bigfoot" and CharacterTrait.ALL_THUMBS
    if granted then
        for i = #self.listboxTraitSelected.items, 1, -1 do
            local existing = self.listboxTraitSelected.items[i].item
            if existing:getType() == granted and not self.freeTraits:contains(existing:getLabel()) then
                self:removeTrait(i)
            end
        end
    end
    return oldAdd(self, trait)
end
local oldDraw = CharacterCreationProfession.drawTraitMap
function CharacterCreationProfession.drawTraitMap(list, y, row, alt)
    if available(row.item) then return oldDraw(list, y, row, alt) end
    local text, right = list.drawText, list.drawTextRight
    local ownText, ownRight = rawget(list, "drawText"), rawget(list, "drawTextRight")
    list.drawText = function(self, value, x, at, r, g, b, a, font)
        return text(self, value, x, at, 0.45, 0.45, 0.45, a, font)
    end
    list.drawTextRight = function(self, value, x, at, r, g, b, a, font)
        return right(self, value, x, at, 0.45, 0.45, 0.45, a, font)
    end
    local ok, result = pcall(oldDraw, list, y, row, alt)
    list.drawText, list.drawTextRight = ownText, ownRight
    if not ok then error(result) end
    return result
end

-- Granted native traits cannot be removed separately for a point refund.
local oldRemove = CharacterCreationProfession.removeTrait
function CharacterCreationProfession:removeTrait(index)
    local row = self.listboxTraitSelected:getItem(index)
    if row then
        local id = row.item:getType()
        for _, selected in ipairs(self.listboxTraitSelected.items) do
            local kind = T.typeKind(selected.item:getType())
            if (kind == "pocket" and id == CharacterTrait.DEXTROUS)
                or (kind == "bigfoot" and id == CharacterTrait.ALL_THUMBS) then return end
        end
    end
    return oldRemove(self, index)
end
