-- Otomatik oyun içi test (geliştirici aracı; oyuncuda hiçbir şey yapmaz).
-- Workshop/GirlfriendMod/tools/wp_autotest.ps1 oyunu başlatmadan önce Zomboid/Lua/WP_autotest.txt dosyasını bırakır:
--   save=<kayıt klasörü>  mode=Sandbox  group=all  filter=<test adında geçen yazı, boş olabilir>  quit=1
--   speed=<2/3/4, boşsa testlerin varsayılanı 40x>
-- Ana menü: dosya varsa bir kez okunur ve boşaltılır (oyun sonra elle açılınca yeniden tetiklenmesin), kayıt yüklenir.
-- Oyunda: Emily doğunca WP testleri (WP_Tests) koşar; bitince sonuç Zomboid/Lua/WP_test_results.txt'de, durum
--   Zomboid/Lua/WP_autotest_status.txt'de (state=loading / ingame / running / done / failed). quit=1 ise oyun kapanır.
-- Ana menüyle oyun arasında Lua yeniden yüklenebildiği için ayarlar durum dosyasında taşınır.
require "WP_Companion"
require "WP_Tests"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF
local Auto = {}
WP.AutoTest = Auto

local FLAG, STATUS = "WP_autotest.txt", "WP_autotest_status.txt"
local EMILY_WAIT_MS = 180000
local SETTLE_MS = 5000
local QUIT_DELAY_MS = 3000

