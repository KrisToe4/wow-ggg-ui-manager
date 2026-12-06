local addonName, ns = ...

-- Gathering: what you gather with your gathering skills (Herbalism, Mining, Skinning) and the base that the Fishing
-- module builds on. It does two things.
--
--   The log     every item that comes in from a gathering cast is counted, for this session and for all time, and by
--               zone. The window is a tab of the right-hand drawer (Window.lua).
--   The alerts  a list of names to watch for (/ggg gather watch add Rosecap). A bar shows in the alert stack when
--               one of them comes in, and when you mouse over a node with that name.
--
-- What the game allows: addons cannot read the minimap tracking blips, and herbs and ore are objects, not units, so
-- there is no way to be told about a node that is out of sight. The node alert works from the tooltip of the node you
-- point at.
--
-- A gathering cast is found with UNIT_SPELLCAST_SENT (its target is the node's name). The loot that follows within a few
-- seconds is counted for it, from the loot line in the chat.
--
-- Other modules add to it:
--   Gathering:RegisterKind{ id, title, icon, spells = { spell ids }, window = seconds loot may follow a cast,
--                           mapItem = function(name, quality) return name end, stat = function(mode) return text end }
--   Gathering:Listen("cast" | "gathered", function(...) end)
--     cast      (kind, nodeName)
--     gathered  (kind, itemName, count, quality, nodeName, zone)
--
-- /ggg gather   open the window, and the rest in /ggg gather help.

local Gathering = {}
ns:RegisterModule("Gathering", Gathering)
ns.Gathering = Gathering
Gathering.active = false
Gathering.kinds = {} -- [id] = kind
Gathering.order = {} -- ids in the order they were registered
Gathering.session = {} -- [id] = { items = { [name] = count }, zones = { [zone] = { [name] = count } }, total = 0 }
local listeners = { cast = {}, gathered = {} }

local defaults = {
    log = {}, -- [kind] = { items = { [name] = count }, zones = { [zone] = { [name] = count } }, nodes = { [name] = count }, total = 0 }
    off = {}, -- [character] = { [kind] = true } for the kinds that character does not use
    watch = {}, -- [lower case name] = name, what to alert for
    alerts = true, -- a bar when a watched item comes in or a watched node is under the mouse
    nodeAlerts = true, -- the part of that for nodes under the mouse
    sound = true,
    duration = 8, -- seconds a bar stays
    kind = "herbalism", -- the kind the window shows
    view = "session", -- session, all or zone
}

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

---------------------------------------------------------------------
-- Kinds
---------------------------------------------------------------------
function Gathering:RegisterKind(spec)
    if type(spec) ~= "table" or type(spec.id) ~= "string" or self.kinds[spec.id] then return nil end
    spec.window = spec.window or 8
    spec.spellSet = {}
    for _, id in ipairs(spec.spells or {}) do spec.spellSet[id] = true end
    self.kinds[spec.id] = spec
    self.order[#self.order + 1] = spec.id
    self.session[spec.id] = { items = {}, zones = {}, total = 0, started = time() }
    return spec
end

function Gathering:Listen(event, func)
    if listeners[event] and type(func) == "function" then
        listeners[event][#listeners[event] + 1] = func
    end
end

local function Fire(event, ...)
    for _, func in ipairs(listeners[event]) do
        local ok, err = pcall(func, ...)
        if not ok then print(ns.PREFIX .. ("a gathering listener failed: %s"):format(tostring(err))) end
    end
end

Gathering:RegisterKind{ id = "herbalism", title = "Herbs", icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow",
    spells = { 2366, 2368, 3570, 11993 } }
Gathering:RegisterKind{ id = "mining", title = "Ore", icon = "Interface\\Icons\\Trade_Mining",
    spells = { 2575, 2576, 3564, 10248, 29354 } }
Gathering:RegisterKind{ id = "skinning", title = "Skins", icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
    spells = { 8613, 8617, 8618, 10768, 32678 } }

-- Each character chooses the kinds it uses, so a hunter can keep only fishing. All are on until switched off.
local function Character()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

function Gathering:KindOn(id)
    local off = self.db and self.db.off[Character()]
    return not (off and off[id])
end

function Gathering:SetKindOn(id, on)
    if not self.db then return end
    local key = Character()
    self.db.off[key] = self.db.off[key] or {}
    self.db.off[key][id] = (not on) or nil
    if self.Window and self.Window.Refresh then self.Window:Refresh() end
end

-- The ids of the kinds this character uses, in order.
function Gathering:ActiveKinds()
    local list = {}
    for _, id in ipairs(self.order) do
        if self:KindOn(id) then list[#list + 1] = id end
    end
    return list
end

-- The kind a spell belongs to, from its id (or its name on a client that sends the name).
local namesBuilt
local kindOfName = {}
local function KindOfSpell(spell)
    if type(spell) == "number" then
        for _, id in ipairs(Gathering.order) do
            if Gathering.kinds[id].spellSet[spell] then return id end
        end
        return nil
    end
    if not namesBuilt or namesBuilt ~= #Gathering.order then
        namesBuilt = #Gathering.order
        wipe(kindOfName)
        for _, id in ipairs(Gathering.order) do
            for spellID in pairs(Gathering.kinds[id].spellSet) do
                local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
                    or (GetSpellInfo and GetSpellInfo(spellID))
                if type(name) == "string" then kindOfName[name] = id end
            end
        end
    end
    return kindOfName[spell]
end

---------------------------------------------------------------------
-- The log
---------------------------------------------------------------------
local function ZoneText()
    local zone = GetZoneText and GetZoneText() or nil
    if zone and zone ~= "" then return zone end
    return "Unknown"
end

local function Bump(store, kindID, name, count, zone, node)
    store.items[name] = (store.items[name] or 0) + count
    store.total = (store.total or 0) + count
    store.zones[zone] = store.zones[zone] or {}
    store.zones[zone][name] = (store.zones[zone][name] or 0) + count
    if node then
        store.nodes = store.nodes or {}
        store.nodes[node] = (store.nodes[node] or 0) + 1
    end
end

function Gathering:Record(kindID, name, count, quality, node)
    local kind = self.kinds[kindID]
    if not (kind and self.db) then return end
    if not self:KindOn(kindID) then return end
    if kind.mapItem then
        local ok, mapped = pcall(kind.mapItem, name, quality)
        if ok and type(mapped) == "string" then name = mapped end
    end
    local zone = ZoneText()
    self.db.log[kindID] = self.db.log[kindID] or { items = {}, zones = {}, nodes = {}, total = 0 }
    local saved = self.db.log[kindID]
    saved.items, saved.zones, saved.nodes = saved.items or {}, saved.zones or {}, saved.nodes or {}
    Bump(saved, kindID, name, count, zone, node)
    Bump(self.session[kindID], kindID, name, count, zone, node)
    if self.Window and self.Window.Refresh then self.Window:Refresh() end
end

-- The log to show: view is "session", "all" or "zone" (this zone, all time).
function Gathering:Rows(kindID, view)
    local store
    if view == "session" then
        store = self.session[kindID]
    else
        store = self.db and self.db.log[kindID]
    end
    local items = store and store.items or {}
    if view == "zone" then
        items = store and store.zones and store.zones[ZoneText()] or {}
    end
    local rows, total = {}, 0
    for name, count in pairs(items) do
        rows[#rows + 1] = { name = name, count = count }
        total = total + count
    end
    table.sort(rows, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return rows, total
end

function Gathering:ClearSession(kindID)
    self.session[kindID] = { items = {}, zones = {}, total = 0, started = time() }
    if self.Window and self.Window.Refresh then self.Window:Refresh() end
end

---------------------------------------------------------------------
-- The alert bar
---------------------------------------------------------------------
local pool = {}

local function Release(frame)
    if not frame.used then return end
    frame.used = false
    frame.entry = nil
    frame:Hide()
    pool[#pool + 1] = frame
end

local function MakeBar()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    local back = frame:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.05, 0.3, 0.12, 0.7)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.text:SetAllPoints()
    frame.text:SetTextColor(0.85, 1, 0.85)
    frame:Hide()
    return frame
end

function Gathering:Notify(text)
    if not (ns.Alerts and self.db) then
        print(ns.PREFIX .. text)
        return
    end
    local frame = table.remove(pool) or MakeBar()
    frame.used = true
    frame:SetSize(ns.Alerts:Width(), 40)
    frame.text:SetText(text)
    frame:SetAlpha(1)
    local entry = ns.Alerts:Add({ owner = "Gathering", id = "found", frame = frame, height = 40,
        onRemove = function() Release(frame) end })
    frame.entry = entry
    frame:Show()
    C_Timer.After(self.db.duration or 8, function()
        if frame.used and frame.entry == entry then
            ns.Alerts:Remove(entry)
            Release(frame)
        end
    end)
    if self.db.sound ~= false then
        local kit = (_G.SOUNDKIT and _G.SOUNDKIT.UI_70_BOOST_THANKSFORPLAYING_SMALLER) or 8959
        pcall(PlaySound, kit, "SFX")
    end
end

---------------------------------------------------------------------
-- The watch list
---------------------------------------------------------------------
local function Tidy(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    return text
end

function Gathering:Watch(name)
    name = Tidy(name)
    if name == "" or not self.db then return false end
    local key = name:lower()
    if self.db.watch[key] then return false end
    self.db.watch[key] = name
    return true
end

function Gathering:Unwatch(name)
    local key = Tidy(name):lower()
    if not (self.db and self.db.watch[key]) then return false end
    self.db.watch[key] = nil
    return true
end

function Gathering:WatchList()
    local list = {}
    for _, name in pairs(self.db and self.db.watch or {}) do list[#list + 1] = name end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

local function Watched(name)
    return Gathering.db and name and Gathering.db.watch[name:lower()] ~= nil
end

---------------------------------------------------------------------
-- Events
---------------------------------------------------------------------
-- The loot line of the game as a pattern, with the item first and the number after it when the line has one.
local function PatternOf(format)
    if type(format) ~= "string" then return nil end
    local escaped = format:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    escaped = escaped:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. escaped .. "$"
end

local lootOne = PatternOf(_G.LOOT_ITEM_SELF)
local lootMany = PatternOf(_G.LOOT_ITEM_SELF_MULTIPLE)

local function ParseLoot(message)
    if lootMany then
        local link, count = message:match(lootMany)
        if link and tonumber(count) then return link, tonumber(count) end
    end
    if lootOne then
        local link = message:match(lootOne)
        if link then return link, 1 end
    end
    return nil
end

local function QualityOf(link)
    local quality = link:match("|cnIQ(%d):")
    if quality then return tonumber(quality) end
    local _, _, q = GetItemInfo(link)
    return q
end

local current -- { kind, node, at }

local function OnCast(spell, node)
    local kindID = KindOfSpell(spell)
    if not (kindID and Gathering:KindOn(kindID)) then return end
    if not (Readable(node) and type(node) == "string" and node ~= "") then node = nil end
    current = { kind = kindID, node = node, at = GetTime() }
    local kind = Gathering.kinds[kindID]
    if kind.onCast then pcall(kind.onCast, node) end
    Fire("cast", kindID, node)
end

local function OnLoot(message)
    if not (Readable(message) and type(message) == "string") then return end
    if not current then return end
    local kind = Gathering.kinds[current.kind]
    if GetTime() - current.at > kind.window then return end
    local link, count = ParseLoot(message)
    if not link then return end
    local name = link:match("%[(.-)%]")
    if not name then return end
    local quality = QualityOf(link)
    Gathering:Record(current.kind, name, count, quality, current.node)
    Fire("gathered", current.kind, name, count, quality, current.node, ZoneText())
    if Gathering.db.alerts and Watched(name) then
        Gathering:Notify(("Found %s%s"):format(name, count > 1 and (" x" .. count) or ""))
    end
end

-- A node of a watched name under the mouse: its tooltip's first line is its name.
local lastNode, lastNodeAt = nil, 0
local function OnTooltip()
    if not (Gathering.db and Gathering.db.alerts and Gathering.db.nodeAlerts) then return end
    local line = _G.GameTooltipTextLeft1
    local name = line and line:GetText()
    if not (Readable(name) and type(name) == "string" and name ~= "") then return end
    if not Watched(name) then return end
    local now = GetTime()
    if name == lastNode and now - lastNodeAt < 20 then return end
    lastNode, lastNodeAt = name, now
    Gathering:Notify(("%s is here"):format(name))
end

local function HookTooltip()
    if Gathering.hooked then return end
    Gathering.hooked = true
    local done = false
    if _G.TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and _G.Enum and Enum.TooltipDataType
        and Enum.TooltipDataType.Object then
        done = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Object, OnTooltip)
    end
    if not done and GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnShow", OnTooltip)
    end
end

local function StartEvents()
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "CHAT_MSG_LOOT" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event, ...)
        if not Gathering.db then return end
        local ok, err = pcall(function(...)
            if event == "UNIT_SPELLCAST_SENT" then
                local unit, target, _, spell = ...
                if unit == "player" then OnCast(spell, target) end
            elseif event == "CHAT_MSG_LOOT" then
                OnLoot((...))
            end
        end, ...)
        if not ok and not Gathering.failedOnce then
            Gathering.failedOnce = true
            print(ns.PREFIX .. ("a gathering check failed (%s): %s"):format(event, tostring(err)))
        end
    end)
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Gathering:Init(settings)
    for key, value in pairs(defaults) do
        if settings[key] == nil and value ~= nil then
            settings[key] = type(value) == "table" and {} or value
        end
    end
    self.db = settings
    return true
end

function Gathering:Enable()
    if self.active then return end
    self.active = true
    local ok, err = pcall(function()
        StartEvents()
        HookTooltip()
    end)
    if not ok then print(ns.PREFIX .. "Gathering failed to start: " .. tostring(err)) end
    if ns.Drawers and self.Window then
        local window = self.Window
        ns.Drawers:Register({
            id = "gathering", title = "Gathering", icon = "Interface\\Icons\\Trade_Herbalism", quadrant = "bottom-right",
            build = function() return window:GetFrame() end,
            dock = function(frame) window:Dock(frame) end,
        })
    end
end

-- The events cannot be taken back while playing.
function Gathering:Disable()
    if self.active then
        print(ns.PREFIX .. "Gathering: turned off. The counting stops after /reload.")
    end
end

---------------------------------------------------------------------
-- Commands: /ggg gather
---------------------------------------------------------------------
local function OnOff(word)
    if word == "on" then return true end
    if word == "off" then return false end
    return nil
end

ns:RegisterCommand("gather", function(rest)
    if not Gathering.db then
        print(ns.PREFIX .. "Gathering is not running.")
        return
    end
    local word, arg = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "" then
        Gathering.Window:Toggle()
    elseif word == "watch" then
        local sub, name = arg:match("^(%S*)%s*(.-)$")
        sub = sub:lower()
        if sub == "add" and name ~= "" then
            print(ns.PREFIX .. (Gathering:Watch(name) and ("watching for %s."):format(Tidy(name))
                or ("%s is already watched."):format(Tidy(name))))
        elseif sub == "remove" and name ~= "" then
            print(ns.PREFIX .. (Gathering:Unwatch(name) and ("stopped watching for %s."):format(Tidy(name))
                or ("%s is not watched."):format(name)))
        else
            local list = Gathering:WatchList()
            print(ns.PREFIX .. ("%d watched:"):format(#list))
            for _, name in ipairs(list) do print("  " .. name) end
            print("  /ggg gather watch add <name>   and   /ggg gather watch remove <name>")
        end
    elseif word == "kinds" or Gathering.kinds[word] then
        -- /ggg gather herbalism off, or /ggg gather kinds to list them
        if Gathering.kinds[word] and OnOff(arg) ~= nil then
            Gathering:SetKindOn(word, OnOff(arg))
            print(ns.PREFIX .. ("%s for this character: %s"):format(Gathering.kinds[word].title, arg))
        else
            for _, id in ipairs(Gathering.order) do
                print(("  %s (%s): %s"):format(id, Gathering.kinds[id].title, Gathering:KindOn(id) and "on" or "off"))
            end
            print("  /ggg gather herbalism|mining|skinning|fishing on|off   for this character")
        end
    elseif word == "alerts" and OnOff(arg) ~= nil then
        Gathering.db.alerts = OnOff(arg)
        print(ns.PREFIX .. "gathering alerts: " .. arg)
    elseif word == "nodes" and OnOff(arg) ~= nil then
        Gathering.db.nodeAlerts = OnOff(arg)
        print(ns.PREFIX .. "alerts for nodes under the mouse: " .. arg)
    elseif word == "sound" and OnOff(arg) ~= nil then
        Gathering.db.sound = OnOff(arg)
        print(ns.PREFIX .. "gathering sound: " .. arg)
    elseif word == "clear" then
        for _, id in ipairs(Gathering.order) do Gathering:ClearSession(id) end
        print(ns.PREFIX .. "the session counts are cleared. The all-time counts stay.")
    elseif word == "test" then
        Gathering:Notify("Found a sample herb")
    else
        print(ns.PREFIX .. "gathering commands:")
        print("  /ggg gather   open or close the window")
        print("  /ggg gather watch add|remove <name>   alert when an item or node of this name comes up (/ggg gather watch lists them)")
        print("  /ggg gather kinds   which kinds this character counts, and herbalism|mining|skinning|fishing on|off to change one")
        print("  /ggg gather alerts on|off   the alert bars")
        print("  /ggg gather nodes on|off   the alert for a watched node under the mouse")
        print("  /ggg gather sound on|off   the alert sound")
        print("  /ggg gather clear   clear this session's counts")
        print("  /ggg gather test   show a sample alert bar")
    end
end, "what you gather, and alerts for what you watch (/ggg gather help)")
