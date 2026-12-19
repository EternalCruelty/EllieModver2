-- Karakterin iç sesi: duruma göre kafasının üstünde kısa bir cümle (Say).
-- Tepki sırası: panik (küfür) > dövüş > yara > sakin anlar (susuzluk, açlık, yorgunluk, üşüme, hastalık,
-- ıslaklık, gece, kamp ateşi, moral). Yakında zombi varken sakinleştirici cümle söylenmez.
-- Alışma: her kategorinin 3 ayrı cümle havuzu var (ilk tepkiler, alışmış, sertleşmiş). Kategoride ne kadar
-- konuşulduysa o havuzdan seçilir; cümleler bağımsızdır, birbirine atıf yapmaz. Kötü moddayken bir aşama
-- geri düşer. Alıştıkça aynı durumda daha seyrek konuşur. Aynı cümle 10 dakika tekrar edilmez.
-- Sayaçlar karakterin modData'sında tutulur.
-- Kamp ateşi huzuru: yanan ateşin yanında, etrafta zombi yokken mutsuzluk, can sıkıntısı ve stres yavaşça azalır.
require "WP_InnerVoiceData"
require "GF_SpeechText"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu

local CHECK_MS = 2000
local LINE_COOLDOWN_MS = 600000
-- Kategoride bu kadar konuşunca 2. aşamaya, sonrakinde 3. aşamaya geçer.
local STAGE2_AT, STAGE3_AT = 4, 12

-- Kategori grubu -> en az kaç ms arayla tekrar konuşur.
local COOLDOWN = { Panic = 15000, Combat = 25000, Kill = 40000, Hurt = 60000, Calm = 150000, Day = 0 }

local lastSaid = {}
local lineSaidAt = {}
local lastLine = {}
local nextCheck = 0

local function counts(player)
    local md = player:getModData()
    md.WP_Voice = md.WP_Voice or {}
    return md.WP_Voice
end

local function moodle(player, kind)
    return player:getMoodles():getMoodleLevel(kind)
end

local function badMood(player)
    return moodle(player, MoodleType.PANIC) >= 3 or moodle(player, MoodleType.UNHAPPY) >= 3
        or moodle(player, MoodleType.STRESS) >= 3
end

local function stageOf(player, used)
    local stage = used >= STAGE3_AT and 3 or (used >= STAGE2_AT and 2 or 1)
    if badMood(player) then stage = math.max(1, stage - 1) end
    return stage
end

-- Kategoriye ne kadar alışıldıysa o kadar seyrek konuşur (panik hiçbir zaman tamamen susmaz).
local function habitChance(player, category)
    local total = counts(player)[category] or 0
    local floor = category == "Panic" and 0.6 or 0.35
    return math.max(floor, 1 - total / 60)
end

local function zombieWithin(player, radius)
    local zombies = getCell():getZombieList()
    local r2 = radius * radius
    local pz = math.floor(player:getZ())
    for i = 0, zombies:size() - 1 do
        local z = zombies:get(i)
        if not z:isDead() and not z:getModData().WPCompanion and not z:getVariableBoolean("NotAloneBody")
                and math.floor(z:getZ()) == pz and z:DistToSquared(player) <= r2 then return true end
    end
    return false
end

function WP.nearLitCampfire(player, radius)
    if not CCampfireSystem or not CCampfireSystem.instance then return false end
    local sq = player:getCurrentSquare()
    if not sq then return false end
    local cell = getCell()
    for x = sq:getX() - radius, sq:getX() + radius do
        for y = sq:getY() - radius, sq:getY() + radius do
            local s = cell:getGridSquare(x, y, sq:getZ())
            local fire = s and CCampfireSystem.instance:getLuaObjectOnSquare(s)
            if fire and fire.isLit then return true end
        end
    end
    return false
end

local function isNight()
    local hour = getGameTime():getHour()
    return hour >= 22 or hour < 5
end

