-- Kız arkadaş (yoldaş NPC): Lua ile yönetilen, insan görünümlü bir zombi.
-- * Oyuna başlarken (ya da bu sürümle ilk yüklemede) yanında doğar, seni takip eder.
-- * Sen eğilince o da eğilir; uzaklaşınca koşar, çok geride kalırsa yanına ışınlanır.
-- * Komutlar: K tuşundaki Emily menüsünden (WP_CompanionMenu): konuş, takip et, bekle, ev, silah.
-- * Dövüş: silahı yalnızca dövüşte eline alır. Ona silah verilmediyse varsayılan çekici vardır (kırılmaz);
--   verilen silahın hasarını kullanır ve o silah yıpranır, kırılınca çekice döner.
--   Cesaret: öldürdüğü zombi sayısıyla artar (0-7 ürkek, 8-24 alışmış, 25+ savaşçı).
--     ürkek: yalnızca sırtı dönük ya da yerdeki zombiye vurur; alışmış: sana saldırana önden de vurur;
--     savaşçı: yakındaki her zombiye vurur.
--   Dibine birkaç zombi girerse (ürkek 2, alışmış 3, savaşçı 4) vura vura senin arkana çekilir;
--   senin arkan da doluysa "kaçalım!" diye panikler ve zombilerden uzağa kaçar.
--   Yay/arbalet ve ok verilirse uzaktaki zombilere ok atar (görüş hattı açıksa); yakına gelince çekice geçer.
-- * Zombiler onu da görür ve ona saldırır; ölebilir.
-- * Boşta kalınca yakındaki sandalye/kanepe gibi bir oturma yerine oturur; yoksa yere oturur.
--   Yanan kamp ateşinin yanında ellerini ısıtır.
-- * Görünüm ve isim: Sandbox ayarları > Girlfriend Mod (WP_CompanionLook). Varsayılan: Emily, uzun sarı saç,
--   açık ten, elbise.
-- Animasyonlar oyuncu animasyonları: AnimSets/zombie altındaki WP_Comp* düğümleri "WPCompanion" değişkeni
-- açık olan zombide zombi animasyonlarının yerine geçer.
require "TimedActions/ISTimedActionQueue"
require "WP_CompanionLook"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
WP.GF = WP.GF or {}
local GF = WP.GF

local CFG = {}
CFG.OUTFIT = "DressNormal"
CFG.LOOK_VERSION = 2
CFG.SKIN = "FemaleBody01"
CFG.DEFAULT_WEAPON = "Base.Hammer"
CFG.SEAT_RADIUS = 6
CFG.UNEQUIP_MS = 4000
CFG.CLOSE_RADIUS = 2.0
CFG.RETREAT_AT = { [0] = 2, [1] = 3, [2] = 4 }
CFG.OVERRUN_COUNT = 6
CFG.BOW_RANGE = 10
CFG.BOW_MIN = 2.5
CFG.ARROW = "WP.Arrow"
-- Yay türü -> atışlar arası ms.
CFG.BOWS = { ["WP.PrimitiveBow"] = 2600, ["WP.RepeaterCrossbow"] = 1800, ["WP.HeavyRepeaterCrossbow"] = 1400 }
CFG.MAX_HEALTH = 4.0
-- Canı biterse ölmez: evi varsa eve dönüp dinlenir, yoksa olduğu yerde oturup dinlenir (oyun saati).
CFG.REST_HOURS_HOME, CFG.REST_HOURS_FIELD = 3, 0.5
CFG.TICK_MS = 300
CFG.FIND_MS = 2000

CFG.FOLLOW_DIST = 2.2
CFG.RUN_DIST = 4.5
CFG.TELEPORT_DIST = 25
CFG.FLEE_COUNT = 3
CFG.DANGER_RADIUS = 6
CFG.ATTACK_RANGE = 1.1
CFG.ATTACK_MS = 1600
CFG.NOTICE_RADIUS = 7
CFG.ZOMBIE_HIT_MS = 1500

GF.npc = nil
local nextTick, nextFind = 0, 0
local poseUntil = 0
local nextAttack = 0
local nextShot = 0
local zombieHitAt = {}
local pathGoal = nil
-- Durum makinesi (aşağıda): şu anki durum, onun verisi, durum işini bitirdi mi.
local Brain = { cur = nil, data = {}, done = false }
local lastPathCall = 0
local lastCombat = 0
local floorDiffSince = nil

-- ---------------------------------------------------------------- durum

function GF.state(player)
    player = player or getPlayer()
    if not player then return nil end
    return player:getModData().WP_GF
end

-- Karar kaydı: açıkken Emily'nin kararları console.txt'ye "[WP trace]" ile yazılır. Seçenekler > Modlar'daki
-- "Emily karar kaydı" ya da testler (WP_Tests) açar.
local traceOption
if PZAPI and PZAPI.ModOptions then
    local page = PZAPI.ModOptions:getOptions("GirlfriendMod") or PZAPI.ModOptions:create("GirlfriendMod", "Girlfriend Mod (In the Spirit of Kate)")
    traceOption = page:addTickBox("emilyTrace", getText("UI_WP_EmilyTrace"), false, getText("UI_WP_EmilyTrace_Tooltip"))
end
GF.traceOn = false
function GF.tracing()
    return GF.traceOn or (traceOption ~= nil and traceOption:getValue())
end
function GF.trace(fmt, ...)
    if not GF.tracing() then return end
    local ok, text = pcall(string.format, fmt, ...)
    print("[WP trace] " .. (ok and text or fmt))
end

-- Oyun saati (ms): gerçek saatle başlar, oyun hızıyla (GameTime çarpanı) ilerler, oyun duraklayınca durur.
-- Emily'nin bütün süreleri (uğraş, bekleme, takılma, konuşma) buna göre: 5x'te her şey 5 kat çabuk geçer.
-- Yol bulmanın iç süreleri gerçek saatte kalır (yol isteği gerçek zamanda cevaplanır).
local clockReal, clockGame = nil, 0
-- Oyunun kendi can değeri, Emily'nin canından (state.health) 100 fazla tutulur: araba çarpması gibi oyunun
-- doğrudan verdiği hasar onu öldürmesin diye (godMod normal oyunda açılmıyor). Aradaki düşüş
-- WP_CompanionCrash'te onun canından düşülür; biterse ölmez, dinlenmeye çekilir.
GF.HEALTH_BUFFER = 100
function GF.setHealth(npc, health)
    GF.healthSet, GF.healthNpc = health + GF.HEALTH_BUFFER, npc
    npc:setHealth(GF.healthSet)
end

function GF.clock()
    local t = getTimestampMs()
    if not clockReal then
        clockGame = t
    elseif not isGamePaused() then
        -- Pencere arkadayken ya da takılmada büyük atlama olmasın.
        clockGame = clockGame + math.min(t - clockReal, 250) * math.max(1, getGameTime():getTrueMultiplier())
    end
    clockReal = t
    return clockGame
end

-- Aynı kararı her güncellemede tekrar yazmamak için yalnızca değişince yazılır.
local lastBranch = nil
local function branch(name, detail)
    if name ~= lastBranch then
        lastBranch = name
        GF.trace("emily: %s%s", name, detail and (" (" .. detail .. ")") or "")
    end
end

local function bark(kind)
    if GF.npc and WP.GFBark then WP.GFBark(GF.npc, kind) end
end

local function isNpc(obj)
    return GF.npc ~= nil and obj == GF.npc
end
GF.isNpc = isNpc

local function dist2(a, b)
    return (a:getX() - b:getX()) ^ 2 + (a:getY() - b:getY()) ^ 2
end

-- Başka bir modun yoldaşı: Stay With Me'nin Rin'i de bir zombi gövdesi ve modu onu bu değişkenle işaretliyor.
-- Düşman sayılmaz, Emily'nin eski kopyası diye de silinmez.
function GF.isOtherCompanion(z)
    return z:getVariableBoolean("NotAloneBody")
end

local function hostileZombies(center, radius)
    local list = {}
    local zombies = getCell():getZombieList()
    local r2 = radius * radius
    local cz = math.floor(center:getZ())
    for i = 0, zombies:size() - 1 do
        local z = zombies:get(i)
        if z ~= GF.npc and not z:isDead() and not (GF.testFrozen and GF.testFrozen[z]) and math.floor(z:getZ()) == cz and dist2(z, center) <= r2
                and not GF.isOtherCompanion(z) then
            table.insert(list, z)
        end
    end
    return list
end
GF.hostileZombies = hostileZombies

-- ---------------------------------------------------------------- doğma ve bulma

-- Not: "yalnızca sürüklenmek için canlanmış" (ReanimatedForGrappleOnly) işareti denendi; oyun bu zombiyi
-- kısa sürede cesede çevirdiği için kullanılmıyor (eskiden konmuşsa kaldırılır). Oyunun zombi sayımına
-- karşı düzeltmeler WP_CompanionCalm'da.
local function clearGrappleFlag(z)
    if z:isReanimatedForGrappleOnly() then pcall(function() z:setReanimatedForGrappleOnly(false) end) end
end

local function dressAsHuman(z, state)
    clearGrappleFlag(z)
    z:setUseless(true)
    z:setNoTeeth(true)
    -- godMod yalnız debug modunda işliyor (PlayerCheats.isCheatAllowed); normal oyunda arabadan koruma
    -- GF.setHealth'teki can payı ve WP_CompanionCrash. Arabaların altına da sürünmez.
    pcall(function() z:setGodMod(true, true) end)
    pcall(function() z:setCanCrawlUnderVehicle(false) end)
    z:setTarget(nil)
    z:setVariable("WPCompanion", true)
    -- Companion Dogs bu değişkeni taşıyan zombiyi dost NPC sayar; yoksa köpekler ona saldırıyordu.
    z:setVariable("NoZombieHandling", true)
    z:getModData().WPCompanion = true
    local look = GF.Look.choice()
    -- Sandbox'ta kıyafet değiştiyse yeni kıyafeti giyer; parçaları yeniden kaydedilir (aşağıda). Giydirme
    -- olmazsa aynı kıyafet için bir daha denenmez.
    if (state.outfitName or CFG.OUTFIT) ~= look.outfit and state.outfitTried ~= look.outfit then
        state.outfitTried = look.outfit
        if pcall(function() z:dressInNamedOutfit(look.outfit) end) then
            GF.trace("emily: outfit changed in sandbox options (%s -> %s)", tostring(state.outfitName or CFG.OUTFIT), look.outfit)
            state.outfitName, state.outfit = look.outfit, nil
            state.id = z:getPersistentOutfitID()
        end
    end
    local visual = z:getHumanVisual()
    visual:setSkinTextureName(look.skin)
    pcall(function()
        local color = ImmutableColor.new(look.color[1], look.color[2], look.color[3], 1)
        visual:setHairModel(look.hair)
        visual:setHairColor(color)
        visual:setNaturalHairColor(color)
    end)
    if look.male then
        pcall(function()
            local color = ImmutableColor.new(look.color[1], look.color[2], look.color[3], 1)
            visual:setBeardModel(look.beard or "")
            visual:setBeardColor(color)
            visual:setNaturalBeardColor(color)
        end)
    end
    -- Kıyafet: oyun her yüklemede zombiyi kıyafet kimliğinden yeniden giydirebiliyor (renk, desen değişebilir).
    -- İlk giydiği hali kaydedilir; sonraki yüklemelerde farklıysa aynısı giydirilir.
    if state.outfit then GF.applyOutfit(z, state.outfit) else state.outfit = GF.saveOutfit(z) end
    GF.cleanLook(z)
    -- Zombi doğarken kan/kir/yırtık bir süre sonra da ekleniyor; birkaç kez daha temizlenir.
    local now = GF.clock()
    GF.cleanAt = { now + 1500, now + 5000, now + 15000 }
end

function GF.saveOutfit(z)
    local list = {}
    local ok = pcall(function()
        local items = z:getItemVisuals()
        for i = 0, items:size() - 1 do
            local iv = items:get(i)
            local e = { type = iv:getItemType(), name = iv:getClothingItemName(), base = iv:getBaseTexture(),
                        tex = iv:getTextureChoice(), hue = iv:getHue(), alt = iv:getAlternateModelName() }
            local tint = iv:getTint()
            if tint then e.tint = { tint:getRedFloat(), tint:getGreenFloat(), tint:getBlueFloat() } end
            table.insert(list, e)
        end
    end)
    return ok and list or nil
end

local function outfitKey(list)
    local parts = {}
    for _, e in ipairs(list or {}) do
        table.insert(parts, table.concat({ tostring(e.type), tostring(e.base), tostring(e.tex),
            e.tint and string.format("%.2f,%.2f,%.2f", e.tint[1], e.tint[2], e.tint[3]) or "-" }, "/"))
    end
    return table.concat(parts, "|")
end

function GF.applyOutfit(z, saved)
    local current = GF.saveOutfit(z)
    if not current or outfitKey(current) == outfitKey(saved) then return end
    pcall(function()
        local items = z:getItemVisuals()
        items:clear()
        for _, e in ipairs(saved) do
            local iv = ItemVisual.new()
            if e.type then iv:setItemType(e.type) end
            if e.name then iv:setClothingItemName(e.name) end
            if e.alt then iv:setAlternateModelName(e.alt) end
            if e.base then iv:setBaseTexture(e.base) end
            if e.tex then iv:setTextureChoice(e.tex) end
            if e.hue then iv:setHue(e.hue) end
            if e.tint then iv:setTint(ImmutableColor.new(e.tint[1], e.tint[2], e.tint[3], 1)) end
            items:add(iv)
        end
    end)
    GF.trace("emily: outfit restored to the one she first wore")
end

-- Yüzündeki ve giysisindeki kan, kir ve yırtıklar silinir. Model yeniden kurulduğu için seyrek çağrılır
-- (doğunca, bulununca, dövüş bitince).
-- Yaralar (kurşun / ısırık / kesik izleri, yüzdeki kırmızı leke) zombilerde "body visual" olarak eklenir
-- (ZedDmg_...); kan ve kirle birlikte onlar da silinir.
function GF.cleanLook(z)
    local visual = z:getHumanVisual()
    visual:removeBlood()
    visual:removeDirt()
    pcall(function() visual:getBodyVisuals():clear() end)
    -- Oyun zombilere ara sıra vücuda saplanmış bıçak / tornavida ekliyor (AttachedWeaponDefinitions).
    pcall(function()
        local attached = z:getAttachedItems()
        if attached:size() == 0 then return end
        if not pcall(function() attached:clear() end) then
            for i = attached:size() - 1, 0, -1 do attached:remove(attached:get(i):getItem()) end
        end
    end)
    pcall(function()
        local items = z:getItemVisuals()
        local parts = BloodBodyPartType.MAX:index()
        for i = 0, items:size() - 1 do
            local iv = items:get(i)
            iv:removeBlood()
            iv:removeDirt()
            for p = 0, parts - 1 do iv:removeHole(p) end
        end
    end)
    z:resetModelNextFrame()
    GF.cleanLookCount = (GF.cleanLookCount or 0) + 1
end

local SPAWN_COOLDOWN_MS = 30000
local lastSpawnAt = -SPAWN_COOLDOWN_MS

