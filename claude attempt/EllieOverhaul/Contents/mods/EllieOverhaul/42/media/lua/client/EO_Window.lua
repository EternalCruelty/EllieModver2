-- Ellie Overhaul: the F5 window.
--   top:    LLM endpoint text box + Connect button + live status
--   rule:   a horizontal rule (drawn line, not a tab or collapsible section)
--   bottom: choose which dialogue the companion uses (shipped Ellie text / local LLM)
-- Opens automatically when a game starts (can be switched off with the tick box) and on F5 (rebindable in
-- Options > Mods > Ellie Overhaul).
require "ISUI/ISCollapsableWindow"
require "ISUI/ISTextEntryBox"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTickBox"

EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul

local FONT = UIFont.Small
local FH = getTextManager():getFontHeight(FONT)
local ROW = math.max(FH + 10, 26)
local PAD = 12
local WIDTH = 540

-- ---------------------------------------------------------------- options (keybind, debug flag)

local keyOption
local wardrobeKeyOption
if PZAPI and PZAPI.ModOptions then
    local page = PZAPI.ModOptions:getOptions("EllieOverhaul") or PZAPI.ModOptions:create("EllieOverhaul", "Ellie Overhaul")
    keyOption = page:addKeyBind("dialogueWindow", "Dialogue / LLM window", Keyboard.KEY_F5)
    wardrobeKeyOption = page:addKeyBind("wardrobeWindow", "Wardrobe window", Keyboard.KEY_F6)
    EO.debugOption = page:addTickBox("wardrobeDebug", "Wardrobe debug mode (unlock all clothing)", false,
        "Lets the Wardrobe offer every clothing item in the game. Also switches on automatically when the game runs in debug mode.")
end

function EO.windowKey()
    return keyOption and keyOption:getValue() or Keyboard.KEY_F5
end

function EO.wardrobeKey()
    return wardrobeKeyOption and wardrobeKeyOption:getValue() or Keyboard.KEY_F6
end

-- ---------------------------------------------------------------- helpers

