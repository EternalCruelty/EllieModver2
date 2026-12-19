-- Konuşma yazıları.
-- * Emily (zombi tabanlı): oyunun Say çağrıları zombide ya hiçbir şey yapmaz ya da oyuncuya özel koda girip
--   hata verir. Yazı doğrudan konuşma balonuna eklenir (addLineChatElement), kafasının üstünde açık pembe çıkar.
-- * Oyuncu: Viewpoint modu 3. şahıs görünümdeyken kendi konuşma yazısını ekranın ortasına (altyazı gibi)
--   koyar. Bu modun cümlelerini (diyalog, iç ses) o durumda biz çizeriz; yüksekliği
--   Seçenekler > Modlar > Girlfriend Mod'daki ayardan değişir. Başka görünümlerde oyunun kendi
--   konuşma yazısı kullanılır.
GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
-- İki mod da (Wilderness Progression: iç ses, Girlfriend Mod: Emily) bu dosyanın bir kopyasını taşır
-- (WP_SpeechText / GF_SpeechText); ikisi birlikte kuruluysa ilk yüklenen çalışır, öbürü hiçbir şey yapmaz.
if WP.speechTextLoaded then return end
WP.speechTextLoaded = true

local GF_COLOR = { 1.0, 0.78, 0.86 }
local MAX_LINES = 2

local heightOption
if PZAPI and PZAPI.ModOptions then
    local page = PZAPI.ModOptions:getOptions("GirlfriendMod") or PZAPI.ModOptions:create("GirlfriendMod", "Girlfriend Mod (In the Spirit of Kate)")
    heightOption = page:addSlider("speechHeight", getText("UI_WP_SpeechHeight"), 20, 80, 1, 58, getText("UI_WP_SpeechHeight_Tooltip"))
end

local lines = {}

-- Yazıların süresi oyun saatiyle (Emily'nin GF.clock'u): oyun hızlanınca yazılar da çabuk geçer.
local function clockNow()
    return (WP.GF and WP.GF.clock) and WP.GF.clock() or getTimestampMs()
end

-- Viewpoint'in görünüm sırası: isometric -> third -> first. Sıradaki "isometric" ise şu an 3. şahıstayız.
local function viewpointThirdPerson()
    local view = Viewpoint and Viewpoint.View
    if not view or not view.next then return false end
    local ok, nextView = pcall(view.next)
    return ok and nextView == "isometric"
end

function WP.npcSay(npc, text)
    if not npc or not text then return end
    local ok, err = pcall(npc.addLineChatElement, npc, text, GF_COLOR[1], GF_COLOR[2], GF_COLOR[3])
    if not ok then print("[WP] npcSay failed: " .. tostring(err)) end
end

-- WP.sayAsSubtitle (isteğe bağlı): true dönerse oyuncunun cümlesi kafasının üstü yerine altyazı olarak çıkar
-- (Emily ile aynı noktada dururken iki balon üst üste binmesin; WP_CompanionTogether).
function WP.playerSay(player, text)
    if not player or not text then return end
    local subtitle = WP.sayAsSubtitle and WP.sayAsSubtitle()
    if not subtitle and not viewpointThirdPerson() then
        player:Say(text)
        return
    end
    local now = clockNow()
    table.insert(lines, { text = text, from = now, to = now + math.min(7000, 2500 + #text * 60) })
    while #lines > MAX_LINES do table.remove(lines, 1) end
end

Events.OnPostUIDraw.Add(function()
    if #lines == 0 then return end
    local now = clockNow()
    for i = #lines, 1, -1 do
        if now >= lines[i].to then table.remove(lines, i) end
    end
    if #lines == 0 then return end
    local player = getPlayer()
    local num = player and player:getPlayerNum() or 0
    local w, h = getPlayerScreenWidth(num), getPlayerScreenHeight(num)
    local x = getPlayerScreenLeft(num) + w / 2
    local pct = heightOption and heightOption:getValue() or 58
    local lineH = getTextManager():getFontHeight(UIFont.Dialogue) + 2
    local y = getPlayerScreenTop(num) + h * pct / 100 - lineH * #lines
    local tm = getTextManager()
    for _, line in ipairs(lines) do
        local alpha = math.min(1, (line.to - now) / 600, (now - line.from) / 150 + 0.2)
        tm:DrawStringCentre(UIFont.Dialogue, x + 1, y + 1, line.text, 0, 0, 0, alpha * 0.8)
        tm:DrawStringCentre(UIFont.Dialogue, x, y, line.text, 1, 1, 1, alpha)
        y = y + lineH
    end
end)
