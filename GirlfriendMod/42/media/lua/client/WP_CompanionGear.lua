-- Eşya penceresi (Emily menüsü > Eşyalar ve Çanta). Oyunun kendi pencereleri gibi solda sen, sağda o.
-- "Silah ve kıyafet" sekmesi: solda envanterindeki verilebilecekler, sağda onun üstündekiler (silah, yay ve
-- oklar, kıyafetler). "Çanta" sekmesi: 20 kg'lık çantası (WP_CompanionBag).
-- Silahı yokken varsayılan çekici kullanır; silah verince seninkini kullanır, geri alınca çekice döner.
-- Kıyafet: verdiğin kıyafet aynı yere (ya da aynı anda giyilemeyen bir yere) giyilmiş olanın yerine geçer,
-- çıkan sana geri gelir. Kıyafetler state.outfit'te saklanır (WP_Companion: her yüklemede aynısı giydirilir).
require "ISUI/ISCollapsableWindow"
require "ISUI/ISScrollingListBox"
require "ISUI/ISButton"
require "WP_Companion"
require "WP_CompanionBag"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF

local Gear = {}
GF.gear = Gear

-- ---------------------------------------------------------------- kıyafet

local function bodyLocation(fullType)
    local ok, loc = pcall(function()
        local s = ScriptManager.instance:FindItem(fullType)
        return s and s:getBodyLocation() or nil
    end)
    return ok and loc or nil
end

local function sameOrExclusive(a, b)
    if a == nil or b == nil then return false end
    if a == b or tostring(a) == tostring(b) then return true end
    local ok, yes = pcall(function() return BodyLocations.getGroup("Human"):isExclusive(a, b) end)
    return ok and yes == true
end

-- Kıyafet eşyasının görünüşü state.outfit kaydı biçiminde (WP_Companion GF.saveOutfit ile aynı alanlar).
local function entryFromItem(item)
    local iv = item:getVisual()
    local e = { type = item:getFullType(), cond = item:getCondition() }
    if iv then
        pcall(function()
            e.name, e.base, e.tex = iv:getClothingItemName(), iv:getBaseTexture(), iv:getTextureChoice()
            e.hue, e.alt = iv:getHue(), iv:getAlternateModelName()
            local tint = iv:getTint()
            if tint then e.tint = { tint:getRedFloat(), tint:getGreenFloat(), tint:getBlueFloat() } end
        end)
    end
    return e
end

local function itemFromEntry(e)
    local item = instanceItem(e.type)
    if not item then return nil end
    pcall(function()
        local iv = item:getVisual()
        if iv then
            if e.base then iv:setBaseTexture(e.base) end
            if e.tex then iv:setTextureChoice(e.tex) end
            if e.hue then iv:setHue(e.hue) end
            if e.tint then iv:setTint(ImmutableColor.new(e.tint[1], e.tint[2], e.tint[3], 1)) end
        end
        if e.cond then item:setCondition(e.cond) end
        item:synchWithVisual()
    end)
    return item
end

local function redress(state)
    local npc = GF.npc
    if not npc then return end
    GF.applyOutfit(npc, state.outfit or {})
    GF.cleanLook(npc)
end

function Gear.outfit(state)
    if not state.outfit and GF.npc then state.outfit = GF.saveOutfit(GF.npc) end
    return state.outfit or {}
end

function Gear.takeClothing(player, index)
    return Gear.removeClothing(player, index, false)
end

