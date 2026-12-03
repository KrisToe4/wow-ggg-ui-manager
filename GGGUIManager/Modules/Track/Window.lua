local addonName, ns = ...
local Track = ns.Track

-- The tracking window: a box to type the name of a monster or player and add it, and the list of everything tracked.
-- Each row shows when and where that name was last seen. Click a row to select it and see it in the viewing panel in the
-- bottom third of the window (Info.lua). Remove takes the selected name off the list.
-- "Add target" adds the name of whatever you have targeted. It is made from the game's own window, scroll list and
-- button templates, the same way the FriendOrFoe module makes its Foes window, so it looks like the rest of the game's
-- windows. Nothing of the game's windows is changed.

local Window = {}
Track.Window = Window

local WIDTH, HEIGHT = 380, 400 -- the width is the drawers' width, the height is only used when the window floats
Window.WIDTH, Window.HEIGHT = WIDTH, HEIGHT
local ROW_HEIGHT = 20

-- The list is split into areas. Each has a header row you can click to fold it. An entry belongs to the area of its source.
local AREAS = {
    { id = "quest", title = "Monsters for quests", match = function(entry) return entry.source == "quest" end },
    { id = "rare", title = "Rare beasts of the zone", match = function(entry) return entry.source == "zone" end },
    { id = "skill", title = "Beasts with pet skills you lack", match = function(entry) return entry.source == "petskill" end },
    { id = "other", title = "Other", match = function() return true end }, -- typed names, targets, anything else
}

local frame, editBox, scrollBox, infoPanel
local selected -- the key of the selected row
local refreshQueued = false

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Ago(timestamp)
    if not timestamp then return nil end
    local seconds = math.max(0, time() - timestamp)
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return ("%dm ago"):format(math.floor(seconds / 60)) end
    if seconds < 86400 then return ("%dh ago"):format(math.floor(seconds / 3600)) end
    return ("%dd ago"):format(math.floor(seconds / 86400))
end

---------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------
local function OnRowClick(self)
    if not self.data then return end
    if self.data.header then
        Track.db.collapsed = Track.db.collapsed or {}
        Track.db.collapsed[self.data.area] = not Track.db.collapsed[self.data.area] or nil
        Window:Draw()
        return
    end
    selected = self.data.key
    Window:Redraw()
    -- The viewing panel opens beside the window for the clicked name.
    if Track.Info and self.data.entry then Track.Info:Show(self.data.entry) end
end

