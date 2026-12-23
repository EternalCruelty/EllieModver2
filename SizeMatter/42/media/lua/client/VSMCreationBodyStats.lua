-- Match the supplied B42 profession screen: sum trait/profession XP boosts,
-- not a possibly stale display list. Never construct or mutate an IsoPlayer.
local M = {}
local weights = { veryunderweight = 60, underweight = 70, overweight = 95, obese = 105 }
-- B42 metabolism choices, distinct from the resulting weight-status traits.
local metabolism = { weightgain = 93, slowmetabolism = 93, weightloss = 70, fastmetabolism = 70 }
local function traitWeight(trait)
    if not CharacterTrait then return nil, nil end
    -- Compare the game's actual trait objects. getName() formatting is not a
    -- stable identifier across B42 builds/translations/modded definitions.
    for key, value in pairs({VERY_UNDERWEIGHT=60, UNDERWEIGHT=70, OVERWEIGHT=95, OBESE=105}) do
        if CharacterTrait[key] and trait == CharacterTrait[key] then return value, nil end
    end
    if CharacterTrait.WEIGHT_GAIN and trait == CharacterTrait.WEIGHT_GAIN then return nil, 93 end
    if CharacterTrait.WEIGHT_LOSS and trait == CharacterTrait.WEIGHT_LOSS then return nil, 70 end
end
local function number(value)
    if type(value) == "number" then return value end
    if value and value.intValue then return value:intValue() end
    return tonumber(value)
end
local function isStrength(perk)
    return Perks and (perk == Perks.Strength or tostring(perk) == tostring(Perks.Strength))
end
function M.read()
    local panel = MainScreen and MainScreen.instance and MainScreen.instance.charCreationProfession
    if not panel then panel = CharacterCreationProfession and CharacterCreationProfession.instance end
    local weight, strength, metabolicWeight = 80, 5, nil
    if not panel then return weight, strength end
    local definitionsAvailable = false
    local names = {}
    local function boosts(definition)
        if not definition or not definition.getXpBoosts then return end
        local map = definition:getXpBoosts()
        if not map or not transformIntoKahluaTable then return end
        definitionsAvailable = true
        for perk, level in pairs(transformIntoKahluaTable(map)) do
            if isStrength(perk) then strength = strength + (number(level) or 0) end
        end
    end
    local selected = panel.listboxTraitSelected
    -- Vanilla uses pairs: do not silently ignore sparse/zero-indexed modded lists.
    for _, row in pairs(selected and selected.items or {}) do
        local definition = row.item
        boosts(definition)
        local trait = definition and definition:getType()
        local typedWeight, typedMetabolism = traitWeight(trait)
        if typedWeight then weight = typedWeight end
        if typedMetabolism then metabolicWeight = typedMetabolism end
        local name = trait and trait:getName()
        names[#names + 1] = tostring(name)
        if name then
            name = tostring(name):match("([^:./]+)$"):lower():gsub("[^a-z]", "")
            if weights[name] then weight = weights[name] end
            if metabolism[name] then metabolicWeight = metabolism[name] end
        end
    end
    boosts(panel.profession)
    if not definitionsAvailable then
        local skills = panel.listboxXpBoost
        for _, row in pairs(skills and skills.items or {}) do
            local item = row.item
            if item and isStrength(item.perk) then
                strength = number(item.level) or 5
                break
            end
        end
    end
    table.sort(names)
    return metabolicWeight or weight, math.max(0, math.min(10, strength)), table.concat(names, ",")
end
return M