-- Wardrobe removal: regular mode stores the reconstructed garment in the companion bag;
-- debug mode deliberately discards it. Capacity is checked before the outfit is changed.
function Gear.removeClothing(player, index, debugMode)
    local state = GF.state(player)
    if not state or state.dead or not GF.npc then return false end
    local list = Gear.outfit(state)
    local e = list[index]
    if not e then return false end
    if not debugMode then
        local item = itemFromEntry(e)
        if not item or not GF.bag then return false end
        local weight = GF.bag.weightOf(item)
        if GF.bag.weight(state) + weight > GF.bag.MAX + 0.001 then
            return false
        end
        local stored = GF.bag.serialize(item)
        -- Keep outfit-specific visual metadata that the generic bag serializer may not know.
        stored.base = e.base or stored.base
        stored.alt = e.alt or stored.alt
        stored.name = e.name or stored.name
        table.insert(GF.bag.entries(state), stored)
    end
    table.remove(list, index)
    GF.trace("emily: took off %s%s", tostring(e.type), debugMode and " (debug delete)" or " (to companion bag)")
    redress(state)
    return true
end

function Gear.giveClothing(player, item)
    local state = GF.state(player)
    if not state or state.dead or not GF.npc then return end
    local list = Gear.outfit(state)
    local loc = item:getBodyLocation()
    for i = #list, 1, -1 do
        if sameOrExclusive(loc, bodyLocation(list[i].type)) then
            local old = itemFromEntry(table.remove(list, i))
            if old then player:getInventory():AddItem(old) end
        end
    end
    local e = entryFromItem(item)
    e.given = true
    table.insert(list, e)
    local cont = item:getContainer()
    if cont then cont:Remove(item) end
    GF.trace("emily: put on %s", tostring(item:getFullType()))
    redress(state)
    -- Takıysa (yüzük, kolye...) hediye sayılır, konuşur (WP_CompanionHeart).
    if GF.onGift then GF.onGift(player, item:getFullType()) end
end

Gear.itemFromEntry = itemFromEntry

-- Görünüm penceresinde kıyafet takımı değişince: senin verdiğin parçalar sana geri gelir (yeni takım onları siler).
function Gear.returnGiven(player, state)
    for _, e in ipairs(state.outfit or {}) do
        if e.given then
            local item = itemFromEntry(e)
            if item then player:getInventory():AddItem(item) end
        end
    end
end

-- Çantadaki giyilmemiş kıyafetler (üstündekiler ve çanta gibi taşınanlar hariç).
function Gear.giftableClothes(player)
    local list = {}
    local items = player:getInventory():getItems()
    local worn = player:getWornItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if instanceof(it, "Clothing") and not worn:contains(it) and it:getBodyLocation() ~= nil
                and not player:isEquipped(it) then
            table.insert(list, it)
        end
    end
    return list
end

-- ---------------------------------------------------------------- pencere
-- İki sekme: "Silah ve kıyafet" ve "Çanta". Her sekmede solda seninkiler, sağda onunkiler; çift tık ya da alttaki
-- düğmeler. Çanta sekmesinde aynı eşyalar tek satırda toplanır (x adet) ve satır bütün yığını taşır.

local FONT = UIFont.Small
local FH = getTextManager():getFontHeight(FONT)
local ROW = math.max(FH + 10, 28)
local PAD = 10

local Window = ISCollapsableWindow:derive("WPCompanionGearWindow")

local function drawRow(list, y, row, alt)
    local h = list.itemheight
    local w = list:getWidth()
    if list.selected == row.itemindex then
        list:drawRect(0, y, w, h, 0.35, 0.75, 0.45, 0.2)
    elseif list.mouseoverselected == row.itemindex then
        list:drawRect(0, y, w, h, 0.12, 1, 1, 1)
    elseif alt then
        list:drawRect(0, y, w, h, 0.05, 1, 1, 1)
    end
    local d = row.item
    if d.tex then list:drawTextureScaledAspect(d.tex, 6, y + 3, h - 6, h - 6, 1, 1, 1, 1) end
    local a = d.action and 0.95 or 0.55
    local ty = y + (h - FH) / 2
    list:drawText(row.text, h + 8, ty, a, a, a, 1, FONT)
    if d.right then
        local tw = getTextManager():MeasureStringX(FONT, d.right)
        list:drawText(d.right, w - tw - 18, ty, 0.6, 0.6, 0.6, 1, FONT)
    end
    return y + h
