local getText=require('VSMText').get
require "VSMCreation"
require "VSMCharacterInfo"
require "ISUI/ISLabel"
require "ISUI/ISComboBox"
require "RadioCom/ISUIRadio/ISSliderPanel"
VSMMorphCreation = VSMMorphCreation or { pending = {} }
local M = VSMMorphCreation
local Detail=require 'VSMDetails'
local Body=require "VSMPlayerBody"
local Policy = require "VSMMorphPolicy"
local Weight = require "VSMWeightPolicy"
local Strength = require "VSMStrengthPolicy"
local CreationStats = require "VSMCreationBodyStats"
local function hasUI() return not isServer() end
local function bounded(n, lo, hi)
    n = tonumber(n)
    if not n or n ~= n or n == math.huge or n == -math.huge then return 0 end
    return math.max(lo, math.min(hi, math.floor(n + 0.5)))
end
local Slider = ISSliderPanel:derive("VSMMorphCreationSlider")
function Slider:render()
    ISSliderPanel.render(self)
    self:drawTextCentre(tostring(self:getCurrentValue()), self.width / 2, self.height, 1, 1, 1, 1, UIFont.Small)
end
local function previewAxis(panel, slider, axis, automatic, value, backup)
    if automatic then
        if panel[backup] == nil then panel[backup] = Policy.character(slider:getCurrentValue(), axis) end
        Policy.slider(slider, axis, value)
        slider.disabled = true
    elseif panel[backup] ~= nil then
        Policy.slider(slider, axis, panel[backup])
        panel[backup] = nil
    end
end
function M.preview(panel)
    local avatar = panel.avatarPanel and panel.avatarPanel.avatarPanel
    if not avatar then return end
    if not hasUI() or not panel.vsmShape or not panel.vsmMuscle then
        avatar.vsmBodyShape = nil; avatar.vsmMuscular = nil; avatar.vsmMorphFemale = nil
        return
    end
    local weight, strength, traits = CreationStats.read()
    previewAxis(panel, panel.vsmShape, "BodyShape", Weight.enabled(), Weight.target(weight), "vsmManualShape")
    previewAxis(panel, panel.vsmMuscle, "Muscular", Strength.enabled(), strength * 10, "vsmManualMuscle")
    avatar.vsmDetails=panel.vsmDetails or Detail.ZERO
    avatar.vsmBodyShape = Policy.character(panel.vsmShape:getCurrentValue(), "BodyShape")
    avatar.vsmMuscular = Policy.character(panel.vsmMuscle:getCurrentValue(), "Muscular")
    local signature = table.concat({tostring(Weight.enabled()), tostring(Strength.enabled()),
        tostring(weight), tostring(strength), tostring(avatar.vsmBodyShape), tostring(avatar.vsmMuscular), traits or ""}, "|")
    if panel.vsmPreviewDiagnostic ~= signature then
        panel.vsmPreviewDiagnostic = signature
        print("[Size Matter] Creation preview 0.3.10: weightMode=" .. tostring(Weight.enabled())
            .. ", strengthMode=" .. tostring(Strength.enabled()) .. ", weight=" .. tostring(weight)
            .. ", strength=" .. tostring(strength) .. ", shape=" .. tostring(avatar.vsmBodyShape)
            .. ", muscle=" .. tostring(avatar.vsmMuscular) .. ", traits=" .. (traits or ""))
    end
    local desc = MainScreen.instance and MainScreen.instance.desc
    avatar.vsmMorphFemale = desc and desc:isFemale() or false
