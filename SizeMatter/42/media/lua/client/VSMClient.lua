local Performance=require "VSMZombiePerformance"
local Detail=require 'VSMDetails'
local P = require "VSMPolicy"
local Body=require "VSMPlayerBody"
local Morph = require "VSMMorphPolicy"
local Weight = require "VSMWeightPolicy"
local Controls = require "VSMControls"
local function applyMorph(data, row, character)
    if row.details then data[Detail.KEY]=Detail.normalize(row.details) end
    if Body.valid(row.bodyModel) then
        if character then Body.apply(character,row.bodyModel) else data[Body.KEY]=row.bodyModel end
    end
    if Morph.valid(row.shape, -100, 100) and Morph.valid(row.muscle, 0, 100) then
        data.VSM_BodyShape, data.VSM_Muscular = row.shape, row.muscle
    end
end
local confirmed = setmetatable({}, { __mode = "k" })
local locals = {}
local remote = {}
local lastPoll, lastPlayers, nextNonce = 0, 0, 0

local function sendHello(player, entry)
    sendClientCommand(player, P.MODULE, "hello", {
        cm = entry.cm, life = entry.life, creating = entry.creating, protocol = 2,
        details=entry.details, shape = entry.shape, muscle = entry.muscle, bodyModel=entry.bodyModel,
        weight = Weight.enabled() and Weight.read(player) or nil,
    })
    entry.sent = getTimestampMs()
end
local function created(index, player)
    local pending = VSMCreation and VSMCreation.pending[index]
    if pending then VSMCreation.pending[index] = nil end
    local data = player:getModData()
    if not isClient() then
        if pending then data[P.KEY], data[P.LIFE] = P.traitHeight(pending.cm, player), pending.life
        elseif not P.nonnegative(data[P.KEY]) then data[P.KEY] = P.clampCharacter(175) end
        return
    end
    local morph = VSMMorphCreation and VSMMorphCreation.pending[index]
    if morph then VSMMorphCreation.pending[index] = nil end
    locals[index] = { player = player,
        details=morph and morph.details or data[Detail.KEY],
        bodyModel=morph and morph.bodyModel or data[Body.KEY],
        shape = morph and morph.shape or data.VSM_BodyShape,
        muscle = morph and morph.muscle or data.VSM_Muscular, cm = pending and pending.cm or data[P.KEY],
        life = pending and pending.life or data[P.LIFE], creating = pending ~= nil, sent = 0, acknowledged = false }
    -- Do not publish an unapproved selection via player modData.
    if pending then data[P.KEY] = nil; data.VSM_BodyShape = nil; data.VSM_Muscular = nil end
    sendHello(player, locals[index])
end
Events.OnCreatePlayer.Add(created)

local function playerRow(row)
    if type(row) ~= "table" or not P.nonnegative(row.cm) or type(row.id) ~= "number"
        or type(row.user) ~= "string" or type(row.life) ~= "string" then return end
    row.received = getTimestampMs()
    remote[row.id] = row
    local player = getPlayerByOnlineID(row.id)
    if player and player:getUsername() == row.user then
        local data = player:getModData()
        data[P.KEY], data[P.LIFE] = row.cm, row.life
        applyMorph(data, row, player)
        Controls.items(player)
        for _, entry in pairs(locals) do
            if entry.player == player and row.ack == true then entry.acknowledged = true end
        end
    end
