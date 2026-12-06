local addonName, ns = ...

-- Track: a list of monsters and people you want to know about. Type a name into the window, and from then on the
-- module watches for it the way the FriendOrFoe module watches for foes: when a tracked name's nameplate shows up,
-- you mouse over it or target it, or a monster of that name speaks nearby, a bar appears with a sound and a click to
-- target it. Each name in the list also remembers when and where it was last seen.
--
-- /ggg track              open or close the window
-- /ggg track add <name>   add a name
-- /ggg track remove <name>
-- and the rest in /ggg track help.
--
-- The files: Track.lua (this one: the module, the saved list and the commands), Bars.lua (the alert bars),
-- Quests.lua (adding the monsters your quests want killed), Scanner.lua (finding the names) and Window.lua (the
-- window).

local Track = {}
ns:RegisterModule("Track", Track)
ns.Track = Track
Track.active = false

local defaults = {
    targets = {}, -- [lower case name] = { name, added, lastSeen, lastZone, seen }
    alerts = true, -- show the bars
    sound = true,
    duration = 30, -- seconds a bar stays
    clickMacro = "", -- macro lines run after the bar targets the monster when it is clicked, {name} is the monster's name
    skipCommon = false, -- no alerts for ordinary monsters that a quest, the zone or a pet skill put on the list
    autoQuests = true, -- keep the list in step with the monsters your quests want killed
    questAll = false, -- also take monsters a quest wants more than once
    questIgnored = {}, -- ["name:questID"] = true for quest names you removed yourself
    windowPoint = nil, -- { point, relativePoint, x, y }
    barPoint = nil, -- { x, y } from the top centre of the screen
}

