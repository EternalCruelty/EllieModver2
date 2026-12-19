-- Emily menüsü: bir tuşa (varsayılan K, Seçenekler > Modlar'dan değiştirilebilir) basınca açılan daire (radyal) menü.
-- Ana menü: Sohbet, Takip et / Bekle / Ev, Görevler (yalnızca evdeyken), Ev kuralları, Çanta, Eşyalar, Görünüm, Sıfırla.
-- Alt menüler kendi dairesini açar; "Geri" ana menüye döner.
require "ISUI/ISRadialMenu"
require "ISUI/ISDPadWheels"
require "WP_Companion"
require "WP_CompanionTalk"
require "WP_CompanionChores"
require "WP_CompanionGear"
require "WP_CompanionStyle"
require "WP_CompanionHeart"
require "WP_CompanionTogether"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF

local MENU_KEY = Keyboard.KEY_K or 37
local menuKey
if PZAPI and PZAPI.ModOptions then
    local page = PZAPI.ModOptions:getOptions("GirlfriendMod") or PZAPI.ModOptions:create("GirlfriendMod", "Girlfriend Mod (In the Spirit of Kate)")
    menuKey = page:addKeyBind("companionMenu", getText("UI_WP_CompanionMenuKey"), MENU_KEY)
end

-- Menü tuşu (Seçenekler > Modlar'dan değişmiş olabilir); ilk tanışmadaki ipucu gösterir (WP_CompanionTalk).
function GF.menuKey()
    return menuKey and menuKey:getValue() or MENU_KEY
end

local function icon(name)
    return getTexture("media/ui/emotes/" .. name .. ".png")
end

local TOPICS = {
    { "Situation", "IGUI_WP_GF_Menu_Chat", "thumbsup" },
    { "HowAreYou", "IGUI_WP_GF_Menu_HowAreYou", "undecided" },
    { "AboutHer", "IGUI_WP_GF_Menu_AboutHer", "shrug" },
    { "Joke", "IGUI_WP_GF_Menu_Joke", "clap" },
    { "Compliment", "IGUI_WP_GF_Menu_Compliment", "thankyou" },
    { "Plan", "IGUI_WP_GF_Menu_Plan", "comehere" },
}

local showMain

local function openMenu(player)
    local num = player:getPlayerNum()
    local menu = getPlayerRadialMenu(num)
    menu:clear()
    menu:setX(getPlayerScreenLeft(num) + getPlayerScreenWidth(num) / 2 - menu:getWidth() / 2)
    menu:setY(getPlayerScreenTop(num) + getPlayerScreenHeight(num) / 2 - menu:getHeight() / 2)
    return menu
end

-- Menü controller'dan (D-pad yukarı) mı açıldı? K ile açılan menüye joypad odağı verilirse
-- fare tıklamaları yok sayılıyor ve bırakılacak D-pad tuşu olmadığı için menü takılı kalıyordu.
local padMode = false

-- Controller'da A, imlecin gösterdiği dilimi seçer (alt menülerde D-pad'e yeniden basmak gerekmesin).
-- Paylaşılan menüyü başka biri yeniden kurarsa slices tablosu değişir ve vanilla davranışa dönülür.
local function onPadDown(self, button, joypadData)
    if button == Joypad.AButton and self.gfSlices == self.slices then
        self:onJoypadButtonReleased(self.hideWhenButtonReleased, joypadData)
        return
    end
    ISRadialMenu.onJoypadDown(self, button, joypadData)
end

local function showMenu(menu, player)
    menu:addToUIManager()
    if padMode and JoypadState.players[player:getPlayerNum() + 1] then
        menu:setHideWhenButtonReleased(Joypad.DPadUp)
        menu.gfSlices = menu.slices
        menu.onJoypadDown = onPadDown
        setJoypadFocus(player:getPlayerNum(), menu)
        player:setJoypadIgnoreAimUntilCentered(true)
    end
end

local function talk(player, topic)
    WP.GFTalk(player, true, topic ~= "Situation" and topic or nil)
end

local function showTalk(player)
    local menu = openMenu(player)
    for _, t in ipairs(TOPICS) do
        menu:addSlice(getText(t[2]), icon(t[3]), talk, player, t[1])
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showMain, player)
    showMenu(menu, player)
