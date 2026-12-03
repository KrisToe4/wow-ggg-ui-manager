local addonName, ns = ...
local Layout = ns.Layout

-- The grid drawn over the screen, for looking at the layout. Plain textures, no mouse, so clicks go through. Each cell is
-- tinted by its zone: white for the centre, yellow for the tier 1 ring, grey for the drawer columns and a light tone for
-- the free cells of each quadrant. Cells that are reserved take a colour of their owner with the owner's name, and cells
-- where a survey found a component take the same colour, less strong. The red lines cross at 0,0.

local Overlay = {}
Layout.Overlay = Overlay

local COLS, ROWS = Layout.COLS, Layout.ROWS
local frame
local cellTextures, cellLabels, ownerLabels, lines = {}, {}, {}, {}

local ZONE_COLOURS = {
    centre = { 1, 1, 1, 0.14 },
    tier1 = { 1, 0.9, 0.35, 0.2 },
    drawer = { 0.5, 0.5, 0.55, 0.22 },
}
local QUADRANT_COLOURS = {
    ["top left"] = { 0.3, 0.85, 0.65, 0.16 }, ["top right"] = { 0.6, 0.55, 0.95, 0.16 },
    ["bottom left"] = { 0.95, 0.55, 0.3, 0.16 }, ["bottom right"] = { 0.35, 0.6, 0.95, 0.16 },
}
local OWNER_PALETTE = {
    { 0.25, 0.8, 0.45 }, { 0.9, 0.35, 0.35 }, { 0.35, 0.6, 1 }, { 0.95, 0.65, 0.2 }, { 0.75, 0.45, 0.95 },
    { 0.3, 0.85, 0.85 }, { 0.95, 0.5, 0.75 }, { 0.7, 0.75, 0.3 },
}
local ownerColour, ownerCount = {}, 0

local function ColourOf(owner)
    if not ownerColour[owner] then
        ownerCount = ownerCount + 1
        ownerColour[owner] = OWNER_PALETTE[(ownerCount - 1) % #OWNER_PALETTE + 1]
    end
    return ownerColour[owner]
end

local function Build()
    frame = CreateFrame("Frame", "GGGUIManagerLayoutGrid", UIParent)
    frame:SetAllPoints(UIParent)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:Hide()
    for r = 1, ROWS do
        for c = 1, COLS do
            local key = Layout.Key(c, r)
            local texture = frame:CreateTexture(nil, "BACKGROUND")
            cellTextures[key] = texture
            local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetTextColor(1, 1, 1, 0.9)
            cellLabels[key] = label
            local owner = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            ownerLabels[key] = owner
        end
    end
    for index = 1, (COLS - 1) + (ROWS - 1) do
        lines[index] = frame:CreateTexture(nil, "ARTWORK")
    end
    frame:SetScript("OnShow", function() Overlay:Refresh() end)
    frame:SetScript("OnSizeChanged", function() Overlay:Refresh() end)
end

function Overlay:Refresh()
    if not frame then return end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local cw, ch = width / COLS, height / ROWS
    local observed = Layout.Survey and Layout.Survey.observed or {}
    for r = 1, ROWS do
        for c = 1, COLS do
            local key = Layout.Key(c, r)
            local zone = Layout.Zone(c, r)
            local colour = ZONE_COLOURS[zone] or QUADRANT_COLOURS[Layout.Quadrant(c, r)]
            local texture = cellTextures[key]
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", frame, "TOPLEFT", (c - 1) * cw, -(r - 1) * ch)
            texture:SetSize(cw, ch)
            texture:SetColorTexture(colour[1], colour[2], colour[3], colour[4])
            local label = cellLabels[key]
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", frame, "TOPLEFT", (c - 1) * cw + 4, -(r - 1) * ch - 3)
            label:SetText(Layout.ColName(c) .. "," .. Layout.RowName(r))
            local owner = ownerLabels[key]
            owner:ClearAllPoints()
            owner:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", (c - 1) * cw + 4, -r * ch + 4)
            owner:SetText("")
            local held = Layout.reserved[key]
            if held then
                local o = ColourOf(held.owner)
                texture:SetColorTexture(o[1], o[2], o[3], 0.5)
                owner:SetText(held.id)
                owner:SetTextColor(1, 1, 1)
            end
        end
    end
    -- what a survey found where nothing is reserved
    for _, found in pairs(observed) do
        local o = ColourOf(found.owner)
        for key, share in pairs(found.cells) do
            if not Layout.reserved[key] and cellTextures[key] then
                cellTextures[key]:SetColorTexture(o[1], o[2], o[3], 0.25 + 0.25 * math.min(1, share))
                ownerLabels[key]:SetText(found.id)
                ownerLabels[key]:SetTextColor(1, 1, 1)
            end
        end
    end
    local index = 0
    for i = 1, COLS - 1 do
        index = index + 1
        local line = lines[index]
        local middle = i == COLS / 2
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", frame, "TOPLEFT", i * cw - (middle and 2 or 1), 0)
        line:SetSize(middle and 4 or 2, height)
        if middle then line:SetColorTexture(0.9, 0.15, 0.15, 0.9) else line:SetColorTexture(1, 1, 1, 0.35) end
    end
    for j = 1, ROWS - 1 do
        index = index + 1
        local line = lines[index]
        local middle = j == ROWS / 2
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(j * ch) + (middle and 2 or 1))
        line:SetSize(width, middle and 4 or 2)
        if middle then line:SetColorTexture(0.9, 0.15, 0.15, 0.9) else line:SetColorTexture(1, 1, 1, 0.35) end
    end
end

function Overlay:Toggle()
    if not frame then Build() end
    if frame:IsShown() then
        frame:Hide()
        print(ns.PREFIX .. "layout: the grid is hidden.")
    else
        frame:Show()
        print(ns.PREFIX .. "layout: the grid is showing. White is the centre, yellow the tier 1 ring, grey the drawers.")
    end
end

function Overlay:Redraw()
    if frame and frame:IsShown() then self:Refresh() end
end
