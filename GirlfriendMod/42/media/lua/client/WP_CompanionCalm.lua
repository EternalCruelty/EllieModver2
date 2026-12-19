-- Emily zombi tabanlı olduğu için oyun onu "görülen zombi" sayardı: hızlandırmayı keser, panik verir,
-- "Burada uyumak güvenli değil" der, gerilim müziği çalar. Bunların hepsi oyuncunun görüş hesabında
-- (IsoPlayer.updateLOS) olur; bu hesap haritadaki hareketli nesneler listesini (getObjectList) tarar.
-- OnPlayerUpdate bu hesaptan hemen önce çalışır: Emily listeden çıkarılır, hesap onu hiç görmez.
-- Hesaptan sonraki ilk Lua anında (bir zombinin güncellemesi ya da kare sonu, OnTick) listeye geri konur.
-- Görüş hesabı Emily'yi görünür yapmadığı için görünürlüğü burada verilir (oyuncunun gördüğü karede).
-- Ayrıca oyunun balıkçılık kodu, eline eşya alan her karakterde çalışıp zombide hata veriyordu; yalnızca
-- oyunculara çalışacak şekilde sarılır.
require "WP_Companion"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF

local hidden = {}

local alphaHeld = nil
local function putBack()
    if alphaHeld then
        local z, num = alphaHeld[1], alphaHeld[2]
        alphaHeld = nil
        if not z:isDead() and z:getCurrentSquare() and z:getCurrentSquare():isCanSee(num) then z:setTargetAlpha(num, 1) end
    end
    if #hidden == 0 then return end
    local list = hidden
    hidden = {}
    local player = getPlayer()
    local num = player and player:getPlayerNum()
    for _, z in ipairs(list) do
        if not z:isDead() and z:getCurrentSquare() then
            getCell():getObjectList():add(z)
            if num and z:getCurrentSquare():isCanSee(num) then z:setTargetAlpha(num, 1) end
        end
    end
end

local function hide(z)
    if getCell():getObjectList():remove(z) then table.insert(hidden, z) end
end

-- Koltukta otururken oyun yan karelerde görünür bir zombi görürse seni kaldırır (PlayerSitOnFurnitureState:
-- isVisibleZombieNearby, zombinin hedef saydamlığına bakar). Emily yanına gelince / yanına oturunca kalkıyordun.
-- Oturuyorken senin güncellemen boyunca Emily'nin hedef saydamlığı 0 olur; putBack hemen geri 1 yapar
-- (görüntüde bir şey değişmez, saydamlık çizimden önce düzelir).
Events.OnPlayerUpdate.Add(function(player)
    if not player:isLocalPlayer() then return end
    putBack()
    local npc = GF.npc
    if npc and not npc:isDead() then
        hide(npc)
        if player:isSittingOnFurniture() then
            alphaHeld = { npc, player:getPlayerNum() }
            npc:setTargetAlpha(player:getPlayerNum(), 0)
        end
    end
end)

Events.OnZombieUpdate.Add(function(zombie)
    putBack()
end)

Events.OnTick.Add(putBack)

-- Balıkçılık: yalnızca oyuncular için.
Events.OnGameStart.Add(function()
    local handler = Fishing and Fishing.Handler
    if not handler or not handler.handleFishing or handler.WPWrapped then return end
    local original = handler.handleFishing
    handler.handleFishing = function(player, item)
        if not instanceof(player, "IsoPlayer") then return end
        return original(player, item)
    end
    handler.WPWrapped = true
end)