-- Aşamanın havuzundan bekleme süresi dolmuş bir cümle seçer; son söyleneni mümkünse tekrarlamaz.
local function pickLine(category, stage, now)
    local free = {}
    for i = 1, WP.VoiceLines[category][stage] do
        local at = lineSaidAt[category .. "_" .. stage .. "_" .. i]
        if not at or now - at >= LINE_COOLDOWN_MS then table.insert(free, i) end
    end
    if #free == 0 then return nil end
    local n = free[ZombRand(#free) + 1]
    if #free > 1 and n == lastLine[category] then
        for _, i in ipairs(free) do
            if i ~= n then n = i break end
        end
    end
    return n
end

local function say(player, category, group, arg)
    local now = getTimestampMs()
    group = group or category
    if lastSaid[group] and now - lastSaid[group] < COOLDOWN[group] then return false end
    if ZombRand(100) >= habitChance(player, category) * 100 then return false end
    local c = counts(player)
    local stage = stageOf(player, c[category] or 0)
    local n = pickLine(category, stage, now)
    if not n then return false end
    local key = category .. "_" .. stage .. "_" .. n
    c[category] = (c[category] or 0) + 1
    lineSaidAt[key] = now
    lastLine[category] = n
    lastSaid[group] = now
    local textKey = "IGUI_WP_Voice_" .. key
    if arg ~= nil then
        WP.playerSay(player, getText(textKey, arg))
    else
        WP.playerSay(player, getText(textKey))
    end
    return true
end

local function calmCategory(player)
    if moodle(player, MoodleType.THIRST) >= 2 then return "Thirsty" end
    if moodle(player, MoodleType.HUNGRY) >= 2 then return "Hungry" end
    if moodle(player, MoodleType.TIRED) >= 2 then return "Tired" end
    if moodle(player, MoodleType.HYPOTHERMIA) >= 1 then return "Cold" end
    if moodle(player, MoodleType.SICK) >= 1 or moodle(player, MoodleType.HAS_A_COLD) >= 2 then return "Sick" end
    if moodle(player, MoodleType.WET) >= 2 then return "Wet" end
    if WP.nearLitCampfire(player, 3) then return "Campfire" end
    if isNight() and player:isOutside() then return "Night" end
    if moodle(player, MoodleType.UNHAPPY) >= 2 or moodle(player, MoodleType.BORED) >= 2 then return "Sad" end
    return nil
end

local function react(player)
    if moodle(player, MoodleType.PANIC) >= 2 and zombieWithin(player, 8) then
        say(player, "Panic", nil, nil)
        return
    end
    if zombieWithin(player, 4) then
        if ZombRand(100) < 35 then say(player, "Combat", nil, nil) end
        return
    end
    if moodle(player, MoodleType.BLEEDING) >= 1 then
        say(player, "Hurt", nil, nil)
        return
    end
    if zombieWithin(player, 15) or ZombRand(100) >= 25 then return end
    local category = calmCategory(player)
    if category then say(player, category, "Calm", nil) end
end

Events.OnTick.Add(function()
    local now = getTimestampMs()
    if now < nextCheck then return end
    nextCheck = now + CHECK_MS
    local player = getPlayer()
    if not player or player:isDead() or player:isAsleep() then return end
    react(player)
end)

Events.OnZombieDead.Add(function(zombie)
    local player = getPlayer()
    if not player or player:isDead() or zombie:getAttackedBy() ~= player then return end
    if zombieWithin(player, 6) or ZombRand(100) >= 30 then return end
    say(player, "Kill", nil, nil)
end)

Events.EveryDays.Add(function()
    local player = getPlayer()
    if not player or player:isDead() then return end
    local days = math.floor(player:getHoursSurvived() / 24)
    if days >= 1 then say(player, "Day", nil, tostring(days)) end
end)

-- Kamp ateşi huzuru (oyun içi 10 dakikada bir).
Events.EveryTenMinutes.Add(function()
    local player = getPlayer()
    if not player or player:isDead() or not WP.nearLitCampfire(player, 3) or zombieWithin(player, 10) then return end
    local stats = player:getStats()
    stats:remove(CharacterStat.UNHAPPINESS, 2)
    stats:remove(CharacterStat.BOREDOM, 3)
    stats:remove(CharacterStat.STRESS, 0.03)
end)
