require "OptionScreens/CharacterCreationMain"
require "OptionScreens/CoopCharacterCreation"
require "RadioCom/ISUIRadio/ISSliderPanel"
require "ISUI/ISLabel"

VSMCreation = VSMCreation or { pending = {} }
local P = require "VSMPolicy"
local T = require "VSMTraits"
local function creationRange()
    return T.editorRange()
end
local function clampSelected(cm)
    local lo, hi = creationRange()
    if not lo then return nil end
    return math.max(lo, math.min(hi, P.valid(cm) and cm or 175))
end
local HeightSlider = ISSliderPanel:derive("VSMHeightSlider")
function HeightSlider:setCurrentValue(value, silent)
    if self.vsmFixed then value = self.vsmFixed end
    ISSliderPanel.setCurrentValue(self, value, silent)
end
function HeightSlider:render()
    ISSliderPanel.render(self)
    self:drawTextCentre(tostring(self:getCurrentValue()) .. " cm", self.width / 2,
        self.height, 1, 1, 1, 1, UIFont.Small)
end
local function updatePreview(panel, cm)
    local avatar = panel.avatarPanel and panel.avatarPanel.avatarPanel
    if not avatar then return end
    local now = getTimestampMs()
    if panel.vsmPreviewAvatar ~= avatar or not panel.vsmPreviewCm then
        panel.vsmPreviewAvatar, panel.vsmPreviewCm = avatar, cm
    else
        local dt = math.max(0, math.min(100, now - (panel.vsmPreviewTime or now)))
        panel.vsmPreviewCm = panel.vsmPreviewCm + (cm - panel.vsmPreviewCm) * (1 - math.exp(-dt / 80))
        if math.abs(cm - panel.vsmPreviewCm) < 0.01 then panel.vsmPreviewCm = cm end
    end
    panel.vsmPreviewTime = now
    avatar.vsmHeightCm = panel.vsmPreviewCm
end
local function onHeight(panel, cm)
    updatePreview(panel, cm)
end
local previousCreate = CharacterCreationMain.createNameAndGender
function CharacterCreationMain:createNameAndGender()
    previousCreate(self)
    self.vsmEditorStartY=self.yOffset
    local h = self.genderCombo:getHeight()
    local heightLabel = "Height"
    local label = ISLabel:new(0, self.yOffset, h, heightLabel, 1, 1, 1, 1, UIFont.Medium, false)
    self.vsmHeightLabel=label
    label:initialise(); label:instantiate()
    self.characterPanel:addChild(label)
    table.insert(self.characterPanel.repos2Table, label)
    local slider = HeightSlider:new(0, self.yOffset, 160, h, self, onHeight)
    slider:initialise(); slider:instantiate()
    local lo, hi = creationRange()
    if not lo then lo, hi = P.characterRange() end
    -- The vanilla slider divides by (max-min); a fixed range needs a safe track.
    slider.vsmFixed = lo == hi and lo or nil
    slider:setValues(lo, lo == hi and hi + 1 or hi, 1, 5, true)
    slider:setCurrentValue(clampSelected(175) or 175)
    self.vsmHeight = slider
    self.characterPanel:addChild(slider)
    table.insert(self.characterPanel.comboResizeTable, slider)
    table.insert(self.characterPanel.repos3Table, slider)
    self.yOffset = slider:getBottom() + getTextManager():getFontHeight(UIFont.Small) + 8
end
-- Re-read the world settings when reopening the editor (including respawns).
local previousUpdate = CharacterCreationMain.update
function CharacterCreationMain:update()
    previousUpdate(self)
    local slider = self.vsmHeight
    if not slider then return end
    local lo, hi = creationRange()
    if self.playButton then
        if not lo then
            self.playButton:setEnable(false)
            self.playButton.tooltip = "Selected height trait is incompatible with Sandbox Options. Go back and remove it."
            self.vsmBlocked = true
        elseif self.vsmBlocked then
            self.playButton:setEnable(true)
            self.playButton.tooltip = nil
            self.vsmBlocked = nil
        end
    end
    if not lo then return end
    slider.vsmFixed = lo == hi and lo or nil
    slider:setValues(lo, lo == hi and hi + 1 or hi, 1, 5, true)
    slider:setCurrentValue(clampSelected(slider:getCurrentValue()), true)
    updatePreview(self, slider:getCurrentValue())
end
local function remember(panel, index)
    if not panel or not panel.vsmHeight then return end
    local cm = clampSelected(panel.vsmHeight:getCurrentValue())
    if not cm then return end
    VSMCreation.pending[index] = { cm = cm,
        life = tostring(getTimestampMs()) .. ":" .. tostring(ZombRand(1000000000)) .. ":" .. tostring(index) }
end
local previousInit = CharacterCreationMain.initPlayer
function CharacterCreationMain:initPlayer()
    previousInit(self)
    remember(self, 0)
end
local previousCoopInit = CoopCharacterCreation.initPlayer
function CoopCharacterCreation:initPlayer()
    previousCoopInit(self)
    remember(self.charCreationMain, self.playerIndex or 0)
end

-- Keep the new control reachable using the character panel's gamepad navigation.
local previousJoypad = CharacterCreationMainCharacterPanel.loadJoypadButtons
function CharacterCreationMainCharacterPanel:loadJoypadButtons(joypadData)
    previousJoypad(self, joypadData)
    if self.parent.vsmHeight then self:insertNewLineOfButtons(self.parent.vsmHeight) end
end

-- Preserve the vanilla randomizer, then randomize height using inclusive bounds.
local previousOption = CharacterCreationMain.onOptionMouseDown
function CharacterCreationMain:onOptionMouseDown(button, x, y)
    previousOption(self, button, x, y)
    if button and button.internal == "RANDOM" and self.vsmHeight then
        local lo, hi = creationRange()
        if not lo then return end
        self.vsmHeight.vsmFixed = lo == hi and lo or nil
        self.vsmHeight:setValues(lo, lo == hi and hi + 1 or hi, 1, 5, true)
        self.vsmHeight:setCurrentValue(ZombRand(lo, hi + 1))
    end
end
