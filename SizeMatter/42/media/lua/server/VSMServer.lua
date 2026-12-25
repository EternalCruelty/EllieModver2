local Performance=require "VSMZombiePerformance"
local Detail=require 'VSMDetails'
local Body=require "VSMPlayerBody"
local P = require "VSMPolicy"
local Morph = require "VSMMorphPolicy"
local Weight = require "VSMWeightPolicy"
local Controls = require "VSMControls"
local Strength = require "VSMStrengthPolicy"
local weightReady = setmetatable({}, {__mode = "k"})
if isClient() then return end

local zombies = {}
local live = setmetatable({}, { __mode = "k" })
local rates = setmetatable({}, { __mode = "k" })
local lastScan = 0
local records
local function registry()
    if not records then records = ModData.getOrCreate("VSM_PlayerHeights_v2") end
    return records
end
local function playerRow(player, record)
    return { id = player:getOnlineID(), user = player:getUsername(), cm = record.cm, life = record.life, shape = record.shape, muscle = record.muscle, bodyModel=record.bodyModel, details=record.details or Detail.ZERO }
end
local function allowed(player, command, interval)
    local now = getTimestampMs()
    local limits = rates[player]
    if not limits then limits = {}; rates[player] = limits end
    if limits[command] and now - limits[command] < interval then return false end
    limits[command] = now
    return true
end
local controlsLoaded=false
local function initControls()
    if not controlsLoaded then Controls.load(); controlsLoaded=true end
end
local function scan()
    initControls()
    local now = getTimestampMs()
    if now - lastScan < 1000 then return end
    lastScan = now
    zombies = {}
    local cell = getCell()
    if cell then
        local list = cell:getZombieList()
        for i = 0, list:size() - 1 do
            local zombie = list:get(i)
            if Performance.managed(zombie) then
                P.assignZombie(zombie)
                Morph.assignZombie(zombie)
                if isServer() then zombies[zombie:getOnlineID()] = zombie end
            end
        end
    end
    if isServer() then
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do
            local player = list:get(i)
            Controls.items(player)
            local r = live[player]
            if player:isDead() then
                live[player] = nil
                registry()[player:getUsername()] = nil
            elseif r then
                r.weightState = r.weightState or {}
                local shape = Weight.update(r.weightState, r.shape, r.weight)
                r.strengthState = r.strengthState or {}
                local muscle = Strength.update(r.strengthState, r.muscle, Strength.enabled() and Strength.read(player) or nil)
                if shape ~= r.shape or muscle ~= r.muscle then
                    r.shape, r.muscle = shape, muscle
                    sendServerCommand(P.MODULE, "player", playerRow(player, r))
                end
                -- Keep the server-owned value even if other modData updates arrive.
                player:getModData()[P.KEY] = r.cm
                player:getModData()[P.LIFE] = r.life
                player:getModData().VSM_BodyShape = r.shape
                player:getModData().VSM_Muscular = r.muscle
                player:getModData()[Detail.KEY]=r.details
                if Body.valid(r.bodyModel) then player:getModData()[Body.KEY]=r.bodyModel end
            end
        end
    end
end
Events.OnTick.Add(scan)

local function hello(player, args)
    initControls()
    if not allowed(player, "hello", 500) or player:isDead() then return end
    local user = player:getUsername()
    local record = live[player]
    if not record then
        record = registry()[user]
        -- A new life may choose once, while the character is still newly spawned.
        -- Reconnects supply the saved life token and cannot change a locked value.
        if args.creating == true and P.valid(args.cm) and type(args.life) == "string"
            and #args.life > 0 and #args.life <= 80 and player:getHoursSurvived() < 0.05
            and (not record or record.life ~= args.life) then
            local selected = P.traitHeight(args.cm, player)
            if not selected then
                sendServerCommand(player, P.MODULE, "heightRejected", { reason = "Height traits conflict with each other or the sandbox range." })
                return
            end
            record = { details=Detail.normalize(args.details), cm = selected, life = args.life, bodyModel=Body.normalize(args.bodyModel),
                shape = Morph.character(args.shape, "BodyShape"),
                muscle = Morph.character(args.muscle, "Muscular") }
        elseif not record then
            -- Existing characters upgrading from 0.1 retain a valid saved value.
            local data = player:getModData()
            record = { cm = P.nonnegative(data[P.KEY]) and data[P.KEY] or 175,
                life = tostring(getTimestampMs()) .. ":" .. tostring(ZombRand(1000000000)) }
        end
        if not P.nonnegative(record.cm) then record.cm = P.clampCharacter(175) end
        -- Upgrade existing lives once; subsequent reconnects use the server record.
        local data = player:getModData()
        if not Morph.valid(record.shape, -100, 100) then record.shape = Morph.character(data.VSM_BodyShape, "BodyShape") end
        if not Morph.valid(record.muscle, 0, 100) then record.muscle = Morph.character(data.VSM_Muscular, "Muscular") end
        if not Body.valid(record.bodyModel) then record.bodyModel=Body.normalize(data[Body.KEY]) end
        record.details=Detail.normalize(record.details or data[Detail.KEY])
        live[player] = record
        registry()[user] = record
    end
    record.weightState = record.weightState or {}
    if Weight.enabled() and Weight.validWeight(args.weight) then
        record.weight = args.weight
        record.shape = Weight.update(record.weightState, record.shape, args.weight, not weightReady[player])
        weightReady[player] = true
    else
        record.shape = Weight.update(record.weightState, record.shape, nil)
    end
    record.strengthState = record.strengthState or {}
    record.muscle = Strength.update(record.strengthState, record.muscle, Strength.enabled() and Strength.read(player) or nil)
    player:getModData()[P.KEY] = record.cm
    player:getModData()[P.LIFE] = record.life
    player:getModData().VSM_BodyShape = record.shape
    player:getModData().VSM_Muscular = record.muscle
    player:getModData()[Detail.KEY]=record.details
    if Body.valid(record.bodyModel) then player:getModData()[Body.KEY]=record.bodyModel end
    local row = playerRow(player, record)
    Controls.items(player)
    sendServerCommand(player, P.MODULE, "controlsOptions", Controls.snapshot())
    row.ack = true
    sendServerCommand(P.MODULE, "player", row)
