-- Ellie Overhaul: Wardrobe.
-- A window modelled on the new-game character creation clothing screen: a rotating 3D preview of Ellie on the left,
-- body slots and the items you can put in each slot on the right, plus texture variant and colour pickers.
-- Make-up items are ordinary clothing slots and appear in the same list.
--   normal mode: items come from your inventory (including bags) and containers within 3 tiles
--                of you or Ellie. Chosen items are handed to Ellie and leave their source container.
--                Floor items are intentionally excluded until world-item transfer can be made transactional.
--   debug mode:  every clothing item in the game is offered; new instances are created and nothing is consumed.
-- Debug mode is on when the game itself runs in debug, or when ticked in Options > Mods > Ellie Overhaul.
-- Open it from the right-click menu next to Ellie.
require "ISUI/ISCollapsableWindow"
require "ISUI/ISUI3DModel"
require "ISUI/ISScrollingListBox"
require "ISUI/ISComboBox"
require "ISUI/ISButton"
require "ISUI/ISTextEntryBox"
require "WP_Companion"
require "WP_CompanionGear"
require "WP_CompanionStyle"
require "WP_CompanionLook"

EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul
GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod
local GF = WP.GF
local Look = GF.Look

-- Size Matters is optional for the wardrobe. When present, its own validation and
-- body-model helpers are used rather than duplicating their rules here.
local VSM = {}
do
    local okPolicy, policy = pcall(require, "VSMPolicy")
    local okMorph, morph = pcall(require, "VSMMorphPolicy")
    local okDetails, details = pcall(require, "VSMDetails")
    local okBody, body = pcall(require, "VSMPlayerBody")
    if okPolicy and okMorph and okDetails and okBody then
        VSM.Policy, VSM.Morph, VSM.Details, VSM.Body = policy, morph, details, body
    end
end

local W = {}
EO.Wardrobe = W

local FONT = UIFont.Small
local FH = getTextManager():getFontHeight(FONT)
local ROW = math.max(FH + 10, 26)
local PAD = 10
local MODEL_W = 230
local CAT_W = 150
local RADIUS = 2

local COLORS = {
    { "Default", nil },
    { "White", { 1, 1, 1 } }, { "Black", { 0.1, 0.1, 0.1 } }, { "Grey", { 0.5, 0.5, 0.5 } },
    { "Red", { 0.75, 0.12, 0.12 } }, { "Orange", { 0.9, 0.5, 0.15 } }, { "Yellow", { 0.95, 0.85, 0.25 } },
    { "Green", { 0.25, 0.6, 0.25 } }, { "Teal", { 0.15, 0.55, 0.55 } }, { "Blue", { 0.2, 0.35, 0.8 } },
    { "Purple", { 0.5, 0.25, 0.65 } }, { "Pink", { 0.95, 0.5, 0.7 } }, { "Brown", { 0.4, 0.27, 0.15 } },
    { "Beige", { 0.8, 0.7, 0.5 } },
}

-- ---------------------------------------------------------------- debug flag

function W.debugMode()
    if EO.debugOption and EO.debugOption:getValue() == true then return true end
    local ok, d = pcall(getDebug)
    return ok and d == true
end

-- ---------------------------------------------------------------- slots

local function slotKey(obj)
    local ok, loc = pcall(function() return obj:getBodyLocation() end)
    if not ok or loc == nil then return nil end
    local s = tostring(loc)
    if s == "" or s == "nil" then return nil end
    return s
end

local function isMakeup(key)
    return string.find(string.lower(key), "makeup", 1, true) ~= nil
end

local function slotLabel(key)
    local s = key
    if string.find(s, "@", 1, true) then return "Slot" end
    s = string.gsub(s, "^.*[:%.]", "")
    s = string.gsub(s, "_", " ")
    s = string.gsub(s, "(%l)(%u)", "%1 %2")
    if isMakeup(key) then s = "Make-up: " .. string.gsub(s, "[Mm]ake ?[Uu]p ?", "") end
    return s
end

-- Presets live in Zomboid/Lua, outside the active save, so they survive new worlds.
local PRESET_FILE = "EllieWardrobePresets.txt"

local function presetName(value)
    value = tostring(value or "")
    value = string.gsub(value, "[^%w _%-]", "")
    value = string.gsub(value, "^%s+", "")
    value = string.gsub(value, "%s+$", "")
    return string.sub(value, 1, 40)
end

local function readPresets()
    local presets = {}
    local reader = getFileReader(PRESET_FILE, false)
    if not reader then return presets end
    local line = reader:readLine()
    while line do
        local name, data = string.match(line, "^([^|]+)|(.+)$")
        if name and data then presets[name] = data end
        line = reader:readLine()
    end
    reader:close()
    return presets
end

local function writePresets(presets)
    local names = {}
    for name in pairs(presets) do table.insert(names, name) end
    table.sort(names)
    local writer = getFileWriter(PRESET_FILE, true, false)
    if not writer then return false end
    for _, name in ipairs(names) do
        writer:write(name .. "|" .. presets[name] .. "\n")
    end
    writer:close()
    return true
