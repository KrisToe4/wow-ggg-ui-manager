local addonName, ns = ...
local Objectives = ns.Objectives

-- The objectives window: a header with the number of quests and a button that switches between the tracked quests and
-- every quest, and a scrolling list. Each quest is a title with its objectives under it. The list uses the game's scroll
-- list and the rows are different heights, which the scroll list is told with a calculator that measures the text.

local Window = {}
Objectives.Window = Window

local TEXT_WIDTH = 312
local TITLE_HEIGHT = 20
local PADDING = 10

local container, scrollBox, countText, modeButton, emptyText, measure, itemStrip, summaryText, xpText
local dirty = false
local queued = false

local function Line(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(r, g, b, a)
    return texture
end

---------------------------------------------------------------------
-- Quest text
---------------------------------------------------------------------
-- The objectives as one block of text, finished ones in green.
local function ObjectiveText(quest)
    if quest.text then return quest.text end
    local lines = {}
    for _, line in ipairs(quest.lines) do
        lines[#lines + 1] = (line.done and "|cff55ff55" or "|cffffffff") .. "- " .. line.text .. "|r"
    end
    if quest.complete and #quest.lines == 0 then
        lines[#lines + 1] = "|cff55ff55Ready to turn in|r"
    end
    quest.text = table.concat(lines, "\n")
    return quest.text
end

local function RowHeight(quest)
    local text = ObjectiveText(quest)
    local height = TITLE_HEIGHT
    if text ~= "" then
        measure:SetText(text)
        height = height + measure:GetStringHeight() + 2
    end
    return height + PADDING
end

---------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------
local function OpenQuest(questID)
    if C_QuestLog and C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, questID) end
    if QuestMapFrame_OpenToQuestDetails then
        pcall(QuestMapFrame_OpenToQuestDetails, questID)
    elseif ToggleQuestLog then
        pcall(ToggleQuestLog)
    end
end

Window.OpenQuest = OpenQuest

local function OnRowClick(self, button)
    local quest = self.data
    if not quest then return end
    if button == "RightButton" then
        if C_QuestLog and C_QuestLog.RemoveQuestWatch then
            pcall(C_QuestLog.RemoveQuestWatch, quest.id)
            Window:Refresh()
        end
    elseif IsShiftKeyDown() then
        local link = C_QuestLog and C_QuestLog.GetQuestLink and C_QuestLog.GetQuestLink(quest.id)
        if link and ChatEdit_InsertLink then pcall(ChatEdit_InsertLink, link) end
    else
        OpenQuest(quest.id)
    end
end

local function OnRowEnter(self)
    local quest = self.data
    if not quest then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(quest.title, 1, 0.82, 0)
    if quest.party and #quest.party > 0 then
        GameTooltip:AddLine("Also on this quest: " .. table.concat(quest.party, ", "), 0.45, 0.8, 1, true)
    end
    GameTooltip:AddLine("Click to open it in the quest log", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Shift-click to link it in chat", 0.8, 0.8, 0.8)
    GameTooltip:AddLine(quest.tracked and "Right-click to stop tracking it" or "Not tracked", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function InitRow(row, quest)
    if not row.gggTitle then
        row.gggTitle = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        -- The party members on the same quest, at the right of the title line.
        row.gggParty = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.gggParty:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -5)
        row.gggParty:SetJustifyH("RIGHT")
        row.gggParty:SetWordWrap(false)
        row.gggParty:SetTextColor(0.45, 0.8, 1)
        row.gggTitle:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -3)
        row.gggTitle:SetPoint("RIGHT", row.gggParty, "LEFT", -6, 0)
        row.gggTitle:SetJustifyH("LEFT")
        row.gggTitle:SetWordWrap(false)
        row.gggText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.gggText:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -TITLE_HEIGHT)
        row.gggText:SetWidth(TEXT_WIDTH)
        row.gggText:SetJustifyH("LEFT")
        row.gggText:SetSpacing(2)
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        highlight:SetBlendMode("ADD")
        highlight:SetAllPoints()
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", OnRowClick)
        row:SetScript("OnEnter", OnRowEnter)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    row.data = quest
    local title = quest.level and ("[" .. quest.level .. "] " .. quest.title) or quest.title
    row.gggTitle:SetText(title)
    if quest.complete then
        row.gggTitle:SetTextColor(0.33, 1, 0.33)
    elseif quest.tracked then
        row.gggTitle:SetTextColor(1, 0.82, 0)
    else
        row.gggTitle:SetTextColor(0.6, 0.6, 0.6)
    end
    row.gggText:SetText(ObjectiveText(quest))
    -- "Party: Alice" for one member, "Party: 2" when more share it (the tooltip names them).
    local party = quest.party
    if party and #party > 0 then
        row.gggParty:SetWidth(0)
        row.gggParty:SetText(#party == 1 and ("Party: " .. party[1]) or ("Party: " .. #party))
        row.gggParty:SetWidth(math.min(row.gggParty:GetStringWidth() + 2, 130))
    else
        row.gggParty:SetText("")
        row.gggParty:SetWidth(1)
    end
end

---------------------------------------------------------------------
-- The quest items
---------------------------------------------------------------------
-- Quests that hand you something to use (a flask to fill, a horn to blow) get an icon in a strip under the header. It is
-- a fixed strip and not part of the scrolling list, because using an item is a protected action: the buttons are the
-- game's secure buttons, and those can't be moved or changed in combat. The strip is brought up to date out of combat.
-- Hover an icon for the item and its quest, click it to use the item.
local ITEM_SIZE, ITEM_GAP, ITEM_COLUMNS = 34, 4, 8
local itemButtons = {}
local waitingForCombat = false
local LIST_TOP = 104 -- under the header and the summary block
local turnHeight = 0 -- how tall the ready-to-turn-in area under the summary is, so the rest sits below it

local function ItemId(link)
    return tonumber(link:match("item:(%d+)"))
end

local function ItemButton(index)
    local button = itemButtons[index]
    if button then return button end
    button = CreateFrame("Button", "GGGUIManagerObjectivesItem" .. index, itemStrip, "SecureActionButtonTemplate")
    button:SetSize(ITEM_SIZE, ITEM_SIZE)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.25)
    button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.count:SetPoint("BOTTOMRIGHT", -2, 2)
    button.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.cooldown:SetAllPoints()
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.logIndex and GameTooltip.SetQuestLogSpecialItem then
            GameTooltip:SetQuestLogSpecialItem(self.logIndex)
        elseif self.itemLink then
            GameTooltip:SetHyperlink(self.itemLink)
        end
        if self.questTitle then GameTooltip:AddLine("For: " .. self.questTitle, 1, 0.82, 0) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    itemButtons[index] = button
    return button
end

local function UpdateItemCooldowns()
    for _, button in ipairs(itemButtons) do
        if button:IsShown() and button.logIndex and GetQuestLogSpecialItemCooldown then
            local ok, start, duration, enable = pcall(GetQuestLogSpecialItemCooldown, button.logIndex)
            if ok and start and CooldownFrame_Set then CooldownFrame_Set(button.cooldown, start, duration or 0, enable or 0) end
        end
    end
end

local Draw

local function DrawItems(quests)
    if not itemStrip then return end
    if InCombatLockdown() then
        if not waitingForCombat then
            waitingForCombat = true
            ns:AfterCombat(function()
                waitingForCombat = false
                if container and container:IsShown() then Draw() end
            end)
        end
        return
    end
    local count, seen = 0, {}
    for _, quest in ipairs(quests) do
        if quest.itemLink and not seen[quest.itemLink] and count < ITEM_COLUMNS * 2 then
            seen[quest.itemLink] = true
            count = count + 1
            local button = ItemButton(count)
            button.logIndex, button.itemLink, button.questTitle = quest.logIndex, quest.itemLink, quest.title
            local id = ItemId(quest.itemLink)
            local name = GetItemInfo and GetItemInfo(quest.itemLink)
            button:SetAttribute("type", "macro")
            button:SetAttribute("macrotext", id and ("/use item:" .. id) or ("/use " .. tostring(name or "")))
            button.icon:SetTexture(quest.itemIcon or (id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)))
            button.count:SetText((quest.itemCharges and quest.itemCharges > 1) and quest.itemCharges or "")
            button:ClearAllPoints()
            local column, row = (count - 1) % ITEM_COLUMNS, math.floor((count - 1) / ITEM_COLUMNS)
            button:SetPoint("TOPLEFT", itemStrip, "TOPLEFT", column * (ITEM_SIZE + ITEM_GAP), -row * (ITEM_SIZE + ITEM_GAP))
            button:Show()
        end
    end
    for index = count + 1, #itemButtons do itemButtons[index]:Hide() end
    local rows = math.ceil(count / ITEM_COLUMNS)
    local height = rows > 0 and (rows * (ITEM_SIZE + ITEM_GAP) + 2) or 0
    itemStrip:SetHeight(math.max(1, height))
    itemStrip:ClearAllPoints()
    itemStrip:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -(LIST_TOP + turnHeight))
    scrollBox:ClearAllPoints()
    scrollBox:SetPoint("TOPLEFT", container, "TOPLEFT", 8, -(LIST_TOP + turnHeight + height))
    scrollBox:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -26, 8)
    UpdateItemCooldowns()