end
-- Nutrition is simulated by the owning client. Accept only its measured weight,
-- never a requested shape, height or muscle value; the server derives the shape.
local function reportWeight(player, args)
    if not Weight.enabled() or player:isDead() or not Weight.validWeight(args.weight) then return end
    local r = live[player]
    if not r or args.life ~= r.life or not allowed(player, "weight", 4000) then return end
    r.weight = args.weight
    if not weightReady[player] then
        r.weightState = r.weightState or {}
        r.shape = Weight.update(r.weightState, r.shape, args.weight, true)
        weightReady[player] = true
        player:getModData().VSM_BodyShape = r.shape
        sendServerCommand(P.MODULE, "player", playerRow(player, r))
    end
end
local function requestZombies(player, args)
    if not allowed(player, "zombies", 750) or type(args.rows) ~= "table" then return end
    local response = {}
    for i = 1, math.min(#args.rows, 64) do
        local row = args.rows[i]
        if type(row) == "table" and type(row.id) == "number" and type(row.token) == "string" and type(row.nonce) == "number"
            and row.nonce == math.floor(row.nonce) and row.nonce >= 1 and row.nonce <= 2147483646 then
            local zombie = zombies[row.id]
            if zombie and zombie:getOnlineID() == row.id and not zombie:isDead() then
                local dx, dy = zombie:getX() - player:getX(), zombie:getY() - player:getY()
                local token = P.token(zombie)
                if dx * dx + dy * dy <= 160 * 160 and token == row.token then
                    local cm = P.assignZombie(zombie)
                    if cm then
                        Morph.assignZombie(zombie)
                        local d = zombie:getModData()
                        local companion = d.WPCompanion == true
                        response[#response + 1] = { id = row.id, token = token, nonce = row.nonce, cm = cm,
                            shape = d.VSM_BodyShape, muscle = d.VSM_Muscular, companion = companion,
                            details = companion and d.VSM_Details or nil,
                            bodyModel = companion and d.VSM_BodyModel or nil }
                    end
                end
            end
        end
    end
    sendServerCommand(player, P.MODULE, "zombies", { rows = response })
end
local function requestPlayers(player)
    if not allowed(player, "players", 1500) then return end
    sendServerCommand(player, P.MODULE, "controlsOptions", Controls.snapshot())
    local rows = {}
    local list = getOnlinePlayers()
    for i = 0, list:size() - 1 do
        local other = list:get(i)
        local r = live[other]
        if r and not other:isDead() then rows[#rows + 1] = playerRow(other, r) end
    end
    sendServerCommand(player, P.MODULE, "players", { rows = rows })
end
local function editControls(player,args)
    local r=live[player]
    if not r or args.life~=r.life or not allowed(player,"editControls",150) then return end
    if Controls.edit(player,args.values,r) then sendServerCommand(P.MODULE,"player",playerRow(player,r)) end
end
local function optionControls(player,args)
    if not Controls.admin(player) or not allowed(player,"optionControls",150) then return end
    if Controls.saveOption(args.key,args.value) then
        sendServerCommand(P.MODULE,"controlsOptions",Controls.snapshot())
        if args.key=='HeightLimits' and args.value then
            local list=getOnlinePlayers()
            for i=0,list:size()-1 do
                local other=list:get(i)
                local r=live[other]
                if r and Controls.enforceHeight(other,r) then
                    sendServerCommand(P.MODULE,"player",playerRow(other,r))
                end
            end
        end
    end
end
Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= P.MODULE or not player or type(args) ~= "table" or args.protocol ~= 2 then return end
    initControls()
    if command == "editControls" then editControls(player,args)
    elseif command == "optionControls" then optionControls(player,args)
    elseif command == "hello" then hello(player, args)
    elseif command == "weight" then reportWeight(player, args)
    elseif command == "zombies" then requestZombies(player, args)
    elseif command == "players" then requestPlayers(player) end
end)
