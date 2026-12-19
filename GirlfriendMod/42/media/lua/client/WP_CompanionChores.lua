-- Emily'nin ev işleri ve yük taşıması.
-- Evde bırakılınca (mod "home") seçilen görevi yapar; "Kendin seç"te sırayla bakar:
--   temizlik (cesetleri götürür, yerdeki kanı siler) > ateşi besler (yanan kamp ateşi azalınca evdeki
--   kaplardan yakıt atar) > yemek pişirir (evdeki çiğ yiyecekleri yanan ateşte pişirir) > taşıdığı yükü
--   eve boşaltır > iş yoksa saatte bir ev alanında yiyecek/malzeme toplar.
-- Ev alanı: ev bir binadaysa binanın içi + 7 kare çevresi, açık alandaysa evin 12 kare çevresi.
-- Yolda takılırsa (kapalı kapı, çit) bir kez hedefe geçer; yine takılırsa o kare 10 dakika denenmez.
-- Toparlama ("Ortalığı topla" görevi, "Kendin seç"te de sırası gelince): ev alanındaki yerdeki eşyaları kaplara
--   (kap yoksa evin ortasına) taşır; taret, kazık ve tuzaklara dokunmaz.
-- Ev kuralları (Emily menüsü > Ev kuralları; modData'da, ikisi de yoksa eski davranış):
--   leaveItems: "Kendin seç"te ortada duran eşyaları kaldırmaz. "Ortalığı topla" görevini verirsen yine toplar.
--   keepJunk: istenmeyen ve bozuk eşyaları atmaz; toparlarken onları da öbür eşyalar gibi kaldırır.
-- Yük: 20 kg'lık çantası (WP_CompanionBag; eşya penceresinin Çanta sekmesi). "Malzemelerimi al" envanterindeki
--   basit malzemeleri sığdığı kadar çantaya koyar; evdeyken çantadakileri kaplara boşaltır.
-- Takipteyken sen bir iş yaparken (inşa, zanaat) yanına gelip eşlik eder.
-- Yanında zombi varken iş bırakılır. Görevler ve yük karakterin modData'sında (WP_GF) tutulur.
require "WP_Companion"
require "WP_CompanionBag"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF
-- Oyun saati (WP_Companion: GF.clock); o yoksa gerçek saat.
local function clockNow() return GF.clock and GF.clock() or getTimestampMs() end
local C = {}
GF.chores = C

local function trace(fmt, ...)
    if GF.trace then GF.trace("chores: " .. fmt, ...) end
end

local FORAGE_EVERY_HOURS = 1
local REST_MS = 15000
local TASK_REST_MS = 1500
local GO_TIMEOUT_MS = 40000
local CARRY_MAX = 20
-- Ateş (dakika yakıt): ev alanında kamp ateşi varsa hem "Kendin seç"te hem "Ateşle ilgilen" görevinde sönmüşse
-- yakılır, FIRE_KEEP altına düşünce FIRE_KEEP_FILL'e kadar beslenir; hiç sönmez.
local FIRE_KEEP_MINUTES, FIRE_KEEP_FILL = 240, 480
-- Ateşe yalnızca odun türleri atılır (giysi, kitap, kâğıt, inşaat için kalas yakmaz); ateşin içinden ya da
-- FIRE_WOOD_RADIUS karesi içinde yerden alınır.
local FIRE_WOOD_RADIUS = 2
local FIRE_WOOD = { Log = true, Firewood = true, TreeBranch = true, TreeBranch2 = true, LargeBranch = true,
    Twigs = true, WoodenStick = true, WoodenStick2 = true, UnusableWood = true, Pinecone = true, Charcoal = true,
    CharcoalCrafted = true }
-- Yakacak bulamazsa ev alanından toplar (ağırlık, tür); bir seferde 4-6 parça.
local FIRE_GATHER = { { 6, "Base.Twigs" }, { 6, "Base.TreeBranch2" }, { 4, "Base.LargeBranch" }, { 3, "Base.Pinecone" },
    { 1, "Base.Log" } }

local SKIP_TYPES = { ["WP.BowTurret"] = true, ["WP.LogSpikes"] = true }
local SKIP_CONTAINERS = { stove = true, microwave = true, campfire = true, barbecue = true, fireplace = true,
    woodstove = true, toaster = true, coffeemaker = true }

-- Toplayabileceği şeyler: ağırlık, tür. Sonradan toplama tecrübesi arttıkça daha çok bulur.
local FORAGE_TABLE = {
    { 10, "Base.Twigs" }, { 8, "Base.TreeBranch2" }, { 6, "Base.Stone2" }, { 4, "Base.Pinecone" },
    { 5, "Base.BerryBlack" }, { 5, "Base.BerryBlue" }, { 4, "Base.Dandelions" }, { 3, "Base.Plantain" },
    { 3, "Base.Nettles" }, { 2, "Base.WildGarlic2" }, { 3, "Base.Acorn" }, { 4, "Base.Worm" },
    -- Mantar: yalnızca zehirsiz olan (oyunun "Generic" mantarlarının bazıları dünyaya göre zehirli olur).
    { 5, "Base.MushroomsButton" },
    -- Ateş için: kalın dal, çakmaktaşı, nadiren kütük.
    { 4, "Base.LargeBranch" }, { 2, "Base.FlintNodule" }, { 1, "Base.Log" },
}

-- Zombi önceliği (zombisi bol oyunda da iş yapabilsin diye uzaklığa göre):
--   Emily'nin ya da gittiği yerin THREAT_NEAR karesi içinde zombi -> iş bırakılır (dövüş/kaçış devreye girer).
--   Bir zombinin AVOID_NEAR karesi içindeki işler seçilmez; ondan uzak ve içerideki işler sürer.
--   Daha uzaktakiler önemsenmez.
local THREAT_NEAR = 4
local AVOID_NEAR = 7

local function zombieNear(x, y, r)
    local npc = GF.npc
    if not npc then return false end
    for _, z in ipairs(GF.hostileZombies(npc, 30)) do
        if (z:getX() - x) ^ 2 + (z:getY() - y) ^ 2 <= r * r then return true end
    end
    return false
end

local job = nil
local restUntil = 0
-- Aşağıda tanımlanır; C.drop daha önce tanımlandığı için burada bildirilir (yoksa C.drop boş bir global çağırıyordu).
local dropJob

local function bark(kind, arg)
    if GF.npc and WP.GFBark then WP.GFBark(GF.npc, kind, arg) end
end

local function near(npc, x, y, r)
    return (npc:getX() - x) ^ 2 + (npc:getY() - y) ^ 2 <= r * r
end

-- Ulaşamadığı kareler 10 dakika denenmez.
local BAD_MS = 600000
local bad = {}
local function sqKey(sq)
    return sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()
end
local function isBad(sq)
    local t = bad[sqKey(sq)]
    return t and clockNow() < t
end

-- Ev alanı: ev bir binadaysa (ev, kendi yaptığın kulübe) binanın içi + binanın YARD kare çevresindeki açık
-- alan; açık alandaysa evin OPEN_RADIUS kare çevresi. Başka binaların içi hiçbir zaman alana girmez.
local YARD = 7
local OPEN_RADIUS = 12
local BUILDING_SCAN = 20
local area = nil

local function doorOn(sq)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then return o end
    end
    return nil
end

-- Kapının iki yanındaki kareler: kuzey kenarındaysa kendi karesi ve kuzeyi, batı kenarındaysa kendi karesi ve batısı.
local function doorSides(door)
    local sq = door:getSquare()
    if not sq then return nil, nil end
    if door:getNorth() then return sq, getCell():getGridSquare(sq:getX(), sq:getY() - 1, sq:getZ()) end
    return sq, getCell():getGridSquare(sq:getX() - 1, sq:getY(), sq:getZ())
end

-- Kendi yaptığın kulübe oyunda bina sayılmaz (getBuilding boş). Ev noktasından başlayıp duvar, kapı, pencere
-- ve çite çarpana kadar kare kare yayılınır; ENCLOSED_MAX kareyi geçmeden ve ENCLOSED_REACH kare uzaklaşmadan
-- kapanıyorsa bu alan ev binası sayılır. Kapılar bu sınırdaki kapılardır.
local ENCLOSED_MAX = 250
local ENCLOSED_REACH = 15
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function edgeBlocked(s, n)
    return s:isWallTo(n) or s:isDoorTo(n) or s:isWindowTo(n) or s:isBlockedTo(n)
end

local function enclosure(homeSq)
    local cell = getCell()
    local hx, hy, z = homeSq:getX(), homeSq:getY(), homeSq:getZ()
    local inside = { [sqKey(homeSq)] = true }
    local list = { homeSq }
    local doors, doorSeen = {}, {}
    local head = 1
    while list[head] do
        local s = list[head]
        head = head + 1
        for _, d in ipairs(DIRS) do
            local n = cell:getGridSquare(s:getX() + d[1], s:getY() + d[2], z)
            if not n then return nil end
            if not inside[sqKey(n)] then
                if edgeBlocked(s, n) then
                    if s:isDoorTo(n) then
                        local door = doorOn(s) or doorOn(n)
                        if door and not doorSeen[door] then
                            doorSeen[door] = true
                            table.insert(doors, door)
                        end
                    end
                else
                    if #list >= ENCLOSED_MAX or math.abs(n:getX() - hx) > ENCLOSED_REACH
                            or math.abs(n:getY() - hy) > ENCLOSED_REACH then
                        return nil
                    end
                    inside[sqKey(n)] = true
                    table.insert(list, n)
                end
            end
        end
    end
    return inside, list, doors
end

-- Duvarsız yapı (çatılı platform, sundurma) oyunda bina sayılıyor ama her yanından girilip çıkılıyor. Binanın bir
-- karesinden dışarıya duvarsız, kapısız, penceresiz bir geçiş varsa ev açık alan gibi ele alınır; yoksa Emily
-- içerideyken dışarıdaki cesetleri "kapalı kapının arkasında" sayıp hiç temizlemiyordu.
local function openBuilding(building, x1, x2, y1, y2, z)
    local cell = getCell()
    for x = x1, x2 do
        for y = y1, y2 do
            local s = cell:getGridSquare(x, y, z)
            if s and s:getBuilding() == building then
                for _, d in ipairs(DIRS) do
                    local n = cell:getGridSquare(x + d[1], y + d[2], z)
                    if n and n:getBuilding() ~= building and n:TreatAsSolidFloor() and not edgeBlocked(s, n) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function homeArea(state)
    local cell = getCell()
    local hx, hy, hz = math.floor(state.hx), math.floor(state.hy), math.floor(state.hz or 0)
    local key = hx .. "," .. hy .. "," .. hz
    local now = clockNow()
    if area and area.key == key and now < area.expires then return area end
    local homeSq = cell:getGridSquare(hx, hy, hz)
    local building = homeSq and homeSq:getBuilding()
    area = { key = key, expires = now + 60000, z = hz, building = building, enclosed = building ~= nil,
             x1 = hx - OPEN_RADIUS, x2 = hx + OPEN_RADIUS, y1 = hy - OPEN_RADIUS, y2 = hy + OPEN_RADIUS }
    if building then
        local x1, x2, y1, y2 = hx, hx, hy, hy
        for x = hx - BUILDING_SCAN, hx + BUILDING_SCAN do
            for y = hy - BUILDING_SCAN, hy + BUILDING_SCAN do
                local sq = cell:getGridSquare(x, y, hz)
                if sq and sq:getBuilding() == building then
                    x1, x2, y1, y2 = math.min(x1, x), math.max(x2, x), math.min(y1, y), math.max(y2, y)
                end
            end
        end
        area.x1, area.x2, area.y1, area.y2 = x1 - YARD, x2 + YARD, y1 - YARD, y2 + YARD
        if openBuilding(building, x1, x2, y1, y2, hz) then area.enclosed = false end
        -- Binanın dışarı açılan kapıları.
        area.doors = {}
        for x = area.x1, area.x2 do
            for y = area.y1, area.y2 do
                local sq = cell:getGridSquare(x, y, hz)
                local door = sq and doorOn(sq)
                if door then
                    local a, b = doorSides(door)
                    if a and b and (a:getBuilding() == building) ~= (b:getBuilding() == building) then
                        table.insert(area.doors, door)
                    end
                end
            end
        end
    elseif homeSq then
        local inside, list, doors = enclosure(homeSq)
        if inside then
            area.enclosed, area.inside, area.doors = true, inside, doors
            local x1, x2, y1, y2 = hx, hx, hy, hy
            for _, s in ipairs(list) do
                x1, x2, y1, y2 = math.min(x1, s:getX()), math.max(x2, s:getX()), math.min(y1, s:getY()), math.max(y2, s:getY())
            end
            area.x1, area.x2, area.y1, area.y2 = x1 - YARD, x2 + YARD, y1 - YARD, y2 + YARD
        end
    end
    trace("home area %s: %d..%d x %d..%d, %d doors",
        area.building and (area.enclosed and "building" or "open building") or (area.inside and "built enclosure" or "open"),
        area.x1, area.x2, area.y1, area.y2, area.doors and #area.doors or 0)
    return area
end

-- ---------------------------------------------------------------- kapılar
-- Emily zombi tabanlı olduğu için oyunun yol bulması kapalı kapıdan geçmez. Ev binasının içiyle dışı
-- arasında gidip gelirken: kapı açıksa geçer; kapalıysa sen evde değilken kapıyı açar, geçer, arkasından
-- kapatır. Sen evdeyken kapalı kapıyı açmaz, öbür taraftaki işleri yapmaz (yalnızca dışarıda kaldıysa eve dönmek için açar).
local function insideHome(a, sq)
    if a.building then return sq:getBuilding() == a.building end
    return a.inside ~= nil and a.inside[sqKey(sq)] == true
end
-- Şu an bir iş yapıyor mu (WP_Companion ziyaret için sorar).
function C.busy() return job ~= nil end
-- Elindeki işi bırakır (WP_Companion son çare olarak çağırır).
function C.drop()
    if job then dropJob() end
end
-- Testler için: şu anki işin adı ve kaldırmak üzere taşıdığı eşya.
function C.jobName() return job and job.name end
function C.carrying() return job and job.carrying end
-- Testler (WP_Tests) aynı ev alanı hesabını kullanır.
C.homeArea = homeArea
C.doorOn = doorOn
C.doorSides = doorSides
C.insideHome = insideHome

local function playerHome(a)
    local p = getPlayer()
    if not p or math.floor(p:getZ()) ~= a.z then return false end
    return p:getX() >= a.x1 and p:getX() < a.x2 + 1 and p:getY() >= a.y1 and p:getY() < a.y2 + 1
end

local function liveDoors(a)
    local list = {}
    for _, door in ipairs(a.doors or {}) do
        if door:getSquare() then table.insert(list, door) end
    end
    return list
end

-- İçerisiyle dışarısı arasında geçebilir mi (açık kapı var ya da kapıyı açabilir).
local function canCross(a)
    local doors = liveDoors(a)
    for _, door in ipairs(doors) do
        if door:IsOpen() then return true end
    end
    return #doors > 0 and not playerHome(a)
end

local function homeSquares(state, fn)
    local a = homeArea(state)
    local cell = getCell()
    local npcSq = GF.npc and GF.npc:getCurrentSquare()
    local npcIn = npcSq and insideHome(a, npcSq)
    local bothSides = not a.enclosed or not npcSq or canCross(a)
    -- Açık havadaki kareler zombinin AVOID_NEAR karesi içindeyse atlanır.
    local threats = {}
    if GF.npc then
        for _, z in ipairs(GF.hostileZombies(GF.npc, 40)) do
            if z:getX() >= a.x1 - AVOID_NEAR and z:getX() <= a.x2 + AVOID_NEAR + 1
                    and z:getY() >= a.y1 - AVOID_NEAR and z:getY() <= a.y2 + AVOID_NEAR + 1 then
                table.insert(threats, z)
            end
        end
    end
    local function threatened(sq)
        if #threats == 0 or not sq:isOutside() then return false end
        for _, z in ipairs(threats) do
            if (z:getX() - sq:getX() - 0.5) ^ 2 + (z:getY() - sq:getY() - 0.5) ^ 2 <= AVOID_NEAR * AVOID_NEAR then
                return true
            end
        end
        return false
    end
    for x = a.x1, a.x2 do
        for y = a.y1, a.y2 do
            local sq = cell:getGridSquare(x, y, a.z)
            if sq and not isBad(sq) then
                local b = sq:getBuilding()
                if (not b or b == a.building) and (bothSides or insideHome(a, sq) == npcIn)
                        and not threatened(sq) and fn(sq) then
                    return sq
                end
            end
        end
    end
    return nil
end

-- Koşula uyan karelerden Emily'ye en yakını.
local function nearestHomeSquare(state, npc, fn)
    local best, bestD
    homeSquares(state, function(sq)
        if fn(sq) then
            local d = (sq:getX() + 0.5 - npc:getX()) ^ 2 + (sq:getY() + 0.5 - npc:getY()) ^ 2
            if not bestD or d < bestD then best, bestD = sq, d end
        end
        return false
    end)
    return best
end

-- ---------------------------------------------------------------- kaplar

local function homeContainers(state)
    local list = {}
    homeSquares(state, function(sq)
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            local obj = objects:get(i)
            for c = 0, obj:getContainerCount() - 1 do
                local cont = obj:getContainerByIndex(c)
                if cont and not SKIP_CONTAINERS[cont:getType()] then table.insert(list, { obj = obj, cont = cont }) end
            end
        end
        return false
    end)
    return list
end

local function containerFor(state, item)
    for _, c in ipairs(homeContainers(state)) do
        if c.cont:hasRoomFor(nil, item) then return c end
    end
    return nil
end

local function stashSquare(state)
    return getCell():getGridSquare(math.floor(state.hx), math.floor(state.hy), math.floor(state.hz or 0))
end

-- Eşyayı en uygun kaba koyar; kap yoksa evin ortasına (o kare yüklü değilse Emily'nin durduğu yere) bırakır.
local function store(state, item)
    local c = containerFor(state, item)
    if c then
        c.cont:AddItem(item)
        return
    end
    local sq = stashSquare(state) or (GF.npc and GF.npc:getCurrentSquare())
    if sq then sq:AddWorldInventoryItem(item, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0) end
end

-- ---------------------------------------------------------------- iş adımları
-- Bir iş, sırayla çalışan adımlardan oluşur:
--   { go = function() return x, y, z end }  -> oraya yürür
--   { pose = "loot", ms = 3000, done = function() ... end } -> durur, animasyon yapar, sonra done
local returnFailAt, returnTries = nil, nil
local function startJob(name, steps, doneBark, doneArg)
    job = { name = name, steps = steps, i = 1, startedAt = nil, doneBark = doneBark, doneArg = doneArg }
end

-- Yerinden kıpırdamadan geçen süre.
local function stuckFor(npc, now)
    local x, y = npc:getX(), npc:getY()
    if not job.sx or (x - job.sx) ^ 2 + (y - job.sy) ^ 2 > 0.6 * 0.6 then
        job.sx, job.sy, job.since = x, y, now
        return 0
    end
    return now - job.since
end

-- İş yarıda kalırsa (zombi geldi, yol tıkalı, komut değişti) açtığı kapı kapatılır; elinde taşıdığı eşya
-- (toparlama) kaybolmaz: hâlâ evdeyse evdeki yerine (kaba ya da evin ortasına) konur, evden ayrıldıysa durduğu yere.
dropJob = function()
    local door = job and job.openDoor
    local carried = job and job.carrying
    job = nil
    if door and door:getSquare() and door:IsOpen() then door:ToggleDoorSilent() end
    if not carried then return end
    local state = GF.state(nil)
    if state and state.mode == "home" and state.hx then
        local ok, err = pcall(store, state, carried)
        if ok then
            trace("job dropped while carrying %s, put it away at home", tostring(carried:getFullType()))
            return
        end
        print("WP companion chore: could not put away " .. tostring(carried:getFullType()) .. ": " .. tostring(err))
    end
    local sq = GF.npc and GF.npc:getCurrentSquare()
    if not sq and state and state.hx then sq = stashSquare(state) end
    if sq then
        sq:AddWorldInventoryItem(carried, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0)
        trace("job dropped while carrying %s, put it down", tostring(carried:getFullType()))
    else
        print("WP companion chore: nowhere to put down " .. tostring(carried:getFullType()))
    end
end

local function finishJob(ok)
    if job and ok and job.doneBark then bark(job.doneBark, job.doneArg) end
    dropJob()
    -- Komutla verilen işte (temizle, topla) hemen sıradakine geçer; "Kendin seç"te biraz dinlenir.
    local state = GF.state(nil)
    restUntil = clockNow() + ((state and state.task and state.task ~= "auto") and TASK_REST_MS or REST_MS)
    if GF.npc then GF.move.setPose(GF.npc, "none", nil, clockNow()) end
end

local function squareCentre(sq)
    return function() return sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ() end
end
-- Hedef ev binasının öbür tarafındaysa yola kapı adımları eklenir. Geçemiyorsa false. Eve dönüşte (homeward)
-- sen evdeyken de kapıyı açar; dışarıda kalmasın.
-- Hedef ev binasının öbür tarafındaysa yola kapı adımları eklenir. Geçemiyorsa false.
local function planDoor(state, npc, x, y, z, homeward)
    local a = homeArea(state)
    if not a.enclosed then return true end
    local from = npc:getCurrentSquare()
    local to = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0))
    if not from or not to or from:getZ() ~= a.z or to:getZ() ~= a.z then return true end
    local fromIn = insideHome(a, from)
    if fromIn == insideHome(a, to) then return true end
    local doors = liveDoors(a)
    local best, bestD
    for _, door in ipairs(doors) do
        if door:IsOpen() then return true end
        local s = door:getSquare()
        local d = (s:getX() + 0.5 - npc:getX()) ^ 2 + (s:getY() + 0.5 - npc:getY()) ^ 2
        if not bestD or d < bestD then best, bestD = door, d end
    end
    if not best or (playerHome(a) and not homeward) then return false end
    local s1, s2 = doorSides(best)
    local near, far = s1, s2
    if insideHome(a, s1) ~= fromIn then near, far = s2, s1 end
    local face = { best:getSquare():getX() + 0.5, best:getSquare():getY() + 0.5 }
    local steps = {
        { go = squareCentre(near), r = 0.9, doorPlanned = true },
        { pose = "loot", ms = 700, face = face, done = function()
            if not best:IsOpen() then best:ToggleDoorSilent() end
            job.openDoor = best
        end },
        -- Kapıdan geçti sayılması için öbür taraftaki karede olmalı: yarıçap yetmiyordu, kapının dibinde
        -- (hâlâ dışarıda) "geçtim" deyip kapıyı kendi önünde kapatıyor, sonra yeniden deniyordu.
        { go = squareCentre(far), r = 0.6, on = far, doorPlanned = true },
        { pose = "loot", ms = 700, face = face, done = function()
            if best:IsOpen() then best:ToggleDoorSilent() end
            job.openDoor = nil
        end },
    }
    for k, s in ipairs(steps) do table.insert(job.steps, job.i + k - 1, s) end
    return true
end

local function runJob(npc, state, now)
    local step = job.steps[job.i]
    if not step then
        finishJob(true)
        return
    end
    job.startedAt = job.startedAt or now
    if step.go then
        local x, y, z = step.go()
        job.tx, job.ty = x, y
        if not x then
            job.i = job.i + 1
            job.startedAt = nil
            return
        end
        if not step.doorPlanned then
            step.doorPlanned = true
            if not planDoor(state, npc, x, y, z, step.homeward) then
                trace("%s: target %d,%d is past a closed door and you are home, skipped", job.name, x, y)
                dropJob()
                restUntil = now + 5000
                GF.move.stopMoving(npc)
            end
            return
        end
        if near(npc, x, y, step.r or 1.3) and (not step.on or npc:getCurrentSquare() == step.on) then
            GF.move.stopMoving(npc)
            job.i = job.i + 1
            job.startedAt = nil
            job.sx = nil
            return
        end
        -- Takıldı (çit, eşya): ilk seferde hedefe geçer; yine takılırsa o kare bir süre denenmez. Evin içiyle
        -- dışı arasında geçmez: camın önünde takılıp dışarı ışınlanıp kapıda kalıyordu.
        -- Korkuluğun öbür tarafı boşluk çıktıysa (WP_Companion Climb) oraya bu yoldan gidilemiyor: takılmış sayılır.
        local stuck = stuckFor(npc, now) > 6000 or (GF.climbBlockedAt ~= nil and GF.climbBlockedAt >= job.startedAt)
        if stuck and job.warped ~= job.i then
            local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0))
            local a = homeArea(state)
            local from = npc:getCurrentSquare()
            local crosses = a.enclosed and sq and from and insideHome(a, sq) ~= insideHome(a, from)
            if sq and sq:TreatAsSolidFloor() and not crosses then
                job.warped = job.i
                trace("%s: stuck 6 s on the way to %d,%d, warping there", job.name, x, y)
                job.sx = nil
                GF.move.placeAt(npc, sq)
                -- placeAt Emily'nin durumunu sıfırlar; iş sürdüğü için ev işi durumunda kalır (yoksa yol durumuna
                -- geçip işi yarıda bırakıyor, kapıyı açma adımına hiç gelmiyordu).
                if GF.brain then GF.brain.cur, GF.brain.data, GF.brain.done = "chore", {}, false end
                return
            end
        end
        if now - job.startedAt > GO_TIMEOUT_MS or stuck then
            local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0))
            if sq and not step.noBlacklist then bad[sqKey(sq)] = now + BAD_MS end
            trace("%s: could not reach %d,%d (%s), skipping that square for 10 min", job.name, x, y,
                stuck and "stuck again" or "timeout")
            if job.name == "return" then returnFailAt = now end
            dropJob()
            restUntil = now + 2000
            GF.move.stopMoving(npc)
            return
        end
        GF.move.setPose(npc, "none", nil, now)
        GF.move.setGait(npc, "walk")
        GF.move.pathTo(npc, x, y, z, now)
        return
    end
    if step.pose then
        if step.face then npc:faceLocationF(step.face[1], step.face[2]) end
        GF.move.setPose(npc, step.pose, nil, now)
        if now - job.startedAt >= (step.ms or 3000) then
            local ok, err = pcall(step.done)
            if not ok then print("WP companion chore: " .. tostring(err)) end
            GF.move.setPose(npc, "none", nil, now)
            job.i = job.i + 1
            job.startedAt = nil
        end
    end