end

---------------------------------------------------------------------
-- The summary block
---------------------------------------------------------------------
local LABEL, VALUE = "|cff9d9d9d", "|cffffffff"

local function DrawSummary()
    local ok, s = pcall(Objectives.Summary, Objectives)
    if not ok or not s then
        summaryText:SetText("")
        return
    end
    local free = math.max(0, s.max - s.count)
    local fill = VALUE
    if free == 0 then fill = "|cffff4040" elseif free <= 3 then fill = "|cffffd100" end
    local lines = {
        ("%sQuests|r  %s%d / %d|r  %s(%d free)|r"):format(LABEL, fill, s.count, s.max, fill, free),
        ("%sTracked|r  %s%d|r      %sReady to turn in|r  %s%d|r"):format(LABEL, VALUE, s.tracked, LABEL, s.complete > 0 and "|cff55ff55" or VALUE, s.complete),
        ("%sIn %s|r  %s%d|r      %sOther zones|r  %s%d|r"):format(LABEL, s.zoneName or "this zone", VALUE, s.here, LABEL, VALUE, s.elsewhere),
    }
    if s.onMap then
        lines[#lines + 1] = ("%sMarked on this map|r  %s%d|r"):format(LABEL, VALUE, s.onMap)
    end
    summaryText:SetText(table.concat(lines, "\n"))
end

---------------------------------------------------------------------
-- Ready to turn in
---------------------------------------------------------------------
-- A short list under the summary of the finished quests, each with the zone it is turned in. Click one to open it.
local TURN_ROW, TURN_MAX = 16, 6
local turnFrame, turnHeader
local turnRows = {}

local function Thousands(number)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(number) or tostring(number)
end

local function TurnRow(index)
    local row = turnRows[index]
    if row then return row end
    row = CreateFrame("Button", nil, turnFrame)
    row:SetHeight(TURN_ROW)
    row:SetPoint("TOPLEFT", turnFrame, "TOPLEFT", 0, -(18 + (index - 1) * TURN_ROW))
    row:SetPoint("TOPRIGHT", turnFrame, "TOPRIGHT", 0, -(18 + (index - 1) * TURN_ROW))
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.1)
    row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.zone:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.zone:SetWidth(110)
    row.zone:SetJustifyH("RIGHT")
    row.zone:SetWordWrap(false)
    row.xp = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.xp:SetPoint("RIGHT", row.zone, "LEFT", -6, 0)
    row.xp:SetWidth(58)
    row.xp:SetJustifyH("RIGHT")
    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.title:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.title:SetPoint("RIGHT", row.xp, "LEFT", -6, 0)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row.title:SetTextColor(0.33, 1, 0.33)
    row:SetScript("OnClick", function(self) if self.questID then OpenQuest(self.questID) end end)
    row:SetScript("OnEnter", function(self)
        local item = self.item
        if not item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(item.title, 0.33, 1, 0.33)
        if item.xp then GameTooltip:AddLine(("Experience: %s"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(item.xp) or item.xp), 1, 0.82, 0) end
        if item.zone then
            local where = item.x and item.y and ("%s (%d, %d)"):format(item.zone, item.x * 100, item.y * 100) or item.zone
            GameTooltip:AddLine("Turn in: " .. where, 1, 1, 1)
            if item.source == "waypoint" then
                GameTooltip:AddLine("From the game's quest waypoint. For a far turn-in this may be the next stop on the way.", 0.7, 0.7, 0.7, true)
            end
        else
            GameTooltip:AddLine("The game does not say where this one is turned in.", 0.8, 0.8, 0.8, true)
            if item.filed then GameTooltip:AddLine("Filed in your log under " .. item.filed, 0.8, 0.8, 0.8, true) end
        end
        GameTooltip:AddLine("Click to open it in the quest log", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    turnRows[index] = row
    return row
end

local function DrawTurnIns()
    local ok, list = pcall(Objectives.TurnIns, Objectives)
    if not ok or type(list) ~= "table" or #list == 0 then
        turnFrame:Hide()
        turnHeight = 0
        xpText:SetText("")
        return
    end
    local total = 0
    for _, item in ipairs(list) do total = total + (item.xp or 0) end
    xpText:SetText(total > 0 and ("|cffffd100+%s XP|r"):format(Thousands(total)) or "")
    turnFrame:Show()
    turnHeader:SetText(("Ready to turn in (%d)"):format(#list))
    local shown = math.min(#list, TURN_MAX)
    for index = 1, shown do
        local item, row = list[index], TurnRow(index)
        row.questID, row.item = item.id, item
        row.title:SetText(item.title)
        row.xp:SetText(item.xp and (Thousands(item.xp) .. " XP") or "")
        if item.zone then
            row.zone:SetText(item.zone)
            row.zone:SetTextColor(1, 1, 1)
        else
            row.zone:SetText("location unknown")
            row.zone:SetTextColor(0.6, 0.6, 0.6)
        end
        row:Show()
    end
    for index = shown + 1, #turnRows do turnRows[index]:Hide() end
    local extra = #list - shown
    turnFrame.more:SetShown(extra > 0)
    if extra > 0 then
        turnFrame.more:SetText(("and %d more"):format(extra))
        turnFrame.more:ClearAllPoints()
        turnFrame.more:SetPoint("TOPLEFT", turnFrame, "TOPLEFT", 4, -(18 + shown * TURN_ROW + 2))
    end
    turnHeight = 18 + shown * TURN_ROW + (extra > 0 and 14 or 0) + 8
    turnFrame:SetHeight(turnHeight)
end

---------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------
function Draw()
    dirty = false
    if not container then return end
    DrawSummary()
    DrawTurnIns()
    local ok, quests = pcall(Objectives.Read, Objectives)
    if not ok then quests = {} end
    DrawItems(quests)
    scrollBox:SetDataProvider(CreateDataProvider(quests), ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    local all = Objectives.db.showAll
    modeButton:SetText(all and "All quests" or "Tracked")
    countText:SetText(("%d %s"):format(#quests, all and "in your log" or "tracked"))
    emptyText:SetShown(#quests == 0)
    emptyText:SetText(all and "Your quest log is empty."
        or "No quests are tracked. Shift-click a quest in your quest log to track it, or show all quests with the button above.")
end

-- Quest events come in bursts, so the list is redrawn once a moment later, and only while the tab is open.
function Window:Refresh()
    if not container then return end
    if not container:IsShown() then
        dirty = true
        return
    end
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        Draw()
    end)
end

function Window:Build()
    if container then return container end
    container = CreateFrame("Frame", "GGGUIManagerObjectivesFrame", UIParent)
    container:SetSize(380, 500)
    container:SetFrameStrata("MEDIUM")
    container:Hide()
    local background = Line(container, "BACKGROUND", 0.03, 0.03, 0.05, 0.92)
    background:SetAllPoints()
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = Line(container, "BORDER", 0.45, 0.4, 0.25, 0.9)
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

    local title = container:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -10)
    title:SetText("Objectives")
    countText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    countText:SetPoint("LEFT", title, "RIGHT", 10, -2)
    modeButton = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
    modeButton:SetSize(96, 22)
    modeButton:SetPoint("TOPRIGHT", container, "TOPRIGHT", -10, -8)
    xpText = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    xpText:SetPoint("RIGHT", modeButton, "LEFT", -8, 0)
    modeButton:SetScript("OnClick", function()
        Objectives.db.showAll = not Objectives.db.showAll
        Draw()
    end)
    modeButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Which quests", 1, 0.82, 0)
        GameTooltip:AddLine("Switches between the quests you track and every quest in your log.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    modeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    summaryText = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -38)
    summaryText:SetWidth(350)
    summaryText:SetJustifyH("LEFT")
    summaryText:SetSpacing(4)
    local zoneButton = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
    zoneButton:SetSize(100, 20)
    zoneButton:SetPoint("TOPRIGHT", container, "TOPRIGHT", -10, -36)
    zoneButton:SetText("Zone quests")
    zoneButton:SetScript("OnClick", function()
        if Objectives.ZoneQuests then Objectives.ZoneQuests:Toggle() end
    end)
    zoneButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Quests in this zone", 1, 0.82, 0)
        GameTooltip:AddLine("Every quest Questie lists for the zone you are in, and whether each is available, in progress or completed.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    zoneButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local divider = Line(container, "ARTWORK", 0.45, 0.4, 0.25, 0.6)
    divider:SetPoint("TOPLEFT", container, "TOPLEFT", 10, -(LIST_TOP - 6))
    divider:SetPoint("TOPRIGHT", container, "TOPRIGHT", -10, -(LIST_TOP - 6))
    divider:SetHeight(1)

    turnFrame = CreateFrame("Frame", nil, container)
    turnFrame:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -LIST_TOP)
    turnFrame:SetPoint("TOPRIGHT", container, "TOPRIGHT", -26, -LIST_TOP)
    turnFrame:SetHeight(1)
    turnFrame:Hide()
    turnHeader = turnFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    turnHeader:SetPoint("TOPLEFT", turnFrame, "TOPLEFT", 0, -2)
    turnFrame.more = turnFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

    -- Used only to measure how tall a quest's objectives are.
    measure = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    measure:SetWidth(TEXT_WIDTH)
    measure:SetJustifyH("LEFT")
    measure:SetSpacing(2)
    measure:SetAlpha(0)
    measure:SetPoint("TOPLEFT", container, "TOPLEFT", -1000, 0)

    itemStrip = CreateFrame("Frame", nil, container)
    itemStrip:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -LIST_TOP)
    itemStrip:SetSize(340, 1)
    local cooldowns = CreateFrame("Frame")
    cooldowns:RegisterEvent("BAG_UPDATE_COOLDOWN")
    cooldowns:SetScript("OnEvent", UpdateItemCooldowns)

    scrollBox = CreateFrame("Frame", nil, container, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", container, "TOPLEFT", 8, -LIST_TOP)
    scrollBox:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -26, 8)
    local scrollBar = CreateFrame("EventFrame", nil, container, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, -3)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 3)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function(_, quest) return RowHeight(quest) end)
    view:SetElementInitializer("Button", InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    emptyText = container:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("TOPLEFT", scrollBox, "TOPLEFT", 12, -12) -- under the turn-in area and the item strip, wherever the list starts
    emptyText:SetWidth(330)
    emptyText:SetJustifyH("LEFT")

    container:SetScript("OnShow", function()
        Draw()
    end)
    return container
end
