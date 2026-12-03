local addonName, ns = ...

-- Objectives: the quest objectives tracker as a tab of the left drawer. It lists the quests you are tracking with
-- their objectives, in the game's colours: the quest in gold, a finished one in green, each objective in white and a
-- finished objective in green. A button switches between the tracked quests and every quest in the log.
--
-- This is a copy of the game's tracker, not the game's own frame moved. The game's tracker holds protected quest item
-- buttons, so moving or reparenting it would risk taint and blocked actions in combat. This reads the same quest watch
-- list instead, and the game's own tracker is made invisible (like the game's chat windows, D-050) while this runs.
-- Left-click a quest to open it in the quest log, Shift-click to put its link in the chat box, right-click to stop
-- tracking it. Quest item buttons are only in the game's tracker, so with it hidden use the items from your bags, or turn
-- hiding off.
--
-- /ggg objectives               open or close the tab
-- /ggg objectives all|tracked   show every quest, or only the tracked ones
-- /ggg objectives default hide|show   the game's own tracker (show needs /reload)

local Objectives = {}
ns:RegisterModule("Objectives", Objectives)
ns.Objectives = Objectives
Objectives.active = false

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

---------------------------------------------------------------------
-- Party members on a quest
---------------------------------------------------------------------
-- The names of the party members who also have this quest, or nil when nobody does (or you are not in a group). The game
-- only knows what a member's quest log holds after that member's client has shared it, so a name can show up a moment
-- after the group forms. A raid is not checked, only a party of up to four others.
local function PartyOnQuest(id, logIndex)
    if not (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return nil end
    local names
    for member = 1, 4 do
        local unit = "party" .. member
        local okExists, exists = pcall(UnitExists, unit)
        if okExists and Readable(exists) and exists then
            local on = false
            if C_QuestLog.IsUnitOnQuest then
                local ok, result = pcall(C_QuestLog.IsUnitOnQuest, unit, id)
                on = ok and Readable(result) and result == true
            elseif _G.IsUnitOnQuest and logIndex then
                local ok, result = pcall(_G.IsUnitOnQuest, logIndex, unit)
                on = ok and Readable(result) and (result == true or result == 1)
            end
            if on then
                local okName, name = pcall(UnitName, unit)
                names = names or {}
                names[#names + 1] = (okName and Readable(name) and type(name) == "string" and name) or unit
            end
        end
    end
    return names
end

---------------------------------------------------------------------
-- Reading the quests
---------------------------------------------------------------------
-- Every quest to show as { id, title, level, complete, tracked, lines = { { text, done } } }.
function Objectives:Read()
    local quests = {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives) then
        return quests
    end
    local ids, info = {}, {}
    for index = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
        local entry = C_QuestLog.GetInfo(index)
        if entry and not entry.isHeader and entry.questID then
            ids[#ids + 1] = entry.questID
            info[entry.questID] = entry
        end
    end

    local watched, order = {}, {}
    if C_QuestLog.GetNumQuestWatches and C_QuestLog.GetQuestIDForQuestWatchIndex then
        for index = 1, (C_QuestLog.GetNumQuestWatches() or 0) do
            local id = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
            if id then watched[id] = true order[#order + 1] = id end
        end
    elseif C_QuestLog.GetQuestWatchType then
        for _, id in ipairs(ids) do
            if C_QuestLog.GetQuestWatchType(id) ~= nil then watched[id] = true order[#order + 1] = id end
        end
    else
        order, watched = ids, nil -- no way to tell, so every quest counts as tracked
    end

    local source = self.db.showAll and ids or order
    for _, id in ipairs(source) do
        local entry = info[id]
        local title = entry and entry.title
        if not Readable(title) or type(title) ~= "string" then
            title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) or ("Quest " .. tostring(id))
        end
        local complete = false
        if C_QuestLog.IsComplete then
            local ok, result = pcall(C_QuestLog.IsComplete, id)
            complete = ok and result == true
        end
        local lines = {}
        for _, objective in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
            local text = objective.text
            if Readable(text) and type(text) == "string" and text ~= "" then
                lines[#lines + 1] = { text = text, done = Readable(objective.finished) and objective.finished == true }
            end
        end
        -- The item the quest gives you to use (a quest item with a "use" in the tooltip), if it has one.
        local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
        local itemLink, itemIcon, itemCharges
        if index and GetQuestLogSpecialItemInfo then
            local ok, link, icon, charges, showWhenComplete = pcall(GetQuestLogSpecialItemInfo, index)
            if ok and Readable(link) and type(link) == "string" and (not complete or showWhenComplete) then
                itemLink, itemIcon, itemCharges = link, icon, charges
            end
        end
        quests[#quests + 1] = {
            party = PartyOnQuest(id, index),
            logIndex = index, itemLink = itemLink, itemIcon = itemIcon, itemCharges = itemCharges,
            id = id, title = title, level = entry and Readable(entry.level) and entry.level or nil,
            complete = complete, tracked = watched == nil or watched[id] == true, lines = lines,
        }
    end
    return quests
end

---------------------------------------------------------------------
-- The summary
---------------------------------------------------------------------
-- Numbers about the whole quest log, whatever the list below is showing: { count, max, tracked, complete, here,
-- zoneName, elsewhere, onMap }. here is the quests the log files under the zone you are in, onMap the quests the map
-- of this area has a marker for (nil when the game can't tell).
function Objectives:Summary()
    local summary = { count = 0, max = 25, tracked = 0, complete = 0, here = 0, elsewhere = 0 }
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return summary end
    local max = C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept()
    summary.max = (type(max) == "number" and max > 0 and max) or tonumber(_G.MAX_QUESTS) or 25

    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local names = {}
    for _, name in ipairs({ GetRealZoneText and GetRealZoneText(), GetZoneText and GetZoneText(),
        mapID and C_Map.GetMapInfo and (C_Map.GetMapInfo(mapID) or {}).name }) do
        if type(name) == "string" and name ~= "" then names[name:lower()] = true end
    end
    summary.zoneName = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil

    local inLog, header = {}, nil
    for index = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
        local entry = C_QuestLog.GetInfo(index)
        if entry then
            if entry.isHeader then
                header = Readable(entry.title) and type(entry.title) == "string" and entry.title or nil
            elseif entry.questID then
                summary.count = summary.count + 1
                inLog[entry.questID] = true
                if header and names[header:lower()] then
                    summary.here = summary.here + 1
                else
                    summary.elsewhere = summary.elsewhere + 1
                end
                if C_QuestLog.IsComplete then
                    local ok, result = pcall(C_QuestLog.IsComplete, entry.questID)
                    if ok and result == true then summary.complete = summary.complete + 1 end
                end
                if C_QuestLog.GetQuestWatchType and C_QuestLog.GetQuestWatchType(entry.questID) ~= nil then
                    summary.tracked = summary.tracked + 1
                end
            end
        end
    end
    if not C_QuestLog.GetQuestWatchType and C_QuestLog.GetNumQuestWatches then
        summary.tracked = C_QuestLog.GetNumQuestWatches() or 0
    end

    if mapID and C_QuestLog.GetQuestsOnMap then
        local ok, onMap = pcall(C_QuestLog.GetQuestsOnMap, mapID)
        if ok and type(onMap) == "table" then
            local seen, count = {}, 0
            for _, mapQuest in ipairs(onMap) do
                local id = type(mapQuest) == "table" and mapQuest.questID or mapQuest
                if inLog[id] and not seen[id] then seen[id] = true count = count + 1 end
            end
            summary.onMap = count
        end
    end
    return summary
end

---------------------------------------------------------------------
-- Quests ready to turn in
---------------------------------------------------------------------
local function MapName(mapID)
    local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    local name = info and info.name
    if Readable(name) and type(name) == "string" and name ~= "" then return name end
end

-- The complete quests as { id, title, zone, x, y, source }, where zone is the zone the turn-in is in. The game's quest
-- waypoint is asked first (it gives a map and a spot, and for a far away turn-in it may name the map of the next stop
-- on the way). If it has nothing, a quest with a marker on the map you are on is turned in here. Failing both, zone is
-- nil, and the zone the log files the quest under is given as `filed` instead.
function Objectives:TurnIns()
    local list = {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.IsComplete) then
        return list
    end
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local onMap = {}
    if mapID and C_QuestLog.GetQuestsOnMap then
        local ok, found = pcall(C_QuestLog.GetQuestsOnMap, mapID)
        if ok and type(found) == "table" then
            for _, mapQuest in ipairs(found) do
                local id = type(mapQuest) == "table" and mapQuest.questID or mapQuest
                if id then onMap[id] = mapQuest end
            end
        end
    end
    local header
    for index = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
        local entry = C_QuestLog.GetInfo(index)
        if entry then
            if entry.isHeader then
                header = Readable(entry.title) and type(entry.title) == "string" and entry.title or nil
            elseif entry.questID then
                local ok, complete = pcall(C_QuestLog.IsComplete, entry.questID)
                if ok and complete == true then
                    local title = entry.title
                    if not Readable(title) or type(title) ~= "string" then
                        title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(entry.questID) or ("Quest " .. entry.questID)
                    end
                    local item = { id = entry.questID, title = title, filed = header }
                    -- The experience the quest gives. Newer clients take the quest ID, older ones read the selected quest.
                    local okXP, xp = false, nil
                    if GetQuestLogRewardXP then okXP, xp = pcall(GetQuestLogRewardXP, entry.questID) end
                    if not (okXP and Readable(xp) and type(xp) == "number") and C_QuestLog.GetQuestLogRewardXP then
                        okXP, xp = pcall(C_QuestLog.GetQuestLogRewardXP, entry.questID)
                    end
                    if okXP and Readable(xp) and type(xp) == "number" and xp > 0 then item.xp = xp end
                    if C_QuestLog.GetNextWaypoint then
                        local okWay, way, x, y = pcall(C_QuestLog.GetNextWaypoint, entry.questID)
                        -- Some versions return a table, some a map and a position.
                        if okWay and type(way) == "table" then way, x, y = way.uiMapID or way.mapID, way.x, way.y end
                        if okWay and Readable(way) and type(way) == "number" then
                            item.zone, item.x, item.y, item.source = MapName(way), x, y, "waypoint"
                        end
                    end
                    if not item.zone and onMap[entry.questID] then
                        local marker = onMap[entry.questID]
                        item.zone = MapName(mapID)
                        if type(marker) == "table" then item.x, item.y = marker.x, marker.y end
                        item.source = "map"
                    end
                    list[#list + 1] = item
                end
            end
        end
    end
    return list
end

---------------------------------------------------------------------
-- Hiding the game's tracker
---------------------------------------------------------------------
-- The tracker holds protected buttons, so it is only hidden outside combat. In combat it is made see-through instead,
-- and a hook hides it for good once combat ends.
local hiding = false
local hooked = false

local function Tracker()
    return _G.ObjectiveTrackerFrame or _G.QuestWatchFrame or _G.WatchFrame
end

local function Suppress(frame)
    if not hiding then return end
    if InCombatLockdown() then
        frame:SetAlpha(0)
        ns:AfterCombat(function()
            if hiding and frame:IsShown() then frame:Hide() end
        end)
    elseif frame:IsShown() then
        frame:Hide()
    end
end

function Objectives:ApplyDefaultTracker()
    hiding = self.db.hideDefault ~= false
    if not hiding then return end
    local frame = Tracker()
    if not frame then return end
    if not hooked then
        hooked = true
        frame:HookScript("OnShow", Suppress)
        hooksecurefunc(frame, "SetAlpha", function(self, alpha)
            if hiding and alpha ~= 0 and InCombatLockdown() then self:SetAlpha(0) end
        end)
    end
    Suppress(frame)
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Objectives:Init(settings)
    if settings.hideDefault == nil then settings.hideDefault = true end
    if settings.showAll == nil then settings.showAll = false end
    self.db = settings
    return true
end

function Objectives:Enable()
    if self.active then return end
    self.active = true
    if ns.Layout and ns.Layout.active then
        pcall(function(L)
            L:Exempt("Objectives", "zone-quests", "opens on demand")
        end, ns.Layout)
    end
    local ok, err = pcall(function()
        local window = self.Window
        local events = CreateFrame("Frame")
        for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED",
            "QUEST_TURNED_IN", "UNIT_QUEST_LOG_CHANGED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "GROUP_ROSTER_UPDATE" }) do
            pcall(events.RegisterEvent, events, event) -- an event this client lacks is skipped
        end
        events:SetScript("OnEvent", function() window:Refresh() end)
        self.events = events

        if ns.Drawers and ns.Drawers.active then
            ns.Drawers:Register({
                id = "objectives", title = "Quest objectives", icon = "Interface\\Icons\\INV_Misc_Note_01", quadrant = "top-right",
                build = function() return window:Build() end,
            })
        else
            print(ns.PREFIX .. "Objectives needs the Drawers module, which is off, so the game's own tracker stays.")
            return
        end
        self:ApplyDefaultTracker()
        C_Timer.After(3, function() pcall(Objectives.ApplyDefaultTracker, Objectives) end)
    end)
    if not ok then print(ns.PREFIX .. "Objectives failed to start: " .. tostring(err)) end
end

function Objectives:Disable()
    if self.active then print(ns.PREFIX .. "Objectives: turned off. The tab goes away after /reload.") end
end

---------------------------------------------------------------------
-- Commands: /ggg objectives
---------------------------------------------------------------------
ns:RegisterCommand("objectives", function(rest)
    if not (Objectives.db and Objectives.active) then
        print(ns.PREFIX .. "Objectives is not running.")
        return
    end
    local word, arg = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
    if word == "" then
        if ns.Drawers and ns.Drawers:Has("objectives") then ns.Drawers:ToggleTab("objectives") end
    elseif word == "all" or word == "tracked" then
        Objectives.db.showAll = word == "all"
        Objectives.Window:Refresh()
        print(ns.PREFIX .. "objectives shows " .. (word == "all" and "every quest in the log." or "the tracked quests."))
    elseif word == "zone" then
        Objectives.ZoneQuests:Toggle()
    elseif word == "party" then
        -- What the game itself says about each party member and each quest in your log, for finding out why no
        -- "Party:" label shows. Both ways of asking are tried and the raw answers are printed.
        local p = ns.PREFIX
        print(p .. ("objectives party: in group %s, in raid %s, C_QuestLog.IsUnitOnQuest %s, IsUnitOnQuest %s"):format(
            tostring(IsInGroup and IsInGroup()), tostring(IsInRaid and IsInRaid()),
            tostring(C_QuestLog and C_QuestLog.IsUnitOnQuest ~= nil), tostring(_G.IsUnitOnQuest ~= nil)))
        local quests = {}
        for index = 1, (C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0) do
            local info = C_QuestLog.GetInfo(index)
            if info and not info.isHeader and info.questID then quests[#quests + 1] = { id = info.questID, index = index, title = info.title } end
        end
        print(p .. #quests .. " quests in your log.")
        for member = 1, 4 do
            local unit = "party" .. member
            if UnitExists(unit) then
                local name = UnitName(unit)
                local newTrue, oldTrue, newErr = 0, 0, nil
                local shared = {}
                for _, quest in ipairs(quests) do
                    if C_QuestLog.IsUnitOnQuest then
                        local ok, result = pcall(C_QuestLog.IsUnitOnQuest, unit, quest.id)
                        if not ok then newErr = newErr or tostring(result) elseif result == true then newTrue = newTrue + 1; shared[#shared + 1] = quest.title end
                    end
                    if _G.IsUnitOnQuest then
                        local ok, result = pcall(_G.IsUnitOnQuest, quest.index, unit)
                        if ok and (result == true or result == 1) then oldTrue = oldTrue + 1 end
                    end
                end
                print(("  %s (%s): connected %s, in range %s, shared by C_QuestLog %d, by IsUnitOnQuest %d%s"):format(
                    Readable(name) and tostring(name) or unit, unit, (function() local v = UnitIsConnected(unit); return Readable(v) and tostring(v) or "?" end)(), (function() local v = UnitInRange(unit); return Readable(v) and tostring(v) or "?" end)(), newTrue, oldTrue,
                    newErr and (", error: " .. newErr) or ""))
                if #shared > 0 then print("    " .. table.concat(shared, ", ")) end
            end
        end
        print(p .. "If both counts are 0 for a member you do share a quest with, the game is not sharing that member's log with this client.")
    elseif word == "default" and (arg == "show" or arg == "hide") then
        Objectives.db.hideDefault = arg == "hide"
        Objectives:ApplyDefaultTracker()
        print(ns.PREFIX .. (arg == "hide" and "the game's quest tracker is hidden." or "the game's quest tracker comes back after /reload."))
    else
        print(ns.PREFIX .. "objectives commands:")
        print("  /ggg objectives   open or close the tab")
        print("  /ggg objectives all|tracked   every quest, or only the tracked ones")
        print("  /ggg objectives zone   the quests Questie lists for this zone")
        print("  /ggg objectives party   what the game says about party members on your quests")
        print("  /ggg objectives default hide|show   the game's own tracker (show needs /reload)")
    end
end, "the quest objectives tab (/ggg objectives help)")
