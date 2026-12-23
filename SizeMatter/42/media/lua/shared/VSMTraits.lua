local M = {}
M.POCKET_ID = "viewpointsizematters:pocket_sized"
M.BIGFOOT_ID = "viewpointsizematters:bigfoot"
local warned = {}
local function report(stage, err)
    if warned[stage] then return end
    warned[stage] = true
    print("[VSM Traits] " .. stage .. " failed; height traits disabled: " .. tostring(err))
end
local function resolveTypes()
    local ok, err = pcall(function()
        M.POCKET = CharacterTrait.get(ResourceLocation.of(M.POCKET_ID))
        M.BIGFOOT = CharacterTrait.get(ResourceLocation.of(M.BIGFOOT_ID))
        assert(M.POCKET and M.BIGFOOT, "height trait registry entries are missing")
    end)
    if not ok then
        M.POCKET, M.BIGFOOT = nil, nil
        report("type lookup", err)
    end
    return ok
end
resolveTypes()

function M.kind(character)
    if not character or not M.POCKET or not M.BIGFOOT then return nil end
    local pocket, big = character:hasTrait(M.POCKET), character:hasTrait(M.BIGFOOT)
    if pocket and big then return "conflict" end
    return pocket and "pocket" or big and "bigfoot" or nil
end
function M.typeKind(traitType)
    if not traitType then return nil end
    return traitType == M.POCKET and "pocket" or traitType == M.BIGFOOT and "bigfoot" or nil
end
function M.limit(lo, hi, kind)
    if kind == "pocket" then hi = math.min(hi, 163)
    elseif kind == "bigfoot" then lo = math.max(lo, 195)
    elseif kind == "conflict" then return nil, nil end
    if lo > hi then return nil, nil end
    return lo, hi
end
function M.editorKind()
    local panel = CharacterCreationProfession and CharacterCreationProfession.instance
    if not panel or not panel.listboxTraitSelected then return nil end
    local kind
    for _, row in ipairs(panel.listboxTraitSelected.items) do
        local selected = M.typeKind(row.item:getType())
        if selected then
            if kind and kind ~= selected then return "conflict" end
            kind = selected
        end
    end
    return kind
end
function M.editorRange()
    local lo, hi = require("VSMPolicy").characterRange()
    return M.limit(lo, hi, M.editorKind())
end

-- The constructor translates its arguments. Pass safe literal names and an empty
-- description; setDescription stores display text directly, including percent signs.
local function registerDefinitions()
    if not CharacterTraitDefinition.getCharacterTraitDefinition(M.POCKET) then
        local definition = CharacterTraitDefinition.addCharacterTraitDefinition(M.POCKET, "Pocket-sized", 1,
            "", false, false)
        definition:addXPBoost(Perks.Strength, -2)
        definition:addGrantedTrait(CharacterTrait.DEXTROUS)
    end
    if not CharacterTraitDefinition.getCharacterTraitDefinition(M.BIGFOOT) then
        local definition = CharacterTraitDefinition.addCharacterTraitDefinition(M.BIGFOOT, "Bigfoot", 1,
            "", false, false)
        definition:addXPBoost(Perks.Strength, 3)
        definition:addGrantedTrait(CharacterTrait.ALL_THUMBS)
    end
    CharacterTraitDefinition.getCharacterTraitDefinition(M.POCKET):setDescription("Your maximum height is 163 cm.\nAdd perk \"Dextrous\"\nStealth +30%\nNoise level -40%\nInventory size -10%\nAttack radius -15%\nStrength -2")
    CharacterTraitDefinition.getCharacterTraitDefinition(M.BIGFOOT):setDescription("Your minimum height is 195 cm\nInventory size +15%\nAttack radius +20%\nStrength +3\nAdd perk \"All Thumbs\"\nNoise level +30%\nStealth -35%")
    CharacterTraitDefinition.setMutualExclusive(M.POCKET, M.BIGFOOT)
    CharacterTraitDefinition.setMutualExclusive(M.POCKET, CharacterTrait.ALL_THUMBS)
    CharacterTraitDefinition.setMutualExclusive(M.BIGFOOT, CharacterTrait.DEXTROUS)
end
function M.registerDefinitions()
    M.ready = false
    if not resolveTypes() then return false end
    local ok, err = pcall(registerDefinitions)
    if not ok then report("definition initialization", err) end
    M.ready = ok
    return ok
end
Events.OnGameBoot.Add(M.registerDefinitions)
return M
