-- Birlikte: sarılma, öpüşme, danslar, yan yana oturma, kucak, omuz masajı, yatakta sarılma, tokalaşmalar, taş kağıt
-- makas... Emily'nin menüsünde "Interact".
-- Animasyonlar BostonTee'nin PZ Relationship modundan, izniyle (https://steamcommunity.com/sharedfiles/filedetails/?id=3820590495).
-- Klipler kendi adlarımızla (Bob_WPGF_*): iki mod birlikte kurulursa birbirinin dosyasını ezmesin.
-- Oyuncu tarafı oyunun emote katmanında oynar (AnimSets/player/emote/WPGF_*), Emily tarafı kendi duruş
-- düğümünde (AnimSets/zombie/idle/WP_CompPG_*, WPPose "pg_<klip>").
--
-- Yerleşim PZ Relationship'teki gibi (PG_Shared.KINDS, PG_Client):
--   yüz yüze (pair yok): aralarında gap kare (sarılma, öpüşme, tokalaşma, taş kağıt makas). Sen yerinde kalırsın.
--   pair: ikisi aynı noktada (C) durur; aradaki mesafe animasyonun içinde. ends = bitişte ikisinin gövdesinin
--     C'ye göre yeri (kendi baktığı yöne göre ileri, sağ). C, senin gövden yerinde kalacak şekilde seçilir.
--     "mid": Emily'ye doğru (dans, masaj), "side": senin baktığın yöne (yan yana oturma, kucak),
--     "bed": yatağın yanında, yatağın yönüne. Oturma ve kucakta 3 kare yakında koltuk varsa koltukta.
--   Danslarda dönüş animasyonun içinde (oyunun yönü değişmez); bitince ikisi döndükleri yerde bırakılır.
-- Akış: Emily yanına yürür (koltuk / yatakta ikiniz de) -> elindekiler bırakılır -> yerine kayar -> animasyon.
-- Tek seferlikler süresi dolunca biter; döngülüler sen yürüyünce ya da menüden "Stop" deyince.
-- Yakına zombi gelince, arabaya binince ya da Emily sıfırlanınca hemen biter; her şey eski haline döner.
-- Her birinde Emily konuşur: duruma göre (dövüş sonrası, yaralı, soğuk, yağmur, gece, ev, ateş başı...) ve döngülülerde
-- ara ara karşılıklı sohbet (WP.GFTalk, konu Tog*).
require "WP_Companion"
require "WP_CompanionLook"
require "WP_CompanionTalk"
require "WP_CompanionTogetherTalk"
require "GF_SpeechText"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF
local T = {}
GF.together = T

-- clips[1] = başlatan (lead), clips[2] = karşısındaki. who: oyuncunun rolü (gender: erkek olan başlatır,
-- aynı cinsiyetse sen; you: sen başlatırsın; her: o başlatır).
local DANCE1 = { { -0.132, -0.039 }, { -0.132, -0.039 } }
local DANCE2 = { { -0.089, 0.059 }, { 0.089, 0.0 } }
T.KINDS = {
    hug    = { group = "love", gap = 0.132, ms = 3700, clips = { "HugLow1", "HugHigh1" }, who = "gender", reply = true,
               bonus = { UNHAPPINESS = 10, PANIC = 15, STRESS = 0.05 } },
    kiss   = { group = "love", gap = 0.303, ms = 4800, clips = { "KissL", "KissF" }, who = "gender", reply = true,
               bonus = { UNHAPPINESS = 12, PANIC = 10, STRESS = 0.05 } },
    shake  = { group = "greet", gap = 0.368, ms = 3000, clips = { "Shake2", "Shake2" }, bonus = { BOREDOM = 5, UNHAPPINESS = 3 } },
    bump   = { group = "greet", gap = 0.474, ms = 2500, clips = { "Bump2", "Bump2" }, bonus = { BOREDOM = 8, UNHAPPINESS = 3 } },
    secret = { group = "greet", gap = 0.447, ms = 4000, clips = { "Secret", "Secret" }, bonus = { BOREDOM = 10, UNHAPPINESS = 4 } },
    rps    = { group = "game", gap = 0.79, ms = 4000, rps = true, bonus = { BOREDOM = 8 } },
    -- Danslar: dans 1 yüz yüze (başlatan elleri belde), dans 2 aynı yöne (başlatan arkada, kollar belde),
    -- dans 3 dans 1 gibi + karşıdaki elinin altında döner, freestyle rastgele figürler.
    dance  = { group = "dance", pair = "mid", clips = { "DanceLead", "DanceFollow" }, who = "gender", turns = true,
               speed = 1.26, loopMs = 6349, ends = DANCE1, chat = "TogDance" },
    dance2 = { group = "dance", pair = "mid", same = true, clips = { "Dance2Lead", "Dance2Follow" }, who = "gender", turns = true,
               speed = 1.26, loopMs = 6349, ends = DANCE2, chat = "TogDance" },
    dance3 = { group = "dance", pair = "mid", clips = { "Dance3Lead", "Dance3Follow" }, who = "gender", turns = true,
               speed = 1.916, loopMs = 4175, spin = { 2.04, 5.56 }, ends = DANCE1, chat = "TogDance" },
    free   = { group = "dance", pair = "mid", free = true, who = "gender", speed = 1.89, loopMs = 4233,
               ends = DANCE1, endsB = DANCE2, chat = "TogDance" },
    -- Rahatlama: yan yana oturma (Emily sağında, kolun omzunda), kucak (başlatan oturur, öteki başını onun kucağına koyar),
    -- omuz masajı (başlatan arkada, masaj yapar), yatakta sarılma.
    sit    = { group = "relax", pair = "side", same = true, clips = { "SitL", "SitF" }, who = "you",
               ends = { { 0, -0.178 }, { 0, 0.178 } }, couch = { "SitCL", "SitCF" }, endsCouch = { { 0, -0.178 }, { 0, 0.178 } },
               beat = { UNHAPPINESS = 1, BOREDOM = 1.5 }, chat = "TogRelax" },
    lapYou = { group = "relax", pair = "side", same = true, clips = { "LapL", "LapF" }, who = "her",
               ends = { { 0, -0.329 }, { 0.13, 0.18 } }, couch = { "LapCL", "LapCF" }, endsCouch = { { 0, -0.263 }, { 0.138, 0.338 } },
               beat = { UNHAPPINESS = 1.5, STRESS = 0.01, BOREDOM = 1 }, rest = true, chat = "TogLapYou" },
    lapHer = { group = "relax", pair = "side", same = true, clips = { "LapL", "LapF" }, who = "you",
               ends = { { 0, -0.329 }, { 0.13, 0.18 } }, couch = { "LapCL", "LapCF" }, endsCouch = { { 0, -0.263 }, { 0.138, 0.338 } },
               beat = { UNHAPPINESS = 1.5, STRESS = 0.01, BOREDOM = 1 }, chat = "TogLapHer" },
    massageHer = { group = "relax", pair = "mid", same = true, clips = { "MassageL", "MassageF" }, who = "you",
               ends = { { -0.178, 0 }, { 0.224, 0 } }, beat = { BOREDOM = 1 }, xp = "Doctor", chat = "TogMassageHer" },
    massageYou = { group = "relax", pair = "mid", same = true, clips = { "MassageL", "MassageF" }, who = "her",
               ends = { { -0.178, 0 }, { 0.224, 0 } }, beat = { STRESS = 0.03, UNHAPPINESS = 1, BOREDOM = 1 }, rest = true,
               chat = "TogMassageYou" },
    bed    = { group = "bed", pair = "bed", same = true, who = "you", beat = { STRESS = 0.02, UNHAPPINESS = 1 }, rest = true,
               chat = "TogBed" },
}
-- Menü: Interact > grup > tür (taş kağıt makasta bir de seçim).
-- Only non-intimate, age-appropriate social activities are exposed.
T.MENU = {
    { "dance", { "dance", "dance2", "dance3", "free" }, "group" },
    { "greet", { "shake", "bump", "secret" }, "wavehello" },
    { "game", { "rps" }, "thumbsup" },
}
T.RPS = { "rock", "paper", "scissors" }
T.RPS_BEATS = { rock = "scissors", paper = "rock", scissors = "paper" }

