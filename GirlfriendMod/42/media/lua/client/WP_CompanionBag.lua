-- Emily'nin çantası: 20 kg'lık taşınabilir depo. Eşya penceresinin "Çanta" sekmesinden (WP_CompanionGear) her yerden
-- eşya verip alırsın. Oyun onu yüklerken çoğu zaman yeniden doğurduğu için eşyalar gerçek bir kapta değil,
-- karakterin modData'sında (state.bag) kayıt olarak saklanır: tür, sağlamlık, kalan kullanım, yemeğin yaşı /
-- pişmişliği, sıvı (en çok bulunan sıvı ve miktarı), isim, anahtar numarası, çantaysa içindekiler.
-- Mobilya ve radyo gibi kendi iç durumu olan eşyalar alınmaz.
-- Evdeyken çantadakileri evin kaplarına boşaltır (WP_CompanionChores jobUnload).
require "WP_Companion"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF

local Bag = { MAX = 20 }
GF.bag = Bag

local function try(fn) pcall(fn) end

-- ---------------------------------------------------------------- kayıt

local function copyData(t, depth)
    if type(t) ~= "table" or depth > 3 then return nil end
    -- Oyunun Lua'sında (Kahlua) next() yok; boş mu diye sayaçla bakılır.
    local out, any = {}, false
    for k, v in pairs(t) do
        local tk, tv = type(k), type(v)
        if tk == "string" or tk == "number" then
            if tv == "string" or tv == "number" or tv == "boolean" then out[k], any = v, true
            elseif tv == "table" then
                out[k] = copyData(v, depth + 1)
                if out[k] ~= nil then any = true end
            end
        end
    end
    return any and out or nil
end

function Bag.serialize(item)
    local e = { type = item:getFullType() }
    try(function() if item:getConditionMax() > 0 then e.cond = item:getCondition() end end)
    try(function() if item:IsDrainable() then e.uses = item:getCurrentUsesFloat() end end)
    try(function()
        if item:IsFood() then
            e.age, e.cooked, e.burnt, e.hunger = item:getAge(), item:isCooked(), item:isBurnt(), item:getHungChange()
        end
    end)
    try(function()
        local fc = item:getFluidContainer()
        if fc and fc:getAmount() > 0 then
            e.fluid, e.amount = fc:getPrimaryFluid():getFluidTypeString(), fc:getAmount()
        end
    end)
    try(function() if item:isCustomName() then e.name = item:getName() end end)
    try(function() if item:getKeyId() ~= -1 then e.key = item:getKeyId() end end)
    try(function() if item:isFavorite() then e.fav = true end end)
    try(function()
        local iv = item:IsClothing() and item:getVisual()
        if iv then
            e.tex, e.hue = iv:getTextureChoice(), iv:getHue()
            local tint = iv:getTint()
            if tint then e.tint = { tint:getRedFloat(), tint:getGreenFloat(), tint:getBlueFloat() } end
        end
    end)
    try(function() e.data = copyData(item:getModData(), 0) end)
    try(function()
        if item:IsInventoryContainer() then
            local items = item:getInventory():getItems()
            if items:size() > 0 then
                e.items = {}
                for i = 0, items:size() - 1 do table.insert(e.items, Bag.serialize(items:get(i))) end
            end
        end
    end)
    return e
end

