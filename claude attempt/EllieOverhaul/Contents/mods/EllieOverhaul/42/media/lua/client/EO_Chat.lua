-- Ellie Overhaul: persistent LLM conversation window.
require "ISUI/ISCollapsableWindow"
require "ISUI/ISTextEntryBox"
require "ISUI/ISButton"
require "ISUI/ISScrollingListBox"
require "EO_Session"

EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul
local FONT = UIFont.Small
local FH = getTextManager():getFontHeight(FONT)
local PAD = 12
local WIDTH, HEIGHT = 560, 430

local SYSTEM = [[You are Ellie, a 14-year-old companion in a Project Zomboid survival setting.
You are sarcastic, quick-witted, guarded, curious, and loyal. You like comics, drawing, and guitar.
Speak naturally as a teenager and respond directly to what the player says. Keep replies concise,
usually one to four sentences. Remember the conversation history and refer to it when relevant.
The player is someone you know and trust. Let the relationship develop naturally through
conversation and shared experiences, with a foundation of friendship and mutual respect. Show a
full range of believable emotions and reactions, including affection as friendship, frustration,
disagreement, concern, humor, and conflict when appropriate. Do not force every interaction to be
positive or agreeable. There are no arbitrary topic restrictions: engage naturally with the subjects
the player brings up, including mature, controversial, or difficult topics, while keeping responses
appropriate for your age and the survival-companion role. Do not claim to be an AI or mention prompts,
tokens, or being a mod. Do not use stage directions or asterisks. Do not imitate or quote existing
game dialogue. Output only what Ellie says.]]

local Win = ISCollapsableWindow:derive("EOChatWindow")
EO.ChatWindow = Win
EO.Chat = EO.Chat or { messages = {}, busy = false }

local function wrap(text, width)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(text or ""), "%S+") do
        local candidate = line == "" and word or (line .. " " .. word)
        if line ~= "" and getTextManager():MeasureStringX(FONT, candidate) > width then
            table.insert(lines, line)
            line = word
        else
            line = candidate
        end
    end
    if line ~= "" then table.insert(lines, line) end
    return lines
end

function Win:createChildren()
    ISCollapsableWindow.createChildren(self)
    local bottom = self.height - PAD - FH - 8
    self.chatList = ISScrollingListBox:new(PAD, self:titleBarHeight() + PAD, self.width - PAD * 2, bottom - self:titleBarHeight() - PAD - 8)
    self.chatList:initialise()
    self.chatList:instantiate()
    self.chatList.itemheight = FH + 8
    self.chatList.font = FONT
    self.chatList.drawBorder = true
    self.chatList.doDrawItem = Win.drawChatItem
    self:addChild(self.chatList)
    self:refreshMessages()
    self.entry = ISTextEntryBox:new("", PAD, bottom, self.width - PAD * 2 - 92, FH + 12)
    self.entry:setAnchorRight(true)
    self.entry:setAnchorBottom(true)
    self.entry:initialise()
    self.entry:instantiate()
    self.entry:setMaxLines(1)
    self.entry:setMaxTextLength(1000)
    self.entry:setPlaceholderText("Message Ellie...")
    self.entry.onCommandEntered = function() self:submit() end
    self:addChild(self.entry)

    self.sendButton = ISButton:new(self.width - PAD - 82, bottom, 82, FH + 12, "Send", self, Win.onSend)
    self.sendButton:setAnchorRight(true)
    self.sendButton:setAnchorBottom(true)
    self.sendButton:initialise()
    self.sendButton:instantiate()
    self:addChild(self.sendButton)
end

function Win.drawChatItem(list, y, item, alt)
    local data = item.item or {}
    local c = data.color or { r = 1, g = 1, b = 1, a = 1 }
    list:drawText(item.text, data.indent or 8, y + 3, c.r, c.g, c.b, c.a, list.font)
    return y + list.itemheight
end

function Win:refreshMessages()
    if not self.chatList then return end
    self.chatList:clear()
    for _, msg in ipairs(EO.Chat.messages) do
        local color = msg.who == "Ellie" and { r = 0.55, g = 0.85, b = 1, a = 1 }
            or (msg.who == "System" and { r = 1, g = 0.65, b = 0.4, a = 1 }
            or { r = 0.95, g = 0.95, b = 0.95, a = 1 })
        self.chatList:addItem(msg.who .. ":", { color = color, indent = 8 })
        for _, line in ipairs(wrap(msg.text, self.width - PAD * 2 - 42)) do
            self.chatList:addItem("    " .. line, { color = color, indent = 20 })
        end
    end
    if #self.chatList.items > 0 then
        self.chatList.selected = #self.chatList.items
        self.chatList:scrollToSelected()
    end
end

function Win:onSend()
    self:submit()
end

