local addonName, ns = ...
local Track = ns.Track

-- Finds the tracked names, the way the FriendOrFoe module finds foes:
--
--   sighted  the nameplate of a tracked monster or player appears, you mouse over it, or you target it
--   heard    a tracked monster speaks nearby (/say or /yell of an NPC)
--
-- What the game allows: the combat log is protected on this client, so nothing here depends on it. Names and other
-- details can be hidden "secret" values in combat, so every read is checked and a hidden one is skipped. After combat
-- everything in view is looked at again, because a unit that appeared hidden never fires a second event. A dead
-- monster is ignored, so a tracked corpse does not alert.

local Scanner = {}
Track.Scanner = Scanner

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function ZoneText()
    local zone = GetZoneText and GetZoneText() or nil
    local sub = GetSubZoneText and GetSubZoneText() or nil
    if zone and zone ~= "" and sub and sub ~= "" and sub ~= zone then return sub .. ", " .. zone end
    if zone and zone ~= "" then return zone end
    return nil
end

-- Raises the alert for a found name, and remembers when and where it was seen.
local function Found(key, entry, how, info)
    info = info or {}
    info.previousSeen = entry.lastSeen
    info.previousZone = entry.lastZone
    local result = Track.Bars:Raise(key, entry, how, info)
    -- Only a new sighting counts (not the same bar refreshed, or one still quiet after being dismissed).
    entry.lastSeen = time()
    entry.lastZone = ZoneText() or entry.lastZone
    if result == "shown" or result == "queued" then entry.seen = (entry.seen or 0) + 1 end
    Track:Changed()
end

---------------------------------------------------------------------
-- Sightings
---------------------------------------------------------------------
local function InspectUnit(unit)
    if not unit then return end
    local okExists, exists = pcall(UnitExists, unit)
    if not (okExists and Readable(exists) and exists) then return end
    local okName, name, realm = pcall(UnitName, unit)
    if not (okName and Readable(name) and type(name) == "string" and name ~= "") then return end

    local okPlayer, isPlayer = pcall(UnitIsPlayer, unit)
    isPlayer = okPlayer and Readable(isPlayer) and isPlayer
    if isPlayer then
        local okSelf, isSelf = pcall(UnitIsUnit, unit, "player")
        if okSelf and Readable(isSelf) and isSelf then return end
    else
        local okDead, dead = pcall(UnitIsDead, unit)
        if okDead and Readable(dead) and dead then return end
    end

    if not Readable(realm) then realm = nil end
    local key, entry = Track:Find(name, realm)
    if not key then return end

    -- Common monsters: an ordinary creature of the "normal" kind (not a rare, an elite or a boss), on the list because a
    -- quest, the zone or a pet skill put it there. A name you typed or added from your target still alerts.
    if Track.db.skipCommon and not isPlayer and entry.source then
        local okKind, kind = pcall(UnitClassification, unit)
        if okKind and Readable(kind) and kind == "normal" then return end
    end

    local info = {}
    -- The name the targeting macro uses: a player on another realm needs the realm too.
    if isPlayer and realm and realm ~= "" and Track.NormalizeRealm(realm) ~= Track.NormalizeRealm(nil) then
        info.targetName = name .. "-" .. Track.NormalizeRealm(realm)
    else
        info.targetName = name
    end
    local okLevel, level = pcall(UnitLevel, unit)
    if okLevel and Readable(level) and type(level) == "number" then info.level = level < 0 and "??" or level end
    local okClass, class = pcall(UnitClass, unit)
    if okClass and Readable(class) and type(class) == "string" then
        info.class = class
    else
        local okType, creatureType = pcall(UnitCreatureType, unit)
        if okType and Readable(creatureType) and type(creatureType) == "string" then info.class = creatureType end
    end
    Found(key, entry, "sighted", info)
end

-- Looks at everything in view: the target, the mouseover and every nameplate.
function Scanner:ScanVisible()
    InspectUnit("target")
    InspectUnit("mouseover")
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            local unit = plate.namePlateUnitToken
            if unit then InspectUnit(unit) end
        end
    end
end

-- A monster speaking nearby: the second argument of its chat event is its name.
local function OnMonsterChat(name)
    if not (Readable(name) and type(name) == "string" and name ~= "") then return end
    local key, entry = Track:Find(name, nil)
    if key then Found(key, entry, "heard", { targetName = name }) end
end

---------------------------------------------------------------------
-- Events
---------------------------------------------------------------------
function Scanner:Start()
    if self.started then return end
    self.started = true
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED",
        "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL" }) do
        pcall(events.RegisterEvent, events, event) -- an event this client lacks is skipped
    end
    events:SetScript("OnEvent", function(_, event, ...)
        if not Track.db then return end
        local ok, err = pcall(function(...)
            if event == "NAME_PLATE_UNIT_ADDED" then
                InspectUnit((...))
            elseif event == "UPDATE_MOUSEOVER_UNIT" then
                InspectUnit("mouseover")
            elseif event == "PLAYER_TARGET_CHANGED" then
                InspectUnit("target")
            elseif event == "CHAT_MSG_MONSTER_SAY" or event == "CHAT_MSG_MONSTER_YELL" then
                OnMonsterChat((select(2, ...)))
            elseif event == "PLAYER_REGEN_ENABLED" then
                Track.Bars:FlushPending()
                Scanner:ScanVisible()
            elseif event == "PLAYER_ENTERING_WORLD" then
                C_Timer.After(3, function() Scanner:ScanVisible() end)
            end
        end, ...)
        if not ok and not Scanner.failedOnce then
            Scanner.failedOnce = true
            print(ns.PREFIX .. ("a track check failed (%s): %s"):format(event, tostring(err)))
        end
    end)
    self:ScanVisible()
end