local function wrap(text, width)
    local lines, line = {}, ""
    local tm = getTextManager()
    for word in string.gmatch(text, "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if line ~= "" and tm:MeasureStringX(FONT, try) > width then
            table.insert(lines, line)
            line = word
        else
            line = try
        end
    end
    if line ~= "" then table.insert(lines, line) end
    return lines
end

local function newButton(win, text, fn, x, y, w)
    local b = ISButton:new(x, y, w, ROW, text, win, fn)
    b:initialise()
    b:instantiate()
    b.borderColor = { r = 1, g = 1, b = 1, a = 0.25 }
    win:addChild(b)
    return b
end

-- ---------------------------------------------------------------- window

local Win = ISCollapsableWindow:derive("EOSettingsWindow")
EO.Window = Win

function Win:createChildren()
    ISCollapsableWindow.createChildren(self)
    local LLM = EO.LLM
    local th = self:titleBarHeight()
    local innerW = self.width - PAD * 2
    local y = th + PAD

    -- top section: endpoint
    self.endpointLabelY = y
    y = y + FH + 4
    self.endpoint = ISTextEntryBox:new(LLM.cfg.endpoint, PAD, y, innerW, ROW)
    self.endpoint:initialise()
    self.endpoint:instantiate()
    self:addChild(self.endpoint)
    y = y + ROW + 6
    self.connectBtn = newButton(self, "Connect", Win.onConnect, PAD, y, 110)
    self.connectBtn.backgroundColor = { r = 0.25, g = 0.45, b = 0.3, a = 0.9 }
    self.connectBtn.backgroundColorMouseOver = { r = 0.3, g = 0.55, b = 0.35, a = 1 }
    self.statusX, self.statusY = PAD + 124, y + (ROW - FH) / 2
    y = y + ROW + 14

    -- horizontal rule
    self.hrY = y
    y = y + 2 + 14

    -- bottom section: dialogue source (Ellie pack or local LLM)
    self.sourceLabelY = y
    y = y + FH + 4
    self.combo = ISComboBox:new(PAD, y, innerW, ROW, self, Win.onCombo)
    self.combo:initialise()
    self:addChild(self.combo)
    -- Always open on the bundled dialogue first. The player can connect the bridge
    -- whenever it is ready, then explicitly switch to Local LLM and Apply.
    for _, pack in ipairs(EO.Packs) do
        self.combo:addOption(pack.label)
    end
    self.combo.selected = 1
    y = y + ROW + 6
    self.descY = y
    self.descLines = FH * 4 + 4
    y = y + self.descLines + 6

    self.startTick = ISTickBox:new(PAD, y, innerW, ROW, "", self, Win.onTick)
    self.startTick:initialise()
    self.startTick:instantiate()
    self.startTick:addOption("Show this window when a game starts")
    self.startTick.selected[1] = LLM.cfg.showAtStart == "1"
    self:addChild(self.startTick)
    y = y + ROW + 10

    local half = math.floor((innerW - PAD) / 2)
    self.applyBtn = newButton(self, "Apply", Win.onApply, PAD, y, half)
    self.applyBtn.backgroundColor = { r = 0.25, g = 0.45, b = 0.3, a = 0.9 }
    self.applyBtn.backgroundColorMouseOver = { r = 0.3, g = 0.55, b = 0.35, a = 1 }
    self.closeBtn = newButton(self, "Close", Win.onCloseBtn, PAD * 2 + half, y, half)
    y = y + ROW + PAD

    self:setHeight(y)
    self.descWidth = innerW
end

function Win:onConnect()
    EO.LLM.connect(self.endpoint:getText())
end

function Win:onCombo()
    -- description is drawn from combo.selected in prerender
end

function Win:onTick()
end

function Win:onApply()
    local LLM = EO.LLM
    local pack = EO.Packs[self.combo.selected]
    LLM.cfg.showAtStart = self.startTick:isSelected(1) and "1" or "0"
    local typed = self.endpoint:getText()
    if typed ~= LLM.cfg.endpoint then LLM.connect(typed) end
    EO.setMode(pack.id)
    self:close()
end

function Win:onCloseBtn()
    self:close()
end

function Win:prerender()
    ISCollapsableWindow.prerender(self)
    local LLM = EO.LLM
    local innerW = self.width - PAD * 2
    self:drawText("LLM endpoint (llama.cpp server)", PAD, self.endpointLabelY, 0.9, 0.9, 0.9, 1, FONT)
    local text, c = LLM.statusText()
    self:drawText(text, self.statusX, self.statusY, c[1], c[2], c[3], 1, FONT)

    -- horizontal rule: dark line over a light line, like an inset CSS <hr>
    self:drawRect(PAD, self.hrY, innerW, 1, 0.9, 0.22, 0.22, 0.22)
    self:drawRect(PAD, self.hrY + 1, innerW, 1, 0.9, 0.8, 0.8, 0.8)

    self:drawText("Dialogue text", PAD, self.sourceLabelY, 0.9, 0.9, 0.9, 1, FONT)
    local pack = EO.Packs[self.combo.selected]
    if pack then
        local y = self.descY
        for _, line in ipairs(wrap(pack.desc, innerW)) do
            self:drawText(line, PAD, y, 0.65, 0.65, 0.65, 1, FONT)
            y = y + FH
        end
        if pack.id == "llm" and not LLM.serverOk then
            self:drawText("Not connected yet - shipped Ellie text will be used meanwhile.", PAD, y + 2, 1, 0.75, 0.3, 1, FONT)
        end
    end
end

function Win:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    EO.LLM.windowOpen = false
    if Win.instance == self then Win.instance = nil end
end

function Win:new()
    local h = 420
    local x = getCore():getScreenWidth() / 2 - WIDTH / 2
    local y = getCore():getScreenHeight() / 2 - h / 2
    local o = ISCollapsableWindow.new(self, x, y, WIDTH, h)
    o.title = "Ellie Overhaul - Dialogue"
    o.resizable = false
    o.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.92 }
    return o
end

function Win.open()
    if Win.instance then
        Win.instance:close()
    end
    local win = Win:new()
    win:initialise()
    win:addToUIManager()
    Win.instance = win
    EO.LLM.windowOpen = true
    EO.LLM.pollNow = true
end

function Win.toggle()
    if Win.instance then
        Win.instance:close()
    else
        Win.open()
    end
end

-- ---------------------------------------------------------------- triggers

Events.OnKeyPressed.Add(function(key)
    if key ~= EO.windowKey() or not getPlayer() then return end
    Win.toggle()
end)

-- Open once, a few seconds after a game starts (unless switched off).
local openAt = nil
Events.OnGameStart.Add(function()
    openAt = getTimestampMs() + 4000
end)

Events.OnTick.Add(function()
    if not openAt or getTimestampMs() < openAt then return end
    openAt = nil
    if EO.LLM.cfg.showAtStart == "1" and not Win.instance and getPlayer() then Win.open() end
end)
