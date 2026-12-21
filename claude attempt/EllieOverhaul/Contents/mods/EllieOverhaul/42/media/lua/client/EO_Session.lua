-- Per-save-session transcript and separation notes for Ellie.
EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul
local Session = {}
EO.Session = Session

local function safeCall(fn, fallback)
    local ok, value = pcall(fn)
    if ok and value ~= nil then return value end
    return fallback
end

local function worldDay()
    return safeCall(function()
        return math.floor(getGameTime():getWorldAgeDaysSinceBegin()) + 1
    end, 1)
end

local function gameStamp(player)
    local gt = getGameTime()
    local year = safeCall(function() return gt:getYear() end, 1993)
    local month = safeCall(function() return gt:getMonth() + 1 end, 1)
    local day = safeCall(function() return gt:getDay() end, 1)
    local hour = safeCall(function() return gt:getHour() end, 0)
    local minute = safeCall(function() return gt:getMinutes() end, 0)
    local location = "Unknown"
    if player then
        location = safeCall(function()
            local sq = player:getSquare()
            if not sq then return "Unknown" end
            local room = sq:getRoom()
            if room and room:getName() and room:getName() ~= "" then
                return room:getName() .. string.format(" (%.0f, %.0f, %.0f)", player:getX(), player:getY(), player:getZ())
            end
            return string.format("Outside / unnamed area (%.0f, %.0f, %.0f)", player:getX(), player:getY(), player:getZ())
        end, "Unknown")
    end
    return string.format("%04d-%02d-%02d %02d:%02d", year, month, day, hour, minute), location
end

local function newSessionFile()
    local stamp, _ = gameStamp(getPlayer())
    local compact = string.gsub(stamp, "[^%d]", "")
    return "Ellie_Chat_Session_" .. compact .. "_" .. tostring(getTimestampMs()) .. ".txt"
end

Session.file = newSessionFile()
Session.started = false

function Session.start()
    if Session.started then return end
    Session.started = true
    local w = getFileWriter(Session.file, false, false)
    if not w then
        print("[EllieOverhaul] Could not create session transcript: " .. tostring(Session.file))
        return
    end
    local stamp = gameStamp(getPlayer())
    w:write("ELLIE CHAT SESSION\n")
    w:write("Started: " .. stamp .. "\n")
    w:write("Format: Speaker, indented message, in-game time, location, infection day.\n\n")
    w:close()
end

function Session.log(speaker, message)
    Session.start()
    local player = getPlayer()
    local stamp, location = gameStamp(player)
    local w = getFileWriter(Session.file, true, true)
    if not w then
        print("[EllieOverhaul] Could not append session transcript")
        return
    end
    w:write(tostring(speaker) .. "\n")
    w:write("    " .. string.gsub(tostring(message or ""), "\n", "\n    ") .. "\n")
    w:write("    In-game time: " .. stamp .. "\n")
    w:write("    Location: " .. location .. "\n")
    w:write("    Infection day: " .. tostring(worldDay()) .. "\n\n")
    w:close()
end

