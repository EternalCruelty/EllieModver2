-- Oyun içi testler: modun özelliklerini karakterin yanında gerçekten çalıştırıp sonucu kaydeder.
-- Açmak: Seçenekler > Modlar > Girlfriend Mod > "Test menüsünü göster". Sonra yere sağ tık >
--   "WP testleri" > Tümü / Emily / Diğer özellikler / tek tek bir grup.
-- Sonuçlar console.txt'ye "[WP TEST]" satırları ve modun Build 42.23 ModStorage alanındaki WP_test_results.txt dosyasına yazılır.
-- Testler sırasında karakter ölümsüz ve zombilere görünmez olur; test zombileri, cesetler, kan, eşyalar ve kamp
--   ateşleri test bitince kaldırılır, karakter ve Emily eski yerine ve ayarlarına döner. Yine de denemelik
--   bir kayıtta çalıştır.
-- Konuma bağlı testler uygun yer yoksa atlanır (SKIP) ve nerede durulması gerektiğini yazar:
--   açık alan testleri: etrafında 15 kare bina olmayan dış alan; kulübe testleri: dışarı açılan kapısı olan
--   bir binanın içi.
-- Her test kendi coroutine'inde çalışır; wait/waitUntil oyunu dondurmadan bekler.
require "WP_Companion"
require "WP_CompanionChores"
require "WP_CompanionCompat"
require "WP_CompanionHeart"
require "WP_CompanionTogether"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF
local T = {}
WP.Tests = T

local RESULT_FILE = "WP_test_results.txt"

local showOption
if PZAPI and PZAPI.ModOptions then
    local page = PZAPI.ModOptions:getOptions("GirlfriendMod") or PZAPI.ModOptions:create("GirlfriendMod", "Girlfriend Mod (In the Spirit of Kate)")
    showOption = page:addTickBox("testMenu", getText("UI_WP_TestMenu"), false, getText("UI_WP_TestMenu_Tooltip"))
end

-- ---------------------------------------------------------------- kayıt

local lines = {}
local function out(fmt, ...)
    local ok, text = pcall(string.format, fmt, ...)
    text = "[WP TEST] " .. (ok and text or fmt)
    print(text)
    table.insert(lines, text)
    local w = getFileWriter(RESULT_FILE, true, true)
    if w then
        w:write(text .. "\r\n")
        w:close()
    end
end

-- ---------------------------------------------------------------- yardımcılar (test içinde)

-- Oyun saati (GF.clock): bekleme süreleri oyun saniyesi; 5x'te 20 sn'lik bekleme gerçekte 4 sn sürer.
local function now() return GF.clock() end

local function wait(ms)
    local untilT = now() + ms
    repeat coroutine.yield() until now() >= untilT
end

local function waitUntil(fn, ms)
    local untilT = now() + ms
    repeat
        if fn() then return true end
        coroutine.yield()
    until now() >= untilT
    return fn() and true or false
end

-- Kahlua'da coroutine içinde error() çağrısı coroutine'i bozuyor ("coroutine changed in pcall"); atlama bu yüzden
-- hata değil, özel bir yield: çalıştırıcı bu değeri görünce testi SKIP sayar ve coroutine'i bir daha sürdürmez.
local SKIP = {}
local function skip(msg)
    coroutine.yield(SKIP, msg)
    -- Buraya hiç dönülmez.
end

local function player() return getPlayer() end
local function npc() return GF.npc end
local function state() return GF.state(getPlayer()) end

-- Oyun hızı ayarı -> gerçek zamana göre kaç kat hızlı (1x, 5x, 20x, 40x).
local SPEED_FACTOR = { 1, 5, 20, 40 }
-- Testlerin oyun hızı: 4 = 40x (oyunun en hızlısı).
local TEST_SPEED = 4
-- Gerçek hız GameTime'ın çarpanı. Lua'daki setGameSpeed(n) yalnız düğmenin simgesini değiştirir, çarpanı
-- 1'e çeker (SpeedControls.SetCurrentGameSpeed); 5x/20x/40x'i düğmeye basmak (ButtonClicked) ayarlar.
-- Bu yüzden ikisi birlikte ayarlanır.
local function speedFactor() return getGameTime():getTrueMultiplier() end
local function setSpeed(n)
    setGameSpeed(n)
    if n > 0 then getGameTime():setMultiplier(SPEED_FACTOR[n] or 1) end
end

local function sq(x, y, z) return getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z)) end

local function dist(a, b)
    return math.sqrt((a:getX() - b:getX()) ^ 2 + (a:getY() - b:getY()) ^ 2)
end

-- Dışarıda, binasız, boş ve zemini olan kare.
local function openSquare(s)
    return s and s:getBuilding() == nil and s:isOutside() and s:TreatAsSolidFloor() and s:isFree(false)
        and s:getDeadBodys():size() == 0
end

-- Merkezden minR..maxR uzaklıkta, koşula uyan ilk kare (yakından uzağa).
local function findSquare(cx, cy, z, minR, maxR, fn)
    for r = minR, maxR do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local s = sq(cx + dx, cy + dy, z)
                    if s and fn(s) then return s end
                end
            end
        end
    end
    return nil
end

local function noBuildingWithin(cx, cy, z, r)
    for x = cx - r, cx + r do
        for y = cy - r, cy + r do
            local s = sq(x, y, z)
            if s and s:getBuilding() then return false end
        end
    end
    return true
end

local function realZombiesWithin(center, r)
    local n = 0
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= GF.npc and not z:isDead() and not z:getModData().WPTest and dist(z, center) <= r then n = n + 1 end
    end
    return n
end

-- ---------------------------------------------------------------- test ortamı (her testten sonra temizlenir)

local ctx = nil

local function newCtx()
    return { zombies = {}, corpses = {}, blood = {}, items = {}, fires = {}, cleanups = {} }
end

local function spawnZombie(s, passive)
    local list = addZombiesInOutfit(s:getX(), s:getY(), s:getZ(), 1, nil, 50)
    local z = list and list:size() > 0 and list:get(0)
    if not z then error("could not spawn a zombie") end
    z:getModData().WPTest = true
    if passive then z:setUseless(true) end
    table.insert(ctx.zombies, z)
    return z
end

local function addCorpse(s)
    local body = createRandomDeadBody(s, 0)
    if not body then error("could not create a corpse") end
    table.insert(ctx.corpses, body)
    return body
end

local function addBlood(s)
    addBloodSplat(s, 15)
    table.insert(ctx.blood, s)
end

local function corpseGone(body)
    return body:getSquare() == nil or not body:getSquare():getDeadBodys():contains(body)
end

local function dropItem(s, fullType)
    local item = instanceItem(fullType)
    local obj = s:AddWorldInventoryItem(item, 0.5, 0.5, 0)
    table.insert(ctx.items, { sq = s, item = item })
    return item, obj
end

local function onCleanup(fn) table.insert(ctx.cleanups, fn) end

local function cleanup()
    if not ctx then return end
    for i = #ctx.cleanups, 1, -1 do pcall(ctx.cleanups[i]) end
    for _, z in ipairs(ctx.zombies) do
        pcall(function()
            if not z:isDead() then
                z:removeFromWorld()
                z:removeFromSquare()
            end
        end)
    end
    -- Test zombilerinin cesetleri ve testin koyduğu cesetler.
    for _, body in ipairs(ctx.corpses) do
        pcall(function() if body:getSquare() then body:getSquare():removeCorpse(body, false) end end)
    end
    for _, z in ipairs(ctx.zombies) do
        pcall(function()
            local s = z:getSquare() or z:getCurrentSquare()
            if not s then return end
            for x = s:getX() - 2, s:getX() + 2 do
                for y = s:getY() - 2, s:getY() + 2 do
                    local t = sq(x, y, s:getZ())
                    local bodies = t and t:getDeadBodys()
                    if bodies then
                        for i = bodies:size() - 1, 0, -1 do
                            local b = bodies:get(i)
                            if b:getModData().WPTest or ctx.newBody(b) then t:removeCorpse(b, false) end
                        end
                    end
                end
            end
        end)
    end
    for _, s in ipairs(ctx.blood) do pcall(function() s:removeBlood(false, false) end) end
    for _, e in ipairs(ctx.items) do
        pcall(function()
            local w = e.item:getWorldItem()
            if w and w:getSquare() then
                w:getSquare():transmitRemoveItemFromSquare(w)
                w:removeFromWorld()
                w:removeFromSquare()
            elseif e.item:getContainer() then
                e.item:getContainer():Remove(e.item)
            end
        end)
    end
    for _, f in ipairs(ctx.fires) do
        pcall(function() if SCampfireSystem and SCampfireSystem.instance then SCampfireSystem.instance:removeCampfire(f) end end)
        -- Ateşten etrafa sıçramış yangın varsa söndürülür.
        local fx, fy, fz = f.x or 0, f.y or 0, f.z or 0
        for x = fx - 8, fx + 8 do
            for y = fy - 8, fy + 8 do
                local s = sq(x, y, fz)
                if s then pcall(function() s:stopFire() end) end
            end
        end
    end
    ctx = nil
end

-- Emily'yi karakterin yanına, verilen moda koyar.
local function emilyHere(mode)
    local p, n = player(), npc()
    local s = findSquare(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), 1, 3, function(t)
        return t:TreatAsSolidFloor() and t:isFree(false) and not p:getCurrentSquare():isBlockedTo(t)
    end) or p:getCurrentSquare()
    GF.move.placeAt(n, s)
    GF.command(p, mode)
end

local function setHome(s)
    local st = state()
    st.mode = "home"
    st.hx, st.hy, st.hz = s:getX() + 0.5, s:getY() + 0.5, s:getZ()
end

local function setTask(task) GF.chores.setTask(player(), task) end

-- Kulübe testleri için: karakterin içinde olduğu bina, bir dış kapısı, kapının 2-3 kare dışında ceset yeri.
-- ---------------------------------------------------------------- test yerleri
-- Konuma bağlı testler için başlangıç noktasının SITE_RADIUS karesi bir kez taranır:
--   open: etrafında 15 kare bina olmayan, açık havada boş kare (başlangıca en yakın)
--   house: dışarı kapısı olan en yakın binanın kapı içi karesi
-- Uygun yerde değilsen test seni oraya ışınlar; her testten sonra başlangıç yerine dönersin.
local SITE_RADIUS = 70
local OPEN_CLEAR = 15

local function doorObject(s)
    local objects = s:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then return o end
    end
    return nil
end

