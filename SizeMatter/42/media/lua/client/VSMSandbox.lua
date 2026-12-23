require "OptionScreens/SandboxOptions"
require "OptionScreens/ServerSettingsScreen"
require "ISUI/AdminPanel/ISServerSandboxOptionsUI"
local P = require "VSMPolicy"
local refresh = require "VSMSandboxPresentation"
-- B42 creates/rebuilds individual pages lazily (including after a search).
-- settingsToUI can run before those labels exist.
local previousPanel = SandboxOptionsScreen.createPanel
if previousPanel then
 function SandboxOptionsScreen:createPanel(page)
  local panel=previousPanel(self,page)
  refresh(self.controls)
  return panel
 end
end
local function normalize(options, controls)
    P.normalizeOptions(options)
    for _, name in ipairs({"ZombieMinHeight", "ZombieMaxHeight", "CharacterMinHeight", "CharacterMaxHeight"}) do
        local full = "ViewpointSizeMatters." .. name
        local option = options:getOptionByName(full)
        local control = controls and controls[full]
        -- Vanilla also calls settingsFromUI every frame for highlighting.
        -- Never rewrite a focused entry while the user is typing its digits.
        if option and control and not control:isFocused() then control:setText(option:getValueAsString()) end
    end
    refresh(controls)
end
local previousSandbox = SandboxOptionsScreen.settingsFromUI
function SandboxOptionsScreen:settingsFromUI(options)
    previousSandbox(self, options)
    normalize(options, self.controls)
end
-- The hosting editor's Page3 class is local to the base game's module.
-- Install on its instance instead of exporting or replacing the vanilla class.
local previousCreate = ServerSettingsScreen.create
function ServerSettingsScreen:create()
    previousCreate(self)
    local page = self.pageEdit
    if not page or page.vsmFunModeInstalled then return end
    page.vsmFunModeInstalled = true
    local previousWrite = page.settingsToUIAux
    function page:settingsToUIAux(category, options)
        previousWrite(self, category, options)
        if category == "Sandbox" then refresh(self.controls.Sandbox) end
    end
    refresh(page.controls.Sandbox)
    local previousRead = page.settingsFromUIAux
    function page:settingsFromUIAux(category, options)
        previousRead(self, category, options)
        if category == "Sandbox" then normalize(options, self.controls.Sandbox) end
    end
end
local previousAdmin = ISServerSandboxOptionsUI.settingsFromUI
function ISServerSandboxOptionsUI:settingsFromUI(options)
    previousAdmin(self, options)
    normalize(options, self.controls)
end

-- Initial opening and preset loading must also update labels, before any edits.
local previousToUI = SandboxOptionsScreen.settingsToUI
function SandboxOptionsScreen:settingsToUI(options)
    previousToUI(self, options)
    refresh(self.controls)
end
local previousAdminToUI = ISServerSandboxOptionsUI.settingsToUI
function ISServerSandboxOptionsUI:settingsToUI(options)
    previousAdminToUI(self, options)
    refresh(self.controls)
end
local previousAdminCreate = ISServerSandboxOptionsUI.createChildren
function ISServerSandboxOptionsUI:createChildren()
    previousAdminCreate(self)
    refresh(self.controls)
end
local previousAdminTick = ISServerSandboxOptionsUI.onTickBoxSelected
function ISServerSandboxOptionsUI:onTickBoxSelected(index, value, name)
    previousAdminTick(self, index, value, name)
    refresh(self.controls)
end

-- Resolve the page by its stable option namespace, even if engine translation fails.
local previousSettingsTable=ServerSettingsScreen.getSandboxSettingsTable
function ServerSettingsScreen.getSandboxSettingsTable(...)
 local pages=previousSettingsTable(...)
 for _,page in ipairs(pages) do
  for _,setting in ipairs(page.settings or {}) do
   if type(setting.name)=='string' and setting.name:sub(1,#'ViewpointSizeMatters.')=='ViewpointSizeMatters.' then
    page.name='Size Matters';break
   end
  end
 end
 return pages
end