end

local function encodeSlots(slots, vsmBody)
    local records = {}
    for _, slot in pairs(slots or {}) do
        local fullType = slot.cand and slot.cand.fullType or (slot.entry and slot.entry.type)
        if fullType and fullType ~= "" then
            local tex = slot.entry and slot.entry.tex
            local tint = slot.entry and slot.entry.tint
            table.insert(records, table.concat({
                tostring(fullType), tostring(tex == nil and "" or tex),
                tostring(tint and tint[1] or ""), tostring(tint and tint[2] or ""),
                tostring(tint and tint[3] or "")
            }, ","))
        end
    end
    if vsmBody then
        table.insert(records, "VSMBody1=" .. table.concat({
            tostring(vsmBody.height or vsmBody.cm), tostring(vsmBody.shape), tostring(vsmBody.muscle),
            tostring(vsmBody.model or vsmBody.bodyModel or "original"), tostring(vsmBody.details or "")
        }, "|"))
    end
    table.sort(records)
    return table.concat(records, ";")
end

local function decodeSlots(data)
    local slots = {}
    local manager = getScriptManager()
    for record in string.gmatch(data or "", "[^;]+") do
        local fullType, tex, red, green, blue = string.match(record, "^([^,]+),([^,]*),([^,]*),([^,]*),([^,]*)$")
        if fullType then
            local script = manager:getItem(fullType)
            if script and script:getItemType() == ItemType.CLOTHING then
                local key = slotKey(script)
                if key then
                    local tint
                    if red ~= "" and green ~= "" and blue ~= "" then
                        tint = { tonumber(red), tonumber(green), tonumber(blue) }
                    end
                    local name = tostring(script:getDisplayName() or fullType)
                    local cand = { fullType = fullType, name = name, key = key, source = "preset" }
                    slots[key] = { cand = cand, entry = { type = fullType,
                        tex = tex ~= "" and tonumber(tex) or nil, tint = tint }, name = name }
                end
            end
        end
    end
    return slots
end

-- Vanilla character-creator outfit presets (Zomboid/Lua/saved_outfits.txt).
-- Build 42.13+ body-location names contain colons, so split each record at its FIRST colon only.
local VANILLA_PRESET_FILE = "saved_outfits.txt"

local function readVanillaPresets()
    local presets = {}
    local reader = getFileReader(VANILLA_PRESET_FILE, false)
    if not reader then
        print("[EllieOverhaul] vanilla outfit file not found: " .. VANILLA_PRESET_FILE)
        return presets
    end
    local line = reader:readLine()
    while line do
        -- The game format is: preset name : gender=...;Hat=Base.Item|...;
        -- Split at the FIRST colon because Build 42 body-location names contain colons.
        line = string.gsub(line, "\\r$", "")
        local separator = string.find(line, ":", 1, true)
        if separator and separator > 1 then
            local name = string.sub(line, 1, separator - 1)
            local data = string.sub(line, separator + 1)
            if name ~= "VERSION=1" and data ~= "" then presets[name] = data end
        end
        line = reader:readLine()
    end
    reader:close()
    return presets
end

local function decodeVanillaPreset(data)
    local slots = {}
    local manager = getScriptManager()
    for record in string.gmatch(data or "", "[^;]+") do
        local equals = string.find(record, "=", 1, true)
        if equals then
            local field = string.sub(record, 1, equals - 1)
            local value = string.sub(record, equals + 1)
            if field ~= "gender" and field ~= "skincolor" and field ~= "name"
                    and field ~= "hair" and field ~= "chesthair" and field ~= "beard"
                    and field ~= "Eyes" and value ~= "" then
                local pipe = string.find(value, "|", 1, true)
                local fullType = pipe and string.sub(value, 1, pipe - 1) or value
                local extra = pipe and string.sub(value, pipe + 1) or ""
                -- ScriptManager exposes getItem() in this build; FindItem() is not
                -- a Lua method here and aborts the entire preset import.
                local script = manager:getItem(fullType)
                if script and script:getItemType() == ItemType.CLOTHING then
                    local key = slotKey(script)
                    if key then
                        local tex, tint
                        if extra ~= "" then
                            local r, g, b = string.match(extra,
                                "^([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)$")
                            if r then
                                tint = { tonumber(r), tonumber(g), tonumber(b) }
                            else
                                tex = tonumber(extra)
                            end
                        end
                        local name = tostring(script:getDisplayName() or fullType)
                        local cand = { fullType = fullType, name = name, key = key, source = "vanilla preset" }
                        slots[key] = {
                            cand = cand,
                            entry = { type = fullType, tex = tex, tint = tint },
                            name = name
                        }
                    end
                end
            end
        end
    end
    return slots
end

