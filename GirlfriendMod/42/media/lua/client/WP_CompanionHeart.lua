-- Emily'nin tepkileri:
-- * İşe göre konuşma: sen bir iş yaparken yanına gelip yardım eder ve o işe uygun bir şey söyler (inşa, söküm,
--   craft, araba, bahçe, ağaç, tıbbi, dikiş, ateş, ceset, kasaplık, temizlik, jeneratör). Her türün kendi satır
--   havuzu var; havuz bitmeden aynı satır tekrar gelmez. Taşıma, perde, giyinme gibi işlerde yardıma gelmez,
--   konuşmaz. İki iş sözü arasında en az 2.5 oyun dakikası.
-- * İlk günler (yeni oyunun ilk 3 günü, "6 ay sonra" dünyasında değil): ilk zombiyi insan sanar, yaklaşınca
--   anlar; ilk vuruşlarında özür diler, sonra zombiye özür dilediğini fark eder; ilk öldürmelerinden sonra
--   şüpheye düşer, 5. öldürmede kabullenir. Senin ilk öldürmene de tepki verir.
-- * Hediye: Eşyalar penceresinden (ya da menüdeki Hediye ver'den) takı verince takar ve konuşur: ilk yüzük,
--   ikinci yüzük, sonrakiler, kolye, diğer takılar, kemik / diş kolyeler, künye ayrı.
-- * Yanındayken (6 kare, aynı kat) paniğin ve stresin biraz daha hızlı düşer.
require "WP_Companion"
require "WP_CompanionTalk"
require "WP_CompanionGear"
require "GF_SpeechText"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF
local H = {}
GF.heart = H

local function say(key)
    local npc = GF.npc
    if npc and not npc:isDead() then WP.npcSay(npc, GF.text(key)) end
end

-- Karıştırılmış havuz: her satır bir kez çıkar, havuz bitince yeniden karıştırılır.
local bags = {}
local function draw(name, count)
    local bag = bags[name]
    if not bag or #bag == 0 then
        bag = {}
        for i = 1, count do bag[i] = i end
        for i = count, 2, -1 do
            local j = ZombRand(i) + 1
            bag[i], bag[j] = bag[j], bag[i]
        end
        bags[name] = bag
    end
    return table.remove(bag)
end

-- ---------------------------------------------------------------- işe göre konuşma

local WORK = {
    Build = { "ISBuildAction", "ISMultiStageBuild", "ISBarricadeAction", "ISPlasterAction", "ISPaintAction",
        "ISWallpaperAction", "ISPaintSignAction" },
    Dismantle = { "ISMoveablesAction", "ISDismantleAction", "ISDestroyStuffAction", "ISUnbarricadeAction", "ISTakeBricks" },
    Craft = { "ISHandcraftAction", "ISCraftAction", "ISCraftAnimAction", "ISGenericCraftStart", "ISFixAction",
        "ISUpgradeWeapon", "ISRemoveWeaponUpgrade", "ISAddItemInRecipe", "ISStartCraftProcessorAction" },
    Mechanic = { "ISInstallVehiclePart", "ISUninstallVehiclePart", "ISRepairEngine", "ISFixVehiclePartAction",
        "ISTakeEngineParts", "ISInflateTire", "ISDeflateTire", "ISHotwireVehicle", "ISTakeGasolineFromVehicle",
        "ISAddGasolineToVehicle", "ISWashVehicle" },
    Garden = { "ISPlowAction", "ISSeedActionNew", "ISHarvestPlantAction", "ISWaterPlantAction", "ISFertilizeAction",
        "ISCurePlantAction", "ISShovelGround", "ISShovelAction", "ISRemoveBush", "ISRemoveGrass", "ISScything",
        "ISAddCompost", "ISGetCompost" },
    Chop = { "ISChopTreeAction" },
    Medical = { "ISApplyBandage", "ISDisinfect", "ISRemoveBullet", "ISRemoveGlass", "ISStitch", "ISSplint",
        "ISCleanBurn", "ISComfreyCataplasm", "ISGarlicCataplasm", "ISPlantainCataplasm" },
    Sew = { "ISRepairClothing", "ISRemovePatch" },
    Fire = { "ISAddFuelAction", "ISAddFuel", "ISLightFromKindle", "ISLightFromLiterature", "ISLightFromPetrol",
        "ISBBQAddFuel", "ISBBQLightFromKindle", "ISBBQLightFromLiterature", "ISBBQLightFromPetrol" },
    Corpse = { "ISBuryCorpse", "ISBurnCorpseAction", "ISGrabCorpseAction", "ISDropCorpseAction", "ISFillGrave",
        "ISThrowCorpseOverFence", "ISThrowCorpseThroughWindow" },
    Butcher = { "ISButcherAnimal", "ISCutAnimalOnHook", "ISRemoveMeatFromAnimal", "ISRemoveLeatherFromAnimal",
        "ISRemoveHeadFromAnimal", "ISGetAnimalBones", "ISKillAnimal", "ISShearAnimal", "ISMilkAnimal" },
    Clean = { "ISCleanBlood", "ISCleanGraffiti", "ISPickupBrokenGlass", "ISRemoveBrokenGlass", "ISClearAshes",
        "ISHutchCleanFloor", "ISHutchCleanNest", "ISPickupDung" },
    Generator = { "ISFixGenerator", "ISPlugGenerator", "ISActivateGenerator" },
}
-- Türün satır sayısı (Translate/EN/IG_UI.json: IGUI_WP_GF_Work_<tür>_<n>).
H.WORK_LINES = { Build = 36, Dismantle = 30, Craft = 30, Mechanic = 24, Garden = 24, Chop = 16, Medical = 20, Sew = 12,
    Fire = 16, Corpse = 12, Butcher = 12, Clean = 12, Generator = 10 }
local KIND_OF = {}
for kind, types in pairs(WORK) do
    for _, t in ipairs(types) do KIND_OF[t] = kind end
end
H.KIND_OF = KIND_OF

local WORK_GAP_MS = 150000
local WORK_CHANCE = 60
local lastWork = nil

-- Oyuncunun şu anki işinin türü; yardım edilecek bir iş değilse nil.
function GF.workKind(player)
    local q = ISTimedActionQueue.getTimedActionQueue(player)
    local a = q and q.queue and q.queue[1]
    return a and a.Type and KIND_OF[a.Type] or nil
end

function GF.workBark(npc, kind)
    local count = H.WORK_LINES[kind]
    if not count or not npc then return end
    local now = GF.clock()
    if lastWork and now - lastWork < WORK_GAP_MS then return end
    if ZombRand(100) >= WORK_CHANCE then return end
    if WP.GFTalkBusy and WP.GFTalkBusy() then return end
    lastWork = now
    say("IGUI_WP_GF_Work_" .. kind .. "_" .. draw("work" .. kind, count))
end

-- ---------------------------------------------------------------- ilk günler

H.ARC_LINES = { SeeFirst = 8, CloseFirst = 8, Sorry = 10, Realize = 8, Doubt = 10, Accept = 6, PlayerKill = 8 }
local ARC_MAX_HOURS = 72
local SORRY_HITS = 3
local ACCEPT_KILLS = 5
local REALIZE_MS = 2500
local pending = nil

local function arcSay(kind)
    say("IGUI_WP_GF_Arc_" .. kind .. "_" .. draw("arc" .. kind, H.ARC_LINES[kind]))
end

-- Bu oyunda ilk gün tepkileri sürüyor mu. İlk bakışta karar verilir: dünya 3 günden eskiyse, "6 ay sonra"
-- başladıysa ya da Emily zaten zombi öldürmüşse (mod sonradan eklendi) hiç başlamaz.
local function arc(state)
    if not state or state.dead then return nil end
    state.arc = state.arc or {}
    local a = state.arc
    if a.done then return nil end
    if not a.started then
        local late = SandboxVars and SandboxVars.TimeSinceApo and SandboxVars.TimeSinceApo > 1
        if late or getGameTime():getWorldAgeHours() > ARC_MAX_HOURS or (state.kills or 0) > 0 then
            a.done = true
            return nil
        end
        a.started = true
    end
    return a
end
H.arc = arc

-- Vuruşta (WP_Companion strike): ilk birkaç vuruşta özür diler; ilkinden sonra bunu fark eder.
function GF.onStrike(state)
    local a = arc(state)
    if not a then return end
    a.seen, a.close = true, true
    if (a.sorry or 0) >= SORRY_HITS then return end
    a.sorry = (a.sorry or 0) + 1
    arcSay("Sorry")
    if not a.realized then
        a.realized = true
        pending = { at = GF.clock() + REALIZE_MS, kind = "Realize" }
    end
end

-- Öldürünce (WP_Companion hurtZombie): true dönerse olağan "Kill" sözü söylenmez.
function GF.onKill(state)
    local a = arc(state)
    if not a then return false end
    if (state.kills or 0) >= ACCEPT_KILLS then
        a.done = true
        arcSay("Accept")
    elseif ZombRand(100) < 70 then
        pending = { at = GF.clock() + 1500, kind = "Doubt" }
    end
    return true
end

-- Senin ilk öldürmen (Emily yakındayken).
Events.OnZombieDead.Add(function(zombie)
    local player = getPlayer()
    local npc = GF.npc
    if not player or not npc or zombie == npc or GF.isOtherCompanion(zombie) then return end
    local a = arc(GF.state(player))
    if not a or a.playerKill then return end
    local ok, by = pcall(function() return zombie:getAttackedBy() end)
    if not ok or by ~= player or npc:DistToSquared(player) > 144 then return end
    a.playerKill = true
    a.seen, a.close = true, true
    pending = { at = GF.clock() + 1200, kind = "PlayerKill" }
end)

-- İlk zombiyi görünce insan sanır; ilk kez biri yaklaşınca anlar.
local nextLook = 0
local function watchFirstDay(player, now)
    if now < nextLook then return end
    nextLook = now + 1000
    local npc = GF.npc
    local state = GF.state(player)
    local a = arc(state)
    if not a or not npc or npc:isDead() or player:isAsleep() or a.close then return end
    if WP.GFTalkBusy and WP.GFTalkBusy() then return end
    if not a.seen then
        local list = GF.hostileZombies(player, 15)
        local num = player:getPlayerNum()
        for _, z in ipairs(list) do
            if math.floor(z:getZ()) == math.floor(player:getZ()) and z:getTargetAlpha(num) > 0.5 then
                a.seen = true
                npc:faceThisObject(z)
                arcSay("SeeFirst")
                return
            end
        end
        return
    end
    if #GF.hostileZombies(npc, 4.5) > 0 or #GF.hostileZombies(player, 4) > 0 then
        a.close = true
        arcSay("CloseFirst")
    end
end

-- ---------------------------------------------------------------- hediye

-- Takının türü: ring, necklace, tag (künye), weird (kemik, diş, kafatası), other; takı değilse nil.
function H.giftKind(fullType)
    local t = fullType and fullType:match("[^.]+$") or ""
    if t:find("Skull", 1, true) or t:find("Teeth", 1, true) or t:find("Tusk", 1, true) or t:find("Bone", 1, true) then
        if t:find("Necklace", 1, true) or t:find("Earring", 1, true) then return "weird" end
    end
    if t:find("DogTag", 1, true) then return "tag" end
    if t:find("^Ring_") or t:find("WeddingRing", 1, true) then return "ring" end
    if t:find("Necklace", 1, true) or t:find("^Locket") then return "necklace" end
    if t:find("^Bracelet_") or t:find("^Earring_") or t:find("^NoseRing") or t:find("^NoseStud")
            or t:find("^BellyButton_") then
        return "other"
    end
    return nil
end

H.GIFT_TALK = {
    GiftRing1 = { { "G", "P", "G", "P", "G" }, { "G", "P", "G", "P", "G" }, { "G", "P", "G", "P", "G" } },
    GiftRing2 = { { "G", "P", "G" }, { "G", "P", "G" }, { "G", "P", "G" } },
    GiftRingMore = { { "G", "P", "G" }, { "G", "P", "G" }, { "G", "P", "G" } },
    GiftNecklace = { { "G", "P", "G" }, { "G", "P", "G" }, { "G", "P", "G" } },
    GiftJewelry = { { "G", "P", "G" }, { "G", "P", "G" }, { "G", "P", "G" } },
    GiftRepeat = { { "G", "P", "G" }, { "G", "P", "G" } },
    GiftWeird = { { "G", "P", "G" }, { "G", "P", "G" }, { "G", "P", "G" } },
    GiftTag = { { "G", "P", "G" }, { "G", "P", "G" } },
}
for k, v in pairs(H.GIFT_TALK) do WP.GFTalkData[k] = v end

local function giftTopic(kind, n)
    if kind == "ring" then
        if n == 1 then return "GiftRing1" end
        if n == 2 then return "GiftRing2" end
        return "GiftRingMore"
    end
    if kind == "weird" then return "GiftWeird" end
    if kind == "tag" then return "GiftTag" end
    if n > 1 then return "GiftRepeat" end
    return kind == "necklace" and "GiftNecklace" or "GiftJewelry"
end
H.giftTopic = giftTopic

-- Eşyalar penceresi (WP_CompanionGear.giveClothing) takı verince çağırır.
function GF.onGift(player, fullType)
    local kind = H.giftKind(fullType)
    local state = GF.state(player)
    if not kind or not state then return end
    state.gifts = state.gifts or {}
    state.gifts[kind] = (state.gifts[kind] or 0) + 1
    local topic = giftTopic(kind, state.gifts[kind])
    GF.trace("emily: gift %s (%s #%d) -> %s", tostring(fullType), kind, state.gifts[kind], topic)
    if GF.gesture then GF.gesture("ThankYou") end
    -- Yakında zombi varsa uzun konuşma yerine kısa bir teşekkür.
    if not WP.GFTalk(player, false, topic, 4) then say("IGUI_WP_GF_GiftQuick_" .. (ZombRand(3) + 1)) end
end

-- Menüdeki "Hediye ver": envanterdeki takılar (üstündekiler hariç).
function H.giftable(player)
    local list = {}
    for _, it in ipairs(GF.gear.giftableClothes(player)) do
        if H.giftKind(it:getFullType()) then table.insert(list, it) end
    end
    return list
end

function H.give(player, item)
    GF.gear.giveClothing(player, item)
end

-- ---------------------------------------------------------------- yanındayken

-- Oyun dakikası başına, değerin üst sınırının yüzdesi olarak (panik 0-100, stres 0-1 gibi; ölçek oyundan okunur).
local COMFORT_RADIUS = 6
local COMFORT_PANIC = 0.03
local COMFORT_STRESS = 0.003
Events.EveryOneMinute.Add(function()
    local player = getPlayer()
    local npc = GF.npc
    local state = GF.state(player)
    if not player or player:isDead() or not npc or npc:isDead() or not state or state.dead then return end
    if math.floor(npc:getZ()) ~= math.floor(player:getZ()) and not GF.inCar(state) then return end
    if not GF.inCar(state) and npc:DistToSquared(player) > COMFORT_RADIUS * COMFORT_RADIUS then return end
    local ok, err = pcall(H.comfort, player)
    if not ok then GF.trace("emily: comfort failed: %s", tostring(err)) end
end)

function H.comfort(player)
    local stats = player:getStats()
    for stat, part in pairs({ [CharacterStat.PANIC] = COMFORT_PANIC, [CharacterStat.STRESS] = COMFORT_STRESS }) do
        if stats:get(stat) > 0 then stats:remove(stat, stat:getMaximumValue() * part) end
    end
end

-- ---------------------------------------------------------------- tik

Events.OnTick.Add(function()
    local player = getPlayer()
    if not player or player:isDead() then return end
    local now = GF.clock()
    if pending and now >= pending.at then
        local p = pending
        pending = nil
        arcSay(p.kind)
    end
    watchFirstDay(player, now)
end)