end
local function changed(panel) M.preview(panel) end
local function addSlider(panel, title, lo, hi, hint)
    panel.vsmLegacyLabels=panel.vsmLegacyLabels or {}
    local h = panel.genderCombo:getHeight()
    local label = ISLabel:new(0, panel.yOffset, h, title, 1, 1, 1, 1, UIFont.Medium, false)
    table.insert(panel.vsmLegacyLabels,label)
    label:initialise(); label:instantiate(); panel.characterPanel:addChild(label)
    table.insert(panel.characterPanel.repos2Table, label)
    local slider = Slider:new(0, panel.yOffset, 160, h, panel, changed)
    slider:initialise(); slider:instantiate(); slider:setValues(lo, hi, 1, 10, true)
    slider:setCurrentValue(0, true); slider.tooltip = hint
    panel.characterPanel:addChild(slider)
    table.insert(panel.characterPanel.comboResizeTable, slider)
    table.insert(panel.characterPanel.repos3Table, slider)
    panel.yOffset = slider:getBottom() + getTextManager():getFontHeight(UIFont.Small) + 8
    return slider
end
local function bodyPreview(panel)
    if not panel.vsmBodyModel then return end
    local avatar=panel.avatarPanel and panel.avatarPanel.avatarPanel
    local desc=MainScreen.instance and MainScreen.instance.desc
    if not avatar or not desc then return end
    local choice=panel.vsmBodyModel.selected==2 and 'tomb' or 'original'
    avatar.vsmBodyModel=choice
    local state=VSMPlayerBodyState or {}
    local ready=desc:isFemale() and state.readyFemale or not desc:isFemale() and state.readyMale
    local signature=choice..':'..tostring(desc)..':'..tostring(desc:isFemale())..':'..tostring(ready)
    if panel.vsmBodyPreviewSignature~=signature or panel.vsmBodyPreviewAvatar~=avatar then
        panel.vsmBodyPreviewAvatar=avatar
        panel.vsmBodyPreviewSignature=signature
        panel.avatarPanel:setSurvivorDesc(desc)
    end
end
M.bodyPreview=bodyPreview
local oldCreate = CharacterCreationMain.createNameAndGender
function CharacterCreationMain:createNameAndGender()
    oldCreate(self)
    if not hasUI() then return end
    self.vsmShape = addSlider(self, "Body shape", -100, 100, "-100: thin. 0: original body. 100: fat. Appearance only.")
    self.vsmMuscle = addSlider(self, "Muscular", 0, 100, "Muscular appearance. Does not change Strength.")
    Policy.slider(self.vsmShape, "BodyShape", 0)
    Policy.slider(self.vsmMuscle, "Muscular", 0)
    local h=self.genderCombo:getHeight()
    local label=ISLabel:new(0,self.yOffset,h,'Body model',1,1,1,1,UIFont.Medium,false)
    self.vsmBodyModelLabel=label
    label:initialise();label:instantiate();self.characterPanel:addChild(label)
    table.insert(self.characterPanel.repos2Table,label)
    table.insert(self.vsmLegacyLabels,label)
    local combo=ISComboBox:new(0,self.yOffset,160,h,self,bodyPreview)
    combo:initialise();combo:instantiate();combo:addOption('Original')
    local available=Body.available()
    VSMPlayerBodyState=VSMPlayerBodyState or {};VSMPlayerBodyState.tombAvailable=available
    if available then combo:addOption("Tomb's");combo.selected=2 end
    combo.tooltip=available and 'Choose your character body mesh. Saved for this character.' or "Install Tomb's Player Body Overhaul to enable its body model."
    self.characterPanel:addChild(combo)
    table.insert(self.characterPanel.comboResizeTable,combo);table.insert(self.characterPanel.repos3Table,combo)
    self.vsmBodyModel=combo;self.yOffset=combo:getBottom()+8
    M.preview(self);bodyPreview(self)