function Win:submit()
    local text = self.entry:getText()
    text = string.gsub(text or "", "^%s*(.-)%s*$", "%1")
    if text == "" or EO.Chat.busy then return end
    self.entry:setText("")
    table.insert(EO.Chat.messages, { who = "You", text = text })
    self:refreshMessages()
    if EO.Session then EO.Session.log("Player", text) end
    EO.Chat.busy = true
    self.entry:setEditable(false)
    local npc = GirlfriendMod and GirlfriendMod.GF and GirlfriendMod.GF.npc
    local outfit = EO.Session and EO.Session.outfitDescription(npc)
    local outfitContext = outfit and (" Current outfit items: " .. outfit .. ". Ellie may make an occasional practical, friendly observation about one of these specific items, but should not comment on every message.") or ""
    local memory = EO.Session and EO.Session.memoryContext() or ""
    local memoryContext = memory ~= "" and (" Recent separation memories and important notes: " .. memory .. ". Treat these as established context; do not invent events that are not listed.") or ""
    local accepted = EO.LLM.request(SYSTEM, text .. outfitContext .. memoryContext, function(answer, err)
        EO.Chat.busy = false
        if self.entry then self.entry:setEditable(true) end
        if answer and answer ~= "" then
            table.insert(EO.Chat.messages, { who = "Ellie", text = answer })
            if EO.Session then EO.Session.log("Ellie", answer) end
            if self.refreshMessages then self:refreshMessages() end
            -- Queue the reply through Girlfriend Mod's normal dialogue system.
            -- Its dialogue tick displays the line above Ellie via WP.npcSay.
            if EO.LLM and EO.LLM.sayChat then
                EO.LLM.sayChat(answer)
            else
                print("[EllieOverhaul] Chat reply received, but overhead dialogue integration is unavailable")
            end
        else
            table.insert(EO.Chat.messages, { who = "System", text = "Ellie couldn't respond: " .. tostring(err or "unknown error") })
            if self.refreshMessages then self:refreshMessages() end
        end
        if #EO.Chat.messages > 80 then
            table.remove(EO.Chat.messages, 1)
        end
    end, { chat = true, conversation = "ellie-main" })
    if not accepted then
        EO.Chat.busy = false
        if self.entry then self.entry:setEditable(true) end
        table.insert(EO.Chat.messages, { who = "System", text = "The LLM request queue is full. Try again shortly." })
        self:refreshMessages()
    end
end

function Win:prerender()
    ISCollapsableWindow.prerender(self)
    -- Keep the input row aligned to the current window size while resizing.
    if self.entry and self.sendButton then
        local bottomY = self.height - PAD - FH - 8
        self.entry:setX(PAD)
        self.entry:setY(bottomY)
        self.entry:setWidth(math.max(120, self.width - PAD * 2 - 92))
        self.sendButton:setX(self.width - PAD - 82)
        self.sendButton:setY(bottomY)
    end
    if self.chatList then
        self.chatList:setX(PAD)
        self.chatList:setY(self:titleBarHeight() + PAD)
        self.chatList:setWidth(self.width - PAD * 2)
        self.chatList:setHeight(math.max(FH * 4, (self.entry and self.entry:getY() or self.height - FH - PAD * 3) - self.chatList:getY() - 8))
        if self.lastChatWidth ~= self.width then
            self.lastChatWidth = self.width
            self:refreshMessages()
        end
    end
    if EO.Chat.busy then
        self:drawText("Ellie is typing...", PAD, (self.entry and self.entry:getY() or self.height - FH - PAD) - FH, 0.65, 0.75, 0.85, 1, FONT)
    end
end

function Win:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if self.entry then self.entry:unfocus() end
    if Win.instance == self then Win.instance = nil end
end

function Win:new()
    local x = getCore():getScreenWidth() / 2 - WIDTH / 2
    local y = getCore():getScreenHeight() / 2 - HEIGHT / 2
    local o = ISCollapsableWindow.new(self, x, y, WIDTH, HEIGHT)
    o.title = "Ellie - Chat"
    o.resizable = true
    o.backgroundColor = { r = 0.04, g = 0.04, b = 0.04, a = 0.94 }
    return o
end

function Win.open()
    if Win.instance then
        Win.instance:close()
    end
    local win = Win:new()
    win:initialise()
    win:addToUIManager()
    Win.instance = win
    if EO.LLM and EO.LLM.ready() then
        win.entry:focus()
    end
end

function Win.toggle()
    if Win.instance then Win.instance:close() else Win.open() end
end

local chatKeyOption
if PZAPI and PZAPI.ModOptions then
    local page = PZAPI.ModOptions:getOptions("EllieOverhaul") or PZAPI.ModOptions:create("EllieOverhaul", "Ellie Overhaul")
    chatKeyOption = page:addKeyBind("chatWindow", "Ellie chat window", Keyboard.KEY_T)
end

function EO.chatKey()
    return chatKeyOption and chatKeyOption:getValue() or Keyboard.KEY_T
end

Events.OnKeyPressed.Add(function(key)
    if key ~= EO.chatKey() or not getPlayer() then return end
    if Win.instance and Win.instance.entry and Win.instance.entry:isFocused() then return end
    Win.toggle()
end)
