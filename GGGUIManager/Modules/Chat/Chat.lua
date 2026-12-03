local addonName, ns = ...

-- Chat: replacement chat windows. Four panels stacked in the first tab of the left drawer, each showing the kinds of
-- messages you assign to it. The module listens for the game's chat events itself and writes the lines into its own
-- scrolling windows, so nothing of the game's chat frames is touched and they keep working as before.
--
-- Each kind of message belongs to a group (say, party, guild, the General channel, loot, and so on, see GROUPS). A panel
-- shows every group ticked for it, and a group can be in more than one panel. Click "Channels" in a panel's header to
-- choose its groups and its name. Typing still uses the game's own chat box: click the bar under the panels or press
-- Enter.
--
-- /ggg chat             open or close the chat tab
-- /ggg chat edit <1-4>  choose a panel's channels
-- /ggg chat stamps on|off
-- /ggg chat test        put sample lines in the panels
--
-- The files: Chat.lua (this one: the module, the groups, the events, the saved settings) and Panel.lua (the windows).

local Chat = {}
ns:RegisterModule("Chat", Chat)
ns.Chat = Chat
Chat.active = false
Chat.skipped = 0 -- messages whose text the game marked secret, which cannot be shown

Chat.PANELS = 5 -- the panels in the drawer: chat, channels, local, loot and system, whispers

local HISTORY = 400 -- lines kept, so a panel can be redrawn after its channels change