end

-- ---------------------------------------------------------------- işler

local function at(sq)
    return function() return sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ() end
end

-- Ateşin kendi karesi yerine yanındaki boş kare: hedef ateşin üstü olunca Emily ateşe basıp tutuşuyordu.
local function beside(fsq)
    return function()
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }) do
            local s = getCell():getGridSquare(fsq:getX() + d[1], fsq:getY() + d[2], fsq:getZ())
            if s and s:TreatAsSolidFloor() and s:isFree(false) and not fsq:isBlockedTo(s) then
                return s:getX() + 0.5, s:getY() + 0.5, s:getZ()
            end
        end
        return fsq:getX() + 1.5, fsq:getY() + 0.5, fsq:getZ()
    end
end

local function jobClean(state)
    local npc = GF.npc
    if not npc then return false end
    local body
    local bodySq = nearestHomeSquare(state, npc, function(sq)
        local bodies = sq:getDeadBodys()
        return bodies and bodies:size() > 0
    end)
    local bloody = bodySq or nearestHomeSquare(state, npc, function(sq) return sq:haveBloodFloor() end)
    if not bloody then return false end
    if bodySq then body = bodySq:getDeadBodys():get(0) end
    if body then
        startJob("clean", {
            { go = at(bloody) },
            { pose = "loot", ms = 4000, done = function()
                if body:getSquare() then body:getSquare():removeCorpse(body, false) end
            end },
        }, "ChoreBody")
    else
        startJob("clean", {
            { go = at(bloody) },
            { pose = "scrub", ms = 5000, done = function()
                bloody:removeBlood(false, false)
                bloody:removeGrime()
            end },
        }, "ChoreClean")
    end
    return true
