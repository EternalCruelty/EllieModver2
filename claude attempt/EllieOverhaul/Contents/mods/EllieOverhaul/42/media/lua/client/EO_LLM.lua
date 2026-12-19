-- Ellie Overhaul: local LLM client.
-- Zomboid's Lua cannot make HTTP POST requests, so the game talks to a tiny helper (tools/ellie_llm_bridge.py)
-- through plain files in Zomboid/Lua/:
--   EllieLLM_config.txt  mod -> bridge   endpoint, model, dialogue mode, show-at-start flag
--   EllieLLM_status.txt  bridge -> mod   heartbeat (beat), connected flag, endpoint it checked, model, error
--   EllieLLM_req.txt     mod -> bridge   one chat request (id, system, user, ..., end=1)
--   EllieLLM_resp.txt    bridge -> mod   the answer for that id (id, ok, text/error, end=1)
-- Line breaks inside values are written as \n and backslashes as \\.
require "WP_Companion"
require "WP_CompanionTalk"

EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul
GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod
local GF = WP.GF

local LLM = { pool = {}, wanted = {}, fails = 0, bridgeAlive = false, serverOk = false, model = "", err = "" }
EO.LLM = LLM

LLM.cfg = { endpoint = "http://localhost:11434", model = "local", mode = "ellie", showAtStart = "1" }
LLM.windowOpen = false

local FILE_CONFIG, FILE_STATUS = "EllieLLM_config.txt", "EllieLLM_status.txt"
local FILE_REQ, FILE_RESP = "EllieLLM_req.txt", "EllieLLM_resp.txt"
local REQUEST_TIMEOUT_MS = 300000
local BRIDGE_STALE_MS = 8000
local CONNECT_TIMEOUT_MS = 10000
local PREFETCH_MS = 30000
local MANUAL_WAIT_MS = 20000
local POOL_MAX = 3

-- ---------------------------------------------------------------- config and Java transport

local FILE_CONFIG = "EllieLLM_config.txt"
local REQUEST_TIMEOUT_MS = 300000
local CONNECT_TIMEOUT_MS = 10000
local PREFETCH_MS = 30000
local MANUAL_WAIT_MS = 20000
local POOL_MAX = 3

local function trim(s)
    return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function readKV(name)
    local r = getFileReader(name, false)
    if not r then return nil end
    local kv = {}
    local line = r:readLine()
    while line do
        local k, v = string.match(line, "^([%w_]+)=(.*)$")
        if k then kv[k] = v end
        line = r:readLine()
    end
    r:close()
    return kv
end

local function writeFile(name, text)
    local w = getFileWriter(name, true, false)
    if not w then return false end
    w:write(text)
    w:close()
    return true
end

function LLM.loadConfig()
    local kv = readKV(FILE_CONFIG)
    if not kv then return end
    for k, v in pairs(kv) do
        if LLM.cfg[k] ~= nil then LLM.cfg[k] = v end
    end
end

function LLM.saveConfig()
    local lines = {}
    for _, k in ipairs({ "endpoint", "model", "mode", "showAtStart" }) do
        table.insert(lines, k .. "=" .. tostring(LLM.cfg[k]))
    end
    writeFile(FILE_CONFIG, table.concat(lines, "\n") .. "\n")
end

local function javaAvailable()
    if type(EllieLLMAvailable) ~= "function" then
        print("[EllieOverhaul][LLM] EllieLLMAvailable global is missing")
        return false
    end
    local ok, available = pcall(EllieLLMAvailable)
    if not ok then
        print("[EllieOverhaul][LLM] EllieLLMAvailable call failed: " .. tostring(available))
        return false
    end
    print("[EllieOverhaul][LLM] EllieLLMAvailable returned " .. tostring(available))
    return available == true
end

local function pollStatus(now)
    LLM.bridgeAlive = javaAvailable()
    LLM.serverOk = LLM.bridgeAlive
    LLM.model = LLM.cfg.model or ""
    LLM.err = LLM.bridgeAlive and "" or "ZombieBuddy Java bridge unavailable; verify its JAR and mod.info"
    if LLM.connecting and (LLM.bridgeAlive or now - LLM.connectingSince > CONNECT_TIMEOUT_MS) then
        LLM.connecting = false
    end
end

function LLM.connect(endpoint)
    endpoint = trim(endpoint)
    if endpoint == "" then endpoint = "http://localhost:11434" end
    LLM.cfg.endpoint = endpoint
    LLM.saveConfig()
    LLM.connecting = true
    LLM.connectingSince = getTimestampMs()
    LLM.serverOk = false
    LLM.pollNow = true
