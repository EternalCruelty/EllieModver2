-- Kız arkadaşla konuşma: duruma göre (dövüş sonrası, açlık, soğuk, yorgunluk, yağmur, kamp ateşi, gece, sabah)
-- ya da gündelik sohbet. Sakin anlarda %35 ihtimalle gündelik sohbete kayar.
-- Aynı konuşma 3 oyun günü tekrarlanmaz (karakterin modData'sında tutulur); hepsi yakında geçtiyse en eskisi seçilir.
-- "Konuş" menüsüyle başlar; ikisi de boştayken ara sıra kendiliğinden de konuşurlar.
-- Ayrıca olaylara göre kendiliğinden konuşurlar (her türün kendi bekleme süresi var, iki kendiliğinden
-- sohbet arasında en az 50 saniye): uyanınca, uzakta zombi görünce / çok zombi görünce (fısıltıyla),
-- yemek yerken, bir iş yaparken, otururken, karanlık bir evdeyken, akşamüstü ve gece yatma saatinde.
-- Satırlar sırayla, aralarında birkaç saniye bekleyerek kafalarının üstünde çıkar.
-- İlk tanışma (Intro): yeni oyunun ilk iki gününde, Emily ilk kez yanındayken bir kez; aşağıda checkIntro.
require "WP_CompanionTalkData"
require "WP_Companion"
require "GF_SpeechText"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF

local LINE_GAP_MS = 3500
local AMBIENT_CHECK_MS = 60000
local AMBIENT_CHANCE = 15
local AFTER_FIGHT_MS = 60000
local REPEAT_HOURS = 72

local EVENT_CHECK_MS = 3000
local SELF_GAP_MS = 50000
-- tür -> { bekleme ms, her kontrolde ihtimal % }
local EVENTS = {
    WakeUp = { 0, 100 },
    ZombieSpotted = { 240000, 40 },
    ManyZombies = { 240000, 70 },
    Eating = { 300000, 35 },
    Working = { 300000, 6 },
    Sitting = { 300000, 6 },
    Dark = { 480000, 5 },
}

-- Konuşmaya eşlik eden hareket (WP_Companion GF.gesture): konu ya da kısa söz türü -> hareket. Konuşmada
-- Emily'nin ilk satırıyla, boşta ve ayaktaysa oynar. Görev verince (Task_...) selam verir.
-- { at = n, name = ... }: hareket n. satırda (Emily'ninse).
local TALK_GESTURES = { Compliment = "ThankYou", AfterFight = "Clap", HowAreYou = "ThumbsUp", AboutHer = "Shrug",
    Plan = "Yes", Tired = "Yawn", Bedtime = "Yawn", Cold = "Shiver", WakeUp = "TiredStretch", Morning = "WaveHi",
    Intro = { at = 9, name = "Yes" } }

-- İlk tanışma: 1 gündüz (06-20), 2 gece. İlk satırda karakterinin adını söyler (%1).
WP.GFTalkData.Intro = { { "G", "P", "G", "P", "G", "P", "G", "P", "G" }, { "G", "P", "G", "P", "G", "P", "G", "P", "G" } }
local INTRO_MAX_HOURS = 48
local INTRO_DELAY_MS = 4000
local BARK_GESTURES = { Follow = "Yes", Wait = "WaveBye", Home = "WaveBye", Weapon = "ThankYou",
    Morning = "WaveHi", Bedtime = "Yawn" }

local queue = {}
local nextLineAt = 0
local nextAmbient = 0
local nextEvent = 0
local lastBark = {}
local lastEvent = {}
local lastSelfTalk = 0
local wasAsleep = false
local wakeAt = nil
local introAt = nil
local introHint = false

function WP.GFBark(npc, kind, arg)
    local count = WP.GFBarkCounts[kind]
    if not count or not npc then return end
    local now = GF.clock()
    if lastBark[kind] and now - lastBark[kind] < 8000 then return end
    lastBark[kind] = now
    local key = "IGUI_WP_GF_Bark_" .. kind .. "_" .. tostring(ZombRand(count) + 1)
    if arg ~= nil then
        WP.npcSay(npc, GF.text(key, arg))
    else
        WP.npcSay(npc, GF.text(key))
    end
    local gesture = BARK_GESTURES[kind] or (string.sub(kind, 1, 5) == "Task_" and "Salute" or nil)
    if gesture and GF.gesture then GF.gesture(gesture) end
end

local function busy()
    return #queue > 0
end
WP.GFTalkBusy = busy

-- noRandom: gündelik sohbete kayma yok (WP_CompanionTogether durum satırı seçerken; sakin anda Home'dan devam).
local function context(player, noRandom)
    local now = GF.clock()
    local moodles = player:getMoodles()
    if GF.lastFight and now - GF.lastFight < AFTER_FIGHT_MS then return "AfterFight" end
    if moodles:getMoodleLevel(MoodleType.BLEEDING) >= 1 or moodles:getMoodleLevel(MoodleType.PAIN) >= 2 then return "Injured" end
    if moodles:getMoodleLevel(MoodleType.HUNGRY) >= 2 then return "Hungry" end
    if moodles:getMoodleLevel(MoodleType.HYPOTHERMIA) >= 1 then return "Cold" end
    if moodles:getMoodleLevel(MoodleType.TIRED) >= 2 then return "Tired" end
    if player:isOutside() and getClimateManager():getPrecipitationIntensity() > 0.1 then return "Rain" end
    if moodles:getMoodleLevel(MoodleType.UNHAPPY) >= 2 then return "Sad" end
    if moodles:getMoodleLevel(MoodleType.BORED) >= 2 then return "Bored" end
    -- Bundan sonrakiler sakin anlar: %35 ihtimalle gündelik sohbet.
    if not noRandom and ZombRand(100) < 35 then return "Random" end
    local state = GF.state(player)
    if state and state.mode == "home" and state.hx and (player:getX() - state.hx) ^ 2 + (player:getY() - state.hy) ^ 2 < 100 then
        return "Home"
    end
    if WP.nearLitCampfire and WP.nearLitCampfire(player, 4) then return "Campfire" end
    local hour = getGameTime():getHour()
    if hour >= 17 and hour < 20 then return "Evening" end
    if (hour >= 22 or hour < 2) and not player:isOutside() then return "Bedtime" end
    if (hour >= 21 or hour < 5) and player:isOutside() then return "Night" end
    if hour >= 6 and hour < 10 then return "Morning" end
    if noRandom then return nil end
    return "Random"
end
GF.talkContext = context

local function pickExchange(player, ctx)
    local list = WP.GFTalkData[ctx]
    local md = player:getModData()
    md.WP_GFTalkSeen = md.WP_GFTalkSeen or {}
    local seen = md.WP_GFTalkSeen
    local hours = getGameTime():getWorldAgeHours()
    local fresh, oldest, oldestAt = {}, 1, nil
    for i = 1, #list do
        local at = seen[ctx .. "_" .. i]
        if not at or hours - at >= REPEAT_HOURS then table.insert(fresh, i) end
        if not oldestAt or (at or -1) < oldestAt then oldest, oldestAt = i, at or -1 end
    end
    local n = #fresh > 0 and fresh[ZombRand(#fresh) + 1] or oldest
    seen[ctx .. "_" .. n] = hours
    return n, list[n]
end

-- topic: menüden seçilen konu ya da olay türü (HowAreYou, Joke, ZombieSpotted...); nil ise duruma göre.
-- clear: bu yarıçapta zombi varken konuşulmaz (varsayılan 10; uzaktaki zombiyi konuşurken daha küçük).
-- exchange: belli bir konuşma (yoksa tekrar etmeyen biri seçilir); arg: satırlardaki %1.
function WP.GFTalk(player, manual, topic, clear, exchange, arg)
    local npc = GF.npc
    if not player or not npc or busy() then return false end
    if #GF.hostileZombies(player, clear or 10) > 0 then
        if manual then WP.GFBark(npc, "NotNow") end
        return false
    end
    local ctx = topic or context(player)
    if ctx == "HowAreYou" then
        local state = GF.state(player)
        if state and (state.health or 2) < 1.2 then ctx = "HowAreYouHurt" end
    end
    if not WP.GFTalkData[ctx] then return false end
    local n, speakers
    if exchange and WP.GFTalkData[ctx][exchange] then
        n, speakers = exchange, WP.GFTalkData[ctx][exchange]
    else
        n, speakers = pickExchange(player, ctx)
    end
    local gesture = TALK_GESTURES[ctx]
    local at = type(gesture) == "table" and gesture.at or nil
    if at then gesture = gesture.name end
    for i, who in ipairs(speakers) do
        local line = { who = who, key = "IGUI_WP_GF_" .. ctx .. "_" .. n .. "_" .. i, arg = arg }
        if gesture and who ~= "P" and (not at or at == i) then line.gesture, gesture = gesture, nil end
        table.insert(queue, line)
    end
    nextLineAt = 0
    if manual then npc:faceThisObject(player) end
    return true
end

-- ---------------------------------------------------------------- olaylar

local function visibleZombies(player)
    local num = player:getPlayerNum()
    local far, close = 0, false
    local zombies = getCell():getZombieList()
    for i = 0, zombies:size() - 1 do
        local z = zombies:get(i)
        if z ~= GF.npc and not z:isDead() and not GF.isOtherCompanion(z) and math.floor(z:getZ()) == math.floor(player:getZ()) then
            local d = z:DistToSquared(player)
            if d < 49 then
                close = true
            elseif d < 400 and z:getTargetAlpha(num) > 0.5 then
                far = far + 1
            end
        end
    end
    return far, close
end

local function currentAction(player)
    local q = ISTimedActionQueue.getTimedActionQueue(player)
    local a = q and q.queue and q.queue[1]
    return a and a.Type
end

local function isDark(player)
    local hour = getGameTime():getHour()
    if player:isOutside() or (hour >= 6 and hour < 20) then return false end
    local sq = player:getCurrentSquare()
    return sq and sq:getLightLevel(player:getPlayerNum()) < 0.3
end

-- Olay türünü bulur (öncelik sırasıyla); zombi türleri için temizlik yarıçapı da döner.
local function eventKind(player)
    if wakeAt and GF.clock() >= wakeAt then
        wakeAt = nil
        return "WakeUp"
    end
    local far, close = visibleZombies(player)
    if not close and far >= 5 then return "ManyZombies", 7 end
    if not close and far >= 1 then return "ZombieSpotted", 7 end
    local action = currentAction(player)
    if action == "ISEatFoodAction" then return "Eating" end
    if GF.chores and GF.chores.playerWorking(player) and (not GF.workKind or GF.workKind(player)) then return "Working" end
    if player:isSitOnGround() or player:isSittingOnFurniture() then return "Sitting" end
    if isDark(player) then return "Dark" end
    return nil
end

-- İlk tanışma: yeni oyunun ilk iki gününde (sonradan eklenen modda eski kayıtlarda değil), Emily ilk kez
-- 6 kare yakınındayken ve etrafta zombi yokken, göründükten 4 sn sonra bir kez. Bitince menü tuşu ipucu.
local function checkIntro(player, now)
    local state = GF.state(player)
    if not state or state.dead or state.introDone then return false end
    if getGameTime():getWorldAgeHours() > INTRO_MAX_HOURS then
        state.introDone = true
        return false
    end
    local npc = GF.npc
    if not npc or busy() or player:isAsleep() or npc:DistToSquared(player) > 36 then return false end
    introAt = introAt or now + INTRO_DELAY_MS
    if now < introAt then return false end
    local hour = getGameTime():getHour()
    local name = nil
    pcall(function() name = player:getDescriptor():getForename() end)
    if not WP.GFTalk(player, false, "Intro", 10, (hour >= 6 and hour < 20) and 1 or 2, name or "") then return false end
    state.introDone = true
    introHint = true
    lastSelfTalk = now
    return true
end

local function checkEvents(player, now)
    local asleep = player:isAsleep()
    if wasAsleep and not asleep then wakeAt = now + 4000 end
    wasAsleep = asleep
    if asleep or busy() then return end
    local npc = GF.npc
    if not npc or npc:DistToSquared(player) > 100 then return end
    if now - lastSelfTalk < SELF_GAP_MS then return end
    local kind, clear = eventKind(player)
    if not kind then return end
    local rule = EVENTS[kind]
    if lastEvent[kind] and now - lastEvent[kind] < rule[1] then return end
    if ZombRand(100) >= rule[2] then return end
    if WP.GFTalk(player, false, kind, clear) then
        lastEvent[kind] = now
        lastSelfTalk = now
    end
end

Events.OnTick.Add(function()
    local now = GF.clock()
    local player = getPlayer()
    if not player or player:isDead() then
        queue = {}
        return
    end
    if busy() and now >= nextLineAt then
        local line = table.remove(queue, 1)
        local npc = GF.npc
        local text = line.arg ~= nil and GF.text(line.key, line.arg) or GF.text(line.key)
        if line.who == "P" then
            WP.playerSay(player, text)
        elseif npc then
            WP.npcSay(npc, text)
            if line.gesture and GF.gesture then GF.gesture(line.gesture) end
        end
        nextLineAt = now + LINE_GAP_MS
    end
    if introHint and not busy() and now >= nextLineAt then
        introHint = false
        local key = GF.menuKey and Keyboard.getKeyName(GF.menuKey()) or "K"
        HaloTextHelper.addText(player, getText("IGUI_WP_GF_IntroHint", key, GF.name()))
    end
    if now >= nextEvent then
        nextEvent = now + EVENT_CHECK_MS
        if not checkIntro(player, now) then checkEvents(player, now) end
    end
    -- Kendiliğinden sohbet: ikisi de yakın ve sakinken ara sıra.
    if now >= nextAmbient then
        nextAmbient = now + AMBIENT_CHECK_MS
        local npc = GF.npc
        if npc and not busy() and not player:isPlayerMoving() and npc:DistToSquared(player) < 25
                and now - lastSelfTalk >= SELF_GAP_MS and ZombRand(100) < AMBIENT_CHANCE then
            if WP.GFTalk(player, false) then lastSelfTalk = now end
        end
    end
end)