T.REACH = 8              -- Emily bu kadar yakındaysa yanına gelir
T.FURNITURE = { couch = 3, bed = 5 }   -- koltuk / yatak bu kadar yakında aranır
T.BED_IN = 0.25                         -- yatakta ikisi yanındaki yerden bu kadar içeri konur
T.WALK_MS = 15000        -- yerine bu sürede gelemezse vazgeçilir
T.HANDS_MS = 5000        -- elindekileri bırakma en fazla
T.SNAP_MS = 350          -- yerine kayma
T.THREAT = 7             -- bu yakında düşman zombi varsa olmaz / biter
T.BEAT_MS = 8000         -- rahatlamada ruh hâli artışı aralığı (danslarda her döngü)
T.RPS_REVEAL_MS = 2050   -- eller bu anda açılır
T.DANCE_MOOD = { UNHAPPINESS = 1.5, BOREDOM = 2, STRESS = 0.01 }   -- dansta her döngü
T.REST_PER_HOUR = 0.125  -- yatakta / masajda / kucakta oyun saati başına yorgunluk azalması

local cur = nil          -- süren etkileşim
local bonusAt = {}       -- tek seferliklerin ruh hâli artışı türü başına oyun saatinde bir kez

function T.active() return cur ~= nil end
function T.current() return cur end

-- Aynı noktada oynarken senin cümlelerin altyazı olarak çıkar (iki balon üst üste binmesin).
WP.sayAsSubtitle = function() return cur ~= nil and cur.phase == "play" and cur.k.pair ~= nil end

local function clock() return GF.clock() end
local function smooth(u)
    u = math.max(0, math.min(1, u))
    return u * u * (3 - 2 * u)
end
local function right(fx, fy) return -fy, fx end

local function note(player, key)
    local text = GF.text(key)
    if HaloTextHelper and HaloTextHelper.addBadText then
        HaloTextHelper.addBadText(player, text)
    else
        player:setHaloNote(text)
    end
end

-- ---------------------------------------------------------------- yatak, koltuk (PG_Shared'dan)
local Furn = {}
T.furn = Furn

local function customName(o)
    local n = nil
    pcall(function() if o:getProperties():has("CustomName") then n = o:getProperties():get("CustomName") end end)
    return n and string.lower(tostring(n)) or ""
end

-- bed: yatağın kendi yönü (Facing özelliği: ayak ucu o yönde). Oyunun oturma verisi yatakta her karenin
-- oturulan kenarını verir (çift kişilikte sol kareler W, sağlar E); onu yön sanınca yatağa enine yatılıyordu.
local function facingOf(o, bed)
    local f = nil
    if bed then pcall(function() f = o:getProperties():get("Facing") end) end
    if not f or f == "" then pcall(function() f = SeatingManager.getInstance():getFacingDirection(o) end) end
    if not f or f == "" then pcall(function() f = o:getProperties():get("Facing") end) end
    return f and tostring(f) or nil
end

-- Yalnız bina içindeki yataklar (dışarıdaki, haritada duvar dibine düşmüş yatak kareleri sayılmaz).
function Furn.bedAt(sq)
    if not sq or sq:isOutside() or not sq:getBuilding() then return nil end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        local ok, isBed = pcall(function() return o:getSprite() ~= nil and o:getProperties():has(IsoFlagType.bed) end)
        local n = customName(o)
        if ok and isBed and string.find(n, "bed", 1, true) and not string.find(n, "side", 1, true) then return o end
    end
    return nil
end

function Furn.couchAt(sq)
    if not sq then return nil end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        local ok, yes = pcall(function()
            if not o:getSprite() then return false end
            local n = customName(o)
            if not (string.find(n, "couch", 1, true) or string.find(n, "sofa", 1, true)) then return false end
            local grid = o:getSprite():getSpriteGrid()
            if not grid then return false end
            local w, h = grid:getWidth(), grid:getHeight()
            return (w == 2 and h == 1) or (w == 1 and h == 2)
        end)
        if ok and yes then return o end
    end
    return nil
end

-- Bir kişi burada ayakta durabilir mi (duvar, eşya, yatak / koltuk / sandalye, zemin yok: hayır)?
function Furn.standable(x, y, z)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    if not sq then return false end
    local bad = false
    pcall(function() if sq:isSolid() or sq:isSolidTrans() then bad = true end end)
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if o and o:getProperties() and o:getProperties():has(IsoFlagType.bed) then bad = true end
        end
    end)
    pcall(function() if sq:getFloor() == nil then bad = true end end)
    return not bad
end

-- Mobilya ile yanındaki yer arasında duvar yok ve ikisi aynı odada mı (yatak duvara dayalıysa öbür taraf dışarısı)?
function Furn.sameSide(ax, ay, bx, by, z)
    local cell = getCell()
    local a = cell:getGridSquare(math.floor(ax), math.floor(ay), math.floor(z))
    local b = cell:getGridSquare(math.floor(bx), math.floor(by), math.floor(z))
    if not a or not b then return false end
    if a == b then return true end
    if a:isOutside() ~= b:isOutside() or a:getBuilding() ~= b:getBuilding() or a:getRoom() ~= b:getRoom() then return false end
    local wall = false
    pcall(function() if a:isWallTo(b) or a:isWindowTo(b) or a:isDoorTo(b) then wall = true end end)
    return not wall
end

-- En yakın (yatak / koltuk) karesi: x, y, z ya da nil.
function Furn.find(p, r, test)
    local cell = getCell()
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local best, bx, by = nil, nil, nil
    for dx = -r, r do
        for dy = -r, r do
            if test(cell:getGridSquare(px + dx, py + dy, pz)) then
                local d = dx * dx + dy * dy
                if not best or d < best then best, bx, by = d, px + dx, py + dy end
            end
        end
    end
    if best then return bx, by, pz end
    return nil
