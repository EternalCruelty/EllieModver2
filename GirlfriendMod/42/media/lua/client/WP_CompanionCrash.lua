-- Emily arabadayken araba bir yere çarpınca oyun çöküyordu. Oyun çarpışmada koltuktaki herkese yara açar
-- (BaseVehicle.damagePlayers -> addRandomDamageFromCrash); zombinin yara verisi (BodyDamage) olmadığı için
-- Java hata verir. Oyun yalnız godMod'lu yolcuyu atlar, ama godMod debug modu dışında açılmıyor
-- (PlayerCheats.isCheatAllowed), o yüzden dressAsHuman'daki setGodMod normal oyunda işe yaramıyor.
-- Çözüm: Emily bir arabadayken "kazada oyuncu hasarı" sandbox ayarı (PlayerDamageFromCrash) kapatılır.
-- Ayar açıksa arabadaki oyuncuların yarası burada, oyunun kendi hesabıyla verilir (hız farkı, 600 ms ara).
-- Oyun bu ayarı kayda da yazdığı için eski değeri dünyanın ModData'sında tutulur ve Emily arabadan inince
-- ya da oyun açılınca geri konur.
-- Aynı sebeple (godMod) araba ona çarpınca da ölüyordu; bunun için Crash.checkHealth.
require "WP_Companion"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF

local Crash = { OPTION = "PlayerDamageFromCrash", COOLDOWN_MS = 600 }
GF.crash = Crash

local function store()
    return ModData.getOrCreate("WPCompanion")
end

local function option()
    local ok, o = pcall(function() return getSandboxOptions():getOptionByName(Crash.OPTION) end)
    return ok and o or nil
end

local function setOption(o, value)
    pcall(function() o:setValue(value) end)
    if SandboxVars then SandboxVars[Crash.OPTION] = value end
end

-- Emily koltuğa oturmadan hemen önce çağrılır (WP_Companion Car.sitIn): aynı karede çarpışma olsa bile ayar
-- kapalıdır. Çok oyunculuda oyun yolculara bu yolla yara açmadığı için dokunulmaz.
function Crash.guard()
    if isClient() then return end
    local data = store()
    if data.crashDamageWas ~= nil then return end
    local o = option()
    if not o then return end
    data.crashDamageWas = o:getValue() == true
    setOption(o, false)
    Crash.last, Crash.lastCar, Crash.cooldownUntil = nil, nil, 0
    GF.trace("emily: in a car, crash damage handled by the mod (was %s)", tostring(data.crashDamageWas))
end

function Crash.release()
    local data = store()
    if data.crashDamageWas == nil then return end
    local o = option()
    if o then setOption(o, data.crashDamageWas) end
    GF.trace("emily: out of the car, crash damage setting back to %s", tostring(data.crashDamageWas))
    data.crashDamageWas = nil
    Crash.last, Crash.lastCar = nil, nil
end

-- Oyunun BaseVehicle.update'teki hesabı: yatay hız farkı 1'i geçerse çarpma sayılır; hızlanırken 6'yla
-- sınırlanır, 6'dan yavaşken 3'e bölünür; yolculara verilen hasar farkın 3 katı.
function Crash.delta(prev, cur)
    local dx, dz = cur[1] - prev[1], cur[2] - prev[2]
    local d = math.sqrt(dx * dx + dz * dz)
    local prevSq = prev[1] * prev[1] + prev[2] * prev[2]
    if cur[1] * cur[1] + cur[2] * cur[2] > prevSq and d > 6 then d = 6 end
    if d <= 1 then return nil end
    if math.sqrt(prevSq) < 6 then d = d / 3 end
    return d * 3
end

function Crash.hurtPlayers(car, amount)
    for seat = 0, car:getMaxPassengers() - 1 do
        local chr = car:getCharacter(seat)
        if chr and instanceof(chr, "IsoPlayer") and not chr:isGodMod() then
            pcall(function() car:addRandomDamageFromCrash(chr, amount) end)
            triggerEvent("OnPlayerGetDamage", chr, "CARCRASHDAMAGE", amount)
        end
    end
