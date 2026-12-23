local getText=require('VSMText').get
-- B42 hides ModSelector before ModLoadOrderPanel.instantiate, which crashes
-- if a save's active IDs contain an entry absent from model.mods.
if VSMModOrderGuardLoaded then return end
VSMModOrderGuardLoaded = true
local function bindExistingButton()
    local state = ModSelector and ModSelector.vsmOrderGuard
    local panel = ModSelector and ModSelector.instance
    local button = panel and panel.modOrderbtn
    -- ISButton captures onclick at creation; replacing the class method alone
    -- does not update an already-created menu. Leave unrelated handlers alone.
    if type(state) == "table" and button and button.onclick == state.original then
        button.onclick = state.wrapped
        print("[Size Matter] Mod-order guard bound to existing button (0.3.3).")
    end
end
local function install()
    if not ModSelector or not ModSelector.onOptionMouseDown then return end
    if ModSelector.vsmOrderGuard then bindExistingButton(); return end
    local original = ModSelector.onOptionMouseDown
    local function report(panel, ids, detail)
        panel:setVisible(true)
        print("[Size Matter] Mod load order could not open: " .. detail)
        local ok, err = pcall(function()
            require "ISUI/ISModalDialog"
            local key = ids and "UI_VSM_ModOrderMissing" or "UI_VSM_ModOrderError"
            local text = getText(key)
            if not text or text == key then
                text = ids and "Cannot open mod load order: these active Mod IDs are missing.\nRestore the mods or correct the save's mod selection.\nNo mods were removed."
                    or "Cannot open mod load order. The mod list has been restored.\nDetails were written to console.txt."
            end
            if ids then
                text = text .. "\n\n" .. table.concat(ids, "\n", 1, math.min(#ids, 8))
                if #ids > 8 then text = text .. "\n... (console.txt)" end
            end
            local dialog = ISModalDialog:new(1, 1, 560, 180, text, false, nil, nil)
            dialog:initialise()
            dialog:setX(math.max(0, (getCore():getScreenWidth() - dialog:getWidth()) / 2))
            dialog:setY(math.max(0, (getCore():getScreenHeight() - dialog:getHeight()) / 2))
            dialog:addToUIManager()
            dialog:setAlwaysOnTop(true)
            dialog:setVisible(true)
        end)
        if not ok then print("[Size Matter] Mod order message failed: " .. tostring(err)) end
    end
    function ModSelector:onOptionMouseDown(button, x, y)
        if not button or button.internal ~= "MODSORDER" then return original(self, button, x, y) end
        local ok, result = pcall(function()
            local missing = {}
            local active = self.model:getActiveMods():getMods()
            for i = 0, active:size() - 1 do
                local id = active:get(i)
                if not self.model.mods[id] then missing[#missing + 1] = tostring(id) end
            end
            if #missing > 0 then
                report(self, missing, "missing metadata for " .. table.concat(missing, ", "))
                return
            end
            return original(self, button, x, y)
        end)
        if not ok then report(self, nil, tostring(result)) else return result end
    end
    ModSelector.vsmOrderGuard = { original = original, wrapped = ModSelector.onOptionMouseDown }
    bindExistingButton()
end
-- Cover both early loading and menus/buttons created before or after the event.
-- OnPreUIDraw also handles a new selector instance without a game-world tick.
install()
Events.OnMainMenuEnter.Add(install)
Events.OnPreUIDraw.Add(install)