-- Read the Size Matters payload used by saved_outfits.txt and by Ellie wardrobe
-- presets. It is deliberately kept separate from clothing records.
local function decodeVSMBody(data)
    if not (VSM.Policy and VSM.Morph and VSM.Details and VSM.Body) then return nil end
    local value
    for record in string.gmatch(data or "", "[^;]+") do
        local equals = string.find(record, "=", 1, true)
        if equals and string.sub(record, 1, equals - 1) == "VSMBody1" then
            value = string.sub(record, equals + 1)
            break
        end
    end
    if not value then return nil end
    local heightText, shapeText, muscleText, model, detailText =
        string.match(value, "^([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
    local height, shape, muscle = tonumber(heightText), tonumber(shapeText), tonumber(muscleText)
    if not VSM.Policy.zombieValid(height)
            or not VSM.Morph.valid(shape, -100, 100)
            or not VSM.Morph.valid(muscle, 0, 100)
            or not VSM.Body.valid(model) then
        print("[EllieOverhaul] ignored invalid Size Matters outfit data")
        return nil
    end
    return {
        height = height,
        shape = shape,
        muscle = muscle,
        model = model,
        details = VSM.Details.normalize(detailText or "")
    }
end

local function sameVSMBody(a, b)
    return type(a) == "table" and type(b) == "table"
        and a.cm == b.cm and a.shape == b.shape and a.muscle == b.muscle
        and a.bodyModel == b.bodyModel and a.details == b.details
end

local function applyVSMBody(npc, state, body)
    if not npc or not state or not body or not VSM.Policy then return false end
    local data = npc:getModData()
    local ok, token = pcall(VSM.Policy.token, npc)
    if not ok or not token then return false end
    local saved = {
        cm = body.height, shape = body.shape, muscle = body.muscle,
        bodyModel = body.model, details = body.details
    }
    state.vsmBody = saved
    data.VSM_CompanionBody = saved
    data[VSM.Policy.KEY] = body.height
    data.VSM_BodyShape = body.shape
    data.VSM_Muscular = body.muscle
    data.VSM_MorphZombieToken = token
    data.VSM_ProfessionMorphToken = token
    data[VSM.Details.KEY] = body.details
    local model = VSM.Body.normalize(body.model)
    if model then data[VSM.Body.KEY] = model end
    pcall(function() npc:resetModelNextFrame() end)
    return true
end

-- ---------------------------------------------------------------- candidates (normal mode)

local function wornByPlayer(player, item)
    local worn = false
    pcall(function() worn = player:isEquipped(item) or player:getWornItems():contains(item) end)
    return worn
end

local function scanContainer(out, player, container, source, depth, world)
    local items = container:getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        local clothing = false
        pcall(function() clothing = item:IsClothing() end)
        if clothing and not wornByPlayer(player, item) then
            local key = slotKey(item)
            if key then
                table.insert(out, { item = item, fullType = item:getFullType(), name = item:getDisplayName(),
                    key = key, tex = item:getTex(), source = source })
            end
        end
        if depth < 3 then
            local bag = false
            pcall(function() bag = item:IsInventoryContainer() end)
            if bag then scanContainer(out, player, item:getInventory(), source, depth + 1) end
        end
    end
end

local function addSquares(list, seen, cx, cy, z)
    local cell = getCell()
    for x = cx - RADIUS, cx + RADIUS do
        for y = cy - RADIUS, cy + RADIUS do
            local k = x .. "," .. y .. "," .. z
            if not seen[k] then
                seen[k] = true
                local sq = cell:getGridSquare(x, y, z)
                if sq then table.insert(list, sq) end
            end
        end
    end
end

function W.collectNearby(player)
    local out = {}
    scanContainer(out, player, player:getInventory(), "your inventory", 0)
    local squares, seen = {}, {}
    addSquares(squares, seen, math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()))
    local npc = GF.npc
    if npc and not npc:isDead() then
        addSquares(squares, seen, math.floor(npc:getX()), math.floor(npc:getY()), math.floor(npc:getZ()))
    end
    for _, sq in ipairs(squares) do
        local ok, err = pcall(function()
            local objs = sq:getObjects()
            for i = 0, objs:size() - 1 do
                local o = objs:get(i)
                for c = 0, o:getContainerCount() - 1 do
                    local cont = o:getContainerByIndex(c)
                    if cont then scanContainer(out, player, cont, "nearby " .. tostring(cont:getType()), 0) end
                end
            end
            -- Floor items are deliberately excluded: transferring an IsoWorldInventoryObject
            -- requires a separate ownership transaction. Inventory and nearby containers are safe sources.
        end)
        if not ok then print("[EllieOverhaul] wardrobe scan error: " .. tostring(err)) end
    end
    return out
end

-- ---------------------------------------------------------------- candidates (debug mode)

local debugCache = nil

