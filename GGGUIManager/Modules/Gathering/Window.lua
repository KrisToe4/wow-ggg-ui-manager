local addonName, ns = ...
local Gathering = ns.Gathering

-- The gathering window, a tab of the right-hand drawer. A button for each kind of gathering across the top (Herbs, Ore,
-- Skins, and Fishing when that module is on), a line of totals, and the list of what came in with its counts. The
-- Session button cycles the list between this session, all time and this zone. Made from the game's own window and scroll
-- list templates, the same way the Track window is.

local Window = {}
Gathering.Window = Window

local WIDTH, HEIGHT = 380, 400 -- the width is the drawers' width, the height is only used when the window floats
local ROW_HEIGHT = 20
local VIEWS = { "session", "all", "zone" }
local VIEW_TEXT = { session = "This session", all = "All time", zone = "This zone" }

local frame, scrollBox, kindButtons, viewButton, statLine
local refreshQueued = false

local function Kind()
    local id = Gathering.db and Gathering.db.kind
    if not (id and Gathering.kinds[id] and Gathering:KindOn(id)) then id = Gathering:ActiveKinds()[1] end
    return id, id and Gathering.kinds[id]
end

---------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------
local function InitRow(row, data)
    if not row.gggName then
        row.gggName = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.gggName:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.gggName:SetPoint("RIGHT", row, "RIGHT", -60, 0)
        row.gggName:SetJustifyH("LEFT")
        row.gggName:SetWordWrap(false)
        row.gggCount = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.gggCount:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.gggCount:SetJustifyH("RIGHT")
    end
    row.gggName:SetText(data.name)
    -- A name on the watch list is light green, the rest are gold.
    if Gathering.db.watch[data.name:lower()] then
        row.gggName:SetTextColor(0.55, 1, 0.55)
    else
        row.gggName:SetTextColor(1, 0.82, 0)
    end
    row.gggCount:SetText(tostring(data.count))
end

---------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------
function Window:Draw()
    if not (frame and frame:IsShown()) then return end
    local id, kind = Kind()
    local view = Gathering.db.view or "session"
    if not id then
        scrollBox:SetDataProvider(CreateDataProvider({}))
        statLine:SetText("Every kind is switched off for this character. /ggg gather kinds")
        return
    end
    local rows, total = Gathering:Rows(id, view)
    scrollBox:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    for _, button in ipairs(kindButtons) do button:SetEnabled(button.kindID ~= id) end
    viewButton:SetText(VIEW_TEXT[view] or view)
    local text = ("%d gathered, %d kinds"):format(total, #rows)
    -- A module that extends the kind adds its own line (Fishing: casts and catches).
    if kind and kind.stat then
        local ok, extra = pcall(kind.stat, view)
        if ok and type(extra) == "string" and extra ~= "" then text = text .. "\n" .. extra end
    end
    statLine:SetText(text)
    if frame.SetTitle then frame:SetTitle("Gathering: " .. (kind and kind.title or "?")) end
end

-- New loot can come many times a second, so redraws are batched.
function Window:Refresh()
    if not (frame and frame:IsShown()) or refreshQueued then return end
    if kindButtons then Window:MakeKindButtons() end
    refreshQueued = true
    C_Timer.After(0.3, function()
        refreshQueued = false
        Window:Draw()
    end)
end

-- The buttons of the kinds, in the order they were registered. A kind registered later (Fishing) gets one when the window
-- is next built or shown.
function Window:MakeKindButtons()
    local active = Gathering:ActiveKinds()
    local count = #active
    local gap = 4
    local width = math.floor((WIDTH - 24 - gap * (count - 1)) / math.max(1, count))
    for index = count + 1, #kindButtons do kindButtons[index]:Hide() end
    for index, id in ipairs(active) do
        local button = kindButtons[index]
        if not button then
            button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
            button:SetScript("OnClick", function(self)
                Gathering.db.kind = self.kindID
                Window:Draw()
            end)
            kindButtons[index] = button
        end
        button.kindID = id
        button:SetSize(width, 22)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", 12 + (index - 1) * (width + gap), -34)
        button:SetText(Gathering.kinds[id].title)
        button:Show()
    end
end

local function Build()
    frame = CreateFrame("Frame", "GGGUIManagerGatheringFrame", UIParent, "ButtonFrameTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:Hide()
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
    if frame.SetTitle then frame:SetTitle("Gathering") elseif frame.TitleText then frame.TitleText:SetText("Gathering") end
    if frame.TopTileStreaks then frame.TopTileStreaks:Hide() end
    local close = frame.CloseButton or _G["GGGUIManagerGatheringFrameCloseButton"]
    if close then close:SetScript("OnClick", function() frame:Hide() end) end
    local inset = frame.Inset or frame
    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 11, -92)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 36)
    end

    kindButtons = {}
    Window:MakeKindButtons()

    statLine = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statLine:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -62)
    statLine:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    statLine:SetJustifyH("LEFT")
    statLine:SetJustifyV("TOP")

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

    -- The buttons along the bottom.
    local half = math.floor((WIDTH - 24 - 6) / 2)
    viewButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    viewButton:SetSize(half, 22)
    viewButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 8)
    viewButton:SetScript("OnClick", function()
        local current = Gathering.db.view or "session"
        for index, name in ipairs(VIEWS) do
            if name == current then
                Gathering.db.view = VIEWS[index % #VIEWS + 1]
                break
            end
        end
        Window:Draw()
    end)
    viewButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("What the list counts", 1, 0.82, 0)
        GameTooltip:AddLine("Click to change between this session, all time and the zone you are in.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    viewButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clear:SetSize(half, 22)
    clear:SetPoint("LEFT", viewButton, "RIGHT", 6, 0)
    clear:SetText("Clear session")
    clear:SetScript("OnClick", function()
        local id = Kind()
        if id then Gathering:ClearSession(id) end
        Window:Draw()
    end)

    frame:SetScript("OnShow", function()
        Window:MakeKindButtons()
        Window:Draw()
    end)
    tinsert(UISpecialFrames, "GGGUIManagerGatheringFrame")
end

function Window:GetFrame()
    if not frame then
        local ok, err = pcall(Build)
        if not ok then
            frame = nil
            print(ns.PREFIX .. "could not make the gathering window: " .. tostring(err))
            return nil
        end
    end
    return frame
end

-- Called once by the Drawers module when the window becomes a drawer tab: the drawer places and sizes it.
function Window:Dock(docked)
    docked:SetMovable(false)
    docked:SetClampedToScreen(false)
    local close = docked.CloseButton or _G["GGGUIManagerGatheringFrameCloseButton"]
    if close then close:Hide() end
    for index = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[index] == "GGGUIManagerGatheringFrame" then table.remove(UISpecialFrames, index) end
    end
end

-- Opens or closes the window. kindID, when given, is the kind it shows.
function Window:Toggle(kindID)
    if kindID and Gathering.kinds[kindID] then Gathering.db.kind = kindID end
    if ns.Drawers and ns.Drawers:Has("gathering") then
        ns.Drawers:ToggleTab("gathering")
        return
    end
    local shown = self:GetFrame()
    if shown then shown:SetShown(not shown:IsShown()) end
end