local function OnRowEnter(self)
    local data = self.data
    if not data or data.header then return end
    local entry = data.entry
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(entry.name, 1, 0.82, 0)
    if entry.source == "quest" then
        GameTooltip:AddLine("From the quest " .. tostring(entry.questTitle or "?"), 0.6, 0.85, 1)
    end
    if entry.source == "zone" then
        GameTooltip:AddLine("A rare beast of " .. tostring(entry.zone or "this zone"), 0.55, 1, 0.55)
    end
    if entry.source == "petskill" then
        GameTooltip:AddLine("Knows pet skills you lack: " .. tostring(entry.skills or "?"), 1, 0.7, 0.35, true)
    end
    local when = Ago(entry.lastSeen)
    if when then
        GameTooltip:AddLine(("Last seen %s%s"):format(when, entry.lastZone and (" in " .. entry.lastZone) or ""), 1, 1, 1)
        GameTooltip:AddLine(("Found %d times"):format(entry.seen or 0), 0.8, 0.8, 0.8)
    else
        GameTooltip:AddLine("Not seen yet", 0.6, 0.6, 0.6)
    end
    if entry.added then GameTooltip:AddLine("Added " .. date("%Y-%m-%d", entry.added), 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

-- One row: the name in gold, then when it was last seen. The scroll list reuses its buttons, so the parts are made once.
local function InitRow(rowButton, data)
    if not rowButton.gggName then
        rowButton.gggName = rowButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        rowButton.gggName:SetPoint("LEFT", rowButton, "LEFT", 8, 0)
        rowButton.gggName:SetWidth(150)
        rowButton.gggName:SetJustifyH("LEFT")
        rowButton.gggName:SetWordWrap(false)
        rowButton.gggSeen = rowButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rowButton.gggSeen:SetPoint("LEFT", rowButton.gggName, "RIGHT", 4, 0)
        rowButton.gggSeen:SetPoint("RIGHT", rowButton, "RIGHT", -2, 0)
        rowButton.gggSeen:SetJustifyH("LEFT")
        rowButton.gggSeen:SetWordWrap(false)
        local highlight = rowButton:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        highlight:SetBlendMode("ADD")
        highlight:SetAllPoints()
        rowButton.gggSelected = rowButton:CreateTexture(nil, "BACKGROUND")
        rowButton.gggSelected:SetAllPoints()
        rowButton.gggSelected:SetColorTexture(1, 0.82, 0, 0.35)
        rowButton:RegisterForClicks("LeftButtonUp")
        rowButton:SetScript("OnClick", OnRowClick)
        rowButton:SetScript("OnEnter", OnRowEnter)
        rowButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    rowButton.data = data
    if data.header then
        -- An area's header row: a fold mark, the area's name and how many names it holds.
        rowButton.gggName:SetWidth(WIDTH - 60)
        rowButton.gggName:SetText(("%s %s  |cff999999%d|r"):format(data.folded and "+" or "-", data.title, data.count))
        rowButton.gggName:SetTextColor(1, 1, 1)
        rowButton.gggSeen:SetText("")
        rowButton.gggSelected:Hide()
        return
    end
    rowButton.gggName:SetWidth(150)
    local entry = data.entry
    rowButton.gggName:SetText(entry.name)
    -- Names that came from a quest are light blue, the ones you typed are gold.
    -- Names from the Zoning module's rare beasts of the zone are light green.
    if entry.source == "quest" then
        rowButton.gggName:SetTextColor(0.6, 0.85, 1)
    elseif entry.source == "zone" then
        rowButton.gggName:SetTextColor(0.55, 1, 0.55)
    elseif entry.source == "petskill" then
        rowButton.gggName:SetTextColor(1, 0.7, 0.35)
    else
        rowButton.gggName:SetTextColor(1, 0.82, 0)
    end
    local when = Ago(entry.lastSeen)
    if when then
        rowButton.gggSeen:SetText(when .. (entry.lastZone and (", " .. entry.lastZone) or ""))
        rowButton.gggSeen:SetTextColor(1, 1, 1)
    else
        rowButton.gggSeen:SetText("not seen yet")
        rowButton.gggSeen:SetTextColor(0.5, 0.5, 0.5)
    end
    rowButton.gggSelected:SetShown(data.key == selected)
end

---------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------
local function AddFromBox()
    local text = editBox:GetText() or ""
    local added, why = Track:Add(text)
    if added then
        print(ns.PREFIX .. ("tracking %s."):format(text:gsub("^%s+", ""):gsub("%s+$", "")))
        editBox:SetText("")
        Window:Draw()
    elseif why == "already" then
        print(ns.PREFIX .. "that name is already on the list.")
    end
    editBox:ClearFocus()
end

local function AddTarget()
    local okExists, exists = pcall(UnitExists, "target")
    if not (okExists and Readable(exists) and exists) then
        print(ns.PREFIX .. "target something first, or type its name.")
        return
    end
    local okName, name = pcall(UnitName, "target")
    if not (okName and Readable(name) and type(name) == "string" and name ~= "") then
        print(ns.PREFIX .. "could not read the target's name. Type it instead.")
        return
    end
    if Track:Add(name) then
        print(ns.PREFIX .. ("tracking %s."):format(name))
        Window:Draw()
    else
        print(ns.PREFIX .. ("%s is already on the list."):format(name))
    end
end

local function RemoveSelected()
    local entry = selected and Track.db.targets[selected]
    if not entry then
        print(ns.PREFIX .. "click a name in the list first.")
        return
    end
    Track:Remove(entry.name)
    print(ns.PREFIX .. ("stopped tracking %s."):format(entry.name))
    selected = nil
    if Track.Info then Track.Info:Clear() end
    Window:Draw()
end

---------------------------------------------------------------------
-- The window
---------------------------------------------------------------------
function Window:Draw()
    if not frame or not frame:IsShown() then return end
    if selected and not Track.db.targets[selected] then
        selected = nil
        if Track.Info then Track.Info:Clear() end
    end
    local sorted = Track:Sorted()
    -- Sort each name into its area, then lay the areas out top to bottom, each under its header.
    local groups = {}
    for _, area in ipairs(AREAS) do groups[area.id] = {} end
    for _, row in ipairs(sorted) do
        for _, area in ipairs(AREAS) do
            if area.match(row.entry) then
                local group = groups[area.id]
                group[#group + 1] = row
                break
            end
        end
    end
    local collapsed = Track.db.collapsed or {}
    local list = {}
    for _, area in ipairs(AREAS) do
        local group = groups[area.id]
        if #group > 0 then
            local folded = collapsed[area.id] == true
            list[#list + 1] = { header = true, area = area.id, title = area.title, count = #group, folded = folded,
                key = "~header:" .. area.id }
            if not folded then
                for _, row in ipairs(group) do list[#list + 1] = row end
            end
        end
    end
    scrollBox:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    if frame.SetTitle then frame:SetTitle(("Tracking (%d)"):format(#sorted)) end
end

-- A new sighting can change the list many times a second, so redraws are batched.
function Window:Refresh()
    if not frame or not frame:IsShown() or refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.3, function()
        refreshQueued = false
        Window:Draw()
    end)
end

-- A third of the window is the viewing panel, and the list takes the rest.
function Window:Relayout()
    if not (frame and infoPanel) then return end
    local height = math.max(110, math.floor(frame:GetHeight() / 3))
    infoPanel:SetHeight(height)
    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 11, -84)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 36 + height + 4)
    end
end

-- Draws the visible rows again, for example after a row was selected.
function Window:Redraw()
    if scrollBox then scrollBox:ForEachFrame(function(button, data) InitRow(button, data) end) end
end

local function Build()
    frame = CreateFrame("Frame", "GGGUIManagerTrackFrame", UIParent, "ButtonFrameTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    local point = Track.db.windowPoint
    if point then
        frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, relative, x, y = self:GetPoint()
        Track.db.windowPoint = { p, relative, x, y }
    end)
    frame:Hide()

    -- The same visual changes the game makes to its own side windows.
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
    if frame.SetTitle then frame:SetTitle("Tracking") elseif frame.TitleText then frame.TitleText:SetText("Tracking") end
    if frame.TopTileStreaks then frame.TopTileStreaks:Hide() end
    local close = frame.CloseButton or _G["GGGUIManagerTrackFrameCloseButton"]
    if close then
        -- The template's button goes through the game's panel manager, which does nothing in combat.
        close:SetScript("OnClick", function() frame:Hide() end)
    end
    local inset = frame.Inset or frame
    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 11, -84)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 36)
    end

    -- The box to type a name, the Add button and a line of help.
    editBox = CreateFrame("EditBox", "GGGUIManagerTrackEdit", frame, "InputBoxTemplate")
    editBox:SetSize(WIDTH - 24 - 24 - 66, 22)
    editBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 30, -38)
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(60)
    editBox:SetScript("OnEnterPressed", AddFromBox)
    editBox:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    local addButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    addButton:SetSize(60, 22)
    addButton:SetPoint("LEFT", editBox, "RIGHT", 6, 0)
    addButton:SetText("Add")
    addButton:SetScript("OnClick", AddFromBox)
    local help = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    help:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -64)
    help:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    help:SetJustifyH("LEFT")
    help:SetText("Type the name of a monster or player and press Enter.")

    -- The list: the game's scroll list and bar, set up the way its own windows do it.
    scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", inset, "TOPLEFT", 5, -5)
    scrollBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 2)
    local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, -3)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 3)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    -- The red buttons along the bottom.
    local third = math.floor((WIDTH - 24 - 12) / 3)
    local targetButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    targetButton:SetSize(third, 22)
    targetButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 8)
    targetButton:SetText("Add target")
    targetButton:SetScript("OnClick", AddTarget)
    local questButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    questButton:SetSize(third, 22)
    questButton:SetPoint("LEFT", targetButton, "RIGHT", 6, 0)
    questButton:SetText("From quests")
    questButton:SetScript("OnClick", function() Track.Quests:Sync(true) end)
    questButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Add from your quests", 1, 0.82, 0)
        GameTooltip:AddLine("Adds the specific monsters your quests want killed, and takes off the ones they no longer need.", 1, 1, 1, true)
        GameTooltip:AddLine("/ggg track quests all on  also takes monsters a quest wants many of.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    questButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local removeButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    removeButton:SetSize(third, 22)
    removeButton:SetPoint("LEFT", questButton, "RIGHT", 6, 0)
    removeButton:SetText("Remove")
    removeButton:SetScript("OnClick", RemoveSelected)

    -- The bottom third of the window is the viewing panel for the selected name. The list ends above it.
    if Track.Info then
        infoPanel = Track.Info:Attach(frame)
        infoPanel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 11, 36)
        infoPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 36)
        frame:SetScript("OnSizeChanged", function() Window:Relayout() end)
        Window:Relayout()
    end

    frame:SetScript("OnShow", function()
        if SOUNDKIT then PlaySound(SOUNDKIT.IG_CHAT_EMOTE_BUTTON) end
        Window:Draw()
    end)
    frame:SetScript("OnHide", function()
        if SOUNDKIT then PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE) end
    end)
    -- Escape closes it like other windows. This window is not protected, so listing it is safe.
    tinsert(UISpecialFrames, "GGGUIManagerTrackFrame")