-- Eski Emily kopyaları (bir hatayla yeniden doğduysa) dünyadan kaldırılır. Kopya, zombiler yüklendikçe
-- sonradan da gelebildiği için bu tarama Emily varken de ara ara yapılır (GF.sweepStrays).
-- Kayıttan yüklenen zombinin kıyafet kimliği (getPersistentOutfitID) her zaman aynı gelmiyor: Emily o zaman
-- tanınmayıp yenisi doğuyordu, eskisi yanında sıradan bir zombi olarak kalıyordu. Kimlik tutmazsa modData'daki
-- işarete bakılır (dressAsHuman koyar; oyun zombinin modData'sını kayda yazıp geri yükler).
local function isHer(z, state)
    return z:getPersistentOutfitID() == state.id or z:getModData().WPCompanion == true
end

-- Kayıt yüklenince (ya da Emily'nin olduğu yer uzaklaşınca boşaltılıp geri yüklenince) oyunun zombi nüfusu
-- (popman) eski Emily'yi kendi kaydından sıradan bir zombi olarak geri getiriyor: yalnız yeri, yönü ve kıyafet
-- numarası saklanıyor, modData gelmiyor, kimlik de çoğu zaman tutmuyor. Sakladığı yer de çıkıştan birkaç
-- saniye öncesinin yeri olabiliyor (o yüzden "biraz ötede" çıkıyordu). Emily'nin son yeri ve son 30 sn'de
-- geçtiği yerler (state.trail) kaydedilir. Yeniden doğunca 60 sn boyunca bu yerlerin 5 karesinde (elbiseli kadın
-- zombiyse 8 karesinde) beliren her zombi, belirdiği karede (sen görmeden) kaldırılır. Yalnız yeni beliren:
-- dışarıda görülmüş bir zombi sonradan o alana yürürse dokunulmaz (savaşırken elinden kaybolmasın diye).
local Ghost = { MS = 60000, TRAIL_MS = 3000, TRAIL_MAX = 10 }
function Ghost.looksLikeOldHer(z)
    local ok, yes = pcall(function()
        if z:isFemale() == GF.isMale() then return false end
        local o, st = z:getOutfitName(), GF.state(nil)
        return o == CFG.OUTFIT or o == GF.Look.choice().outfit or (st ~= nil and o == st.outfitName)
    end)
    return ok and yes
end

-- Emily'nin geçtiği yerler: 3 sn'de bir, en az 1 kare uzaklaştıysa; son 10 yer (kayıtla birlikte saklanır).
function Ghost.record(state, npc, now)
    if now - (Ghost.trailAt or 0) < Ghost.TRAIL_MS then return end
    Ghost.trailAt = now
    state.trail = state.trail or {}
    local last = state.trail[#state.trail]
    local x, y, z = npc:getX(), npc:getY(), npc:getZ()
    if last and (last[1] - x) ^ 2 + (last[2] - y) ^ 2 < 1 and last[3] == math.floor(z) then return end
    table.insert(state.trail, { x, y, math.floor(z) })
    while #state.trail > Ghost.TRAIL_MAX do table.remove(state.trail, 1) end
end

function Ghost.atSpot(z)
    local g = GF.ghostSpot
    if not g or GF.clock() > g.untilT then return false end
    if z:getModData().WPTest or (GF.testFrozen and GF.testFrozen[z]) then return false end
    if g.seen[z] then return false end
    local zx, zy, zz = z:getX(), z:getY(), math.floor(z:getZ())
    for _, p in ipairs(g.spots) do
        if p[3] == zz then
            local d2 = (zx - p[1]) ^ 2 + (zy - p[2]) ^ 2
            if d2 <= 5 * 5 or (d2 <= 8 * 8 and Ghost.looksLikeOldHer(z)) then return true end
        end
    end
    g.seen[z] = true
    return false
end

local function removeStrays(state)
    local zombies = getCell():getZombieList()
    for i = zombies:size() - 1, 0, -1 do
        local z = zombies:get(i)
        if z ~= GF.npc and not z:isDead() and not GF.isOtherCompanion(z) then
            local id = z:getPersistentOutfitID()
            local stray = GF.npc ~= nil and (isHer(z, state) or Ghost.atSpot(z))
            for _, old in ipairs(state.oldIds or {}) do
                if old == id then stray = true break end
            end
            if stray then
                local _, outfit = pcall(function() return z:getOutfitName() end)
                local _, female = pcall(function() return z:isFemale() end)
                GF.trace("emily: removed an old copy of her (%.0f, %.0f, outfit %s, female %s, id %s)", z:getX(), z:getY(),
                    tostring(outfit), tostring(female), tostring(id))
                z:removeFromWorld()
                z:removeFromSquare()
            end
        end
    end
end

function GF.sweepStrays(player)
    local state = GF.state(player)
    if state and not state.dead and (state.oldIds or GF.npc) then pcall(removeStrays, state) end
end

-- Eski kopyanın çıkabileceği süre içinde mi (OnTick o sürede taramayı her güncellemede yapar).
function GF.ghostWatch()
    return GF.ghostSpot ~= nil and GF.clock() <= GF.ghostSpot.untilT
end

local function spawn(player, state, x, y, z)
    -- Bir şey ters giderse dünyayı Emily'yle doldurmasın: yeniden doğma en fazla 30 sn'de bir (yalnız başarılı
    -- doğumlar sayılır; kare henüz yüklenmediği için olmayan doğum sonraki güncellemede yeniden denenir).
    local now = GF.clock()
    if now - lastSpawnAt < SPAWN_COOLDOWN_MS then return nil end
    local outfit = GF.Look.choice().outfit
    local list = addZombiesInOutfit(math.floor(x), math.floor(y), math.floor(z), 1, outfit, GF.isMale() and 0 or 100,
        false, false, false, false, false, false, (state.health or CFG.MAX_HEALTH) + GF.HEALTH_BUFFER)
    if not list or list:size() == 0 then return nil end
    lastSpawnAt = now
    if state.id then
        state.oldIds = state.oldIds or {}
        table.insert(state.oldIds, state.id)
        while #state.oldIds > 20 do table.remove(state.oldIds, 1) end
    end
    -- Eski Emily'nin son yerleri: oyun onu buralardan birine sıradan zombi olarak geri getirebilir (removeStrays).
    local spots = {}
    for _, p in ipairs(state.trail or {}) do table.insert(spots, p) end
    if state.px then table.insert(spots, { state.px, state.py, math.floor(state.pz or 0) }) end
    if #spots > 0 then
        GF.ghostSpot = { spots = spots, untilT = now + Ghost.MS, seen = {} }
        GF.trace("emily: spawned again, watching %d of her last spots for 60 s", #spots)
    end
    state.trail = {}
    local npc = list:get(0)
    state.id = npc:getPersistentOutfitID()
    -- Kayıt yüklenince ya da uzaklaşıp dönünce de buradan doğar; verdiğin kıyafetler silinmesin diye kayıt yalnız
    -- takım değiştiyse sıfırlanır.
    if (state.outfitName or CFG.OUTFIT) ~= outfit then state.outfit = nil end
    state.outfitName = outfit
    dressAsHuman(npc, state)
    GF.setHealth(npc, state.health or CFG.MAX_HEALTH)
    return npc
end

local function findExisting(state)
    local zombies = getCell():getZombieList()
    local marked = nil
    for i = 0, zombies:size() - 1 do
        local z = zombies:get(i)
        if not z:isDead() then
            if state.id and z:getPersistentOutfitID() == state.id then return z end
            if not marked and z:getModData().WPCompanion == true then marked = z end
        end
    end
    if marked then
        GF.trace("emily: found by her mark, outfit id changed on load (%s -> %s)", tostring(state.id),
            tostring(marked:getPersistentOutfitID()))
        state.id = marked:getPersistentOutfitID()
    end
    return marked
end

local function ensureNpc(player)
    local state = GF.state(player)
    if not state or state.dead then return nil end
    -- Eski görünümlü (Camper kıyafetli) Emily bir kez kaldırılıp yeni kıyafetiyle yeniden doğar. Sandbox'ta
    -- cinsiyet değiştiyse de (oyun zombinin cinsiyetini sonradan değiştirmiyor) aynı şekilde yeniden doğar.
    local gender = GF.Look.choice().gender
    if (state.look or 1) < CFG.LOOK_VERSION or (state.gender or "female") ~= gender then
        local old = GF.npc or findExisting(state)
        if old then
            old:removeFromWorld()
            old:removeFromSquare()
        end
        GF.npc = nil
        state.id = nil
        state.skin = CFG.SKIN
        state.look = CFG.LOOK_VERSION
        state.gender, state.outfit, state.outfitName = gender, nil, nil
    end
    if GF.npc and not GF.npc:isDead() and GF.npc:getCurrentSquare() then return GF.npc end
    GF.npc = findExisting(state)
    removeStrays(state)
    if GF.npc then
        dressAsHuman(GF.npc, state)
        -- Oyun açılınca (ya da onu yeniden bulunca) takipteyse hemen yanında başlar; kayıttaki yerinden
        -- koşup gelmez, sonradan ışınlanmaz.
        if state.mode == "follow" and (math.floor(GF.npc:getZ()) ~= math.floor(player:getZ())
                or GF.npc:DistToSquared(player) > 3 * 3) then
            GF.trace("emily: found %.1f tiles away on load, placing her next to you", math.sqrt(GF.npc:DistToSquared(player)))
            GF.placeNearOnFind = true
        end
        return GF.npc
    end
    -- Bulunamadı: hemen doğar (eskisinin gelmesi beklenmez; gelirse removeStrays kaldırır). Takipteyse oyuncunun
    -- karesinde doğup zemini olan yan kareye konur (çatıda çapraz kare boşluğa denk gelip düşüyordu); beklerken/
    -- evdeyse yeri yüklüyse orada.
    local x, y, z
    local beside = state.mode == "follow" or not state.px
    if beside then
        x, y, z = player:getX(), player:getY(), player:getZ()
    else
        x, y, z = state.px, state.py, state.pz
        if not getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z)) then return nil end
    end
    GF.npc = spawn(player, state, x, y, z)
    if GF.npc and beside then GF.placeNearOnFind = true end
    return GF.npc
end

local function initState(player)
    local md = player:getModData()
    if md.WP_GF then return end
    md.WP_GF = {
        mode = "follow",
        health = CFG.MAX_HEALTH,
        skin = CFG.SKIN,
        look = CFG.LOOK_VERSION,
    }
end

-- ---------------------------------------------------------------- hareket

-- Oyunun yürüme / yol bulma durumu (walktoward, pathfind). isMoving kapalıyken de bu durumda kalabiliyor; o zaman
-- koşma / yürüme animasyonu yerinde oynuyor, pozlar (ateşte ısınma, oturma) hiç başlamıyordu.
local function inMoveState(npc)
    local ok, name = pcall(function() return tostring(npc:getCurrentState()) end)
    return ok and name ~= nil and (string.find(name, "WalkToward", 1, true) ~= nil or string.find(name, "PathFind", 1, true) ~= nil)
end

local function stopMoving(npc)
    npc:getPathFindBehavior2():reset()
    npc:setPath2(nil)
    if npc:isMoving() or inMoveState(npc) then npc:changeState(ZombieIdleState.instance()) end
    npc:setMoving(false)
    npc:setVariable("bPathfind", false)
    pathGoal = nil
end

-- Arada engel yoksa oyun zombiyi "doğrudan yürü" (walktoward) durumuna sokar; bu geçiş zombi "alerted"
-- (bir kez seni fark etmiş) iken hiç olmaz ve alerted oyunda bir daha sıfırlanmaz. Emily bu yüzden açık
-- arazide yerinde sayıyordu. Her yürüme isteğinde "yol bul" (pathfind) durumu zorlanır; o durum alerted'a
-- bakmaz ve düz yolu da hesaplayıp yürür.
local function forcePathfind(npc)
    npc:setVariable("bPathfind", true)
    npc:setMoving(true)
end

-- Hedef tol kareden fazla kaymadıkça yeni yol istenmez: yol hesabı birkaç kare sürer, her saniye yeni
-- istek eskisini iptal ediyordu; hızlandırılmış oyunda yol hiç bitmiyor, Emily koşma pozunda donup
-- kalıyordu. Yeni istek yalnızca hedef kaydıysa ya da 2 sn yerinden kıpırdamadıysa yapılır.
local function pathTo(npc, x, y, z, _, tol)
    tol = tol or 1
    -- Gerçek saat: yol isteği oyun hızından bağımsız cevaplanır; oyun saatiyle 5x'te çok erken yeniden istenirdi.
    local now = getTimestampMs()
    lastPathCall = now
    local g = pathGoal
    local nx, ny = npc:getX(), npc:getY()
    if g and (g.mx - nx) ^ 2 + (g.my - ny) ^ 2 > 0.25 then g.mx, g.my, g.movedAt = nx, ny, now end
    if g and math.abs(g.x - x) < tol and math.abs(g.y - y) < tol and g.z == z
            and now - g.movedAt < 2000 and (npc:isMoving() or now - g.at < 2000) then
        return
    end
    pathGoal = { x = x, y = y, z = z, at = now, mx = nx, my = ny, movedAt = now }
    npc:pathToLocationF(x, y, z)
    forcePathfind(npc)
end

-- Kimse yürütmüyorken (son yol isteğinden 1 sn geçti) hâlâ "yürüyor" durumunda kaldıysa durdurulur;
-- yoksa yürüme animasyonu yerinde donmuş kalıyordu.
local function settle(npc)
    if getTimestampMs() - lastPathCall <= 1000 then return end
    if npc:isMoving() then
        stopMoving(npc)
    elseif inMoveState(npc) then
        GF.trace("emily: stuck in a walking state while standing still, back to idle")
        stopMoving(npc)
    end
end

local function setGait(npc, gait)
    npc:setVariable("WPGait", gait)
end

local function setPose(npc, pose, ms, now)
    npc:setVariable("WPPose", pose)
    poseUntil = ms and (now + ms) or 0
end

-- Işınlanınca düşme hesabı sıfırlanır; yoksa oyun kat farkını düşüş sayar.
-- Oyunun teleportTo'su koordinatı tam sayıya yuvarlıyor (Emily karenin köşesine düşüyordu) ve üzerinde durduğu
-- kareyi (current) yalnız boşsa güncelliyor: üst kata konan Emily'yi oyun hâlâ alt kattaki karede sanıyor,
-- birkaç saniye sonra onu o kareye, alt kata indiriyordu (merdiven takibi, "uyandım alt kattan konuşuyor,
-- yukarıdan düşüyor"). Yer ve kare burada elle verilir.
local function placeAt(npc, s)
    Brain.cur, Brain.data, Brain.done = nil, {}, false
    if GF.dropStaleProps then GF.dropStaleProps(npc) end
    npc:setVariable("WPPose", "none")
    stopMoving(npc)
    local x, y, z = s:getX() + 0.5, s:getY() + 0.5, s:getZ()
    npc:teleportTo(x, y, z)
    npc:setX(x)
    npc:setY(y)
    npc:setZ(z)
    npc:setLastX(x)
    npc:setLastY(y)
    npc:setLastZ(z)
    npc:setCurrent(s)
    pcall(function() npc:setMovingSquareNow() end)
    npc:setLlz(z)
    npc:setFallTime(0)
    npc:setbFalling(false)
    GF.placedAt = s
end

-- Kat değişimi bizim yerleştirmemiz dışında olduysa (oyun düşürdü, merdivenden indi) karar kaydına yazılır.
function GF.watchFloor(npc)
    local z = math.floor(npc:getZ() + 0.01)
    local sq = npc:getCurrentSquare()
    if GF.lastFloor and z ~= GF.lastFloor and not GF.placedAt then
        local was = GF.lastSq
        GF.trace("emily: floor %d -> %d without us (state %s, action %s, was on %s solid %s, now %s)", GF.lastFloor, z,
            tostring(npc:getCurrentState()):match("([%w_]+)@") or "?", tostring(npc:getActionStateName()),
            was and (was:getX() .. "," .. was:getY() .. "," .. was:getZ()) or "-", tostring(was and was:TreatAsSolidFloor()),
            sq and (sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()) or "-")
    end
    if GF.placedAt then
        GF.trace("emily: placed on %d,%d,%d (solid %s, free %s)", GF.placedAt:getX(), GF.placedAt:getY(),
            GF.placedAt:getZ(), tostring(GF.placedAt:TreatAsSolidFloor()), tostring(GF.placedAt:isFree(false)))
    end
    GF.lastFloor, GF.lastSq, GF.placedAt = z, sq, nil
end

-- Oyunun kendi geçiş durumları: pencereden / çitten tırmanma, düşme, yerden kalkma. Bunlar sürerken Emily'ye
-- dokunulmaz; durdurmak ya da yol vermek animasyonu yarıda kesip onu yatay pozda donduruyordu. 5 oyun
-- saniyesinden uzun sürerse ayağa kaldırılıp bulunduğu kareye konur.
local TRANSIT = { "Climb", "Fall", "GetUp", "OnGround", "Stagger" }
local transitSince = nil

local function transitState(npc)
    local ok, name = pcall(function() return tostring(npc:getCurrentState()) end)
    if ok and name then
        for _, p in ipairs(TRANSIT) do
            if string.find(name, p, 1, true) then return name:match("([%w_]+)@") or name end
        end
    end
    local ok2, down = pcall(function() return npc:isOnFloor() or npc:isKnockedDown() end)
    if ok2 and down then return "on the floor" end
    return nil
end

-- Oyunun animasyon durumu (action state) tırmanmadan yalnız "...Finished" işaretiyle çıkar; işareti tırmanma
-- animasyonunun sonu verir. Emily tırmanmanın ortasında zorla ayağa kaldırılınca (ZombieIdleState) işaret hiç
-- gelmiyor, animasyon vault pozunda kalıyordu. Menüdeki Sıfırla da düzeltmiyordu (yalnız Java durumunu
-- değiştiriyordu), kaydı yeniden yüklemek düzeltiyordu. Bitiş işareti burada elle verilir.
GF.CLIMB_DONE = { climbfence = "ClimbFenceFinished", climbwindow = "ClimbWindowFinished" }
function GF.unstickAction(npc)
    local ok, name = pcall(function() return npc:getActionStateName() end)
    local flag = ok and name and GF.CLIMB_DONE[name]
    if not flag then return false end
    npc:setVariable(flag, true)
    GF.trace("emily: animation still in %s after the climb ended, finishing it", tostring(name))
    return true
end

local function recoverTransit(npc)
    pcall(function() npc:setOnFloor(false) end)
    pcall(function() npc:setKnockedDown(false) end)
    pcall(function() npc:setFallOnFront(false) end)
    npc:changeState(ZombieIdleState.instance())
    GF.unstickAction(npc)
    local sq = npc:getCurrentSquare()
    if sq then placeAt(npc, sq) end
end

-- Oyuncunun yanındaki, zemini olan (üst katta boşluk olmayan) ve arası kapalı olmayan bir kareye; yoksa
-- oyuncunun kendi karesine.
local function teleportNear(npc, player)
    local sq = player:getCurrentSquare()
    if not sq then return end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local s = getCell():getGridSquare(sq:getX() + dx, sq:getY() + dy, sq:getZ())
            if s and (dx ~= 0 or dy ~= 0) and s:TreatAsSolidFloor() and s:isFree(false) and not sq:isBlockedTo(s) then
                placeAt(npc, s)
                return
            end
        end
    end
    placeAt(npc, sq)
end

-- ---------------------------------------------------------------- araba
-- Takipteyken arabaya binersen o da biner: yolcu kapısına koşar, kapı açılır, koltuğa oturur, kapı kapanır.
-- Oyunun kendi yolcu sistemiyle oturur (vehicle:enter): araba onu her güncellemede koltuğa taşır, ona
-- çarpmaz (testCollideWithVehicles araçtakilere bakmaz) ve koltukta oyuncu yolcular gibi çizilir.
-- Koltukta yolcu animasyonu oynar (AnimSets/zombie/idle/WP_CompCar, WPPose "car").
-- Arabadayken "Bekle" dersen sen insen de arabada kalır; "Takip et" ya da "Eve dön" deyince iner.
-- Araba state.car'da anahtar kimliği (getKeyId) ve koltuk numarasıyla tutulur; oyun zombi yolcuyu
-- kaydetmediği için kayıt yüklenince yeniden koltuğuna oturtulur.
-- Dosyanın local sınırı (200) dolu olduğu için hepsi tek tabloda.
-- Kapıya varınca kapıyı açar, koltuğa dönüp oturma hareketiyle biner (ENTER_MS). Kapıya BOARD_MS'de varamazsa
-- (yol yok) ya da araba kalkarsa doğrudan koltuğa oturur.
local Car = { BOARD_MS = 15000, BOARD_RADIUS = 20, DOOR_CLOSE_MS = 1400, ENTER_MS = 900 }

function GF.inCar(state)
    return state ~= nil and state.car ~= nil
end

-- Önce ön yolcu koltuğu, sonra arkalar (0 sürücü).
function Car.freeSeat(v)
    for seat = 1, v:getMaxPassengers() - 1 do
        if not v:isSeatOccupied(seat) then return seat end
    end
    return nil
end

-- getCell():getVehicles() bu sürümde bir Set (get(i) yok); iterator ile gezilir.
function Car.findCar(car)
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        local v = it:next()
        if v:getKeyId() == car.key then return v end
    end
    return nil
end

-- Koltuğun dünyadaki yeri; where "inside" (koltuk) ya da "outside" (kapının önü).
function Car.seatPos(v, seat, where)
    local pos = v:getPassengerPosition(seat, where)
    if not pos then return nil end
    local w = Vector3f.new()
    v:getWorldPos(pos:getOffset(), w)
    -- Yükseklik kat sayısı olarak (en yakın kat): kapı noktası zeminin biraz altında çıkabiliyor (-0.05 gibi),
    -- math.floor onu -1. kat yapıyordu; kapı yanında kare bulunamıyor, Emily yanlış kata yol arıyordu.
    return w:x(), w:y(), math.max(0, math.floor(w:z() + 0.5))
end

-- Kapalı yolcu kapısını açıp kapatma animasyonu ve sesi (kapı zaten açıksa dokunulmaz).
function Car.swingDoor(v, seat, player, now)
    pcall(function()
        local part = v:getPassengerDoor(seat)
        if not part or not part:getDoor() or part:getDoor():isOpen() then return end
        v:playPartAnim(part, "Open")
        v:playPartSound(part, player, "Open")
        Car.pendingDoor = { v = v, part = part, at = now + Car.DOOR_CLOSE_MS }
    end)
end

function Car.closePendingDoor(player, now)
    if not Car.pendingDoor or now < Car.pendingDoor.at then return end
    local d = Car.pendingDoor
    Car.pendingDoor = nil
    pcall(function()
        d.v:playPartAnim(d.part, "Close")
        d.v:playPartSound(d.part, player, "Close")
    end)
end

-- Arabanın baktığı yöne döner (araba döndükçe her karede).
function GF.faceCarForward(npc, v)
    local a = v:getWorldPos(0, 0, 1, Vector3f.new())
    local b = v:getWorldPos(0, 0, 0, Vector3f.new())
    local dx, dy = a:x() - b:x(), a:y() - b:y()
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 0.001 then npc:setForwardDirection(dx / len, dy / len) end
end

function Car.holdSeat(npc, v, seat)
    v:setCharacterPosition(npc, seat, "inside")
    local x, y = Car.seatPos(v, seat, "inside")
    if not x or (npc:getX() - x) ^ 2 + (npc:getY() - y) ^ 2 < 0.25 then return end
    npc:setX(x)
    npc:setY(y)
    npc:setZ(v:getZ())
    pcall(function()
        npc:setLastX(x)
        npc:setLastY(y)
        npc:setNextX(x)
        npc:setNextY(y)
    end)
end

function Car.sitIn(state, npc, v, seat)
    Brain.cur, Brain.data, Brain.done = nil, {}, false
    stopMoving(npc)
    npc:changeState(ZombieIdleState.instance())
    -- Çarpışmada oyunun yolculara yara açması zombide çöküyor; koltuğa oturmadan önce kapatılır (WP_CompanionCrash).
    if GF.crash then GF.crash.guard() end
    if not v:enter(seat, npc) then return false end
    v:setCharacterPosition(npc, seat, "inside")
    poseUntil = 0
    npc:setVariable("WPPose", "car")
    GF.faceCarForward(npc, v)
    state.car = { key = v:getKeyId(), seat = seat }
    state.px, state.py, state.pz = v:getX(), v:getY(), v:getZ()
    return true
end

-- Kapının önünde (ya da yakınında) boş, zemini olan, araba olmayan bir kare.
function Car.freeSpotNear(x, y, z)
    local cx, cy, cz = math.floor(x), math.floor(y), math.floor(z)
    for r = 0, 3 do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local s = getCell():getGridSquare(cx + dx, cy + dy, cz)
                    if s and s:TreatAsSolidFloor() and s:isFree(false) and not s:getVehicleContainer() then return s end
                end
            end
        end
    end
    return nil
end

function Car.getOut(player, state, npc, v, now)
    local seat = state.car.seat
    state.car = nil
    local x, y, z
    if v then
        x, y, z = Car.seatPos(v, seat, "outside")
        if npc:getVehicle() == v then
            Car.swingDoor(v, seat, player, now)
            v:exit(npc)
        end
    end
    pcall(function() npc:setCollidable(true) end)
    npc:setVariable("WPPose", "none")
    local s = x and Car.freeSpotNear(x, y, z) or Car.freeSpotNear(player:getX(), player:getY(), player:getZ())
    if s then placeAt(npc, s) end
    GF.trace("emily: got out of the car")
end

-- true dönerse bu güncellemede Emily'nin geri kalanı çalışmaz (arabada ya da arabaya biniyor).
function Car.carTick(player, state, now)
    Car.closePendingDoor(player, now)
    local v = player:getVehicle()
    local npc = GF.npc
    if npc and npc:isDead() then return false end
    if state.car then
        -- Kayıt yeni yüklendiyse ya da araba uzakta kalıp yeniden yüklendiyse elimizdeki Emily dünyada
        -- olmayabilir; ensureNpc yenisini bulur, sonra koltuğa oturtulur.
        if npc and not getCell():getZombieList():contains(npc) then
            GF.npc, npc = nil, nil
        end
        if not npc then return false end
        local car = (v and v:getKeyId() == state.car.key) and v or npc:getVehicle()
        if not car or car:getKeyId() ~= state.car.key then car = Car.findCar(state.car) end
        local stay = state.mode == "wait" or (car ~= nil and v == car)
        if stay and car then
            state.px, state.py, state.pz = car:getX(), car:getY(), car:getZ()
            if npc:getVehicle() ~= car then
                local seat = car:getCharacter(state.car.seat) == nil and state.car.seat or Car.freeSeat(car)
                if not seat or not Car.sitIn(state, npc, car, seat) then Car.getOut(player, state, npc, nil, now) end
            end
            return true
        end
        -- Arabası yüklü değilken beklemedeyse olduğu yerde kalır.
        if stay then return true end
        Car.getOut(player, state, npc, car, now)
        return true
    end
    if not npc or not v or state.mode ~= "follow" or npc:getVehicle() then
        Car.boardSince, Car.entering = nil, nil
        return false
    end
    local seat = Car.freeSeat(v)
    if not seat or npc:DistToSquared(v) > Car.BOARD_RADIUS * Car.BOARD_RADIUS then
        Car.boardSince, Car.entering = nil, nil
        return false
    end
    Car.boardSince = Car.boardSince or now
    local ox, oy, oz = Car.seatPos(v, seat, "outside")
    local moving = math.abs(v:getCurrentSpeedKmHour()) > 5
    -- Kapı önü noktası arabanın çarpışma alanına girebiliyor; oraya yol bulunamıyor, Emily yerinde bekleyip
    -- 15 sn sonra koltuğa ışınlanıyordu. Yürüyeceği yer kapının yanındaki boş karenin ortası.
    -- Kare bulunamazsa (araba yanındaki kareler dolu sayılabiliyor) kapı noktası arabanın ortasından dışarı
    -- doğru 1 kare itilir: arabanın çarpışma alanının dışında kalır, yol bulunur.
    local spot = ox and Car.freeSpotNear(ox, oy, oz)
    local sx, sy = ox, oy
    if spot then
        sx, sy = spot:getX() + 0.5, spot:getY() + 0.5
    elseif ox then
        local dx, dy = ox - v:getX(), oy - v:getY()
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0.01 then sx, sy = ox + dx / len, oy + dy / len end
    end
    local atDoor = ox ~= nil and ((npc:getX() - ox) ^ 2 + (npc:getY() - oy) ^ 2 < 1.0
        or ((npc:getX() - sx) ^ 2 + (npc:getY() - sy) ^ 2 < 0.36 and (npc:getX() - ox) ^ 2 + (npc:getY() - oy) ^ 2 < 2.6))
    local e = Car.entering
    if e and (e.v ~= v or e.seat ~= seat) then e, Car.entering = nil, nil end
    -- Kapıda: kapı açılır, koltuğa döner, oturma hareketi; bitince koltukta.
    if atDoor and not moving and not e then
        stopMoving(npc)
        Car.swingDoor(v, seat, player, now)
        local ix, iy = Car.seatPos(v, seat, "inside")
        if ix then npc:faceLocationF(ix, iy) end
        setPose(npc, "sitdown", nil, now)
        Car.entering = { v = v, seat = seat, at = now + Car.ENTER_MS }
        GF.trace("emily: at the car door (seat %d), getting in", seat)
        return true
    end
    if (e and (now >= e.at or moving)) or moving or now - Car.boardSince > Car.BOARD_MS then
        Car.boardSince, Car.entering = nil, nil
        if Car.sitIn(state, npc, v, seat) then
            GF.boardedAtDoor = e ~= nil
            GF.trace("emily: got into the car (seat %d%s)", seat, e and "" or ", without walking to the door")
        end
        return true
    end
    if e then return true end
    if GF.tracing() and now - (Car.dbgAt or 0) > 2000 then
        Car.dbgAt = now
        GF.trace("emily: boarding, at %.1f,%.1f, door %s, walking to %s (spot %s), moving %s, state %s, action %s",
            npc:getX(), npc:getY(), ox and string.format("%.1f,%.1f,%s (car z %.2f)", ox, oy, tostring(oz), v:getZ()) or "-",
            sx and string.format("%.1f,%.1f", sx, sy) or "-", tostring(spot ~= nil), tostring(npc:isMoving()),
            tostring(npc:getCurrentState()):match("([%w_]+)@") or "?", tostring(npc:getActionStateName()))
        local ds = ox and getCell():getGridSquare(math.floor(ox), math.floor(oy), math.floor(oz))
        if ds and not spot then
            GF.trace("emily: door square %d,%d,%d: solid %s, free %s, vehicle %s", ds:getX(), ds:getY(), ds:getZ(),
                tostring(ds:TreatAsSolidFloor()), tostring(ds:isFree(false)), tostring(ds:getVehicleContainer() ~= nil))
        end
    end
    setGait(npc, "run")
    pathTo(npc, sx or v:getX(), sy or v:getY(), oz or v:getZ(), now, 0.5)
    return true
end

-- Düşüp yere yığılınca ya da sürünen zombiye dönüşünce ayağa kaldırılır.
local function keepStanding(npc)
    if npc:isCrawling() or npc:isBecomeCrawler() or not npc:isCanWalk() then
        npc:setBecomeCrawler(false)
        npc:setCanWalk(true)
        if npc:isCrawling() then npc:toggleCrawling() end
    end
    if npc:isFakeDead() then npc:setFakeDead(false) end
    if npc:isSitAgainstWall() then npc:setSitAgainstWall(false) end
end

-- Koşarken ilerleyemiyorsa (1.5 sn'de yarım kareden az) 20 sn yürür. Koşu animasyonu bazı durumlarda onu
-- yerinde saydırabiliyor; böyle olursa takılıp ışınlanmak yerine yürüyerek gelir.
local runFrom, runAt, runOffUntil = nil, 0, 0
local function runWorks(npc, now)
    if now < runOffUntil then return false end
    if not runFrom or now - runAt > 3000 then
        runFrom, runAt = { npc:getX(), npc:getY() }, now
        return true
    end
    if now - runAt >= 1500 then
        local moved = math.sqrt((npc:getX() - runFrom[1]) ^ 2 + (npc:getY() - runFrom[2]) ^ 2)
        runFrom, runAt = { npc:getX(), npc:getY() }, now
        if moved < 0.5 then
            runOffUntil = now + 20000
            GF.trace("emily: running but not moving (%.2f tiles in 1.5 s), walking for 20 s", moved)
            return false
        end
    end
    return true
end
GF.runBlockedUntil = function() return runOffUntil end

-- Takılma: gitmesi gerekirken yerinden kıpırdamadan geçen süre (kapalı kapı, çit, ulaşılamayan yer).
local stuckX, stuckY, stuckSince = nil, nil, nil
local function stuckFor(npc, now)
    local x, y = npc:getX(), npc:getY()
    if not stuckX or (x - stuckX) ^ 2 + (y - stuckY) ^ 2 > 0.6 * 0.6 then
        stuckX, stuckY, stuckSince = x, y, now
        return 0
    end
    return now - stuckSince
end
local function resetStuck()
    stuckX, stuckY, stuckSince = nil, nil, nil
end

-- ---------------------------------------------------------------- dövüş

local function courage(state)
    local kills = state.kills or 0
    return kills >= 25 and 2 or (kills >= 8 and 1 or 0)
end

local function isDown(z)
    return z:isOnFloor() or z:isKnockedDown()
end

-- Zombi ona sırtını dönmüş mü: zombinin baktığı yön ile zombiden NPC'ye giden yön arasındaki açı.
local function backTurnedTo(z, npc)
    local fx, fy = z:getForwardDirection():getX(), z:getForwardDirection():getY()
    local dx, dy = npc:getX() - z:getX(), npc:getY() - z:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then return false end
    return (fx * dx + fy * dy) / len < -0.3
end

-- Cesaret: başta yalnız sana yönelip sırtını ona dönmüş zombiye girer, sonra cesaretlenir. Ama zombi sana
-- yönelmiş ve dibine girmişse (2.5 kare) her zaman yardıma koşar: kamp ateşinde yanındaki zombiye dokunmuyordu.
local function pickTarget(player, npc, nearby, brave)
    local best, bestD
    for _, z in ipairs(nearby) do
        local ok
        if isDown(z) or brave >= 2 then
            ok = true
        elseif z:getTarget() == player and dist2(z, player) <= 2.5 * 2.5 then
            ok = true
        elseif brave == 1 then
            ok = z:getTarget() == player or backTurnedTo(z, npc)
        else
            ok = z:getTarget() == player and backTurnedTo(z, npc)
        end
        if ok then
            local d = dist2(z, npc)
            if not bestD or d < bestD then best, bestD = z, d end
        end
    end
    return best
end

-- Ulaşamadığı zombi (çitin, duvarın öbür yanı): 4 sn yaklaşamazsa 20 sn boyunca o zombiyle uğraşmaz.
-- Takipteyken senden 8 kareden uzaktaki zombilerin peşine düşmez.
local ignoreUntil = {}
local chase = { z = nil, since = 0, best = 0, last = 0 }

local function reachableTargets(player, npc, state, nearby, now)
    local list = {}
    for _, z in ipairs(nearby) do
        local ignored = ignoreUntil[z] and now < ignoreUntil[z]
        if not ignored and (state.mode ~= "follow" or dist2(z, player) <= 8 * 8) then table.insert(list, z) end
    end
    return list
end

local function gaveUpOn(target, npc, now)
    local d = dist2(target, npc)
    -- Kovalama ara verdiyse (1 sn) baştan sayılır: oyun zombi nesnelerini yeniden kullanıyor, eski bir
    -- kovalamanın süresi yeni zombiye kalıp onu hemen "ulaşılamaz" sayıyordu.
    if target ~= chase.z or now - chase.last > 1000 then chase.z, chase.since, chase.best = target, now, d end
    chase.last = now
    if d < chase.best - 0.25 then chase.best, chase.since = d, now end
    if d > CFG.ATTACK_RANGE * CFG.ATTACK_RANGE and now - chase.since > 4000 then
        for z, t in pairs(ignoreUntil) do
            if now >= t then ignoreUntil[z] = nil end
        end
        ignoreUntil[target] = now + 20000
        chase.z = nil
        return true
    end
    return false
end

-- Kare kare yürüyerek arada duvar/çit var mı bakar.
local function clearLine(from, to)
    local cell = getCell()
    local x0, y0, z = from:getX(), from:getY(), from:getZ()
    local x1, y1 = to:getX(), to:getY()
    local dx, dy = math.abs(x1 - x0), math.abs(y1 - y0)
    local sx, sy = x0 < x1 and 1 or -1, y0 < y1 and 1 or -1
    local err = dx - dy
    local current = from
    while x0 ~= x1 or y0 ~= y1 do
        local e2 = 2 * err
        if e2 > -dy then err = err - dy; x0 = x0 + sx end
        if e2 < dx then err = err + dx; y0 = y0 + sy end
        local nextSquare = cell:getGridSquare(x0, y0, z)
        if not nextSquare or current:isBlockedTo(nextSquare) then return false end
        current = nextSquare
    end
    return true
end

-- ---------------------------------------------------------------- silah

local function meleeType(state)
    return state.weapon and state.weapon.type or CFG.DEFAULT_WEAPON
end

local weaponItems = {}
local function weaponItem(fullType)
    if not weaponItems[fullType] then weaponItems[fullType] = instanceItem(fullType) end
    return weaponItems[fullType]
end

local function equip(npc, fullType)
    local item = weaponItem(fullType)
    if item and npc:getPrimaryHandItem() ~= item then pcall(function() npc:setPrimaryHandItem(item) end) end
end

local function unequip(npc)
    if npc:getPrimaryHandItem() then pcall(function() npc:setPrimaryHandItem(nil) end) end
end

-- Verilen silah her kullanımda oyunun kendi yıpranma şansıyla (1/ConditionLowerChance) yıpranır.
-- slot: "weapon" (yakın dövüş) ya da "bow".
local function wearWeapon(player, npc, state, slot)
    local w = state[slot]
    if not w then return end
    local item = weaponItem(w.type)
    local chance = item and item:getConditionLowerChance() or 10
    if ZombRand(math.max(1, chance)) ~= 0 then return end
    w.cond = (w.cond or 1) - 1
    if w.cond > 0 then return end
    state[slot] = nil
    npc:playSound("LongStickBreak")
    HaloTextHelper.addBadText(player, GF.text("IGUI_WP_GF_WeaponBroke", item and item:getDisplayName() or w.type))
    unequip(npc)
end

local function hurtZombie(player, state, z, dmg)
    local health = z:getHealth() - dmg
    if health <= 0 then
        z:setHealth(0)
        z:Kill(player)
        state.kills = (state.kills or 0) + 1
        -- İlk günlerde öldürmeye verdiği tepkiyi WP_CompanionHeart söyler (şüphe, kabulleniş).
        if not (GF.onKill and GF.onKill(state)) then bark("Kill") end
        return true
    end
    z:setHealth(health)
    return false
end

-- Senin o silah türündeki becerin (0-10). Okunamazsa nil: eski davranış (%70 hasar, hep isabet).
local WEAPON_PERKS = { { "AXE", "Axe" }, { "SPEAR", "Spear" }, { "LONG_BLADE", "LongBlade" },
    { "SMALL_BLADE", "SmallBlade" }, { "SMALL_BLUNT", "SmallBlunt" }, { "BLUNT", "Blunt" } }
local function weaponSkill(player, item)
    local ok, level = pcall(function()
        local script = item and item:getScriptItem()
        for _, p in ipairs(WEAPON_PERKS) do
            if script and script:containsWeaponCategory(WeaponCategory[p[1]]) then
                return player:getPerkLevel(Perks[p[2]])
            end
        end
        return player:getPerkLevel(Perks.Blunt)
    end)
    return ok and tonumber(level) or nil
end

local function strike(player, npc, z, state, now, poseMs)
    nextAttack = now + CFG.ATTACK_MS
    GF.lastFight = now
    lastCombat = now
    equip(npc, meleeType(state))
    npc:faceThisObject(z)
    stopMoving(npc)
    local down = isDown(z)
    setPose(npc, down and "attackfloor" or "attack", poseMs or 900, now)
    if GF.onStrike then GF.onStrike(state) end
    local item = weaponItem(meleeType(state))
    local lo, hi = 0.5, 1.0
    if item and item.getMinDamage then lo, hi = item:getMinDamage(), item:getMaxDamage() end
    -- Senin becerine göre: hasar silahın %50'si (beceri 0) ile %110'u (beceri 10) arası, isabet %70 ile %95
    -- arası. Yerdeki zombiye 1.5 kat ve hep isabet. Beceri okunamazsa %70 hasar, hep isabet.
    local skill = weaponSkill(player, item)
    local mult = skill and (0.5 + 0.06 * skill) or 0.7
    if skill and not down and ZombRand(100) >= 70 + skill * 2.5 then
        GF.trace("emily: missed (skill %d)", skill)
        return
    end
    local sound = item and item.getZombieHitSound and item:getZombieHitSound()
    z:playSound((sound and sound ~= "") and sound or "CrudeSpearHit")
    hurtZombie(player, state, z, ZombRandFloat(lo, math.max(lo, hi)) * mult * (down and 1.5 or 1))
    wearWeapon(player, npc, state, "weapon")
end

local function canShoot(state)
    return state.bow and CFG.BOWS[state.bow.type] and (state.arrows or 0) > 0
end

-- Ok hedefi: menzilde, çok yakında olmayan, görüş hattı açık; önce sana yönelenler.
local function bowTarget(player, npc, brave)
    local from = npc:getCurrentSquare()
    if not from then return nil end
    local best, bestD
    for _, z in ipairs(hostileZombies(npc, CFG.BOW_RANGE)) do
        local d = dist2(z, npc)
        local threat = z:getTarget() == player or dist2(z, player) < 36 or brave >= 1
        local zsq = z:getCurrentSquare()
        if d > CFG.BOW_MIN * CFG.BOW_MIN and threat and zsq and clearLine(from, zsq) then
            local pd = dist2(z, player)
            if not bestD or pd < bestD then best, bestD = z, pd end
        end
    end
    return best
end

local function shoot(player, npc, z, state, now)
    local bowType = state.bow.type
    nextShot = now + CFG.BOWS[bowType]
    GF.lastFight = now
    lastCombat = now
    equip(npc, bowType)
    npc:faceThisObject(z)
    stopMoving(npc)
    setPose(npc, "shoot", 700, now)
    state.arrows = state.arrows - 1
    local item = weaponItem(bowType)
    local swing = item and item:getSwingSound()
    npc:playSound((swing and swing ~= "") and swing or "CrudeSpearSwing")
    addSound(npc, npc:getX(), npc:getY(), npc:getZ(), 6, 6)
    if ZombRand(100) < 45 + courage(state) * 12 then
        z:playSound("CrudeSpearHit")
        local lo, hi = 0.8, 1.3
        if item and item.getMinDamage then lo, hi = item:getMinDamage(), item:getMaxDamage() end
        hurtZombie(player, state, z, ZombRandFloat(lo, math.max(lo, hi)) * 0.8)
        local recover = (SandboxVars.WildernessProgression or {}).ArrowRecoverChance or 60
        local zsq = z:getCurrentSquare()
        if zsq and ZombRand(100) < recover then
            zsq:AddWorldInventoryItem(CFG.ARROW, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0)
        end
    end
    wearWeapon(player, npc, state, "bow")
    if (state.arrows or 0) <= 0 then bark("NoArrows") end
end

local function flee(npc, nearby, now)
    local ax, ay = 0, 0
    for _, z in ipairs(nearby) do
        ax = ax + (npc:getX() - z:getX())
        ay = ay + (npc:getY() - z:getY())
    end
    local len = math.sqrt(ax * ax + ay * ay)
    if len < 0.01 then ax, ay, len = 1, 0, 1 end
    GF.lastFight = now
    setGait(npc, "run")
    pathTo(npc, npc:getX() + ax / len * 8, npc:getY() + ay / len * 8, npc:getZ(), now)
end

-- Dibine çok zombi girdi: zombilerin tersinden oyuncunun arkasına çekilir, yolda yanındakine vurur.
-- Oyuncunun arkası da doluysa ya da oyuncu yakında değilse panikleyip kaçar.
local function retreat(player, npc, state, close, nearby, now)
    GF.lastFight = now
    lastCombat = now
    local cx, cy = 0, 0
    for _, z in ipairs(close) do
        cx, cy = cx + z:getX(), cy + z:getY()
    end
    cx, cy = cx / #close, cy / #close
    local vx, vy = player:getX() - cx, player:getY() - cy
    local len = math.sqrt(vx * vx + vy * vy)
    local playerNear = state.mode == "follow" and dist2(player, npc) < 64 and len > 0.01
    local bx, by
    local blocked = not playerNear or #nearby >= CFG.OVERRUN_COUNT
    if not blocked then
        bx, by = player:getX() + vx / len * 1.6, player:getY() + vy / len * 1.6
        for _, z in ipairs(hostileZombies(player, 4)) do
            if not isDown(z) and (z:getX() - bx) ^ 2 + (z:getY() - by) ^ 2 < 2.5 * 2.5 then
                blocked = true
                break
            end
        end
    end
    if blocked then
        bark("Surrounded")
        flee(npc, nearby, now)
        return
    end
    -- Geri çekilirken yanındakine bir vuruş (kısa duruşla).
    if now >= nextAttack then
        for _, z in ipairs(close) do
            if dist2(z, npc) <= CFG.ATTACK_RANGE * CFG.ATTACK_RANGE and not isDown(z) then
                strike(player, npc, z, state, now, 500)
                return
            end
        end
    end
    bark("Retreat")
    equip(npc, meleeType(state))
    setGait(npc, "run")
    pathTo(npc, bx, by, player:getZ(), now)
end

-- Canı bitince: ölmez, dinlenmeye çekilir. Evi varsa eve geçer (zombilerin arasından yürümek yerine),
-- yoksa olduğu yerde oturur. Dinlenirken zombiler onunla uğraşmaz; süre bitince canı yarıya dolmuş kalkar.
function GF.knockOut(player, npc, state)
    state.health = CFG.MAX_HEALTH * 0.25
    GF.setHealth(npc, state.health)
    stopMoving(npc)
    local hours = getGameTime():getWorldAgeHours()
    local name = GF.name()
    local home = state.hx and getCell():getGridSquare(math.floor(state.hx), math.floor(state.hy), math.floor(state.hz or 0))
    if home then
        placeAt(npc, home)
        state.restUntil = hours + CFG.REST_HOURS_HOME
        HaloTextHelper.addBadText(player, GF.text("IGUI_WP_GF_DownedHome", name))
    else
        state.restUntil = hours + CFG.REST_HOURS_FIELD
        HaloTextHelper.addBadText(player, GF.text("IGUI_WP_GF_Downed", name))
    end
    GF.trace("emily: knocked out, resting until world hour %.1f (%s)", state.restUntil, home and "home" or "here")
end

-- Dinlenirken oturur ve sana bakar; başka hiçbir şey yapmaz. Bitince canı yarıya dolar, eski moduna döner.
local function resting(player, npc, state, now)
    if not state.restUntil then return false end
    if getGameTime():getWorldAgeHours() >= state.restUntil then
        state.restUntil = nil
        state.health = math.max(state.health or 0, CFG.MAX_HEALTH * 0.5)
        HaloTextHelper.addGoodText(player, GF.text("IGUI_WP_GF_Recovered", GF.name()))
        setPose(npc, "none", nil, now)
        return false
    end
    if npc:isMoving() then stopMoving(npc) end
    setPose(npc, "sit", nil, now)
    if dist2(player, npc) <= 12 * 12 then npc:faceThisObject(player) end
    return true
end

-- Zombiler onu fark eder, üstüne yürür ve yanındayken vurur.
local function zombiesHuntNpc(player, npc, state, now)
    for _, z in ipairs(hostileZombies(npc, CFG.NOTICE_RADIUS)) do
        local d = dist2(z, npc)
        if z:getTarget() == nil and not z:isOnFloor() and d < dist2(z, player) then
            z:pathToCharacter(npc)
        end
        if d < 0.85 * 0.85 and not z:isOnFloor() and not z:isKnockedDown() and (zombieHitAt[z] or 0) <= now then
            zombieHitAt[z] = now + CFG.ZOMBIE_HIT_MS
            z:faceThisObject(npc)
            if ZombRand(100) < 40 then
                state.health = (state.health or CFG.MAX_HEALTH) - ZombRandFloat(0.12, 0.25)
                GF.setHealth(npc, math.max(0.01, state.health))
                bark("Hurt")
                if state.health <= 0 then
                    GF.knockOut(player, npc, state)
                    return true
                end
            end
        end
    end
    return false
end

-- ---------------------------------------------------------------- günlük davranış

local function anchorFor(player, state)
    if state.mode == "follow" then return player:getX(), player:getY(), player:getZ() end
    return state.px, state.py, state.pz
end

local function nearFireSpot(npc)
    if not CCampfireSystem or not CCampfireSystem.instance then return nil end
    local sq = npc:getCurrentSquare()
    if not sq then return nil end
    for x = sq:getX() - 4, sq:getX() + 4 do
        for y = sq:getY() - 4, sq:getY() + 4 do
            local s = getCell():getGridSquare(x, y, sq:getZ())
            local fire = s and CCampfireSystem.instance:getLuaObjectOnSquare(s)
            if fire and fire.isLit then return s end
        end
    end
    return nil
end

-- Takipte duracağı yer: senin ~1.3 kare arkan (baktığın yönün tersi), biraz yanda; önüne geçip yolunu kapatmaz.
-- Uygun kare yoksa (duvar, eşya) diğer yan, o da yoksa tam arkan, en son senin yanın.
local followGoal = nil
local function followSpot(player)
    local fwd = player:getForwardDirection()
    local fx, fy = fwd:getX(), fwd:getY()
    local px, py = player:getX(), player:getY()
    local z = math.floor(player:getZ())
    local psq = player:getCurrentSquare()
    local spots = {
        { px - fx * 1.3 - fy * 0.7, py - fy * 1.3 + fx * 0.7 },
        { px - fx * 1.3 + fy * 0.7, py - fy * 1.3 - fx * 0.7 },
        { px - fx * 1.5, py - fy * 1.5 },
    }
    for _, c in ipairs(spots) do
        local s = getCell():getGridSquare(math.floor(c[1]), math.floor(c[2]), z)
        if s and psq and s ~= psq and s:TreatAsSolidFloor() and s:isFree(false) and not psq:isBlockedTo(s) then
            return c[1], c[2], z
        end
    end
    return px, py, z
end

-- Takip hedefi seninle birlikte kayar; 1.5 kareden az kaymışsa eski yol sürer.
local function followTo(npc, x, y, z, now)
    followGoal = true
    pathTo(npc, x, y, z, now, 1.5)
end

-- Bakış: bir anda dönmek yerine saniyede ~150 derece döner. Çoğunlukla sana bakar; arada yürüdüğün yöne
-- ya da rastgele bir yöne göz gezdirip yine sana döner (Alyx / Elizabeth gibi).
-- Karar kodu nereye bakacağını söyler (lookAt); dönüşü her karede çalışan gazeFrame yapar (karar kodu
-- 0.3 sn'de bir çalıştığı için dönüş kesik kesik olmasın). Yürürken yönü yürüyüş belirler.
local TURN_RATE = math.rad(150)
local gaze = { at = 0, last = 0, want = nil }
local function lookAt(x, y) gaze.want = { x, y } end
local function lookStop() gaze.want = nil end
local function turnToward(npc, tx, ty, now) lookAt(tx, ty) end

local function gazeFrame(npc, now)
    local dt = math.min(0.35, math.max(0, now - gaze.last) / 1000)
    gaze.last = now
    local w = gaze.want
    if not w or npc:isMoving() then return end
    local tx, ty = w[1], w[2]
    local want = math.atan2(ty - npc:getY(), tx - npc:getX())
    local fwd = npc:getForwardDirection()
    local cur = math.atan2(fwd:getY(), fwd:getX())
    local diff = (want - cur + math.pi) % (2 * math.pi) - math.pi
    local step = TURN_RATE * dt
    if math.abs(diff) <= step then cur = want elseif diff > 0 then cur = cur + step else cur = cur - step end
    npc:setForwardDirection(math.cos(cur), math.sin(cur))
end

local function faceYou(player, npc)
    local now = GF.clock()
    if now >= gaze.at then
        local r = ZombRand(100)
        -- Yarı yarıya sana, kalanında yürüdüğün yöne ya da etrafa bakar (sağa sola göz gezdirir).
        gaze.kind = r < 50 and "you" or ((r < 68 and player:isPlayerMoving()) and "ahead" or "around")
        gaze.at = now + (gaze.kind == "you" and ZombRand(3000, 7000) or ZombRand(1500, 3500))
        local a = ZombRandFloat(0, 6.283)
        gaze.ax, gaze.ay = npc:getX() + math.cos(a) * 5, npc:getY() + math.sin(a) * 5
    end
    local tx, ty = player:getX(), player:getY()
    if gaze.kind == "ahead" then
        local f = player:getForwardDirection()
        tx, ty = tx + f:getX() * 6, ty + f:getY() * 6
    elseif gaze.kind == "around" then
        tx, ty = gaze.ax, gaze.ay
    elseif math.floor(player:getZ()) ~= math.floor(npc:getZ()) or dist2(player, npc) > 12 * 12 then
        return
    end
    turnToward(npc, tx, ty, now)
end

-- Boşta dururken ara sıra küçük bir hareket (gerinme, esneme, ağırlık değiştirme...). Süreler ms.
local EMOTES = { ShiftWeight = 4000, Sway = 4800, TiredStretch = 2800, Yawn = 2800, WipeBrow = 2000,
    PullAtCollar = 3200, Undecided = 2200, ChewNails = 4000, Shrug = 1700, Shiver = 3200, Sneeze = 2000,
    WipeLeftArm = 2700, WipeRightArm = 2700, WipeTorso = 2800, WipeLeftLeg = 2700, Cough = 2800,
    -- Yalnız konuşma ve olaylarla gelenler (GF.gesture); kendiliğinden seçilmez.
    WaveHi = 1700, WaveBye = 2850, Clap = 2000, ThumbsUp = 1700, Yes = 2000, Salute = 2200,
    ThankYou = 1500 }
-- Kolunu / üstünü / bacağını silkeler, ağırlığını verir, sallanır... Esneme ve gerinme yalnızca akşam ve sabah.
local OUTSIDE_EMOTES = { "ShiftWeight", "Sway", "TiredStretch", "Undecided", "WipeBrow", "Shrug", "WipeLeftArm", "WipeRightArm",
                         "WipeLeftLeg", "WipeTorso" }
local INSIDE_EMOTES = { "ShiftWeight", "Sway", "TiredStretch", "ChewNails", "PullAtCollar", "Shrug", "WipeTorso", "WipeLeftArm",
                        "WipeRightArm" }
local nextEmote = 0
local function maybeEmote(npc, now)
    if npc:isMoving() then return false end
    if nextEmote == 0 then nextEmote = now + ZombRand(3000, 8000) end
    if now < nextEmote then return false end
    -- Hareketsiz dikilmek ürkütücü duruyordu: 6-15 sn'de bir küçük bir hareket.
    nextEmote = now + ZombRand(6000, 15000)
    if #hostileZombies(npc, 10) > 0 then return false end
    local sq = npc:getCurrentSquare()
    local list = (sq and sq:isOutside()) and OUTSIDE_EMOTES or INSIDE_EMOTES
    local name = list[ZombRand(#list) + 1]
    if sq and sq:isOutside() and getClimateManager():getTemperature() < 5 and ZombRand(100) < 50 then name = "Shiver" end
    local h = getGameTime():getTimeOfDay()
    if (h >= 20 or h < 1 or (h >= 6 and h < 9)) and ZombRand(100) < 25 then name = "Yawn" end
    local r = ZombRand(100)
    if r < 3 then name = "Sneeze" elseif r < 5 then name = "Cough" end
    setPose(npc, "e_" .. name, EMOTES[name], now)
    return true
end

-- Konuşmaya ya da bir olaya eşlik eden hareket (teşekkür, alkış, el sallama...). GF.gesture bir istek bırakır;
-- Emily boşta ve ayaktayken (boşta durumu, sohbet için yanına gelmişken, gezinirken) birkaç saniye içinde oynar,
-- fırsat çıkmazsa istek düşer. Yürürken, otururken, bir iş ya da uğraştayken, arabada ve yakında zombi
-- varken oynamaz. Her hareketin kendi bekleme süresi var; iki hareket arasında en az 15 sn.
GF.GESTURE = { GAP_MS = 15000, COOLDOWN_MS = 90000, TTL_MS = 5000,
               COOLDOWN = { WaveBye = 300000, WaveHi = 120000, Clap = 300000 } }
GF.gestureLast = {}

function GF.gesture(name, ttl)
    if not EMOTES[name] then return false end
    if GF.together and GF.together.active() then return false end
    local now = GF.clock()
    local last = GF.gestureLast[name]
    if last and now - last < (GF.GESTURE.COOLDOWN[name] or GF.GESTURE.COOLDOWN_MS) then return false end
    if GF.gestureAt and now - GF.gestureAt < GF.GESTURE.GAP_MS then return false end
    GF.gestureWant = { name = name, untilT = now + (ttl or GF.GESTURE.TTL_MS) }
    return true
end

function GF.playGesture(npc, player, now)
    local want = GF.gestureWant
    if not want then return false end
    if now > want.untilT then
        GF.gestureWant = nil
        return false
    end
    if poseUntil > now or npc:isMoving() or npc:isOnFloor() or npc:getVehicle() then return false end
    local pose = npc:getVariableString("WPPose") or ""
    if pose ~= "" and pose ~= "none" then return false end
    GF.gestureWant = nil
    if #hostileZombies(npc, 10) > 0 then return false end
    GF.gestureLast[want.name], GF.gestureAt = now, now
    if player and dist2(player, npc) < 15 * 15 then npc:faceThisObject(player) end
    setPose(npc, "e_" .. want.name, EMOTES[want.name], now)
    GF.trace("emily: gesture %s", want.name)
    return true
end

-- Uzun süre (1 oyun saati) dışarıdaysan ve eve döndüğünde seni görüyorsa el sallar.
function GF.watchHomecoming(player, npc, state)
    if state.mode ~= "home" or not state.hx then
        state.awayAt = nil
        return
    end
    local px, py = player:getX(), player:getY()
    local a = GF.chores and GF.chores.homeArea(state)
    local home
    if a then
        home = px >= a.x1 - 2 and px < a.x2 + 3 and py >= a.y1 - 2 and py < a.y2 + 3
    else
        home = (px - state.hx) ^ 2 + (py - state.hy) ^ 2 < 100
    end
    local hours = getGameTime():getWorldAgeHours()
    if not home then
        state.awayAt = state.awayAt or hours
        return
    end
    if state.awayAt and hours - state.awayAt >= 1 and math.floor(npc:getZ()) == math.floor(player:getZ())
            and npc:DistToSquared(player) < 20 * 20 then
        GF.trace("emily: you are back home after %.1f h", hours - state.awayAt)
        GF.gesture("WaveHi", 30000)
    end
    state.awayAt = nil
end

-- Evdeyken ziyaret: sen de evin alanındaysan, eline iş yokken 4-9 dakikada bir yanına gelir, sohbet açar,
-- konuşma bitene kadar (en fazla 30 sn) yanında kalır, sonra işine döner. Etrafta zombi varken gelmez.
local VISIT_MIN_MS, VISIT_MAX_MS = 240000, 540000
local visit = nil
local nextVisit = 0
local function homeVisit(player, npc, state, now)
    if state.mode ~= "home" or not state.hx then
        visit = nil
        return false
    end
    if nextVisit == 0 then nextVisit = now + ZombRand(VISIT_MIN_MS, VISIT_MAX_MS) end
    local d = math.sqrt(npc:DistToSquared(player))
    local sameFloor = math.floor(npc:getZ()) == math.floor(player:getZ())
    if not visit then
        if now < nextVisit or not sameFloor or d > 20 or (GF.chores and GF.chores.busy()) then return false end
        local a = GF.chores and GF.chores.homeArea(state)
        local px, py = player:getX(), player:getY()
        local home = a and px >= a.x1 and px < a.x2 + 1 and py >= a.y1 and py < a.y2 + 1
        if not home or #hostileZombies(player, 10) > 0 then
            nextVisit = now + 60000
            return false
        end
        visit = { untilT = now + 60000 }
        GF.trace("emily: coming over to chat")
    end
    local done = now > visit.untilT or d > 25 or not sameFloor or #hostileZombies(player, 8) > 0
    if visit.talked and WP.GFTalkBusy and not WP.GFTalkBusy() and now > visit.talkedAt + 6000 then done = true end
    if done then
        visit = nil
        nextVisit = now + ZombRand(VISIT_MIN_MS, VISIT_MAX_MS)
        return false
    end
    if d > 1.9 then
        setPose(npc, "none", nil, now)
        setGait(npc, "walk")
        -- Senin yanına, onun geldiği taraftan.
        pathTo(npc, player:getX() + (npc:getX() - player:getX()) / d * 1.2,
            player:getY() + (npc:getY() - player:getY()) / d * 1.2, player:getZ(), now)
        return true
    end
    if npc:isMoving() then stopMoving(npc) end
    if GF.playGesture(npc, player, now) then return true end
    turnToward(npc, player:getX(), player:getY(), now)
    if not visit.talked then
        visit.talked = true
        visit.talkedAt = now
        visit.untilT = now + 30000
        if WP.GFTalk then WP.GFTalk(player, false) end
    end
    return true
end

-- Dövüş kararı (yan etkisiz): geri çekil, ok at ya da vur. nil: şu an dövüşecek bir şey yok.
local function combatPlan(ctx)
    local player, npc, state, now = ctx.player, ctx.npc, ctx.state, ctx.now
    local brave = courage(state)
    local nearby = hostileZombies(npc, CFG.DANGER_RADIUS)
    ctx.nearby = nearby
    local close = {}
    for _, z in ipairs(nearby) do
        if not isDown(z) and dist2(z, npc) <= CFG.CLOSE_RADIUS * CFG.CLOSE_RADIUS then table.insert(close, z) end
    end
    if #close >= CFG.RETREAT_AT[brave] or #nearby >= CFG.OVERRUN_COUNT then
        return { kind = "retreat", close = close, nearby = nearby }
    end
    if #close == 0 and canShoot(state) and now >= nextShot then
        local target = bowTarget(player, npc, brave)
        if target then return { kind = "shoot", target = target } end
    end
    if #nearby > 0 and now >= nextAttack then
        local target = pickTarget(player, npc, reachableTargets(player, npc, state, nearby, now), brave)
        if target and gaveUpOn(target, npc, now) then
            GF.trace("emily: gave up on unreachable zombie")
            target = nil
        end
        if target then return { kind = "fight", target = target } end
    end
    return nil
end

local function combatAct(ctx, plan)
    local player, npc, state, now = ctx.player, ctx.npc, ctx.state, ctx.now
    lookStop()
    setPose(npc, "none", nil, now)
    if plan.kind == "retreat" then
        branch("retreat", #plan.close .. " close, " .. #plan.nearby .. " nearby")
        retreat(player, npc, state, #plan.close > 0 and plan.close or plan.nearby, plan.nearby, now)
        return
    end
    if plan.kind == "shoot" then
        branch("shoot")
        shoot(player, npc, plan.target, state, now)
        return
    end
    local target = plan.target
    branch("fight", string.format("%.1f tiles", math.sqrt(dist2(target, npc))))
    lastCombat = now
    equip(npc, meleeType(state))
    if dist2(target, npc) <= CFG.ATTACK_RANGE * CFG.ATTACK_RANGE then
        strike(player, npc, target, state, now)
        return
    end
    -- Koşu animasyonu yerinde saydırıyorsa (runWorks) yürüyerek yaklaşır; yoksa zombiye hiç varamıyordu.
    setGait(npc, runWorks(npc, now) and "run" or "walk")
    -- Zombi sana yöneldiyse arkasına dolanır (senin tam karşı tarafına), oradan vurur.
    local tx, ty = target:getX(), target:getY()
    if target:getTarget() == player then
        local dx, dy = tx - player:getX(), ty - player:getY()
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0.3 then
            local bx, by = tx + dx / len * 0.9, ty + dy / len * 0.9
            local s = getCell():getGridSquare(math.floor(bx), math.floor(by), math.floor(target:getZ()))
            if s and s:isFree(false) and s:TreatAsSolidFloor() then tx, ty = bx, by end
        end
    end
    pathTo(npc, tx, ty, target:getZ(), now)
end

-- ---------------------------------------------------------------- durum makinesi
-- Emily her an tek bir durumdadır: dinlenme, dövüş, yol (sana / eve / bekleme yerine gitme), sohbet
-- ziyareti, ev işi, oturma, uğraş (kitap, örgü, pencere, tezgâh...), boşta. Her durumun girişi (enter),
-- adımı (tick) ve çıkışı (exit) vardır; çıkış birkaç adım sürebilir (koltuktan kalkma animasyonu) ve yeni
-- durum ancak eski durum çıkışını bitirince başlar. Böylece koltuğun içinde kalakalma, poz ortasında yürüme
-- gibi geçiş hataları olmaz.
-- Acil durumlar (dinlenme, dövüş, yol) her şeyi keser. Sakin durumlar (ziyaret, ev işi, uğraşlar) ancak
-- eldeki uğraş bitince seçilir: önce sohbet ziyareti, sonra ev işi, sonra yeni bir uğraş.
local STATES = {}

-- Poz zamanlamaları (oturma / kalkma animasyonunun süresi): now zaten oyun saati (GF.clock), animasyonlar da
-- oyun hızıyla hızlanır.
local function clock(data, now)
    return now
end

-- Bir durumun kodu hata verirse Emily o pozda donup kalmasın: durum atılır, poz ve eller sıfırlanır.
local function brainCall(ctx, fn, ...)
    local ok, res = pcall(fn, ctx, ...)
    if ok then return res, true end
    branch("error", Brain.cur)
    print("[WP] Emily state " .. tostring(Brain.cur) .. " failed: " .. tostring(res))
    local npc = ctx.npc
    pcall(function()
        npc:setPrimaryHandItem(nil)
        npc:setSecondaryHandItem(nil)
    end)
    setPose(npc, "none", nil, ctx.now)
    stopMoving(npc)
    Brain.cur, Brain.data, Brain.done = nil, {}, false
    return nil, false
end

-- Eldeki durumdan çıkar (çıkış adımları bitene kadar false döner).
local function brainLeave(ctx)
    local st = Brain.cur and STATES[Brain.cur]
    if st and st.exit then
        local res, ok = brainCall(ctx, st.exit, Brain.data)
        if ok and not res then return false end
    end
    Brain.cur, Brain.data, Brain.done = nil, {}, false
    return true
end

-- Durumu çalıştırır; başka bir durumdaysa önce ondan çıkar. enter false dönerse durum başlamaz.
local function brainRun(name, ctx, data)
    if Brain.cur ~= name then
        if not brainLeave(ctx) then return true end
        Brain.cur, Brain.data, Brain.done = name, data or {}, false
        branch(name, Brain.data.kind)
        local st = STATES[name]
        if st.enter then
            local res, ok = brainCall(ctx, st.enter, Brain.data)
            if not ok then return false end
            if res == false then
                Brain.cur, Brain.data = nil, {}
                return false
            end
        end
    end
    local res, ok = brainCall(ctx, STATES[name].tick, Brain.data)
    if not ok then return false end
    if res == "done" then Brain.done = true end
    return true
end

local function inRegion(ctx, sq)
    local st, npc = ctx.state, ctx.npc
    if not sq or math.floor(sq:getZ()) ~= math.floor(npc:getZ()) then return false end
    if st.mode == "home" and st.hx and GF.chores then
        local a = GF.chores.homeArea(st)
        if a.enclosed then return GF.chores.insideHome(a, sq) end
        return (sq:getX() + 0.5 - st.hx) ^ 2 + (sq:getY() + 0.5 - st.hy) ^ 2 <= 36
    end
    if st.mode == "wait" and st.wx then
        local home = getCell():getGridSquare(math.floor(st.wx), math.floor(st.wy), math.floor(st.wz or 0))
        if home and sq:getBuilding() ~= home:getBuilding() then return false end
        return (sq:getX() + 0.5 - st.wx) ^ 2 + (sq:getY() + 0.5 - st.wy) ^ 2 <= 16
    end
    return dist2(ctx.player, npc) < 64 and (sq:getX() + 0.5 - ctx.player:getX()) ^ 2 + (sq:getY() + 0.5 - ctx.player:getY()) ^ 2 <= 16
end

local function standable(sq)
    return sq and sq:TreatAsSolidFloor() and sq:isFree(false) and sq:getMovingObjects():size() == 0
end

-- ---------------------------------------------------------------- durum: boşta
-- Sana / etrafa bakar, ara sıra küçük bir hareket yapar. Birkaç saniye sonra yeni bir uğraş seçilebilir.
STATES.idle = { free = true }
function STATES.idle.enter(ctx, d)
    d.since = ctx.now
    d.wait = ZombRand(2000, 6000)
    setPose(ctx.npc, "none", nil, ctx.now)
end
function STATES.idle.tick(ctx, d)
    local npc, now = ctx.npc, ctx.now
    if npc:isMoving() then stopMoving(npc) end
    if GF.playGesture(npc, ctx.player, now) then return end
    if maybeEmote(npc, now) then return end
    faceYou(ctx.player, npc)
end

-- ---------------------------------------------------------------- durum: dinlenme
STATES.rest = { urgent = true }
function STATES.rest.tick(ctx, d)
    if not resting(ctx.player, ctx.npc, ctx.state, ctx.now) then return "done" end
end
function STATES.rest.exit(ctx, d)
    setPose(ctx.npc, "none", nil, ctx.now)
    return true
end

-- ---------------------------------------------------------------- durum: dövüş
STATES.combat = { urgent = true }
function STATES.combat.tick(ctx, d)
    local plan = ctx.plan
    if plan then combatAct(ctx, plan) end
end
function STATES.combat.exit(ctx, d)
    return true
end

-- ---------------------------------------------------------------- durum: yol
-- Takipte arkandaki yere, evde / beklemede o yere yürür.
STATES.travel = { urgent = true }
-- ---------------------------------------------------------------- kapılar (yolda)
-- Emily zombi tabanlı; oyunun yol bulması kapalı kapıdan geçmez. Gideceği yer başka bir binadaysa (ya da o
-- binanın içindeyse dışarısı) arada kapalı bir kapı varsa: kapının bu tarafına yürür, açar, geçer, birkaç
-- adım uzaklaşınca arkasından kapatır (sen kapının dibinde değilsen). Kilitli / barikatlı kapıyı açamaz;
-- o zaman eskisi gibi takılınca yanına / eve ışınlanır. Evinin kilitli kapısını açar (anahtarı var sayılır),
-- kapatınca yeniden kilitler.
local DOOR_SEARCH = 8
local openedDoor = nil -- { door, mine, other, at }

local function homeBuilding(state)
    if not state.hx then return nil end
    local hs = getCell():getGridSquare(math.floor(state.hx), math.floor(state.hy), math.floor(state.hz or 0))
    return hs and hs:getBuilding()
end

local function isLocked(door)
    local ok, locked = pcall(function()
        return door:isLocked() or door:isLockedByKey() or (door.isLockedByPadlock and door:isLockedByPadlock())
    end)
    return ok and locked
end

local function usableDoor(door, home)
    local ok, bad = pcall(function()
        if door:IsOpen() then return true end
        if door:isBarricaded() then return true end
        if door.isLockedByPadlock and door:isLockedByPadlock() then return true end
        if isLocked(door) then
            local a, b = GF.chores.doorSides(door)
            local mine = home and ((a and a:getBuilding() == home) or (b and b:getBuilding() == home))
            return not mine
        end
        return false
    end)
    return ok and not bad
end

local function setLock(door, locked)
    pcall(function()
        if door.setIsLocked then door:setIsLocked(locked) end
        door:setLockedByKey(locked)
    end)
end

local function center2(sq) return sq:getX() + 0.5, sq:getY() + 0.5 end

-- Emily'yle hedef arasındaki (bina içi / dışı ayıran) kapalı kapı: kapı, bu taraftaki kare, öbür taraftaki kare.
-- stuck: Emily takılmış; aynı binanın içindeki (oda) kapılarına da bakılır: 2 kare içindeki kapalı kapının
-- öbür tarafı hedefe daha yakınsa.
local function doorToward(npc, tx, ty, tz, home, stuck)
    local C = GF.chores
    local sq = npc:getCurrentSquare()
    local tsq = getCell():getGridSquare(math.floor(tx), math.floor(ty), math.floor(tz or 0))
    if not C or not C.doorOn or not sq or not tsq or sq:getZ() ~= tsq:getZ() then return nil end
    local myB, tB = sq:getBuilding(), tsq:getBuilding()
    if myB == tB then
        if not stuck then return nil end
        local best, bestD
        for x = sq:getX() - 2, sq:getX() + 2 do
            for y = sq:getY() - 2, sq:getY() + 2 do
                local s = getCell():getGridSquare(x, y, sq:getZ())
                local door = s and C.doorOn(s)
                if door and usableDoor(door, home) then
                    local a, b = C.doorSides(door)
                    if a and b then
                        local ax, ay = center2(a)
                        local bx, by = center2(b)
                        local da = (ax - npc:getX()) ^ 2 + (ay - npc:getY()) ^ 2
                        local db = (bx - npc:getX()) ^ 2 + (by - npc:getY()) ^ 2
                        local mine, other = a, b
                        if db < da then mine, other = b, a end
                        local mx, my = center2(mine)
                        local ox, oy = center2(other)
                        local gain = ((mx - tx) ^ 2 + (my - ty) ^ 2) - ((ox - tx) ^ 2 + (oy - ty) ^ 2)
                        if gain > 0 and (not bestD or math.min(da, db) < bestD) then
                            best, bestD = { door = door, mine = mine, other = other }, math.min(da, db)
                        end
                    end
                end
            end
        end
        return best
    end
    local best, bestD
    for x = sq:getX() - DOOR_SEARCH, sq:getX() + DOOR_SEARCH do
        for y = sq:getY() - DOOR_SEARCH, sq:getY() + DOOR_SEARCH do
            local s = getCell():getGridSquare(x, y, sq:getZ())
            local door = s and C.doorOn(s)
            if door and usableDoor(door, home) then
                local a, b = C.doorSides(door)
                if a and b then
                    local mine, other
                    if a:getBuilding() == myB and b:getBuilding() ~= myB then mine, other = a, b
                    elseif b:getBuilding() == myB and a:getBuilding() ~= myB then mine, other = b, a end
                    if mine then
                        local mx, my = center2(mine)
                        local ox, oy = center2(other)
                        -- Yolu kısaltan kapı: Emily'den kapıya + kapıdan hedefe.
                        local dd = math.sqrt((mx - npc:getX()) ^ 2 + (my - npc:getY()) ^ 2) + math.sqrt((ox - tx) ^ 2 + (oy - ty) ^ 2)
                        if not bestD or dd < bestD then best, bestD = { door = door, mine = mine, other = other }, dd end
                    end
                end
            end
        end
    end
    return best
end

-- Açtığı kapıyı arkasından kapatır: öbür taraftaysa ve kapıdan 1.5 kare uzaklaştıysa, sen kapıda değilsen.
-- Her güncellemede çalışır (yol bitse de).
local function closeBehind(ctx)
    local npc, now, player = ctx.npc, ctx.now, ctx.player
    if openedDoor then
        local o = openedDoor
        local dx, dy = center2(o.door:getSquare())
        local far = (npc:getX() - dx) ^ 2 + (npc:getY() - dy) ^ 2 > 1.5 * 1.5
        local youThere = (player:getX() - dx) ^ 2 + (player:getY() - dy) ^ 2 < 1.6 * 1.6
        local passed = npc:getCurrentSquare() ~= o.mine
        if not o.door:getSquare() or now - o.at > 20000 then
            openedDoor = nil
        elseif far and passed and not youThere then
            pcall(function() if o.door:IsOpen() then o.door:ToggleDoorSilent() end end)
            if o.locked then setLock(o.door, true) end
            GF.trace("emily: closed the door behind her%s", o.locked and " and locked it" or "")
            openedDoor = nil
        end
    end
end

-- Yoldaki kapıyla ilgilenir; bu adımda yürüyüşü kendisi yönettiyse true.
local function doorStep(ctx, tx, ty, tz)
    local npc, now = ctx.npc, ctx.now
    local d = doorToward(npc, tx, ty, tz, homeBuilding(ctx.state), stuckFor(npc, now) > 1500)
    if not d then return false end
    local mx, my = center2(d.mine)
    if (npc:getX() - mx) ^ 2 + (npc:getY() - my) ^ 2 > 0.6 * 0.6 then
        setGait(npc, "walk")
        pathTo(npc, mx, my, d.mine:getZ(), now, 0.5)
        return true
    end
    -- Kapının önünde: döner, açar (kısa bir el hareketi), yol yeniden istenir.
    stopMoving(npc)
    local ox, oy = center2(d.other)
    npc:faceLocationF(ox, oy)
    local locked = isLocked(d.door)
    if locked then setLock(d.door, false) end
    pcall(function() d.door:ToggleDoorSilent() end)
    openedDoor = { door = d.door, mine = d.mine, other = d.other, at = now, locked = locked }
    pathGoal = nil
    GF.trace("emily: opened a door on the way")
    setPose(npc, "loot", 600, now)
    return true
end

function STATES.travel.tick(ctx, d)
    local player, npc, state, now = ctx.player, ctx.npc, ctx.state, ctx.now
    setPose(npc, "none", nil, now)
    local sneak = state.mode == "follow" and player:isSneaking()
    setGait(npc, sneak and "sneak" or (ctx.d > CFG.RUN_DIST and runWorks(npc, now) and "run" or "walk"))
    if state.mode == "follow" then
        local fx, fy, fz = followSpot(player)
        if (npc:getX() - fx) ^ 2 + (npc:getY() - fy) ^ 2 < 0.7 * 0.7 or ctx.d < 1.4 then
            stopMoving(npc)
            followGoal = nil
            return "done"
        end
        if doorStep(ctx, fx, fy, fz) then return end
        followTo(npc, fx, fy, fz, now)
    else
        -- Evde / beklemede bölgeye girince yol biter; uğraşlar yeniden seçilir (ayakta dikilip kalmaz).
        if not ctx.away then
            stopMoving(npc)
            return "done"
        end
        if doorStep(ctx, ctx.ax, ctx.ay, ctx.az) then return end
        pathTo(npc, ctx.ax, ctx.ay, ctx.az, now)
    end
end
function STATES.travel.exit(ctx, d)
    followGoal = nil
    return true
end

-- ---------------------------------------------------------------- durum: sohbet ziyareti
STATES.visit = {}
function STATES.visit.tick(ctx, d)
    if not homeVisit(ctx.player, ctx.npc, ctx.state, ctx.now) then return "done" end
end

-- ---------------------------------------------------------------- durum: ev işi (WP_CompanionChores)
STATES.chore = {}
function STATES.chore.tick(ctx, d)
    if not (GF.chores and GF.chores.update(ctx.player, ctx.npc, ctx.state, ctx.now)) then return "done" end
end

-- ---------------------------------------------------------------- durum: koltukta oturma
-- Oyuncunun oturduğu gibi: oyunun oturma verisinden (SeatingManager) koltuğun önündeki duruş noktası alınır,
-- oraya yürür, sırtını koltuğa döner, oturma animasyonu gövdeyi koltuğa sokar; animasyon bitince karakter
-- koltuktaki yere taşınır ve oturur. Kalkarken tersi: kalkma animasyonu, sonra koltuğun önündeki yere.
-- Animasyonların kök hareketi (oyuncuda 1.5 ile çarpılıp kareye çevrilir): oturma 0.26 geri, kalkma 0.29 ileri.
local SIT_BACK, STAND_FWD = 0.26 * 1.5, 0.29 * 1.5
local SIT_MS, STAND_MS = 1000, 1000
local FACING = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }

local function seatSpot(npc, seat)
    local sm = SeatingManager and SeatingManager.getInstance()
    local s = seat:getSquare()
    if not sm or not s then return nil end
    local ok, facing = pcall(function() return sm:getFacingDirection(seat) end)
    local f = ok and FACING[facing]
    if not f then return nil end
    local ax, ay
    -- Sürünürken animasyon setinde oturma düğümü bulunamıyor (oyun içinde hata); o an hesaplanmaz.
    local got, pos = false, nil
    if not npc:isCrawling() then
        got, pos = pcall(function()
            local v = Vector3f.new()
            if sm:getAdjacentPosition(npc, seat, facing, "Front", "sitonfurniture", "SitOnFurnitureFront", v) then return v end
            return nil
        end)
    end
    if got and pos then
        ax, ay = pos:x(), pos:y()
    else
        ax, ay = s:getX() + 0.5 + f[1] * 0.85, s:getY() + 0.5 + f[2] * 0.85
    end
    local stand = getCell():getGridSquare(math.floor(ax), math.floor(ay), s:getZ())
    if not stand or not stand:TreatAsSolidFloor() or (stand ~= s and not stand:isFree(false)) then return nil end
    return { facing = facing, fx = f[1], fy = f[2], ax = ax, ay = ay, sx = ax - f[1] * SIT_BACK, sy = ay - f[2] * SIT_BACK, z = s:getZ() }
end

-- Bölgedeki boş oturma yerleri; televizyona dönük olanlar önce gelir.
local function findSeatIn(ctx, maxD)
    local sm = SeatingManager and SeatingManager.getInstance()
    local npc = ctx.npc
    local sq = npc:getCurrentSquare()
    if not sm or not sq then return nil end
    local tvs, seats = {}, {}
    for x = sq:getX() - maxD, sq:getX() + maxD do
        for y = sq:getY() - maxD, sq:getY() + maxD do
            local s = getCell():getGridSquare(x, y, sq:getZ())
            if s and inRegion(ctx, s) then
                local objects = s:getObjects()
                for i = 0, objects:size() - 1 do
                    local obj = objects:get(i)
                    if instanceof(obj, "IsoTelevision") then table.insert(tvs, s) end
                    local ok, count = pcall(function() return sm:getTilePositionCount(obj) end)
                    -- Yatağa oturmaz: oyun oyuncuyu yatakta yüksekte oturtuyor, Emily sandalye yüksekliğinde
                    -- oturup yatağın içine gömülüyordu.
                    local okBed, bed = pcall(function() return obj:getProperties():has(IsoFlagType.bed) end)
                    if ok and count and count > 0 and not (okBed and bed) and s:getMovingObjects():size() == 0 then
                        table.insert(seats, obj)
                        break
                    end
                end
            end
        end
    end
    local best, bestScore
    for _, seat in ipairs(seats) do
        local spot = seatSpot(npc, seat)
        if spot then
            local score = ZombRandFloat(0, 1)
            for _, tv in ipairs(tvs) do
                local dx, dy = tv:getX() + 0.5 - spot.sx, tv:getY() + 0.5 - spot.sy
                local l = math.sqrt(dx * dx + dy * dy)
                if l > 0.5 and l < 8 and (dx * spot.fx + dy * spot.fy) / l > 0.6 then score = score + 2 end
            end
            if not bestScore or score > bestScore then best, bestScore = { seat = seat, spot = spot }, score end
        end
    end
    return best
end

local function placeExact(npc, x, y)
    npc:setX(x)
    npc:setY(y)
    npc:setLastX(x)
    npc:setLastY(y)
end

-- Elinde eşyayla yapılan uğraşlar: poz, sol el (secondary), sağ el (primary), süre aralığı (ms).
-- Eller oyuncununkiyle aynı: okurken / örerken / çay içerken eşya sol elde (ISReadABook, örgü işlemi,
-- ISDrinkFromBottle hepsi setOverrideHandModels(nil, eşya)); günlük yazarken defter solda, kalem sağda.
-- Oyun zombinin elinde yalnız silahları çizdiği için eşyalar WP.*Prop (scripts/GF_items.txt; kalem zaten silah).
-- Oturacak yer varsa oturarak yapar (Bob_WPSat_* animasyonları: alt gövde oturuş, üst gövde uğraş).
local HOBBIES = {
    read = { pose = "read", left = "WP.BookProp", min = 30000, max = 70000 },
    newspaper = { pose = "newspaper", left = "WP.NewspaperProp", min = 20000, max = 40000 },
    knit = { pose = "knit", left = "WP.KnittingProp", min = 25000, max = 50000 },
    journal = { pose = "journal", left = "WP.NotebookProp", right = "Base.Pencil", min = 20000, max = 40000 },
    tea = { pose = "tea", left = "WP.TeacupProp", min = 10000, max = 20000 },
}

-- Elde çizilecek modeli olmayan silah verilmez: oyun her karede hata atıp donuyordu (ModelManager).
local function drawable(item)
    if not item then return nil end
    local ok, model = pcall(function() return item:getStaticModel() end)
    return ok and model and model ~= "" and item or nil
end

-- Uğraş eşyası elindeyken (GF.holdingProp) yüz / giysi temizliği ertelenir: temizlik modeli yeniden kurar
-- (resetModelNextFrame), elindeki kitap o karede kaybolup geri geliyordu (titreme).
GF.PROP_TYPES = {}
for _, h in pairs(HOBBIES) do
    if h.left then GF.PROP_TYPES[h.left] = true end
end
-- Yalnız bir uğraş sürerken sayılır (her güncellemede çağrılır; uğraş yokken hemen döner). Uğraş bittiği hâlde
-- elinde kalmış eşya temizliği sonsuza dek durdurmasın.
function GF.holdingProp(npc)
    local b = GF.brain
    if not (b and b.data and b.data.hobby and (b.cur == "seat" or b.cur == "activity")) then return false end
    local ok, yes = pcall(function()
        local l = npc:getSecondaryHandItem()
        return l ~= nil and GF.PROP_TYPES[l:getFullType()] == true
    end)
    return ok and yes == true
end

-- Uğraş çıkışını oynamadan bitirilince (ışınlanma, menüden Sıfırla) elde kalan uğraş eşyası bırakılır;
-- yoksa Emily kitapla dolaşıyordu. Silaha dokunmaz.
function GF.dropStaleProps(npc)
    pcall(function()
        local l = npc:getSecondaryHandItem()
        if l and GF.PROP_TYPES[l:getFullType()] then
            npc:setSecondaryHandItem(nil)
            local r = npc:getPrimaryHandItem()
            if r and r:getFullType() == "Base.Pencil" then npc:setPrimaryHandItem(nil) end
        end
    end)
end

-- GF.propSets: eşya ele kaç kez yeniden verildi (testler titremeyi bununla ölçer).
local function holdProps(npc, h)
    local left = h.left and drawable(weaponItem(h.left))
    local right = h.right and drawable(weaponItem(h.right))
    pcall(function()
        if npc:getPrimaryHandItem() ~= right then
            npc:setPrimaryHandItem(right)
            GF.propSets = (GF.propSets or 0) + 1
        end
        if npc:getSecondaryHandItem() ~= left then
            npc:setSecondaryHandItem(left)
            GF.propSets = (GF.propSets or 0) + 1
        end
    end)
end

local function dropProps(npc)
    pcall(function()
        if npc:getPrimaryHandItem() then npc:setPrimaryHandItem(nil) end
        if npc:getSecondaryHandItem() then npc:setSecondaryHandItem(nil) end
    end)
end

-- Uyku saati. Evde / beklerken her gece 22:00-24:00 arası bir saatte yatar, 06:00-08:00 arası bir saatte kalkar
-- (her gün öğleden sonra yeniden seçilir). Takipte kendi başına uyumaz: sen uyuyunca yanında uyur, sen kalkınca
-- kalkar. Evdeyken de sen uyursan o da uyur.
local sleepPlan = nil
local function plan()
    local gt = getGameTime()
    local h, age = gt:getTimeOfDay(), gt:getWorldAgeHours()
    if not sleepPlan or (h >= 12 and h < 21 and age - sleepPlan.made > 10) then
        sleepPlan = { made = age, bed = 22 + ZombRand(121) / 60, wake = 6 + ZombRand(121) / 60 }
    end
    return sleepPlan
end

local function playerAsleep(player)
    local ok, asleep = pcall(function() return player:isAsleep() end)
    return ok and asleep == true
end

local function sleepTime(ctx)
    if playerAsleep(ctx.player) then return true end
    if ctx.state.mode == "follow" then return false end
    local p = plan()
    local h = getGameTime():getTimeOfDay()
    return h >= p.bed or h < p.wake
end

-- Uyku bitince (sabah ya da sen kalkınca) günaydın der; sen onunla konuşurken (sohbet sırası doluyken) demez.
local function wakeUp(d)
    if not (WP.GFTalkBusy and WP.GFTalkBusy()) then bark("Morning") end
    return "done"
end

STATES.seat = {}
function STATES.seat.enter(ctx, d)
    d.phase = "go"
    d.started = ctx.now
end
function STATES.seat.tick(ctx, d)
    local npc, now, sp = ctx.npc, ctx.now, d.spot
    local t = clock(d, now)
    if d.phase == "go" then
        if not d.seat:getSquare() or now - d.started > 20000 then return "done" end
        local dd = (npc:getX() - sp.ax) ^ 2 + (npc:getY() - sp.ay) ^ 2
        -- Duruş noktası yol bulmanın tam varamadığı bir yerdeyse (koltuğa çok yakın) bir kare içinde durup
        -- kalınca da varmış sayılır; oraya kaydırılır.
        if dd <= 1 and not npc:isMoving() then
            d.closeSince = d.closeSince or now
        else
            d.closeSince = nil
        end
        if dd > 0.35 * 0.35 and not (d.closeSince and now - d.closeSince > 1500) then
            setGait(npc, "walk")
            pathTo(npc, sp.ax, sp.ay, sp.z, now, 0.5)
            return
        end
        stopMoving(npc)
        placeExact(npc, sp.ax, sp.ay)
        d.phase, d.at = "turn", t
        lookAt(sp.ax + sp.fx, sp.ay + sp.fy)
        return
    end
    if d.phase == "turn" then
        local fwd = npc:getForwardDirection()
        if fwd:getX() * sp.fx + fwd:getY() * sp.fy < 0.97 and t - d.at < 1500 then return end
        lookStop()
        npc:faceDirection(IsoDirections[sp.facing])
        setPose(npc, "sitdown", nil, now)
        d.phase, d.at = "sitdown", t
        return
    end
    if d.phase == "sitdown" then
        if t - d.at < SIT_MS then return end
        placeExact(npc, sp.sx, sp.sy)
        npc:faceDirection(IsoDirections[sp.facing])
        d.phase, d.at = "seated", now
        d.duration = d.duration or ZombRand(40000, 120000)
    end
    if d.phase == "seated" then
        local h = d.hobby and HOBBIES[d.hobby]
        if d.sleep then
            setPose(npc, "sat_sleep", nil, now)
        elseif h then
            holdProps(npc, h)
            setPose(npc, "sat_" .. h.pose, nil, now)
        else
            setPose(npc, "chair", nil, now)
        end
        if now - d.at >= d.duration then return "done" end
        if d.untilDay and not sleepTime(ctx) then return wakeUp(d) end
    end
end
function STATES.seat.exit(ctx, d)
    local npc, now, sp = ctx.npc, ctx.now, d.spot
    local t = clock(d, now)
    if d.phase == "go" or d.phase == "turn" then
        lookStop()
        return true
    end
    if d.phase ~= "standup" then
        if d.hobby then dropProps(npc) end
        stopMoving(npc)
        npc:faceDirection(IsoDirections[sp.facing])
        setPose(npc, "standup", nil, now)
        d.phase, d.at = "standup", t
        return false
    end
    if t - d.at < STAND_MS then return false end
    placeExact(npc, sp.sx + sp.fx * STAND_FWD, sp.sy + sp.fy * STAND_FWD)
    setPose(npc, "none", nil, now)
    return true
end

-- ---------------------------------------------------------------- durum: yatakta uyku
-- Yatak iki karelik; SeatingManager yatağın yönünü verir (oyuncunun yatağa yatışındaki gibi: yön ayak
-- ucunu gösterir, başı karşı uçta). Yatağın yanındaki boş kareye yürür, yatağın ortasına başı yastığa
-- dönük yatar (Bob_Asleep, oyuncunun yatakta uyuma animasyonu; yatak yüksekliği animasyonun içinde).
-- Kalkınca yanındaki kareye iner.
local BED_BACK = 0.15 -- gövdenin ortası kökün biraz önünde (baş tarafında); kök bu kadar ayak ucuna kayar
local OPPOSITE = { N = "S", S = "N", E = "W", W = "E" }

local function propHas(obj, key)
    local ok, r = pcall(function()
        local p = obj:getProperties()
        return p ~= nil and p:has(key)
    end)
    return ok and r == true
end
local function propGet(obj, key)
    local ok, r = pcall(function() return obj:getProperties():get(key) end)
    return ok and r or nil
end
local function isBed(obj)
    return propHas(obj, IsoFlagType and IsoFlagType.bed)
end
-- Uyku tulumu / çadır / yer yatağı: uyunabilen (BedType) ama yatak olmayan şey.
local function isBedroll(obj)
    if isBed(obj) then return false end
    local name = propGet(obj, "CustomName")
    return propGet(obj, "BedType") ~= nil or name == "Tent" or name == "Shelter"
end

local function bedSpot(ctx, bed)
    local sm = SeatingManager and SeatingManager.getInstance()
    local s = bed:getSquare()
    if not sm or not s then return nil end
    local ok, facing = pcall(function() return sm:getFacingDirection(bed) end)
    local f = ok and FACING[facing]
    if not f then return nil end
    local function bedOn(q)
        if not q then return false end
        local objects = q:getObjects()
        for i = 0, objects:size() - 1 do
            if isBed(objects:get(i)) then return true end
        end
        return false
    end
    local halves = { s }
    for _, sgn in ipairs({ 1, -1 }) do
        local q = getCell():getGridSquare(s:getX() + f[1] * sgn, s:getY() + f[2] * sgn, s:getZ())
        if bedOn(q) then
            table.insert(halves, q)
            break
        end
    end
    -- Yatakta (ya da başında) biri varsa (sen) o yatağa yatmaz.
    for _, q in ipairs(halves) do
        if q:getMovingObjects():size() > 0 then return nil end
    end
    local cx, cy = 0, 0
    for _, q in ipairs(halves) do cx, cy = cx + q:getX() + 0.5, cy + q:getY() + 0.5 end
    cx, cy = cx / #halves, cy / #halves
    -- Yanındaki boş kare (yatağın uzun kenarı boyunca).
    local side
    for _, q in ipairs(halves) do
        for _, sgn in ipairs({ 1, -1 }) do
            local n = getCell():getGridSquare(q:getX() + f[2] * sgn, q:getY() + f[1] * sgn, q:getZ())
            local blocked = false
            if n then pcall(function() blocked = q:isBlockedTo(n) end) end
            if standable(n) and inRegion(ctx, n) and not blocked then
                side = n
                break
            end
        end
        if side then break end
    end
    if not side then return nil end
    local hx, hy = -f[1], -f[2]
    return { x = cx - hx * BED_BACK, y = cy - hy * BED_BACK, z = s:getZ(), dir = OPPOSITE[facing],
             sx = side:getX() + 0.5, sy = side:getY() + 0.5 }
end

-- Bölgedeki şeyleri tarar; test(obj, sq) bir sonuç döndürürse en yakını.
local function nearestIn(ctx, maxD, test)
    local npc = ctx.npc
    local sq = npc:getCurrentSquare()
    if not sq then return nil end
    local best, bestD
    for x = sq:getX() - maxD, sq:getX() + maxD do
        for y = sq:getY() - maxD, sq:getY() + maxD do
            local s = getCell():getGridSquare(x, y, sq:getZ())
            if s and inRegion(ctx, s) then
                local objects = s:getObjects()
                for i = 0, objects:size() - 1 do
                    local r = test(objects:get(i), s)
                    if r then
                        local dd = (x - sq:getX()) ^ 2 + (y - sq:getY()) ^ 2
                        if not bestD or dd < bestD then best, bestD = r, dd end
                        break
                    end
                end
            end
        end
    end
    return best
end

local function findBedIn(ctx, maxD)
    return nearestIn(ctx, maxD, function(obj) return isBed(obj) and bedSpot(ctx, obj) end)
end

local function findBedrollIn(ctx, maxD)
    return nearestIn(ctx, maxD, function(obj, s)
        if isBedroll(obj) and s:TreatAsSolidFloor() and s:getMovingObjects():size() == 0 then return s end
    end)
end

STATES.bed = {}
function STATES.bed.enter(ctx, d)
    d.phase = "go"
    d.started = ctx.now
end
function STATES.bed.tick(ctx, d)
    local npc, now, sp = ctx.npc, ctx.now, d.spot
    if d.phase == "go" then
        if now - d.started > 20000 then return "done" end
        if (npc:getX() - sp.sx) ^ 2 + (npc:getY() - sp.sy) ^ 2 > 0.5 * 0.5 then
            setPose(npc, "none", nil, now)
            setGait(npc, "walk")
            pathTo(npc, sp.sx, sp.sy, sp.z, now, 0.5)
            return
        end
        stopMoving(npc)
        lookStop()
        placeExact(npc, sp.x, sp.y)
        npc:faceDirection(IsoDirections[sp.dir])
        d.phase, d.at = "asleep", now
    end
    if d.phase == "asleep" then
        setPose(npc, "bed_sleep", nil, now)
        if now - d.at >= d.duration then return "done" end
        if d.untilDay and not sleepTime(ctx) then return wakeUp(d) end
    end
end
function STATES.bed.exit(ctx, d)
    if d.phase == "asleep" then
        stopMoving(ctx.npc)
        placeExact(ctx.npc, d.spot.sx, d.spot.sy)
    end
    setPose(ctx.npc, "none", nil, ctx.now)
    return true
end

-- ---------------------------------------------------------------- durum: uğraş
-- Bir yere yürür, oraya döner, bir süre bir şeyle uğraşır (elinde kitap, örgü, defter, çay; pencereden
-- dışarı bakar; tezgâhta bir şeyler kurcalar; ateşte ısınır; yere oturur; etrafta dolaşır).
-- d: kind, x, y, z (gideceği yer; yoksa olduğu yer), lx, ly (bakacağı yer), pose, hobby (elde eşyayla uğraş), duration (ms).
STATES.activity = {}

function STATES.activity.enter(ctx, d)
    d.phase = d.x and "go" or "turn"
    d.started = ctx.now
end
function STATES.activity.tick(ctx, d)
    local npc, now = ctx.npc, ctx.now
    if d.phase == "go" then
        if now - d.started > 20000 then return "done" end
        if (npc:getX() - d.x) ^ 2 + (npc:getY() - d.y) ^ 2 > 0.5 * 0.5 then
            setPose(npc, "none", nil, now)
            setGait(npc, "walk")
            pathTo(npc, d.x, d.y, d.z, now, 0.5)
            return
        end
        stopMoving(npc)
        d.phase, d.at = "turn", now
    end
    if d.phase == "turn" then
        if not d.lx then
            d.phase, d.at = "do", now
        else
            d.at = d.at or now
            lookAt(d.lx, d.ly)
            local fwd = npc:getForwardDirection()
            local dx, dy = d.lx - npc:getX(), d.ly - npc:getY()
            local l = math.sqrt(dx * dx + dy * dy)
            if l > 0.1 and (fwd:getX() * dx + fwd:getY() * dy) / l < 0.95 and now - d.at < 1500 then return end
            d.phase, d.at = "do", now
        end
        if d.hobby then holdProps(npc, HOBBIES[d.hobby]) end
    end
    if d.phase == "do" and d.seq then
        -- Sıralı pozlar (spor: giriş, döngü, çıkış).
        local t = now - d.at
        for i, step in ipairs(d.seq) do
            if t < step.ms then
                d.step = i
                setPose(npc, step.pose, nil, now)
                return
            end
            t = t - step.ms
        end
        return "done"
    end
    if d.phase == "do" then
        if d.pose then
            lookStop()
            setPose(npc, d.pose, nil, now)
        else
            faceYou(ctx.player, npc)
            if d.kind == "wander" and not GF.playGesture(npc, ctx.player, now) then maybeEmote(npc, now) end
        end
        if now - d.at >= d.duration then return "done" end
        if d.untilDay and not sleepTime(ctx) then return wakeUp(d) end
    end
end
function STATES.activity.exit(ctx, d)
    -- Sporun ortasında kesilirse önce çıkış hareketini yapar (yerden kalkar), sonra bırakır.
    local last = d.seq and d.seq[#d.seq]
    if last and last.out and d.step and d.step < #d.seq then
        d.outAt = d.outAt or ctx.now
        setPose(ctx.npc, last.pose, nil, ctx.now)
        if ctx.now - d.outAt < last.ms then return false end
    end
    if d.hobby then dropProps(ctx.npc) end
    setPose(ctx.npc, "none", nil, ctx.now)
    return true
end

-- Bölgede rastgele, üstünde durulabilen bir kare.
local function randomSpot(ctx, radius)
    local npc = ctx.npc
    local cx, cy = math.floor(npc:getX()), math.floor(npc:getY())
    for _ = 1, 30 do
        local s = getCell():getGridSquare(cx + ZombRand(-radius, radius + 1), cy + ZombRand(-radius, radius + 1), math.floor(npc:getZ()))
        if standable(s) and inRegion(ctx, s) then return s end
    end
    return nil
end

-- Bölgedeki bir pencerenin iç tarafındaki kare ve pencerenin dış tarafı.
local function windowSpot(ctx)
    local npc = ctx.npc
    local cx, cy, z = math.floor(npc:getX()), math.floor(npc:getY()), math.floor(npc:getZ())
    local found = {}
    for x = cx - 8, cx + 8 do
        for y = cy - 8, cy + 8 do
            local s = getCell():getGridSquare(x, y, z)
            if s and inRegion(ctx, s) then
                local objects = s:getObjects()
                for i = 0, objects:size() - 1 do
                    local w = objects:get(i)
                    if instanceof(w, "IsoWindow") then
                        local other = w:getNorth() and getCell():getGridSquare(x, y - 1, z) or getCell():getGridSquare(x - 1, y, z)
                        -- Camın iç tarafı: binaya ait ve çatı altındaki kare. İki taraf da içerideyse (iç pencere) olur;
                        -- iç taraf yoksa o pencere seçilmez, dışarıdan içeri bakmaz.
                        local function indoor(q) return q:getBuilding() ~= nil and not q:isOutside() end
                        if other then
                            local inside, outside = s, other
                            if indoor(other) and not indoor(s) then inside, outside = other, s end
                            if indoor(inside) and standable(inside) and inRegion(ctx, inside) then table.insert(found, { inside, outside }) end
                        end
                    end
                end
            end
        end
    end
    if #found == 0 then return nil end
    return found[ZombRand(#found) + 1]
end

-- Bölgedeki bir tezgâh / masa ve önündeki boş kare.
local function counterSpot(ctx)
    local npc = ctx.npc
    local cx, cy, z = math.floor(npc:getX()), math.floor(npc:getY()), math.floor(npc:getZ())
    local found = {}
    for x = cx - 8, cx + 8 do
        for y = cy - 8, cy + 8 do
            local s = getCell():getGridSquare(x, y, z)
            if s and inRegion(ctx, s) then
                local objects = s:getObjects()
                for i = 0, objects:size() - 1 do
                    local c = objects:get(i):getContainer()
                    if c and c:getType() == "counter" then
                        for _, dd in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                            local t = getCell():getGridSquare(x + dd[1], y + dd[2], z)
                            if standable(t) and inRegion(ctx, t) and not s:isWallTo(t) then
                                table.insert(found, { t, s })
                                break
                            end
                        end
                        break
                    end
                end
            end
        end
    end
    if #found == 0 then return nil end
    return found[ZombRand(#found) + 1]
end

-- Elinde eşyayla yapılan uğraşlar: poz, eşya, süre aralığı (ms).
-- Evde ne sıklıkla ne yapar (ağırlık). Beklerken daha az şey yapar, daha çok oturur.
local HOME_WEIGHTS = { seat = 26, read = 12, newspaper = 5, knit = 7, journal = 6, tea = 6, window = 10, wander = 16, tinker = 8, emote = 4,
                       ground = 5, exercise = 6 }
-- Spor (oyuncunun egzersiz animasyonları): poz adı, giriş ve çıkış animasyonlarının süresi (ms).
local EXERCISES = {
    { pose = "ex_squat", inMs = 1170, outMs = 1170 },
    { pose = "ex_pushup", inMs = 1670, outMs = 1670 },
    { pose = "ex_situp", inMs = 2330, outMs = 2500 },
    { pose = "ex_burpee" },
}
local WAIT_WEIGHTS = { seat = 35, window = 15, wander = 15, read = 8, tea = 4, emote = 10, ground = 13 }

local function weightedPick(weights)
    local total = 0
    for _, w in pairs(weights) do total = total + w end
    local r = ZombRand(total)
    for k, w in pairs(weights) do
        if r < w then return k end
        r = r - w
    end
end

local function center(s) return s:getX() + 0.5, s:getY() + 0.5, s:getZ() end

-- Uğraşı somutlaştırır (yer, poz, süre); yapılamıyorsa nil.
local function makeActivity(ctx, kind)
    local npc = ctx.npc
    if kind == "seat" then
        local s = findSeatIn(ctx, 8)
        if s then return { state = "seat", kind = "seat", seat = s.seat, spot = s.spot } end
        -- Oturacak yer yoksa beklerken yere oturur; evde ancak arada bir (yoksa evde hep yerde oturuyordu).
        if ctx.state.mode == "wait" or ZombRand(3) == 0 then return makeActivity(ctx, "ground") end
        return nil
    end
    if kind == "sleep" then
        -- Uyku yeri sırası: yatak, koltuk, uyku tulumu / çadır, yer. Sabah olunca ya da sen bir şey deyince kalkar.
        local bed = findBedIn(ctx, 10)
        if bed then return { state = "bed", kind = "sleep", spot = bed, untilDay = true, duration = 3600000 } end
        local seat = findSeatIn(ctx, 8)
        if seat then
            return { state = "seat", kind = "sleep", seat = seat.seat, spot = seat.spot, sleep = true, untilDay = true, duration = 3600000 }
        end
        local s = findBedrollIn(ctx, 10) or randomSpot(ctx, 4)
        local x, y, z
        if s then x, y, z = center(s) end
        return { state = "activity", kind = "sleep", x = x, y = y, z = z, pose = "sleep", untilDay = true, duration = 3600000 }
    end
    if kind == "window" then
        local w = windowSpot(ctx)
        if not w then return nil end
        local x, y, z = center(w[1])
        local lx, ly = center(w[2])
        return { state = "activity", kind = "window", x = x, y = y, z = z, lx = lx, ly = ly, duration = ZombRand(15000, 30000) }
    end
    if kind == "tinker" then
        local c = counterSpot(ctx)
        if not c then return nil end
        local x, y, z = center(c[1])
        local lx, ly = center(c[2])
        return { state = "activity", kind = "tinker", x = x, y = y, z = z, lx = lx, ly = ly, pose = "craft", duration = ZombRand(15000, 30000) }
    end
    if kind == "wander" then
        local s = randomSpot(ctx, 6)
        if not s then return nil end
        local x, y, z = center(s)
        return { state = "activity", kind = "wander", x = x, y = y, z = z, duration = ZombRand(5000, 12000) }
    end
    if kind == "exercise" then
        local e = EXERCISES[ZombRand(#EXERCISES) + 1]
        local s = randomSpot(ctx, 4)
        if not s then return nil end
        local x, y, z = center(s)
        local seq = {}
        if e.inMs then table.insert(seq, { pose = e.pose .. "_in", ms = e.inMs }) end
        table.insert(seq, { pose = e.pose, ms = ZombRand(15000, 35000) })
        if e.outMs then table.insert(seq, { pose = e.pose .. "_out", ms = e.outMs, out = true }) end
        return { state = "activity", kind = "exercise", x = x, y = y, z = z, seq = seq, duration = 0 }
    end
    if kind == "ground" then
        return { state = "activity", kind = "ground", pose = "sit", duration = ZombRand(20000, 45000) }
    end
    if kind == "emote" then
        local sq = npc:getCurrentSquare()
        local list = (sq and sq:isOutside()) and OUTSIDE_EMOTES or INSIDE_EMOTES
        local name = list[ZombRand(#list) + 1]
        return { state = "activity", kind = "emote", pose = "e_" .. name, duration = EMOTES[name] }
    end
    local h = HOBBIES[kind]
    if h then
        -- Oturacak yer varsa oturarak, yoksa ayakta.
        local seat = findSeatIn(ctx, 8)
        if seat then
            return { state = "seat", kind = kind, seat = seat.seat, spot = seat.spot, hobby = kind, duration = ZombRand(h.min, h.max) }
        end
        local s = randomSpot(ctx, 5)
        local x, y, z
        if s then x, y, z = center(s) end
        return { state = "activity", kind = kind, x = x, y = y, z = z, pose = h.pose, hobby = kind, duration = ZombRand(h.min, h.max) }
    end
    return nil
end

-- Sıradaki uğraş. Takipteyken (sen dururken) uzun süre beklersen yakındaki bir koltuğa ya da yere oturur;
-- ateş yanıyorsa ısınır. Evde ve beklerken ağırlıklı rastgele seçer, olmayanı (pencere yok vs.) atlar.
-- Testler belli bir uğraşı denetmek için sıradaki uğraşı seçebilir (GF.brainTry).
local forcedKind = nil
local lastKind = nil
local function pickActivity(ctx)
    local npc, state, now = ctx.npc, ctx.state, ctx.now
    if forcedKind then
        local kind = forcedKind
        forcedKind = nil
        local act = makeActivity(ctx, kind)
        -- Gündüz zorla uyutulursa (test) sabahı beklemez, yarım dakika uyur.
        if act and act.untilDay and not sleepTime(ctx) then act.untilDay, act.duration = nil, 30000 end
        if act then return act end
    end
    local fire = nearFireSpot(npc)
    if fire then
        local x, y, z = fire:getX() + 1.5, fire:getY() + 0.5, fire:getZ()
        return { state = "activity", kind = "warm", x = x, y = y, z = z, lx = fire:getX() + 0.5, ly = fire:getY() + 0.5,
                 pose = "warm", duration = ZombRand(30000, 60000) }
    end
    if sleepTime(ctx) then
        local act = makeActivity(ctx, "sleep")
        if act then
            -- Yatmadan önce "ben yatıyorum" der (bir gecede bir kez).
            local age = getGameTime():getWorldAgeHours()
            if not GF.bedtimeSaidAt or age - GF.bedtimeSaidAt > 8 then
                GF.bedtimeSaidAt = age
                bark("Bedtime")
            end
            return act
        end
    end
    if state.mode == "follow" then
        if ctx.player:isPlayerMoving() then
            GF.followIdleSince = nil
            return nil
        end
        GF.followIdleSince = GF.followIdleSince or now
        local sitting = GF.playerSitting(ctx.player)
        if now - GF.followIdleSince < (sitting and 1500 or 25000) then return nil end
        local act = makeActivity(ctx, "seat") or makeActivity(ctx, "ground")
        if act and sitting then act.withYou = true end
        return act
    end
    -- Aynı şeyi üst üste yapmaz (ör. iki kez yerde oturmak); başka bir şey bulunamazsa yapar.
    local weights = state.mode == "home" and HOME_WEIGHTS or WAIT_WEIGHTS
    local fallback
    for _ = 1, 6 do
        local act = makeActivity(ctx, weightedPick(weights))
        if act and act.kind ~= lastKind then
            lastKind = act.kind
            return act
        end
        fallback = fallback or act
    end
    if fallback then lastKind = fallback.kind end
    return fallback
end

-- Sen yerde ya da bir koltukta oturuyor musun.
function GF.playerSitting(player)
    local ok, yes = pcall(function() return player:isSitOnGround() or player:isSittingOnFurniture() end)
    return ok and yes == true
end

local function brainReset()
    Brain.cur, Brain.data, Brain.done = nil, {}, false
    if GF.npc then GF.dropStaleProps(GF.npc) end
    lookStop()
end
GF.brain = Brain
-- Komut / görev verilince eldeki uğraş biter (çıkışı oynar), sonra yeni karar verilir.
function GF.brainInterrupt()
    if Brain.cur then Brain.done = true end
end
function GF.brainTry(kind)
    forcedKind = kind
    GF.brainInterrupt()
end

-- Çit / korkuluk tırmanması. Yol bulucu bazen kestirme olarak korkuluğun üstünden geçiriyor; öbür taraf boşluksa
-- (platformun, balkonun kenarı) tırmanma hiç bitmiyor, Emily o pozda donup kalıyordu; kaldırılınca da aynı yoldan
-- yine tırmanıp kilitleniyordu. Tırmanma Climb.MS'de bitmezse elle bitirilir: öbür tarafta zemin varsa oraya konur,
-- yoksa bu tarafta ayağa kalkar ve gittiği yer ulaşılamaz sayılır (GF.climbBlockedAt: ev işi o kareyi bırakır).
local Climb = { MS = 2000 }

function Climb.farSide(npc)
    local sq = npc:getCurrentSquare()
    if not sq then return nil end
    local f = npc:getForwardDirection()
    local fx, fy = f:getX(), f:getY()
    local dx, dy = 0, 0
    if math.abs(fx) >= math.abs(fy) then dx = fx > 0 and 1 or -1 else dy = fy > 0 and 1 or -1 end
    return getCell():getGridSquare(sq:getX() + dx, sq:getY() + dy, sq:getZ())
end

function Climb.finish(npc, now)
    local far = Climb.farSide(npc)
    recoverTransit(npc)
    if far and far:TreatAsSolidFloor() and far:isFree(false) then
        GF.trace("emily: climb did not finish, putting her on the other side")
        placeAt(npc, far)
        return
    end
    GF.trace("emily: climb leads to a drop, staying on this side")
    GF.climbBlockedAt = now
end

-- Yüksek çit (TallHoppable): oyuncu tırmanır, zombi tırmanamaz; Emily takipte arada yüksek çit varsa takılıp
-- 6 sn sonra ışınlanıyordu. Şimdi 1.5 sn takılınca sana giden düz çizgide yüksek çit arar; varsa çitin dibine
-- yürür, oyuncunun tırmanma animasyonuyla (WP_CompClimbWallStart / End) öbür tarafa geçer.
function Climb.tallEdge(a, b)
    local dx, dy = b:getX() - a:getX(), b:getY() - a:getY()
    if dy == -1 and dx == 0 then return a:getProperties():has(IsoFlagType.TallHoppableN) end
    if dy == 1 and dx == 0 then return b:getProperties():has(IsoFlagType.TallHoppableN) end
    if dx == -1 and dy == 0 then return a:getProperties():has(IsoFlagType.TallHoppableW) end
    if dx == 1 and dy == 0 then return b:getProperties():has(IsoFlagType.TallHoppableW) end
    return false
end

-- Emily'den (tx, ty)'ye düz çizgide ilk yüksek çit: çitin bu yanındaki kare ve öbür yanındaki kare.
function Climb.tallFenceOnLine(npc, tx, ty, z)
    local x0, y0 = npc:getX(), npc:getY()
    local steps = math.floor(math.sqrt((tx - x0) ^ 2 + (ty - y0) ^ 2) / 0.25)
    local prev = getCell():getGridSquare(math.floor(x0), math.floor(y0), z)
    for i = 1, math.min(steps, 60) do
        local s = getCell():getGridSquare(math.floor(x0 + (tx - x0) * i / steps), math.floor(y0 + (ty - y0) * i / steps), z)
        if s and prev and s ~= prev then
            if s:getX() ~= prev:getX() and s:getY() ~= prev:getY() then
                -- Çaprazdan geçiş: araya köşedeki kare girer.
                local c = getCell():getGridSquare(s:getX(), prev:getY(), z)
                if c and Climb.tallEdge(prev, c) then return prev, c end
                if c and Climb.tallEdge(c, s) then return c, s end
            elseif Climb.tallEdge(prev, s) then
                return prev, s
            end
            prev = s
        end
    end
    return nil
end

function Climb.wallTick(ctx)
    local npc, now, w = ctx.npc, ctx.now, Climb.wall
    if not w then
        if stuckFor(npc, now) < 1500 then return false end
        local z = math.floor(npc:getZ())
        if z ~= math.floor(ctx.az or z) then return false end
        local a, b = Climb.tallFenceOnLine(npc, ctx.ax, ctx.ay, z)
        if not a or not b:TreatAsSolidFloor() or not b:isFree(false) then return false end
        w = { phase = "go", a = a, b = b, since = now }
        Climb.wall = w
        GF.trace("emily: tall fence between %d,%d and %d,%d, climbing over", a:getX(), a:getY(), b:getX(), b:getY())
    end
    if now - w.since > 15000 then
        GF.trace("emily: could not reach the tall fence, giving up")
        Climb.wall = nil
        return false
    end
    local ax, ay = w.a:getX() + 0.5, w.a:getY() + 0.5
    local bx, by = w.b:getX() + 0.5, w.b:getY() + 0.5
    if w.phase == "go" then
        local dd = (npc:getX() - ax) ^ 2 + (npc:getY() - ay) ^ 2
        if dd > 0.45 * 0.45 and not (dd <= 1.2 and stuckFor(npc, now) > 1000) then
            setGait(npc, "walk")
            pathTo(npc, ax, ay, w.a:getZ(), now, 0.4)
            return true
        end
        stopMoving(npc)
        placeExact(npc, ax, ay)
        npc:faceLocationF(bx, by)
        setPose(npc, "climbwall_start", nil, now)
        w.phase, w.at = "up", now + 1100
        return true
    end
    if w.phase == "up" then
        npc:faceLocationF(bx, by)
        if now < w.at then return true end
        Climb.wall = nil
        resetStuck()
        placeAt(npc, w.b)
        npc:faceLocationF(bx + (bx - ax), by + (by - ay))
        setPose(npc, "climbwall_end", 1000, now)
        GF.trace("emily: over the tall fence")
        return true
    end
    Climb.wall = nil
    return false
end

-- Son çare: bir dakikada üç kez takılıp kaldırıldıysa hep aynı yere takılıyordur. Elindeki iş bırakılır, Emily
-- eve (beklerken bekleme yerine, takipteyse yanına) ışınlanır.
function Climb.noteRecovery(player, npc, state, now)
    Climb.recent = Climb.recent or {}
    table.insert(Climb.recent, now)
    while Climb.recent[1] and now - Climb.recent[1] > 60000 do table.remove(Climb.recent, 1) end
    if #Climb.recent < 3 then return end
    Climb.recent = {}
    if GF.chores and GF.chores.drop then GF.chores.drop() end
    local x, y, z = anchorFor(player, state)
    local sq = x and state.mode ~= "follow" and getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0))
    GF.trace("emily: stuck 3 times in a minute, moving her %s", sq and "home" or "next to you")
    if sq and sq:TreatAsSolidFloor() then
        placeAt(npc, sq)
    else
        teleportNear(npc, player)
    end
end

local function update(player, now)
    local state = GF.state(player)
    if not state or state.dead then return end
    if Car.carTick(player, state, now) then return end
    local npc = ensureNpc(player)
    if not npc then return end
    if GF.placeNearOnFind then
        GF.placeNearOnFind = nil
        teleportNear(npc, player)
    end
    if npc:isDead() then
        state.dead = true
        GF.npc = nil
        return
    end

    npc:setVariable("WPCompanion", true)
    npc:setVariable("NoZombieHandling", true)
    npc:setTarget(nil)
    if GF.tracing() then GF.watchFloor(npc) end
    -- Sürünen zombiye dönüşme işareti hemen silinir (yerden kalkma beklemesinden önce): bekleme bitene kadar
    -- oyun onu sürünen zombi yapıyordu.
    if npc:isCrawling() or npc:isBecomeCrawler() then keepStanding(npc) end
    local transit = transitState(npc)
    if transit then
        transitSince = transitSince or now
        if string.find(transit, "ClimbOverFence", 1, true) and now - transitSince > Climb.MS then
            transitSince = nil
            Climb.finish(npc, now)
            Climb.noteRecovery(player, npc, state, now)
            return
        end
        if now - transitSince <= 5000 then
            GF.setHealth(npc, math.max(0.01, state.health or CFG.MAX_HEALTH))
            return
        end
        GF.trace("emily: stuck in %s for %.1f s, standing her up", transit, (now - transitSince) / 1000)
        transitSince = nil
        recoverTransit(npc)
        Climb.noteRecovery(player, npc, state, now)
    else
        transitSince = nil
        -- Tırmanma bittiği hâlde animasyon tırmanmada kaldıysa (1 sn) bitirilir.
        local ok, aname = pcall(function() return npc:getActionStateName() end)
        if ok and aname and GF.CLIMB_DONE[aname] then
            GF.stuckActionSince = GF.stuckActionSince or now
            if now - GF.stuckActionSince > 1000 then
                GF.stuckActionSince = nil
                GF.unstickAction(npc)
            end
        else
            GF.stuckActionSince = nil
        end
    end
    keepStanding(npc)
    if not GF.testHold then settle(npc, now) end
    -- Elinde uğraş eşyası varken ikisi de bekler (GF.holdingProp); eşyayı bırakınca yapılır.
    local holding = GF.holdingProp(npc)
    if GF.cleanAt and GF.cleanAt[1] and now >= GF.cleanAt[1] and not holding then
        table.remove(GF.cleanAt, 1)
        GF.cleanLook(npc)
    end
    -- Dövüşte / sonradan eklenen kan ve yaralar 5 sn'de bir kontrol edilir, varsa silinir.
    if now >= (GF.dirtyCheckAt or 0) and not holding then
        GF.dirtyCheckAt = now + 5000
        local ok, blood, marks, attached = pcall(function()
            local v = npc:getHumanVisual()
            local a = npc:getAttachedItems()
            return v:getTotalBlood(), v:getBodyVisuals():size(), a and a:size() or 0
        end)
        if ok and (blood > 0 or marks > 0 or attached > 0) then
            -- Önceki temizlik aynı şeyi silemediyse model her 5 sn'de yeniden kurulup titremesin: dakikada bir denenir.
            local sig = string.format("%.3f/%d/%d", blood, marks, attached)
            if sig == GF.dirtySig then
                GF.dirtyCheckAt = now + 60000
                GF.trace("emily: cleanup did not remove it last time (blood %.2f, wounds %d, stuck items %d), next try in 1 min",
                    blood, marks, attached)
            else
                GF.trace("emily: cleaning her look (blood %.2f, wounds %d, stuck items %d)", blood, marks, attached)
            end
            GF.dirtySig = sig
            GF.cleanLook(npc)
        elseif ok then
            GF.dirtySig = nil
        end
    end
    state.px, state.py, state.pz = npc:getX(), npc:getY(), npc:getZ()
    Ghost.record(state, npc, now)
    GF.watchHomecoming(player, npc, state)
    if state.mode == "home" and state.hx then state.px, state.py, state.pz = state.hx, state.hy, state.hz end
    if state.mode == "wait" and not state.wx then state.wx, state.wy, state.wz = npc:getX(), npc:getY(), npc:getZ() end
    if state.mode == "wait" and state.wx then state.px, state.py, state.pz = state.wx, state.wy, state.wz end
    GF.setHealth(npc, math.max(0.01, state.health or CFG.MAX_HEALTH))

    -- Kısa hareketler (e_...) sen uzaklaşınca yarıda kalır; takip beklemez.
    local emoting = string.sub(npc:getVariableString("WPPose") or "", 1, 2) == "e_"
    if emoting and state.mode == "follow" and dist2(player, npc) > (CFG.FOLLOW_DIST + 1) ^ 2 then poseUntil = now end
    if emoting and poseUntil > now and #hostileZombies(npc, 6) > 0 then poseUntil = now end
    if poseUntil > 0 and now < poseUntil then return end
    if poseUntil > 0 then setPose(npc, "none", nil, now) end
    -- Testler (WP_Tests) hareketi kendileri yönetirken davranış durur.
    if GF.testHold then return end

    local ctx = { player = player, npc = npc, state = state, now = now }
    closeBehind(ctx)
    if state.restUntil then
        brainRun("rest", ctx)
        if not state.restUntil then brainLeave(ctx) end
        return
    end
    if zombiesHuntNpc(player, npc, state, now) then return end
    if lastCombat > 0 and now - lastCombat > CFG.UNEQUIP_MS then
        lastCombat = 0
        unequip(npc)
        GF.cleanLook(npc)
    end

    -- 1) dövüş: dibine çok zombi girdiyse geri çekil; yoksa yay ya da yakın dövüşle fırsat kolla
    local plan = combatPlan(ctx)
    if plan then
        ctx.plan = plan
        brainRun("combat", ctx)
        return
    end

    -- 2) süren ev işi / ziyaret kendi yürüyüşünü yönetir (bahçeye çıkabilir, sana gelebilir)
    if (Brain.cur == "chore" or Brain.cur == "visit") and not Brain.done then
        resetStuck()
        brainRun(Brain.cur, ctx)
        return
    end

    -- 3) yol: takipte senden, evde / beklemede o yerden uzaklaştıysa
    local ax, ay, az = anchorFor(player, state)
    if not ax then return end
    local d = math.sqrt((npc:getX() - ax) ^ 2 + (npc:getY() - ay) ^ 2)
    ctx.ax, ctx.ay, ctx.az, ctx.d = ax, ay, az, d
    -- Kat farkı: düşerken ya da merdivendeyken hemen değil, 1.5 sn sürerse ışınlanır.
    if state.mode == "follow" and math.floor(npc:getZ()) ~= math.floor(player:getZ()) and not npc:isbFalling() then
        floorDiffSince = floorDiffSince or now
    else
        floorDiffSince = nil
    end
    if state.mode == "follow" and (d > CFG.TELEPORT_DIST or (floorDiffSince and now - floorDiffSince > 1500)) then
        floorDiffSince = nil
        resetStuck()
        GF.trace("emily: teleport to you (%.1f tiles, floor %d vs %d)", d, math.floor(npc:getZ()), math.floor(player:getZ()))
        teleportNear(npc, player)
        return
    end
    local limit = state.mode == "home" and 6 or (state.mode == "wait" and 4 or CFG.FOLLOW_DIST)
    -- Evde: evin içindeyse (açık alanda 6 kare içindeyse) yerinde sayılır; uğraşlar evin her yerinde olur.
    local away = d > limit
    if away and state.mode == "home" and inRegion(ctx, npc:getCurrentSquare()) then away = false end
    -- Evde: ev bir binaysa ve Emily binanın dışında kaldıysa eve döner: önce kapıdan (kapalıysa açar, girer,
    -- kapatır; WP_CompanionChores.returnHome), olmazsa yürür, takılırsa ışınlanır.
    if state.mode == "home" and GF.chores and not (Brain.cur == "chore" and not Brain.done) then
        local a = GF.chores.homeArea(state)
        local sq = npc:getCurrentSquare()
        if a.building and a.enclosed and sq and not GF.chores.insideHome(a, sq) then
            if brainLeave(ctx) and GF.chores.returnHome(npc, state, now) then
                Brain.cur, Brain.data, Brain.done = "chore", {}, false
                branch("chore", "return")
                return
            end
            away = true
        end
    end
    ctx.away = away
    if state.mode == "follow" and (away or Climb.wall) and Climb.wallTick(ctx) then return end
    -- Yol yoksa (kapalı kapı, çit) 6 sn sonra yanına / eve ışınlanır. Evde / beklemede yakın olsa da:
    -- kapının önünde dikilip kalmasın.
    if away and (d > limit + 1.5 or state.mode ~= "follow") and stuckFor(npc, now) > 6000 then
        resetStuck()
        GF.trace("emily: stuck (%s, %.1f tiles away), teleporting", tostring(state.mode), d)
        if state.mode == "follow" then
            teleportNear(npc, player)
        else
            local hs = getCell():getGridSquare(math.floor(ax), math.floor(ay), math.floor(az or 0))
            if hs then placeAt(npc, hs) end
        end
        return
    end
    if not away then resetStuck() end
    -- Takipte yola çıktıysa arkandaki yere varana kadar yürür (yolda tekrar tekrar durup kalkmaz).
    if away or (Brain.cur == "travel" and not Brain.done) then
        GF.followIdleSince = nil
        lookStop()
        brainRun("travel", ctx)
        return
    end

    -- 4) sakin anlar: eldeki uğraş bitene kadar sürer (bitince çıkışı, ör. koltuktan kalkma, oynar).
    -- Uğraşın ortasında iş çıkarsa (ya da sen görev verdiysen) uğraşı bırakıp işe geçer.
    local cur = Brain.cur and STATES[Brain.cur]
    if cur and not cur.free and not cur.urgent and Brain.cur ~= "chore" and Brain.cur ~= "visit" and not Brain.done
            and Brain.data.kind ~= "sleep" and GF.chores and GF.chores.peek(player, npc, state, now) then
        Brain.done = true
    end
    -- Sen oturduğun için oturduysa sen kalkınca kalkar.
    if Brain.cur and Brain.data.withYou and not Brain.done and not GF.playerSitting(player) then Brain.done = true end
    if Brain.done and not brainLeave(ctx) then return end
    cur = Brain.cur and STATES[Brain.cur]
    if cur and cur.urgent then
        if not brainLeave(ctx) then return end
        cur = nil
    end
    if cur and not cur.free then
        brainRun(Brain.cur, ctx)
        return
    end
    -- Az önce dövüştüyse ve etrafta zombi varsa oturup bir şeyle uğraşmaz, tetikte bekler.
    if ctx.nearby and #ctx.nearby > 0 and now - lastCombat < 6000 then
        brainRun("idle", ctx)
        return
    end
    if Brain.cur == "idle" and now - Brain.data.since < Brain.data.wait then
        brainRun("idle", ctx)
        return
    end
    -- sırası: sohbet ziyareti, ev işi, yeni bir uğraş; hiçbiri yoksa boşta
    if homeVisit(player, npc, state, now) then
        brainRun("visit", ctx)
        return
    end
    if GF.chores and GF.chores.update(player, npc, state, now) then
        Brain.cur, Brain.data, Brain.done = "chore", {}, false
        branch("chore")
        lookStop()
        return
    end
    local act = pickActivity(ctx)
    if act then
        brainRun(act.state, ctx, act)
        return
    end
    brainRun("idle", ctx)
    Brain.data.since, Brain.data.wait = now, 3000
end

-- Sen ölünce: bağırır, koşup yanına gelir, yere çöküp oturur ve 20 sn arayla en fazla 3 kez veda eder.
-- Zombi gelse de kalkmaz. 15 sn'de yanına varamazsa olduğu yerde oturur.
local MOURN_LINES, MOURN_GAP_MS, MOURN_GO_MS = 3, 20000, 15000
local mourn = nil
local function mournTick(player, now)
    local npc = GF.npc
    local state = GF.state(player)
    if not npc or npc:isDead() or not state or state.dead then return end
    if not mourn then
        mourn = { x = player:getX(), y = player:getY(), z = player:getZ(), at = now, phase = "go", said = 0 }
        stopMoving(npc)
        setPose(npc, "none", nil, now)
        bark("PlayerDown")
        GF.trace("emily: you died, going to you")
        return
    end
    if mourn.phase == "go" then
        local d = math.sqrt((npc:getX() - mourn.x) ^ 2 + (npc:getY() - mourn.y) ^ 2)
        if d > 1.3 and now - mourn.at < MOURN_GO_MS then
            setGait(npc, "run")
            pathTo(npc, mourn.x, mourn.y, mourn.z, now, 1.0)
            return
        end
        stopMoving(npc)
        pcall(function() npc:faceLocationF(mourn.x, mourn.y) end)
        setPose(npc, "sit", nil, now)
        mourn.phase, mourn.at = "sit", now - MOURN_GAP_MS + 2500
        GF.trace("emily: sitting by you (%.1f tiles)", d)
        return
    end
    if mourn.said < MOURN_LINES and now - mourn.at >= MOURN_GAP_MS then
        mourn.said, mourn.at = mourn.said + 1, now
        bark("PlayerDied")
    end
end

Events.OnTick.Add(function()
    local now = GF.clock()
    local car = GF.npc and GF.npc:getVehicle()
    if car then
        -- Oyun yalnız oyuncuları koltuklarına sabitliyor; Emily (zombi) arabada kayıp dışarıda kalabiliyordu.
        local ok, seat = pcall(function() return car:getSeat(GF.npc) end)
        if ok and seat and seat >= 0 then Car.holdSeat(GF.npc, car, seat) end
        GF.faceCarForward(GF.npc, car)
    elseif GF.npc then
        gazeFrame(GF.npc, now)
    end
    -- Yeniden doğduktan sonraki 60 sn: eski kopya belirdiği karede kaldırılır (sen görmeden).
    if GF.ghostWatch() and getPlayer() then GF.sweepStrays(getPlayer()) end
    if now < nextTick then return end
    nextTick = now + CFG.TICK_MS
    local player = getPlayer()
    if not player then return end
    if player:isDead() then
        mournTick(player, now)
        return
    end
    mourn = nil
    if now >= nextFind then
        nextFind = now + CFG.FIND_MS
        initState(player)
        GF.sweepStrays(player)
    end
    update(player, now)
end)

-- Zombi sesi (inleme, hırıltı): oyun en yakın zombileri seslendirirken onu da seçebiliyor; ses kendi
-- güncellemesinin hemen ardından, her karede kesilir (eskiden 0.3 sn'de bir kesildiği için bir an duyuluyordu).
Events.OnZombieUpdate.Add(function(zombie)
    if zombie ~= GF.npc then return end
    local emitter = zombie:getEmitter()
    if emitter then emitter:stopSoundByName(zombie:getVoiceSoundName()) end
    -- Ateşe basarsa tutuşmaz; yanan Emily yürüdüğü yerleri (evin içini) de tutuşturuyordu.
    if zombie:isOnFire() then zombie:StopBurning() end
    -- Hedefi olmayan zombi yakındaki cesede yürüyüp yer, önüne çıkan kapıyı / pencereyi döver
    -- (IsoZombie.updateSearchForCorpse, collideWith). "useless" bunları kapatmıyor; her karede silinir.
    pcall(function()
        if zombie:getEatBodyTarget() then zombie:setEatBodyTarget(nil, false) end
        zombie:setBodyToEat(nil)
        if zombie:getThumpTarget() then zombie:setThumpTarget(nil) end
        local st = tostring(zombie:getCurrentState())
        if string.find(st, "EatBody", 1, true) or string.find(st, "ThumpState", 1, true) then
            zombie:changeState(ZombieIdleState.instance())
        end
    end)
end)

-- Oyuncunun vuruşları ona hiç değmez: vuruş hedefleri seçilirken (tuşa basınca, oyuncu güncellemesinde; vuruş
-- karesinde, OnWeaponSwingHitPoint'ten hemen sonra) "vurulabilir" olmayan karakter listeye girmez
-- (CombatManager, isShootable). Oyun zombinin kendi güncellemesinde bunu her karede yeniden açtığı için iki
-- anda da kapatılır. Eskiden vuruş ona değiyor, hasar vermiyordu ama vuruş sesi çıkıyor, silah yıpranıyordu.
function GF.notATarget()
    local npc = GF.npc
    if npc and not npc:isDead() then npc:setShootable(false) end
end
Events.OnPlayerUpdate.Add(GF.notATarget)
if Events.OnWeaponSwingHitPoint then Events.OnWeaponSwingHitPoint.Add(GF.notATarget) end
Events.OnWeaponHitCharacter.Add(function(attacker, target, weapon, damage)
    if isNpc(target) then target:setAvoidDamage(true) end
end)

-- Zombi yokken yavaşça iyileşir.
Events.EveryTenMinutes.Add(function()
    local state = GF.state(nil)
    if not state or state.dead or not GF.npc then return end
    if #hostileZombies(GF.npc, 10) == 0 then
        state.health = math.min(CFG.MAX_HEALTH, (state.health or CFG.MAX_HEALTH) + 0.05)
    end
end)

-- ---------------------------------------------------------------- komutlar

function GF.command(player, mode)
    local state = GF.state(player)
    if not state or state.dead then return end
    -- "gohome": işaretli eve geri döner (ev yeri değişmez). "wait": evi silmeden geçici bir yerde bekler
    -- (ör. yağma turunda bir evin içi); orada 4 kare içinde takılır, oturur.
    local npc = GF.npc
    if mode == "gohome" then
        if not state.hx then return end
        mode = "home"
    elseif mode == "home" then
        state.hx, state.hy, state.hz = player:getX(), player:getY(), player:getZ()
    elseif mode == "wait" and npc then
        state.wx, state.wy, state.wz = npc:getX(), npc:getY(), npc:getZ()
    elseif mode == "wait" then
        -- Arabada bekliyor; inince bekleyeceği yer o anki yerinden alınır.
        state.wx = nil
    end
    state.mode = mode
    GF.trace("emily: command %s, mode now %s", tostring(mode), tostring(state.mode))
    -- Evden ayrılınca eldeki ev işi hemen bırakılır (toparlarken taşıdığı eşya evde bir yere konur). Yoksa iş
    -- askıda kalıyordu: eşya, Emily seninle yürürken başka bir yere bırakılıyordu. "Ev" yeniden seçilince iş sürer
    -- (ateşe götürdüğü odun kaybolmasın).
    if mode ~= "home" and GF.chores and GF.chores.drop then GF.chores.drop() end
    GF.brainInterrupt()
    bark(mode == "follow" and "Follow" or (mode == "wait" and "Wait" or "Home"))
end

-- Görünüm penceresinde (WP_CompanionStyle) "Uygula": saç, ten, renk ve kıyafet yeniden uygulanır. Cinsiyet
-- değiştiyse burada bir şey yapılmaz; ensureNpc onu yeni cinsiyetiyle yeniden doğurur.
function GF.restyle(player)
    local state = GF.state(player)
    if not state or state.dead or not GF.npc then return end
    state.outfitTried = nil
    if (state.gender or "female") ~= GF.Look.choice().gender then return end
    dressAsHuman(GF.npc, state)
end

-- Menüdeki "Sıfırla": takılırsa elle kurtarma. Animasyon ve durum sıfırlanır (tırmanma, yere düşme, oturma, yerinde
-- koşma), eldeki iş ve uğraş bırakılır; takipteyse yanına, değilse bekleme / ev yerine konur. Mod değişmez.
function GF.reset(player)
    local state = GF.state(player)
    local npc = GF.npc
    if not state or state.dead or not npc or GF.inCar(state) then return end
    GF.trace("emily: reset from the menu (state %s)", tostring(npc:getCurrentState()))
    if GF.together and GF.together.active() then GF.together.stop("reset") end
    if GF.chores and GF.chores.drop then GF.chores.drop() end
    brainReset()
    transitSince, GF.climbBlockedAt, Climb.recent, Climb.wall = nil, nil, {}, nil
    runFrom, runOffUntil, chase.z = nil, 0, nil
    pcall(function() npc:setOnFloor(false) end)
    pcall(function() npc:setKnockedDown(false) end)
    pcall(function() npc:setFallOnFront(false) end)
    keepStanding(npc)
    npc:changeState(ZombieIdleState.instance())
    GF.unstickAction(npc)
    setGait(npc, "walk")
    poseUntil = 0
    local x, y, z = anchorFor(player, state)
    local sq = state.mode ~= "follow" and x and getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0))
    if sq and sq:TreatAsSolidFloor() then
        placeAt(npc, sq)
    else
        teleportNear(npc, player)
    end
    GF.setHealth(npc, math.max(0.01, state.health or CFG.MAX_HEALTH))
end

-- Silah ver: oyuncunun silahı Emily'ye geçer (türü ve sağlamlığı saklanır); aynı yuvadaki eskisi geri verilir.
-- Yuvalar: "weapon" (yakın dövüş) ve "bow" (yay/arbalet). Oklar ayrıca sayı olarak tutulur.
function GF.takeWeapon(player, slot)
    local state = GF.state(player)
    if not state or not state[slot] then return end
    local item = instanceItem(state[slot].type)
    if item then
        item:setCondition(state[slot].cond or item:getConditionMax())
        player:getInventory():AddItem(item)
    end
    state[slot] = nil
    if slot == "bow" and (state.arrows or 0) > 0 then
        player:getInventory():AddItems(CFG.ARROW, state.arrows)
        state.arrows = 0
    end
    if GF.npc then unequip(GF.npc) end
end

function GF.giveWeapon(player, item)
    local state = GF.state(player)
    if not state or state.dead then return end
    local slot = CFG.BOWS[item:getFullType()] and "bow" or "weapon"
    GF.takeWeapon(player, slot)
    if player:getPrimaryHandItem() == item then player:setPrimaryHandItem(nil) end
    if player:getSecondaryHandItem() == item then player:setSecondaryHandItem(nil) end
    item:getContainer():Remove(item)
    state[slot] = { type = item:getFullType(), cond = item:getCondition() }
    bark("Weapon")
end

function GF.giveArrows(player)
    local state = GF.state(player)
    if not state or state.dead then return end
    local inv = player:getInventory()
    local n = inv:getCountType(CFG.ARROW)
    if n <= 0 then return end
    inv:RemoveAll(CFG.ARROW, n)
    state.arrows = (state.arrows or 0) + n
    bark("Arrows")
end

local function giftableWeapons(player)
    local list = {}
    local items = player:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if instanceof(it, "HandWeapon") and it:getCondition() > 0 and (CFG.BOWS[it:getFullType()] or not it:isRanged()) then
            table.insert(list, it)
        end
    end
    return list
end

-- Menü (WP_CompanionMenu) için dışa açılanlar.
GF.giftableWeapons = giftableWeapons
GF.move = { pathTo = pathTo, setPose = setPose, setGait = setGait, stopMoving = stopMoving, placeAt = placeAt,
            placeExact = placeExact }
GF.weaponItemCached = weaponItem
GF.CFG.ARROW = CFG.ARROW

function GF.weaponLabel(state, slot)
    local w = state[slot]
    if not w then return nil end
    local item = weaponItem(w.type)
    local label = item and item:getDisplayName() or w.type
    if slot == "bow" then label = label .. " + " .. tostring(state.arrows or 0) end
    return label
end

function GF.weaponTexture(fullType)
    local item = weaponItem(fullType)
    return item and item:getTex() or nil
end