end

-- Tek oyunculuda sunucu nesneleri (SCampfireSystem) kullanılır: yakıtı hep günceldir. İstemci kopyası
-- (CCampfireSystem) yeni kurulan ya da yeni yakılan ateşi bir süre görmüyordu; Emily ateşi hiç bulamıyordu.
local function campfireSystem()
    if not isClient() and SCampfireSystem and SCampfireSystem.instance then return SCampfireSystem.instance end
    return CCampfireSystem and CCampfireSystem.instance
end

-- Ev alanındaki kamp ateşi; yanan varsa o, yoksa sönük olan.
local function homeFire(state)
    local sys = campfireSystem()
    if not sys then return nil end
    local lit, any
    homeSquares(state, function(sq)
        local f = sys:getLuaObjectOnSquare(sq)
        if f then
            any = any or f
            if f.isLit then
                lit = f
                return true
            end
        end
        return false
    end)
    return lit or any
end

local function litFire(state)
    local f = homeFire(state)
    return f and f.isLit and f or nil
end

local function isWood(item)
    return item ~= nil and FIRE_WOOD[item:getType()] == true and not item:IsDrainable()
end

-- Yakacak odun yalnızca ateşin kendisinden: kamp ateşinin kabına konanlar, sonra ateşin FIRE_WOOD_RADIUS
-- karesi içinde yerde duranlar (yakından uzağa). Evdeki kaplardan, uzaktaki eşyalarından almaz.
-- need dakikaya yetecek kadarı, hepsi tek yerden (bir seferde taşınır).
local function findWood(fire, need)
    local function fromList(items)
        local picked, total = {}, 0
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if isWood(it) then
                table.insert(picked, it)
                total = total + ISCampingMenu.getFuelDurationForItem(it)
                if total >= need then break end
            end
        end
        return picked
    end
    local fsq = fire:getSquare()
    local fc = fire.getContainer and fire:getContainer()
    if fc then
        local picked = fromList(fc:getItems())
        if #picked > 0 then return { items = picked, cont = fc, sq = fsq } end
    end
    for r = 0, FIRE_WOOD_RADIUS do
        for dx = -r, r do
            for dy = -r, r do
                local sq = math.max(math.abs(dx), math.abs(dy)) == r
                    and getCell():getGridSquare(fsq:getX() + dx, fsq:getY() + dy, fsq:getZ())
                if sq then
                    local objs = sq:getWorldObjects()
                    local list, total = {}, 0
                    for i = 0, objs:size() - 1 do
                        local o = objs:get(i)
                        local it = o:getItem()
                        if isWood(it) and total < need then
                            table.insert(list, o)
                            total = total + ISCampingMenu.getFuelDurationForItem(it)
                        end
                    end
                    if #list > 0 then return { worldObjs = list, sq = sq } end
                end
            end
        end
    end
    return nil