function Session.memoryContext()
    local r = getFileReader("Ellie_LongTerm_Memory.txt", false)
    if not r then return "" end
    local lines = {}
    local line = r:readLine()
    while line do
        table.insert(lines, line)
        line = r:readLine()
    end
    r:close()
    local first = math.max(1, #lines - 11)
    local recent = {}
    for i = first, #lines do table.insert(recent, lines[i]) end
    if #recent == 0 then return "" end
    return table.concat(recent, "\n")
end

function Session.outfitDescription(npc)
    local GF = GirlfriendMod and GirlfriendMod.GF
    if not npc or not GF or not GF.state or not GF.gear or not GF.gear.itemFromEntry then return nil end
    local state = safeCall(function() return GF.state(getPlayer()) end, nil)
    if not state then return nil end
    local names, seen = {}, {}
    for _, entry in ipairs(state.outfit or {}) do
        local item = safeCall(function() return GF.gear.itemFromEntry(entry) end, nil)
        if item then
            local name = safeCall(function() return item:getDisplayName() end, nil)
            if name and name ~= "" and not seen[name] then
                seen[name] = true
                table.insert(names, name)
            end
        end
    end
    if #names == 0 then return "No clothing or accessories could be identified." end
    table.sort(names)
    return table.concat(names, ", ")
end

local away = nil
local lastMemoryAt = 0
local AWAY_DISTANCE = 20
local AWAY_HOURS = 3
local lastOutfitCommentAt = -1000
local lastOutfitCheckAt = -1000
local lastOutfitSignature = nil

local function distance(a, b)
    return safeCall(function() return a:DistTo(b) end, math.sqrt(a:DistToSquared(b)))
end

local function appendMemory(line)
    local w = getFileWriter("Ellie_LongTerm_Memory.txt", true, true)
    if not w then return end
    w:write(line .. "\n")
    w:close()
end

Events.OnTick.Add(function()
    local player = getPlayer()
    local npc = GirlfriendMod and GirlfriendMod.GF and GirlfriendMod.GF.npc
    if not player or player:isDead() or not npc or npc:isDead() then return end
    local nowHours = safeCall(function() return getGameTime():getWorldAgeHours() end, 0)
    local dist = safeCall(function() return player:DistTo(npc) end, 0)
    -- Occasional, strictly platonic outfit observations based on the companion's actual worn items.
    if EO.mode == "llm" and EO.LLM and EO.LLM.ready and dist <= 8
        and nowHours - lastOutfitCheckAt >= 1 and nowHours - lastOutfitCommentAt >= 2 then
        lastOutfitCheckAt = nowHours
        if not EO.LLM.ready() then return end
        local outfit = Session.outfitDescription(npc)
        if outfit and outfit ~= "No clothing or accessories could be identified." then
            local changed = outfit ~= lastOutfitSignature
            if changed or ZombRand(100) < 2 then
                lastOutfitSignature = outfit
                lastOutfitCommentAt = nowHours
                local system = "You are Ellie, a 14-year-old sarcastic but loyal survival friend. The relationship is strictly platonic. Make one brief, natural, age-appropriate observation about the player's actual clothing or accessories. Mention only a listed item. Do not comment on the player's body, attractiveness, or appearance in a romantic or suggestive way. Do not invent items. Output only one sentence."
                local user = "The player's currently worn clothing and accessories are: " .. outfit .. ". Say something if there is a natural observation; otherwise respond with exactly [SKIP]."
                EO.LLM.request(system, user, function(answer, err)
                    if answer and answer ~= "" and answer ~= "[SKIP]" and EO.LLM.sayChat then
                        EO.LLM.sayChat(answer)
                        Session.log("Ellie", answer)
                    end
                end, { chat = false })
            end
        end
    end
    if dist > AWAY_DISTANCE then
        if not away then
            away = { start = nowHours, x = player:getX(), y = player:getY(), z = player:getZ() }
        elseif nowHours - away.start >= AWAY_HOURS and nowHours - lastMemoryAt >= AWAY_HOURS then
            local stamp, loc = gameStamp(player)
            local elapsed = nowHours - away.start
            appendMemory(string.format("[Day %d | %s] Separation note: player and Ellie were apart for %.1f in-game hours. Player last observed near %.0f, %.0f, %.0f; current location: %s. No unobserved events are inferred.", worldDay(), stamp, elapsed, away.x, away.y, away.z, loc))
            lastMemoryAt = nowHours
            away.lastCheckpoint = nowHours
        end
    elseif away then
        local elapsed = nowHours - away.start
        if elapsed >= AWAY_HOURS then
            local stamp, loc = gameStamp(player)
            appendMemory(string.format("[Day %d | %s] Reunion note: Ellie and player are together again after %.1f in-game hours apart. Reunion location: %s.", worldDay(), stamp, elapsed, loc))
        end
        away = nil
    end
end)

Events.OnGameStart.Add(function()
    Session.file = newSessionFile()
    Session.started = false
    Session.start()
end)

return Session