-- The groups a panel can show. events are the CHAT_MSG_ events without that start.
Chat.GROUPS = {
    { id = "say", label = "Say", events = { "SAY" } },
    { id = "yell", label = "Yell", events = { "YELL" } },
    { id = "emote", label = "Emotes", events = { "EMOTE", "TEXT_EMOTE" } },
    { id = "party", label = "Party", events = { "PARTY", "PARTY_LEADER" } },
    { id = "raid", label = "Raid", events = { "RAID", "RAID_LEADER", "RAID_WARNING" } },
    { id = "instance", label = "Instance and battleground", events = { "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "BATTLEGROUND", "BATTLEGROUND_LEADER" } },
    { id = "guild", label = "Guild", events = { "GUILD" } },
    { id = "officer", label = "Officer", events = { "OFFICER" } },
    { id = "whisper", label = "Whispers", events = { "WHISPER", "WHISPER_INFORM" } },
    { id = "bnwhisper", label = "Battle.net whispers", events = { "BN_WHISPER", "BN_WHISPER_INFORM" } },
    { id = "general", label = "General channel", events = { "CHANNEL" } },
    { id = "trade", label = "Trade channel", events = { "CHANNEL" } },
    { id = "defense", label = "Local defense", events = { "CHANNEL" } },
    { id = "lfg", label = "Looking for group", events = { "CHANNEL" } },
    { id = "channels", label = "Other channels", events = { "CHANNEL" } },
    { id = "monster", label = "Monsters and bosses", events = { "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE", "MONSTER_WHISPER", "RAID_BOSS_EMOTE", "RAID_BOSS_WHISPER" } },
    { id = "loot", label = "Loot", events = { "LOOT" } },
    { id = "money", label = "Money", events = { "MONEY" } },
    { id = "xp", label = "Experience, honor, reputation, skills", events = { "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN", "COMBAT_FACTION_CHANGE", "SKILL" } },
    { id = "system", label = "System messages", events = { "SYSTEM", "IGNORED" } },
    -- The red and yellow text in the middle of the screen: quest accepted and progress, "quest log is full", "you can't
    -- do that yet". These are not chat events, so they are listened for separately (see Enable).
    { id = "notices", label = "Game notices (quest accepted, errors)", events = {} },
}

local groupOfEvent = {} -- ["SAY"] = "say"
for _, group in ipairs(Chat.GROUPS) do
    for _, event in ipairs(group.events) do
        if event ~= "CHANNEL" then groupOfEvent[event] = group.id end
    end
end

local function Set(...)
    local set = {}
    for _, id in ipairs({ ... }) do set[id] = true end
    return set
end

local function DefaultPanels()
    return {
        { name = "Chat", groups = Set("say", "yell", "emote", "party", "raid", "instance", "guild", "officer", "monster") },
        { name = "Channels", groups = Set("general", "trade", "defense", "lfg", "channels") },
        { name = "Local", groups = Set("say", "yell", "emote", "monster") },
        { name = "Loot and system", groups = Set("loot", "money", "xp", "system", "notices") },
        { name = "Whispers", groups = Set("whisper", "bnwhisper") },
    }
end

---------------------------------------------------------------------
-- Turning an event into a line
---------------------------------------------------------------------
local function Plain(value)
    return not (issecretvalue and issecretvalue(value))
end

local PREFIXES = {
    PARTY = "[Party]", PARTY_LEADER = "[Party Leader]", RAID = "[Raid]", RAID_LEADER = "[Raid Leader]",
    RAID_WARNING = "[Raid Warning]", INSTANCE_CHAT = "[Instance]", INSTANCE_CHAT_LEADER = "[Instance Leader]",
    BATTLEGROUND = "[Battleground]", BATTLEGROUND_LEADER = "[Battleground Leader]", GUILD = "[Guild]", OFFICER = "[Officer]",
}

local VERBS = { SAY = "says", YELL = "yells", MONSTER_SAY = "says", MONSTER_YELL = "yells", WHISPER = "whispers", MONSTER_WHISPER = "whispers", BN_WHISPER = "whispers" }

local function ChannelGroup(baseName)
    local lower = (type(baseName) == "string" and Plain(baseName)) and baseName:lower() or ""
    if lower:find("^general") then return "general" end
    if lower:find("^trade") then return "trade" end
    if lower:find("^localdefense") or lower:find("^local") then return "defense" end
    if lower:find("^lookingforgroup") then return "lfg" end
    return "channels"
end

-- A player's name as a clickable link, in their class colour when the game can tell it from the GUID.
local function NameLink(sender, guid)
    local short = sender:gsub("%-.*$", "")
    local color
    if type(guid) == "string" and Plain(guid) and guid ~= "" and GetPlayerInfoByGUID then
        local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
        local info = ok and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if info then color = ("|cff%02x%02x%02x"):format(info.r * 255, info.g * 255, info.b * 255) end
    end
    local link = ("|Hplayer:%s|h[%s]|h"):format(sender, short)
    if color then return color .. link .. "|r" end
    return link
end

-- A Battle.net friend's name: light blue, with no link, since the game's player link would whisper the wrong person.
local function BNName(sender)
    local short = (sender:gsub("%-.*$", ""))
    return "|cff00b4f0[" .. short .. "]|r"
end

local function ColorOf(kind, channelIndex)
    local info = ChatTypeInfo and ((kind == "CHANNEL" and channelIndex and ChatTypeInfo["CHANNEL" .. channelIndex]) or ChatTypeInfo[kind])
    if info then return info.r, info.g, info.b end
    return 1, 1, 1
end

local function Stamp()
    return Chat.db.timestamps and ("|cff888888" .. date("%H:%M") .. "|r ") or ""
end

local function OnEvent(_, event, text, sender, _, _, _, _, _, channelIndex, baseName, _, _, guid)
    local kind = event:sub(10)
    if type(text) ~= "string" or not Plain(text) then
        Chat.skipped = Chat.skipped + 1
        return
    end
    if sender ~= nil and (type(sender) ~= "string" or not Plain(sender)) then sender = nil end
    if sender == "" then sender = nil end
    local group = kind == "CHANNEL" and ChannelGroup(baseName) or groupOfEvent[kind]
    if not group then return end

    local line
    local link = kind:sub(1, 3) == "BN_" and BNName or NameLink
    if sender and PREFIXES[kind] then
        line = ("%s %s: %s"):format(PREFIXES[kind], link(sender, guid), text)
    elseif sender and kind == "CHANNEL" then
        local label = (type(baseName) == "string" and Plain(baseName)) and baseName or "Channel"
        if type(channelIndex) == "number" and Plain(channelIndex) then label = channelIndex .. ". " .. label end
        line = ("[%s] %s: %s"):format(label, link(sender, guid), text)
    elseif sender and VERBS[kind] then
        line = ("%s %s: %s"):format(link(sender, guid), VERBS[kind], text)
    elseif sender and (kind == "WHISPER_INFORM" or kind == "BN_WHISPER_INFORM") then
        line = ("To %s: %s"):format(link(sender, guid), text)
    elseif sender and kind == "EMOTE" then
        line = ("%s %s"):format(link(sender, guid), text)
    else
        line = text
    end
    local r, g, b = ColorOf(kind, type(channelIndex) == "number" and Plain(channelIndex) and channelIndex or nil)
    Chat:Route({ group = group, text = Stamp() .. line, r = r, g = g, b = b })
end

---------------------------------------------------------------------
-- Routing to the panels
---------------------------------------------------------------------
local history = {}

function Chat:Route(entry)
    history[#history + 1] = entry
    if #history > HISTORY then table.remove(history, 1) end
    for index, panel in ipairs(self.db.panels) do
        if panel.groups[entry.group] then self.Panel:Add(index, entry) end
    end
end

function Chat:History()
    return history
end

---------------------------------------------------------------------
-- Hiding the game's own chat windows
---------------------------------------------------------------------
-- The game's chat box (the line you type in) is a child of its chat window, so hiding or fading the window would take
-- the box with it. Instead each window is made fully see-through and click-through and held that way with post-hooks,
-- while its chat box is told to ignore its window's transparency. The tabs and the buttons beside them are hidden,
-- and a hook hides them again if the game shows them. Nothing is written to a frame in combat that is protected,
-- since none of these are. With the setting off, everything goes back after /reload.
local hiding = false
local guard = false

local function Suppress(frame, hide)
    if not frame or frame.gggChatHooked then return end
    frame.gggChatHooked = true
    frame:HookScript("OnShow", function(self)
        if hiding then self:Hide() end
    end)
end

local function HideLoose(frame)
    if not frame then return end
    Suppress(frame)
    if hiding and frame:IsShown() then frame:Hide() end
end

local function MakeTransparent(frame)
    if not frame.gggAlphaHooked then
        frame.gggAlphaHooked = true
        hooksecurefunc(frame, "SetAlpha", function(self, alpha)
            if hiding and not guard and alpha ~= 0 then
                guard = true
                self:SetAlpha(0)
                guard = false
            end
        end)
    end
    guard = true
    frame:SetAlpha(0)
    guard = false
    frame:EnableMouse(false)
    if frame.EnableMouseWheel then frame:EnableMouseWheel(false) end
end

function Chat:ApplyDefaultChat()
    hiding = self.db.hideDefault ~= false
    if not hiding then return end
    for index = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. index]
        local box = frame and (frame.editBox or _G["ChatFrame" .. index .. "EditBox"])
        if frame then
            if box and box.SetIgnoreParentAlpha then
                box:SetIgnoreParentAlpha(true)
                MakeTransparent(frame)
            elseif index == 1 then
                print(ns.PREFIX .. "chat: this client cannot keep the chat box while the game's chat windows are hidden, so they stay.")
                hiding = false
                return
            end
            HideLoose(_G["ChatFrame" .. index .. "Tab"])
            HideLoose(_G["ChatFrame" .. index .. "ButtonFrame"])
        end
    end
    for _, name in ipairs({ "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton",
        "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton", "QuickJoinToastButton" }) do
        HideLoose(_G[name])
    end
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Chat:Init(settings)
    if settings.timestamps == nil then settings.timestamps = false end
    if settings.hideDefault == nil then settings.hideDefault = true end
    if type(settings.panels) ~= "table" then settings.panels = DefaultPanels() end
    local defaults = DefaultPanels()
    for index = 1, Chat.PANELS do
        local panel = settings.panels[index]
        if type(panel) ~= "table" then panel = defaults[index] end
        if type(panel.groups) ~= "table" then panel.groups = {} end
        if type(panel.name) ~= "string" or panel.name == "" then panel.name = defaults[index].name end
        settings.panels[index] = panel
    end
    -- How the height is shared out between the panels, as a number each. They are equal until the lines are dragged.
    if type(settings.weights) ~= "table" then settings.weights = {} end
    for index = 1, Chat.PANELS do
        if type(settings.weights[index]) ~= "number" or settings.weights[index] <= 0 then settings.weights[index] = 1 end
    end
    -- The whispers got a panel of their own, so the first panel no longer shows them (once, for settings saved before).
    if not settings.whisperPanel then
        settings.whisperPanel = true
        local first = settings.panels[1]
        if first and first.name == "Chat" and first.groups then first.groups.whisper = nil end
    end
    -- The game notices group is new: saved panels that show system messages get it once.
    if not settings.noticesAdded then
        settings.noticesAdded = true
        for _, panel in ipairs(settings.panels) do
            if type(panel.groups) == "table" and panel.groups.system then panel.groups.notices = true end
        end
    end
    -- Local and Loot and system swapped places once, for settings saved before that (a saved panel keeps its name and
    -- its channels, only the order changes).
    if not settings.localSwapped then
        settings.localSwapped = true
        local third, fourth = settings.panels[3], settings.panels[4]
        if third and fourth and third.name == "Loot and system" and fourth.name == "Local" then
            settings.panels[3], settings.panels[4] = fourth, third
        end
    end
    self.db = settings
    return true
end

function Chat:Enable()
    if self.active then return end
    self.active = true
    if ns.Layout and ns.Layout.active then
        pcall(function(L)
            L:Exempt("Chat", "chat-editor", "opens on demand")
            L:Exempt("Chat", "chat-copy", "opens on demand")
        end, ns.Layout)
    end
    local ok, err = pcall(function()
        local events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
        local seen = {}
        for _, group in ipairs(self.GROUPS) do
            for _, event in ipairs(group.events) do
                local name = "CHAT_MSG_" .. event
                if not seen[name] then
                    seen[name] = true
                    pcall(events.RegisterEvent, events, name) -- a client without that event just skips it
                end
            end
        end
        self.events = events

        -- The messages the game shows in the middle of the screen. Errors are red, the rest yellow.
        local notices = CreateFrame("Frame")
        notices:SetScript("OnEvent", function(_, event, _, message)
            if type(message) ~= "string" or not Plain(message) or message == "" then return end
            local r, g, b = 1, 0.82, 0
            if event == "UI_ERROR_MESSAGE" then r, g, b = 1, 0.2, 0.2 end
            Chat:Route({ group = "notices", text = Stamp() .. message, r = r, g = g, b = b })
        end)
        pcall(notices.RegisterEvent, notices, "UI_INFO_MESSAGE")
        pcall(notices.RegisterEvent, notices, "UI_ERROR_MESSAGE")
        self.notices = notices

        -- Plain print() writes into the game's own chat window, which is see-through while the game's chat windows are
        -- hidden. So every print (this addon's messages, and any other addon's) is copied into the panels as a system
        -- line. When the game's windows are shown there is no copy, or each line would appear twice.
        if not Chat.printHooked and type(_G.print) == "function" then
            Chat.printHooked = true
            hooksecurefunc("print", function(...)
                if not (Chat.active and Chat.db and Chat.db.hideDefault ~= false) then return end
                local parts = {}
                for index = 1, select("#", ...) do
                    local value = select(index, ...)
                    if issecretvalue and issecretvalue(value) then return end
                    parts[index] = tostring(value)
                end
                Chat:Route({ group = "system", text = Stamp() .. table.concat(parts, " "), r = 1, g = 1, b = 1 })
            end)
        end

        -- The game sets its chat windows up again at login and when they are changed, so this is repeated.
        local windows = CreateFrame("Frame")
        windows:RegisterEvent("UPDATE_CHAT_WINDOWS")
        windows:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
        windows:SetScript("OnEvent", function() pcall(Chat.ApplyDefaultChat, Chat) end)
        self:ApplyDefaultChat()
        C_Timer.After(3, function()
            pcall(Chat.ApplyDefaultChat, Chat)
            pcall(Chat.Panel.HookEditBoxes, Chat.Panel)
        end)
        pcall(self.Panel.HookEditBoxes, self.Panel)

        local panel = self.Panel
        if ns.Drawers and ns.Drawers.active then
            ns.Drawers:Register({
                id = "chat", title = "Chat", icon = "Interface\\Icons\\INV_Letter_15", quadrant = "bottom-left",
                build = function() return panel:Build() end,
            })
        else
            -- Without the drawers the panels sit on the left edge of the screen.
            local frame = panel:Build()
            frame:SetParent(UIParent)
            frame:SetClampedToScreen(true)
            frame:SetSize(panel.WIDTH, panel.HEIGHT)
            frame:ClearAllPoints()
            frame:SetPoint("LEFT", UIParent, "LEFT", 0, 0)
            frame:Show()
        end
    end)
    if not ok then print(ns.PREFIX .. "Chat failed to start: " .. tostring(err)) end
end

-- The events cannot be taken back while playing.
function Chat:Disable()
    if self.active then print(ns.PREFIX .. "Chat: turned off. The panels go away after /reload.") end
end

---------------------------------------------------------------------
-- Commands: /ggg chat
---------------------------------------------------------------------
ns:RegisterCommand("chat", function(rest)
    if not (Chat.db and Chat.active) then
        print(ns.PREFIX .. "Chat is not running.")
        return
    end
    local word, arg = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
    if word == "" then
        if ns.Drawers and ns.Drawers:Has("chat") then ns.Drawers:ToggleTab("chat") end
    elseif word == "edit" and tonumber(arg) and Chat.db.panels[tonumber(arg)] then
        Chat.Panel:Edit(tonumber(arg))
    elseif word == "stamps" and (arg == "on" or arg == "off") then
        Chat.db.timestamps = arg == "on"
        print(ns.PREFIX .. "chat time stamps: " .. arg)
    elseif word == "default" and (arg == "show" or arg == "hide") then
        Chat.db.hideDefault = arg == "hide"
        Chat:ApplyDefaultChat()
        print(ns.PREFIX .. (arg == "hide" and "the game's chat windows are hidden." or "the game's chat windows come back after /reload."))
    elseif word == "test" then
        for _, group in ipairs(Chat.GROUPS) do
            Chat:Route({ group = group.id, text = Stamp() .. ("[%s] a sample line"):format(group.label), r = 1, g = 1, b = 1 })
        end
    else
        print(ns.PREFIX .. "chat commands:")
        print("  /ggg chat   open or close the chat tab")
        print("  /ggg chat edit <1-4>   choose a panel's channels and name")
        print("  /ggg chat stamps on|off   a time before each new line")
        print("  /ggg chat default hide|show   the game's own chat windows (show needs /reload)")
        print("  /ggg chat test   a sample line for every kind of message")
        print(("  %d messages could not be shown because the game marked them secret."):format(Chat.skipped))
    end
end, "the replacement chat panels (/ggg chat help)")