end

function LLM.statusText()
    if LLM.connecting then return "Checking Java transport...", { 1, 0.85, 0.3 } end
    if not LLM.bridgeAlive then return "Java bridge unavailable", { 1, 0.4, 0.4 } end
    return "Java transport ready - Ollama is checked when a request is sent", { 0.45, 0.95, 0.5 }
end

function LLM.ready()
    if EO.mode ~= "llm" or not javaAvailable() then return false end
    return not LLM.cooldownUntil or getTimestampMs() >= LLM.cooldownUntil
end

-- ---------------------------------------------------------------- requests

local inflight = nil
local queue = {}

local function finish(job, text, err)
    if err then
        LLM.fails = LLM.fails + 1
        if LLM.fails >= 3 then
            LLM.fails = 0
            LLM.cooldownUntil = getTimestampMs() + 60000
            print("[EllieOverhaul] LLM failed 3 times in a row (" .. tostring(err) .. "), pausing for 60 s")
        end
    else
        LLM.fails = 0
    end
    local ok, e = pcall(job.cb, text, err)
    if not ok then print("[EllieOverhaul] LLM callback error: " .. tostring(e)) end
end

local function sendNow(job)
    job.id = tostring(getTimestampMs()) .. "-" .. tostring(ZombRand(1000000))
    job.sentAt = getTimestampMs()
    print("[EllieOverhaul][LLM] Preparing submit id=" .. job.id
        .. " endpoint=" .. tostring(LLM.cfg.endpoint)
        .. " model=" .. tostring(LLM.cfg.model)
        .. " chat=" .. tostring(job.chat == true))
    if type(EllieLLMSubmit) ~= "function" then
        print("[EllieOverhaul][LLM] EllieLLMSubmit global is missing")
        finish(job, nil, "ZombieBuddy did not expose EllieLLMSubmit")
        return false
    end
    inflight = job
    print("[EllieOverhaul][LLM] Calling EllieLLMSubmit id=" .. job.id)
    local ok, accepted = pcall(EllieLLMSubmit, job.id, LLM.cfg.endpoint, LLM.cfg.model,
        job.system, job.user, tostring(job.maxTokens or 220),
        job.chat == true, job.conversation or "")
    print("[EllieOverhaul][LLM] EllieLLMSubmit returned ok=" .. tostring(ok)
        .. " accepted=" .. tostring(accepted) .. " id=" .. job.id)
    if not ok or accepted ~= true then
        inflight = nil
        finish(job, nil, "Java bridge rejected request" .. (not ok and (": " .. tostring(accepted)) or ""))
        return false
    end
    return true
end

function LLM.request(system, user, cb, options)
    options = options or {}
    local job = { system = system, user = user, cb = cb, chat = options.chat == true,
        conversation = options.conversation }
    if inflight then
        if #queue >= 2 then return false end
        table.insert(queue, job)
        return true
    end
    return sendNow(job)
end

local function parseBridgeResult(raw)
    if not raw then return nil end
    local kv = {}
    for line in string.gmatch(raw, "[^\r\n]+") do
        local k, v = string.match(line, "^([%w_]+)=(.*)$")
        if k then kv[k] = v end
    end
    local function unescape(value)
        return (string.gsub(value or "", "\\(.)", function(c)
            if c == "n" then return "\n" end
            return c
        end))
    end
    return kv, unescape
end

local function pollResponse(now)
    if inflight and type(EllieLLMPoll) == "function" then
        local ok, raw = pcall(EllieLLMPoll)
        if not ok then
            print("[EllieOverhaul][LLM] EllieLLMPoll failed: " .. tostring(raw))
        elseif raw then
            print("[EllieOverhaul][LLM] EllieLLMPoll returned a result for active id=" .. tostring(inflight.id))
        end
        if ok and raw then
            local kv, unescape = parseBridgeResult(raw)
            if kv and kv.id == inflight.id and kv["end"] == "1" then
                local job = inflight
                inflight = nil
                print("[EllieOverhaul][LLM] Completed id=" .. tostring(job.id) .. " ok=" .. tostring(kv.ok))
                if kv.ok == "1" then finish(job, unescape(kv.text), nil)
                else finish(job, nil, unescape(kv.error) or "request failed") end
            elseif kv then
                print("[EllieOverhaul][LLM] Poll result did not match active id; received=" .. tostring(kv.id))
            else
                print("[EllieOverhaul][LLM] Poll returned an unparseable result")
            end
        end
    end
    if inflight and now - inflight.sentAt > REQUEST_TIMEOUT_MS then
        local job = inflight
        inflight = nil
        print("[EllieOverhaul] LLM request " .. tostring(job.id) .. " timed out")
        finish(job, nil, "timeout")
    end
    if not inflight and #queue > 0 then sendNow(table.remove(queue, 1)) end