end

local function newList(win)
    local list = ISScrollingListBox:new(0, 0, 10, 10)
    list:initialise()
    list:instantiate()
    list.itemheight = ROW
    list.font = FONT
    list.drawBorder = true
    list.doDrawItem = drawRow
    list:setOnMouseDoubleClick(win, Window.onPick)
    win:addChild(list)
    return list
end

local function newButton(win, text, fn)
    local b = ISButton:new(0, 0, 10, ROW, text, win, fn)
    b:initialise()
    b:instantiate()
    b.borderColor = { r = 1, g = 1, b = 1, a = 0.25 }
    win:addChild(b)
    return b
end

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    local th = self:titleBarHeight()
    local colW = math.floor((self.width - PAD * 3) / 2)
    self.colW = colW
    -- Sekmeler
    self.tabs = {
        gear = newButton(self, getText("IGUI_WP_GF_Gear_TabGear"), Window.onTabGear),
        bag = newButton(self, getText("IGUI_WP_GF_Gear_TabBag"), Window.onTabBag),
    }
    self.tabs.gear:setX(PAD); self.tabs.gear:setY(th + PAD); self.tabs.gear:setWidth(colW)
    self.tabs.bag:setX(PAD * 2 + colW); self.tabs.bag:setY(th + PAD); self.tabs.bag:setWidth(colW)
    -- Listeler
    self.headY = th + PAD + ROW + PAD
    local listY = self.headY + FH + 14
    local hintH = FH * 2 + 6
    local listH = self.height - listY - PAD * 3 - ROW - hintH
    self.mine, self.her = newList(self), newList(self)
    self.mine:setX(PAD); self.mine:setY(listY); self.mine:setWidth(colW); self.mine:setHeight(listH)
    self.her:setX(PAD * 2 + colW); self.her:setY(listY); self.her:setWidth(colW); self.her:setHeight(listH)
    -- Düğmeler
    local by = listY + listH + PAD
    local half = math.floor((colW - PAD) / 2)
    self.takeBtn = newButton(self, getText("IGUI_WP_GF_Gear_Take"), Window.onTake)
    self.takeAllBtn = newButton(self, getText("IGUI_WP_GF_Gear_TakeAll"), Window.onTakeAll)
    self.giveBtn = newButton(self, getText("IGUI_WP_GF_Gear_Give"), Window.onGive)
    self.giveMatBtn = newButton(self, getText("IGUI_WP_GF_Gear_GiveMaterials"), Window.onGiveMaterials)
    self.btnLayout = {
        full = { { self.giveBtn, PAD, colW }, { self.takeBtn, PAD * 2 + colW, colW } },
        split = { { self.giveBtn, PAD, half }, { self.giveMatBtn, PAD * 2 + half, colW - half - PAD },
                  { self.takeBtn, PAD * 2 + colW, half }, { self.takeAllBtn, PAD * 3 + colW + half, colW - half - PAD } },
    }
    for _, b in ipairs({ self.takeBtn, self.takeAllBtn, self.giveBtn, self.giveMatBtn }) do b:setY(by) end
    self.hintY = by + ROW + PAD
    self:setTab(self.tab or "gear")
end

function Window:onTabGear() self:setTab("gear") end
function Window:onTabBag() self:setTab("bag") end