function W.collectAll()
    if debugCache then return debugCache end
    local out = {}
    local all = getScriptManager():getAllItems()
    for i = 0, all:size() - 1 do
        local s = all:get(i)
        -- Build 42 script Items expose ItemType and BodyLocation directly.
        -- getTypeString()/getType() are not Item-script APIs and caused the old
        -- collector to call nil while the debug wardrobe was being populated.
        local itemType = s:getItemType()
        local isClothing = itemType == ItemType.CLOTHING or itemType == ItemType.ALARM_CLOCK_CLOTHING
        if isClothing then
            local key = slotKey(s)
            local obsolete = s:getObsolete()
            if key and not obsolete then
                local name = tostring(s:getDisplayName() or s:getFullName())
                table.insert(out, { fullType = s:getFullName(), name = name, key = key,
                    source = "debug" })
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    debugCache = out
    return out
end

-- ---------------------------------------------------------------- entries and variants

local function entryFor(cand)
    if cand.item and GF.bag and GF.bag.serialize then
        local ok, e = pcall(GF.bag.serialize, cand.item)
        if ok and e then return e end
    end
    return { type = cand.fullType }
end

local function scriptOf(cand)
    if cand.item then
        local ok, s = pcall(function() return cand.item:getScriptItem() end)
        if ok and s then return s end
    end
    return getScriptManager():FindItem(cand.fullType)
end

local function assetOf(script)
    if not script then return nil end
    local ok, a = pcall(function() return script:getClothingItemAsset() end)
    return ok and a or nil
end

local function textureChoices(asset)
    local out = {}
    if asset then
        pcall(function()
            local l = asset:getTextureChoices()
            for i = 0, l:size() - 1 do table.insert(out, l:get(i)) end
        end)
    end
    return out
end

local function allowsTint(asset)
    if not asset then return false end
    local ok, v = pcall(function() return asset:getAllowRandomTint() end)
    return ok and v == true
end

local function paint(item, entry)
    pcall(function()
        local iv = item:getVisual()
        if entry.tex ~= nil then iv:setTextureChoice(entry.tex) end
        if entry.tint then iv:setTint(ImmutableColor.new(entry.tint[1], entry.tint[2], entry.tint[3], 1)) end
        item:synchWithVisual()
    end)
end

-- Return a real source item without detaching it. Gear.giveClothing owns the transfer:
-- it records the outfit entry first, then removes the item from its current container.
-- Debug entries are materialized as fresh instances and never consume a source item.
local function materialize(player, slot)
    local cand = slot.cand
    local item = cand.item
    if not item then item = instanceItem(cand.fullType) end
    if not item then return nil end
    paint(item, slot.entry)
    return item
end

-- Ellie's current clothes as slots (key -> { entry, name, original }).
local function currentSlots(state)
    local slots = {}
    for i, e in ipairs(state and state.outfit or {}) do
        local ok, item = pcall(GF.gear.itemFromEntry, e)
        local key = ok and item and slotKey(item)
        if key then slots[key] = { entry = e, name = item:getDisplayName(), original = true, outfitIndex = i } end
    end
    return slots
end

local MODEL_ZOOM_DEFAULT = 1.0
local MODEL_ZOOM_MIN, MODEL_ZOOM_MAX, MODEL_ZOOM_STEP = 0.65, 1.65, 0.1
local MODEL_ZOOM_FILE = "Ellie_WardrobePreviewSize.txt"

local function loadModelZoom()
    local r = getFileReader(MODEL_ZOOM_FILE, false)
    if not r then return MODEL_ZOOM_DEFAULT end
    local value = tonumber(r:readLine())
    r:close()
    return math.max(MODEL_ZOOM_MIN, math.min(MODEL_ZOOM_MAX, value or MODEL_ZOOM_DEFAULT))
end

local function saveModelZoom(value)
    local w = getFileWriter(MODEL_ZOOM_FILE, true, false)
    if not w then return end
    w:write(tostring(value))
    w:close()
end

-- ---------------------------------------------------------------- window

local Win = ISCollapsableWindow:derive("EOWardrobeWindow")
W.Window = Win

local function newButton(win, text, fn, x, y, w)
    local b = ISButton:new(x, y, w, ROW, text, win, fn)
    b:initialise()
    b:instantiate()
    b.borderColor = { r = 1, g = 1, b = 1, a = 0.25 }
    win:addChild(b)
    return b
end

local function newList(win, x, y, w, h)
    local list = ISScrollingListBox:new(x, y, w, h)
    list:initialise()
    list:instantiate()
    list.itemheight = ROW
    list.selected = 0
    list.font = FONT
    list.drawBorder = true
    list.backgroundColor = { r = 0, g = 0, b = 0, a = 0.5 }
    win:addChild(list)
    return list
end

-- Row with the item's icon (installed on the items list).
local function drawItemRow(list, y, item, alt)
    local h = list.itemheight
    if list.selected == item.itemindex then list:drawRect(0, y, list:getWidth(), h - 1, 0.3, 0.7, 0.35, 0.15) end
    local data = item.item
    local x = 6
    if data and data.tex then
        list:drawTextureScaledAspect(data.tex, 4, y + 3, h - 6, h - 6, 1, 1, 1, 1)
        x = h + 4
    end
    list:drawText(item.text, x, y + (h - FH) / 2, 1, 1, 1, 1, FONT)
    return y + h
end