end
local oldUpdate = CharacterCreationMain.update
function CharacterCreationMain:update()
    oldUpdate(self)
    if self.vsmShape and hasUI() then
        Policy.slider(self.vsmShape, "BodyShape", self.vsmShape:getCurrentValue())
        Policy.slider(self.vsmMuscle, "Muscular", self.vsmMuscle:getCurrentValue())
        if Weight.enabled() then self.vsmShape.disabled = true end
        if Strength.enabled() then self.vsmMuscle.disabled = true end
        self.vsmMuscle.tooltip = Strength.enabled() and getText("UI_VSM_StrengthMuscle")
            or "Muscular appearance. Does not change Strength."
        self.vsmShape.tooltip = Weight.enabled() and getText("UI_VSM_WeightShape")
            or "-100: thin. 0: original body. 100: fat. Appearance only."
    end
    M.preview(self);bodyPreview(self)
end
local function remember(panel, index)
    M.pending[index] = nil
    if not hasUI() or not panel or not panel.vsmShape or not panel.vsmMuscle then return end
    M.pending[index] = { details=panel.vsmDetails or Detail.ZERO, bodyModel = panel.vsmBodyModel and (panel.vsmBodyModel.selected==2 and "tomb" or "original") or nil, shape = Policy.character(panel.vsmManualShape or panel.vsmShape:getCurrentValue(), "BodyShape"),
        muscle = Policy.character(panel.vsmManualMuscle or panel.vsmMuscle:getCurrentValue(), "Muscular") }
end
local oldInit = CharacterCreationMain.initPlayer
function CharacterCreationMain:initPlayer()
    oldInit(self)
    remember(self, 0)
end
local oldCoop = CoopCharacterCreation.initPlayer
function CoopCharacterCreation:initPlayer()
    oldCoop(self)
    remember(self.charCreationMain, self.playerIndex or 0)
end
Events.OnCreatePlayer.Add(function(index, player)
    if isClient() then return end -- VSMClient consumes the selection and waits for server approval.
    local pending = M.pending[index]; M.pending[index] = nil
    if not hasUI() or not pending then return end
    local data = player:getModData()
    data.VSM_BodyShape = pending.shape; data.VSM_Muscular = pending.muscle
    data[Detail.KEY]=pending.details
    Body.apply(player,pending.bodyModel)
end)
local oldOption = CharacterCreationMain.onOptionMouseDown
function CharacterCreationMain:onOptionMouseDown(button, x, y)
    oldOption(self, button, x, y)
    if button and button.internal == "RANDOM" and hasUI() and self.vsmShape then
        local lo, hi = Policy.range("Character", "BodyShape")
        if not Weight.enabled() then self.vsmShape:setCurrentValue(ZombRand(lo, hi + 1), true) end
        lo, hi = Policy.range("Character", "Muscular")
        if not Strength.enabled() then self.vsmMuscle:setCurrentValue(ZombRand(lo, hi + 1), true) end
        M.preview(self)
    end
end
local oldJoypad = CharacterCreationMainCharacterPanel.loadJoypadButtons
function CharacterCreationMainCharacterPanel:loadJoypadButtons(joypad)
    oldJoypad(self, joypad)
    if self.parent.vsmBodyModel then self:insertNewLineOfButtons(self.parent.vsmBodyModel) end
    if self.parent.vsmShape then self:insertNewLineOfButtons(self.parent.vsmShape) end
    if self.parent.vsmMuscle then self:insertNewLineOfButtons(self.parent.vsmMuscle) end
end
-- The in-game portrait uses the same native renderer; show its saved morphology too.
local oldInfo = ISCharacterScreen.render
function ISCharacterScreen:render()
    local avatar = self.avatarPanel
    if avatar then
        local player = hasUI() and self.char
        local data = player and player:getModData()
        avatar.vsmBodyShape = data and bounded(data.VSM_BodyShape, -100, 100) or nil
        avatar.vsmMuscular = data and bounded(data.VSM_Muscular, 0, 100) or nil
        avatar.vsmMorphFemale = player and player:isFemale() or nil
        avatar.vsmBodyModel = data and data[Body.KEY] or nil
        avatar.vsmDetails = data and data[Detail.KEY] or nil
    end
    oldInfo(self)
end