end

-- Odunları yerinden alır; kaç dakikalık yakıt olduğunu döner.
local function takeWood(src)
    local minutes = 0
    if src.cont then
        for _, it in ipairs(src.items) do
            if src.cont:contains(it) then
                minutes = minutes + ISCampingMenu.getFuelDurationForItem(it)
                src.cont:Remove(it)
            end
        end
        return minutes
    end
    for _, o in ipairs(src.worldObjs) do
        local sq = o:getSquare()
        if sq then
            minutes = minutes + ISCampingMenu.getFuelDurationForItem(o:getItem())
            sq:transmitRemoveItemFromSquare(o)
            o:removeFromWorld()
            o:removeFromSquare()
        end
    end
    return minutes
end

-- Ateşe yakıt atar; light ise sönükse yakar. Emily'nin kendi çakmağı var: sıfırdan yakmak için kamp ateşi ve
-- odun yeter, kibrit / çakmak aranmaz.
local function feedFire(fsq, minutes, light)
    local s = SCampfireSystem.instance:getLuaObjectAt(fsq:getX(), fsq:getY(), fsq:getZ())
    if not s then return end
    if minutes > 0 then s:addFuel(minutes) end
    if light and not s.isLit and (s.fuelAmt or 0) > 0 then s:lightFire() end
