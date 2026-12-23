local getText=require('VSMText').get
local P = require "VSMPolicy"
local prefix = "ViewpointSizeMatters."
local description = "Removes the restriction on setting the sizes of zombies and characters."
local defaults = {ZombieMinHeight=155, ZombieMaxHeight=195, CharacterMinHeight=145, CharacterMaxHeight=220, NPCMinHeight=145, NPCMaxHeight=220}
local function setPresentation(control, fullName, title, tooltip)
    if not control then return end
    control.tooltip = fullName == prefix .. "ZombieDiversity" and {defaultTooltip=tooltip} or tooltip
    local panel = control.parent
    local label = panel and panel.labels and panel.labels[fullName]
    if label then
        label:setNameWithoutMoving(title)
        label.translation = nil
        label.tooltip = tooltip
    end
end
return function(controls)
    if not controls then return end
    local diversity=controls[prefix .. "ZombieDiversity"]
    if diversity and type(diversity.options)=='table' then
        for i=1,4 do diversity.options[i]=getText('Sandbox_ZombieDiversity_option'..i) end
    end
    local function translated(key, fallback)
        local value = getText and getText(key)
        return value and value ~= key and value or fallback
    end
    setPresentation(controls[prefix .. "BodyShapeFromWeight"], prefix .. "BodyShapeFromWeight",
        translated("Sandbox_VSMBodyShapeFromWeight", "Body shape depends on weight"),
        translated("Sandbox_VSMBodyShapeFromWeight_tooltip", "Gradually adjusts body shape to weight within sandbox limits. Height, muscle and weight are unchanged. Disabling restores the manual choice."))
    setPresentation(controls[prefix .. "MuscleFromStrength"], prefix .. "MuscleFromStrength",
        translated("Sandbox_VSMMuscleFromStrength", "Muscularity depends on Strength"),
        translated("Sandbox_VSMMuscleFromStrength_tooltip", "Strength 0-10 sets muscular appearance to 0-100 within sandbox limits. Disabling restores the manual choice."))
    setPresentation(controls[prefix .. "ZombieBodyByProfession"], prefix .. "ZombieBodyByProfession",
        translated("Sandbox_VSMZombieBodyByProfession", "Zombie body shape by profession"),
        translated("Sandbox_VSMZombieBodyByProfession_tooltip", "Outfits bias body types within sandbox limits. Existing zombies update once; disabling keeps saved bodies. Unknown outfits use normal distribution."))
    for full,control in pairs(controls) do
        if type(full)=='string' and full:sub(1,#prefix)==prefix then
            local name=full:sub(#prefix+1)
            local key='Sandbox_'..name
            if name=='FunMode' or name=='BodyShapeFromWeight' or name=='MuscleFromStrength' or name=='ZombieBodyByProfession' or name=='ZombieTombBodies' then key='Sandbox_VSM'..name end
            local title=getText(key)
            local tooltip=getText(key..'_tooltip')
            setPresentation(control,full,title,tooltip)
        end
    end
    local toggle = controls[prefix .. "FunMode"]
    -- Read the unsaved checkbox: SandboxVars still describes the running world.
    local fun = toggle and toggle.selected and toggle.selected[1] == true or false
    setPresentation(toggle, prefix .. "FunMode", "Fun mode", description)
    for name, default in pairs(defaults) do
        local full = prefix .. name
        local control = controls[full]
        local lo, hi = P.bounds(name, fun)
        local tooltip = "Min: " .. tostring(lo) .. " Max: " .. tostring(hi) .. " Default: " .. tostring(default)
        setPresentation(control, full, getText("Sandbox_"..name), tooltip)
        -- The native parser permits the technical integer range in both modes.
        -- Reflect the active gameplay range in the input's validation colour too.
        if control and control.borderColor then
            local value = tonumber(control:getText())
            local valid = P.nonnegative(value) and value >= lo and value <= hi
            control.borderColor.a = valid and 1 or 0.9
            control.borderColor.g = valid and 0.4 or 0
            control.borderColor.b = valid and 0.4 or 0
        end
    end
    for _, kind in ipairs({"Zombie", "Character"}) do
        for _, axis in ipairs({"BodyShape", "Muscular"}) do
            for _, bound in ipairs({"Min", "Max"}) do
                local name = kind .. bound .. axis
                local lo = axis == "BodyShape" and -100 or 0
                local default = bound == "Min" and lo or 100
                setPresentation(controls[prefix .. name], prefix .. name, getText("Sandbox_"..name),
                    "Min: " .. lo .. " Max: 100 Default: " .. default .. ". Body morphs. Existing saved values are preserved.")
            end
        end
    end

end
