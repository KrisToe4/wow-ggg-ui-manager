local addonName, ns = ...
local Objectives = ns.Objectives

-- The zone quests dialog: every quest Questie knows in the zone you are in, grouped by where you stand with it: ready to
-- turn in, in progress, available, completed, and the ones you can't take yet. It reads Questie's own database and its
-- own idea of what is doable (the same lists as Questie's journey window), so it needs Questie. Without Questie the
-- dialog says so. Opened with the Zone quests button on the Objectives tab, or /ggg objectives zone.

local ZoneQuests = {}
Objectives.ZoneQuests = ZoneQuests

local ROW = 20
local STATES = {
    { id = "ready", label = "Ready to turn in", r = 0.33, g = 1, b = 0.33 },
    { id = "progress", label = "In progress", r = 1, g = 0.82, b = 0 },
    { id = "available", label = "Available", r = 1, g = 1, b = 1 },
    { id = "done", label = "Completed", r = 0.6, g = 0.6, b = 0.6 },
    { id = "locked", label = "Not available yet", r = 0.9, g = 0.45, b = 0.3 },
}
local COLLAPSED_BY_DEFAULT = { done = true, locked = true }

local frame, scrollBox, titleText, noteText
local queued = false

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

---------------------------------------------------------------------
-- Reading Questie
---------------------------------------------------------------------
local function Import(name)
    local loader = _G.QuestieLoader
    if not (loader and loader.ImportModule) then return nil end
    local ok, module = pcall(loader.ImportModule, loader, name)
    return ok and module or nil
end

-- Returns { zoneId, zoneName, groups = { [state] = { { id, name, level, repeatable } } } }, or nil and a reason.
local function Collect()
    if not _G.Questie then return nil, "Questie is not loaded." end
    local Journey, DB = Import("QuestieJourney"), Import("QuestieDB")
    local Player, ZoneDB = Import("QuestiePlayer"), Import("ZoneDB")
    local Active, Corrections = Import("ActiveQuests"), Import("QuestieCorrections")
    local Blacklist, Event = Import("QuestieQuestBlacklist"), Import("QuestieEvent")
    if not (Journey and DB and Player and ZoneDB and Active and Corrections and Blacklist) then
        return nil, "Questie is loaded, but its quest modules were not found. This needs a newer or different Questie."
    end
    if not Journey.zoneMap then
        return nil, "Questie is still building its quest list. Try again in a moment."
    end

    local okZone, zoneId = pcall(Player.GetCurrentZoneId, Player)
    if not okZone or not zoneId then return nil, "Questie could not tell which zone you are in." end
    -- Some areas count as a bigger zone for Questie.
    local override = ZoneDB.private and ZoneDB.private.subZoneToParentZoneOverride
    if type(override) == "string" and loadstring then
        local okOverride, table_ = pcall(function() return loadstring(override)() end)
        if okOverride and type(table_) == "table" and table_[zoneId] then zoneId = table_[zoneId] end
    end
    local zoneName = (C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(zoneId)) or GetRealZoneText() or ("zone " .. zoneId)

    local quests = Journey.zoneMap[zoneId]
    if not quests then return { zoneId = zoneId, zoneName = zoneName, groups = {} } end

    local states = DB.DoableStates
    local hidden = Corrections.hiddenQuests or {}
    local groups = {}
    for _, state in ipairs(STATES) do groups[state.id] = {} end

    for questId in pairs(quests) do
        local shown = ((not hidden[questId]) or hidden[questId] == Blacklist.HIDE_ON_MAP)
            or (Event and Event.IsEventQuest and Event.IsEventQuest(questId))
        if shown and DB.QuestPointers and DB.QuestPointers[questId] then
            local state
            if Active.Get(questId) then
                state = DB.IsComplete(questId) == 1 and "ready" or "progress"
            else
                local _, _, reason = DB.IsDoableVerbose(questId, false, true, false)
                if reason == states.COMPLETED then
                    state = "done"
                elseif reason == states.AVAILABLE or reason == states.PARENT_ACTIVE then
                    state = "available"
                elseif reason == states.WRONG_RACE or reason == states.WRONG_CLASS or reason == states.BLACKLISTED
                    or reason == nil then
                    state = nil -- Questie does not list these either
                else
                    state = "locked"
                end
            end
            if state then
                local name = DB.QueryQuestSingle(questId, "name")
                local level = DB.QueryQuestSingle(questId, "questLevel")
                local list = groups[state]
                list[#list + 1] = {
                    id = questId, state = state, name = Readable(name) and name or ("Quest " .. questId),
                    level = type(level) == "number" and level or 0,
                    repeatable = DB.IsRepeatable and DB.IsRepeatable(questId) or false,
                }
            end
        end
    end
    for _, list in pairs(groups) do
        table.sort(list, function(a, b)
            if a.level ~= b.level then return a.level < b.level end
            return a.name < b.name
        end)
    end
    return { zoneId = zoneId, zoneName = zoneName, groups = groups }
end

-- Who gives the quest, for the tooltip.
local function Starter(questId)
    local DB = Import("QuestieDB")
    if not DB then return nil end
    local ok, startedBy = pcall(DB.QueryQuestSingle, questId, "startedBy")
    if not ok or type(startedBy) ~= "table" then return nil end
    local npcs = startedBy[1]
    if type(npcs) == "table" and npcs[1] then
        local okName, name = pcall(DB.QueryNPCSingle, npcs[1], "name")
        if okName and Readable(name) then return name end
    end
end

---------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------
local function CollapsedState(id)
    local saved = Objectives.db.zoneCollapsed
    if saved and saved[id] ~= nil then return saved[id] end
    return COLLAPSED_BY_DEFAULT[id] or false
end

local function OnRowClick(self)
    local data = self.data
    if not data then return end
    if data.header then
        Objectives.db.zoneCollapsed = Objectives.db.zoneCollapsed or {}
        Objectives.db.zoneCollapsed[data.id] = not CollapsedState(data.id)
        ZoneQuests:Refresh()
    elseif IsShiftKeyDown() then
        local Link = Import("QuestieLink")
        local link = Link and Link.GetQuestLinkStringById and Link.GetQuestLinkStringById(data.id)
        if link and ChatEdit_InsertLink then pcall(ChatEdit_InsertLink, link) end
    elseif data.state == "ready" or data.state == "progress" then
        Objectives.Window.OpenQuest(data.id)
    end
end

local function OnRowEnter(self)
    local data = self.data
    if not data or data.header then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(data.name, 1, 0.82, 0)
    if data.level > 0 then GameTooltip:AddLine("Level " .. data.level, 1, 1, 1) end
    for _, state in ipairs(STATES) do
        if state.id == data.state then GameTooltip:AddLine(state.label .. (data.repeatable and " (repeatable)" or ""), state.r, state.g, state.b) end
    end
    local starter = Starter(data.id)
    if starter then GameTooltip:AddLine("Starts with " .. starter, 0.8, 0.8, 0.8) end
    if data.state == "ready" or data.state == "progress" then
        GameTooltip:AddLine("Click to open it in the quest log", 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("Shift-click to link it in chat", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function InitRow(row, data)
    if not row.label then
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 1, 1, 0.1)
        row:SetScript("OnClick", OnRowClick)
        row:SetScript("OnEnter", OnRowEnter)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    row.data = data
    if data.header then
        row.label:SetFontObject("GameFontNormal")
        row.label:SetText(("%s %s (%d)"):format(data.collapsed and "+" or "-", data.title, data.count))
        row.label:SetTextColor(data.r, data.g, data.b)
        row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
    else
        row.label:SetFontObject("GameFontHighlightSmall")
        local prefix = data.level > 0 and ("[" .. data.level .. "] ") or ""
        row.label:SetText(prefix .. data.name .. (data.repeatable and "  (repeatable)" or ""))
        row.label:SetTextColor(data.r, data.g, data.b)
        row.label:SetPoint("LEFT", row, "LEFT", 22, 0)
    end
end

---------------------------------------------------------------------
-- The dialog
---------------------------------------------------------------------
local function Fill()
    local result, reason = Collect()
    if not result then
        titleText:SetText("Quests in this zone")
        noteText:SetText(reason or "")
        noteText:Show()
        scrollBox:SetDataProvider(CreateDataProvider({}))
        return
    end
    titleText:SetText("Quests in " .. result.zoneName)
    local rows, total = {}, 0
    for _, state in ipairs(STATES) do
        local list = result.groups[state.id] or {}
        total = total + #list
        if #list > 0 then
            local collapsed = CollapsedState(state.id)
            rows[#rows + 1] = { header = true, id = state.id, title = state.label, count = #list, collapsed = collapsed,
                r = state.r, g = state.g, b = state.b }
            if not collapsed then
                for _, quest in ipairs(list) do
                    quest.r, quest.g, quest.b = state.r, state.g, state.b
                    rows[#rows + 1] = quest
                end
            end
        end
    end
    noteText:SetShown(total == 0)
    noteText:SetText("Questie lists no quests for this zone.")
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
end

function ZoneQuests:Refresh()
    if not frame or not frame:IsShown() then return end
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        if frame:IsShown() then
            local ok, err = pcall(Fill)
            if not ok then
                noteText:SetText("Could not read Questie: " .. tostring(err))
                noteText:Show()
            end
        end
    end)
end

local function Build()
    if frame then return frame end
    frame = CreateFrame("Frame", "GGGUIManagerZoneQuests", UIParent)
    frame:SetSize(400, 520)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetColorTexture(0.03, 0.03, 0.05, 0.96)
    background:SetAllPoints()
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = frame:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(0.45, 0.4, 0.25, 0.9)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT")
            edge:SetPoint(side .. "RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side)
            edge:SetPoint("BOTTOM" .. side)
            edge:SetWidth(1)
        end
    end
    titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleText:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
    titleText:SetPoint("RIGHT", frame, "RIGHT", -40, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 2, 2)
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -34)
    hint:SetText("From Questie. Click a heading to fold it.")

    scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -54)
    scrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -26, 8)
    local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, -3)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 3)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW)
    view:SetElementInitializer("Button", InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    noteText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    noteText:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -70)
    noteText:SetWidth(350)
    noteText:SetJustifyH("LEFT")

    frame:SetScript("OnShow", function() ZoneQuests:Refresh() end)
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
        "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function() ZoneQuests:Refresh() end)
    table.insert(UISpecialFrames, "GGGUIManagerZoneQuests")
    return frame
end

function ZoneQuests:Toggle()
    Build()
    if frame:IsShown() then frame:Hide() else frame:Show() end
end