end

-- ---------------------------------------------------------------- prompts

local SYSTEM = [[You write short dialogue for Ellie, a companion character in a Project Zomboid mod (a fan-made homage to the character Ellie from The Last of Us). Ellie travels with the player and they are close.
Voice: Ellie is 14. She is a sarcastic, quick-witted, guarded teenage survival friend who likes comics, drawing and guitar. She jokes under stress, but is loyal, curious and determined. Mild, occasional swearing is okay.
Hard boundaries: the relationship is strictly platonic, like trusted friends or found family. Never flirt, romance, court, sexualize, or make suggestive comments about Ellie. No dating, romantic compliments, kissing, cuddling, lap-sitting, massages, bed-sharing, or intimate touch. Do not describe her body or appearance in an adult or suggestive way. If asked for romance, politely redirect to friendship or survival.
Rules: write original lines only; never quote existing games, shows or books. Never mention being an AI or a mod. No emojis, stage directions or asterisks. Each line is at most 100 characters. Do not use the player's name more than once.
Format: 3 to 5 lines, each starting with E: (Ellie speaking) or P: (the player's character answering, brief and neutral). Output only those lines.]]

local HINT = {
    Campfire = "sitting together by a lit campfire",
    Night = "walking outside at night",
    AfterFight = "just after a fight with zombies",
    Rain = "caught in the rain outside",
    Hungry = "the player is hungry",
    Morning = "early morning",
    Tired = "the player is exhausted",
    Cold = "it is freezing",
    Random = "a quiet moment, small talk",
    Sad = "the player seems down",
    Bored = "nothing is happening, both are bored",
    Injured = "the player is hurt or bleeding",
    Home = "back at their safe base",
    HowAreYou = "the player asks how Ellie is doing",
    AboutHer = "the player asks Ellie about herself and her past",
    Joke = "the player asks Ellie for a zombie-apocalypse joke or pun",
    Plan = "the player asks what the plan is",
    WakeUp = "the player just woke up",
    Eating = "the player is eating",
    Working = "the player is busy building or crafting",
    Sitting = "the player is sitting down resting",
    Dark = "they are inside a dark building",
    Evening = "dusk, sun going down",
}
local PLAYER_FIRST = { HowAreYou = true, AboutHer = true, Joke = true, Plan = true }

local function level(player, kind)
    local ok, v = pcall(function() return player:getMoodles():getMoodleLevel(kind) end)
    return ok and v or 0
end

local function buildUser(ctx, player)
    local name = nil
    pcall(function() name = player:getDescriptor():getForename() end)
    local parts = {}
    table.insert(parts, "Situation: " .. HINT[ctx] .. ".")
    if name and name ~= "" then table.insert(parts, "The player's name is " .. name .. ".") end
    local hour = getGameTime():getHour()
    local where = player:isOutside() and "outside" or "indoors"
    local rain = false
    pcall(function() rain = getClimateManager():getPrecipitationIntensity() > 0.1 end)
    table.insert(parts, string.format("Time: %02d:00, %s%s.", hour, where, rain and ", raining" or ""))
    local needs = {}
    if level(player, MoodleType.HUNGRY) >= 2 then table.insert(needs, "hungry") end
    if level(player, MoodleType.TIRED) >= 2 then table.insert(needs, "tired") end
    if level(player, MoodleType.HYPOTHERMIA) >= 1 then table.insert(needs, "cold") end
    if level(player, MoodleType.BLEEDING) >= 1 then table.insert(needs, "bleeding") end
    if level(player, MoodleType.UNHAPPY) >= 2 then table.insert(needs, "unhappy") end
    if #needs > 0 then table.insert(parts, "The player is " .. table.concat(needs, ", ") .. ".") end
    if PLAYER_FIRST[ctx] then
        table.insert(parts, "The first line must be P: (the player speaking), then Ellie answers.")
    else
        table.insert(parts, "Ellie usually speaks first.")
    end
    table.insert(parts, "Write one short exchange.")
    return table.concat(parts, " ")
end

-- Reject generated exchanges that cross the age-appropriate, strictly platonic boundary.
-- Unsafe output is discarded; bundled Ellie dialogue remains the fallback.
local UNSAFE_PHRASES = {
    "i love you", "in love", "love you", "be my girlfriend", "be my boyfriend",
    "go on a date", "dating you", "date me", "kiss", "make out", "cuddle",
    "sexy", "seductive", "turn you on", "bed with me", "sleep together",
    "your body", "hot for you", "you're hot", "you are hot", "beautiful girl",
    "gorgeous", "sweetheart", "babe", "baby", "massage",
    "snuggle", "cuddle", "adore you", "my love", "darling", "romantic",
}
local function isSafeLine(body)
    local lower = string.lower(body or "")
    for _, phrase in ipairs(UNSAFE_PHRASES) do
        if string.find(lower, phrase, 1, true) then return false end
    end
    if string.find(lower, "%f[%a]hug%f[%A]") or string.find(lower, "%f[%a]lap%f[%A]") then
        return false
    end
    return true
end

-- Model output -> list of { who = "E"|"P", text = ... }, or nil if unusable.
local function parseExchange(text)
    local out, hasEllie = {}, false
    for line in string.gmatch(text or "", "[^\r\n]+") do
        local who, body = string.match(line, "^%s*([EePp]):%s*(.+)$")
        if who then
            body = string.gsub(body, "%*[^%*]*%*", "")
            body = string.gsub(body, "^[%s\"]+", "")
            body = string.gsub(body, "[%s\"]+$", "")
            if body ~= "" and not isSafeLine(body) then return nil end
            body = string.sub(body, 1, 100)
            if body ~= "" then
                who = string.upper(who)
                if who == "E" then hasEllie = true end
                table.insert(out, { who = who, text = body })
            end
        end
        if #out >= 6 then break end
    end
    if #out < 2 or not hasEllie then return nil end
    return out
end

-- ---------------------------------------------------------------- generated exchanges

local ALLOWED = {}
for ctx in pairs(HINT) do ALLOWED[ctx] = true end

local seq = 0
local ring = {}

-- Register a generated exchange under a string key so the game's own talk code can play it.
-- String keys do not disturb the numbered list the game counts with #.
local function installExchange(ctx, ex)
    seq = seq + 1
    local n = "llm" .. seq
    local speakers = {}
    for i, line in ipairs(ex) do
        speakers[i] = line.who == "E" and "G" or "P"
        EO.text["IGUI_WP_GF_" .. ctx .. "_" .. n .. "_" .. i] = line.text
    end
    WP.GFTalkData[ctx][n] = speakers
    table.insert(ring, { ctx = ctx, n = n, count = #ex })
    if #ring > 10 then
        local old = table.remove(ring, 1)
        if WP.GFTalkData[old.ctx] then WP.GFTalkData[old.ctx][old.n] = nil end
        for i = 1, old.count do EO.text["IGUI_WP_GF_" .. old.ctx .. "_" .. old.n .. "_" .. i] = nil end
    end
    return n
end

function LLM.want(ctx)
    if not ALLOWED[ctx] or LLM.wanted[ctx] then return end
    LLM.pool[ctx] = LLM.pool[ctx] or {}
    if #LLM.pool[ctx] >= POOL_MAX then return end
    local player = getPlayer()
    if not player then return end
    LLM.wanted[ctx] = true
    local queued = LLM.request(SYSTEM, buildUser(ctx, player), function(text, err)
        LLM.wanted[ctx] = nil
        if not text then return end
        local ex = parseExchange(text)
        if ex then
            table.insert(LLM.pool[ctx], ex)
        else
            print("[EllieOverhaul] LLM answer for " .. ctx .. " had no usable lines")
        end
    end)
    if not queued then LLM.wanted[ctx] = nil end
end

local origTalk = WP.GFTalk
local pending = nil

-- Chat-window replies use Girlfriend Mod's normal dialogue queue so Ellie speaks
-- through WP.npcSay on the mod's regular OnTick dialogue handler.
local chatSpeechQueue = {}
local chatSpeechSeq = 0
function LLM.sayChat(text)
    text = trim(text)
    if text == "" then return false end
    if #chatSpeechQueue >= 20 then
        print("[EllieOverhaul] overhead speech queue is full; chat reply remains in the window")
        return false
    end
    table.insert(chatSpeechQueue, text)
    return true
end

local function playNextChatSpeech()
    if #chatSpeechQueue == 0 or (WP.GFTalkBusy and WP.GFTalkBusy()) then return end
    local player, npc = getPlayer(), GF and GF.npc
    if not player or not npc or npc:isDead() then return end

    local text = table.remove(chatSpeechQueue, 1)
    chatSpeechSeq = chatSpeechSeq + 1
    local ctx = "EOChat"
    local exchange = tostring(chatSpeechSeq)
    local textKey = "IGUI_WP_GF_" .. ctx .. "_" .. exchange .. "_1"

    WP.GFTalkData[ctx] = WP.GFTalkData[ctx] or {}
    WP.GFTalkData[ctx][exchange] = { "G" }
    EO.text[textKey] = text

    -- This is the original Girlfriend Mod function, captured before our LLM wrapper.
    -- It queues the line; WP_CompanionTalk's OnTick later displays it via WP.npcSay.
    if not origTalk(player, true, ctx, 10, exchange) then
        WP.GFTalkData[ctx][exchange] = nil
        EO.text[textKey] = nil
    end
end

-- Returns true/false when the LLM path handled the request, nil to let the normal talk code run.
local function tryTalk(player, manual, topic, clear)
    if not LLM.ready() then return nil end
    local npc = GF.npc
    if not npc or (WP.GFTalkBusy and WP.GFTalkBusy()) then return nil end
    if #GF.hostileZombies(player, clear or 10) > 0 then return nil end
    local ctx = topic or GF.talkContext(player)
    if not ctx or not ALLOWED[ctx] then return nil end
    if ctx == "HowAreYou" then
        local state = GF.state(player)
        if state and (state.health or 2) < 1.2 then return nil end
    end
    local pool = LLM.pool[ctx]
    if pool and #pool > 0 then
        local key = installExchange(ctx, table.remove(pool, 1))
        return origTalk(player, manual, ctx, clear, key)
    end
    LLM.want(ctx)
    if manual then
        pending = { ctx = ctx, clear = clear, untilMs = getTimestampMs() + MANUAL_WAIT_MS }
        pcall(function() HaloTextHelper.addText(player, "...") end)
        return true
    end
    return nil
end

function WP.GFTalk(player, manual, topic, clear, exchange, arg)
    if EO.mode == "llm" and exchange == nil and arg == nil then
        local ok, handled = pcall(tryTalk, player, manual, topic, clear)
        if not ok then
            print("[EllieOverhaul] LLM talk error: " .. tostring(handled))
        elseif handled ~= nil then
            return handled
        end
    end
    return origTalk(player, manual, topic, clear, exchange, arg)
end

-- A menu conversation waits for its line; if none arrives in time the shipped dialogue plays instead.
local function checkPending(now)
    if not pending then return end
    local player = getPlayer()
    if not player then pending = nil return end
    local pool = LLM.pool[pending.ctx]
    local p = pending
    if pool and #pool > 0 then
        pending = nil
        local key = installExchange(p.ctx, table.remove(pool, 1))
        origTalk(player, true, p.ctx, p.clear, key)
    elseif now >= p.untilMs or not LLM.ready() then
        pending = nil
        origTalk(player, true, p.ctx, p.clear)
    end
end

-- ---------------------------------------------------------------- tick

local nextStatus, nextResp, nextPrefetch = 0, 0, 0

Events.OnTick.Add(function()
    local now = getTimestampMs()
    if (EO.mode == "llm" or LLM.windowOpen or LLM.connecting) and (now >= nextStatus or LLM.pollNow) then
        nextStatus = now + 1000
        LLM.pollNow = false
        local ok, e = pcall(pollStatus, now)
        if not ok then print("[EllieOverhaul] status poll error: " .. tostring(e)) end
    end
    if inflight and now >= nextResp then
        nextResp = now + 400
        local ok, e = pcall(pollResponse, now)
        if not ok then print("[EllieOverhaul] response poll error: " .. tostring(e)) end
    end
    local speechOk, speechErr = pcall(playNextChatSpeech)
    if not speechOk then print("[EllieOverhaul] overhead chat speech error: " .. tostring(speechErr)) end
    if EO.mode ~= "llm" then return end
    checkPending(now)
    if now >= nextPrefetch and LLM.ready() and not inflight then
        nextPrefetch = now + PREFETCH_MS
        local player = getPlayer()
        if player and not player:isDead() and GF.npc then
            local ok, ctx = pcall(GF.talkContext, player, true)
            LLM.want(ok and ctx or "Random")
            if LLM.pool.Random == nil or #LLM.pool.Random < 1 then LLM.want("Random") end
        end
    end
end)