end

local function pickWeighted(tbl)
    local total = 0
    for _, e in ipairs(tbl) do total = total + e[1] end
    local r = ZombRand(total)
    for _, e in ipairs(tbl) do
        if r < e[1] then return e[2] end
        r = r - e[1]
    end
    return tbl[1][2]
end

-- Ev alanında açık havadaki boş karelerden rastgele biri (toplama yeri). Binaya ait ama çatısız kareler
-- (veranda, iç avlu) sayılmaz: içeriden yolu çoğu zaman camdan geçer.
local function outdoorSpot(state)
    local spots = {}
    homeSquares(state, function(sq)
        if sq:isOutside() and sq:getBuilding() == nil and sq:isFree(false) and not near(sq, state.hx, state.hy, 3) then
            table.insert(spots, sq)
        end
        return false
    end)
    if #spots == 0 then return nil end
    return spots[ZombRand(#spots) + 1]
end

-- Ateş: "Kendin seç"te de görevdeki gibi yakılır ve yanık tutulur (forced = "Ateşle ilgilen" görevi; yalnız
-- görevde yapamayınca nedenini söyler). Yapamazsa nedenini C.fireWhy'a yazar (pickJob Emily'ye söyletir).
local function jobFire(state, forced)
    C.fireWhy = nil
    if isClient() or not SCampfireSystem or not SCampfireSystem.instance or not ISCampingMenu then return false end
    local fire = homeFire(state)
    if not fire then
        C.fireWhy = "FireNoFire"
        return false
    end
    local fuel = fire.fuelAmt or 0
    local low, fill = FIRE_KEEP_MINUTES, FIRE_KEEP_FILL
    local fsq = fire:getSquare()
    local face = { fsq:getX() + 0.5, fsq:getY() + 0.5 }
    local doneBark = fire.isLit and "ChoreFire" or "FireLit"
    if fuel >= low then
        if fire.isLit then
            C.fireWhy = "FireFull"
            return false
        end
        startJob("fire", {
            { go = beside(fsq), r = 0.8 },
            { pose = "loot", ms = 2500, face = face, done = function() feedFire(fsq, 0, true) end },
        }, "FireLit")
        return true
    end
    local src = findWood(fire, fill - fuel)
    if src then
        startJob("fire", {
            { go = src.sq == fsq and beside(fsq) or at(src.sq), r = 1.6 },
            { pose = "loot", ms = 1500, done = function() job.wood = takeWood(src) end },
            { go = beside(fsq), r = 0.8 },
            { pose = "loot", ms = 2500, face = face, done = function() feedFire(fsq, job.wood or 0, true) end },
        }, doneBark)
        return true
    end
    local spot = outdoorSpot(state)
    if not spot then
        C.fireWhy = "FireNoWood"
        return false
    end
    local found = {}
    bark("FireGather")
    startJob("firewood", {
        { go = at(spot) },
        { pose = "forage", ms = 9000, done = function()
            for _ = 1, 4 + ZombRand(3) do table.insert(found, pickWeighted(FIRE_GATHER)) end
        end },
        { go = beside(fsq), r = 0.8, homeward = true },
        { pose = "loot", ms = 2500, face = face, done = function()
            local minutes = 0
            for _, t in ipairs(found) do
                local item = instanceItem(t)
                if item then minutes = minutes + ISCampingMenu.getFuelDurationForItem(item) end
            end
            feedFire(fsq, minutes, true)
        end },
    }, doneBark)
    return true
end

local function rawFood(state)
    for _, c in ipairs(homeContainers(state)) do
        local items = c.cont:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if instanceof(it, "Food") and it:isCookable() and not it:isCooked() and not it:isBurnt()
                    and not it:isFrozen() and not it:isRotten() then
                return it, c
            end
        end
    end
    return nil
end

local function jobCook(state)
    local fire = litFire(state)
    if not fire then return false end
    local food, from = rawFood(state)
    if not food then return false end
    local fsq = fire:getSquare()
    local name = food:getDisplayName()
    startJob("cook", {
        { go = at(from.obj:getSquare()), r = 1.6 },
        { pose = "loot", ms = 1500, done = function() end },
        { go = beside(fsq), r = 0.8 },
        { pose = "cook", ms = 8000, face = { fsq:getX() + 0.5, fsq:getY() + 0.5 }, done = function()
            if from.cont:contains(food) then
                food:setCooked(true)
                food:setHeat(2.0)
            end
        end },
    }, "ChoreCook", name)
    return true
end

local function carryCount(state)
    return GF.bag.count(state)
end
C.carryCount = carryCount

local function jobUnload(state)
    if carryCount(state) == 0 then return false end
    local sq = stashSquare(state)
    if not sq then return false end
    startJob("unload", {
        { go = at(sq), r = 2.5 },
        { pose = "loot", ms = 3000, done = function()
            for _, item in ipairs(GF.bag.drain(state)) do store(state, item) end
        end },
    }, "ChoreUnload")
    return true
end

-- Çöp: senin "istenmeyen" (unwanted) işaretlediğin eşya türleri (envanterde sağ tık > istenmeyen olarak işaretle)
-- ve bozuk (dayanıklılığı sıfıra inmiş) eşyalar, bir de kırılan aletten kalanlar: kırık dal / sopa / sap
-- (Branch_Broken gibi "_Broken" türler) ve kıymıklar (Splinters). Toplamada bunları getirmez, toparlamada (tidy) ev
-- alanında yerde ya da kaplarda görürse atar. Dayanıklılığı olmayan eşya (en fazla 0) bozuk sayılmaz; kırılan
-- aletin sağlam kalan başı (taş, keskin taş) atılmaz.
local function isJunk(item)
    local player = getPlayer()
    if not item or not player then return false end
    local ok, yes = pcall(function()
        local t = item:getFullType()
        if string.find(t, "_Broken", 1, true) or t == "Base.Splinters" then return true end
        return item:isUnwanted(player) or (item:getConditionMax() > 0 and item:isBroken())
    end)
    return ok and yes == true
end

local function pickForage(state)
    for _ = 1, 6 do
        local t = pickWeighted(FORAGE_TABLE)
        if not isJunk(instanceItem(t)) then return t end
    end
    return nil
end

local function jobForage(state, forced)
    local hours = getGameTime():getWorldAgeHours()
    if not forced and state.lastForage and hours - state.lastForage < FORAGE_EVERY_HOURS then return false end
    -- Ev alanında açık havada bir yer (kulübede bahçe, açık alanda çevre).
    local spot = outdoorSpot(state)
    if not spot then return false end
    state.lastForage = hours
    local found = {}
    local home = stashSquare(state)
    startJob("forage", {
        { go = at(spot) },
        { pose = "forage", ms = 9000, done = function()
            -- Toplama tecrübesi: her turda biraz artar, daha çok şey bulur (en fazla 4).
            state.forageXp = (state.forageXp or 0) + 1
            local count = math.min(4, 1 + ZombRand(2) + math.floor(state.forageXp / 10))
            for _ = 1, count do
                local t = pickForage(state)
                if t then table.insert(found, t) end
            end
        end },
        { go = home and at(home) or function() return nil end, r = 2.5, homeward = true },
        { pose = "loot", ms = 2500, done = function()
            for _, t in ipairs(found) do
                local item = instanceItem(t)
                if item then store(state, item) end
            end
        end },
    }, "ChoreForage")
    return true
end

-- Çöp atma açıkken (keepJunk yok) çöp burada sayılmaz: önce atılır (jobTidy). Kapalıyken öbür eşyalar gibi kaldırılır.
local function looseItem(state)
    local stash = stashSquare(state)
    local throwing = not state.keepJunk
    local foundObj
    local sq = homeSquares(state, function(s)
        if s == stash then return false end
        local objs = s:getWorldObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local it = o:getItem()
            if it and not SKIP_TYPES[it:getFullType()] and not instanceof(it, "Moveable") and it:getActualWeight() < 15
                    and not (throwing and isJunk(it)) then
                foundObj = o
                return true
            end
        end
        return false
    end)
    return foundObj, sq
end

-- Ev alanında istenmeyen ve bozuk eşyalar: önce yerdekiler (bir karedekilerin hepsi), sonra kaplardakiler (bir kaptakilerin hepsi).
local function junkSpot(state)
    local found
    homeSquares(state, function(s)
        local objs = s:getWorldObjects()
        local list = {}
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if isJunk(o:getItem()) then table.insert(list, o) end
        end
        if #list > 0 then
            found = { sq = s, worldObjs = list }
            return true
        end
        return false
    end)
    if found then return found end
    for _, c in ipairs(homeContainers(state)) do
        local items = c.cont:getItems()
        local list = {}
        for i = 0, items:size() - 1 do
            if isJunk(items:get(i)) then table.insert(list, items:get(i)) end
        end
        if #list > 0 then return { sq = c.obj:getSquare(), cont = c.cont, items = list } end
    end
    return nil
end

local function throwOut(src)
    if src.cont then
        for _, it in ipairs(src.items) do
            if src.cont:contains(it) then src.cont:Remove(it) end
        end
        return
    end
    for _, o in ipairs(src.worldObjs) do
        local sq = o:getSquare()
        if sq then
            sq:transmitRemoveItemFromSquare(o)
            o:removeFromWorld()
            o:removeFromSquare()
        end
    end
end

-- forced: "Ortalığı topla" görevi. Ev kuralları: keepJunk varsa hiçbir şey atılmaz; leaveItems varsa ortadaki
-- eşyalar yalnızca bu görevde kaldırılır ("Kendin seç"te dokunulmaz).
local function jobTidy(state, forced)
    -- Önce istenmeyen ve bozuk eşyaları atar, sonra ortada kalan eşyaları kaplara kaldırır.
    local junk = not state.keepJunk and junkSpot(state)
    if junk then
        trace("tidy: throwing out %d unwanted / broken item(s)", #(junk.items or junk.worldObjs))
        startJob("tidy", {
            { go = at(junk.sq), r = 1.6 },
            { pose = "loot", ms = 1500, done = function()
                -- O arada menüden "atma" dendiyse atmaz.
                if not state.keepJunk then throwOut(junk) end
            end },
        }, nil)
        return true
    end
    if state.leaveItems and not forced then return false end
    local obj, sq = looseItem(state)
    if not obj then return false end
    local item
    startJob("tidy", {
        { go = at(sq) },
        { pose = "loot", ms = 1500, done = function()
            if not obj:getSquare() then return end
            -- O arada kural değiştiyse (menüden "kaldırma" dendi) eşyaya dokunmaz.
            if state.leaveItems and state.task ~= "tidy" then return end
            item = obj:getItem()
            sq:transmitRemoveItemFromSquare(obj)
            obj:removeFromWorld()
            obj:removeFromSquare()
            item:setWorldItem(nil)
            -- İş yarıda kalırsa dropJob eşyayı yere bırakır.
            job.carrying = item
        end },
        { go = function()
            if not item then return nil end
            local c = containerFor(state, item)
            local target = c and c.obj:getSquare() or stashSquare(state)
            if not target then return nil end
            return target:getX() + 0.5, target:getY() + 0.5, target:getZ()
        end, r = 1.6 },
        { pose = "loot", ms = 1200, done = function()
            -- Önce kaldırılır, sonra "taşıyor" işareti silinir: kaldırma hata verirse dropJob eşyayı yine bırakır.
            if item then
                store(state, item)
                job.carrying = nil
            end
        end },
    }, nil)
    return true
end

-- "Kendin seç": önce temizlik, ateş, yemek, yük, toparlama (istenmeyen / bozuk eşyaları atar, ortadakileri
-- kaldırır); iş yoksa saatte bir ev alanında toplama.
local AUTO = { jobClean, jobFire, jobCook, jobUnload, jobTidy, jobForage }
local BY_TASK = { clean = jobClean, fire = jobFire, cook = jobCook, forage = jobForage, tidy = jobTidy }

-- Kayıt açıkken iş bulunamazsa (en fazla 30 sn'de bir): ev alanındaki cesetler ve kanlı kareler neden seçilmedi.
local explainedAt = nil
local function explainIdle(state)
    if not (GF.tracing and GF.tracing()) then return end
    if explainedAt and clockNow() - explainedAt < 30000 then return end
    explainedAt = clockNow()
    local a = homeArea(state)
    local cell = getCell()
    local npcSq = GF.npc and GF.npc:getCurrentSquare()
    local npcIn = npcSq and insideHome(a, npcSq)
    local cross = not a.enclosed or canCross(a)
    local counts = { ok = 0, bad = 0, otherBuilding = 0, otherSide = 0, zombie = 0 }
    local zombies = GF.npc and GF.hostileZombies(GF.npc, 40) or {}
    for x = a.x1, a.x2 do
        for y = a.y1, a.y2 do
            local sq = cell:getGridSquare(x, y, a.z)
            local bodies = sq and sq:getDeadBodys()
            if sq and ((bodies and bodies:size() > 0) or sq:haveBloodFloor()) then
                local b = sq:getBuilding()
                local why = "ok"
                if isBad(sq) then why = "bad"
                elseif b and b ~= a.building then why = "otherBuilding"
                elseif not cross and insideHome(a, sq) ~= npcIn then why = "otherSide"
                elseif sq:isOutside() then
                    for _, z in ipairs(zombies) do
                        if (z:getX() - x - 0.5) ^ 2 + (z:getY() - y - 0.5) ^ 2 <= AVOID_NEAR * AVOID_NEAR then why = "zombie" end
                    end
                end
                counts[why] = counts[why] + 1
            end
        end
    end
    trace("idle (task %s): area %d..%d x %d..%d %s, %d doors, you %s; dirty squares ok=%d unreachable=%d other building=%d"
        .. " behind closed door=%d near zombie=%d; zombies within 40: %d", tostring(state.task), a.x1, a.x2, a.y1, a.y2,
        a.building and (a.enclosed and "(building)" or "(open building)") or (a.inside and "(built enclosure)" or "(open)"), #liveDoors(a), playerHome(a) and "home" or "away", counts.ok, counts.bad,
        counts.otherBuilding, counts.otherSide, counts.zombie, #zombies)
end

local function pickJob(state)
    local task = state.task or "auto"
    if task == "rest" then return false end
    if task == "auto" then
        for _, fn in ipairs(AUTO) do
            if fn(state, false) then
                trace("auto picked %s", job.name)
                return true
            end
        end
        explainIdle(state)
        return false
    end
    local fn = BY_TASK[task]
    if fn and (fn(state, true) or jobUnload(state)) then
        trace("picked %s", job.name)
        return true
    end
    explainIdle(state)
    if not state.taskIdleSaid then
        state.taskIdleSaid = true
        -- Ateş görevinde ne eksik olduğunu söyler (ateş yok, ateş dolu, yakacak yok); yoksa genel cümle.
        bark(task == "fire" and C.fireWhy or "ChoreNothing")
    end
    return false
end

-- ---------------------------------------------------------------- işte yardım (takipte)

local function playerWorking(player)
    local q = ISTimedActionQueue.getTimedActionQueue(player)
    local a = q and q.queue and q.queue[1]
    if not a or not a.Type then return false end
    return a.Type ~= "ISWalkToTimedAction" and a.Type ~= "ISPathFindAction" and a.Type ~= "ISEatFoodAction"
        and a.Type ~= "ISReadABook"
end
C.playerWorking = playerWorking

local helping = false
-- Yalnız elle yapılan işlerde (inşa, söküm, craft, araba, bahçe...) yanına gelip yardım eder ve işe göre konuşur
-- (WP_CompanionHeart: GF.workKind / GF.workBark). Eşya taşıma, perde, giyinme gibi işlerde yardıma gelmez.
local function helpWork(player, npc, now)
    local kind = GF.workKind and GF.workKind(player)
    if GF.workKind and not kind then
        if helping then
            helping = false
            GF.move.setPose(npc, "none", nil, now)
        end
        return false
    end
    if not playerWorking(player) or player:DistToSquared(npc) > 25 then
        if helping then
            helping = false
            GF.move.setPose(npc, "none", nil, now)
        end
        return false
    end
    if player:DistToSquared(npc) > 2.2 * 2.2 then
        GF.move.setPose(npc, "none", nil, now)
        GF.move.setGait(npc, "walk")
        GF.move.pathTo(npc, player:getX() + 1, player:getY(), player:getZ(), now)
        return true
    end
    if npc:isMoving() then GF.move.stopMoving(npc) end
    npc:faceThisObject(player)
    GF.move.setPose(npc, "craft", nil, now)
    if not helping then
        helping = true
        if GF.workBark then GF.workBark(npc, kind) else bark("HelpWork") end
    end
    return true
end

-- WP_Companion her güncellemede çağırır; true dönerse hareketi bu dosya yönetiyor demektir.
-- Evin dışında kaldıysa kapıya gider, kapalıysa açar, girer, arkasından kapatır (sen evdeyken de).
-- Bu dönüş az önce başarısız olduysa (kapıya da ulaşamadı) 30 sn denemez; o arada takılırsa eve ışınlanır.
function C.returnHome(npc, state, now)
    if job or state.mode ~= "home" or not state.hx then return false end
    if returnFailAt and now - returnFailAt < 30000 then return false end
    local home = stashSquare(state)
    local a = homeArea(state)
    local sq = npc:getCurrentSquare()
    if home and sq and a.enclosed and insideHome(a, home) ~= insideHome(a, sq) and #liveDoors(a) > 0 then
        -- Dönüş bittiği hâlde hâlâ dışarıdaysa (kapıdan geçemedi) üçüncü denemeden sonra vazgeçer; Emily takılınca
        -- eve ışınlanır. Kapının önünde eğilip kalkarak dönüp durmaz.
        returnTries = returnTries or {}
        while returnTries[1] and now - returnTries[1] > 60000 do table.remove(returnTries, 1) end
        if #returnTries >= 3 then
            trace("could not get back in through the door 3 times, giving up on the door")
            returnTries, returnFailAt = {}, now
            return false
        end
        table.insert(returnTries, now)
        trace("outside the home building, going back in")
        startJob("return", { { go = squareCentre(home), r = 2.5, noBlacklist = true, homeward = true } })
        runJob(npc, state, now)
        return true
    end
    return false
end

function C.update(player, npc, state, now)
    local threat = #GF.hostileZombies(npc, THREAT_NEAR) > 0 or (job and job.tx and zombieNear(job.tx, job.ty, THREAT_NEAR))
    if job and (threat or state.mode ~= "home" or not state.hx) then
        trace("drop job %s (%s)", job.name, threat and "zombie near" or "mode " .. tostring(state.mode))
        dropJob()
        GF.move.setPose(npc, "none", nil, now)
    end
    if #GF.hostileZombies(npc, THREAT_NEAR) > 0 then return false end
    if state.mode == "follow" then return helpWork(player, npc, now) end
    if state.mode ~= "home" or not state.hx then return false end
    if job then
        runJob(npc, state, now)
        return true
    end
    -- İş bitince evin öbür tarafında kaldıysa (bahçede) kapıdan eve döner.
    if C.returnHome(npc, state, now) then return true end
    if now < restUntil then return false end
    restUntil = now + 5000
    if pickJob(state) then
        runJob(npc, state, now)
        return true
    end
    return false
end

-- Durum makinesi Emily bir uğraştayken (oturma, kitap...) sorar: yapılacak iş var mı? Varsa iş hazırlanır
-- (henüz yürümez); Emily eldeki uğraşı bırakıp (ör. koltuktan kalkıp) işe geçer.
function C.peek(player, npc, state, now)
    if job then return true end
    if state.mode ~= "home" or not state.hx or now < restUntil then return false end
    if #GF.hostileZombies(npc, THREAT_NEAR) > 0 then return false end
    restUntil = now + 5000
    return pickJob(state)
end

function C.setTask(player, task)
    local state = GF.state(player)
    if not state then return end
    state.task = task
    state.taskIdleSaid = nil
    dropJob()
    restUntil = 0
    if GF.brainInterrupt then GF.brainInterrupt() end
    bark("Task_" .. task)
end

-- Ev kuralları (menü: Ev kuralları). Açık = true, kapalı = nil (eski kayıtlar ve varsayılan: kapalı).
-- Değişince Emily ne yapacağını söyler. Süren işi kesmez: sıradaki adımda kurala bakılır (jobTidy).
local RULE_BARKS = {
    leaveItems = { on = "RuleTidyOff", off = "RuleTidyOn" },
    keepJunk = { on = "RuleJunkOff", off = "RuleJunkOn" },
}
function C.toggleRule(player, key)
    local state = GF.state(player)
    local barks = RULE_BARKS[key]
    if not state or not barks then return end
    state[key] = not state[key] or nil
    trace("rule %s %s", key, state[key] and "on" or "off")
    bark(state[key] and barks.on or barks.off)
end

-- ---------------------------------------------------------------- yük

-- Kalas (Plank) ve taş (Stone2) oyunda "silah" türünde; malzeme sayılırlar, silah diye dışarıda kalmazlar.
local MATERIAL_WEAPONS = { ["Base.Stone2"] = true }
local function realWeapon(item)
    if not item:IsWeapon() then return false end
    return item:getDisplayCategory() ~= "MaterialWeapon" and not MATERIAL_WEAPONS[item:getFullType()]
end

local function carriable(player, item)
    return not (item:IsFood() or realWeapon(item) or item:IsClothing() or item:IsDrainable()
        or item:IsInventoryContainer() or item:IsLiterature() or item:isFavorite() or player:isEquipped(item)
        or instanceof(item, "Key") or instanceof(item, "Moveable") or instanceof(item, "Radio")
        or item:getFluidContainer() ~= nil)
end

function C.carriableItems(player)
    local list = {}
    local items = player:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if carriable(player, it) then table.insert(list, it) end
    end
    return list
end

-- Basit malzemeleri en ağırdan başlayarak çantaya sığdığı kadar koyar.
function C.takeLoad(player)
    local state = GF.state(player)
    if not state then return end
    local list = C.carriableItems(player)
    table.sort(list, function(a, b) return a:getActualWeight() > b:getActualWeight() end)
    local took = 0
    for _, it in ipairs(list) do
        if GF.bag.put(player, it) then took = took + 1 end
    end
    local full = GF.bag.weight(state) >= CARRY_MAX - 1
    bark(took > 0 and (full and "CarryFull" or "Carry") or "CarryFull")
end

function C.giveLoad(player)
    local state = GF.state(player)
    if not state or GF.bag.count(state) == 0 then return end
    GF.bag.takeAll(player)
    bark("CarryReturn")
end