local function readConfig(name)
    local r = getFileReader(name, false)
    if not r then return nil end
    local cfg = {}
    local line = r:readLine()
    while line do
        local k, v = string.match(line, "^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k then cfg[k] = v end
        line = r:readLine()
    end
    r:close()
    return cfg
end
Auto.readConfig = readConfig

local function writeFile(name, text)
    local w = getFileWriter(name, true, false)
    if not w then return end
    w:write(text)
    w:close()
end

local function writeStatus(cfg, state, extra)
    local keys = { "save", "mode", "group", "filter", "quit", "speed", "new" }
    local out = { "state=" .. state }
    for _, k in ipairs(keys) do
        if cfg[k] then table.insert(out, k .. "=" .. cfg[k]) end
    end
    for k, v in pairs(extra or {}) do table.insert(out, k .. "=" .. tostring(v)) end
    writeFile(STATUS, table.concat(out, "\r\n") .. "\r\n")
    print("[WP AUTOTEST] " .. state .. (extra and extra.error and (": " .. tostring(extra.error)) or ""))
end
Auto.writeStatus = writeStatus

-- Oyundan doğrudan masaüstüne çıkmak (quitToDesktop) karakteri kaydetmiyordu: test kaydı bir sonraki açılışta
-- karakter oluşturma ekranına düşüyordu. Önce oyunun "Kaydet ve çık"ı (Core.quit: kaydedip ana menüye döner),
-- ana menüde durum dosyası "done/failed" ve quit=1 görülünce masaüstüne çıkılır (Auto.onMenuTick).
local function quitGame(cfg)
    if cfg.quit ~= "1" then return end
    if MainScreen.instance and MainScreen.instance.inGame then
        getCore():quit()
    else
        getCore():quitToDesktop()
    end
end

-- ---------------------------------------------------------------- ana menü: kaydı yükle

local menuChecked = false
local menuTicks = 0

-- Kayıttaki modlardan bu oyun sürümünde bulunmayanlar (güncellenmemiş modlar) varsa oyun "Error loading savefile"
-- penceresinde Evet bekliyordu. Evet'in yaptığı burada yapılır (MainScreen.onCheckSavefileModalClick): eksikler
-- kaydın mod listesinden çıkarılır, mods.txt yeniden yazılır. Yalnız test kopyasında olur; çıkarılanlar
-- durum dosyasına yazılır. Eksik yoksa false.
local function dropMissingMods(cfg)
    local saveInfo = getSaveInfo(getWorld():getWorld())
    if not saveInfo or not saveInfo.activeMods or not saveInfo.saveDir then return false end
    local missing = MainScreen.getMissingMods(saveInfo.activeMods)
    if #missing == 0 then return false end
    local ids = {}
    for _, m in ipairs(missing) do table.insert(ids, tostring(m)) end
    local currentMods = ActiveMods.getById("currentGame")
    currentMods:copyFrom(saveInfo.activeMods)
    currentMods:checkMissingMods()
    currentMods:checkMissingMaps()
    manipulateSavefile(saveInfo.saveDir, "WriteModsDotTxt")
    writeStatus(cfg, "loading", { skippedMods = table.concat(ids, ",") })
    return true
end

-- Oyunun "Devam et"i (MainScreen.continueLatestSave) ile aynı yol; kayıt sürümü eskiyse çıkan "dönüştürülsün mü"
-- penceresinde beklememek için sürüm kontrolü atlanır (yüklenen kayıt zaten bir kopya).
-- Test kaydı yoksa (new=1) sıfırdan kurulur: oyuncunun kaydı hiç kullanılmaz. Oyunun "Yeni oyun" adımlarının
-- aynısı (NewGameScreen, CharacterCreationProfession.initWorld, CharacterCreationMain "Next"): ana menüdeki mod
-- listesi, varsayılan sandbox ayarları, rastgele karakter (işsiz). Başlangıç yeri olarak Rosewood itfaiyesi
-- verilir; oyun bunu yok sayıp varsayılan doğum noktasına koyabiliyor (ilk kurulumda 10637,10267, Muldraugh).
-- Testler yakındaki binayı / merdiveni kendileri arar. Sonraki koşular bu kaydı yükler ve kaldığı yerden sürer.
local NEW_SPAWN = { x = 8128, y = 11733, z = 0 }
local function createSave(cfg)
    local currentMods = ActiveMods.getById("currentGame")
    currentMods:copyFrom(ActiveMods.getById("default"))
    getWorld():setGameMode(GameMode.SANDBOX:toString())
    MainScreen.instance:setDefaultSandboxVars()
    getWorld():setMap("Muldraugh, KY")
    getWorld():setWorld(cfg.save)
    local desc = MainScreen.instance.desc or SurvivorFactory.CreateSurvivor()
    MainScreen.instance.desc = desc
    pcall(function()
        local prof = CharacterProfession and CharacterProfession.UNEMPLOYED
        if prof then desc:setCharacterProfession(prof) end
    end)
    getWorld():setLuaPlayerDesc(desc)
    getWorld():getLuaTraits():clear()
    getWorld():setLuaPosX(NEW_SPAWN.x)
    getWorld():setLuaPosY(NEW_SPAWN.y)
    getWorld():setLuaPosZ(NEW_SPAWN.z)
    createWorld(cfg.save)
    GameWindow.doRenderEvent(false)
    forceChangeState(LoadingQueueState.new())
end

local function loadSave(cfg)
    if cfg.new == "1" then return createSave(cfg) end
    local mode = cfg.mode or "Sandbox"
    if mode == "Sandbox" then
        getWorld():setGameMode(GameMode.SANDBOX)
        getWorld():setWorld(cfg.save)
        MainScreen.instance:setDefaultSandboxVars()
        -- Eksik mod çıkarıldıysa Evet'teki gibi Lua sıfırlanmadan devam edilir.
        MainScreen.continueLatestSaveAux(dropMissingMods(cfg), false)
    else
        MainScreen.continueLatestSave(mode, cfg.save)
    end
end

local exitChecks = 0
function Auto.onMenuTick()
    -- Test bittikten sonra kaydedilip ana menüye dönüldüyse masaüstüne çık.
    exitChecks = exitChecks + 1
    if exitChecks % 30 == 0 and MainScreen and MainScreen.instance and not MainScreen.instance.inGame then
        local st = readConfig(STATUS)
        if st and (st.state == "done" or st.state == "failed") and st.quit == "1" and not st.exited then
            writeStatus(st, st.state, { exited = 1, pass = st.pass, fail = st.fail, errors = st.errors, skip = st.skip,
                error = st.error })
            getCore():quitToDesktop()
            return
        end
    end
    if menuChecked then return end
    -- Ana menü paneli kurulup bir iki saniye otursun.
    if not (MainScreen and MainScreen.instance and MainScreen.instance.bottomPanel) then return end
    menuTicks = menuTicks + 1
    if menuTicks < 60 then return end
    menuChecked = true
    local cfg = readConfig(FLAG)
    if not cfg or not cfg.save or cfg.save == "" then return end
    writeFile(FLAG, "")
    writeStatus(cfg, "loading")
    local ok, err = pcall(loadSave, cfg)
    if not ok then
        writeStatus(cfg, "failed", { error = "loading the save: " .. tostring(err) })
        quitGame(cfg)
    end
end

-- ---------------------------------------------------------------- oyunda: testleri koştur

local run = nil

function Auto.onGameStart()
    local cfg = readConfig(STATUS)
    if not cfg or cfg.state ~= "loading" then return end
    run = { cfg = cfg, phase = "wait", since = getTimestampMs() }
    writeStatus(cfg, "ingame")
end

-- Açılışta çıkan "Survival Guide" penceresi oyunu duraklatıyor ve testler hiç başlamıyordu. Test sürerken rehber
-- kapatılır, oyun durmuşsa normal hıza alınır (yalnız otomatik testte; oyuncunun ayarına dokunulmaz).
local function keepGoing()
    local guide = SurvivalGuide and SurvivalGuide.instance
    if guide and guide:isVisible() then
        guide:setVisible(false)
        print("[WP AUTOTEST] closed the survival guide")
    end
    local speed = UIManager.getSpeedControls and UIManager.getSpeedControls()
    if speed and speed:getCurrentGameSpeed() == 0 then
        speed:SetCurrentGameSpeed(1)
        print("[WP AUTOTEST] unpaused the game")
    end
end
Auto.keepGoing = keepGoing

function Auto.onTick()
    if not run then return end
    local now = getTimestampMs()
    local cfg = run.cfg
    if run.phase == "wait" or run.phase == "running" then pcall(keepGoing) end
    if run.phase == "wait" then
        local npc = GF and GF.npc
        local player = getPlayer()
        if npc and player and not npc:isDead() then
            run.readyAt = run.readyAt or now
            if now - run.readyAt >= SETTLE_MS then
                run.phase = "running"
                writeStatus(cfg, "running")
                local filter = cfg.filter ~= "" and cfg.filter or nil
                local ok, err = pcall(WP.Tests.run, cfg.group or "all", filter, tonumber(cfg.speed))
                if not ok then
                    run.phase = "quit"
                    run.quitAt = now + QUIT_DELAY_MS
                    writeStatus(cfg, "failed", { error = "starting the tests: " .. tostring(err) })
                end
            end
        elseif now - run.since > EMILY_WAIT_MS then
            run.phase = "quit"
            run.quitAt = now + QUIT_DELAY_MS
            writeStatus(cfg, "failed", { error = "Emily did not show up within 3 minutes" })
        end
        return
    end
    if run.phase == "running" then
        local s = WP.Tests.lastSummary
        if s then
            local c = s.counts
            run.phase = "quit"
            run.quitAt = now + QUIT_DELAY_MS
            writeStatus(cfg, "done", { pass = c.PASS or 0, fail = c.FAIL or 0, errors = c.ERROR or 0, skip = c.SKIP or 0 })
        end
        return
    end
    if run.phase == "quit" and now >= run.quitAt then
        run.phase = "gone"
        quitGame(cfg)
    end
end

Events.OnFETick.Add(Auto.onMenuTick)
Events.OnGameStart.Add(Auto.onGameStart)
-- Oyun duraklıyken OnTick gelmiyor; OnTickEvenPaused her karede gelir (duraklamayı kaldırabilmek için).
if Events.OnTickEvenPaused then
    Events.OnTickEvenPaused.Add(Auto.onTick)
else
    Events.OnTick.Add(Auto.onTick)
end