function Win:createChildren()
    ISCollapsableWindow.createChildren(self)
    local th = self:titleBarHeight()
    local modelH = self.height - th - PAD * 3 - ROW
    self.modelX, self.modelY, self.modelH = PAD, th + PAD, modelH
    self.model = ISUI3DModel:new(PAD, th + PAD, MODEL_W, modelH)
    self.model.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.model.borderColor = { r = 1, g = 1, b = 1, a = 0 }
    self:addChild(self.model)
    self.model:setState("idle")
    self.model:setDirection(IsoDirections.S)
    self.model:setIsometric(false)
    -- Avoid extra animation work while the game is paused with the wardrobe open.
    pcall(function() self.model:setDoRandomExtAnimations(false) end)
    self.model:setAnimateWhilePaused(false)
    self.modelZoom = loadModelZoom()
    self.model:setZoom(self.modelZoom)

    local ty = th + PAD + modelH + PAD
    self.turnLeft = newButton(self, "", Win.onTurnLeft, PAD, ty, ROW)
    self.turnLeft:setImage(getTexture("media/ui/ArrowLeft.png"))
    self.turnRight = newButton(self, "", Win.onTurnRight, PAD + MODEL_W - ROW, ty, ROW)
    self.turnRight:setImage(getTexture("media/ui/ArrowRight.png"))
    self.sizeDown = newButton(self, "-", Win.onSizeDown, PAD + ROW + 4, ty, ROW)
    self.sizeUp = newButton(self, "+", Win.onSizeUp, PAD + MODEL_W - ROW * 2 - 4, ty, ROW)

    local x0 = PAD * 2 + MODEL_W
    local listsTop = th + PAD + FH + 6
    local itemsX = x0 + CAT_W + PAD
    local itemsW = self.width - itemsX - PAD
    local pickerH = ROW * 2 + 12 + FH
    local listsH = self.height - listsTop - PAD * 2 - ROW * 4 - pickerH - 20
    self.catList = newList(self, x0, listsTop, CAT_W, listsH)
    self.catList:setOnMouseDownFunction(self, Win.onCategory)
    self.itemList = newList(self, itemsX, listsTop, itemsW, listsH)
    self.itemList.doDrawItem = drawItemRow
    self.itemList:setOnMouseDownFunction(self, Win.onPickItem)
    self.catX, self.itemsX, self.listsTop = x0, itemsX, listsTop
    self.removeSlotBtn = newButton(self, "Remove selected slot", Win.onRemoveSlot,
        x0, listsTop + listsH + 8, CAT_W)

    local py = listsTop + listsH + 8
    self.pickerY = py
    self.variant = ISComboBox:new(itemsX, py + FH + 2, itemsW, ROW, self, Win.onVariant)
    self.variant:initialise()
    self:addChild(self.variant)
    self.color = ISComboBox:new(itemsX, py + FH + 2 + ROW + 6, itemsW, ROW, self, Win.onColor)
    self.color:initialise()
    self:addChild(self.color)
    for _, c in ipairs(COLORS) do self.color:addOption(c[1]) end

    local by = self.height - PAD - ROW
    local bw = math.floor((self.width - x0 - PAD * 3) / 3)
    self.applyBtn = newButton(self, "Apply", Win.onApply, x0, by - ROW - 6, bw)
    self.applyBtn.backgroundColor = { r = 0.25, g = 0.45, b = 0.3, a = 0.9 }
    self.applyBtn.backgroundColorMouseOver = { r = 0.3, g = 0.55, b = 0.35, a = 1 }
    self.resetBtn = newButton(self, "Reset", Win.onReset, x0 + bw + PAD, by - ROW - 6, bw)
    self.closeBtn = newButton(self, "Close", Win.onCloseBtn, x0 + (bw + PAD) * 2, by - ROW - 6, bw)
    self.styleBtn = newButton(self, "Hair / skin / name...", Win.onStyle, x0, by, bw + PAD + bw)
    self.returnBtn = newButton(self, "Return my clothes", Win.onReturn, x0 + (bw + PAD) * 2, by, bw)

    local presetY = by - ROW * 2 - 12
    local vanillaY = presetY - ROW - 6
    self.vanillaPreset = ISComboBox:new(x0, vanillaY, math.floor((self.width - x0 - PAD * 3) * 0.68), ROW)
    self.vanillaPreset:initialise()
    self:addChild(self.vanillaPreset)
    self.vanillaPresetNames = {}
    self:refreshVanillaPresets()
    local vanillaButtonW = self.width - x0 - PAD * 3 - self.vanillaPreset:getWidth() - PAD
    self.loadVanillaBtn = newButton(self, "Import vanilla", Win.onLoadVanillaPreset,
        x0 + self.vanillaPreset:getWidth() + PAD, vanillaY, vanillaButtonW)
    local presetInputW = math.floor((self.width - x0 - PAD * 3) * 0.58)
    self.presetName = ISTextEntryBox:new("", x0, presetY, presetInputW, ROW)
    self.presetName:initialise()
    self.presetName:instantiate()
    self:addChild(self.presetName)
    local presetButtonW = math.floor((self.width - x0 - PAD * 3 - presetInputW) / 2)
    self.savePresetBtn = newButton(self, "Save preset", Win.onSavePreset,
        x0 + presetInputW + PAD, presetY, presetButtonW)
    self.loadPresetBtn = newButton(self, "Load preset", Win.onLoadPreset,
        x0 + presetInputW + PAD + presetButtonW + PAD, presetY, presetButtonW)

    self:loadData()
    self:refreshModel()