end

-- Yatakta yerleri: { mx, my, fx, fy, side } (yatağın yanında yerde, baş ucunda, ayak ucuna bakarak; animasyon
-- ikisini yatağa yatırır). Kameraya bakan taraf önce (yatağın üstünde görünsünler).
function Furn.bedPlace(x, y, z)
    local bed = Furn.bedAt(getCell():getGridSquare(x, y, z))
    if not bed then return nil end
    local res = nil
    pcall(function()
        local facing = facingOf(bed, true)
        local spr = bed:getSprite()
        local grid = spr:getSpriteGrid()
        local gx, gy = 0, 0
        if grid then gx, gy = grid:getSpriteGridPosX(spr), grid:getSpriteGridPosY(spr) end
        local hx, hy, fx, fy = x, y, 0, 0
        if facing == "N" then fy = -1; if gy == 0 then hy = y + 1 end
        elseif facing == "S" then fy = 1; if gy == 1 then hy = y - 1 end
        elseif facing == "W" then fx = -1; if gx == 0 then hx = x + 1 end
        elseif facing == "E" then fx = 1; if gx == 1 then hx = x - 1 end
        else return end
        local rx, ry = -fy, fx
        local gw, gh = 1, 1
        if grid then gw, gh = grid:getWidth(), grid:getHeight() end
        local ox, oy = x - gx, y - gy
        local across = (fy ~= 0) and gw or gh
        local sides = { { 1, 1 }, { 2, -1 } }
        if rx + ry < 0 then sides = { sides[2], sides[1] } end
        for _, sd in ipairs(sides) do
            local colx, coly = hx, hy
            if fy ~= 0 then
                colx = (rx * sd[2] > 0) and (ox + across - 1) or ox
            else
                coly = (ry * sd[2] > 0) and (oy + across - 1) or oy
            end
            local bx, by = colx + 0.5 - 0.05 * fx, coly + 0.5 - 0.05 * fy
            if fy ~= 0 then by = hy + 0.5 - 0.05 * fy else bx = hx + 0.5 - 0.05 * fx end
            local spx, spy = bx + rx * 0.95 * sd[2], by + ry * 0.95 * sd[2]
            local head = getCell():getGridSquare(math.floor(bx), math.floor(by), z)
            local indoors = head ~= nil and not head:isOutside() and head:getBuilding() ~= nil
            if indoors and Furn.standable(spx, spy, z) and Furn.sameSide(bx, by, spx, spy, z) then
                res = { mx = spx, my = spy, fx = fx, fy = fy, side = sd[1], bed = true, obj = Furn.bedAt(head) or bed,
                        inx = -rx * sd[2], iny = -ry * sd[2],
                        what = string.format("%s at %d,%d facing %s, head %.1f,%.1f", tostring(spr:getName()), x, y,
                            tostring(facing), bx, by) }
                return
            end
        end
    end)
    return res
end

-- Koltukta yer: { mx, my, fx, fy } (koltuğun önünde yerde, dışarı bakarak; animasyon oturtur).
function Furn.couchPlace(x, y, z)
    local cell = getCell()
    local o = Furn.couchAt(cell:getGridSquare(x, y, z))
    if not o then return nil end
    local res = nil
    pcall(function()
        local facing = facingOf(o)
        local spr = o:getSprite()
        local grid = spr:getSpriteGrid()
        local w, h = grid:getWidth(), grid:getHeight()
        local gx, gy = grid:getSpriteGridPosX(spr), grid:getSpriteGridPosY(spr)
        local fx, fy = 0, 0
        if facing == "N" then fy = -1 elseif facing == "S" then fy = 1 elseif facing == "W" then fx = -1 elseif facing == "E" then fx = 1 else return end
        if (fy ~= 0 and w ~= 2) or (fx ~= 0 and h ~= 2) then return end
        local cx, cy = x - gx + w / 2, y - gy + h / 2
        local sx, sy, n = 0, 0, 0
        for ix = 0, w - 1 do
            for iy = 0, h - 1 do
                local tx, ty = x - gx + ix, y - gy + iy
                local t = Furn.couchAt(cell:getGridSquare(tx, ty, z))
                if t then
                    pcall(function()
                        local v = SeatingManager.getInstance():getTranslation(t:getSprite(), facing, Vector3f.new())
                        if v and (math.abs(v:x()) + math.abs(v:y())) > 0.001 then
                            sx = sx + tx + 0.5 + v:x(); sy = sy + ty + 0.5 + v:y(); n = n + 1
                        end
                    end)
                end
            end
        end
        local seatx, seaty = cx + fx * 0.2, cy + fy * 0.2
        if n > 0 then
            local ax, ay = sx / n, sy / n
            if fx ~= 0 then seatx = ax else seaty = ay end
        end
        local mx, my = seatx + fx * 0.75, seaty + fy * 0.75
        if not Furn.standable(mx, my, z) or not Furn.sameSide(seatx, seaty, mx, my, z) then return end
        res = { mx = mx, my = my, fx = fx, fy = fy, couch = true }
    end)
    return res
end

-- Bu tür için mobilya yeri (yatak şart; oturma / kucakta varsa koltuk), yoksa nil.
local function furnitureFor(player, k)
    if k.pair == "bed" then
        local x, y, z = Furn.find(player, T.FURNITURE.bed, Furn.bedAt)
        return x and Furn.bedPlace(x, y, z) or nil, x ~= nil
    end
    if k.couch then
        local x, y, z = Furn.find(player, T.FURNITURE.couch, Furn.couchAt)
        if x then return Furn.couchPlace(x, y, z) end
    end
    return nil
end