end

local function showWeapons(player)
    local state = GF.state(player)
    local menu = openMenu(player)
    for _, it in ipairs(GF.giftableWeapons(player)) do
        menu:addSlice(getText("ContextMenu_WP_GF_GiveWeapon") .. ": " .. it:getDisplayName(), it:getTex(),
            GF.giveWeapon, player, it)
    end
    local arrows = player:getInventory():getCountType(GF.ARROW)
    if state.bow and arrows > 0 then
        menu:addSlice(getText("ContextMenu_WP_GF_GiveArrows", tostring(arrows)), GF.weaponTexture(GF.ARROW),
            GF.giveArrows, player)
    end
    for _, slot in ipairs({ "weapon", "bow" }) do
        if state[slot] then
            menu:addSlice(getText("ContextMenu_WP_GF_TakeWeapon", GF.weaponLabel(state, slot)),
                GF.weaponTexture(state[slot].type), GF.takeWeapon, player, slot)
        end
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showMain, player)
    showMenu(menu, player)
end

-- Hediye ver: envanterdeki takılar (WP_CompanionHeart). Verince takar ve konuşur.
local function showGifts(player)
    local menu = openMenu(player)
    for _, it in ipairs(GF.heart.giftable(player)) do
        menu:addSlice(it:getDisplayName(), it:getTex(), GF.heart.give, player, it)
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showMain, player)
    showMenu(menu, player)
end

-- Birlikte (WP_CompanionTogether): Interact > grup (sevgi, dans, rahatlama, selamlaşma, oyun) > tür.
-- Süren bir şey varsa yalnız "Stop". Taş kağıt makasta bir de seçim (ya da rastgele).
local TOGETHER_ICON = { hug = "comehere", kiss = "thankyou", shake = "salute", bump = "thumbsup", secret = "clap",
    dance = "group", dance2 = "followbehind", dance3 = "group_green", free = "clap", sit = "sit_on",
    lapYou = "sit_on", lapHer = "sit_on", massageHer = "thankyou", massageYou = "thankyou", bed = "sit_off",
    rps = "thumbsup", rock = "freeze", paper = "wavehello", scissors = "yes" }
local showTogether

local function showRps(player)
    local menu = openMenu(player)
    local T = GF.together
    for _, pick in ipairs(T.RPS) do
        menu:addSlice(getText("IGUI_WP_GF_Together_RPS_" .. pick), icon(TOGETHER_ICON[pick]), T.start, player, "rps", pick)
    end
    menu:addSlice(getText("IGUI_WP_GF_Together_RPS_Random"), icon("undecided"), T.start, player, "rps")
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showTogether, player)
    showMenu(menu, player)
end

local function showTogetherGroup(player, kinds)
    local menu = openMenu(player)
    local T = GF.together
    for _, kind in ipairs(kinds) do
        if kind == "rps" then
            menu:addSlice(GF.text("IGUI_WP_GF_Together_Menu_rps"), icon(TOGETHER_ICON.rps), showRps, player)
        else
            menu:addSlice(GF.text("IGUI_WP_GF_Together_Menu_" .. kind), icon(TOGETHER_ICON[kind] or "thumbsup"),
                T.start, player, kind)
        end
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showTogether, player)
    showMenu(menu, player)
end

showTogether = function(player)
    local menu = openMenu(player)
    local T = GF.together
    if T.active() then
        menu:addSlice(getText("IGUI_WP_GF_Together_Menu_Stop"), icon("stop"), T.stop, "menu")
    else
        for _, g in ipairs(T.MENU) do
            menu:addSlice(getText("IGUI_WP_GF_Together_Group_" .. g[1]), icon(g[3]), showTogetherGroup, player, g[2])
        end
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showMain, player)
    showMenu(menu, player)
end
-- Testler (WP_Tests) menüyü açıp dilimlerine bakabilsin.
GF.togetherMenu = { show = showTogether, group = showTogetherGroup, rps = showRps }