local function findSites()
    if T.sites then return T.sites end
    local st = T.start
    local cx, cy, z = math.floor(st.x), math.floor(st.y), math.floor(st.z)
    local R = SITE_RADIUS
    local W = 2 * R + 1
    local cell = getCell()
    -- Her kareye en yakın binaya (ya da yüklenmemiş kareye) uzaklık: binalardan başlayan genişleme.
    local dist, queue, head = {}, {}, 1
    local house, houseD
    for x = cx - R, cx + R do
        for y = cy - R, cy + R do
            local s = cell:getGridSquare(x, y, z)
            local b = s and s:getBuilding()
            if not s or b then
                local i = (x - cx + R) * W + (y - cy + R)
                dist[i] = 0
                queue[#queue + 1] = i
            end
            if b then
                local door = doorObject(s)
                if door then
                    local other = door:getNorth() and cell:getGridSquare(x, y - 1, z) or cell:getGridSquare(x - 1, y, z)
                    if other and other:getBuilding() == nil then
                        local d = (x - cx) ^ 2 + (y - cy) ^ 2
                        if not houseD or d < houseD then house, houseD = s, d end
                    end
                end
            end
        end
    end
    while queue[head] do
        local i = queue[head]
        head = head + 1
        local ix, iy = math.floor(i / W), i % W
        local d = dist[i] + 1
        for dx = -1, 1 do
            for dy = -1, 1 do
                local nx, ny = ix + dx, iy + dy
                if nx >= 0 and nx < W and ny >= 0 and ny < W then
                    local j = nx * W + ny
                    if not dist[j] then
                        dist[j] = d
                        queue[#queue + 1] = j
                    end
                end
            end
        end
    end
    local open, openD
    local inner = R - OPEN_CLEAR
    for x = cx - inner, cx + inner do
        for y = cy - inner, cy + inner do
            local i = (x - cx + R) * W + (y - cy + R)
            if (dist[i] or 999) > OPEN_CLEAR then
                local d = (x - cx) ^ 2 + (y - cy) ^ 2
                if not openD or d < openD then
                    local s = cell:getGridSquare(x, y, z)
                    if openSquare(s) then open, openD = s, d end
                end
            end
        end
    end
    T.sites = { open = open, house = house }
    out("sites: open %s, house %s", open and (open:getX() .. "," .. open:getY()) or "none",
        house and (house:getX() .. "," .. house:getY()) or "none")
    return T.sites
end

local function moveTo(s)
    player():teleportTo(s:getX() + 0.5, s:getY() + 0.5, s:getZ())
    wait(1500)
end

local function cabinSetup()
    local p = player()
    local here = p:getCurrentSquare()
    if not here then skip("you have no square") end
    -- Emily'nin kullandığı hesapla: oyun binası ya da kendi yaptığın kapalı kulübe.
    local a = GF.chores.homeArea({ hx = here:getX() + 0.5, hy = here:getY() + 0.5, hz = here:getZ() })
    if not a.enclosed then
        local site = findSites().house
        if not site then skip("no building with a door to the outside within 70 tiles of where you started") end
        moveTo(site)
        here = p:getCurrentSquare()
        a = GF.chores.homeArea({ hx = here:getX() + 0.5, hy = here:getY() + 0.5, hz = here:getZ() })
        if not a.enclosed then skip("the house found at " .. here:getX() .. "," .. here:getY() .. " is not recognised as enclosed") end
    end
    local z = here:getZ()
    local doors = {}
    for _, door in ipairs(a.doors or {}) do
        local s = door:getSquare()
        local other = s and (door:getNorth() and sq(s:getX(), s:getY() - 1, z) or sq(s:getX() - 1, s:getY(), z))
        if s and other then
            local sIn = GF.chores.insideHome(a, s)
            if sIn ~= GF.chores.insideHome(a, other) then
                table.insert(doors, { door = door, inside = sIn and s or other, outside = sIn and other or s })
            end
        end
    end
    if #doors == 0 then skip("this building has no door to the outside on this floor") end
    local isIn = function(x) return x ~= nil and GF.chores.insideHome(a, x) end
    local d = doors[1]
    local ox, oy = d.outside:getX() - d.inside:getX(), d.outside:getY() - d.inside:getY()
    local corpseSq = sq(d.outside:getX() + ox * 2, d.outside:getY() + oy * 2, z)
    local outdoor = function(s) return openSquare(s) and not isIn(s) end
    if not outdoor(corpseSq) then
        corpseSq = findSquare(d.outside:getX(), d.outside:getY(), z, 1, 3, outdoor)
    end
    if not corpseSq then skip("no free outdoor square next to the door") end
    local insideSq = findSquare(here:getX(), here:getY(), z, 2, 6, function(s)
        return isIn(s) and s:isFree(false) and s:getDeadBodys():size() == 0
    end)
    local wasOpen = d.door:IsOpen()
    onCleanup(function() if d.door:IsOpen() ~= wasOpen then d.door:ToggleDoorSilent() end end)
    return { isIn = isIn, door = d.door, doorIn = d.inside, doorOut = d.outside, corpseSq = corpseSq,
             insideSq = insideSq, home = here }
end

local function setDoor(door, open)
    if door:IsOpen() ~= open then door:ToggleDoorSilent() end
end

-- Karakteri ev alanının dışına (25+ kare) götürür; test sonunda geri gelir.
local function sendPlayerAway(from)
    local p = player()
    local s = findSquare(from:getX(), from:getY(), from:getZ(), 26, 40, openSquare)
    if not s then skip("no free square 26-40 tiles away to send you to") end
    p:teleportTo(s:getX() + 0.5, s:getY() + 0.5, s:getZ())
    return s
end

local function openArea()
    local p = player()
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    if not noBuildingWithin(px, py, pz, OPEN_CLEAR) or not openSquare(p:getCurrentSquare()) then
        local site = findSites().open
        if not site then skip("no open spot (no building within 15 tiles) within 70 tiles of where you started") end
        moveTo(site)
    end
    return p:getCurrentSquare()
end

-- ---------------------------------------------------------------- testler

local tests = {}
-- "Diğer özellikler" (mod) testleri Wilderness Progression'ı dener; o mod kurulu değilse atlanır.
local function wildernessLoaded()
    return getScriptManager():FindItem("WP.Arrow") ~= nil
end

local function test(group, name, fn, opts)
    if group == "mod" then
        local inner = fn
        fn = function(t)
            if not wildernessLoaded() then skip("Wilderness Progression is not loaded") end
            return inner(t)
        end
    end
    local def = { group = group, name = name, fn = fn }
    for k, v in pairs(opts or {}) do def[k] = v end
    table.insert(tests, def)
end

local function needEmily()
    if not npc() or npc():isDead() or not state() or state().dead then skip("Emily is not around (dead or not spawned)") end
end

-- Emily: temel ------------------------------------------------------------

test("emily", "Emily exists and is alive", function(t)
    needEmily()
    t.check(npc():getModData().WPCompanion == true, "npc is not marked as companion")
    t.check(npc():getCurrentSquare() ~= nil, "npc has no square")
end)

test("emily", "speech bubble and barks don't error", function(t)
    needEmily()
    local ok, err = pcall(WP.npcSay, npc(), "test")
    t.check(ok, "npcSay: " .. tostring(err))
    ok, err = pcall(WP.GFBark, npc(), "Follow")
    t.check(ok, "GFBark: " .. tostring(err))
    ok, err = pcall(WP.GFTalk, player(), true)
    t.check(ok, "GFTalk: " .. tostring(err))
end)

test("emily", "commands change mode", function(t)
    needEmily()
    GF.command(player(), "wait")
    t.check(state().mode == "wait", "wait: mode " .. tostring(state().mode))
    GF.command(player(), "home")
    t.check(state().mode == "home" and state().hx ~= nil, "home: mode " .. tostring(state().mode))
    GF.command(player(), "follow")
    t.check(state().mode == "follow", "follow: mode " .. tostring(state().mode))
end)

test("emily", "stands back up when she becomes a crawler", function(t)
    needEmily()
    emilyHere("follow")
    npc():setBecomeCrawler(true)
    pcall(function() if not npc():isCrawling() then npc():toggleCrawling() end end)
    -- Yere düşünce oyunun kalkma animasyonu bozulmasın diye 5 oyun saniyesi beklenir (WP_Companion transit).
    local ok = waitUntil(function() return not npc():isCrawling() and not npc():isBecomeCrawler() end, 9000)
    local n = npc()
    t.check(ok, string.format("still crawling after 9 s (crawling %s, becomeCrawler %s, canWalk %s, onFloor %s, state %s)",
        tostring(n:isCrawling()), tostring(n:isBecomeCrawler()), tostring(n:isCanWalk()), tostring(n:isOnFloor()),
        tostring(n:getCurrentState())))
end)

test("emily", "faces you while idle", function(t)
    needEmily()
    emilyHere("follow")
    -- Yavaşça döner ve arada etrafa bakar; 8 sn içinde sana dönmüş olmalı.
    local cos = -1
    waitUntil(function()
        local fwd = npc():getForwardDirection()
        local dx, dy = player():getX() - npc():getX(), player():getY() - npc():getY()
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 0.3 then return true end
        cos = (fwd:getX() * dx + fwd:getY() * dy) / len
        return cos > 0.8
    end, 12000)
    t.check(cos > 0.8, string.format("not facing you (cos %.2f)", cos))
end)

test("emily", "sits on a seat like you do and stands up in front of it", function(t)
    needEmily()
    local here = player():getCurrentSquare()
    local a = GF.chores.homeArea({ hx = here:getX() + 0.5, hy = here:getY() + 0.5, hz = here:getZ() })
    if not a.enclosed then
        local site = findSites().house
        if not site then skip("no house within 70 tiles") end
        moveTo(site)
    end
    emilyHere("home")
    setHome(player():getCurrentSquare())
    setTask("rest")
    local b = GF.brain
    GF.brainTry("seat")
    if not waitUntil(function() return b.cur == "seat" end, 4000) then skip("no free seat in this house") end
    t.check(waitUntil(function() return b.cur == "seat" and b.data.phase == "seated" end, 20000),
        "never sat down (phase " .. tostring(b.data.phase) .. ")")
    if b.cur ~= "seat" then return end
    local seatSq, sp = b.data.seat:getSquare(), b.data.spot
    t.check(math.abs(npc():getX() - sp.sx) < 0.15 and math.abs(npc():getY() - sp.sy) < 0.15,
        string.format("not at the seat position (%.2f,%.2f vs %.2f,%.2f)", npc():getX(), npc():getY(), sp.sx, sp.sy))
    wait(1000)
    GF.command(player(), "follow")
    t.check(waitUntil(function() return npc():getVariableString("WPPose") == "standup" end, 2000), "did not play the stand-up animation")
    t.check(waitUntil(function() return b.cur ~= "seat" end, 4000), "stuck standing up")
    -- Kare bilgisi bir sonraki güncellemede yenilenir.
    wait(500)
    local s = npc():getCurrentSquare()
    t.check(s ~= nil and s ~= seatSq and s:isFree(false), "stood up inside the furniture")
end)

test("emily", "reads sitting in a seat, book in the left hand like you hold it", function(t)
    needEmily()
    local here = player():getCurrentSquare()
    local a = GF.chores.homeArea({ hx = here:getX() + 0.5, hy = here:getY() + 0.5, hz = here:getZ() })
    if not a.enclosed then
        local site = findSites().house
        if not site then skip("no house within 70 tiles") end
        moveTo(site)
    end
    emilyHere("home")
    setHome(player():getCurrentSquare())
    setTask("rest")
    local b = GF.brain
    GF.brainTry("read")
    if not waitUntil(function() return b.cur == "seat" or b.cur == "activity" end, 4000) then skip("she did not start reading") end
    if b.cur ~= "seat" then skip("no free seat in this house (she reads standing)") end
    t.check(waitUntil(function() return npc():getVariableString("WPPose") == "sat_read" end, 20000),
        "never read sitting down (state " .. tostring(b.cur) .. ", phase " .. tostring(b.data.phase) .. ")")
    local l, r = npc():getSecondaryHandItem(), npc():getPrimaryHandItem()
    t.check(l ~= nil and l:getFullType() == "WP.BookProp", "no book in her left hand: " .. tostring(l and l:getFullType()))
    t.check(r == nil, "something in her right hand: " .. tostring(r and r:getFullType()))
    GF.command(player(), "follow")
    t.check(waitUntil(function() return b.cur ~= "seat" end, 4000), "stuck standing up")
    t.check(npc():getSecondaryHandItem() == nil, "still holding the book")
end)

-- Titreme (suntrip): okurken elindeki kitap yanıp sönüyordu. 1x hızda 12 oyun saniyesi her karede bakılır:
-- kitap elinden düşüyor mu, ele yeniden veriliyor mu (GF.propSets), model yeniden kuruluyor mu (temizlik,
-- GF.cleanLookCount; ya da modelin kendisi değişiyor mu).
test("emily", "reading: the book stays steady in her hand (no flicker)", function(t)
    needEmily()
    local here = player():getCurrentSquare()
    local a = GF.chores.homeArea({ hx = here:getX() + 0.5, hy = here:getY() + 0.5, hz = here:getZ() })
    if not a.enclosed then
        local site = findSites().house
        if not site then skip("no house within 70 tiles") end
        moveTo(site)
    end
    emilyHere("home")
    setHome(player():getCurrentSquare())
    setTask("rest")
    local b = GF.brain
    GF.brainTry("read")
    if not waitUntil(function() return b.cur == "seat" or b.cur == "activity" end, 4000) then skip("she did not start reading") end
    -- Yerine test hızında yürür; ölçüm 1x hızda yapılır.
    if not waitUntil(function() return GF.holdingProp(npc()) end, 40000) then
        local l = npc():getSecondaryHandItem()
        local held = l and GF.PROP_TYPES[l:getFullType()]
        -- Yerine hâlâ yürüyorsa titremeyle ilgisi yok (yürüyüşü başka testler ölçer); kitap elindeyken
        -- holdingProp "yok" diyorsa hata.
        if not held and b.data.phase == "go" then skip("still walking to her reading spot after 40 s") end
        t.check(false, "never took the book (state " .. tostring(b.cur) .. ", phase " .. tostring(b.data.phase)
            .. ", left hand " .. tostring(l and l:getFullType()) .. ")")
        return
    end
    setSpeed(1)
    local where = b.cur
    -- Kan / yara varsa temizlik eşyayı bırakınca yapılır; ölçüm sırasında olsaydı yapılacak miydi, onu da yazar.
    local okV, blood, marks = pcall(function()
        local v = npc():getHumanVisual()
        return v:getTotalBlood(), v:getBodyVisuals():size()
    end)
    local sets0, cleans0 = GF.propSets or 0, GF.cleanLookCount or 0
    local okM, model0 = pcall(function() return npc():getModelInstance() end)
    local frames, empty, rebuilt = 0, 0, 0
    local model = okM and model0 or nil
    local untilT = now() + 12000
    repeat
        frames = frames + 1
        if not GF.holdingProp(npc()) then empty = empty + 1 end
        local ok, m = pcall(function() return npc():getModelInstance() end)
        if ok and model ~= nil and m ~= model then
            rebuilt = rebuilt + 1
            model = m
        end
        coroutine.yield()
    until now() >= untilT or b.cur ~= where
    t.info(string.format("reading (%s) for %d frames: book missing %d, put in her hand again %d, cleanups %d, model rebuilt %d%s; blood %s, wounds %s",
        where, frames, empty, (GF.propSets or 0) - sets0, (GF.cleanLookCount or 0) - cleans0, rebuilt,
        model0 == nil and " (model not readable)" or "", okV and string.format("%.2f", blood) or "?", okV and tostring(marks) or "?"))
    t.check(b.cur == where, "stopped reading during the measurement (now " .. tostring(b.cur) .. ")")
    t.check(empty == 0, "the book was missing from her hand on " .. empty .. " frames")
    t.check((GF.propSets or 0) - sets0 == 0, "the book was put back in her hand " .. ((GF.propSets or 0) - sets0) .. " times")
    t.check((GF.cleanLookCount or 0) - cleans0 == 0, "her model was rebuilt by the blood cleanup while she held the book")
    t.check(rebuilt == 0, "her model was rebuilt " .. rebuilt .. " times while she held the book")
    GF.command(player(), "follow")
    waitUntil(function() return b.cur ~= "seat" and b.cur ~= "activity" end, 4000)
end, { keepSpeed = true })

test("emily", "sleeps in a bed if there is one, else a seat, a sleeping bag or the floor", function(t)
    needEmily()
    local here = player():getCurrentSquare()
    local a = GF.chores.homeArea({ hx = here:getX() + 0.5, hy = here:getY() + 0.5, hz = here:getZ() })
    if not a.enclosed then
        local site = findSites().house
        if not site then skip("no house within 70 tiles") end
        moveTo(site)
    end
    emilyHere("home")
    setHome(player():getCurrentSquare())
    setTask("rest")
    local b = GF.brain
    GF.brainTry("sleep")
    local SLEEP = { bed_sleep = "bed", sat_sleep = "seat", sleep = "floor / sleeping bag" }
    local where
    t.check(waitUntil(function()
        where = SLEEP[npc():getVariableString("WPPose")]
        return where ~= nil
    end, 25000), "never fell asleep (state " .. tostring(b.cur) .. ", phase " .. tostring(b.data.phase) .. ")")
    if where then t.info("sleeps in: " .. where) end
    wait(1500)
    GF.command(player(), "follow")
    t.check(waitUntil(function() return b.cur ~= "bed" and b.cur ~= "seat" and npc():getVariableString("WPPose") ~= "sleep" end, 4000),
        "did not get up when called")
    wait(500)
    local s = npc():getCurrentSquare()
    t.check(s ~= nil and s:isFree(false), "got up inside the furniture")
end)

-- 1x hızda ölçülür: 40x'te "3 oyun saniyesi" gerçekte birkaç kare ediyor, ölçüm anlamsız çıkıyordu.
test("emily", "walks and runs (measures speed of each gait)", function(t)
    needEmily()
    setSpeed(1)
    local start = openArea()
    GF.testHold = true
    onCleanup(function()
        GF.testHold = false
        GF.move.setGait(npc(), "walk")
    end)
    local speeds = {}
    for _, gait in ipairs({ "walk", "run", "sneak" }) do
        local from = findSquare(start:getX(), start:getY(), start:getZ(), 2, 3, openSquare)
        local to = from and findSquare(from:getX(), from:getY(), from:getZ(), 14, 16, openSquare)
        if not to then skip("no free outdoor squares for the walk") end
        GF.move.placeAt(npc(), from)
        GF.move.setPose(npc(), "none", nil, now())
        GF.move.setGait(npc(), gait)
        wait(500)
        GF.move.pathTo(npc(), to:getX() + 0.5, to:getY() + 0.5, to:getZ(), now())
        -- Yola koyulmasını bekle, sonra 3 oyun saniyesi ölç.
        wait(1500)
        local x0, y0, t0 = npc():getX(), npc():getY(), now()
        wait(3000)
        local moved = math.sqrt((npc():getX() - x0) ^ 2 + (npc():getY() - y0) ^ 2)
        speeds[gait] = moved / ((now() - t0) / 1000)
        GF.move.stopMoving(npc())
    end
    t.info(string.format("speed tiles/s: walk %.2f, run %.2f, sneak %.2f", speeds.walk, speeds.run, speeds.sneak))
    t.check(speeds.walk >= 0.6, string.format("walk too slow: %.2f tiles/s", speeds.walk))
    t.check(speeds.run >= speeds.walk, string.format("run (%.2f) not faster than walk (%.2f)", speeds.run, speeds.walk))
    t.check(speeds.sneak >= 0.3, string.format("sneak too slow: %.2f tiles/s", speeds.sneak))
end, { keepSpeed = true })

-- Emily: takip ------------------------------------------------------------

test("emily", "follows you when you walk 8 tiles", function(t)
    needEmily()
    local p = player()
    local start = p:getCurrentSquare()
    emilyHere("follow")
    wait(1000)
    local s = findSquare(start:getX(), start:getY(), start:getZ(), 8, 10, function(x)
        return x:TreatAsSolidFloor() and x:isFree(false) and x:getBuilding() == start:getBuilding()
    end)
    if not s then skip("no free square 8-10 tiles away") end
    p:teleportTo(s:getX() + 0.5, s:getY() + 0.5, s:getZ())
    onCleanup(function() p:teleportTo(start:getX() + 0.5, start:getY() + 0.5, start:getZ()) end)
    t.check(waitUntil(function() return dist(npc(), p) <= 3.5 end, 20000),
        string.format("still %.1f tiles away after 20 s", dist(npc(), p)))
end)

test("emily", "teleports to you when 30+ tiles behind, then keeps following", function(t)
    needEmily()
    local p = player()
    local start = p:getCurrentSquare()
    emilyHere("follow")
    wait(1000)
    local far = findSquare(start:getX(), start:getY(), start:getZ(), 30, 40, openSquare)
    if not far then skip("no free outdoor square 30-40 tiles away") end
    p:teleportTo(far:getX() + 0.5, far:getY() + 0.5, far:getZ())
    onCleanup(function() p:teleportTo(start:getX() + 0.5, start:getY() + 0.5, start:getZ()) end)
    t.check(waitUntil(function() return dist(npc(), p) <= 4 end, 5000), "did not teleport to you within 5 s")
    local next = findSquare(far:getX(), far:getY(), far:getZ(), 6, 8, openSquare)
    if not next then skip("no free outdoor square 6-8 tiles further") end
    p:teleportTo(next:getX() + 0.5, next:getY() + 0.5, next:getZ())
    t.check(waitUntil(function() return dist(npc(), p) <= 3.5 end, 20000),
        string.format("after the teleport she did not follow: %.1f tiles away after 20 s", dist(npc(), p)))
end)

-- Emily: merdiven, vault, vuruş -------------------------------------------
-- Oyuncular: "polis karakolunda 2. kata çıktım, Emily hiç gelmedi"; "uyandım, alt kattan konuşuyor, yukarıdan
-- aşağı düşüyor". Testler Emily'nin katını (z) saniye saniye yazar: ondalıklı z merdivende yürüdüğünü,
-- tam sayıya atlama ışınlandığını, aşağı inen z düştüğünü gösterir.
local Probe = {}

-- Yakındaki bir binada merdiven: merdivenin dibinde boş bir kare (z) ve üst katta merdivene yakın boş bir kare (z+1).
function Probe.stairs(p, r)
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local best, bestD
    for x = px - r, px + r do
        for y = py - r, py + r do
            local s = sq(x, y, pz)
            local d = (x - px) ^ 2 + (y - py) ^ 2
            if s and s:HasStairs() and s:getBuilding() and (not bestD or d < bestD) then
                local b = s:getBuilding()
                local top = findSquare(x, y, pz + 1, 1, 3, function(q)
                    return q:TreatAsSolidFloor() and not q:HasStairs() and q:isFree(false) and q:getBuilding() ~= nil
                end)
                local bottom = findSquare(x, y, pz, 1, 3, function(q)
                    return q:TreatAsSolidFloor() and not q:HasStairs() and q:isFree(false) and q:getBuilding() == b
                end)
                if top and bottom then best, bestD = { stair = s, top = top, bottom = bottom }, d end
            end
        end
    end
    return best
end

-- n saniye boyunca Emily'nin katı; ilk kez wantZ katına vardığı saniye; sondan kaç saniyedir o katta.
function Probe.floors(n, wantZ)
    local log, reachedAt, held = {}, nil, 0
    for i = 1, n do
        wait(1000)
        local z = npc():getZ()
        table.insert(log, string.format("%.2f", z))
        local on = math.floor(z + 0.01) == wantZ
        if on and not reachedAt then reachedAt = i end
        held = on and held + 1 or 0
    end
    return table.concat(log, " "), reachedAt, held
end

-- Yakında merdivenli bina yoksa bilinen bir binaya gidilir (Muldraugh, ilk test kaydında hatanın çıktığı yer).
Probe.KNOWN_STAIRS = { x = 10679, y = 10311, z = 0 }

function Probe.goUp(t)
    local p = player()
    local st = Probe.stairs(p, 45)
    if not st then
        local k = Probe.KNOWN_STAIRS
        -- Geri dönülmez: temizlik adımı bölgenin yüklenmesini bekleyemiyor, uzak dönüşte Emily kayboluyordu.
        -- Sonraki testler (ve test kaydının sonraki koşusu) buradan sürer.
        -- Emily oyuncuyla birlikte götürülür: eski yerde kalırsa o bölge boşaltılınca dünyadan siliniyordu.
        local n = npc()
        p:teleportTo(k.x + 0.5, k.y + 0.5, k.z)
        n:teleportTo(k.x + 0.5, k.y + 0.5, k.z)
        waitUntil(function()
            local s = sq(k.x, k.y, k.z)
            if s and npc() then GF.move.placeAt(npc(), s) end
            return s ~= nil and sq(k.x, k.y, k.z + 1) ~= nil
        end, 10000)
        wait(2000)
        if not npc() then error("Emily was lost on the way to the known stairs") end
        T.rebaseHere()
        st = Probe.stairs(p, 20)
    end
    if not st then skip("no building with stairs within 45 tiles, nor at the known spot") end
    t.info(string.format("stairs at %d,%d,%d; you go from %d,%d to %d,%d,%d", st.stair:getX(), st.stair:getY(),
        st.stair:getZ(), st.bottom:getX(), st.bottom:getY(), st.top:getX(), st.top:getY(), st.top:getZ()))
    moveTo(st.bottom)
    emilyHere("follow")
    wait(2000)
    p:teleportTo(st.top:getX() + 0.5, st.top:getY() + 0.5, st.top:getZ())
    return st
end

test("emily", "stairs: comes up to the next floor after you and stays there", function(t)
    needEmily()
    local st = Probe.goUp(t)
    local log, at, held = Probe.floors(25, st.top:getZ())
    t.info("her floor each second: " .. log)
    local n, p = npc(), player()
    t.check(at ~= nil, "never reached the upper floor in 25 s")
    t.check(held >= 8, string.format("did not stay upstairs: only the last %d s on your floor", held))
    t.check(math.floor(n:getZ() + 0.01) == st.top:getZ(),
        string.format("ended on floor %.2f, you are on %d", n:getZ(), st.top:getZ()))
    t.check(dist(n, p) <= 4.5, string.format("%.1f tiles from you at the end", dist(n, p)))
end)

test("emily", "stairs: comes back down after you", function(t)
    needEmily()
    local st = Probe.goUp(t)
    local _, at, held = Probe.floors(15, st.top:getZ())
    if held < 3 then skip("she did not stay upstairs first (see the 'comes up' test)") end
    local p = player()
    p:teleportTo(st.bottom:getX() + 0.5, st.bottom:getY() + 0.5, st.bottom:getZ())
    local log, down = Probe.floors(20, st.bottom:getZ())
    t.info("her floor each second: " .. log)
    t.check(down ~= nil, "never came back down in 20 s")
    t.check(dist(npc(), p) <= 4.5, string.format("%.1f tiles from you at the end", dist(npc(), p)))
end)

test("emily", "stairs: you sleep upstairs, she is still upstairs when you wake up", function(t)
    needEmily()
    local st = Probe.goUp(t)
    local _, at, held = Probe.floors(15, st.top:getZ())
    if held < 3 then skip("she did not stay upstairs first (see the 'comes up' test)") end
    local p = player()
    p:setAsleep(true)
    onCleanup(function() p:setAsleep(false) end)
    local log = Probe.floors(40, st.top:getZ())
    p:setAsleep(false)
    t.info("her floor each second while you sleep: " .. log)
    local log2 = Probe.floors(10, st.top:getZ())
    t.info("after you wake up: " .. log2)
    t.check(math.floor(npc():getZ() + 0.01) == st.top:getZ(),
        string.format("she is on floor %.2f, you are on %d", npc():getZ(), st.top:getZ()))
end)

-- Alçak çit: üstünden aşmanın ortasında zorla ayağa kaldırılınca (eski 2 sn kurtarma) animasyon vault'ta
-- kalıyordu. Şimdi en geç ~1 sn'de çıkmalı; menüdeki Sıfırla da çıkarmalı.
function Probe.fence(p, r)
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local best, bestD
    for x = px - r, px + r do
        for y = py - r, py + r do
            local s = sq(x, y, pz)
            local d = (x - px) ^ 2 + (y - py) ^ 2
            if s and (not bestD or d < bestD) then
                local props = s:getProperties()
                local other
                if props:has(IsoFlagType.HoppableN) then other = sq(x, y - 1, pz)
                elseif props:has(IsoFlagType.HoppableW) then other = sq(x - 1, y, pz) end
                if other and openSquare(s) and openSquare(other) then best, bestD = { a = s, b = other }, d end
            end
        end
    end
    return best
end

function Probe.climbAndBreak(t)
    local f = Probe.fence(player(), 45)
    if not f then skip("no low fence with open ground on both sides within 45 tiles") end
    moveTo(f.a)
    GF.testHold = true
    onCleanup(function() GF.testHold = false end)
    GF.move.placeAt(npc(), f.a)
    wait(500)
    GF.move.pathTo(npc(), f.b:getX() + 0.5, f.b:getY() + 0.5, f.b:getZ(), now())
    local climbing = waitUntil(function()
        local ok, st = pcall(function() return tostring(npc():getCurrentState()) end)
        return (ok and st and string.find(st, "ClimbOverFence", 1, true) ~= nil) or Probe.actionState() == "climbfence"
    end, 20000)
    if not climbing then skip("she did not start climbing the fence at " .. f.a:getX() .. "," .. f.a:getY()) end
    wait(300)
    npc():changeState(ZombieIdleState.instance())
    return f
end

function Probe.actionState()
    local ok, name = pcall(function() return npc():getActionStateName() end)
    return ok and tostring(name) or "?"
end

test("emily", "vault: animation does not stay stuck when the climb is cut short", function(t)
    needEmily()
    Probe.climbAndBreak(t)
    t.info("action state right after the cut: " .. Probe.actionState())
    local freed = waitUntil(function() return GF.CLIMB_DONE[Probe.actionState()] == nil end, 4000)
    t.check(freed, "animation still in " .. Probe.actionState() .. " after 4 s")
end)

test("emily", "vault: the menu Reset frees a stuck climb animation", function(t)
    needEmily()
    Probe.climbAndBreak(t)
    local before = Probe.actionState()
    t.info("action state before Reset: " .. before)
    if GF.CLIMB_DONE[before] == nil then skip("the animation was not stuck in a climb before Reset (" .. before .. ")") end
    GF.testHold = false
    GF.reset(player())
    -- Bekçi 1 sn sonra devreye girer; Sıfırla'yı ayrı ölçmek için 300 ms.
    local freed = waitUntil(function() return GF.CLIMB_DONE[Probe.actionState()] == nil end, 300)
    t.check(freed, "animation still in " .. Probe.actionState() .. " 0.3 s after Reset")
end)

-- Sen ona dönük vurunca vuruş ona değmez: OnWeaponHitCharacter onunla hiç gelmez, silah yıpranmaz.
test("emily", "your melee swing does not touch her", function(t)
    needEmily()
    local p = player()
    local start = openArea()
    emilyHere("wait")
    local bat = p:getInventory():AddItem("Base.BaseballBat")
    onCleanup(function()
        p:setPrimaryHandItem(nil)
        p:getInventory():Remove(bat)
    end)
    p:setPrimaryHandItem(bat)
    local hits, swings = 0, 0
    local function onHit(attacker, target) if target == npc() then hits = hits + 1 end end
    local function onSwing() swings = swings + 1 end
    Events.OnWeaponHitCharacter.Add(onHit)
    Events.OnWeaponSwing.Add(onSwing)
    onCleanup(function()
        Events.OnWeaponHitCharacter.Remove(onHit)
        Events.OnWeaponSwing.Remove(onSwing)
    end)
    local cond = bat:getCondition()
    for i = 1, 4 do
        -- Emily tam önünde, 0.7 kare.
        local fwd = p:getForwardDirection()
        GF.move.placeAt(npc(), start)
        npc():setX(p:getX() + fwd:getX() * 0.7)
        npc():setY(p:getY() + fwd:getY() * 0.7)
        wait(300)
        -- Oyunun saldırı tuşu yolu: hedefleri seçer (CombatManager.pressedAttack), sonra vuruş animasyonu başlar.
        local ok, err = pcall(function()
            p:setIsAiming(true)
            p:pressedAttack()
        end)
        if not ok and i == 1 then t.info("pressedAttack failed: " .. tostring(err)) end
        wait(1500)
        pcall(function() p:setIsAiming(false) end)
    end
    t.info(string.format("swings %d, hits on her %d, bat condition %d -> %d", swings, hits, cond, bat:getCondition()))
    if swings == 0 then skip("the test could not make you swing (DoAttack did nothing)") end
    t.check(hits == 0, string.format("your swing hit her %d times", hits))
end)

-- Emily: tepkiler (WP_CompanionHeart) -------------------------------------

test("emily", "heart: work kinds and jewelry kinds", function(t)
    local H = GF.heart
    if not H then skip("WP_CompanionHeart is not loaded") end
    t.check(H.KIND_OF.ISBuildAction == "Build", "build action not mapped")
    t.check(H.KIND_OF.ISMoveablesAction == "Dismantle", "moveables action not mapped")
    t.check(H.KIND_OF.ISInventoryTransferAction == nil, "moving items should not count as work")
    t.check(H.KIND_OF.ISRemoveSheetAction == nil, "taking a sheet down should not count as work")
    t.check(H.giftKind("Base.Ring_Left_RingFinger_Gold") == "ring", "ring kind")
    t.check(H.giftKind("Base.Necklace_Pearl") == "necklace", "necklace kind")
    t.check(H.giftKind("Base.Necklace_Teeth") == "weird", "teeth necklace kind")
    t.check(H.giftKind("Base.Necklace_DogTag") == "tag", "dog tag kind")
    t.check(H.giftKind("Base.Earring_Pearl") == "other", "earring kind")
    t.check(H.giftKind("Base.Earbuds") == nil, "earbuds are not jewelry")
    t.check(H.giftKind("Base.BellyButton_RingGold") == "other", "belly ring is not a finger ring")
    -- Her satır gerçekten çevrilmiş mi (eksik anahtar oyunda anahtarın kendisi olarak görünür).
    local missing = {}
    for kind, n in pairs(H.WORK_LINES) do
        for i = 1, n do
            local k = "IGUI_WP_GF_Work_" .. kind .. "_" .. i
            if getText(k) == k then table.insert(missing, k) end
        end
    end
    for kind, n in pairs(H.ARC_LINES) do
        for i = 1, n do
            local k = "IGUI_WP_GF_Arc_" .. kind .. "_" .. i
            if getText(k) == k then table.insert(missing, k) end
        end
    end
    for topic, list in pairs(H.GIFT_TALK) do
        for n, speakers in ipairs(list) do
            for i = 1, #speakers do
                local k = "IGUI_WP_GF_" .. topic .. "_" .. n .. "_" .. i
                if getText(k) == k then table.insert(missing, k) end
            end
        end
    end
    t.check(#missing == 0, "missing text: " .. table.concat(missing, ", ", 1, math.min(#missing, 5)))
end)

test("emily", "heart: being near her lowers panic", function(t)
    local p = player()
    local stats = p:getStats()
    local max = CharacterStat.PANIC:getMaximumValue()
    local was = stats:get(CharacterStat.PANIC)
    onCleanup(function() stats:set(CharacterStat.PANIC, was) end)
    stats:set(CharacterStat.PANIC, max * 0.5)
    GF.heart.comfort(p)
    local now = stats:get(CharacterStat.PANIC)
    t.info(string.format("panic %.2f -> %.2f (max %.2f)", max * 0.5, now, max))
    t.check(now < max * 0.5, "panic did not go down")
end)

test("emily", "heart: a ring gift is worn, counted and talked about", function(t)
    needEmily()
    local p = player()
    emilyHere("wait")
    local st = state()
    local before = st.gifts and st.gifts.ring or 0
    local ring = p:getInventory():AddItem("Base.Ring_Left_RingFinger_Gold")
    if not ring then skip("could not create a ring") end
    onCleanup(function()
        if st.gifts then st.gifts.ring = before end
        for i = #(st.outfit or {}), 1, -1 do
            if st.outfit[i].type == "Base.Ring_Left_RingFinger_Gold" and st.outfit[i].given then table.remove(st.outfit, i) end
        end
    end)
    local inMenu = false
    for _, it in ipairs(GF.heart.giftable(p)) do if it == ring then inMenu = true end end
    t.check(inMenu, "the ring is not offered in the gift menu")
    GF.heart.give(p, ring)
    t.check((st.gifts and st.gifts.ring or 0) == before + 1, "ring gift not counted")
    local worn = false
    for _, e in ipairs(st.outfit or {}) do if e.type == "Base.Ring_Left_RingFinger_Gold" then worn = true end end
    t.check(worn, "she is not wearing the ring")
    t.check(not p:getInventory():contains(ring), "the ring is still in your inventory")
    t.check(WP.GFTalkBusy and WP.GFTalkBusy(), "no conversation started")
end)

test("emily", "heart: first day, she says sorry on her first hit, then notices", function(t)
    needEmily()
    local st = state()
    local saved, kills = st.arc, st.kills
    onCleanup(function() st.arc, st.kills = saved, kills end)
    st.arc, st.kills = { started = true, seen = true, close = true }, 0
    GF.onStrike(st)
    t.check(st.arc.sorry == 1, "first hit was not counted")
    t.check(st.arc.realized == true, "no 'did I just say sorry' line queued")
    for i = 1, 4 do GF.onStrike(st) end
    t.check(st.arc.sorry == 3, "more than 3 sorry lines: " .. tostring(st.arc.sorry))
    st.kills = 5
    t.check(GF.onKill(st) == true, "5th kill did not get the arc line")
    t.check(st.arc.done == true, "arc did not end at the 5th kill")
end)

-- Emily: hız / görünürlük -------------------------------------------------

test("emily", "fast forward is not cut by Emily", function(t)
    needEmily()
    emilyHere("follow")
    if realZombiesWithin(player(), 30) > 0 then skip("real zombies within 30 tiles also stop fast forward") end
    setSpeed(3)
    wait(1000)
    t.check(getGameSpeed() == 3 and speedFactor() >= 20, string.format("game speed fell back to %s (x%.0f)",
        tostring(getGameSpeed()), speedFactor()))
end, { keepSpeed = true })

test("emily", "you don't count her as a visible zombie", function(t)
    needEmily()
    emilyHere("follow")
    if realZombiesWithin(player(), 30) > 0 then skip("real zombies within 30 tiles") end
    wait(1500)
    local ok, n = pcall(function() return player():getStats():getNumVisibleZombies() end)
    if not ok then skip("getNumVisibleZombies not available") end
    t.check(n == 0, "visible zombies: " .. tostring(n))
end)

test("emily", "she stays visible (not faded out)", function(t)
    needEmily()
    emilyHere("follow")
    wait(2000)
    local num = player():getPlayerNum()
    local ok, a = pcall(function() return npc():getAlpha(num) end)
    if not ok then skip("getAlpha not available") end
    -- Saydamlık oyuncunun o kareyi görüp görmediğine bağlı (WP_CompanionCalm); kalırsa sebebi görünsün.
    local okD, why = pcall(function()
        local s = npc():getCurrentSquare()
        return string.format("hour %d, her square seen %s, couldSee %s, target alpha %.2f, %.1f tiles from you, ghost %s",
            getGameTime():getHour(), tostring(s and s:isCanSee(num)), tostring(s and s:isCouldSee(num)),
            npc():getTargetAlpha(num), dist(npc(), player()), tostring(player():isGhostMode()))
    end)
    t.check(a > 0.5, string.format("alpha %.2f (%s)", a, okD and why or tostring(why)))
end)

-- Emily: dövüş ------------------------------------------------------------

-- Testlerde karakter görünmez: zombi sana hiç yönelmiyor, Emily de sana yönelmeyen zombiyi tehdit saymıyordu.
-- Bu testte görünür olursun (hasar almazsın); zombi oyundaki gibi sana gelir.
test("emily", "fights a zombie that comes at you", function(t)
    needEmily()
    -- Açık arazide: evde yapılınca zombi cama vurup takılıyordu.
    openArea()
    emilyHere("follow")
    player():setInvisible(false, true)
    onCleanup(function() player():setInvisible(true, true) end)
    local s = findSquare(math.floor(npc():getX()), math.floor(npc():getY()), math.floor(npc():getZ()), 3, 5, openSquare)
    if not s then skip("no free outdoor square 3-5 tiles from Emily") end
    local t0 = now()
    local z = spawnZombie(s, false)
    local hp = z:getHealth()
    local fought = waitUntil(function() return (GF.lastFight or 0) >= t0 and (z:isDead() or z:getHealth() < hp) end, 40000)
    t.check(fought, string.format("she did not hit it in 40 s (zombie targets you: %s, %.1f tiles from her)",
        tostring(z:getTarget() == player()), dist(npc(), z)))
end, { visible = true })

-- Emily: birlikte (WP_CompanionTogether) -----------------------------------
-- Lua animasyonun doğru göründüğünü bilemez: değişkenler, mesafe, bitiş ve geri dönüş kontrol edilir; görünüş için
-- test oynarken görüntü istenir (tools/wp_autotest.ps1 %TEMP%\WP_shots\<ad>.png kaydeder). 1x hızda koşar.
-- Yerler: açık alan (findSites().open); yatak ve koltuk için başlangıcın 60 karesindeki en yakın uygun yatak / koltuk.
local Together = {}

function Together.shot(name)
    local w = getFileWriter("WP_shot.txt", true, false)
    if w then
        w:write(name)
        w:close()
    end
end

-- Yatak / koltuk önündeki yerin karesi, bir kez aranır.
function Together.furnitureSite(which)
    Together.sites = Together.sites or {}
    if Together.sites[which] ~= nil then return Together.sites[which] or nil end
    local F = GF.together.furn
    local cx, cy, z = math.floor(T.start.x), math.floor(T.start.y), math.floor(T.start.z)
    local best, bd = false, nil
    for x = cx - 60, cx + 60 do
        for y = cy - 60, cy + 60 do
            local s = getCell():getGridSquare(x, y, z)
            local spot = nil
            if which == "bed" and F.bedAt(s) then spot = F.bedPlace(x, y, z) end
            if which == "couch" and F.couchAt(s) then spot = F.couchPlace(x, y, z) end
            if spot then
                local d = (x - cx) ^ 2 + (y - cy) ^ 2
                if not bd or d < bd then best, bd = getCell():getGridSquare(math.floor(spot.mx), math.floor(spot.my), z), d end
            end
        end
    end
    Together.sites[which] = best
    return best or nil
end

-- kind'i başlatır, oynamaya geçmesini bekler, oynarken mesafeyi ölçer, bitince her şeyin geri döndüğüne bakar.
-- o.hold: döngülülerde bu kadar oynayıp durdurulur; o.site: "bed" / "couch" (yoksa açık alan); o.check(t, c): ek kontrol.
function Together.run(t, kind, o)
    o = o or {}
    needEmily()
    local TG = GF.together
    local p = player()
    local site
    if o.site then
        site = Together.furnitureSite(o.site)
        if not site then skip("no " .. o.site .. " with a free spot next to it within 60 tiles of where you started") end
    else
        -- Hep aynı açık, aydınlık yer (görüntüler karşılaştırılabilsin; duvar, kutu önünü kesmesin).
        site = findSites().open
        if not site then skip("no open spot within 70 tiles of where you started") end
    end
    moveTo(site)
    if o.site then
        -- Evlerin içi / çevresi: yakındaki gerçek zombiler (test kaydında) kaldırılır, yoksa başlamaz.
        local list = getCell():getZombieList()
        for i = list:size() - 1, 0, -1 do
            local z = list:get(i)
            if z ~= GF.npc and not z:isDead() and not GF.isOtherCompanion(z) and dist(z, p) <= 12 then
                pcall(function() z:removeFromWorld(); z:removeFromSquare() end)
            end
        end
    end
    emilyHere("follow")
    local speedWas = getGameSpeed()
    setSpeed(o.speed or 1)
    local held = nil
    onCleanup(function()
        if TG.active() then TG.stop("test cleanup") end
        setSpeed(speedWas > 0 and speedWas or 2)
        if held then
            pcall(function()
                if p:getPrimaryHandItem() == held then p:setPrimaryHandItem(nil) end
                if p:getSecondaryHandItem() == held then p:setSecondaryHandItem(nil) end
                p:getInventory():Remove(held)
            end)
        end
    end)
    if o.equip then
        -- Elindeki eşya (iki elle tutulan) önce bırakılır, bitince geri takılır.
        held = p:getInventory():AddItem(o.equip)
        p:setPrimaryHandItem(held)
        p:setSecondaryHandItem(held)
    end
    wait(1500)
    -- Emily 2-3 kare ötedeyken başlar: yanına yürümesi de denenir.
    local free = function(q)
        return q:TreatAsSolidFloor() and q:isFree(false) and not p:getCurrentSquare():isBlockedTo(q)
    end
    local s = findSquare(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), 2, 3, o.site and free or openSquare)
    if s then GF.move.placeAt(npc(), s) end
    wait(500)
    t.check(TG.start(p, kind, o.pick) == true, "did not start: " .. tostring(TG.problem(p, kind)))
    t.check(waitUntil(function() local c = TG.current(); return c and c.phase == "play" end, 40000),
        "never got to playing (phase " .. tostring(TG.current() and TG.current().phase) .. ")")
    local c = TG.current()
    if not c then return end
    local k, pl = c.k, c.plan
    if o.site == "couch" then t.check(c.furn and c.furn.couch, "did not use the couch") end
    if o.site then
        local ps = p:getCurrentSquare()
        t.info(string.format("%s: you at %.2f,%.2f,%d, inside %s, building %s, %s", kind, p:getX(), p:getY(), p:getZ(),
            tostring(ps and not ps:isOutside()), tostring(ps and ps:getBuilding() ~= nil), tostring(c.furn and c.furn.what)))
    end
    if held then t.check(p:getPrimaryHandItem() == nil, "your weapon was still in your hands when it started") end
    -- Danslarda 0.5 sn'de emote bir kez yeniden başlatılır (donma düzeltmesi); kontrol ondan sonra.
    wait(700)
    t.check(waitUntil(function() return p:getVariableString("emote") == c.mine and p:getVariableBoolean("EmotePlaying") == true end, 2500),
        string.format("your animation is not playing (emote %s, playing %s)", tostring(p:getVariableString("emote")),
            tostring(p:getVariableBoolean("EmotePlaying"))))
    t.check(waitUntil(function() return npc():getVariableString("WPPose") == c.hers end, 2500),
        "her pose is " .. tostring(npc():getVariableString("WPPose")))
    -- Görüntü klibin ortasında (tek seferlikler) ya da döngü 3 sn oynamışken; uzun döngülerde bir de sonda.
    local hold = o.hold or 6000
    local name = "together_" .. kind .. ((c.furn and c.furn.couch) and "_couch" or "") .. (o.tag or "")
    local shots = { { at = c.playAt + (k.pair and 3000 or math.floor(k.ms * 0.5)), name = name } }
    if k.pair and hold >= 15000 then shots[2] = { at = c.playAt + hold - 1500, name = name .. "_late" } end
    local worst, n = 0, 0
    local untilT = now() + (k.pair and hold or (k.ms - 900))
    while now() < untilT and TG.active() do
        if shots[1] and now() >= shots[1].at then Together.shot(table.remove(shots, 1).name) end
        local dp = math.sqrt((p:getX() - pl.px) ^ 2 + (p:getY() - pl.py) ^ 2)
        local de = math.sqrt((npc():getX() - pl.ex) ^ 2 + (npc():getY() - pl.ey) ^ 2)
        worst = math.max(worst, dp, de)
        n = n + 1
        wait(250)
    end
    t.info(string.format("%s: you %s, her %s, %.2f tiles apart (target %.2f), worst drift %.3f over %d samples%s",
        kind, c.mine, c.hers, dist(p, npc()), k.gap or 0, worst, n, c.fi and (", " .. c.fi .. " move changes") or ""))
    t.check(worst < 0.08, string.format("drifted %.2f tiles off the spot while playing", worst))
    t.check((c.restarts or 0) == 0, "the game stopped your animation " .. tostring(c.restarts) .. " time(s)")
    if o.check then o.check(t, c) end
    if k.pair then
        t.check(TG.active(), "a looping one ended by itself")
        TG.stop("test")
    else
        t.check(waitUntil(function() return not TG.active() end, 4000), "did not end after its time")
    end
    wait(300)
    t.check(not TG.active(), "still active")
    if k.pair then
        t.info(string.format("%s: after the stop you stand %.2f tiles from her", kind, dist(p, npc())))
        if not c.furn then t.check(dist(p, npc()) > 0.05, "you were left standing inside each other") end
    end
    -- Bitince kendi hayatına döner (hemen bir el hareketi ya da oturma başlatabilir); birlikte pozu kalmamalı.
    local pose = npc():getVariableString("WPPose") or "none"
    t.check(string.sub(pose, 1, 3) ~= "pg_", "her together pose stayed on: " .. pose)
    t.check(p:isSolid(), "you were left non-solid")
    t.check(npc():isCollidable(), "she was left without collision")
    if k.pair then t.check(p:getVariableBoolean("EmotePlaying") ~= true, "your animation kept playing after the stop") end
    if held then
        t.check(waitUntil(function() return p:getPrimaryHandItem() == held end, 6000), "your weapon was not put back in your hands")
    end
end

-- Menü: Interact, her grup ve taş kağıt makas seçimi açılıyor, dilim sayısı doğru, çevirisi olmayan yazı yok.
test("emily", "together: interact menu opens every group", function(t)
    needEmily()
    local M, TG, p = GF.togetherMenu, GF.together, player()
    local menu = getPlayerRadialMenu(p:getPlayerNum())
    onCleanup(function() pcall(function() menu:removeFromUIManager() end) end)
    local function open(name, want, fn, ...)
        local ok, err = pcall(fn, ...)
        t.check(ok, name .. " did not open: " .. tostring(err))
        local slices = menu.slices or {}
        t.check(#slices == want, string.format("%s has %d slices, expected %d", name, #slices, want))
        for _, s in ipairs(slices) do
            local text = tostring(s.text)
            t.check(string.find(text, "IGUI_", 1, true) == nil, name .. " has an untranslated slice: " .. text)
        end
    end
    open("Interact", #TG.MENU + 1, M.show, p)
    for _, g in ipairs(TG.MENU) do open(g[1], #g[2] + 1, M.group, p, g[2]) end
    open("rock paper scissors", #TG.RPS + 2, M.rps, p)
end)

test("emily", "together: hug plays on both and ends cleanly", function(t) Together.run(t, "hug") end)
test("emily", "together: hug at double speed", function(t) Together.run(t, "hug", { speed = 2, tag = "_2x" }) end)
test("emily", "together: kiss puts your weapon away and back", function(t)
    Together.run(t, "kiss", { equip = "Base.BaseballBat" })
end)
test("emily", "together: handshake", function(t) Together.run(t, "shake") end)
test("emily", "together: fist bump", function(t) Together.run(t, "bump") end)
test("emily", "together: secret handshake", function(t) Together.run(t, "secret") end)
test("emily", "together: rock paper scissors shows a result", function(t)
    Together.run(t, "rps", { pick = "rock", check = function(t2, c)
        t2.check(c.result ~= nil, "no result was shown")
        t2.check(c.mine == "WPGF_RPS_rock", "you played " .. tostring(c.mine))
    end })
end)
test("emily", "together: slow dance turns and ends apart", function(t) Together.run(t, "dance", { hold = 22000 }) end)
test("emily", "together: slow dance from behind", function(t) Together.run(t, "dance2", { hold = 8000 }) end)
test("emily", "together: dance with a spin", function(t) Together.run(t, "dance3", { hold = 12000 }) end)
test("emily", "together: freestyle changes moves", function(t)
    Together.run(t, "free", { hold = 20000, check = function(t2, c)
        t2.check((c.fi or 0) >= 3, "only " .. tostring(c.fi) .. " move changes in 20 s")
        t2.check(npc():getVariableString("WPPose") == c.hers,
            "her move is " .. tostring(npc():getVariableString("WPPose")) .. ", yours " .. tostring(c.mine))
    end })
end)
test("emily", "together: sit together loops until stopped", function(t) Together.run(t, "sit", { hold = 12000 }) end)
test("emily", "together: rest your head in her lap", function(t) Together.run(t, "lapYou") end)
test("emily", "together: she rests in your lap", function(t) Together.run(t, "lapHer") end)
test("emily", "together: you give her a massage", function(t) Together.run(t, "massageHer") end)
test("emily", "together: she gives you a massage", function(t) Together.run(t, "massageYou", { hold = 12000 }) end)
test("emily", "together: freestyle at double speed", function(t)
    Together.run(t, "free", { speed = 2, hold = 20000, tag = "_2x", check = function(t2, c)
        t2.check((c.fi or 0) >= 3, "only " .. tostring(c.fi) .. " move changes in 20 s at 2x (game time)")
    end })
end)
test("emily", "together: sit together on a couch", function(t) Together.run(t, "sit", { site = "couch", hold = 20000 }) end)
test("emily", "together: rest your head in her lap on a couch", function(t) Together.run(t, "lapYou", { site = "couch" }) end)
test("emily", "together: cuddle in bed", function(t) Together.run(t, "bed", { site = "bed", hold = 17000 }) end)

-- Steam görselleri ("photo" grubu, "all" ile koşmaz): -Group photo. Karakter giydirilir (gerekirse erkek yapılır),
-- Emily gerekirse erkek (Daniel) olur, saat / hava ayarlanır, arayüz ve oyun içi konuşma gizlenir, yakınlaşılır;
-- görüntüler %TEMP%\WP_shots'a (seri kareler GIF için <ad>\f_000.png ...). Bitince her şey geri alınır.
local Photo = {}

Photo.LOOKS = {
    man = { female = false, skin = "MaleBody01", hair = "Fresh", beard = "BeardOnly", color = { 0.25, 0.16, 0.10 }, items = {
        { "Base.Tshirt_WhiteTINT", { 0.18, 0.26, 0.45 } }, { "Base.Trousers_Denim" }, { "Base.Socks_Ankle" },
        { "Base.Shoes_TrainerTINT", { 0.9, 0.9, 0.9 } } } },
    blond = { female = false, skin = "MaleBody01", hair = "LeftParting", beard = "", color = { 0.86, 0.70, 0.42 }, items = {
        { "Base.Tshirt_WhiteTINT", { 0.20, 0.36, 0.26 } }, { "Base.Trousers_Denim" }, { "Base.Socks_Ankle" },
        { "Base.Shoes_TrainerTINT", { 0.25, 0.20, 0.16 } } } },
    woman = { female = true, hair = "PonyTail", beard = "", color = { 0.25, 0.16, 0.10 }, items = {
        { "Base.Tshirt_WhiteTINT", { 0.62, 0.12, 0.18 } }, { "Base.Trousers_Denim" }, { "Base.Socks_Ankle" },
        { "Base.Shoes_TrainerTINT", { 0.9, 0.9, 0.9 } } } },
}

-- Doğada güzel yer: çimen zeminli, 1 kare çevresi boş ve ağaçsız, 4 karede çit / duvar, 6 karede bina olmayan,
-- 9 kare içinde en çok ağaç olan kare. Başlangıç ve çevresindeki 8 bölgeye (150 kare ötede) gidilip taranır;
-- en iyi iki yer (birbirinden 25 kare uzak) koordinat olarak saklanır: Photo.nature[1], [2] = { x, y, z, n }.
local function natureScan(cx, cy, z, R, found)
    local W = 2 * R + 1
    local tree, bad, fence, house = {}, {}, {}, {}
    local function grass(s)
        local f = s:getFloor()
        local spr = f and f:getSprite()
        local n = spr and spr:getName()
        return n and string.find(n, "natural", 1, true) ~= nil
    end
    local function fenced(s)
        local objs = s:getObjects()
        for k = 0, objs:size() - 1 do
            local spr = objs:get(k):getSprite()
            local n = spr and spr:getName()
            if n and (string.find(n, "fenc", 1, true) or string.find(n, "wall", 1, true) or string.find(n, "railing", 1, true)) then
                return true
            end
        end
        return false
    end
    local trees = 0
    for i = 0, W - 1 do
        for j = 0, W - 1 do
            local s = getCell():getGridSquare(cx - R + i, cy - R + j, z)
            local t, b, f, h = 0, 1, 0, 0
            if s then
                if s:getTree() then t = 1; trees = trees + 1 end
                if s:getBuilding() then h = 1 end
                if fenced(s) then f = 1 end
                if s:getBuilding() == nil and s:isOutside() and s:TreatAsSolidFloor() and s:isFree(false) and grass(s) then b = 0 end
            else
                h = 1
            end
            local k = i * W + j
            tree[k], bad[k], fence[k], house[k] = t, b, f, h
        end
    end
    local function prefix(a)
        local P, V = {}, W + 1
        for i = 0, W do
            for j = 0, W do
                if i == 0 or j == 0 then
                    P[i * V + j] = 0
                else
                    P[i * V + j] = a[(i - 1) * W + (j - 1)] + P[(i - 1) * V + j] + P[i * V + j - 1] - P[(i - 1) * V + j - 1]
                end
            end
        end
        return function(i, j, r)
            local i0, j0, i1, j1 = math.max(0, i - r), math.max(0, j - r), math.min(W - 1, i + r), math.min(W - 1, j + r)
            return P[(i1 + 1) * V + j1 + 1] - P[i0 * V + j1 + 1] - P[(i1 + 1) * V + j0] + P[i0 * V + j0]
        end
    end
    local T_, B_, F_, H_ = prefix(tree), prefix(bad), prefix(fence), prefix(house)
    local cands = 0
    for i = 9, W - 10 do
        for j = 9, W - 10 do
            if B_(i, j, 1) == 0 and T_(i, j, 1) == 0 and F_(i, j, 4) == 0 and H_(i, j, 6) == 0 then
                cands = cands + 1
                local n = T_(i, j, 9) + 0.3 * (25 - B_(i, j, 2))
                table.insert(found, { x = cx - R + i, y = cy - R + j, z = z, n = n })
            end
        end
    end
    out("photo scan around %d,%d: %d trees, %d candidates", cx, cy, trees, cands)
end

function Photo.natureSites()
    if Photo.nature then return Photo.nature end
    local p = player()
    local x0, y0, z = math.floor(T.start.x), math.floor(T.start.y), 0
    local found = {}
    local areas = { { 0, 0 }, { 150, 0 }, { -150, 0 }, { 0, 150 }, { 0, -150 }, { 150, 150 }, { -150, 150 }, { 150, -150 }, { -150, -150 } }
    for _, a in ipairs(areas) do
        p:teleportTo(x0 + a[1] + 0.5, y0 + a[2] + 0.5, z)
        waitUntil(function() return sq(x0 + a[1] + 40, y0 + a[2] + 40, z) ~= nil and sq(x0 + a[1] - 40, y0 + a[2] - 40, z) ~= nil end, 20000)
        wait(2000)
        natureScan(x0 + a[1], y0 + a[2], z, 60, found)
    end
    table.sort(found, function(a, b) return a.n > b.n end)
    local list = {}
    for _, c in ipairs(found) do
        local far = true
        for _, o in ipairs(list) do
            if math.abs(o.x - c.x) + math.abs(o.y - c.y) < 25 then far = false end
        end
        if far then
            table.insert(list, c)
            out("photo nature spot %d,%d, score %.1f", c.x, c.y, c.n)
            if #list == 2 then break end
        end
    end
    Photo.nature = list
    return list
end

-- Viewpoint kamerası: next() bir sonraki görünüşün adı ("isometric" / "third" / "first"), cycle() ona geçer.
-- Şu anki görünüş sorulamıyor: sahne isometric başlar, her cycle'da şimdiki = önceki next() (Photo.cur).
function Photo.view(want)
    local V = Viewpoint and Viewpoint.View
    if not V or not V.next or not V.cycle then return false end
    want = want == "iso" and "isometric" or want
    Photo.cur = Photo.cur or "isometric"
    for _ = 1, 3 do
        if Photo.cur == want then return true end
        local ok, n = pcall(V.next)
        if not ok then return false end
        pcall(V.cycle)
        wait(700)
        out("photo view: %s -> %s (next now %s)", Photo.cur, tostring(n), tostring(select(2, pcall(V.next))))
        Photo.cur = n
    end
    return Photo.cur == want
end

-- Yakınlaşma (eksi = yakın); oyunun sınırında boşa giden adım sayılmaz (geri alırken fazla uzaklaşmasın).
function Photo.zoom(steps)
    local d = steps < 0 and -1 or 1
    for _ = 1, math.abs(steps) do
        local z0 = getCore():getZoom(0)
        -- En yakına gelince bir daha yakınlaşma yok: Viewpoint onu birinci şahsa geçiş sayıp çöküyor.
        local nxt = getCore():getNextZoom(0, d)
        if (d < 0 and nxt >= z0 - 0.001) or (d > 0 and nxt <= z0 + 0.001) then break end
        getCore():doZoomScroll(0, d)
        wait(450)
        if math.abs(getCore():getZoom(0) - z0) > 0.001 then Photo.zoomed = (Photo.zoomed or 0) + d end
    end
    wait(500)
end

-- Görüntü isteği: önce WP_shot_done.txt boşaltılır, istek yazılır, runner işi bitince isteği oraya yazar; o zamana
-- kadar beklenir (seri görüntüde kareler alınıp kaydedilene kadar).
function Photo.shot(name, burst)
    local req = burst and (name .. "@" .. burst[1] .. "@" .. burst[2]) or name
    local w = getFileWriter("WP_shot_done.txt", true, false)
    if w then w:write(""); w:close() end
    Together.shot(req)
    local ok = waitUntil(function()
        local r = getFileReader("WP_shot_done.txt", false)
        if not r then return false end
        local line = r:readLine()
        r:close()
        return line ~= nil and line:match("^%s*(.-)%s*$") == req
    end, burst and (burst[1] * burst[2] + 60000) or 20000)
    if not ok then out("photo: no answer for %s", req) end
end

local function photoSilence(on)
    local H = HaloTextHelper
    if on then
        Photo.saved = { npcSay = WP.npcSay, playerSay = WP.playerSay, GFTalk = WP.GFTalk, GFBark = WP.GFBark,
            addText = H and H.addText, addBadText = H and H.addBadText }
        local none = function() end
        WP.npcSay, WP.playerSay, WP.GFTalk, WP.GFBark = none, none, none, none
        if H then H.addText, H.addBadText = none, none end
        pcall(function() ISUIHandler.setVisibleAllUI(false) end)
        T.photo = true
    elseif Photo.saved then
        local s = Photo.saved
        WP.npcSay, WP.playerSay, WP.GFTalk, WP.GFBark = s.npcSay, s.playerSay, s.GFTalk, s.GFBark
        if H then H.addText, H.addBadText = s.addText, s.addBadText end
        Photo.saved = nil
        pcall(function() ISUIHandler.setVisibleAllUI(true) end)
        T.photo = nil
    end
end

local function dressPlayer(p, look, added)
    p:setFemale(look.female)
    p:getDescriptor():setFemale(look.female)
    local v = p:getHumanVisual()
    v:setHairModel(look.hair)
    if look.skin then v:setSkinTextureName(look.skin) end
    v:setBeardModel(look.beard or "")
    local c = ImmutableColor.new(look.color[1], look.color[2], look.color[3], 1)
    v:setHairColor(c)
    v:setBeardColor(c)
    local inv = p:getInventory()
    for _, it in ipairs(look.items) do
        local item = inv:AddItem(it[1])
        if item then
            if it[2] and item.getVisual and item:getVisual() then
                item:getVisual():setTint(ImmutableColor.new(it[2][1], it[2][2], it[2][3], 1))
            end
            p:setWornItem(item:getBodyLocation(), item)
            table.insert(added, item)
        end
    end
    p:resetModel()
end

-- o: you (Photo.LOOKS anahtarı), her ("male" / nil), kind, pick, site ("bed"/"couch"/nil), hour, zoom (yakınlaşma
-- adımı), hold (ms), shots = { { at = ms (oynamaya geçtikten sonra), name, view = "third"/"iso", burst = { kare, ms },
-- zoom = adım } }.
function Photo.scene(t, name, o)
    needEmily()
    local p, TG, st = player(), GF.together, state()
    local vis = p:getHumanVisual()
    local was = { female = p:isFemale(), skin = (function() local ok, v = pcall(function() return vis:getSkinTexture() end); return ok and v or nil end)(),
        skinIndex = (function() local ok, v = pcall(function() return vis:getSkinTextureIndex() end); return ok and v or nil end)(), hair = vis:getHairModel(), beard = vis:getBeardModel(), color = vis:getHairColor(),
        beardColor = vis:getBeardColor(), custom = st.custom, invisible = p:isInvisible(), worn = {} }
    local worn = p:getWornItems()
    for i = 0, worn:size() - 1 do
        local w = worn:get(i)
        table.insert(was.worn, { loc = w:getLocation(), item = w:getItem() })
    end
    local added = {}
    local clim = getClimateManager()
    local speedWas = getGameSpeed()
    onCleanup(function()
        if TG.active() then TG.stop("photo cleanup") end
        photoSilence(false)
        -- Bekleme yok (temizlik coroutine dışında): üçüncü şahıstaysa iki kez çevrilir (third -> first -> isometric).
        pcall(function()
            local V = Viewpoint and Viewpoint.View
            if V and V.next and V.next() == "first" then V.cycle(); V.cycle() end
        end)
        if Photo.cur and Photo.cur ~= "isometric" then out("photo: camera left in %s view", Photo.cur) end
        if Photo.zoomed and Photo.zoomed ~= 0 then
            local back = -Photo.zoomed
            for _ = 1, math.abs(back) do getCore():doZoomScroll(0, back < 0 and -1 or 1) end
            Photo.zoomed = 0
        end
        pcall(function()
            local fog = clim:getClimateFloat(5)
            fog:setEnableOverride(false)
        end)
        for _, item in ipairs(added) do
            pcall(function()
                p:removeWornItem(item)
                p:getInventory():Remove(item)
            end)
        end
        for _, w in ipairs(was.worn) do pcall(function() p:setWornItem(w.loc, w.item) end) end
        p:setFemale(was.female)
        p:getDescriptor():setFemale(was.female)
        vis:setHairModel(was.hair)
        if type(was.skin) == "string" and was.skin ~= "" then vis:setSkinTextureName(was.skin) end
        if was.skinIndex then pcall(function() vis:setSkinTextureIndex(was.skinIndex) end) end
        vis:setBeardModel(was.beard or "")
        if was.color then vis:setHairColor(was.color) end
        if was.beardColor then vis:setBeardColor(was.beardColor) end
        p:resetModel()
        st.custom = was.custom
        setSpeed(speedWas > 0 and speedWas or 2)
    end)
    setSpeed(1)
    dressPlayer(p, Photo.LOOKS[o.you or "man"], added)
    -- Emily'nin cinsiyeti: state.custom üzerinden; değişirse ensureNpc onu yeniden doğurur.
    local custom = {}
    for k, v in pairs(was.custom or {}) do custom[k] = v end
    custom.Gender = o.her == "male" and 2 or 1
    if o.her == "male" then custom.Name = "Daniel" end
    st.custom = custom
    local wantGender = o.her == "male" and "male" or "female"
    t.check(waitUntil(function()
        local n = npc()
        return (st.gender or "female") == wantGender and n and not n:isDead() and n:getCurrentSquare() ~= nil
    end, 30000), "Emily did not come back as " .. wantGender)
    needEmily()
    getGameTime():setTimeOfDay(o.hour or 12)
    pcall(function()
        if clim:getWeatherPeriod():isRunning() then clim:stopWeatherAndThunder() end
        local fog = clim:getClimateFloat(5)
        fog:setEnableOverride(true)
        fog:setOverride(0, 1)
    end)
    local site
    if o.site then
        site = Together.furnitureSite(o.site)
        if not site then skip("no " .. o.site .. " near the start") end
    elseif o.at then
        site = sq(o.at[1], o.at[2], o.at[3] or 0)
        if not site then skip("photo spot is not loaded") end
    else
        local list = Photo.natureSites()
        local c = list[o.nature or 1] or list[1]
        if not c then skip("no grass spot with trees around") end
        p:teleportTo(c.x + 0.5, c.y + 0.5, c.z)
        wait(3000)
        site = sq(c.x, c.y, c.z)
        if not site then skip("photo spot did not load") end
    end
    moveTo(site)
    -- Uzağa ışınlanınca (ya da yeniden doğunca) Emily yanına gelir; gelmeden yerleştirilmez.
    t.check(waitUntil(function()
        local n = npc()
        return n and not n:isDead() and n:getCurrentSquare() ~= nil and dist(n, p) < 20
    end, 20000), "Emily did not come to the photo spot")
    needEmily()
    local list = getCell():getZombieList()
    for i = list:size() - 1, 0, -1 do
        local z = list:get(i)
        if z ~= GF.npc and not z:isDead() and not GF.isOtherCompanion(z) and dist(z, p) <= 30 then
            pcall(function() z:removeFromWorld(); z:removeFromSquare() end)
        end
    end
    photoSilence(true)
    Photo.cur = "isometric"
    emilyHere("follow")
    wait(1500)
    local free = function(q)
        return q:TreatAsSolidFloor() and q:isFree(false) and not p:getCurrentSquare():isBlockedTo(q)
    end
    local s = findSquare(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), 1, 2, o.site and free or openSquare)
    if s then GF.move.placeAt(npc(), s) end
    wait(500)
    Photo.zoom(-(o.zoom or 4))
    t.check(TG.start(p, o.kind, o.pick) == true, "did not start: " .. tostring(TG.problem(p, o.kind)))
    t.check(waitUntil(function() local c = TG.current(); return c and c.phase == "play" end, 40000), "never got to playing")
    local c = TG.current()
    if not c then return end
    local playAt = c.playAt or now()
    for _, sh in ipairs(o.shots) do
        while now() < playAt + sh.at do wait(100) end
        if sh.view then Photo.view(sh.view) end
        if sh.zoom then Photo.zoom(sh.zoom) end
        Photo.shot("photo_" .. name .. "_" .. sh.name, sh.burst)
    end
    t.info(string.format("photo %s: %s at %d,%d hour %.1f, you %s, her %s", name, o.kind, math.floor(p:getX()),
        math.floor(p:getY()), getGameTime():getTimeOfDay(), tostring(c.mine), tostring(c.hers)))
    if TG.active() then TG.stop("photo") end
    Photo.view("iso")
    wait(500)
end

-- 2 x erkek oyuncu + Emily, 1 x kadın oyuncu + Daniel, 1 x kadın + Emily; GIF'ler için seri kareler (10 kare/sn).
-- Viewpoint (üçüncü şahıs) bu sürümde sahne kurarken çöküyor: yalnız izometrik, yakınlaşmış.
test("photo", "photo: bed cuddle (man + Emily)", function(t)
    Photo.scene(t, "bed", { you = "man", kind = "bed", site = "bed", hour = 11, zoom = 4, shots = {
        { at = 3000, name = "a" }, { at = 6000, name = "b" }, { at = 8000, name = "gif", burst = { 40, 100 } },
        { at = 14000, name = "c", zoom = 1 } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: shoulder massage outside (man + Emily)", function(t)
    Photo.scene(t, "massage", { you = "man", kind = "massageYou", nature = 1, hour = 15.5, zoom = 4, shots = {
        { at = 3000, name = "a" }, { at = 6000, name = "b" }, { at = 8000, name = "gif", burst = { 40, 100 } },
        { at = 14000, name = "c", zoom = 1 } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: hug (man + Emily)", function(t)
    Photo.scene(t, "hug", { you = "man", kind = "hug", nature = 2, hour = 16, zoom = 4, shots = {
        { at = 100, name = "gif", burst = { 36, 100 } } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: kiss (man + Emily)", function(t)
    Photo.scene(t, "kiss", { you = "man", kind = "kiss", nature = 2, hour = 16, zoom = 4, shots = {
        { at = 100, name = "gif", burst = { 46, 100 } } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: rock paper scissors (woman + Emily)", function(t)
    Photo.scene(t, "rps", { you = "woman", kind = "rps", nature = 1, pick = "rock", hour = 13, zoom = 4, shots = {
        { at = 100, name = "gif", burst = { 40, 100 } } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: spin dance (man + Emily)", function(t)
    Photo.scene(t, "spin", { you = "man", kind = "dance3", nature = 2, hour = 16.5, zoom = 4, shots = {
        { at = 2000, name = "gif", burst = { 44, 100 } }, { at = 9000, name = "a" } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: freestyle (woman + Emily)", function(t)
    Photo.scene(t, "free", { you = "woman", kind = "free", nature = 1, hour = 16.5, zoom = 4, shots = {
        { at = 2000, name = "gif", burst = { 50, 100 } }, { at = 9000, name = "a" } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: couch lap (woman + Emily)", function(t)
    Photo.scene(t, "couch", { you = "woman", kind = "lapHer", site = "couch", hour = 12, zoom = 4, shots = {
        { at = 3000, name = "a" }, { at = 6000, name = "b" }, { at = 8000, name = "gif", burst = { 40, 100 } },
        { at = 14000, name = "c", zoom = 1 } } })
end, { keepSpeed = true, visible = true })
test("photo", "photo: slow dance (woman + Daniel)", function(t)
    Photo.scene(t, "dance", { you = "woman", her = "male", kind = "dance", nature = 2, hour = 16.5, zoom = 4, shots = {
        { at = 3000, name = "a" }, { at = 7000, name = "b" }, { at = 9000, name = "gif", burst = { 50, 100 } },
        { at = 16000, name = "c", zoom = 1 } } })
end, { keepSpeed = true, visible = true })

-- Emily: araba ------------------------------------------------------------
-- Açık alanda Emily'nin 5-8 kare ötesine bir araba konur; test bitince araba silinir. Karakteri arabaya
-- oyunun kendi bin / in eylemleri (ISEnterVehicle / ISExitVehicle) yerine, onların sonunda yaptığı
-- çağrılarla sokup çıkarır: o eylemler animasyonun bitmesini bekliyor, hızlandırılmış testte takılabilir.
local Car = {}

function Car.setup()
    needEmily()
    openArea()
    emilyHere("follow")
    local p = player()
    local s = findSquare(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), 5, 8, function(x)
        return openSquare(x) and noBuildingWithin(x:getX(), x:getY(), x:getZ(), 3)
    end)
    if not s then skip("no open spot 5-8 tiles away for a car") end
    local v = addVehicleDebug("Base.CarNormal", IsoDirections.N, nil, s)
    if not v then skip("could not spawn a car") end
    onCleanup(function()
        if p:getVehicle() == v then Car.out(v) end
        local n = npc()
        if n and n:getVehicle() == v then v:exit(n) end
        if n then
            pcall(function() n:setCollidable(true) end)
            n:setVariable("WPPose", "none")
        end
        if state() then state().car = nil end
        v:permanentlyRemove()
    end)
    wait(500)
    return v
end

-- Sürücü koltuğuna (0) oturur: ISEnterVehicle:perform'un yaptığı.
function Car.into(v)
    local p = player()
    p:teleportTo(v:getX(), v:getY(), v:getZ())
    v:enter(0, p)
    v:setCharacterPosition(p, 0, "inside")
    v:playPassengerAnim(0, "idle")
    triggerEvent("OnEnterVehicle", p)
end

-- Arabadan iner: ISExitVehicle:perform'un yaptığı.
function Car.out(v)
    local p = player()
    v:exit(p)
    v:setCharacterPosition(p, 0, "outside")
    p:PlayAnim("Idle")
    triggerEvent("OnExitVehicle", p)
end

function Car.seated(v)
    local n = npc()
    return n ~= nil and n:getVehicle() == v and v:getSeat(n) >= 1
end

test("car", "follow: gets into a passenger seat when you get in", function(t)
    local v = Car.setup()
    Car.into(v)
    t.check(waitUntil(function() return Car.seated(v) end, 20000),
        string.format("not in the car after 20 s (%.1f tiles from it)", dist(npc(), v)))
    t.check(state().car ~= nil and state().car.key == v:getKeyId(), "state.car not set")
    t.check(npc():getVariableString("WPPose") == "car", "pose " .. tostring(npc():getVariableString("WPPose")))
    -- Koltuğa konması bir sonraki karede (OnTick: Car.holdSeat).
    t.check(waitUntil(function() return dist(npc(), v) < 2 end, 1000),
        string.format("in the car but %.1f tiles from it", dist(npc(), v)))
    t.check(GF.boardedAtDoor == true, "got in without walking to the door (put straight into the seat)")
end)

test("car", "gets out when you get out, then follows you", function(t)
    local v = Car.setup()
    Car.into(v)
    if not waitUntil(function() return Car.seated(v) end, 20000) then skip("she did not get in (see the first car test)") end
    wait(2000)
    Car.out(v)
    t.check(waitUntil(function() return npc():getVehicle() == nil end, 3000), "still in the car 3 s after you got out")
    t.check(state().car == nil, "state.car left after getting out")
    t.check(npc():getVariableString("WPPose") ~= "car", "still in the seated pose")
    t.check(dist(npc(), v) < 4, string.format("got out %.1f tiles from the car", dist(npc(), v)))
    local p = player()
    local s = findSquare(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), 6, 8, openSquare)
    if s then
        p:teleportTo(s:getX() + 0.5, s:getY() + 0.5, s:getZ())
        t.check(waitUntil(function() return dist(npc(), p) <= 3.5 end, 20000),
            string.format("not following after getting out: %.1f tiles away", dist(npc(), p)))
    end
end)

test("car", "wait: stays in the car when you get out, follow gets her out", function(t)
    local v = Car.setup()
    Car.into(v)
    if not waitUntil(function() return Car.seated(v) end, 20000) then skip("she did not get in (see the first car test)") end
    GF.command(player(), "wait")
    Car.out(v)
    wait(5000)
    t.check(Car.seated(v), "left the car while told to wait")
    GF.command(player(), "follow")
    t.check(waitUntil(function() return npc():getVehicle() == nil end, 3000), "did not get out on follow")
end)

test("car", "talks while in the car", function(t)
    local v = Car.setup()
    Car.into(v)
    if not waitUntil(function() return Car.seated(v) end, 20000) then skip("she did not get in (see the first car test)") end
    local ok, res = pcall(WP.GFTalk, player(), true)
    t.check(ok, "GFTalk: " .. tostring(res))
    t.info("GFTalk returned " .. tostring(res))
    wait(3000)
    t.check(Car.seated(v), "talking took her out of the seat")
end)

test("car", "sits back down when pulled out of her seat (as after loading a save)", function(t)
    local v = Car.setup()
    Car.into(v)
    if not waitUntil(function() return Car.seated(v) end, 20000) then skip("she did not get in (see the first car test)") end
    v:exit(npc())
    t.check(waitUntil(function() return Car.seated(v) end, 3000), "not back in her seat after 3 s")
end)

-- Emily: ev işleri (açık alan) --------------------------------------------

test("chores", "open area: cleans corpse and blood near home", function(t)
    needEmily()
    local home = openArea()
    emilyHere("home")
    setHome(home)
    local cs = findSquare(home:getX(), home:getY(), home:getZ(), 5, 7, openSquare)
    local bs = findSquare(home:getX(), home:getY(), home:getZ(), 3, 4, openSquare)
    if not cs or not bs then skip("no free outdoor squares around you") end
    local body = addCorpse(cs)
    addBlood(bs)
    setTask("clean")
    t.check(waitUntil(function() return corpseGone(body) end, 60000), "corpse 5-7 tiles away not cleaned in 60 s")
    t.check(waitUntil(function() return not bs:haveBloodFloor() end, 60000), "blood 3-4 tiles away not cleaned in 60 s")
end)

test("chores", "open area: ignores corpses outside the 12-tile area", function(t)
    needEmily()
    local home = openArea()
    emilyHere("home")
    setHome(home)
    local cs = findSquare(home:getX(), home:getY(), home:getZ(), 15, 17, openSquare)
    if not cs then skip("no free outdoor square 15-17 tiles away") end
    local body = addCorpse(cs)
    setTask("clean")
    wait(20000)
    t.check(not corpseGone(body), "went to a corpse 15+ tiles from home")
end)

test("chores", "zombies: skips a corpse next to a zombie, does it after the zombie is gone", function(t)
    needEmily()
    local home = openArea()
    emilyHere("home")
    setHome(home)
    local cs = findSquare(home:getX(), home:getY(), home:getZ(), 7, 9, openSquare)
    if not cs then skip("no free outdoor square 7-9 tiles away") end
    local zs = findSquare(cs:getX(), cs:getY(), cs:getZ(), 2, 3, function(s)
        return openSquare(s) and math.sqrt((s:getX() - home:getX()) ^ 2 + (s:getY() - home:getY()) ^ 2) > 8
    end)
    if not zs then skip("no square for the test zombie") end
    local body = addCorpse(cs)
    local z = spawnZombie(zs, true)
    -- Yeni zombi hücrenin zombi listesine bir sonraki güncellemede giriyor; görev aynı anda verilince Emily onu
    -- görmeden cesedi seçebiliyordu.
    waitUntil(function() return getCell():getZombieList():contains(z) end, 3000)
    wait(500)
    setTask("clean")
    wait(20000)
    t.check(not corpseGone(body), "went to the corpse next to the zombie")
    z:removeFromWorld()
    z:removeFromSquare()
    -- Emily 7 karesinde düşman zombi olan cesede gitmez; gerçek bir zombi de oradaysa testin dayanağı kalmaz.
    local function realNear()
        for _, o in ipairs(GF.hostileZombies(npc(), 30)) do
            if o ~= z and (o:getX() - cs:getX()) ^ 2 + (o:getY() - cs:getY()) ^ 2 <= 7 * 7 then return o end
        end
    end
    local cleaned = waitUntil(function() return corpseGone(body) end, 60000)
    local other = not cleaned and realNear()
    if other then
        skip(string.format("a real zombie stays %.1f tiles from the corpse after the test zombie left",
            math.sqrt((other:getX() - cs:getX()) ^ 2 + (other:getY() - cs:getY()) ^ 2)))
    end
    t.check(cleaned, "corpse not cleaned after the zombie left")
end)

test("chores", "zombies: a horde 15+ tiles away does not stop work", function(t)
    needEmily()
    local home = openArea()
    emilyHere("home")
    setHome(home)
    local hs = findSquare(home:getX(), home:getY(), home:getZ(), 18, 22, openSquare)
    local cs = findSquare(home:getX(), home:getY(), home:getZ(), 4, 6, openSquare)
    if not hs or not cs then skip("no room for the test horde") end
    for _ = 1, 8 do spawnZombie(hs, true) end
    local body = addCorpse(cs)
    setTask("clean")
    t.check(waitUntil(function() return corpseGone(body) end, 60000), "corpse not cleaned with a horde 18+ tiles away")
end)

test("chores", "zombie walks up mid-job: she drops the job", function(t)
    needEmily()
    local home = openArea()
    emilyHere("home")
    setHome(home)
    local cs = findSquare(home:getX(), home:getY(), home:getZ(), 9, 11, openSquare)
    if not cs then skip("no free outdoor square 9-11 tiles away") end
    local body = addCorpse(cs)
    setTask("clean")
    -- İşe koyulup cesede doğru yürümeye başlayınca zombi gelir.
    if not waitUntil(function() return GF.chores.busy() and npc():isMoving() end, 10000) then skip("she never started the job") end
    local zs = findSquare(math.floor(npc():getX()), math.floor(npc():getY()), home:getZ(), 2, 3, openSquare)
    if not zs then skip("no square next to Emily") end
    spawnZombie(zs, true)
    wait(1500)
    t.check(not corpseGone(body), "kept cleaning with a zombie 2-3 tiles away")
end)

-- Eşya bu karenin yerinde mi duruyor?
local function onFloor(s, item)
    local objs = s:getWorldObjects()
    for i = 0, objs:size() - 1 do
        if objs:get(i):getItem() == item then return true end
    end
    return false
end

-- Açık alanda kap olmadığı için Emily eşyaları evin karesine koyar; oraya sonradan gelenler test sonunda kalkar.
-- Oyuncunun çevrede zaten yerde duran eşyaları silinmez: Emily test sırasında onları da bu kareye kaldırabiliyor.
local function cleanHomeSquare(home)
    local before = {}
    local objs = home:getWorldObjects()
    for i = 0, objs:size() - 1 do before[objs:get(i)] = true end
    local known = {}
    local cell = getCell()
    for x = home:getX() - 20, home:getX() + 20 do
        for y = home:getY() - 20, home:getY() + 20 do
            local s = cell:getGridSquare(x, y, home:getZ())
            local list = s and s:getWorldObjects()
            if list then
                for i = 0, list:size() - 1 do
                    local it = list:get(i):getItem()
                    if it then known[it] = true end
                end
            end
        end
    end
    onCleanup(function()
        local list = home:getWorldObjects()
        for i = list:size() - 1, 0, -1 do
            local o = list:get(i)
            if not before[o] and not known[o:getItem()] then
                home:transmitRemoveItemFromSquare(o)
                o:removeFromWorld()
                o:removeFromSquare()
            end
        end
    end)
end

test("chores", "forage (command): brings items home", function(t)
    needEmily()
    local home = openArea()
    emilyHere("home")
    setHome(home)
    local before = home:getWorldObjects():size()
    cleanHomeSquare(home)
    setTask("forage")
    t.check(waitUntil(function() return home:getWorldObjects():size() > before end, 90000),
        "nothing brought home in 90 s (no container nearby, so items go on the home square)")
end)

test("chores", "tidy (command): picks up an item lying around", function(t)
    needEmily()
    local home = openArea()
    emilyHere("home")
    setHome(home)
    local s = findSquare(home:getX(), home:getY(), home:getZ(), 4, 5, openSquare)
    if not s then skip("no free square 4-5 tiles away") end
    local item = dropItem(s, "Base.Twigs")
    setTask("tidy")
    -- Ev alanında başka eşya varsa önce onu alabilir; herhangi birini kaldırmaya alması yeter.
    t.check(waitUntil(function()
        local w = item:getWorldItem()
        return not w or w:getSquare() ~= s or (GF.chores.carrying and GF.chores.carrying() ~= nil)
    end, 120000), "nothing picked up in 120 s")
end)

-- Emily: ev kuralları (menü > Ev kuralları) -------------------------------

local function rulesSetup(fullType)
    needEmily()
    if not getScriptManager():FindItem(fullType) then skip("no " .. fullType .. " item in this game version") end
    local home = openArea()
    emilyHere("home")
    setHome(home)
    cleanHomeSquare(home)
    local s = findSquare(home:getX(), home:getY(), home:getZ(), 4, 5, openSquare)
    if not s then skip("no free square 4-5 tiles away") end
    local item = dropItem(s, fullType)
    return home, s, item
end

test("chores", "house rules: the menu opens, both rules switch and switch back", function(t)
    needEmily()
    if not GF.menuRules then skip("the Emily menu is not loaded") end
    local st = state()
    local menu = getPlayerRadialMenu(player():getPlayerNum())
    onCleanup(function() menu:undisplay() end)
    local ok, err = pcall(GF.menuRules, player())
    t.check(ok, "opening House rules: " .. tostring(err))
    for _, key in ipairs({ "leaveItems", "keepJunk" }) do
        local was = st[key] == true
        ok, err = pcall(GF.chores.toggleRule, player(), key)
        t.check(ok, key .. ": " .. tostring(err))
        t.check((st[key] == true) == not was, key .. " did not switch")
        ok, err = pcall(GF.menuRules, player())
        t.check(ok, "reopening House rules after switching " .. key .. ": " .. tostring(err))
        pcall(GF.chores.toggleRule, player(), key)
        t.check((st[key] == true) == was, key .. " did not switch back")
    end
end)

-- Gerçek kayıtta ev alanında başka işler de olur (kan, ortada duran başka eşyalar, atılacak eşya); Emily onları
-- testin koyduğu eşyadan önce yapabilir. Bu yüzden testler "herhangi bir eşyayı kaldırmaya aldı mı"ya da bakar.
local function carrying() return GF.chores and GF.chores.carrying and GF.chores.carrying() end
local function jobName() return GF.chores and GF.chores.jobName and GF.chores.jobName() end

test("chores", "house rules: tidying off -> leaves an item alone in Do what's needed, tidies again once on", function(t)
    local _, s, item = rulesSetup("Base.Twigs")
    state().leaveItems = true
    setTask("auto")
    local carried = nil
    waitUntil(function() carried = carried or carrying(); return false end, 30000)
    t.check(onFloor(s, item), "moved the item although tidying was off")
    t.check(not carried, "picked up " .. tostring(carried and carried:getFullType()) .. " although tidying was off")
    state().leaveItems = nil
    local other = nil
    local ok = waitUntil(function()
        local name = jobName()
        if name and name ~= "tidy" then other = name end
        return not onFloor(s, item) or carrying() ~= nil
    end, 240000)
    if not ok and other then skip("busy with other chores (" .. other .. ") for 240 s after tidying was switched back on") end
    t.check(ok, "did not start putting things away in 240 s after tidying was switched back on")
end)

test("chores", "house rules: tidying off -> the Tidy up chore still puts things away", function(t)
    local _, s, item = rulesSetup("Base.Twigs")
    state().leaveItems = true
    setTask("tidy")
    t.check(waitUntil(function() return not onFloor(s, item) or carrying() ~= nil end, 120000),
        "Tidy up picked nothing up in 120 s while tidying was off")
end)

test("chores", "house rules: throwing out off -> an unwanted item is put away, not thrown out", function(t)
    local home, s, item = rulesSetup("Base.Splinters")
    state().keepJunk = true
    setTask("tidy")
    local busy = false
    local ok = waitUntil(function()
        local c = carrying()
        if c and c ~= item then busy = true end
        return not onFloor(s, item)
    end, 120000)
    if not ok and busy then skip("busy putting other things away, did not get to the splinters in 120 s") end
    t.check(ok, "never picked up the splinters in 120 s")
    t.check(waitUntil(function() return item:getContainer() ~= nil or onFloor(home, item) end, 20000),
        "threw the splinters out although throwing out was off")
end)

test("chores", "house rules: throwing out on -> an unwanted item is thrown out", function(t)
    local home, s, item = rulesSetup("Base.Splinters")
    state().keepJunk = nil
    setTask("tidy")
    local function gone() return not onFloor(s, item) and not onFloor(home, item) and item:getContainer() == nil end
    t.check(waitUntil(gone, 60000), "the splinters are still there after 60 s")
    wait(5000)
    t.check(gone(), "the splinters came back (put away instead of thrown out)")
end)

-- 1x hızda: 40x'te eşyayı alıp kaldırması tek karede bitebiliyor, araya girilemiyordu.
test("chores", "tidy: told to follow while carrying an item -> she puts it down at home, it is not lost", function(t)
    setSpeed(1)
    local home, s, item = rulesSetup("Base.Twigs")
    setTask("tidy")
    -- Ev alanında başka eşya varsa önce onu alabilir: taşıdığı hangisiyse o izlenir.
    local held = nil
    if not waitUntil(function() held = carrying(); return held ~= nil end, 120000) then
        skip("she never picked an item up")
    end
    item = held
    GF.command(player(), "follow")
    wait(1000)
    local w = item:getWorldItem()
    local sq = w and w:getSquare()
    t.check(item:getContainer() ~= nil or (sq ~= nil and onFloor(sq, item)), "the item she was carrying is gone")
    if sq then
        t.check(dist(sq, home) <= 6, string.format("put it down %.1f tiles from home", dist(sq, home)))
    end
end, { keepSpeed = true })

test("chores", "carry: takes your materials and gives them back", function(t)
    needEmily()
    local p = player()
    local inv = p:getInventory()
    local items = {}
    for _ = 1, 3 do
        local it = inv:AddItem("Base.Stone2")
        table.insert(items, it)
    end
    -- Çantadakiler test boyunca kenara alınır, sonra geri konur.
    local st = state()
    local bagBefore = GF.bag.entries(st)
    st.bag = {}
    onCleanup(function()
        for _, it in ipairs(items) do if it:getContainer() then it:getContainer():Remove(it) end end
        st.bag = bagBefore
    end)
    local before = inv:getCountTypeRecurse("Base.Stone2")
    GF.chores.takeLoad(p)
    t.check(inv:getCountTypeRecurse("Base.Stone2") < before, "stones still in your inventory")
    local inBag = 0
    for _, e in ipairs(GF.bag.entries(st)) do if e.type == "Base.Stone2" then inBag = inBag + 1 end end
    t.check(inBag > 0, "the stones are not in her bag")
    GF.chores.giveLoad(p)
    t.check(inv:getCountTypeRecurse("Base.Stone2") >= before, "stones not given back")
    t.check(GF.bag.count(st) == 0, "bag not empty after giving back")
end)

-- Ateş: kamp ateşi kurulur (test bitince silinir); Emily'ye "Ateşle ilgilen" görevi verilir. Odunu yalnız
-- ateşin içinden ya da 2 kare yakınından alır, yoksa ev alanından dal toplar; sönükse kendisi yakar.
local Fire = {}

function Fire.near(c, r)
    for dx = -r, r do
        for dy = -r, r do
            local s = sq(c:getX() + dx, c:getY() + dy, c:getZ())
            if s and SCampfireSystem.instance:getIsoObjectOnSquare(s) then return true end
        end
    end
    return false
end

function Fire.setup(lit, fuel)
    needEmily()
    if isClient() or not SCampfireSystem or not SCampfireSystem.instance then skip("campfire system not available") end
    local home = openArea()
    -- Ev alanında (12 kare) başka bir kamp ateşi varsa Emily onu seçer; test başka açık bir yere taşınır.
    if Fire.near(home, 16) then
        local site = findSites().open
        if site then
            moveTo(site)
            home = player():getCurrentSquare()
        end
        if Fire.near(home, 16) then skip("there is already a campfire near every open test spot (yours is left alone)") end
    end
    emilyHere("home")
    setHome(home)
    local fs = findSquare(home:getX(), home:getY(), home:getZ(), 3, 4, openSquare)
    if not fs then skip("no free square for a campfire") end
    -- Kalıcı test kaydında önceki koşulardan yerde dal / çırpı kalabiliyor; Emily onu yakıp testin bıraktığı
    -- odunu kullanmıyordu. Yalnız test kaydında (WP_testsave) ateşin 5 karesindeki yakacaklar kaldırılır.
    if getWorld():getWorld() == "WP_testsave" then
        local FUEL = { Twigs = true, TreeBranch = true, TreeBranch2 = true, Log = true, Plank = true, Stick = true }
        for x = fs:getX() - 5, fs:getX() + 5 do
            for y = fs:getY() - 5, fs:getY() + 5 do
                local q = sq(x, y, fs:getZ())
                local wo = q and q:getWorldObjects()
                for i = (wo and wo:size() or 0) - 1, 0, -1 do
                    local o = wo:get(i)
                    local it = o:getItem()
                    if it and FUEL[it:getType()] then q:transmitRemoveItemFromSquare(o) end
                end
            end
        end
    end
    local fire = SCampfireSystem.instance:addCampfire(fs)
    if not fire then skip("could not place a campfire") end
    table.insert(ctx.fires, fire)
    -- Testin kurduğu ateşin kabı boş başlamalı (kalıcı kayıtta aynı kareye önceki ateşten eşya kalabiliyor).
    pcall(function()
        local cont = fire:getContainer()
        local items = cont and cont:getItems()
        if items and items:size() > 0 then
            local names = {}
            for i = 0, items:size() - 1 do table.insert(names, items:get(i):getType()) end
            out("campfire container had: %s (emptied)", table.concat(names, ","))
            cont:removeAllItems()
        end
    end)
    if fuel and fuel > 0 then fire:addFuel(fuel) end
    if lit then fire:lightFire() end
    return fire, fs
end

function Fire.now(fs) return SCampfireSystem.instance:getLuaObjectOnSquare(fs) end

test("chores", "fire: lights a cold campfire from zero with a log dropped next to it", function(t)
    local fire, fs = Fire.setup(false, 0)
    local ls = findSquare(fs:getX(), fs:getY(), fs:getZ(), 2, 2, openSquare)
    if not ls then skip("no free square 2 tiles from the fire") end
    local log = dropItem(ls, "Base.Log")
    local near = {}
    for x = fs:getX() - 4, fs:getX() + 4 do
        for y = fs:getY() - 4, fs:getY() + 4 do
            local q = sq(x, y, fs:getZ())
            local wo = q and q:getWorldObjects()
            for i = 0, (wo and wo:size() or 0) - 1 do
                local it = wo:get(i):getItem()
                if it and it ~= log then table.insert(near, it:getType()) end
            end
        end
    end
    local bag = {}
    pcall(function()
        local items = npc():getInventory():getItems()
        for i = 0, items:size() - 1 do table.insert(bag, items:get(i):getType()) end
    end)
    t.info("other items on the ground within 4 tiles: " .. (#near > 0 and table.concat(near, ",") or "none")
        .. "; her inventory: " .. (#bag > 0 and table.concat(bag, ",") or "empty"))
    setTask("fire")
    t.check(waitUntil(function() local f = Fire.now(fs); return f and f.isLit and (f.fuelAmt or 0) > 0 end, 90000),
        "fire not lit in 90 s")
    -- Yerden kaldırılan eşyada getWorldItem boşalmıyor; odunun hâlâ o karede durup durmadığına bakılır.
    local still = false
    local wo = ls:getWorldObjects()
    for i = 0, wo:size() - 1 do
        if wo:get(i):getItem() == log then still = true end
    end
    t.check(not still, "the log next to the fire was not used")
end)

test("chores", "fire: feeds a low fire with wood put inside the campfire", function(t)
    local fire, fs = Fire.setup(true, 30)
    local cont = fire:getContainer()
    if not cont then skip("campfire has no container in this build") end
    cont:AddItem("Base.TreeBranch2")
    local before = fire.fuelAmt or 0
    setTask("fire")
    t.check(waitUntil(function() local f = Fire.now(fs); return f and (f.fuelAmt or 0) > before + 1 end, 90000),
        "fuel not added in 90 s")
end)

test("chores", "fire: no wood near the fire -> gathers branches and lights it, leaves far wood alone", function(t)
    local fire, fs = Fire.setup(false, 0)
    local far = findSquare(fs:getX(), fs:getY(), fs:getZ(), 5, 6, openSquare)
    local farLog = far and dropItem(far, "Base.Log")
    setTask("fire")
    t.check(waitUntil(function() local f = Fire.now(fs); return f and f.isLit and (f.fuelAmt or 0) > 0 end, 150000),
        "fire not lit in 150 s")
    if farLog then t.check(farLog:getWorldItem() ~= nil, "took a log 5+ tiles from the fire") end
end)

-- Emily: kulübe (kapı) ----------------------------------------------------

test("cabin", "door open, you inside: cleans corpse outside the door", function(t)
    needEmily()
    local c = cabinSetup()
    emilyHere("home")
    setHome(c.home)
    setDoor(c.door, true)
    local body = addCorpse(c.corpseSq)
    setTask("clean")
    t.check(waitUntil(function() return corpseGone(body) end, 90000), "outdoor corpse not cleaned in 90 s with door open")
end)

test("cabin", "door closed, you inside: cleans inside only, never opens the door", function(t)
    needEmily()
    local c = cabinSetup()
    if not c.insideSq then skip("no free square inside the building") end
    emilyHere("home")
    setHome(c.home)
    setDoor(c.door, false)
    local outBody = addCorpse(c.corpseSq)
    local inBody = addCorpse(c.insideSq)
    setTask("clean")
    local opened = false
    t.check(waitUntil(function()
        if c.door:IsOpen() then opened = true end
        return corpseGone(inBody)
    end, 60000), "inside corpse not cleaned in 60 s")
    local stop = now() + 15000
    while now() < stop do
        if c.door:IsOpen() then opened = true end
        coroutine.yield()
    end
    t.check(not opened, "opened the door while you were home")
    t.check(not corpseGone(outBody), "outdoor corpse cleaned through a closed door (teleported?)")
end)

test("cabin", "door closed, you away: opens door, cleans outside, closes door, comes back in", function(t)
    needEmily()
    local c = cabinSetup()
    local p = player()
    emilyHere("home")
    setHome(c.home)
    setDoor(c.door, false)
    local body = addCorpse(c.corpseSq)
    sendPlayerAway(c.home)
    onCleanup(function() p:teleportTo(c.home:getX() + 0.5, c.home:getY() + 0.5, c.home:getZ()) end)
    setTask("clean")
    local opened = false
    t.check(waitUntil(function()
        if c.door:IsOpen() then opened = true end
        return corpseGone(body)
    end, 90000), "outdoor corpse not cleaned in 90 s")
    t.check(opened, "door never opened (did she teleport?)")
    t.check(waitUntil(function()
        local s = npc():getCurrentSquare()
        return c.isIn(s) and not c.door:IsOpen()
    end, 40000), "not back inside with the door closed after 40 s")
end)

test("cabin", "zombie shows up while she is outside: door gets closed", function(t)
    needEmily()
    local c = cabinSetup()
    local p = player()
    emilyHere("home")
    setHome(c.home)
    setDoor(c.door, false)
    addCorpse(c.corpseSq)
    sendPlayerAway(c.home)
    onCleanup(function() p:teleportTo(c.home:getX() + 0.5, c.home:getY() + 0.5, c.home:getZ()) end)
    setTask("clean")
    if not waitUntil(function()
        local s = npc():getCurrentSquare()
        return c.door:IsOpen() and s and not c.isIn(s)
    end, 60000) then skip("she never went out through the door (see previous test)") end
    local zs = findSquare(math.floor(npc():getX()), math.floor(npc():getY()), c.home:getZ(), 2, 3, openSquare)
    if not zs then skip("no square next to Emily") end
    spawnZombie(zs, true)
    t.check(waitUntil(function() return not c.door:IsOpen() end, 4000), "door still open 4 s after the zombie appeared")
end)

test("cabin", "you come home while she is outside: she gets back in", function(t)
    needEmily()
    local c = cabinSetup()
    local p = player()
    emilyHere("home")
    setHome(c.home)
    setDoor(c.door, false)
    local body = addCorpse(c.corpseSq)
    sendPlayerAway(c.home)
    setTask("clean")
    if not waitUntil(function()
        local s = npc():getCurrentSquare()
        return s and not c.isIn(s)
    end, 60000) then
        p:teleportTo(c.home:getX() + 0.5, c.home:getY() + 0.5, c.home:getZ())
        skip("she never went outside")
    end
    p:teleportTo(c.home:getX() + 0.5, c.home:getY() + 0.5, c.home:getZ())
    t.check(waitUntil(function()
        local s = npc():getCurrentSquare()
        return corpseGone(body) and c.isIn(s) and not c.door:IsOpen()
    end, 60000), "not back inside with the door closed 60 s after you came home")
end)

-- Diğer özellikler --------------------------------------------------------

-- "mod" testleri Wilderness Progression'ın kendi global WP tablosunu kullanır (Girlfriend Mod'unkini değil).
local function wildWP() return rawget(_G, "WP") or {} end

test("mod", "all WP items can be created", function(t)
    local all = getScriptManager():getAllItems()
    local n, bad = 0, {}
    for i = 0, all:size() - 1 do
        local script = all:get(i)
        if script:getModuleName() == "WP" then
            n = n + 1
            local ok, item = pcall(instanceItem, script:getFullName())
            if not ok or not item then table.insert(bad, script:getFullName()) end
        end
    end
    t.check(n > 0, "no WP items found")
    t.check(#bad == 0, "cannot create: " .. table.concat(bad, ", "))
end)

test("mod", "building materials are light", function(t)
    local log = instanceItem("Base.Log")
    t.check(log and log:getActualWeight() < 2, "Base.Log weighs " .. tostring(log and log:getActualWeight()))
end)

test("mod", "log table counts as a crafting surface", function(t)
    local sprite = getSprite("crafted_02_88")
    if not sprite then skip("sprite crafted_02_88 not found") end
    local props = sprite:getProperties()
    local ok, v = pcall(function() return props:get("GenericCraftingSurface") end)
    t.check(ok and v ~= nil, "GenericCraftingSurface not set")
end)

test("mod", "radar opens and closes", function(t)
    local a, b = wildWP().scanRanges(player())
    t.check(type(a) == "number" and type(b) == "number", "scanRanges did not return two numbers")
    local ok, err = pcall(wildWP().toggleRadar, player())
    t.check(ok, "open: " .. tostring(err))
    ok, err = pcall(wildWP().toggleRadar, player())
    t.check(ok, "close: " .. tostring(err))
end)

test("mod", "guide works", function(t)
    local ok, done, total = pcall(wildWP().progress, player())
    t.check(ok and type(done) == "number" and type(total) == "number", "progress: " .. tostring(done))
    ok = pcall(wildWP().currentStep, player())
    t.check(ok, "currentStep failed")
    local ok1, e1 = pcall(wildWP().toggleGuide)
    local ok2, e2 = pcall(wildWP().toggleGuide)
    t.check(ok1 and ok2, "toggleGuide: " .. tostring(e1 or e2))
end)

test("mod", "wild actions: forage and hunt helpers", function(t)
    local s = player():getCurrentSquare()
    local ok, v = pcall(wildWP().canForageAt, s)
    t.check(ok and type(v) == "boolean", "canForageAt: " .. tostring(v))
    local ok2, method = pcall(wildWP().huntMethod, player())
    t.check(ok2, "huntMethod: " .. tostring(method))
    if ok2 and method then
        local ok3, chance = pcall(wildWP().huntChance, player(), method)
        t.check(ok3 and type(chance) == "number", "huntChance: " .. tostring(chance))
    end
    local ok4, groups = pcall(wildWP().forageCatalog, player())
    t.check(ok4 and type(groups) == "table", "forageCatalog: " .. tostring(groups))
end)

test("mod", "forage picker opens and closes", function(t)
    local ok, err = pcall(wildWP().openForagePick, player())
    t.check(ok, "open: " .. tostring(err))
    if WPForagePick and WPForagePick.instance then
        ok, err = pcall(function() WPForagePick.instance:close() end)
        t.check(ok, "close: " .. tostring(err))
    end
end)

test("mod", "inner voice and player speech", function(t)
    local ok, v = pcall(wildWP().nearLitCampfire, player(), 5)
    t.check(ok, "nearLitCampfire: " .. tostring(v))
    ok, v = pcall(wildWP().playerSay, player(), "test")
    t.check(ok, "playerSay: " .. tostring(v))
end)

test("mod", "torch, arrows and campfire code is loaded", function(t)
    t.check(WPLightTorchAction ~= nil, "WPLightTorchAction missing")
    t.check(wildWP().OnCreate and wildWP().OnCreate.SkillArrows ~= nil, "WP.OnCreate.SkillArrows missing")
    t.check(not SCampfireSystem or SCampfireSystem.lowerFirelvl ~= nil, "SCampfireSystem.lowerFirelvl missing")
end)

test("mod", "bow turret shoots a zombie in range", function(t)
    local p = player()
    local home = openArea()
    local ts = findSquare(home:getX(), home:getY(), home:getZ(), 2, 3, openSquare)
    if not ts then skip("no free square for the turret") end
    local zs = findSquare(ts:getX(), ts:getY(), ts:getZ(), 6, 8, openSquare)
    if not zs then skip("no free square for the target zombie") end
    local turret = dropItem(ts, "WP.BowTurret")
    if turret:IsInventoryContainer() then
        for _ = 1, 5 do turret:getItemContainer():AddItem("WP.Arrow") end
    end
    local z = spawnZombie(zs, true)
    local hp = z:getHealth()
    t.check(waitUntil(function() return z:isDead() or z:getHealth() < hp end, 30000), "zombie not hit in 30 s")
end)

-- ---------------------------------------------------------------- çalıştırıcı

-- Companion Dogs -----------------------------------------------------------
-- Test köpeği doğar, sana bağlanır ve Emily'nin yanına konur. Köpeğin dövüşe girdiği her durumda izlenir: seni
-- takip ederken, sen uyurken (koruma), nöbette ve saldırı emrinde. Sonunda gerçek bir test zombisi konur: köpek onu
-- ısırmazsa testin kanıt değeri yoktur, FAIL sayılır. 1x hızda çalışır, gözünle de izleyebilirsin (yaklaşık 1,5 dk).
test("dogs", "a friendly dog beside Emily never goes for her but bites a real zombie", function(t)
    needEmily()
    local CD = CompanionDogs
    if not (CD and CD.spawnDog and CD.makeCompanion and CD.strikeExchange and CD.combatTarget and CD.isThreatZombie) then
        skip("Companion Dogs is not active in this save")
    end
    if not CD.combatEnabled() then skip("dog combat is off in the Companion Dogs sandbox options") end
    setSpeed(1)
    emilyHere("follow")
    local p = player()
    local function freeNear(o)
        return findSquare(math.floor(o:getX()), math.floor(o:getY()), math.floor(o:getZ()), 1, 2, function(s)
            return s:TreatAsSolidFloor() and s:isFree(false)
        end)
    end
    local s = freeNear(npc())
    if not s then skip("no free square next to Emily") end
    local dog = CD.spawnDog(s:getX(), s:getY(), s:getZ(), "dogmale", CD.breedEngineName(CD.DEFAULT_BREED))
    if not dog then skip("Companion Dogs could not spawn a dog here") end
    CD.setBreed(dog, CD.DEFAULT_BREED)
    if not CD.breedCanFight(dog) then
        for _, key in ipairs(CD.BREED_ORDER) do
            CD.setBreed(dog, key)
            if CD.breedCanFight(dog) then break end
        end
    end
    local pd = CD.playerData(p)
    local was = { token = pd.token, name = pd.name, dismissed = pd.dismissed }
    CD.makeCompanion(dog, p)
    local d = CD.data(dog)

    local seen = { emilyBites = 0, zombieBites = 0, targeted = 0, threat = 0, noMarker = 0 }
    local strike = CD.strikeExchange
    CD.strikeExchange = function(a, z)
        if z == GF.npc then seen.emilyBites = seen.emilyBites + 1 else seen.zombieBites = seen.zombieBites + 1 end
        return strike(a, z)
    end
    onCleanup(function()
        CD.strikeExchange = strike
        local tok = d.companionToken
        CD.combatTarget[dog:getOnlineID()] = nil
        if tok ~= nil and type(pd.companions) == "table" then pd.companions[tok] = nil end
        CD.clearKennel(p, tok)
        pd.token, pd.name, pd.dismissed = was.token, was.name, was.dismissed
        dog:stopAllMovementNow()
        CD.despawn(dog)
        CD.regInvalidate()
        p:transmitModData()
    end)

    local function watch(phase, ms, keep)
        local b = { bites = seen.emilyBites, targeted = seen.targeted, threat = seen.threat, noMarker = seen.noMarker }
        local closest = 99
        local untilT = now() + ms
        repeat
            if keep then keep() end
            local e = GF.npc
            if e then
                closest = math.min(closest, dist(dog, e))
                for _, z in pairs(CD.combatTarget) do
                    if z == e then seen.targeted = seen.targeted + 1 end
                end
                if CD.isThreatZombie(e) then seen.threat = seen.threat + 1 end
                if not e:getVariableBoolean("NoZombieHandling") then seen.noMarker = seen.noMarker + 1 end
            end
            coroutine.yield()
        until now() >= untilT
        t.info(string.format("%s: closest %.1f tiles, bites on Emily %d, frames targeting her %d, frames as threat %d, frames without marker %d",
            phase, closest, seen.emilyBites - b.bites, seen.targeted - b.targeted, seen.threat - b.threat, seen.noMarker - b.noMarker))
    end

    local function guard()
        CD.setState(dog, CD.STATE_GUARD)
        d.guardX, d.guardY, d.guardZ = dog:getX(), dog:getY(), dog:getZ()
        d.standDown = nil
    end

    local health = state().health
    t.info(string.format("Companion Dogs friendly check without our patch: %s, auto protect %s",
        tostring(GF.dogsOriginal and GF.dogsOriginal(npc())), tostring(CD.autoProtectEnabled())))
    watch("following you", 15000)
    watch("you asleep (dog protecting)", 20000, function()
        d.protectUntilMin = CD.worldMinutes() + CD.AUTO_PROTECT_WINDOW_MIN
    end)
    d.protectUntilMin = nil
    guard()
    local beside = freeNear(dog)
    if beside then GF.move.placeAt(npc(), beside) end
    watch("guarding", 20000)
    CD.setState(dog, CD.STATE_FOLLOW)
    d.attackUntilMin, d.attackArmed, d.standDown = CD.worldMinutes() + CD.attackCommandWindowMin(), true, nil
    watch("attack order", 8000)
    d.attackUntilMin, d.attackArmed = nil, nil

    guard()
    local zs = freeNear(dog)
    if zs then
        local z = spawnZombie(zs, true)
        GF.testFrozen = GF.testFrozen or {}
        GF.testFrozen[z] = true
        onCleanup(function() if GF.testFrozen then GF.testFrozen[z] = nil end end)
        waitUntil(function() return seen.zombieBites > 0 end, 30000)
    end
    t.info(string.format("real zombie: bitten %d times, marker misses caught by our patch %d", seen.zombieBites, GF.dogCheck.missed))
    t.check(seen.emilyBites == 0, "the dog bit Emily " .. seen.emilyBites .. " times")
    t.check(seen.targeted == 0, "the dog targeted Emily on " .. seen.targeted .. " frames")
    t.check(seen.threat == 0, "Companion Dogs counted Emily as a threat on " .. seen.threat .. " frames")
    t.check((state().health or 0) >= (health or 0), "Emily lost health during the test")
    t.check(seen.zombieBites > 0, "the dog never bit the test zombie, so this run proves nothing")
end, { keepSpeed = true, visible = true })

local GROUPS = {
    { id = "all", label = "UI_WP_Test_All" },
    { id = "emily", label = "UI_WP_Test_Emily" },
    { id = "car", label = "UI_WP_Test_Car" },
    { id = "chores", label = "UI_WP_Test_Chores" },
    { id = "cabin", label = "UI_WP_Test_Cabin" },
    { id = "mod", label = "UI_WP_Test_Mod" },
    { id = "dogs", label = "UI_WP_Test_Dogs" },
}

local run = nil

local function snapshot()
    local p = player()
    local st = state()
    local saved = { x = p:getX(), y = p:getY(), z = p:getZ(), god = p:isGodMod(), invisible = p:isInvisible(), ghost = p:isGhostMode(),
                    speed = getGameSpeed() }
    if st then
        saved.st = {}
        for _, k in ipairs({ "mode", "hx", "hy", "hz", "wx", "wy", "wz", "task", "leaveItems", "keepJunk" }) do saved.st[k] = st[k] end
        -- Oyun testin ortasında kapanırsa bir sonraki açılışta bundan geri yüklenir (Emily'nin modu, evi; senin
        -- ölümsüzlük / görünmezlik / ghost ayarların).
        local backup = { god = saved.god, invisible = saved.invisible, ghost = saved.ghost }
        for k, v in pairs(saved.st) do backup[k] = v end
        st.testBackup = backup
    end
    if GF.npc then saved.nx, saved.ny, saved.nz = GF.npc:getX(), GF.npc:getY(), GF.npc:getZ() end
    return saved
end

-- Her testten sonra: karakter, Emily ve ayarları başlangıçtaki yerine döner. Ölümsüzlük ve görünmezlik
-- testler bitene kadar açık kalır (finalRestore kapatır).
local function restore(saved)
    GF.testHold = false
    local p = player()
    p:teleportTo(saved.x, saved.y, math.floor(saved.z))
    local st = state()
    if st and saved.st then
        for _, k in ipairs({ "mode", "hx", "hy", "hz", "wx", "wy", "wz", "task", "leaveItems", "keepJunk" }) do st[k] = saved.st[k] end
        pcall(GF.chores.setTask, p, saved.st.task or "auto")
        st.mode = saved.st.mode
        if GF.brainInterrupt then GF.brainInterrupt() end
    end
    local n = GF.npc
    if n and saved.nx then
        local s = sq(saved.nx, saved.ny, saved.nz)
        if s then GF.move.placeAt(n, s) end
    end
end

-- Gerçek zombiler testleri bozmasın: testler süresince karakterin 60 karesindekiler yerinde durur
-- (setUseless) ve Emily onları görmez (GF.testFrozen). Testler bitince eski hallerine döner.
local function freezeZombies()
    GF.testFrozen = GF.testFrozen or {}
    local p = player()
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= GF.npc and not z:isDead() and not z:getModData().WPTest and not GF.testFrozen[z] and dist(z, p) <= 60 then
            GF.testFrozen[z] = z:isUseless()
            z:setUseless(true)
            z:setTarget(nil)
        end
    end
end

local function unfreezeZombies()
    for z, wasUseless in pairs(GF.testFrozen or {}) do
        pcall(function() if not z:isDead() then z:setUseless(wasUseless) end end)
    end
    GF.testFrozen = nil
end

-- Bir test seni uzak bir yere götürdüyse (bilinen merdiven) koşunun başlangıç yeri oraya taşınır: testten sonra
-- 900 kare geri ışınlanınca Emily'nin karesi henüz yüklenmemiş oluyordu, Emily geride kalıp kayboluyordu.
function T.rebaseHere()
    if not run or not run.saved then return end
    local p, n = player(), GF.npc
    run.saved.x, run.saved.y, run.saved.z = p:getX(), p:getY(), p:getZ()
    if n then run.saved.nx, run.saved.ny, run.saved.nz = n:getX(), n:getY(), n:getZ() end
    T.start = { x = run.saved.x, y = run.saved.y, z = run.saved.z }
    T.sites = nil
    out("the run now starts at %d,%d,%d", math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()))
end

local function finalRestore(saved)
    restore(saved)
    setSpeed(saved.speed > 0 and saved.speed or 1)
    local p = player()
    p:setGodMod(saved.god, true)
    p:setInvisible(saved.invisible, true)
    p:setGhostMode(saved.ghost or false, true)
    local st = state()
    if st then st.testBackup = nil end
    unfreezeZombies()
    GF.traceOn = run.traceWas
end

local function finishTest(r, status, detail)
    local secs = (now() - r.started) / 1000
    if status == "PASS" then
        out("PASS  %s (%.1f s)", r.test.name, secs)
    else
        out("%s  %s: %s (%.1f s)", status, r.test.name, detail or "", secs)
    end
    r.counts[status] = (r.counts[status] or 0) + 1
    table.insert(run.recent, { status = status, name = r.test.name })
    while #run.recent > 4 do table.remove(run.recent, 1) end
    cleanup()
    -- Emily ve karakter her testten sonra başlangıç yerine döner.
    restore(run.saved)
    run.current = nil
end

local function startNext()
    run.index = run.index + 1
    local tdef = run.list[run.index]
    if not tdef then
        local c = run.counts
        HaloTextHelper.addGoodText(player(), getText("UI_WP_Test_Done", c.PASS or 0, c.FAIL or 0, c.ERROR or 0, c.SKIP or 0))
        out("done: %d passed, %d failed, %d errors, %d skipped (%.0f s)", c.PASS or 0, c.FAIL or 0, c.ERROR or 0,
            c.SKIP or 0, (now() - run.started) / 1000)
        finalRestore(run.saved)
        T.lastSummary = { counts = c, untilT = now() + 20000 }
        run = nil
        return
    end
    freezeZombies()
    ctx = newCtx()
    local corpsesBefore = {}
    ctx.newBody = function(b) return not corpsesBefore[b] end
    local p = player()
    for x = math.floor(p:getX()) - 25, math.floor(p:getX()) + 25 do
        for y = math.floor(p:getY()) - 25, math.floor(p:getY()) + 25 do
            local s = sq(x, y, p:getZ())
            local bodies = s and s:getDeadBodys()
            if bodies then
                for i = 0, bodies:size() - 1 do corpsesBefore[bodies:get(i)] = true end
            end
        end
    end
    local r = { test = tdef, started = now(), failures = {}, counts = run.counts }
    r.check = function(ok, msg) if not ok then table.insert(r.failures, msg) end end
    r.info = function(msg) out("INFO  %s: %s", tdef.name, msg) end
    r.co = coroutine.create(function() tdef.fn(r) end)
    run.current = r
    out("start %s / %s", tdef.group, tdef.name)
end

-- filter (isteğe bağlı): yalnız adında bu yazı geçen testler (konsoldan tek test denemek için).
-- speed (isteğe bağlı): 2 = 5x, 3 = 20x, 4 = 40x (varsayılan).
function T.run(group, filter, speed)
    if run then
        out("already running")
        return
    end
    local w = getFileWriter(RESULT_FILE, true, false)
    if w then w:close() end
    lines = {}
    local list = {}
    -- Filtrede "|" ile birden fazla yazı: herhangi biri geçen test.
    local parts = {}
    for part in string.gmatch(filter or "", "[^|]+") do table.insert(parts, part) end
    local function matches(name)
        if #parts == 0 then return true end
        for _, part in ipairs(parts) do
            if string.find(name, part, 1, true) then return true end
        end
        return false
    end
    for _, t in ipairs(tests) do
        if ((group == "all" and t.group ~= "photo" and t.group ~= "studio") or t.group == group) and matches(t.name) then
            table.insert(list, t)
        end
    end
    -- Kalıcı test kaydında saat koşudan koşuya ilerliyor; gece Emily boşta kalınca uyuyor (uykusu ev işiyle
    -- bölünmez), ev işi testleri bu yüzden kalıyordu. Yalnız test kaydında, gece ya da akşamsa saat 10'a alınır.
    if getWorld():getWorld() == "WP_testsave" then
        local h = getGameTime():getTimeOfDay()
        if h >= 18 or h < 7 then
            getGameTime():setTimeOfDay(10)
            out("test save: it was %.1f o'clock, set to 10:00", h)
        end
    end
    local p = player()
    run = { list = list, index = 0, counts = {}, started = now(), traceWas = GF.traceOn, recent = {} }
    T.lastSummary = nil
    run.saved = snapshot()
    -- Testler en hızlı hızda başlar (sonra istersen düşürebilirsin).
    speed = SPEED_FACTOR[tonumber(speed) or 0] and math.max(2, tonumber(speed)) or TEST_SPEED
    setSpeed(speed)
    run.speed = speed
    T.start = { x = run.saved.x, y = run.saved.y, z = run.saved.z }
    T.sites = nil
    GF.traceOn = true
    -- Tek parametreli setGodMod / setInvisible yalnız debug / admin yetkisi olan karakterde işler
    -- (Role.hasCapability); ikinci parametre (true) yetkiye bakmadan açar. Yoksa karakter zombiden hasar alıyordu.
    p:setGodMod(true, true)
    p:setInvisible(true, true)
    local function version(id)
        local ok, v = pcall(function() return getModInfoByID(id):getModVersion() end)
        return ok and tostring(v) or "-"
    end
    out("running %d tests (%s) at %d,%d,%d, Girlfriend Mod %s, Wilderness Progression %s", #list, group,
        math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), version("GirlfriendMod"),
        version("WildernessProgression"))
    startNext()
end

function T.stop()
    if not run then return end
    if run.current then finishTest(run.current, "SKIP", "stopped") end
    out("stopped")
    finalRestore(run.saved)
    run = nil
end

-- Testler oyunun en hızlı hızında (4 = 40x) koşar. Oyun, karakter bir zombi görünce hızı
-- düşürür (IsoPlayer.updateLOS); karakter ghost mode'dayken bunu yapmaz. Testler sürerken ghost mode açılır
-- ve hız her karede yeniden ayarlanır. Hızı kendisi ölçen testler (keepSpeed) hariç: onlarda ghost mode
-- kapanır, oyunun gerçek davranışını görürler. Testler sürerken başka bir ileri sarma hızı (5x / 20x) seçersen
-- o kalır; oyun hızı 1x'e düşürürse seçtiğin hıza geri döner. Duraklatırsan (0) dokunulmaz.

-- Testler hızlandırılmış oyunda dakikalar sürer; karakter bu arada acıkıp yorulmasın: ihtiyaçlar testten
-- önceki değerinde tutulur.
local FROZEN_STATS = { "HUNGER", "THIRST", "FATIGUE", "ENDURANCE", "BOREDOM", "STRESS", "UNHAPPINESS", "PANIC",
                       "IDLENESS", "DISCOMFORT", "WETNESS" }
local function readStats()
    local out = {}
    pcall(function()
        local stats = player():getStats()
        for _, k in ipairs(FROZEN_STATS) do
            if CharacterStat[k] then out[k] = stats:get(CharacterStat[k]) end
        end
    end)
    -- Panik 0'da tutulur: kayıttan kalan panik (önceki koşudaki zombiler) yoksa bütün koşu boyunca
    -- sabitlenip kalp atışı ve panik sesleri hiç susmuyordu.
    if out.PANIC then out.PANIC = 0 end
    return out
end
local function holdStats(values)
    pcall(function()
        local stats = player():getStats()
        for k, v in pairs(values) do stats:set(CharacterStat[k], v) end
    end)
end

local function keepTestSpeed()
    local s = getGameSpeed()
    if s >= 2 then run.speed = s end
    if s == 1 then s = run.speed or TEST_SPEED end
    if s >= 2 and (getGameSpeed() ~= s or getGameTime():getTrueMultiplier() < SPEED_FACTOR[s]) then setSpeed(s) end
end
Events.OnTick.Add(function()
    if not run then return end
    local r = run.current
    local ghost = not (r and (r.test.keepSpeed or r.test.visible))
    if player():isGhostMode() ~= ghost then player():setGhostMode(ghost, true) end
    if not (r and r.test.keepSpeed) then keepTestSpeed() end
    run.stats = run.stats or readStats()
    holdStats(run.stats)
    if not r then
        startNext()
        return
    end
    -- Test kodunda bir Lua/Java hatası olursa Kahlua coroutine'i yarıda bırakır (durumu "suspended" olmaz);
    -- bir sonraki karede bu görülür, test ERROR sayılır ve sıradakine geçilir.
    if r.resumed and coroutine.status(r.co) ~= "suspended" and coroutine.status(r.co) ~= "dead" then
        finishTest(r, "ERROR", "test code threw an error, see the stack trace above this line in console.txt")
        return
    end
    r.resumed = true
    local okCall, ok, a, b = pcall(coroutine.resume, r.co)
    if not okCall or not ok then
        finishTest(r, "ERROR", tostring(okCall and a or ok))
    elseif a == SKIP then
        finishTest(r, "SKIP", tostring(b))
    elseif coroutine.status(r.co) == "dead" then
        if #r.failures == 0 then
            finishTest(r, "PASS")
        else
            finishTest(r, "FAIL", table.concat(r.failures, "; "))
        end
    end
end)

-- Oyun testin ortasında kapandıysa: Emily'nin modu / evi ve senin ayarların testten önceki haline döner.
Events.OnGameStart.Add(function()
    pcall(function()
        local st = state()
        local b = st and st.testBackup
        if not b then return end
        for _, k in ipairs({ "mode", "hx", "hy", "hz", "wx", "wy", "wz", "task", "leaveItems", "keepJunk" }) do st[k] = b[k] end
        local p = player()
        p:setGodMod(b.god or false, true)
        p:setInvisible(b.invisible or false, true)
        p:setGhostMode(b.ghost or false, true)
        st.testBackup = nil
        out("restored Emily's mode (%s) and your settings from a test run that did not finish", tostring(st.mode))
    end)
end)

-- ---------------------------------------------------------------- stüdyo (canlı kontrol)
-- wp_autotest.ps1 -Studio: oyun açık kalır, bu "test" Zomboid\Lua\WP_studio.txt'yi okur. Dosyanın ilk satırı
-- "-- id=<yeni bir şey>"; id değişince geri kalanı Lua olarak çalışır (wait() kullanılabilir). Komutlarda S (Studio)
-- yardımcıları: S.look, S.go, S.start, S.stop, S.shot, S.burst, S.hour, S.zoom, S.fire, S.scan, S.status.
-- Çıktı WP_test_results.txt'ye. "S.quit = true" ile biter; her şey (görünüş, Emily, ateşler) geri alınır.
local Studio = {}
WP_STUDIO = Studio

function Studio.setup(t)
    local p, st = player(), state()
    local vis = p:getHumanVisual()
    local function try(fn) local ok, v = pcall(fn); return ok and v or nil end
    local was = { female = p:isFemale(), skin = try(function() return vis:getSkinTexture() end),
        skinIndex = try(function() return vis:getSkinTextureIndex() end), hair = vis:getHairModel(),
        beard = vis:getBeardModel(), color = vis:getHairColor(), beardColor = vis:getBeardColor(), custom = st.custom,
        worn = {}, speed = getGameSpeed() }
    local worn = p:getWornItems()
    for i = 0, worn:size() - 1 do
        local w = worn:get(i)
        table.insert(was.worn, { loc = w:getLocation(), item = w:getItem() })
    end
    Studio.added = {}
    Studio.t = t
    onCleanup(function()
        local TG = GF.together
        if TG.active() then TG.stop("studio cleanup") end
        photoSilence(false)
        if Photo.zoomed and Photo.zoomed ~= 0 then
            local back = -Photo.zoomed
            for _ = 1, math.abs(back) do getCore():doZoomScroll(0, back < 0 and -1 or 1) end
            Photo.zoomed = 0
        end
        pcall(function() getClimateManager():getClimateFloat(5):setEnableOverride(false) end)
        Studio.undress()
        for _, w in ipairs(was.worn) do pcall(function() p:setWornItem(w.loc, w.item) end) end
        p:setFemale(was.female)
        p:getDescriptor():setFemale(was.female)
        vis:setHairModel(was.hair)
        vis:setBeardModel(was.beard or "")
        if type(was.skin) == "string" and was.skin ~= "" then vis:setSkinTextureName(was.skin) end
        if was.skinIndex then pcall(function() vis:setSkinTextureIndex(was.skinIndex) end) end
        if was.color then vis:setHairColor(was.color) end
        if was.beardColor then vis:setBeardColor(was.beardColor) end
        p:resetModel()
        st.custom = was.custom
        setSpeed(was.speed > 0 and was.speed or 2)
    end)
    setSpeed(1)
    photoSilence(true)
    pcall(function()
        local clim = getClimateManager()
        if clim:getWeatherPeriod():isRunning() then clim:stopWeatherAndThunder() end
        local fog = clim:getClimateFloat(5)
        fog:setEnableOverride(true)
        fog:setOverride(0, 1)
    end)
    Photo.cur = "isometric"
end

function Studio.undress()
    local p = player()
    for _, item in ipairs(Studio.added or {}) do
        pcall(function()
            p:removeWornItem(item)
            p:getInventory():Remove(item)
        end)
    end
    Studio.added = {}
end

-- you: Photo.LOOKS anahtarı ("man" / "woman"); her: "male" / "female".
function Studio.look(you, her)
    local p, st = player(), state()
    if you then
        Studio.undress()
        dressPlayer(p, Photo.LOOKS[you], Studio.added)
    end
    if her then
        local custom = {}
        for k, v in pairs(st.custom or {}) do custom[k] = v end
        custom.Gender = her == "male" and 2 or 1
        if her == "male" then custom.Name = "Daniel" else custom.Name = nil end
        st.custom = custom
        waitUntil(function()
            local n = npc()
            return (st.gender or "female") == her and n and not n:isDead() and n:getCurrentSquare() ~= nil
        end, 30000)
    end
end

local function bringEmily(range)
    local p = player()
    waitUntil(function()
        local n = npc()
        return n and not n:isDead() and n:getCurrentSquare() ~= nil and dist(n, p) < 20
    end, 20000)
    if not npc() then return end
    GF.command(p, "follow")
    local free = function(q)
        return q:TreatAsSolidFloor() and q:isFree(false) and not p:getCurrentSquare():isBlockedTo(q)
    end
    local s = findSquare(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), 1, range or 2, free)
    if s then GF.move.placeAt(npc(), s) end
end

function Studio.go(x, y, z)
    local p = player()
    z = z or 0
    p:teleportTo(x + 0.5, y + 0.5, z)
    waitUntil(function() return sq(x + 30, y + 30, z) ~= nil and sq(x - 30, y - 30, z) ~= nil end, 20000)
    wait(1500)
    local list = getCell():getZombieList()
    for i = list:size() - 1, 0, -1 do
        local zz = list:get(i)
        if zz ~= GF.npc and not zz:isDead() and not GF.isOtherCompanion(zz) and dist(zz, p) <= 30 then
            pcall(function() zz:removeFromWorld(); zz:removeFromSquare() end)
        end
    end
    bringEmily(2)
    wait(800)
end

function Studio.face(dir)
    pcall(function() player():setDir(IsoDirections[dir]) end)
end

function Studio.start(kind, pick)
    local TG, p = GF.together, player()
    if TG.active() then TG.stop("studio") ; wait(800) end
    bringEmily(3)
    wait(500)
    if TG.start(p, kind, pick) ~= true then
        out("studio: %s did not start: %s", kind, tostring(TG.problem(p, kind)))
        return false
    end
    local ok = waitUntil(function() local c = TG.current(); return c and c.phase == "play" end, 40000)
    out("studio: %s %s", kind, ok and "playing" or "never got to playing")
    return ok
end

function Studio.stop()
    if GF.together.active() then GF.together.stop("studio") end
    wait(500)
end

function Studio.shot(name) Photo.shot("studio_" .. name) end
function Studio.burst(name, n, ms) Photo.shot("studio_" .. name, { n or 40, ms or 100 }) end
function Studio.hour(h) getGameTime():setTimeOfDay(h) end
function Studio.zoom(n) Photo.zoom(n) end

-- Yanan kamp ateşi (x, y) karesine; bitince kaldırılır.
function Studio.fire(x, y, z)
    local s = sq(x, y, z or 0)
    if not s or not SCampfireSystem or not SCampfireSystem.instance then out("studio: no campfire there"); return end
    local fire = SCampfireSystem.instance:addCampfire(s)
    if not fire then out("studio: campfire not placed"); return end
    table.insert(ctx.fires, fire)
    pcall(function() fire:addFuel(120) end)
    pcall(function() fire:lightFire() end)
    out("studio: campfire at %d,%d", x, y)
end

-- r kare içindeki yataklar, koltuklar, şömineler, kamp ateşleri (oda adıyla).
function Studio.scan(r)
    r = r or 30
    local p = player()
    local F = GF.together.furn
    local cx, cy, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local seen = {}
    for x = cx - r, cx + r do
        for y = cy - r, cy + r do
            local s = sq(x, y, z)
            if s then
                local what = nil
                if F.bedAt(s) then what = "bed" elseif F.couchAt(s) then what = "couch" end
                if not what then
                    local objs = s:getObjects()
                    for k = 0, objs:size() - 1 do
                        local spr = objs:get(k):getSprite()
                        local n = spr and spr:getName() or ""
                        if string.find(n, "fireplace", 1, true) then what = "fireplace " .. n end
                    end
                end
                if what then
                    local room = s:getRoom() and s:getRoom():getName() or (s:isOutside() and "outside" or "?")
                    local key = what .. room .. math.floor(x / 3) .. math.floor(y / 3)
                    if not seen[key] then
                        seen[key] = true
                        out("scan: %s at %d,%d (%s)", what, x, y, room)
                    end
                end
            end
        end
    end
end

function Studio.status()
    local p, n, c = player(), npc(), GF.together.current()
    out("status: you %d,%d,%d hour %.1f, Emily %s, together %s", math.floor(p:getX()), math.floor(p:getY()),
        math.floor(p:getZ()), getGameTime():getTimeOfDay(), n and string.format("%d,%d", math.floor(n:getX()),
        math.floor(n:getY())) or "-", c and (c.kind or "?") .. " " .. tostring(c.phase) or "-")
end

test("studio", "studio: live control", function(t)
    needEmily()
    Studio.setup(t)
    Studio.quit = false
    local compile = loadstring or load
    out("studio ready (loadstring %s)", tostring(compile ~= nil))
    local last = nil
    while not Studio.quit do
        local r = getFileReader("WP_studio.txt", false)
        if r then
            local first = r:readLine()
            local id = first and first:match("^%-%-%s*id=(%S+)")
            local body = {}
            if id and id ~= last then
                local line = r:readLine()
                while line do
                    table.insert(body, line)
                    line = r:readLine()
                end
            end
            r:close()
            if id and id ~= last then
                last = id
                local fn, err = compile(table.concat(body, "\n"))
                if not fn then
                    out("studio %s: compile error: %s", id, tostring(err))
                else
                    local co = coroutine.create(fn)
                    while true do
                        local ok, e = coroutine.resume(co)
                        if not ok then
                            out("studio %s: error: %s", id, tostring(e))
                            break
                        end
                        if coroutine.status(co) == "dead" then break end
                        coroutine.yield()
                    end
                    out("studio %s: done", id)
                end
            end
        end
        wait(300)
    end
end, { keepSpeed = true, visible = true })

-- Ekranın üstünde ilerleme: hangi testte olduğu, kaç saniyedir sürdüğü, son sonuçlar; bitince 20 sn özet.
local STATUS_TEXT = { PASS = "UI_WP_Test_Pass", FAIL = "UI_WP_Test_Fail", ERROR = "UI_WP_Test_Error", SKIP = "UI_WP_Test_Skip" }
local STATUS_COLOR = { PASS = { 0.5, 1, 0.5 }, FAIL = { 1, 0.45, 0.4 }, ERROR = { 1, 0.3, 0.8 }, SKIP = { 0.75, 0.75, 0.75 } }
Events.OnPostUIDraw.Add(function()
    if T.photo then return end
    local summary = T.lastSummary
    if not run and not (summary and now() < summary.untilT) then return end
    local tm = getTextManager()
    local font = UIFont.Medium
    local lh = tm:getFontHeight(font) + 2
    local rows = {}
    if run then
        local r = run.current
        local name = r and r.test.name or "..."
        local secs = r and (now() - r.started) / 1000 or 0
        table.insert(rows, { getText("UI_WP_Test_Progress", run.index, #run.list, name, string.format("%.0f", secs),
            string.format("%.0f", speedFactor())), { 1, 1, 1 } })
        for _, e in ipairs(run.recent) do
            table.insert(rows, { getText(STATUS_TEXT[e.status]) .. "  " .. e.name, STATUS_COLOR[e.status] })
        end
    else
        local c = summary.counts
        table.insert(rows, { getText("UI_WP_Test_Done", c.PASS or 0, c.FAIL or 0, c.ERROR or 0, c.SKIP or 0), { 1, 1, 1 } })
    end
    local w = 0
    for _, row in ipairs(rows) do w = math.max(w, tm:MeasureStringX(font, row[1])) end
    local x = (getCore():getScreenWidth() - w) / 2
    local y = 60
    for i, row in ipairs(rows) do
        local c = row[2]
        tm:DrawString(font, x + 1, y + (i - 1) * lh + 1, row[1], 0, 0, 0, 0.9)
        tm:DrawString(font, x, y + (i - 1) * lh, row[1], c[1], c[2], c[3], 1)
    end
end)

-- Yere sağ tık menüsü.
Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test or not showOption or not showOption:getValue() then return end
    local opt = context:addOption(getText("UI_WP_Test_Menu"))
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    if run then
        sub:addOption(getText("UI_WP_Test_Stop"), nil, T.stop)
        return
    end
    for _, g in ipairs(GROUPS) do
        sub:addOption(getText(g.label), g.id, T.run)
    end
end)