end

-- The window, made the first time it is asked for. Returns nil when it could not be made.
function Window:GetFrame()
    if not frame then
        local ok, err = pcall(Build)
        if not ok then
            frame = nil
            print(ns.PREFIX .. "could not make the track window: " .. tostring(err))
            return nil
        end
    end
    return frame
end

-- Called once by the Drawers module when the window becomes a drawer tab. The drawer places and sizes it, so the
-- window stops being movable, loses its own close button and no longer closes on Escape.
function Window:Dock(docked)
    docked:SetMovable(false)
    docked:RegisterForDrag()
    docked:SetScript("OnDragStart", nil)
    docked:SetScript("OnDragStop", nil)
    docked:SetClampedToScreen(false)
    local close = docked.CloseButton or _G["GGGUIManagerTrackFrameCloseButton"]
    if close then close:Hide() end
    for index = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[index] == "GGGUIManagerTrackFrame" then table.remove(UISpecialFrames, index) end
    end
end

function Window:Toggle()
    -- With the Drawers module running, the window lives in a drawer and its tab does the opening.
    if ns.Drawers and ns.Drawers:Has("track") then
        ns.Drawers:ToggleTab("track")
        return
    end
    local shown = self:GetFrame()
    if shown then shown:SetShown(not shown:IsShown()) end
end
