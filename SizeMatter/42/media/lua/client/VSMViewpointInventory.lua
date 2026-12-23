local function install()
    if not ViewpointInvScreen or not ViewpointInvTabs or not ViewpointInvAvatar then return end
    if ViewpointInvScreen.vsmInstalled then return end
    ViewpointInvScreen.vsmInstalled = true
    local Panel = require 'VSMSizeShapeTab'
    local id = 'vsmAppearance'
    local revisions = setmetatable({}, {__mode='k'})
    Events.OnClothingUpdated.Add(function(player)
        if player then revisions[player] = (revisions[player] or 0) + 1 end
    end)

    local bind = ViewpointInvAvatar.bind
    function ViewpointInvAvatar:bind(player)
        if not player then return end
        local state = Panel.state({player=function() return player end})
        self.vsmHeightCm = state.height
        self.vsmBodyShape = state.shape
        self.vsmMuscular = state.muscle
        self.vsmDetails = state.details
        self.vsmMorphFemale = player:isFemale()
        self.vsmBodyModel = state.bodyModel
        local ready = VSMPlayerBodyState or {}
        local signature = tostring(player)..':'..tostring(state.bodyModel)..':'..tostring(player:isFemale())
            ..':'..tostring(ready.readyMale)..':'..tostring(ready.readyFemale)..':'..tostring(revisions[player] or 0)
        if signature ~= self.vsmSignature then
            bind(self, player)
            self:setAnimateWhilePaused(true)
            self.vsmSignature = signature
        end
    end

    local select = ViewpointInvTabs.select
    function ViewpointInvTabs:select(tab)
        if tab == id then self.active = id else select(self, tab) end
    end
    local create = ViewpointInvScreen.createChildren
    function ViewpointInvScreen:createChildren()
        create(self)
        local panel = Panel:new(0, 0, 660, 500)
        panel.playerNum = 0
        panel.vsmEmbedded = true
        panel:initialise()
        panel:setVisible(false)
        self:addChild(panel)
        self.vsmPanel = panel
        local button = ISButton:new(0, 0, 150, 28, 'Size and shape', self, function(screen)
            screen:selectTab(id)
        end)
        button:initialise()
        button:instantiate()
        button.prerender = function(b)
            local screen = b.parent
            if not screen or not screen.m then return end
            ViewpointInvStyle.tab(b, screen.m, 0, 0, b.width, b.height,
                'Size and shape', screen.tabs.active == id, b:isMouseOver())
        end
        button.render = function() end
        self:addChild(button)
        self.vsmButton = button
    end
    local show = ViewpointInvScreen.showAvatar
    function ViewpointInvScreen:showAvatar()
        show(self)
        if self.vsmPanel then self.vsmPanel:setVisible(self.tabs.active == id and not self.details) end
    end
    local arrange = ViewpointInvScreen.arrange
    function ViewpointInvScreen:arrange()
        arrange(self)
        -- The public 0.1.7 layout reserves space for moodles below its tab area.
        local area = self.tabs.area or self.centre
        if not area or not self.vsmPanel then return end
        local height = math.max(self.m.font + 10, math.floor(self.m.title * .7))
        local row = height + self.m.pad
        self.vsmButton:setX(area.x)
        self.vsmButton:setY(area.y)
        self.vsmButton:setHeight(height)
        self.vsmButton:setWidth(ViewpointInvStyle.labelWidth(self.m, 'Size and shape') + self.m.pad * 2)
        self.vsmPanel:setX(area.x)
        self.vsmPanel:setY(area.y + row)
        self.vsmPanel:setWidth(area.w)
        self.vsmPanel:setHeight(math.max(100, area.h - row))
    end
    local prerender = ViewpointInvScreen.prerender
    function ViewpointInvScreen:prerender()
        local player = getSpecificPlayer(0)
        if player and self.avatar then self.avatar:bind(player) end
        prerender(self)
    end
end
Events.OnGameStart.Add(install)
