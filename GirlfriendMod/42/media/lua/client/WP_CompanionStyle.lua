-- Görünüm penceresi (Emily menüsü > Görünüm): solda dönen 3D model, sağda isim, cinsiyet, saç, sakal, saç rengi,
-- ten ve kıyafet. Seçim değiştikçe model güncellenir; "Uygula" Emily'ye giydirir. Seçilenler state.custom'da
-- tutulur ve sandbox ayarlarının üstüne yazılır (WP_CompanionLook Look.settings). Model, karakter oluşturma
-- ekranındaki gibi bir SurvivorDesc'ten çizilir; kıyafet takımı aynıysa Emily'nin üstündekiler gösterilir.
-- Takım ya da cinsiyet değişince senin verdiğin kıyafetler sana geri gelir (WP_CompanionGear returnGiven).
require "ISUI/ISCollapsableWindow"
require "ISUI/ISUI3DModel"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISButton"
require "WP_Companion"
require "WP_CompanionGear"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF
local Look = GF.Look

local Style = {}
GF.style = Style

local FONT = UIFont.Small
local FH = getTextManager():getFontHeight(FONT)
local ROW = math.max(FH + 10, 26)
local PAD = 10
local MODEL_W = 230
local LABEL_W = 110

-- Sandbox alanı, seçenek sayısı, hangi cinsiyette görünür (nil: ikisinde de).
local FIELDS = {
    { key = "Gender", count = function() return 2 end },
    { key = "Hair", count = function() return #Look.HAIR end, male = false },
    { key = "MaleHair", count = function() return #Look.MALE_HAIR end, male = true },
    { key = "Beard", count = function() return #Look.BEARDS end, male = true },
    { key = "HairColor", count = function() return #Look.COLORS end },
    { key = "Skin", count = function() return #Look.SKINS end },
    { key = "Outfit", count = function() return #Look.OUTFITS end, male = false },
    { key = "MaleOutfit", count = function() return #Look.MALE_OUTFITS end, male = true },
}

local function trim(s)
    return (tostring(s or ""):match("^%s*(.-)%s*$"))
end

local function sandbox()
    return SandboxVars and SandboxVars.GirlfriendMod or {}
end

-- ---------------------------------------------------------------- önizleme

local function setSkin(visual, name)
    if pcall(function() visual:setSkinTextureName(name) end) then return end
    local n = tonumber(tostring(name):match("(%d+)$"))
    if n then pcall(function() visual:setSkinTextureIndex(n - 1) end) end
end

-- Seçilen görünüşün tarifi. wear verilirse (Emily'nin şu anki kıyafet kaydı) takım yerine onlar giydirilir.
function Style.makeDesc(look, wear)
    local desc = SurvivorFactory.CreateSurvivor()
    desc:setFemale(not look.male)
    pcall(function() desc:dressInNamedOutfit(look.outfit) end)
    if wear then
        pcall(function()
            desc:getWornItems():clear()
            for _, e in ipairs(wear) do
                local item = GF.gear.itemFromEntry(e)
                local loc = item and item:getBodyLocation()
                if loc then desc:setWornItem(loc, item) end
            end
        end)
    end
    local visual = desc:getHumanVisual()
    setSkin(visual, look.skin)
    pcall(function()
        local color = ImmutableColor.new(look.color[1], look.color[2], look.color[3], 1)
        visual:setHairModel(look.hair)
        visual:setHairColor(color)
        visual:setNaturalHairColor(color)
        visual:setBeardModel(look.male and (look.beard or "") or "")
        visual:setBeardColor(color)
        visual:setNaturalBeardColor(color)
    end)
    return desc
end

-- ---------------------------------------------------------------- pencere

local Window = ISCollapsableWindow:derive("WPCompanionStyleWindow")

local function newButton(win, text, fn, w)
    local b = ISButton:new(0, 0, w or 100, ROW, text, win, fn)
    b:initialise()
    b:instantiate()
    b.borderColor = { r = 1, g = 1, b = 1, a = 0.25 }
    win:addChild(b)
    return b
end

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    local th = self:titleBarHeight()
    local modelH = self.height - th - PAD * 3 - ROW
    self.modelX, self.modelY, self.modelH = PAD, th + PAD, modelH
    self.model = ISUI3DModel:new(PAD, th + PAD, MODEL_W, modelH)
    self.model.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.model.borderColor = { r = 1, g = 1, b = 1, a = 0 }
    self:addChild(self.model)
    self.model:setState("idle")
    self.model:setDirection(IsoDirections.S)
    self.model:setIsometric(false)
    pcall(function() self.model:setDoRandomExtAnimations(true) end)
    self.model:setAnimateWhilePaused(true)

    local ty = th + PAD + modelH + PAD
    self.turnLeft = newButton(self, "", Window.onTurnLeft, ROW)
    self.turnLeft:setImage(getTexture("media/ui/ArrowLeft.png"))
    self.turnLeft:setX(PAD); self.turnLeft:setY(ty)
    self.turnRight = newButton(self, "", Window.onTurnRight, ROW)
    self.turnRight:setImage(getTexture("media/ui/ArrowRight.png"))
    self.turnRight:setX(PAD + MODEL_W - ROW); self.turnRight:setY(ty)

    local fx = PAD * 2 + MODEL_W + LABEL_W
    local fw = self.width - fx - PAD
    self.fieldX, self.fieldW = fx, fw
    self.nameBox = ISTextEntryBox:new(self.values.Name or "", fx, th + PAD, fw, ROW)
    self.nameBox:initialise()
    self.nameBox:instantiate()
    self:addChild(self.nameBox)

    self.combos = {}
    for _, f in ipairs(FIELDS) do
        local combo = ISComboBox:new(fx, 0, fw, ROW, self, Window.onCombo)
        combo:initialise()
        self:addChild(combo)
        for i = 1, f.count() do
            combo:addOptionWithData(getText("Sandbox_GF_" .. f.key .. "_option" .. i), i)
        end
        combo.selected = math.max(1, math.min(f.count(), tonumber(self.values[f.key]) or 1))
        combo.field = f
        self.combos[f.key] = combo
    end

    local bw = math.floor((self.width - fx + LABEL_W - PAD * 3) / 3)
    local bx = fx - LABEL_W
    self.applyBtn = newButton(self, getText("IGUI_WP_GF_Style_Apply"), Window.onApply, bw)
    self.defaultBtn = newButton(self, getText("IGUI_WP_GF_Style_Default"), Window.onDefault, bw)
    self.closeBtn = newButton(self, getText("IGUI_WP_GF_Style_Close"), Window.onCloseBtn, bw)
    for i, b in ipairs({ self.applyBtn, self.defaultBtn, self.closeBtn }) do
        b:setX(bx + (i - 1) * (bw + PAD)); b:setY(ty)
    end
    self.applyBtn.backgroundColor = { r = 0.25, g = 0.45, b = 0.3, a = 0.9 }
    self.applyBtn.backgroundColorMouseOver = { r = 0.3, g = 0.55, b = 0.35, a = 1 }
    self:layout()
    self:refreshModel()
end

function Window:isMale()
    return tonumber(self.values.Gender) == 2
end

-- Cinsiyete göre görünen satırlar alt alta dizilir.
function Window:layout()
    local th = self:titleBarHeight()
    local y = th + PAD + ROW + 8
    self.rows = { { label = getText("IGUI_WP_GF_Style_Name"), y = th + PAD } }
    local male = self:isMale()
    for _, f in ipairs(FIELDS) do
        local combo = self.combos[f.key]
        local show = f.male == nil or f.male == male
        combo:setVisible(show)
        if show then
            combo:setY(y)
            table.insert(self.rows, { label = getText("Sandbox_GF_" .. f.key), y = y })
            y = y + ROW + 8
        end
    end
    self.hintY = y + 4
end

function Window:look()
    local v = {}
    for k, x in pairs(self.values) do v[k] = x end
    v.Name = trim(self.nameBox and self.nameBox:getText() or v.Name)
    return Look.resolve(v), v
end

function Window:refreshModel()
    local look = self:look()
    local state = GF.state(self.player)
    local current = Look.choice()
    -- Takım ve cinsiyet aynıysa Emily'nin şu an üstündekiler (verdiğin kıyafetler dahil) gösterilir.
    local wear = nil
    if state and state.outfit and look.outfit == current.outfit and look.male == current.male then wear = state.outfit end
    local ok, desc = pcall(Style.makeDesc, look, wear)
    if ok and desc then
        self.model:setSurvivorDesc(desc)
    else
        GF.trace("emily: appearance preview failed: %s", tostring(desc))
    end
end

function Window:onCombo(combo)
    self.values[combo.field.key] = combo:getOptionData(combo.selected)
    if combo.field.key == "Gender" then self:layout() end
    self:refreshModel()
end

function Window:onTurnLeft()
    self.model:setDirection(self.model:getDirection():RotRight())
end

function Window:onTurnRight()
    self.model:setDirection(self.model:getDirection():RotLeft())
end

-- Sandbox'taki ayarlara döner (henüz uygulanmaz).
function Window:onDefault()
    local v = sandbox()
    for _, f in ipairs(FIELDS) do
        local combo = self.combos[f.key]
        combo.selected = math.max(1, math.min(f.count(), tonumber(v[f.key]) or 1))
        self.values[f.key] = combo.selected
    end
    self.values.Name = type(v.Name) == "string" and v.Name or ""
    self.nameBox:setText(self.values.Name)
    self:layout()
    self:refreshModel()
end

function Window:onApply()
    local state = GF.state(self.player)
    if not state or state.dead then return end
    local before = Look.choice()
    local _, v = self:look()
    -- Hepsi sandbox'takiyle aynıysa özel seçim silinir; sandbox sonradan değişirse o geçerli olur.
    local same = trim(v.Name) == trim(sandbox().Name or "")
    for _, f in ipairs(FIELDS) do
        if (tonumber(v[f.key]) or 1) ~= (tonumber(sandbox()[f.key]) or 1) then same = false end
    end
    state.custom = not same and v or nil
    local after = Look.choice()
    if after.male ~= before.male or after.outfit ~= before.outfit then
        GF.gear.returnGiven(self.player, state)
    end
    GF.trace("emily: appearance changed in game (%s, %s)", after.gender, tostring(after.outfit))
    GF.restyle(self.player)
    self:close()
end

function Window:onCloseBtn()
    self:close()
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    self:drawRect(self.modelX, self.modelY, MODEL_W, self.modelH, 0.6, 0.12, 0.12, 0.12)
    self:drawRectBorder(self.modelX, self.modelY, MODEL_W, self.modelH, 0.4, 1, 1, 1)
    for _, r in ipairs(self.rows or {}) do
        self:drawText(r.label, self.fieldX - LABEL_W, r.y + (ROW - FH) / 2, 0.9, 0.9, 0.9, 1, FONT)
    end
    if self.hintY then
        self:drawText(getText("IGUI_WP_GF_Style_Hint1"), self.fieldX - LABEL_W, self.hintY, 0.6, 0.6, 0.6, 1, FONT)
        self:drawText(getText("IGUI_WP_GF_Style_Hint2"), self.fieldX - LABEL_W, self.hintY + FH + 2, 0.6, 0.6, 0.6, 1, FONT)
    end
end

function Window:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if Style.window == self then Style.window = nil end
end

function Window:new(player)
    local w, h = 640, 480
    local x = getCore():getScreenWidth() / 2 - w / 2
    local y = getCore():getScreenHeight() / 2 - h / 2
    local o = ISCollapsableWindow.new(self, x, y, w, h)
    o.player = player
    o.title = getText("IGUI_WP_GF_Style_Title", GF.name())
    o.resizable = false
    o.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.92 }
    local v = {}
    for k, x in pairs(Look.settings()) do v[k] = x end
    v.Name = Look.choice().name or ""
    o.values = v
    return o
end

function Style.open(player)
    if Style.window then Style.window:close() end
    local win = Window:new(player)
    win:initialise()
    win:addToUIManager()
    Style.window = win
end