---------------------------------------------------------------------
-- The list
---------------------------------------------------------------------
-- A tidy name: no spaces at the ends, one space between words.
local function Tidy(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    return text
end

local function KeyOf(name)
    return Tidy(name):lower()
end

-- The realm part of a name as it is compared: no spaces or hyphens, on this realm when none is given.
function Track.NormalizeRealm(realm)
    if not realm or realm == "" then realm = GetRealmName() or "" end
    return (realm:gsub("[%s%-]", ""))
end

function Track:Get(name)
    return self.db.targets[KeyOf(name)]
end

-- Finds a tracked entry for a name the game gave us. A tracked "Name" matches that name on any realm, and a tracked
-- "Name-Realm" only matches on that realm. Returns the key and the entry, or nil.
function Track:Find(name, realm)
    local targets = self.db.targets
    local lower = name:lower()
    if targets[lower] then return lower, targets[lower] end
    local withRealm = lower .. "-" .. Track.NormalizeRealm(realm):lower()
    if targets[withRealm] then return withRealm, targets[withRealm] end
    return nil
end

-- Adds a name. Returns true when it was new.
function Track:Add(name)
    name = Tidy(name)
    if name == "" then return false end
    local key = KeyOf(name)
    if self.db.targets[key] then return false, "already" end
    self.db.targets[key] = { name = name, added = time(), seen = 0 }
    self:Changed()
    return true
end

function Track:Remove(name)
    local key = KeyOf(name)
    local entry = self.db.targets[key]
    if not entry then return false end
    -- A name taken from a quest and removed by hand stays off for that quest.
    if entry.source == "quest" and entry.questID then
        self.db.questIgnored[key .. ":" .. tostring(entry.questID)] = true
    end
    self.db.targets[key] = nil
    self:Changed()
    return true
end

-- The list sorted by name, as { key, entry } rows.
function Track:Sorted()
    local list = {}
    for key, entry in pairs(self.db.targets) do list[#list + 1] = { key = key, entry = entry } end
    table.sort(list, function(a, b) return a.entry.name:lower() < b.entry.name:lower() end)
    return list
end

-- Tells the window the list or a last-seen time changed.
function Track:Changed()
    if self.Window and self.Window.Refresh then self.Window:Refresh() end
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Track:Init(settings)
    for key, value in pairs(defaults) do
        if settings[key] == nil and value ~= nil then
            settings[key] = type(value) == "table" and {} or value
        end
    end
    self.db = settings
    return true
end

function Track:Enable()
    if self.active then return end
    self.active = true
    if ns.Layout and ns.Layout.active then
        pcall(function(L)
            L:AlertUser("Track", "track-bars")
        end, ns.Layout)
    end
    local ok, err = pcall(function()
        self.Bars:Init()
        self.Scanner:Start()
        self.Quests:Start()
    end)
    if not ok then print(ns.PREFIX .. "Track failed to start: " .. tostring(err)) end
    -- The window becomes a tab in the right-hand drawer when the Drawers module is running.
    if ns.Drawers then
        local window = self.Window
        ns.Drawers:Register({
            id = "track", title = "Tracking", icon = "Interface\\Icons\\Ability_Tracking", quadrant = "bottom-right",
            build = function() return window:GetFrame() end,
            dock = function(frame) window:Dock(frame) end,
        })
    end
end

-- The scanner's events cannot be taken back while playing.
function Track:Disable()
    if self.active then
        print(ns.PREFIX .. "Track: turned off. The scanning stops after /reload.")
    end
end

---------------------------------------------------------------------
-- Commands: /ggg track
---------------------------------------------------------------------
local function OnOff(word)
    if word == "on" then return true end
    if word == "off" then return false end
    return nil
end

ns:RegisterCommand("track", function(rest)
    if not Track.db then
        print(ns.PREFIX .. "Track is not running.")
        return
    end
    local word, arg = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "" then
        Track.Window:Toggle()
    elseif word == "add" then
        if arg == "" then
            print(ns.PREFIX .. "usage: /ggg track add <name of a monster or player>")
        elseif Track:Add(arg) then
            print(ns.PREFIX .. ("tracking %s."):format(Tidy(arg)))
        else
            print(ns.PREFIX .. ("%s is already tracked."):format(Tidy(arg)))
        end
    elseif word == "remove" then
        if Track:Remove(arg) then
            print(ns.PREFIX .. ("stopped tracking %s."):format(Tidy(arg)))
        else
            print(ns.PREFIX .. ("%s is not on the list."):format(arg))
        end
    elseif word == "list" then
        local list = Track:Sorted()
        print(ns.PREFIX .. ("%d tracked:"):format(#list))
        for _, row in ipairs(list) do print("  " .. row.entry.name) end
    elseif word == "quests" then
        local sub, subArg = arg:match("^(%S*)%s*(%S*)")
        if sub == "auto" and OnOff(subArg:lower()) ~= nil then
            Track.db.autoQuests = OnOff(subArg:lower())
            print(ns.PREFIX .. "keeping the list in step with your quests: " .. subArg:lower())
        elseif sub == "all" and OnOff(subArg:lower()) ~= nil then
            Track.db.questAll = OnOff(subArg:lower())
            print(ns.PREFIX .. "including monsters a quest wants more than once: " .. subArg:lower())
            Track.Quests:Sync(false)
        else
            Track.Quests:Sync(true)
        end
    elseif word == "test" then
        Track.Bars:Preview()
    elseif word == "sound" and OnOff(arg) ~= nil then
        Track.db.sound = OnOff(arg)
        print(ns.PREFIX .. "track sound: " .. arg)
    elseif word == "macro" then
        if arg ~= "" then
            Track.db.clickMacro = (arg:lower() == "clear") and "" or arg
            Track.Bars:ReapplyMacros()
        end
        local macro = Track.db.clickMacro or ""
        print(ns.PREFIX .. (macro:match("%S") and ("track click macro: " .. macro) or "track click macro: none, a click only targets"))
    elseif word == "common" and OnOff(arg) ~= nil then
        Track.db.skipCommon = not OnOff(arg)
        print(ns.PREFIX .. "alerts for common monsters from quests, the zone and pet skills: " .. arg)
    elseif word == "alerts" and OnOff(arg) ~= nil then
        Track.db.alerts = OnOff(arg)
        print(ns.PREFIX .. "track alert bars: " .. arg)
    else
        print(ns.PREFIX .. "track commands:")
        print("  /ggg track   open or close the window")
        print("  /ggg track add <name>   track a monster or player (a name on its own matches on any realm)")
        print("  /ggg track remove <name>   stop tracking it")
        print("  /ggg track list   show the list in chat")
        print("  /ggg track quests   add the specific monsters your quests want killed (it also happens by itself)")
        print("  /ggg track quests auto on|off   keep the list in step with your quests")
        print("  /ggg track quests all on|off   also take monsters a quest wants many of")
        print("  /ggg track test   show a sample alert bar")
        print("  /ggg track sound on|off   the alert sound")
        print("  /ggg track alerts on|off   the alert bars")
        print("  /ggg track common on|off   alerts for ordinary monsters that quests, the zone or pet skills put on the list (names you typed always alert)")
        print("  /ggg track macro <lines>   run these macro lines after a click targets the monster ({name} is its name), clear removes them")
        print("  Click a bar to target what it found and run the click macro, right-click or x to dismiss it.")
    end
end, "the tracking list and window (/ggg track help)")