function Window:setTab(tab)
    self.tab = tab
    for name, b in pairs(self.tabs) do
        local on = name == tab
        b.backgroundColor = on and { r = 0.25, g = 0.45, b = 0.3, a = 0.9 } or { r = 0, g = 0, b = 0, a = 0.6 }
        b.backgroundColorMouseOver = on and { r = 0.3, g = 0.55, b = 0.35, a = 1 } or { r = 0.3, g = 0.3, b = 0.3, a = 1 }
    end
    for _, b in ipairs({ self.takeAllBtn, self.giveMatBtn }) do b:setVisible(tab == "bag") end
    for _, l in ipairs(tab == "bag" and self.btnLayout.split or self.btnLayout.full) do
        l[1]:setX(l[2]); l[1]:setWidth(l[3])
    end
    self.her.selected, self.mine.selected = 1, 1
    self:refresh()
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    local herX = PAD * 2 + self.colW
    local herTitle = self.tab == "bag" and getText("IGUI_WP_GF_Gear_HerBag", GF.name()) or getText("IGUI_WP_GF_Gear_Has", GF.name())
    self:drawText(getText("IGUI_WP_GF_Gear_Bag"), PAD, self.headY, 1, 1, 1, 1, FONT)
    self:drawText(herTitle, herX, self.headY, 1, 1, 1, 1, FONT)
    if self.tab == "bag" then
        -- Ağırlık çubuğu: yeşil; dolmaya yakın sarı; dolu kırmızı.
        local state = GF.state(self.player)
        local w = state and GF.bag.weight(state) or 0
        local frac = math.min(1, w / GF.bag.MAX)
        local text = getText("IGUI_WP_GF_Gear_Weight", string.format("%.1f", w), tostring(GF.bag.MAX))
        local lw = getTextManager():MeasureStringX(FONT, text)
        local barX = herX + getTextManager():MeasureStringX(FONT, herTitle) + 12
        local barW = self.colW - (barX - herX) - lw - 10
        local by = self.headY + FH / 2 - 4
        if barW > 30 then
            self:drawRect(barX, by, barW, 8, 0.8, 0.1, 0.1, 0.1)
            local r, g = 0.35, 0.75
            if frac > 0.95 then r, g = 0.85, 0.25 elseif frac > 0.75 then r, g = 0.85, 0.7 end
            self:drawRect(barX, by, barW * frac, 8, 0.95, r, g, 0.25)
            self:drawRectBorder(barX, by, barW, 8, 0.5, 1, 1, 1)
        end
        self:drawText(text, herX + self.colW - lw, self.headY, 0.85, 0.85, 0.85, 1, FONT)
    end
    local hint = getText(self.tab == "bag" and "IGUI_WP_GF_Gear_HintBag" or "IGUI_WP_GF_Gear_HintGear")
    self:drawText(hint, PAD, self.hintY, 0.65, 0.65, 0.65, 1, FONT)
end

local function add(list, text, tex, action, arg, right)
    list:addItem(text, { tex = tex, action = action, arg = arg, right = right })
end

local function kg(w)
    return string.format("%.1f kg", w)
end

-- Aynı tür (ve aynı isim) eşyalar tek satır.
local function grouped(items, keyOf)
    local rows, byKey = {}, {}
    for _, x in ipairs(items) do
        local k = keyOf(x)
        if not byKey[k] then
            byKey[k] = { list = {} }
            table.insert(rows, byKey[k])
        end
        table.insert(byKey[k].list, x)
    end
    return rows
end

local function label(name, n)
    return n > 1 and (name .. "  x" .. n) or name
end

function Gear.takeStack(player, entries)
    local bag = GF.bag.entries(GF.state(player))
    for _, e in ipairs(entries) do
        for i = #bag, 1, -1 do
            if bag[i] == e then
                GF.bag.take(player, i)
                break
            end
        end
    end
end

function Gear.giveStack(player, items)
    for _, it in ipairs(items) do
        if not GF.bag.put(player, it) then
            HaloTextHelper.addBadText(player, getText("IGUI_WP_GF_Gear_Full"))
            return
        end
    end
end