end
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= P.MODULE or type(args) ~= "table" then return end
    if command == "controlsOptions" then Controls.applyOptions(args)
    elseif command == "heightRejected" then
        print("[Size Matter] " .. tostring(args.reason))
    elseif command == "player" then playerRow(args)
    elseif command == "players" and type(args.rows) == "table" then
        for i = 1, math.min(#args.rows, 256) do playerRow(args.rows[i]) end
    elseif command == "zombies" and type(args.rows) == "table" then
        local cell = getCell()
        if not cell then return end
        local byID = {}
        local zombies = cell:getZombieList()
        for i = 0, zombies:size() - 1 do
            local zombie = zombies:get(i)
            byID[zombie:getOnlineID()] = zombie
        end
        for i = 1, math.min(#args.rows, 64) do
            local row = args.rows[i]
            if type(row) == "table" and P.nonnegative(row.cm) then
                local zombie = byID[row.id]
                local state = zombie and confirmed[zombie]
                if zombie and Performance.managed(zombie) and state and state.nonce == row.nonce and state.id == row.id and state.token == row.token and P.token(zombie) == row.token then
                    zombie:getModData()[P.KEY] = row.cm
                    applyMorph(zombie:getModData(), row, zombie)
                    if Performance.limited() and row.companion ~= true then zombie:getModData().VSM_Details=nil end
                    state.received = getTimestampMs()
                end
            end
        end
    end
end)
Events.OnTick.Add(function()
    if not isClient() then return end
    local now = getTimestampMs()
    if now - lastPoll < 1000 then return end
    lastPoll = now
    local cell = getCell()
    if not cell then return end
    local list = cell:getZombieList()
    for index = 0, getNumActivePlayers() - 1 do
        local player = getSpecificPlayer(index)
        if player and not player:isDead() then
            local entry = locals[index]
            if not entry or entry.player ~= player then created(index, player); entry = locals[index] end
            if not entry.acknowledged and now - entry.sent >= 2000 then sendHello(player, entry) end
            if entry.acknowledged and Weight.enabled() and now - (entry.weightSent or 0) >= 5000 then
                local weight = Weight.read(player)
                if weight then
                    sendClientCommand(player, P.MODULE, "weight", {
                        protocol = 2, life = player:getModData()[P.LIFE], weight = weight })
                    entry.weightSent = now
                end
            end
            local rows, renew = {}, {}
            for i = 0, list:size() - 1 do
                local zombie = list:get(i)
                local id = zombie:getOnlineID()
                local dx, dy = zombie:getX() - player:getX(), zombie:getY() - player:getY()
                if Performance.managed(zombie) and id >= 0 and dx * dx + dy * dy <= 150 * 150 then
                    local token = P.token(zombie)
                    local state = confirmed[zombie]
                    if not state or state.id ~= id or state.token ~= token or state.data ~= zombie:getModData() then
                        state = { id = id, token = token, data = zombie:getModData(), requested = 0, received = 0 }
                        confirmed[zombie] = state
                        zombie:getModData()[P.KEY] = nil
                        zombie:getModData().VSM_BodyShape = nil
                        zombie:getModData().VSM_Muscular = nil
                        if Performance.limited() then zombie:getModData().VSM_Details=nil end
                    end
                    if now - state.requested >= 5000 and now - state.received >= 10000 then
                        local row = { id = id, token = token, state = state }
                        if state.received == 0 then rows[#rows + 1] = row else renew[#renew + 1] = row end
                    end
                end
            end
            local request = {}
            for _, candidates in ipairs({ rows, renew }) do
                for i = 1, #candidates do
                    if #request >= 64 then break end
                    local row = candidates[i]
                    row.state.requested = now
                    nextNonce = (nextNonce % 2147483646) + 1
                    row.state.nonce = nextNonce
                    request[#request + 1] = { id = row.id, token = row.token, nonce = nextNonce }
                end
            end
            if #request > 0 then sendClientCommand(player, P.MODULE, "zombies", { rows = request, protocol = 2 }) end
            if now - lastPlayers >= 2000 then
                sendClientCommand(player, P.MODULE, "players", { protocol = 2 })
                lastPlayers = now
            end
        end
    end
    -- Remote player objects can appear after the snapshot was received.
    for id, row in pairs(remote) do
        if now - row.received > 15000 then remote[id] = nil end
        local player = getPlayerByOnlineID(id)
        if remote[id] and player and player:getUsername() == row.user then
            player:getModData()[P.KEY], player:getModData()[P.LIFE] = row.cm, row.life
            applyMorph(player:getModData(), row, player)
            Controls.items(player)
        end
    end
end)
Events.OnPlayerDeath.Add(function(player)
    if not player then return end
    for index, entry in pairs(locals) do
        if entry.player == player then locals[index] = nil end
    end
    remote[player:getOnlineID()] = nil
end)