end

-- Collect candidates and Ellie's current clothes.
function Win:loadData()
    local state = GF.state(self.player)
    self.original = currentSlots(state)
    self.slots = {}
    for k, v in pairs(self.original) do self.slots[k] = v end
    local cands = self.debug and W.collectAll() or W.collectNearby(self.player)
    self.byKey = {}
    for _, c in ipairs(cands) do
        self.byKey[c.key] = self.byKey[c.key] or {}
        table.insert(self.byKey[c.key], c)
    end
    local keys, seen = {}, {}
    for k in pairs(self.byKey) do if not seen[k] then seen[k] = true table.insert(keys, k) end end
    for k in pairs(self.slots) do if not seen[k] then seen[k] = true table.insert(keys, k) end end
    table.sort(keys, function(a, b)
        local ma, mb = isMakeup(a), isMakeup(b)
        if ma ~= mb then return mb end
        return slotLabel(a) < slotLabel(b)
    end)
    self.catList:clear()
    for _, k in ipairs(keys) do
        local label = slotLabel(k)
        local n = self.byKey[k] and #self.byKey[k] or 0
        self.catList:addItem(label .. " (" .. n .. ")", k)
    end
    self.itemList:clear()
    self.currentKey = nil
    self:fillPickers(nil)
end

function Win:onCategory(key)
    self.currentKey = key
    self.itemList:clear()
    self.itemList.selected = 0
    local slot = self.slots[key]
    if slot then
        self.itemList:addItem("(currently wearing) " .. tostring(slot.name), { keep = true, key = key })
    end
    for _, cand in ipairs(self.byKey[key] or {}) do
        self.itemList:addItem(cand.name .. "  [" .. cand.source .. "]", cand)
    end
    self:fillPickers(slot and slot.cand and slot or nil)
end

function Win:onPickItem(data)
    if not data or not self.currentKey then return end
    if data.keep then
        self.slots[self.currentKey] = self.original[self.currentKey]
        self:fillPickers(nil)
    else
        local slot = { cand = data, entry = entryFor(data), name = data.name }
        self.slots[self.currentKey] = slot
        self:fillPickers(slot)
    end
    self:refreshModel()
end