local TASKS = {
    { "auto", "gears" }, { "tidy", "comehere" }, { "forage", "moveout" }, { "cook", "fire" },
    { "clean", "freeze" }, { "fire", "fire" }, { "rest", "sit_on" },
}

local function showTasks(player)
    local state = GF.state(player)
    local menu = openMenu(player)
    for _, t in ipairs(TASKS) do
        local label = getText("IGUI_WP_GF_Task_" .. t[1])
        if (state.task or "auto") == t[1] then label = label .. " *" end
        menu:addSlice(label, icon(t[2]), GF.chores.setTask, player, t[1])
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showMain, player)
    showMenu(menu, player)
end

-- Ev kuralları (WP_CompanionChores: C.toggleRule): dilim, Emily'nin ne yaptığını gösterir (Açık = yapar).
-- leaveItems ve keepJunk "yapmaz" anlamında tutulur; menüde tersi gösterilir. Tıklayınca değişir, menü açık kalır.
local RULES = {
    { key = "leaveItems", label = "IGUI_WP_GF_Rule_Tidy" },
    { key = "keepJunk", label = "IGUI_WP_GF_Rule_Junk" },
}

local showRules

local function toggleRule(player, key)
    GF.chores.toggleRule(player, key)
    showRules(player)
end

showRules = function(player)
    local state = GF.state(player)
    if not state then return end
    local menu = openMenu(player)
    for _, r in ipairs(RULES) do
        local does = not state[r.key]
        local value = getText(does and "IGUI_WP_GF_Rule_On" or "IGUI_WP_GF_Rule_Off")
        menu:addSlice(getText(r.label, value), icon(does and "yes" or "no"), toggleRule, player, r.key)
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showMain, player)
    showMenu(menu, player)
end
-- Testler (WP_Tests) menüyü açıp hata vermediğine bakar.
GF.menuRules = showRules

local function showLoad(player)
    local state = GF.state(player)
    local menu = openMenu(player)
    if #GF.chores.carriableItems(player) > 0 then
        menu:addSlice(getText("IGUI_WP_GF_Menu_TakeLoad"), icon("yes"), GF.chores.takeLoad, player)
    end
    local n = GF.chores.carryCount(state)
    if n > 0 then
        menu:addSlice(getText("IGUI_WP_GF_Menu_GiveLoad", tostring(n)), icon("no"), GF.chores.giveLoad, player)
    end
    menu:addSlice(getText("IGUI_WP_GF_Menu_Back"), icon("back"), showMain, player)
    showMenu(menu, player)
end

-- Arabadayken (WP_Companion: GF.inCar): sohbet ve kalma / inme komutları: Takip et (seninle iner),
-- Bekle (sen insen de arabada kalır), Eve dön.
local function showCar(player, state)
    local menu = openMenu(player)
    if GF.npc then
        menu:addSlice(getText("ContextMenu_WP_GF_Talk"), icon("wavehello"), showTalk, player)
    end
    if state.mode ~= "follow" then
        menu:addSlice(getText("ContextMenu_WP_GF_Follow"), icon("followme"), GF.command, player, "follow")
    end
    if state.mode ~= "wait" then
        menu:addSlice(getText("ContextMenu_WP_GF_Wait"), icon("stop"), GF.command, player, "wait")
    end
    if state.mode ~= "home" and state.hx then
        menu:addSlice(getText("ContextMenu_WP_GF_GoHome"), icon("sit_on"), GF.command, player, "gohome")
    end
    showMenu(menu, player)
end

