-- Ellie Overhaul for the Girlfriend Mod (v0.2).
-- Loads after GirlfriendMod and swaps in Ellie's name, look and dialogue without touching the original files.
-- Dialogue sources (switch in the F5 window, EO_Window.lua):
--   ellie    = the dialogue shipped with this mod (default)
--   original = the Girlfriend Mod's own Emily text, untouched
--   llm      = live lines from a local llama server (EO_LLM.lua), falling back to the shipped Ellie text
-- Any text key not covered by the shipped Ellie set falls back to the original mod, with "Emily" turned into "Ellie".
require "WP_Companion"
require "WP_CompanionLook"
require "WP_CompanionTalkData"
require "WP_CompanionTalk"
require "WP_CompanionHeart"
require "WP_CompanionTogetherTalk"
require "EO_TalkA"
require "EO_TalkB"
require "EO_Lines"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod
local GF = WP.GF
local Look = GF.Look
local EO = EllieOverhaul
local H = GF.heart

EO.text = {}
EO.mode = "ellie"

EO.Packs = {
    { id = "ellie", label = "Ellie - dialogue shipped with this mod",
      desc = "Ellie's rewritten dialogue: sarcastic, guarded, soft underneath. Works offline." },
    { id = "original", label = "Original Girlfriend Mod (Emily)",
      desc = "The Girlfriend Mod's own dialogue and the name Emily, exactly as the original author wrote it." },
    { id = "llm", label = "Local LLM - live generation",
      desc = "Ellie's lines are written on the fly by your local llama server. Needs the bridge running and a successful Connect above. Until a line is ready, the shipped Ellie dialogue is used." },
}

-- ---------------------------------------------------------------- snapshot of the original mod's data

EO.orig = { talk = {}, bark = {}, work = {}, arc = {} }
for ctx in pairs(EO.Talk) do EO.orig.talk[ctx] = WP.GFTalkData[ctx] end
for kind in pairs(EO.Bark) do EO.orig.bark[kind] = WP.GFBarkCounts[kind] end
for kind in pairs(EO.Work) do EO.orig.work[kind] = H and H.WORK_LINES and H.WORK_LINES[kind] or nil end
for kind in pairs(EO.Arc) do EO.orig.arc[kind] = H and H.ARC_LINES and H.ARC_LINES[kind] or nil end

-- ---------------------------------------------------------------- Ellie's tables

-- Conversations: build the G/P speaker order the Girlfriend Mod uses and register each line's text.
EO.ellieTalk = {}
for ctx, exchanges in pairs(EO.Talk) do
    local list = {}
    for n, exchange in ipairs(exchanges) do
        local speakers = {}
        for i, raw in ipairs(exchange) do
            local who = string.sub(raw, 1, 1)
            speakers[i] = who == "E" and "G" or "P"
            EO.text["IGUI_WP_GF_" .. ctx .. "_" .. n .. "_" .. i] = string.sub(raw, 3)
        end
        list[n] = speakers
    end
    EO.ellieTalk[ctx] = list
end

for kind, lines in pairs(EO.Bark) do
    for n, text in ipairs(lines) do EO.text["IGUI_WP_GF_Bark_" .. kind .. "_" .. n] = text end
end
for kind, lines in pairs(EO.Work) do
    for n, text in ipairs(lines) do EO.text["IGUI_WP_GF_Work_" .. kind .. "_" .. n] = text end
end
for kind, lines in pairs(EO.Arc) do
    for n, text in ipairs(lines) do EO.text["IGUI_WP_GF_Arc_" .. kind .. "_" .. n] = text end
end
for n, text in ipairs(EO.GiftQuick) do EO.text["IGUI_WP_GF_GiftQuick_" .. n] = text end

-- Point the Girlfriend Mod at Ellie's tables (ellie, llm) or put the original ones back (original).
function EO.applySource(id)
    if id ~= "ellie" and id ~= "original" and id ~= "llm" then id = "ellie" end
    EO.mode = id
    local ellie = id ~= "original"
    for ctx in pairs(EO.Talk) do
        WP.GFTalkData[ctx] = ellie and EO.ellieTalk[ctx] or EO.orig.talk[ctx]
    end
    for kind, lines in pairs(EO.Bark) do
        WP.GFBarkCounts[kind] = ellie and #lines or EO.orig.bark[kind]
    end
    if H and H.WORK_LINES then
        for kind, lines in pairs(EO.Work) do H.WORK_LINES[kind] = ellie and #lines or EO.orig.work[kind] end
    end
    if H and H.ARC_LINES then
        for kind, lines in pairs(EO.Arc) do H.ARC_LINES[kind] = ellie and #lines or EO.orig.arc[kind] end
    end
end

-- Switch source and remember it (EllieLLM_config.txt).
function EO.setMode(id)
    EO.applySource(id)
    if EO.LLM then
        EO.LLM.cfg.mode = EO.mode
        EO.LLM.saveConfig()
    end
end

EO.applySource("ellie")

-- Text lookup: Ellie's lines first (female mode only), original text otherwise.
local originalText = GF.text
function GF.text(key, ...)
    local t = EO.text[key]
    if t and EO.mode ~= "original" and not Look.choice().male then
        local arg = ...
        if arg ~= nil then
            t = (string.gsub(t, "%%1", (string.gsub(tostring(arg), "%%", "%%%%"))))
        end
        return t
    end
    return originalText(key, ...)
end

-- ---------------------------------------------------------------- name

local originalResolve = Look.resolve
function Look.resolve(v)
    local out = originalResolve(v)
    if EO.mode ~= "original" and not out.male and (out.name == nil or out.name == "Emily") then
        out.name = "Ellie"
    end
    return out
end

-- ---------------------------------------------------------------- look preset

local function indexOf(list, name)
    for i, v in ipairs(list) do
        if v == name then return i end
    end
    return 1
end

-- Brown ponytail, fair skin, hiking/backpacker clothes.
local function preset()
    return {
        Gender = 1,
        Name = "Ellie",
        Hair = indexOf(Look.HAIR, "PonyTail"),
        HairColor = 5,
        Skin = 1,
        Outfit = indexOf(Look.OUTFITS, "Backpacker"),
    }
end

local function applyPreset(player)
    if EO.mode == "original" then return false end
    local state = GF.state(player)
    if not state or state.dead then return false end
    if state.ellieDone then return true end
    local sb = SandboxVars and SandboxVars.GirlfriendMod or {}
    local untouched = tonumber(sb.Gender or 1) ~= 2
        and (sb.Name == nil or sb.Name == "" or sb.Name == "Emily")
    if state.custom == nil and untouched then
        state.custom = preset()
        GF.restyle(player)
    end
    state.ellieDone = true
    return true
end

local nextCheck = 0
Events.OnTick.Add(function()
    local now = getTimestampMs()
    if now < nextCheck then return end
    nextCheck = now + 2000
    local player = getPlayer()
    local npc = GF.npc
    if not player or player:isDead() or not npc or npc:isDead() then return end
    local ok, done = pcall(applyPreset, player)
    if not ok then
        print("[EllieOverhaul] preset failed: " .. tostring(done))
        nextCheck = now + 30000
    elseif done then
        nextCheck = math.huge
    end
end)

-- ---------------------------------------------------------------- remembered dialogue source

require "EO_LLM"
require "EO_Window"
require "EO_Wardrobe"

Events.OnGameStart.Add(function()
    EO.LLM.loadConfig()
    EO.applySource(EO.LLM.cfg.mode)
    nextCheck = 0
end)