end

function Crash.watch(car, now)
    local v = car:getLinearVelocity(Vector3f.new())
    local cur = { v:x(), v:z() }
    local prev = Crash.lastCar == car and Crash.last or nil
    Crash.last, Crash.lastCar = cur, car
    if not prev or now < (Crash.cooldownUntil or 0) then return end
    local amount = Crash.delta(prev, cur)
    if not amount or Crash.zombiesNear(car) then return end
    Crash.cooldownUntil = now + Crash.COOLDOWN_MS
    GF.trace("emily: car crash (%.2f), hurting the players in it", amount)
    Crash.hurtPlayers(car, amount)
end

-- Yakında (5 kare) hareket eden bir araba var mı.
function Crash.carNear(npc)
    local ok, near = pcall(function()
        local it = getCell():getVehicles():iterator()
        while it:hasNext() do
            local v = it:next()
            if v:DistToSquared(npc) < 25 and math.abs(v:getCurrentSpeedKmHour()) > 1 then return true end
        end
        return false
    end)
    return ok and near
end

-- Arabanın yakınında (5 kare) Emily dışında zombi var mı: araba zombiye çarparken de hız düşer, oyun bunu
-- kaza saymaz; yanlışlıkla yara açılmasın diye o anlar atlanır.
function Crash.zombiesNear(car)
    local zombies = getCell():getZombieList()
    for i = 0, zombies:size() - 1 do
        local z = zombies:get(i)
        if z ~= GF.npc and not z:isDead() and not GF.isOtherCompanion(z) and z:DistToSquared(car) < 25 then return true end
    end
    return false
end

-- Oyunun doğrudan verdiği hasar can payından düşer (GF.setHealth). Yakında hareket eden bir araba varsa (araba
-- çarptı ya da ezdi) düşen miktar Emily'nin kendi canından eksilir; canı biterse ölmez, dinlenmeye çekilir
-- (GF.knockOut). Başka hasar (yanlışlıkla vuruş, ateş) eskisi gibi sayılmaz, pay yeniden doldurulur.
function Crash.checkHealth(npc)
    local want = GF.healthSet
    if not want or GF.healthNpc ~= npc or npc:isDead() then return end
    local lost = want - npc:getHealth()
    if lost < 0.001 then return end
    local player = getPlayer()
    local state = player and GF.state(player)
    if not state or not Crash.carNear(npc) then
        GF.setHealth(npc, want - GF.HEALTH_BUFFER)
        return
    end
    state.health = (state.health or 4) - lost
    GF.trace("emily: took %.2f damage from the game (car hit?), health %.2f", lost, state.health)
    if state.health > 0 then
        GF.setHealth(npc, state.health)
    elseif state.restUntil then
        state.health = 0.01
        GF.setHealth(npc, state.health)
    else
        GF.knockOut(player, npc, state)
    end
end

function Crash.tick(now)
    local npc = GF.npc
    if npc then Crash.checkHealth(npc) end
    local car = npc and not npc:isDead() and npc:getVehicle() or nil
    if not car then
        Crash.release()
        return
    end
    Crash.guard()
    if store().crashDamageWas then Crash.watch(car, now) end
end

-- Guard event registration so a missing event in a game/API variant does not abort this file.
if Events and Events.OnGameStart and Events.OnGameStart.Add then
    Events.OnGameStart.Add(function()
        local ok, err = pcall(Crash.release)
        if not ok then GF.trace("emily: crash release error: %s", tostring(err)) end
    end)
end

if Events and Events.OnTick and Events.OnTick.Add then
    Events.OnTick.Add(function()
        local ok, err = pcall(Crash.tick, GF.clock())
        if not ok then GF.trace("emily: crash guard error: %s", tostring(err)) end
    end)
else
    print("[WP] Girlfriend Mod: OnTick event unavailable; crash guard is disabled")
end