function Window:fillGear(state, player)
    if state.weapon then
        add(self.her, GF.weaponLabel(state, "weapon"), GF.weaponTexture(state.weapon.type), GF.takeWeapon, "weapon")
    else
        add(self.her, getText("IGUI_WP_GF_Gear_DefaultWeapon"), GF.weaponTexture("Base.Hammer"), nil)
    end
    if state.bow then
        add(self.her, GF.weaponLabel(state, "bow"), GF.weaponTexture(state.bow.type), GF.takeWeapon, "bow")
    end
    for i, e in ipairs(Gear.outfit(state)) do
        local item = GF.weaponItemCached(e.type)
        add(self.her, item and item:getDisplayName() or tostring(e.type), item and item:getTex() or nil,
            Gear.takeClothing, i)
    end
    for _, it in ipairs(GF.giftableWeapons(player)) do
        add(self.mine, it:getDisplayName(), it:getTex(), GF.giveWeapon, it)
    end
    local arrows = player:getInventory():getCountType(GF.ARROW)
    if state.bow and arrows > 0 then
        add(self.mine, getText("ContextMenu_WP_GF_GiveArrows", tostring(arrows)), GF.weaponTexture(GF.ARROW), GF.giveArrows)
    end
    for _, it in ipairs(Gear.giftableClothes(player)) do
        add(self.mine, it:getDisplayName(), it:getTex(), Gear.giveClothing, it)
    end
end

function Window:fillBag(state, player)
    local Bag = GF.bag
    for _, g in ipairs(grouped(Bag.entries(state), function(e) return e.type .. "|" .. (e.name or "") end)) do
        local item = Bag.itemOf(g.list[1])
        local w = 0
        for _, e in ipairs(g.list) do w = w + Bag.weightOf(Bag.itemOf(e)) end
        add(self.her, label(item and item:getDisplayName() or g.list[1].type, #g.list), item and item:getTex() or nil,
            Gear.takeStack, g.list, kg(w))
    end
    for _, g in ipairs(grouped(Bag.giftable(player), function(it) return it:getFullType() .. "|" .. it:getName() end)) do
        local it = g.list[1]
        local w = 0
        for _, x in ipairs(g.list) do w = w + Bag.weightOf(x) end
        add(self.mine, label(it:getDisplayName(), #g.list), it:getTex(), Gear.giveStack, g.list, kg(w))
    end
end

function Window:refresh()
    local player, state = self.player, GF.state(self.player)
    self:setTitle(getText("IGUI_WP_GF_Gear_Title", GF.name()))
    local keep = { self.her.selected, self.mine.selected }
    for _, l in ipairs({ self.her, self.mine }) do l:clear() end
    if not state or state.dead then return end
    if self.tab == "bag" then self:fillBag(state, player) else self:fillGear(state, player) end
    self.her.selected = math.max(1, math.min(keep[1] or 1, #self.her.items))
    self.mine.selected = math.max(1, math.min(keep[2] or 1, #self.mine.items))
end

function Window:onPick(data)
    if not data or not data.action then return end
    data.action(self.player, data.arg)
    self:refresh()
end

function Window:onTake()
    local row = self.her.items[self.her.selected]
    self:onPick(row and row.item)
end

function Window:onGive()
    local row = self.mine.items[self.mine.selected]
    self:onPick(row and row.item)
end

function Window:onTakeAll()
    GF.bag.takeAll(self.player)
    self:refresh()
end

function Window:onGiveMaterials()
    GF.chores.takeLoad(self.player)
    self:refresh()
end

function Window:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    Gear.window = nil
end

function Window:new(player, tab)
    local w, h = 700, 500
    local num = player:getPlayerNum()
    local x = getPlayerScreenLeft(num) + (getPlayerScreenWidth(num) - w) / 2
    local y = getPlayerScreenTop(num) + (getPlayerScreenHeight(num) - h) / 2
    local o = ISCollapsableWindow.new(self, x, y, w, h)
    o.player = player
    o.tab = tab
    o.resizable = false
    o.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.92 }
    return o
end

-- tab: "gear" (silah ve kıyafet) ya da "bag" (çanta).
function Gear.open(player, tab)
    if Gear.window then Gear.window:close() end
    local win = Window:new(player, tab or "gear")
    win:initialise()
    win:addToUIManager()
    Gear.window = win
end

function Gear.openBag(player)
    Gear.open(player, "bag")
end