showMain = function(player)
    local state = GF.state(player)
    if GF.inCar(state) then return showCar(player, state) end
    local menu = openMenu(player)
    menu:addSlice(getText("ContextMenu_WP_GF_Talk"), icon("wavehello"), showTalk, player)
    menu:addSlice(getText("IGUI_WP_GF_Together_Menu"), icon("comehere"), showTogether, player)
    if state.mode ~= "follow" then
        menu:addSlice(getText("ContextMenu_WP_GF_Follow"), icon("followme"), GF.command, player, "follow")
    end
    if state.mode ~= "wait" then
        menu:addSlice(getText("ContextMenu_WP_GF_Wait"), icon("stop"), GF.command, player, "wait")
    end
    if state.mode ~= "home" and state.hx then
        menu:addSlice(getText("ContextMenu_WP_GF_GoHome"), icon("sit_on"), GF.command, player, "gohome")
    end
    menu:addSlice(getText("ContextMenu_WP_GF_Home"), icon("sit_on"), GF.command, player, "home")
    if state.mode == "home" then
        menu:addSlice(getText("IGUI_WP_GF_Menu_Tasks"), icon("salute"), showTasks, player)
    end
    -- Ev kuralları her zaman açılır: eve göndermeden önce de ayarlanabilsin.
    menu:addSlice(getText("IGUI_WP_GF_Menu_Rules"), icon("gears_green"), showRules, player)
    -- Çanta: fareyle pencere (WP_CompanionGear, 20 kg'lık depo); controller'da eski yük alt menüsü.
    menu:addSlice(getText("IGUI_WP_GF_Menu_Load"), icon("thumbsup"), padMode and showLoad or GF.gear.openBag, player)
    -- Eşyalar: fareyle pencere (silah + kıyafet, WP_CompanionGear); controller'da silah alt menüsü.
    menu:addSlice(getText("IGUI_WP_GF_Menu_Gear"), icon("gears"), padMode and showWeapons or GF.gear.open, player)
    if GF.heart and #GF.heart.giftable(player) > 0 then
        menu:addSlice(getText("IGUI_WP_GF_Menu_Gift"), icon("thankyou"), showGifts, player)
    end
    -- Görünüm penceresi (3D önizleme, WP_CompanionStyle) fareyle kullanılır; controller'da gösterilmez.
    if not padMode then
        menu:addSlice(getText("IGUI_WP_GF_Menu_Style"), icon("group"), GF.style.open, player)
    end
    menu:addSlice(getText("ContextMenu_WP_GF_Reset"), icon("freeze"), GF.reset, player)
    showMenu(menu, player)
end

local function canOpen(player)
    if not player then return false end
    -- Some mod load orders can leave a partially initialized player/menu context.
    -- Treat unavailable methods as "not ready" instead of throwing from the key event.
    local ok, dead = pcall(function() return player:isDead() end)
    if not ok or dead then return false end
    if type(GF.state) ~= "function" or type(GF.inCar) ~= "function" then return false end
    local stateOk, state = pcall(GF.state, player)
    if not stateOk or not state or state.dead then return false end
    local carOk, inCar = pcall(GF.inCar, state)
    if not carOk then return false end
    if inCar then return true end
    local vehicleOk, vehicle = pcall(function() return player:getVehicle() end)
    return GF.npc ~= nil and vehicleOk and not vehicle
end

Events.OnKeyPressed.Add(function(key)
    if key ~= GF.menuKey() or isGamePaused() then return end
    local player = getPlayer()
    if not canOpen(player) then return end
    local menu = getPlayerRadialMenu(player:getPlayerNum())
    if menu:isReallyVisible() then
        menu:undisplay()
        return
    end
    padMode = false
    showMain(player)
end)

-- Controller: D-pad yukarı vanilla'da yakındaki arabanın ya da hayvanın menüsünü açar.
-- Yakında ikisi de yoksa Emily'nin menüsü açılır; varsa onların menüsüne bir "Emily" dilimi eklenir.
local vanillaDisplayUp = ISDPadWheels and ISDPadWheels.onDisplayUp
if vanillaDisplayUp then
    ISDPadWheels.onDisplayUp = function(joypadData)
        local menu = getPlayerRadialMenu(joypadData.player)
        local wasOpen = menu:isReallyVisible()
        vanillaDisplayUp(joypadData)
        local player = getSpecificPlayer(joypadData.player)
        if wasOpen or isGamePaused() or not canOpen(player) then return end
        padMode = true
        if menu:isEmpty() then
            showMain(player)
        elseif menu:isReallyVisible() then
            menu:addSlice(GF.name(), icon("wavehello"), showMain, player)
        end
    end
end