-- ---------------------------------------------------------------- freestyle figürleri (PG_Shared'dan)
-- hub = başta duruş (A yüz yüze, B arkadan sarılı), to = sonda; q = çeyrek dönüş (ta-tb saniyeleri arasında);
-- w = sıklık; flashy = gösterişli (ardından sakin bir figür gelir); swap = duruşun değiştiği an.
T.MOVES = {
    basic1 = { hub = "A", to = "A", w = 3 }, basic2 = { hub = "A", to = "A", w = 3 },
    turn = { hub = "A", to = "A", w = 2, q = 1, ta = 0.6, tb = 7.6 }, side = { hub = "A", to = "A", w = 2 },
    shoulder = { hub = "A", to = "A", w = 2 }, dip = { hub = "A", to = "A", w = 1.5, flashy = true },
    out = { hub = "A", to = "A", w = 1.5, flashy = true },
    around = { hub = "A", to = "A", w = 1.5, flashy = true, q = 2, ta = 1.6, tb = 6.4 },
    open = { hub = "A", to = "A", w = 1.5, flashy = true },
    spin = { hub = "A", to = "A", w = 1.5, flashy = true, q = 1, ta = 0.6, tb = 7.6 },
    wrap = { hub = "A", to = "B", w = 3, flashy = true, swap = 5.0 },
    bbasic1 = { hub = "B", to = "B", w = 3 }, bbasic2 = { hub = "B", to = "B", w = 3 },
    bturn = { hub = "B", to = "B", w = 2, q = 1, ta = 0.6, tb = 7.6 }, bside = { hub = "B", to = "B", w = 2 },
    cheek = { hub = "B", to = "B", w = 2 }, unwrap = { hub = "B", to = "A", w = 2, flashy = true, swap = 3.0 },
}
T.MOVE_LIST = { "basic1", "basic2", "turn", "side", "shoulder", "dip", "out", "around", "open", "spin", "wrap",
                "bbasic1", "bbasic2", "bturn", "bside", "cheek", "unwrap" }

local function freeNew()
    return { hub = "A", r = 0, last = nil, inB = 0, n = 0, calm = 2, hist = {} }
end

local function freeNext(st)
    local name
    if st.n == 0 then
        name = "basic1"
    else
        local cands, total = {}, 0
        for _, nm in ipairs(T.MOVE_LIST) do
            local m = T.MOVES[nm]
            local ok = (m.hub == st.hub) and (nm ~= st.last)
            if ok and m.flashy and st.calm > 0 then ok = false end
            if ok and m.flashy then
                for _, h in ipairs(st.hist) do if h == nm then ok = false end end
            end
            if ok and st.hub == "B" then
                if nm == "unwrap" and st.inB < 1 then ok = false end
                if nm ~= "unwrap" and st.inB >= 3 then ok = false end
            end
            if ok then cands[#cands + 1] = nm; total = total + m.w end
        end
        if #cands == 0 then
            name = (st.hub == "B") and "unwrap" or "basic1"
        else
            local pick = ZombRandFloat(0, total)
            name = cands[#cands]
            for _, nm in ipairs(cands) do
                pick = pick - T.MOVES[nm].w
                if pick <= 0 then name = nm; break end
            end
        end
    end
    local m = T.MOVES[name]
    local r0 = st.r
    st.r = (st.r + (m.q or 0)) % 4
    st.last = name
    st.n = st.n + 1
    table.insert(st.hist, 1, name)
    if #st.hist > 3 then st.hist[4] = nil end
    if m.flashy then st.calm = 1 elseif st.calm > 0 then st.calm = st.calm - 1 end
    if m.to ~= st.hub then st.inB = 0 elseif st.hub == "B" then st.inB = st.inB + 1 end
    st.hub = m.to
    return name, r0
end

-- ---------------------------------------------------------------- roller, yerleşim
local function playerRole(k, player)
    if k.who == "her" then return 2 end
    if k.who == "gender" then
        local herMale = GF.Look.choice().male == true
        if herMale and player:isFemale() then return 2 end
    end
    return 1
end

-- Olmuyorsa nedeninin metin anahtarı, olursa nil.
function T.problem(player, kind)
    local k = T.KINDS[kind]
    local npc = GF.npc
    local state = GF.state(player)
    if not k or not npc or npc:isDead() or not state or state.dead then return "IGUI_WP_GF_Together_NoHer" end
    if cur then return "IGUI_WP_GF_Together_Busy" end
    if player:getVehicle() or GF.inCar(state) then return "IGUI_WP_GF_Together_Car" end
    if player:isAsleep() then return "IGUI_WP_GF_Together_NoHer" end
    if math.floor(npc:getZ()) ~= math.floor(player:getZ()) then return "IGUI_WP_GF_Together_Far" end
    if npc:DistToSquared(player) > T.REACH * T.REACH then return "IGUI_WP_GF_Together_Far" end
    if #GF.hostileZombies(player, T.THREAT) > 0 or #GF.hostileZombies(npc, T.THREAT) > 0 then
        return "IGUI_WP_GF_Together_Zombies"
    end
    local ok, seated = pcall(function() return player:isSittingOnFurniture() or player:isSitOnGround() end)
    if ok and seated then return "IGUI_WP_GF_Together_Seated" end
    if k.pair == "bed" then
        local spot, found = furnitureFor(player, k)
        if not spot then return found and "IGUI_WP_GF_Together_BedBlocked" or "IGUI_WP_GF_Together_NoBed" end
    end
    return nil
end

-- Yerleşim. d = yön (yüz yüze ve "mid": senden Emily'ye; "side": senin baktığın yön).
--   px, py / ex, ey: oynarken ikinizin noktası; bx, by: Emily'nin oturacağı gövde yeri (oraya kayar);
--   fpx, fpy / fex, fey: baktığınız yön; cx, cy: pair'de ortak nokta; walkX, walkY: Emily'nin yürüyeceği yer.
local function plan(c)
    local p, npc, k = c.player, c.npc, c.k
    local role = c.role
    local P = { x = p:getX(), y = p:getY() }
    local pl = { role = role, z = p:getZ() }
    local f = c.furn
    if f then
        local rx, ry = right(f.fx, f.fy)
        -- Yatakta klip ikisini yandan 0.7 kare kaydırır; yerleri biraz içeri alınır ki kenarda kalmasınlar.
        local ox, oy = f.mx + (f.inx or 0) * T.BED_IN, f.my + (f.iny or 0) * T.BED_IN
        pl.cx, pl.cy = ox, oy
        pl.px, pl.py, pl.ex, pl.ey, pl.bx, pl.by = ox, oy, ox, oy, ox, oy
        pl.fpx, pl.fpy, pl.fex, pl.fey = f.fx, f.fy, f.fx, f.fy
        -- Emily yerin yanındaki en yakın boş kareye yürür (yol bulunabilsin diye karenin ortası), sonra yerine kayar.
        local z = math.floor(pl.z)
        local best, bd = nil, nil
        for dx = -2, 2 do
            for dy = -2, 2 do
                local q = getCell():getGridSquare(math.floor(f.mx) + dx, math.floor(f.my) + dy, z)
                if q and (dx ~= 0 or dy ~= 0) and q:TreatAsSolidFloor() and q:isFree(false)
                        and Furn.standable(q:getX() + 0.5, q:getY() + 0.5, z) then
                    local d = (q:getX() + 0.5 - f.mx) ^ 2 + (q:getY() + 0.5 - f.my) ^ 2
                    if not bd or d < bd then best, bd = q, d end
                end
            end
        end
        if best then
            pl.walkX, pl.walkY = best:getX() + 0.5, best:getY() + 0.5
        else
            pl.walkX, pl.walkY = f.mx + rx * 0.6, f.my + ry * 0.6
        end
        return pl
    end
    local dx, dy
    if k.pair == "side" then
        dx, dy = c.f0x, c.f0y
    else
        dx, dy = npc:getX() - P.x, npc:getY() - P.y
    end
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.05 then
        local fw = p:getForwardDirection()
        dx, dy, len = fw:getX(), fw:getY(), 1
    end
    dx, dy = dx / len, dy / len
    if not k.pair then
        pl.px, pl.py = P.x, P.y
        pl.ex, pl.ey = P.x + dx * k.gap, P.y + dy * k.gap
        pl.bx, pl.by = pl.ex, pl.ey
        pl.fpx, pl.fpy, pl.fex, pl.fey = dx, dy, -dx, -dy
        pl.walkX, pl.walkY = P.x + dx * 0.8, P.y + dy * 0.8
        return pl
    end
    if k.pair == "side" then
        pl.fpx, pl.fpy, pl.fex, pl.fey = dx, dy, dx, dy
    elseif k.same then
        -- Aynı yöne: başlatandan ötekine doğru (başlatan arkada).
        local s = (role == 1) and 1 or -1
        pl.fpx, pl.fpy, pl.fex, pl.fey = dx * s, dy * s, dx * s, dy * s
    else
        pl.fpx, pl.fpy, pl.fex, pl.fey = dx, dy, -dx, -dy
    end
    local me, her = k.ends[role], k.ends[3 - role]
    local rpx, rpy = right(pl.fpx, pl.fpy)
    pl.cx = P.x - (pl.fpx * me[1] + rpx * me[2])
    pl.cy = P.y - (pl.fpy * me[1] + rpy * me[2])
    local rex, rey = right(pl.fex, pl.fey)
    pl.bx = pl.cx + pl.fex * her[1] + rex * her[2]
    pl.by = pl.cy + pl.fey * her[1] + rey * her[2]
    pl.px, pl.py, pl.ex, pl.ey = pl.cx, pl.cy, pl.cx, pl.cy
    if k.pair == "side" then
        pl.walkX, pl.walkY = pl.bx, pl.by
    else
        pl.walkX, pl.walkY = P.x + dx * 0.8, P.y + dy * 0.8
    end
    return pl
end

-- Dansın şu ana kadar döndürdüğü açı (radyan) ve freestyle'da duruş. Dönüş animasyonun içinde: 12 döngü (8 sn),
-- her 3. döngü çeyrek dönüş (0.6-7.6 sn arası); dans 3'te karşıdaki o döngüde kendi etrafında da döner.
local RAW_LOOP, LOOPS = 8.0, 12
local function turnOf(c, now, follow)
    local k = c.k
    if k.free then
        local f = c.fcur
        if not f then return 0, "A" end
        local m = T.MOVES[f.name]
        local tt = math.max(0, math.min(RAW_LOOP, (now - c.fStart) / 1000 * k.speed))
        local deg = 90 * f.r
        if m.q then deg = deg + 90 * m.q * smooth((tt - m.ta) / (m.tb - m.ta)) end
        local hub = m.hub
        if m.swap and tt >= m.swap then hub = m.to end
        return math.rad(deg), hub
    end
    if not k.turns then return 0, "A" end
    local raw = ((now - c.playAt) / 1000 * k.speed) % (RAW_LOOP * LOOPS)
    local L = math.floor(raw / RAW_LOOP)
    local tt = raw - L * RAW_LOOP
    local deg = 90 * math.floor(L / 3)
    if L % 3 == 2 then
        deg = deg + 90 * smooth((tt - 0.6) / 7.0)
        if k.spin and follow then deg = deg + 360 * smooth((tt - k.spin[1]) / (k.spin[2] - k.spin[1])) end
    end
    return math.rad(deg), "A"
end

-- Bitince bir kişinin gövdesinin olduğu yer ve yönü (fx, fy: oynarken baktığı yön; role 1 başlatan).
local function endSpot(c, now, fx, fy, role)
    local k, pl = c.k, c.plan
    local th, hub = turnOf(c, now, role == 2)
    local offs = k.ends
    if hub == "B" then
        offs = k.endsB
        if role == 2 then fx, fy = -fx, -fy end
    end
    local rx, ry = right(fx, fy)
    local nx, ny = fx * math.cos(th) + rx * math.sin(th), fy * math.cos(th) + ry * math.sin(th)
    local nrx, nry = right(nx, ny)
    local e = offs[role]
    return pl.cx + nx * e[1] + nrx * e[2], pl.cy + ny * e[1] + nry * e[2], nx, ny
end

local function placeNpc(npc, x, y)
    GF.move.placeExact(npc, x, y)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(npc:getZ()))
    if sq and sq ~= npc:getCurrentSquare() then npc:setCurrent(sq) end
end

local function placePlayer(player, x, y)
    player:setX(x)
    player:setY(y)
    player:setLastX(x)
    player:setLastY(y)
end

-- Kendi davranışı (gezinme, hareket, iş) durur; "none": o an oynadığı bir el hareketi yürümesini engellemesin.
local function freeze(npc, ms)
    GF.move.setPose(npc, "none", ms, clock())
end

local function walkPlayer(p, x, y)
    pcall(function() ISTimedActionQueue.add(ISWalkToTimedActionF:new(p, Vector3f.new(x, y, p:getZ()))) end)
end

-- ---------------------------------------------------------------- konuşma
-- Satır sayıları metinden bulunur (anahtar_1, _2 ... yoksa durur).
local counts = {}
local function count(prefix)
    local n = counts[prefix]
    if n then return n end
    n = 0
    while n < 40 do
        local key = prefix .. "_" .. tostring(n + 1)
        if getText(key) == key then break end
        n = n + 1
    end
    counts[prefix] = n
    return n
end
local function pickKey(prefix)
    local n = count(prefix)
    if n == 0 then return nil end
    return prefix .. "_" .. tostring(ZombRand(n) + 1)
end
T.pickKey = pickKey

-- Durum (WP_CompanionTalk ile aynı sıra): koltukta "Couch".
local function situation(c)
    if c.furn and c.furn.couch then return "Couch" end
    if GF.talkContext then
        local ok, ctx = pcall(GF.talkContext, c.player, true)
        if ok then return ctx end
    end
    return nil
end

-- Açılış: önce bu türün o duruma özel satırı, yoksa grubun, yoksa genel; durum satırı varsa %70 o.
local function opener(c)
    local base = "IGUI_WP_GF_Together_" .. c.kind
    local ctx = situation(c)
    local key = nil
    if ctx and ZombRand(100) < 70 then
        key = pickKey(base .. "_" .. ctx) or pickKey("IGUI_WP_GF_Together_" .. c.k.group .. "_" .. ctx)
    end
    key = key or pickKey(base)
    c.ctx = ctx
    if key and WP.npcSay then WP.npcSay(c.npc, GF.text(key)) end
end

local function sayHer(c, prefix)
    local key = pickKey(prefix)
    if key and WP.npcSay then WP.npcSay(c.npc, GF.text(key)) end
end

local function sayYou(c, prefix)
    local key = pickKey(prefix)
    if key and WP.playerSay then WP.playerSay(c.player, getText(key)) end
end

-- Ruh hâli: değerler oyunun kendi ölçeğinde (panik, mutsuzluk, can sıkıntısı 0-100; stres, yorgunluk 0-1), azaltılır.
local function mood(player, tbl)
    if not tbl then return end
    local stats = player:getStats()
    for name, amount in pairs(tbl) do
        pcall(function()
            local stat = CharacterStat[name]
            if stat then stats:set(stat, math.max(0, stats:get(stat) - amount)) end
        end)
    end
end

local function xp(player, perk, n)
    pcall(function() player:getXp():AddXP(Perks[perk], n) end)
end

-- ---------------------------------------------------------------- başlat / bitir
-- Başlat: menüden. opt: taş kağıt makasta senin seçimin (yoksa rastgele). true dönerse başladı.
function T.start(player, kind, opt)
    -- Defense in depth: callers cannot start hidden intimate animations directly.
    local allowed = { dance = true, dance2 = true, dance3 = true, free = true,
        shake = true, bump = true, secret = true, rps = true }
    if not allowed[kind] then
        if player then note(player, "That interaction is disabled for this companion.") end
        return false
    end
    local why = T.problem(player, kind)
    if why then
        note(player, why)
        return false
    end
    local k = T.KINDS[kind]
    local npc = GF.npc
    if GF.chores and GF.chores.drop then GF.chores.drop() end
    if GF.brainInterrupt then GF.brainInterrupt() end
    GF.gestureWant = nil
    pcall(function() ISTimedActionQueue.clear(player) end)
    player:setPath2(nil)
    local now = clock()
    local fw = player:getForwardDirection()
    cur = { kind = kind, k = k, player = player, npc = npc, phase = "walk", at = now, t0 = now,
            role = playerRole(k, player), f0x = fw:getX(), f0y = fw:getY() }
    local c = cur
    if k.pair == "bed" or k.couch then c.furn = furnitureFor(player, k) end
    if k.rps then
        c.pick = opt or T.RPS[ZombRand(3) + 1]
        c.herPick = T.RPS[ZombRand(3) + 1]
    end
    c.plan = plan(c)
    if c.furn then
        c.youWalk = true
        walkPlayer(player, c.furn.mx, c.furn.my)
    end
    GF.trace("together: %s starts (%.1f tiles apart, you are %s%s)", kind, math.sqrt(npc:DistToSquared(player)),
        c.role == 1 and "lead" or "follow", c.furn and (c.furn.bed and (", on the bed " .. tostring(c.furn.what)
            .. string.format(", spot %.2f,%.2f", c.furn.mx, c.furn.my)) or ", on the couch") or "")
    return true
end

-- Elindekileri bırak (sonra geri takılır).
local function putAway(c)
    local p = c.player
    local prim, sec = p:getPrimaryHandItem(), p:getSecondaryHandItem()
    if not prim and not sec then return end
    c.held = { prim = prim, sec = sec }
    pcall(function()
        if prim then ISTimedActionQueue.add(ISUnequipAction:new(p, prim, 15)) end
        if sec and sec ~= prim then ISTimedActionQueue.add(ISUnequipAction:new(p, sec, 15)) end
    end)
end

local function reEquip(c)
    local p, held = c.player, c.held
    if not held or p:isDead() then return end
    local inv = p:getInventory()
    pcall(function()
        local two = held.prim ~= nil and held.prim == held.sec
        if held.prim and inv:contains(held.prim) and p:getPrimaryHandItem() == nil then
            ISTimedActionQueue.add(ISEquipWeaponAction:new(p, held.prim, 15, true, two))
        end
        if not two and held.sec and inv:contains(held.sec) and p:getSecondaryHandItem() == nil then
            ISTimedActionQueue.add(ISEquipWeaponAction:new(p, held.sec, 15, false, false))
        end
    end)
end

local function busyPlayer(p)
    local q = false
    pcall(function() q = ISTimedActionQueue.isPlayerDoingAction(p) end)
    return q or p:isPlayerMoving()
end

-- Bu türün klipleri (oyuncu emote adı, Emily pozu).
local function clipsFor(c)
    local k, role = c.k, c.plan.role
    local list = k.clips
    if c.furn and c.furn.bed then
        local n = tostring(c.furn.side or 1)
        list = { "Bed" .. n .. "L", "Bed" .. n .. "F" }
    elseif c.furn and c.furn.couch then
        list = k.couch
    elseif k.rps then
        return "WPGF_RPS_" .. c.pick, "pg_RPS_" .. c.herPick
    end
    return "WPGF_" .. list[role], "pg_" .. list[3 - role]
end

-- Freestyle: sıradaki figür ikisine birden.
local function nextMove(c, now)
    local nm, r = freeNext(c.fst)
    c.fcur = { name = nm, r = r }
    c.fStart = now
    local role = c.plan.role
    local function clip(who) return string.format("F_%s_%d_%s", nm, r * 90, who == 1 and "L" or "F") end
    c.mine, c.hers = "WPGF_" .. clip(role), "pg_" .. clip(3 - role)
    c.npc:setVariable("WPPose", c.hers)
    c.player:playEmote(c.mine)
    c.switchCheck = now + 300
end

-- Yatakta: ikisi de "mobilyada" sayılır; oyun mobilyadakini çizerken o yatağın kendi yüksekliğine kaldırır
-- (ModelCameraRenderData.adjustForSittingOnFurniture, oyunun yatağa oturmasındaki gibi). Yatak klipleri yerde yatar
-- gibi kurulu; bu olmadan ikisi şiltenin içine gömülüyordu.
local function onBed(c, on)
    local obj = c.furn and c.furn.bed and c.furn.obj
    if on and not obj then return end
    local dir = nil
    if on then pcall(function() dir = IsoDirections[tostring(SeatingManager.getInstance():getFacingDirection(obj))] end) end
    if on and not dir then return end
    for _, ch in ipairs({ c.player, c.npc }) do
        if ch then
            pcall(function()
                if on then
                    ch:setSitOnFurnitureObject(obj)
                    ch:setSitOnFurnitureDirection(dir)
                    ch:setSittingOnFurniture(true)
                    ch:setVariable("SitOnFurnitureStarted", true)
                    c.lifted = true
                else
                    ch:setSittingOnFurniture(false)
                    ch:setSitOnFurnitureObject(nil)
                    ch:setVariable("SitOnFurnitureStarted", false)
                end
            end)
        end
    end
end

local function play(c, now)
    local k, p, npc, pl = c.k, c.player, c.npc, c.plan
    c.phase, c.at, c.playAt = "play", now, now
    c.solid = p:isSolid()
    p:setSolid(false)
    pcall(function() npc:setCollidable(false) end)
    placePlayer(p, pl.px, pl.py)
    p:setForwardDirection(pl.fpx, pl.fpy)
    placeNpc(npc, pl.ex, pl.ey)
    npc:setForwardDirection(pl.fex, pl.fey)
    if k.free then
        c.fst, c.fi = freeNew(), 0
        GF.move.setPose(npc, "none", 3600000, now)
        nextMove(c, now)
    else
        c.mine, c.hers = clipsFor(c)
        GF.move.setPose(npc, c.hers, k.pair and 3600000 or (k.ms + 1000), now)
        p:playEmote(c.mine)
        -- Yatak / koltukta oyun ilk emote'u bazen almıyor: değişkenler "oynuyor" der, karakter ayakta durur.
        -- Yarım saniye sonra ikisi birlikte bir kez daha başlatılır (döngü olduğu için fark edilmez).
        if c.furn then c.kickAt = now + 500 end
        -- Dansta oyuncu bazen ilk karede donuk kalıyor (değişkenler "oynuyor" der, klip ilerlemez; ara sıra,
        -- birkaç dans boyunca sürebiliyor). Emote bir kez bırakılıp hemen yeniden başlatılınca düzeliyor.
        if k.group == "dance" then c.reKickAt = now + 500 end
        onBed(c, true)
    end
    c.beatAt = now + (k.loopMs or T.BEAT_MS)
    c.restH = getGameTime():getWorldAgeHours()
    c.chatAt = now + (k.group == "dance" and 14000 or 9000)
    if k.reply and ZombRand(100) < 60 then c.replyAt = now + 2300 end
    if k.rps then c.revealAt = now + T.RPS_REVEAL_MS end
    opener(c)
    if not k.pair then
        local h = getGameTime():getWorldAgeHours()
        if not bonusAt[c.kind] or h - bonusAt[c.kind] >= 1 then
            bonusAt[c.kind] = h
            mood(p, k.bonus)
        end
    end
    GF.trace("together: %s playing (you %s, her %s)", c.kind, c.mine, c.hers)
end

-- Taş kağıt makas: eller açılınca sonuç (senin başının üstünde) ve Emily'nin tepkisi.
local function reveal(c)
    local you, her = c.pick, c.herPick
    local result = (you == her) and "Tie" or ((T.RPS_BEATS[her] == you) and "Win" or "Lose")   -- Emily'ye göre
    local text = getText("IGUI_WP_GF_Together_RPS_" .. you) .. " / " .. getText("IGUI_WP_GF_Together_RPS_" .. her) .. ": "
        .. getText("IGUI_WP_GF_Together_RPS_She" .. result)
    if HaloTextHelper and HaloTextHelper.addText then HaloTextHelper.addText(c.player, text) end
    sayHer(c, "IGUI_WP_GF_Together_rps_" .. result)
    if result == "Lose" then mood(c.player, { UNHAPPINESS = 5 }) end
    c.result = result
end

-- Bitir ve her şeyi eski haline getir. reason yalnız kayıt için.
function T.stop(reason)
    local c = cur
    if not c then return end
    cur = nil
    local p, npc, k, pl = c.player, c.npc, c.k, c.plan
    if c.lifted then onBed(c, false) end
    if c.phase == "play" then
        if k.pair or reason ~= "done" then pcall(function() p:setVariable("EmotePlaying", false) end) end
        if k.pair then
            local now = clock()
            local alive = npc and not npc:isDead()
            if c.furn then
                local rx, ry = right(pl.fpx, pl.fpy)
                local you, her
                if c.furn.couch then
                    local e1, e2 = k.endsCouch[pl.role], k.endsCouch[3 - pl.role]
                    you = { pl.cx + rx * e1[2], pl.cy + ry * e1[2] }
                    her = { pl.cx + rx * e2[2], pl.cy + ry * e2[2] }
                else
                    you = { c.furn.mx, c.furn.my }
                    her = { you[1] + pl.fpx * 0.45, you[2] + pl.fpy * 0.45 }
                    if not Furn.standable(her[1], her[2], pl.z) then her = { you[1] - pl.fpx * 0.45, you[2] - pl.fpy * 0.45 } end
                    if not Furn.standable(her[1], her[2], pl.z) then her = { you[1], you[2] } end
                end
                placePlayer(p, you[1], you[2])
                if alive then placeNpc(npc, her[1], her[2]) end
            else
                local x, y, fx, fy = endSpot(c, now, pl.fpx, pl.fpy, pl.role)
                placePlayer(p, x, y)
                p:setForwardDirection(fx, fy)
                if alive then
                    x, y, fx, fy = endSpot(c, now, pl.fex, pl.fey, 3 - pl.role)
                    placeNpc(npc, x, y)
                    npc:setForwardDirection(fx, fy)
                end
            end
        end
    end
    if c.youWalk and c.phase == "walk" then pcall(function() ISTimedActionQueue.clear(p) end) end
    if c.solid ~= nil then p:setSolid(c.solid) else p:setSolid(true) end
    if npc and not npc:isDead() then
        pcall(function() npc:setCollidable(true) end)
        GF.move.setPose(npc, "none", nil, clock())
        if GF.move.stopMoving then GF.move.stopMoving(npc) end
    end
    reEquip(c)
    GF.trace("together: %s ended (%s)", c.kind, tostring(reason))
end

local function threat(c)
    return #GF.hostileZombies(c.player, T.THREAT) > 0 or #GF.hostileZombies(c.npc, T.THREAT) > 0
end

local function d2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end

function T.tick()
    local c = cur
    if not c then return end
    local p, npc, k, pl = c.player, c.npc, c.k, c.plan
    local now = clock()
    if p:isDead() or not npc or npc:isDead() or GF.npc ~= npc then return T.stop("gone") end
    if p:getVehicle() then return T.stop("vehicle") end
    if threat(c) then return T.stop("zombies") end
    if c.phase == "walk" then
        -- Emily gelene kadar kendi davranışı durur; yolu biz veririz. Koltuk / yatakta sen de yürürsün.
        freeze(npc, 1000)
        local her = d2(npc:getX(), npc:getY(), pl.walkX, pl.walkY)
        local herOk = her < 0.6 * 0.6 or (not c.furn and npc:DistToSquared(p) < 1.3 * 1.3)
            or (c.furn and d2(npc:getX(), npc:getY(), pl.cx, pl.cy) < 1.5 * 1.5)
        local youOk = true
        if c.youWalk then
            local you = d2(p:getX(), p:getY(), pl.cx, pl.cy)
            youOk = you < 0.5 * 0.5 or (not busyPlayer(p) and now - c.at > 1000 and you < 1.5 * 1.5)
            if not youOk and not busyPlayer(p) and now - c.at > 1000 then
                c.youTries = (c.youTries or 0) + 1
                if c.youTries > 3 then
                    note(p, "IGUI_WP_GF_Together_CantGetThere")
                    return T.stop("you could not get to the spot")
                end
                walkPlayer(p, pl.cx, pl.cy)
            end
        end
        if herOk then GF.move.stopMoving(npc) end
        -- 3 sn yaklaşmadıysa kendi yolculuk kararı araya girmiş olabilir: beyni kesilir (yürüyüşü durdurulmaz;
        -- evin içinde kapıdan dolaşırken düz mesafe bir süre artabilir).
        if not herOk then
            if not c.bestD or her < c.bestD - 0.25 then
                c.bestD, c.progressAt = her, now
            elseif now - c.progressAt > 3000 then
                c.progressAt = now
                GF.trace("together: she is not getting closer (%.1f tiles)", math.sqrt(her))
                if GF.brainInterrupt then GF.brainInterrupt() end
            end
        end
        if herOk and youOk then
            c.phase, c.at = "hands", now
            putAway(c)
            return
        end
        -- Süre: 15 sn; hâlâ yürüyorsa (dolanıyor) en fazla 30 sn.
        if now - c.at > T.WALK_MS and not (npc:isMoving() and now - c.at < 2 * T.WALK_MS) then
            note(p, "IGUI_WP_GF_Together_CantReach")
            return T.stop(string.format("could not get there (pose %s, %.1f tiles from her spot %.1f,%.1f, moving %s, you %.1f from yours)",
                tostring(npc:getVariableString("WPPose")), math.sqrt(her), pl.walkX, pl.walkY, tostring(npc:isMoving()),
                math.sqrt(d2(p:getX(), p:getY(), pl.cx, pl.cy))))
        end
        if not herOk then
            GF.move.setGait(npc, "walk")
            GF.move.pathTo(npc, pl.walkX, pl.walkY, math.floor(pl.z), now, 0.4)
        end
        return
    end
    if c.phase == "hands" then
        freeze(npc, 1000)
        npc:faceThisObject(p)
        if busyPlayer(p) and now - c.at < T.HANDS_MS then return end
        pcall(function() ISTimedActionQueue.clear(p) end)
        -- Yerleşim Emily geldikten sonra yeniden hesaplanır (yön ona göre).
        c.plan = plan(c)
        c.phase, c.at = "snap", now
        c.sx, c.sy, c.nsx, c.nsy = p:getX(), p:getY(), npc:getX(), npc:getY()
        -- Uzaktan (koltuk / yatak yanındaki kareden) kayarken daha yavaş.
        c.snapMs = math.max(T.SNAP_MS, 600 * math.sqrt(d2(c.nsx, c.nsy, c.plan.bx, c.plan.by)))
        return
    end
    if c.phase == "snap" then
        -- Emily gövdesinin duracağı yere kayar; sen yalnız koltuk / yatakta (yerin yanındasın).
        pl = c.plan
        freeze(npc, 1000)
        local u = smooth((now - c.at) / (c.snapMs or T.SNAP_MS))
        if c.furn then placePlayer(p, c.sx + (pl.px - c.sx) * u, c.sy + (pl.py - c.sy) * u) end
        p:setForwardDirection(pl.fpx, pl.fpy)
        placeNpc(npc, c.nsx + (pl.bx - c.nsx) * u, c.nsy + (pl.by - c.nsy) * u)
        npc:setForwardDirection(pl.fex, pl.fey)
        if u >= 1 then play(c, now) end
        return
    end
    -- play: ikisi de yerinde tutulur.
    if k.pair and p:pressedMovement(false) then return T.stop("you walked away") end
    if not k.pair and now - c.playAt >= k.ms then return T.stop("done") end
    if d2(p:getX(), p:getY(), pl.px, pl.py) > 0.0004 then placePlayer(p, pl.px, pl.py) end
    local f = p:getForwardDirection()
    if math.abs(f:getX() - pl.fpx) + math.abs(f:getY() - pl.fpy) > 0.02 then p:setForwardDirection(pl.fpx, pl.fpy) end
    if d2(npc:getX(), npc:getY(), pl.ex, pl.ey) > 0.0004 then placeNpc(npc, pl.ex, pl.ey) end
    local nf = npc:getForwardDirection()
    if math.abs(nf:getX() - pl.fex) + math.abs(nf:getY() - pl.fey) > 0.02 then npc:setForwardDirection(pl.fex, pl.fey) end
    if (npc:getVariableString("WPPose") or "") ~= c.hers then npc:setVariable("WPPose", c.hers) end
    if c.replyAt and now >= c.replyAt then
        c.replyAt = nil
        sayYou(c, "IGUI_WP_GF_Together_" .. c.kind .. "_Reply")
    end
    if c.revealAt and now >= c.revealAt then
        c.revealAt = nil
        reveal(c)
    end
    if not k.pair then return end
    if c.kickAt and now >= c.kickAt then
        c.kickAt = nil
        p:playEmote(c.mine)
        npc:setVariable("WPPose", "none")
    end
    if c.reKickAt and now >= c.reKickAt then
        c.reKickAt = nil
        p:setVariable("EmotePlaying", false)
        c.kickAt = now + 120
        c.playAt = now + 120   -- 600 ms "oyun emote'u bıraktı" kontrolü bu yeniden başlatmayı saymasın
    end
    if k.free then
        -- Figür bitince sıradaki (ikisine birden); oyun yeni figürü almadıysa bir kez daha.
        if now >= c.playAt + (c.fi + 1) * k.loopMs then
            c.fi = c.fi + 1
            nextMove(c, now)
        elseif c.switchCheck and now >= c.switchCheck then
            c.switchCheck = nil
            if p:getVariableString("emote") ~= c.mine or p:getVariableBoolean("EmotePlaying") ~= true then
                c.restarts = (c.restarts or 0) + 1
                if c.restarts > 6 then return T.stop("the game kept stopping your animation") end
                p:playEmote(c.mine)
            end
        end
    elseif now - c.playAt > 600 and p:getVariableBoolean("EmotePlaying") ~= true then
        -- Oyun emote'u kendisi bıraktıysa (bir tıklama "iptal" sayılabiliyor) ikisi birlikte yeniden başlar.
        c.restarts = (c.restarts or 0) + 1
        GF.trace("together: %s: the game stopped your animation (emote %s), restart %d", c.kind,
            tostring(p:getVariableString("emote")), c.restarts)
        if c.restarts > 3 then return T.stop("the game kept stopping your animation") end
        p:playEmote(c.mine)
        npc:setVariable("WPPose", "none")
        c.playAt = now
    end
    if now >= c.beatAt then
        c.beatAt = now + (k.loopMs or T.BEAT_MS)
        if k.group == "dance" then
            mood(p, T.DANCE_MOOD)
            xp(p, "Nimble", 2 + ZombRand(2))
        else
            mood(p, k.beat)
            if k.xp then xp(p, k.xp, 1) end
        end
        if k.rest then
            local h = getGameTime():getWorldAgeHours()
            mood(p, { FATIGUE = T.REST_PER_HOUR * math.max(0, h - c.restH) })
            c.restH = h
        end
    end
    if k.chat and now >= c.chatAt then
        c.chatAt = now + 35000 + ZombRand(20000)
        if WP.GFTalk and not (WP.GFTalkBusy and WP.GFTalkBusy()) then WP.GFTalk(p, false, k.chat, 10) end
    end
end

Events.OnTick.Add(function()
    local ok, err = pcall(T.tick)
    if not ok then
        print("[WP] together: " .. tostring(err))
        pcall(T.stop, "error")
    end
end)