function Bag.restore(e)
    local item = instanceItem(e.type)
    if not item then return nil end
    if e.cond then try(function() item:setCondition(e.cond) end) end
    if e.uses then try(function() item:setUsedDelta(e.uses) end) end
    if e.age then
        try(function()
            item:setAge(e.age)
            item:setCooked(e.cooked == true)
            item:setBurnt(e.burnt == true)
            if e.hunger then item:setHungChange(e.hunger) end
        end)
    end
    try(function()
        local fc = item:getFluidContainer()
        if fc then
            fc:Empty()
            if e.fluid and e.amount then
                local ok = pcall(function() fc:addFluid(FluidType.FromNameLower(string.lower(e.fluid)), e.amount) end)
                if not ok or fc:getAmount() <= 0 then pcall(function() fc:addFluid(e.fluid, e.amount) end) end
            end
        end
    end)
    if e.name then try(function() item:setName(e.name); item:setCustomName(true) end) end
    if e.key then try(function() item:setKeyId(e.key) end) end
    if e.fav then try(function() item:setFavorite(true) end) end
    if e.tex or e.tint or e.hue or e.base or e.alt then
        try(function()
            local iv = item:getVisual()
            if e.base then iv:setBaseTexture(e.base) end
            if e.tex then iv:setTextureChoice(e.tex) end
            if e.hue then iv:setHue(e.hue) end
            if e.alt then iv:setAlternateModelName(e.alt) end
            if e.tint then iv:setTint(ImmutableColor.new(e.tint[1], e.tint[2], e.tint[3], 1)) end
            item:synchWithVisual()
        end)
    end
    if e.data then
        try(function()
            local md = item:getModData()
            for k, v in pairs(e.data) do md[k] = v end
        end)
    end
    if e.items then
        try(function()
            local inv = item:getInventory()
            for _, sub in ipairs(e.items) do
                local it = Bag.restore(sub)
                if it then inv:AddItem(it) end
            end
        end)
    end
    return item
end

-- ---------------------------------------------------------------- çanta

-- Pencerede gösterilen eşya nesneleri (adı, simgesi, ağırlığı için); kayıt başına bir kez kurulur.
local shown = setmetatable({}, { __mode = "k" })
function Bag.itemOf(e)
    if not shown[e] then shown[e] = Bag.restore(e) or false end
    return shown[e] or nil
end

function Bag.weightOf(item)
    if not item then return 0 end
    local w = item:getActualWeight()
    pcall(function()
        if item:IsInventoryContainer() then w = w + item:getInventory():getCapacityWeight() end
    end)
    return w
end

-- Eski sürümün yükü (state.carry: tür -> adet) bir kez çantaya taşınır.
function Bag.entries(state)
    state.bag = state.bag or {}
    if state.carry then
        for fullType, n in pairs(state.carry) do
            for _ = 1, n do table.insert(state.bag, { type = fullType }) end
        end
        state.carry = nil
    end
    return state.bag
end

function Bag.count(state)
    return #Bag.entries(state)
end

function Bag.weight(state)
    local w = 0
    for _, e in ipairs(Bag.entries(state)) do w = w + Bag.weightOf(Bag.itemOf(e)) end
    return w
end

-- Üstündeki, elindeki ve kendi iç durumu olan (mobilya, radyo) eşyalar verilemez.
function Bag.canHold(player, item)
    if player:isEquipped(item) or player:getWornItems():contains(item) then return false end
    if instanceof(item, "Moveable") or instanceof(item, "Radio") or instanceof(item, "MapItem") then return false end
    return true
end

-- Envanterindeki (çantaların içi hariç) verilebilecek eşyalar.
function Bag.giftable(player)
    local list = {}
    local items = player:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if Bag.canHold(player, it) and not it:isFavorite() then table.insert(list, it) end
    end
    return list
end

-- Sığarsa çantaya koyar; sığmazsa false.
function Bag.put(player, item)
    local state = GF.state(player)
    if not state or state.dead or not Bag.canHold(player, item) then return false end
    if Bag.weight(state) + Bag.weightOf(item) > Bag.MAX + 0.001 then return false end
    local e = Bag.serialize(item)
    local cont = item:getContainer()
    if cont then cont:Remove(item) end
    table.insert(Bag.entries(state), e)
    return true
end

function Bag.take(player, index)
    local state = GF.state(player)
    if not state then return false end
    local e = table.remove(Bag.entries(state), index)
    if not e then return false end
    local item = Bag.restore(e)
    if item then player:getInventory():AddItem(item) end
    return true
end

function Bag.takeAll(player)
    local state = GF.state(player)
    if not state then return 0 end
    local n = 0
    while Bag.count(state) > 0 do
        Bag.take(player, Bag.count(state))
        n = n + 1
    end
    return n
end

-- Çantadakileri gerçek eşyalar olarak verir ve çantayı boşaltır (evde kaplara boşaltma için).
function Bag.drain(state)
    local out = {}
    for _, e in ipairs(Bag.entries(state)) do
        local item = Bag.restore(e)
        if item then table.insert(out, item) end
    end
    state.bag = {}
    return out
end