function Win:onRemoveSlot()
    local key = self.currentKey
    if not key then return end
    self.slots[key] = nil
    self.itemList:clear()
    self:fillPickers(nil)
    self:refreshModel()
    self.catList.items = {}
    for k, cands in pairs(self.byKey) do
        local label = slotLabel(k) .. " (" .. tostring(#cands) .. ")"
        self.catList:addItem(label, k)
    end
    for k, slot in pairs(self.slots) do
        if not self.byKey[k] then self.catList:addItem(slotLabel(k) .. " (0)", k) end
    end
end

-- Variant and colour boxes for the chosen item.
function Win:fillPickers(slot)
    self.pickerSlot = slot
    self.variant:clear()
    self.variant.disabled = true
    self.color.disabled = true
    self.color.selected = 1
    if not slot then
        self.variant:addOption("(pick an item to change its variant)")
        self.variant.selected = 1
        return
    end
    local asset = assetOf(scriptOf(slot.cand))
    local textures = textureChoices(asset)
    if #textures > 1 then
        for i = 1, #textures do self.variant:addOption("Variant " .. i) end
        self.variant.selected = math.min(#textures, (slot.entry.tex or 0) + 1)
        self.variant.disabled = false
    else
        self.variant:addOption("No variants")
        self.variant.selected = 1
    end
    if allowsTint(asset) then self.color.disabled = false end
end

function Win:onVariant()
    local slot = self.pickerSlot
    if not slot or self.variant.disabled then return end
    slot.entry.tex = self.variant.selected - 1
    self:refreshModel()
end

function Win:onColor()
    local slot = self.pickerSlot
    if not slot or self.color.disabled then return end
    local c = COLORS[self.color.selected]
    slot.entry.tint = c and c[2] or nil
    self:refreshModel()
end

function Win:refreshModel()
    local entries = {}
    for _, s in pairs(self.slots) do table.insert(entries, s.entry) end
    local ok, desc = pcall(GF.style.makeDesc, Look.choice(), entries)
    if ok and desc then
        self.model:setSurvivorDesc(desc)
    else
        print("[EllieOverhaul] wardrobe preview failed: " .. tostring(desc))
    end
end

function Win:onTurnLeft()
    self.model:setDirection(self.model:getDirection():RotRight())
end

function Win:onTurnRight()
    self.model:setDirection(self.model:getDirection():RotLeft())
end

function Win:setPreviewSize(value)
    self.modelZoom = math.max(MODEL_ZOOM_MIN, math.min(MODEL_ZOOM_MAX, value))
    self.model:setZoom(self.modelZoom)
    saveModelZoom(self.modelZoom)
end

function Win:onSizeDown()
    self:setPreviewSize(self.modelZoom - MODEL_ZOOM_STEP)
end

function Win:onSizeUp()
    self:setPreviewSize(self.modelZoom + MODEL_ZOOM_STEP)
end

function Win:onReset()
    self.pendingVSM = nil
    self:loadData()
    self:refreshModel()
end

function Win:onSavePreset()
    local name = presetName(self.presetName:getText())
    if name == "" then
        print("[EllieOverhaul] enter a preset name first")
        return
    end
    local state = GF.state(self.player)
    local vsmBody = self.pendingVSM or (state and state.vsmBody)
    local data = encodeSlots(self.slots, vsmBody)
    if data == "" then
        print("[EllieOverhaul] no clothing selected to save")
        return
    end
    local presets = readPresets()
    presets[name] = data
    if writePresets(presets) then
        print("[EllieOverhaul] saved wardrobe preset: " .. name)
        pcall(function() HaloTextHelper.addText(self.player, "Saved preset: " .. name) end)
    else
        print("[EllieOverhaul] could not write wardrobe preset file")
    end
end

function Win:onLoadPreset()
    local name = presetName(self.presetName:getText())
    local data = readPresets()[name]
    if not data then
        print("[EllieOverhaul] wardrobe preset not found: " .. name)
        return
    end
    local loaded = decodeSlots(data)
    local vsmBody = decodeVSMBody(data)
    if not next(loaded) and not vsmBody then
        print("[EllieOverhaul] wardrobe preset contains no compatible clothing or Size Matters data: " .. name)
        return
    end
    if next(loaded) then self.slots = loaded end
    self.pendingVSM = vsmBody
    self:refreshModel()
    print("[EllieOverhaul] loaded wardrobe preset: " .. name)
    pcall(function() HaloTextHelper.addText(self.player, "Loaded preset: " .. name) end)
end

function Win:refreshVanillaPresets()
    self.vanillaPreset:clear()
    self.vanillaPresetNames = {}
    local presets = readVanillaPresets()
    for name in pairs(presets) do table.insert(self.vanillaPresetNames, name) end
    table.sort(self.vanillaPresetNames)
    for _, name in ipairs(self.vanillaPresetNames) do self.vanillaPreset:addOption(name) end
    if #self.vanillaPresetNames == 0 then
        self.vanillaPreset:addOption("(no vanilla presets found)")
        self.vanillaPreset.disabled = true
    else
        self.vanillaPreset.disabled = false
        self.vanillaPreset.selected = 1
    end
    print("[EllieOverhaul] loaded " .. tostring(#self.vanillaPresetNames) .. " vanilla outfit preset(s)")
end

function Win:onLoadVanillaPreset()
    local name = self.vanillaPresetNames and self.vanillaPresetNames[self.vanillaPreset.selected]
    if not name then return end
    local data = readVanillaPresets()[name]
    if not data then return end
    local loaded = decodeVanillaPreset(data)
    local vsmBody = decodeVSMBody(data)
    if not next(loaded) and not vsmBody then
        print("[EllieOverhaul] vanilla preset has no compatible clothing or Size Matters data: " .. name)
        pcall(function() HaloTextHelper.addText(self.player, "No compatible outfit data in preset") end)
        return
    end
    if next(loaded) then self.slots = loaded end
    self.pendingVSM = vsmBody
    self:refreshModel()
    print("[EllieOverhaul] imported vanilla outfit preset: " .. name)
    pcall(function() HaloTextHelper.addText(self.player, "Imported preset: " .. name) end)
end

function Win:onApply()
    local player = self.player
    local state = GF.state(player)
    if not state or state.dead or not GF.npc or GF.npc:isDead() then
        self:close()
        return
    end
    local given, failed, removed = 0, 0, 0
    local blockedSlots = {}
    -- Remove garments that were cleared or replaced in the preview before applying new ones.
    for key, original in pairs(self.original or {}) do
        local selected = self.slots[key]
        local selectedType = selected and (selected.cand and selected.cand.fullType or selected.entry and selected.entry.type)
        if not selected or (selectedType and selectedType ~= original.entry.type) then
            local index
            for i, e in ipairs(state.outfit or {}) do
                if e == original.entry then index = i break end
            end
            if index then
                local ok, didRemove = pcall(GF.gear.removeClothing, player, index, self.debug)
                if ok and didRemove then
                    removed = removed + 1
                else
                    failed = failed + 1
                    blockedSlots[key] = true
                end
            end
        end
    end
    for key, slot in pairs(self.slots) do
        if slot.cand and not blockedSlots[key] then
            local item = materialize(player, slot)
            if not item then
                failed = failed + 1
            else
                local fullType = item:getFullType()
                local ok = pcall(GF.gear.giveClothing, player, item)
                local last = state.outfit and state.outfit[#state.outfit]
                local equipped = ok and last and last.type == fullType and last.given == true
                if equipped then given = given + 1 else failed = failed + 1 end
            end
        end
    end
    local bodyApplied = self.pendingVSM and applyVSMBody(GF.npc, state, self.pendingVSM) or false
    print("[EllieOverhaul] wardrobe applied: " .. given .. " given, " .. removed .. " removed, " .. failed .. " failed")
    pcall(function()
        HaloTextHelper.addText(player, (given + removed > 0 or bodyApplied) and (GF.name() .. ": wardrobe updated") or "Nothing changed")
    end)
    self:close()
end

function Win:onStyle()
    local player = self.player
    self:close()
    GF.style.open(player)
end

-- Gives back every garment you handed her (WP_CompanionGear) and redresses her in her base outfit.
function Win:onReturn()
    local state = GF.state(self.player)
    if not state then return end
    pcall(GF.gear.returnGiven, self.player, state)
    pcall(GF.restyle, self.player)
    self:loadData()
    self:refreshModel()
end

function Win:onCloseBtn()
    self:close()
end

function Win:prerender()
    ISCollapsableWindow.prerender(self)
    self:drawRect(self.modelX, self.modelY, MODEL_W, self.modelH, 0.6, 0.12, 0.12, 0.12)
    self:drawRectBorder(self.modelX, self.modelY, MODEL_W, self.modelH, 0.4, 1, 1, 1)
    self:drawText("Slots", self.catX, self.listsTop - FH - 4, 0.9, 0.9, 0.9, 1, FONT)
    self:drawText(string.format("Preview size: %d%%", math.floor((self.modelZoom or 1) * 100 + 0.5)), PAD + 4, self.modelY + self.modelH - FH - 4, 0.9, 0.9, 0.9, 1, FONT)
    local heading = self.debug and "Items (debug: every clothing item)" or "Items (from your inventory and nearby containers)"
    self:drawText(heading, self.itemsX, self.listsTop - FH - 4, 0.9, 0.9, 0.9, 1, FONT)
    self:drawText("Texture variant / colour", self.itemsX, self.pickerY, 0.7, 0.7, 0.7, 1, FONT)
    if self.debug then
        self:drawText("DEBUG MODE", PAD + 4, self.modelY + 4, 1, 0.4, 0.4, 1, FONT)
    end
end

function Win:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if W.window == self then W.window = nil end
end

function Win:new(player)
    local w, h = 760, 560
    local x = getCore():getScreenWidth() / 2 - w / 2
    local y = getCore():getScreenHeight() / 2 - h / 2
    local o = ISCollapsableWindow.new(self, x, y, w, h)
    o.player = player
    o.debug = W.debugMode()
    o.title = GF.name() .. " - Wardrobe"
    o.resizable = false
    o.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.92 }
    return o
end

function W.open(player)
    if not player then return end
    if W.window then W.window:close() end
    local win = Win:new(player)
    win:initialise()
    win:addToUIManager()
    W.window = win
end

function W.toggle(player)
    if W.window then
        W.window:close()
        return
    end
    W.open(player)
end

-- F6 opens the regular wardrobe. Debug mode only changes the available clothing list;
-- it does not change the hotkey or the normal wardrobe entry point.
Events.OnKeyPressed.Add(function(key)
    if key ~= EO.wardrobeKey() then return end
    local player = getPlayer()
    local npc = GF.npc
    if not player or player:isDead() or not npc or npc:isDead() then return end
    W.toggle(player)
end)

-- ---------------------------------------------------------------- context menu next to Ellie

-- Restore an imported Size Matters body after Ellie is found or spawned again.
-- The saved companion state is authoritative; the VSM adapter prevents its normal
-- zombie profile assignment from replacing these values.
Events.OnZombieUpdate.Add(function(zombie)
    if zombie ~= GF.npc then return end
    local state = GF.state(nil)
    local body = state and state.vsmBody
    if not body or not VSM.Policy then return end
    if not sameVSMBody(zombie:getModData().VSM_CompanionBody, body) then
        applyVSMBody(zombie, state, body)
    end
end)

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test == true then return end
    local player = getSpecificPlayer(playerNum)
    local npc = GF.npc
    if not player or not npc or npc:isDead() or player:isDead() then return end
    if player:getVehicle() or npc:DistToSquared(player) > 100 then return end
    local near = false
    local first = worldobjects and worldobjects[1]
    local sq = first and first:getSquare()
    if sq then
        near = IsoUtils.DistanceToSquared(npc:getX(), npc:getY(), sq:getX() + 0.5, sq:getY() + 0.5) <= 4
    end
    if not near then return end
    local label = GF.name() .. ": Wardrobe"
    if W.debugMode() then label = label .. " (debug - all clothing)" end
    context:addOption(label, player, W.open)
end)
