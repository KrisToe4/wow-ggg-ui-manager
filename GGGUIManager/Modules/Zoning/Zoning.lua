local addonName, ns = ...

-- Zoning: a set of actions that run when you move into a new zone. Each action is a named piece of code that is
-- registered here (Actions.lua has the first one), and each can be switched on or off in the settings window. When the
-- zone changes, every action that is on runs once with the new zone, the zone before it and the reason.
--
-- An action is registered with Zoning:RegisterAction{ id, label, description, default, available, run, undo }:
--   id           a short name, used in commands and in the saved settings
--   label        what the settings window shows next to the box
--   description  a tooltip for the box
--   default      true when the action starts on (it does unless this is false)
--   available    optional, returns false and a reason when something the action needs is not running
--   run(context) does the work. context = { zone, subzone, previous, reason } where reason is "login" or "zone"
--                or "manual"
--   undo(context) optional, called when the player switches the action off, to take back what it did
--
-- /ggg zoning               the current zone and which actions are on
-- /ggg zoning run           run the actions for this zone now
-- /ggg zoning on|off <id>   switch an action

local Zoning = {}
ns:RegisterModule("Zoning", Zoning)
ns.Zoning = Zoning
Zoning.active = false

local actions, byId = {}, {}

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

---------------------------------------------------------------------
-- The actions
---------------------------------------------------------------------
function Zoning:RegisterAction(def)
    if type(def) ~= "table" or type(def.id) ~= "string" or type(def.run) ~= "function" then
        error("Zoning:RegisterAction needs a table with an id and a run function")
    end
    if byId[def.id] then return end
    actions[#actions + 1] = def
    byId[def.id] = def
end

function Zoning:Actions()
    return actions
end

function Zoning:IsEnabled(id)
    local action = byId[id]
    if not action then return false end
    local saved = self.db and self.db.actions[id]
    if saved == nil then return action.default ~= false end
    return saved
end

-- True when the action can work now, or false and the reason.
function Zoning:IsAvailable(id)
    local action = byId[id]
    if not action then return false, "no such action" end
    if action.available then
        local ok, result, reason = pcall(action.available)
        if not ok then return false, tostring(result) end
        if not result then return false, reason or "not available" end
    end
    return true
end

local function Context(reason)
    return { zone = Zoning.zone or "", subzone = Zoning.subzone or "", previous = Zoning.previous, reason = reason }
end

local function RunOne(action, context)
    if not Zoning:IsAvailable(action.id) then return end
    local ok, err = pcall(action.run, context)
    if not ok then print(ns.PREFIX .. ("zoning action %s failed: %s"):format(action.id, tostring(err))) end
end

function Zoning:SetEnabled(id, value)
    local action = byId[id]
    if not action then return false end
    self.db.actions[id] = value and true or false
    if value then
        if self.zone then RunOne(action, Context("manual")) end
    elseif action.undo then
        local ok, err = pcall(action.undo, Context("manual"))
        if not ok then print(ns.PREFIX .. ("zoning action %s could not be undone: %s"):format(id, tostring(err))) end
    end
    return true
end

---------------------------------------------------------------------
-- Noticing a new zone
---------------------------------------------------------------------
local function ReadZone()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    if not (Readable(zone) and type(zone) == "string") or zone == "" then
        zone = GetZoneText and GetZoneText() or ""
    end
    if not (Readable(zone) and type(zone) == "string") then zone = "" end
    local sub = GetSubZoneText and GetSubZoneText() or ""
    if not (Readable(sub) and type(sub) == "string") then sub = "" end
    return zone, sub
end

-- Reads the zone and runs the actions if it is a new one. The game takes a moment to know the zone's name after a
-- loading screen, so an empty name is tried again a little later.
function Zoning:Check(reason, tries)
    local zone, sub = ReadZone()
    if zone == "" then
        if (tries or 0) < 5 then
            C_Timer.After(1.5, function() Zoning:Check(reason, (tries or 0) + 1) end)
        end
        return
    end
    local changed = zone ~= self.zone
    if changed then self.previous = self.zone end
    self.zone, self.subzone = zone, sub
    if not changed and reason ~= "manual" then return end
    local context = Context(self.ran and reason or "login")
    self.ran = true
    for _, action in ipairs(actions) do
        if self:IsEnabled(action.id) then RunOne(action, context) end
    end
end

local pending = false
local function Schedule(reason)
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        Zoning:Check(reason)
    end)
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Zoning:Init(settings)
    if type(settings.actions) ~= "table" then settings.actions = {} end
    self.db = settings
    return true
end

function Zoning:Enable()
    if self.active then return end
    self.active = true
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:SetScript("OnEvent", function(_, event) Schedule(event == "PLAYER_ENTERING_WORLD" and "login" or "zone") end)
    self.events = events
    Schedule("login")
end

function Zoning:Disable()
    if self.active then print(ns.PREFIX .. "Zoning: turned off. The actions stop running after /reload.") end
end

---------------------------------------------------------------------
-- Commands: /ggg zoning
---------------------------------------------------------------------
ns:RegisterCommand("zoning", function(rest)
    if not (Zoning.db and Zoning.active) then
        print(ns.PREFIX .. "Zoning is not running.")
        return
    end
    local word, id = (rest or ""):match("^%s*(%S*)%s*(%S*)")
    word = word:lower()
    if word == "run" then
        Zoning:Check("manual")
    elseif word == "quests" then
        if Zoning.QuestReport then Zoning:QuestReport() end
    elseif (word == "on" or word == "off") and byId[id] then
        Zoning:SetEnabled(id, word == "on")
        print(ns.PREFIX .. ("zoning action %s: %s"):format(id, word))
    else
        print(ns.PREFIX .. ("zone: %s%s"):format(Zoning.zone or "not known yet",
            (Zoning.subzone and Zoning.subzone ~= "") and (" (" .. Zoning.subzone .. ")") or ""))
        for _, action in ipairs(actions) do
            local usable, reason = Zoning:IsAvailable(action.id)
            print(("  %s: %s%s"):format(action.id, Zoning:IsEnabled(action.id) and "on" or "off",
                usable and "" or (", not working: " .. tostring(reason))))
        end
        print("  /ggg zoning run   run the actions for this zone now")
        print("  /ggg zoning on|off <action>")
    end
end, "actions that run when you change zone (/ggg zoning help)")
