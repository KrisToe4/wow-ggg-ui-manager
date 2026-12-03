local addonName, ns = ...
local Zoning = ns.Zoning

-- The actions that Zoning runs on a zone change. Each one is registered with Zoning:RegisterAction (see Zoning.lua).

---------------------------------------------------------------------
-- trackRares: the rare beasts of the zone go on the Track list
---------------------------------------------------------------------
-- The rare pets that the Pets database lists for the zone are added to the Track list, marked as coming from the zone.
-- The ones added for an earlier zone are taken off. A name that is already on the list because you typed it or a
-- quest asked for it is left alone and is never taken off by this.

local function Tracked(entry)
    return entry and entry.source == "zone"
end

local function RemoveZoneEntries(keep)
    local Track = ns.Track
    local names = {}
    for key, entry in pairs(Track.db.targets) do
        if Tracked(entry) and not (keep and keep[key]) then names[#names + 1] = entry.name end
    end
    for _, name in ipairs(names) do Track:Remove(name) end
    return #names
end

Zoning:RegisterAction({
    id = "trackRares",
    label = "Track the rare beasts of the zone",
    description = "When you enter a zone, the rare beasts that live there (from the Hunter pets database) are added to the Track list, and the ones added for the zone you left are taken off. Names you typed yourself or took from quests are never touched.",
    default = true,
    available = function()
        if not (ns.Pets and ns.Pets.active) then return false, "needs the Pets module" end
        if not (ns.Track and ns.Track.db and ns.Track.active) then return false, "needs the Track module" end
        return true
    end,
    run = function(context)
        local Track = ns.Track
        local wanted = {}
        for _, name in ipairs(ns.Pets:RareNamesIn(context.zone)) do wanted[name:lower()] = name end

        local removed = RemoveZoneEntries(wanted)
        local added = 0
        for key, name in pairs(wanted) do
            local entry = Track.db.targets[key]
            if not entry then
                Track:Add(name)
                entry = Track.db.targets[key]
                if entry then
                    entry.source = "zone"
                    added = added + 1
                end
            end
            if Tracked(entry) then entry.zone = context.zone end
        end
        if added > 0 or removed > 0 then
            Track:Changed()
            print(ns.PREFIX .. ("zoning: %s, %d rare beasts added to the Track list%s."):format(context.zone, added,
                removed > 0 and (", " .. removed .. " from before taken off") or ""))
        end
    end,
    undo = function()
        if ns.Track and ns.Track.db then
            local removed = RemoveZoneEntries(nil)
            if removed > 0 then
                ns.Track:Changed()
                print(ns.PREFIX .. ("zoning: %d rare beasts taken off the Track list."):format(removed))
            end
        end
    end,
})

---------------------------------------------------------------------
-- trackPetSkills: beasts of the zone that know a pet ability you have not learned
---------------------------------------------------------------------
-- A hunter learns a pet ability by taming a beast that knows it. This puts the tameable beasts of the zone that know an
-- ability you lack (or a higher rank of one you have) on the Track list, a couple for each missing ability, and takes
-- off the ones added for the zone you left. What you know is read by the Pets module (Pets/Skills.lua). Names you typed
-- yourself, or took from quests or the rare beasts, are never touched.
local function SkillEntry(entry)
    return entry and entry.source == "petskill"
end

local function RemoveSkillEntries(keep)
    local Track = ns.Track
    local names = {}
    for key, entry in pairs(Track.db.targets) do
        if SkillEntry(entry) and not (keep and keep[key]) then names[#names + 1] = entry.name end
    end
    for _, name in ipairs(names) do Track:Remove(name) end
    return #names
end

Zoning:RegisterAction({
    id = "trackPetSkills",
    label = "Track beasts with pet skills you do not know (hunters)",
    description = "When you enter a zone, the beasts there that you can tame and that know a pet ability you have not learned (or a higher rank of one you have) are added to the Track list, two for each missing ability, and the ones added for the zone you left are taken off. It needs your pet skills to have been read once: open Beast Training, or call your pet. Names you typed yourself, took from quests or from the rare beasts are never touched.",
    default = false,
    available = function()
        if select(2, UnitClass("player")) ~= "HUNTER" then return false, "only for hunters" end
        if not (ns.Pets and ns.Pets.active and ns.Pets.SkillBeastsIn) then return false, "needs the Pets module" end
        if not (ns.Track and ns.Track.db and ns.Track.active) then return false, "needs the Track module" end
        return true
    end,
    run = function(context)
        local Track = ns.Track
        ns.Pets:ScanSkills()
        local picks, why = ns.Pets:SkillBeastsIn(context.zone, UnitLevel("player"))
        if not picks then
            print(ns.PREFIX .. "zoning: pet skills: " .. tostring(why))
            return
        end
        local wanted = {}
        for _, pick in ipairs(picks) do wanted[pick.name:lower()] = pick end
        local removed = RemoveSkillEntries(wanted)
        local added = 0
        for key, pick in pairs(wanted) do
            local entry = Track.db.targets[key]
            if not entry then
                Track:Add(pick.name)
                entry = Track.db.targets[key]
                if entry then
                    entry.source = "petskill"
                    added = added + 1
                end
            end
            if SkillEntry(entry) then
                entry.zone, entry.skills = context.zone, table.concat(pick.skills, ", ")
            end
        end
        if added > 0 or removed > 0 then
            Track:Changed()
            print(ns.PREFIX .. ("zoning: %s, %d beasts with new pet skills added to the Track list%s."):format(context.zone, added,
                removed > 0 and (", " .. removed .. " from before taken off") or ""))
        end
    end,
    undo = function()
        if ns.Track and ns.Track.db then
            local removed = RemoveSkillEntries(nil)
            if removed > 0 then
                ns.Track:Changed()
                print(ns.PREFIX .. ("zoning: %d beasts with pet skills taken off the Track list."):format(removed))
            end
        end
    end,
})

---------------------------------------------------------------------
-- trackQuests: the quests of the zone are tracked, the ones of other zones are not
---------------------------------------------------------------------
-- On a zone change every quest in the log is looked at. A quest belongs to the zone when the quest log files it under the
-- zone's name, or when the game says it has something to do on the zone's map (a monster to kill, an item to find, a place
-- to go, or the person to hand it in to). Those quests are put on the game's quest tracker and every other quest is taken
-- off it. This is the same tracker the Objectives window shows. Quests are only tracked or untracked, never abandoned.

local function Plain(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- The quest log as { id, title, header } for every quest, header being the zone or group the log files it under.
local function ReadQuestLog()
    local quests, header = {}, ""
    for index = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
        local info = C_QuestLog.GetInfo(index)
        if info then
            if info.isHeader then
                header = Plain(info.title) and type(info.title) == "string" and info.title or ""
            elseif info.questID then
                quests[#quests + 1] = { id = info.questID, title = info.title, header = header }
            end
        end
    end
    return quests
end

-- The quest IDs that the game's quest tracker is showing.
local function WatchedSet(quests)
    local watched = {}
    if C_QuestLog.GetNumQuestWatches and C_QuestLog.GetQuestIDForQuestWatchIndex then
        for index = 1, (C_QuestLog.GetNumQuestWatches() or 0) do
            local id = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
            if id then watched[id] = true end
        end
    elseif C_QuestLog.GetQuestWatchType then
        for _, quest in ipairs(quests) do
            if C_QuestLog.GetQuestWatchType(quest.id) ~= nil then watched[quest.id] = true end
        end
    end
    return watched
end

-- The quest IDs with something to do on the map the player is on.
local function QuestsOnMap()
    local onMap = {}
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if mapID and C_QuestLog.GetQuestsOnMap then
        local ok, list = pcall(C_QuestLog.GetQuestsOnMap, mapID)
        if ok and type(list) == "table" then
            for _, poi in ipairs(list) do
                if poi.questID then onMap[poi.questID] = true end
            end
        end
    end
    return onMap
end

-- Puts one quest on the tracker or takes it off. The newer call takes the quest ID. If this client only has the older
-- one, that takes the quest's place in the log. Returns false when the game refused.
local function SetWatch(id, on)
    if C_QuestLog.AddQuestWatch and C_QuestLog.RemoveQuestWatch then
        local ok, result = pcall(on and C_QuestLog.AddQuestWatch or C_QuestLog.RemoveQuestWatch, id)
        return ok and result ~= false
    end
    local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
    local old = on and _G.AddQuestWatch or _G.RemoveQuestWatch
    if index and old then return (pcall(old, index)) end
    return false
end

-- Does the work. Returns how many quests were put on and taken off the tracker, or nil when the quest log was still
-- empty (it is for a moment after logging in).
local function SyncQuestTracking(zone, report)
    local quests = ReadQuestLog()
    if #quests == 0 then return nil end
    local watched = WatchedSet(quests)
    local onMap = QuestsOnMap()
    local zoneKey = zone:lower()
    local drop, add, listed = {}, {}, {}
    for _, quest in ipairs(quests) do
        local here = onMap[quest.id] or (quest.header ~= "" and quest.header:lower() == zoneKey)
        local title = Plain(quest.title) and type(quest.title) == "string" and quest.title or ("quest " .. quest.id)
        if here and not watched[quest.id] then
            add[#add + 1] = quest.id
            listed[#listed + 1] = "  + " .. title
        elseif not here and watched[quest.id] then
            drop[#drop + 1] = quest.id
            listed[#listed + 1] = "  - " .. title
        end
    end
    -- Quests come off first, so the tracker has room for the new ones.
    local failed = 0
    for _, id in ipairs(drop) do
        if not SetWatch(id, false) then failed = failed + 1 end
    end
    for _, id in ipairs(add) do
        if not SetWatch(id, true) then failed = failed + 1 end
    end
    if failed > 0 then print(ns.PREFIX .. ("zoning: the game would not change the tracking of %d quests."):format(failed)) end

    -- The monsters the quests of this zone want go on the Track list too, however many of them are needed. The Track
    -- module keeps the list up to date from here on: a name comes off when its quest is done or is no longer of this zone.
    local Quests = ns.Track and ns.Track.active and ns.Track.db and ns.Track.db.autoQuests ~= false and ns.Track.Quests
    if Quests then
        local include = {}
        for _, quest in ipairs(quests) do
            if onMap[quest.id] or (quest.header ~= "" and quest.header:lower() == zoneKey) then include[quest.id] = true end
        end
        Quests.include = include
        local okSync, addedMobs = pcall(Quests.Sync, Quests, false)
        -- Say what the Track list took from the quests, so it is not silent when nothing comes of it.
        if okSync then
            local last = Quests.last or {}
            local count = 0
            for _ in pairs(include) do count = count + 1 end
            print(ns.PREFIX .. ("zoning: %d quests of %s, %d quest monsters wanted, %d added to the Track list."):format(
                count, zone, last.wanted or 0, addedMobs or 0))
        else
            print(ns.PREFIX .. "zoning: the Track list could not be updated from the quests: " .. tostring(addedMobs))
        end
    end
    if report then
        for _, line in ipairs(listed) do print(line) end
    end
    return #add, #drop
end

local questTries = 0
local function RunQuestTracking(zone)
    questTries = questTries + 1
    local ok, added, dropped = pcall(SyncQuestTracking, zone, false)
    if not ok then
        print(ns.PREFIX .. "zoning: the quests could not be sorted: " .. tostring(added))
        return
    end
    if added == nil then
        -- The quest log is empty for a moment after logging in. Try again a few times.
        if questTries < 8 then C_Timer.After(3, function() RunQuestTracking(zone) end) end
        return
    end
    if added > 0 or dropped > 0 then
        print(ns.PREFIX .. ("zoning: %s, %d quests tracked, %d taken off the tracker."):format(zone, added, dropped))
    end
end

Zoning:RegisterAction({
    id = "trackQuests",
    label = "Track the quests of the zone",
    description = "When you enter a zone, the quests that belong to it (filed under the zone in your quest log, or with a monster, item or place on the zone's map) are put on the quest tracker, and the quests of other zones are taken off it. Nothing is abandoned.",
    default = true,
    available = function()
        if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.AddQuestWatch
            and C_QuestLog.RemoveQuestWatch) then
            return false, "this client has no quest tracker functions"
        end
        return true
    end,
    run = function(context)
        questTries = 0
        -- A moment after the zone changes, so the game has the new map and the quest log ready.
        -- At login the quest log and the map take longer to fill in, so it waits longer then.
        C_Timer.After(context.reason == "login" and 6 or 2, function() RunQuestTracking(context.zone) end)
    end,
})

-- /ggg zoning quests: shows what the quest action sees and what it would do, without changing anything.
function Zoning:QuestReport()
    print(ns.PREFIX .. "zoning quests report")
    print(("  zone: %s"):format(tostring(self.zone)))
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    print(("  map: %s, quests on the map: %s"):format(tostring(mapID), tostring((function()
        local count = 0
        for _ in pairs(QuestsOnMap()) do count = count + 1 end
        return count
    end)())))
    print(("  functions: GetQuestsOnMap %s, AddQuestWatch %s, GetNumQuestWatches %s"):format(
        tostring(C_QuestLog.GetQuestsOnMap ~= nil), tostring(C_QuestLog.AddQuestWatch ~= nil),
        tostring(C_QuestLog.GetNumQuestWatches ~= nil)))
    local ok, quests = pcall(ReadQuestLog)
    if not ok then print("  could not read the quest log: " .. tostring(quests)) return end
    local watched, onMap, zoneKey = WatchedSet(quests), QuestsOnMap(), (self.zone or ""):lower()
    print(("  %d quests in the log, %d on the tracker"):format(#quests, (function()
        local n = 0
        for _ in pairs(watched) do n = n + 1 end
        return n
    end)()))
    for _, quest in ipairs(quests) do
        local byHeader = quest.header ~= "" and quest.header:lower() == zoneKey
        local here = onMap[quest.id] or byHeader
        print(("  %s [%s]: on map %s, header match %s, tracked %s -> %s"):format(
            Plain(quest.title) and tostring(quest.title) or "?", quest.header, tostring(onMap[quest.id] == true),
            tostring(byHeader), tostring(watched[quest.id] == true),
            (here and "track") or "untrack"))
    end
    if ns.Track and ns.Track.Quests and ns.Track.db then ns.Track.Quests:Report() end
end
