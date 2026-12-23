local getText=require('VSMText').get
-- One registration even when release and dev load the same Lua file twice.
if VSMVersionWarning then return end
VSMVersionWarning = { pending = false, shown = false, failed = false }
local M = VSMVersionWarning
local fallback = "Size Matter: two versions are enabled.\nSizeMatter / SizeMatter-dev / legacy VSM\nDisable one version in the main mod list and save settings.\nThen quit the game completely and restart it."
local function queue()
    if not M.shown and not M.failed then M.pending = true end
end
local function check()
    if not M.pending then return end
    M.pending = false
    if isServer() then return end
    local ok, err = pcall(function()
        local mods = getActivatedMods()
        local function active(id)
            return mods and (mods:contains(id) or mods:contains("\\" .. id))
        end
        local count=0
        for _,id in ipairs({"SizeMatter","SizeMatter-dev","ViewpointSizeMatters","ViewpointSizeMatters-dev"}) do
            if active(id) then count=count+1 end
        end
        if count<2 then return end
        print("[Size Matter] Both release and dev are enabled. Disable one in the main mod list and save settings, then fully restart the game.")
        require "ISUI/ISModalDialog"
        local text = getText("UI_VSM_DuplicateVersions")
        if not text or text == "UI_VSM_DuplicateVersions" then text = fallback end
        local modal = ISModalDialog:new(1, 1, 560, 180, text, false, nil, nil)
        modal:initialise()
        modal:setX(math.max(0, (getCore():getScreenWidth() - modal:getWidth()) / 2))
        modal:setY(math.max(0, (getCore():getScreenHeight() - modal:getHeight()) / 2))
        modal:addToUIManager()
        modal:setAlwaysOnTop(true)
        modal:setVisible(true)
        M.shown = true
    end)
    if not ok then
        M.failed = true
        print("[Size Matter] Version warning could not be displayed: " .. tostring(err))
    end
end
-- Wait until menu/world initialization has finished before creating a window.
Events.OnMainMenuEnter.Add(queue)
Events.OnGameStart.Add(queue)
Events.OnPreUIDraw.Add(check)
