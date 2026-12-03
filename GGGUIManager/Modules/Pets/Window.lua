local addonName, ns = ...
local Pets = ns.Pets

-- The pet window: a search box, a family button, a button for pets you can tame at your level, the list of matching pets
-- and, under it, the details of the pet you click. At the bottom is a box holding the address of the source's page for
-- the pet's family, to copy with Ctrl+C and paste into a browser, and the credit for where the data comes from. It is
-- made from the game's own scroll list and button templates and lives in the right-hand drawer.

local Window = {}
Pets.Window = Window

local WIDTH, HEIGHT = 380, 580 -- the width is the drawers' width, the height is only used when the window floats
local ROW_HEIGHT = 34
local DETAIL_HEIGHT = 124
Window.WIDTH, Window.HEIGHT = WIDTH, HEIGHT

local container, searchBox, scrollBox, familyButton, tameButton, detail, linkBox, countText
local floating -- the frame when the drawers are not running
local familyIndex = 0 -- 0 is all families
local selected
local linkText = ""

local function Rarity(pet)
    return Pets.RARITY[pet.rarity] or Pets.RARITY.N
end

local function Line(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(r, g, b, a)
    return texture
end

---------------------------------------------------------------------
-- The link box
---------------------------------------------------------------------
local function SetLink(text)
    linkText = text
    if linkBox then
        linkBox:SetText(text)
        linkBox:SetCursorPosition(0)
    end
end

---------------------------------------------------------------------
-- Rows and details
---------------------------------------------------------------------
local function OnRowClick(self)
    if not self.data then return end
    selected = self.data
    Window:Redraw()
    Window:ShowDetail()
end

local function InitRow(row, pet)
    if not row.gggName then
        row.gggName = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.gggName:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
        row.gggName:SetPoint("RIGHT", row, "RIGHT", -70, 0)
        row.gggName:SetJustifyH("LEFT")
        row.gggName:SetWordWrap(false)
        row.gggLevel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.gggLevel:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -5)
        row.gggLevel:SetJustifyH("RIGHT")
        row.gggInfo = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.gggInfo:SetPoint("TOPLEFT", row.gggName, "BOTTOMLEFT", 0, -2)
        row.gggInfo:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.gggInfo:SetJustifyH("LEFT")
        row.gggInfo:SetWordWrap(false)
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        highlight:SetBlendMode("ADD")
        highlight:SetAllPoints()
        row.gggSelected = row:CreateTexture(nil, "BACKGROUND")
        row.gggSelected:SetAllPoints()
        row.gggSelected:SetColorTexture(1, 0.82, 0, 0.30)
        row:RegisterForClicks("LeftButtonUp")
        row:SetScript("OnClick", OnRowClick)
    end
    row.data = pet
    local rarity = Rarity(pet)
    row.gggName:SetText(pet.name)
    row.gggName:SetTextColor(rarity.r, rarity.g, rarity.b)
    row.gggLevel:SetText("Lv " .. pet.level)
    row.gggInfo:SetText(pet.family.name .. "  -  " .. pet.zone)
    row.gggSelected:SetShown(pet == selected)
end

function Window:Redraw()
    if scrollBox then scrollBox:ForEachFrame(function(row, pet) InitRow(row, pet) end) end
end

function Window:ShowDetail()
    if not detail then return end
    local pet = selected
    if not pet then
        detail:SetText("Click a pet to see its details.\n\nThe pets you can tame at your level are the ones whose lowest level is not above yours. Use the Tameable button to show only those.")
        return
    end
    local family = pet.family
    local rarity = Rarity(pet)
    local lines = {
        ("|cffffd100%s|r  %s, level %s"):format(pet.name, rarity.name, pet.level),
        ("Family: %s (%s, damage modifier %s)"):format(family.name, family.role, family.modifier),
        ("Eats: %s     Attack speed: %s"):format(pet.diet ~= "" and pet.diet or family.diet,
            tonumber(pet.speed) and (pet.speed .. "s") or "not listed"),
        ("Skin: %s"):format(pet.skin ~= "" and pet.skin or "not listed"),
        ("Found in: %s"):format(pet.zone),
        ("Knows: %s"):format(pet.abilities ~= "" and pet.abilities or "nothing listed"),
        ("Family ability: %s     NPC id: %s"):format(family.ability, pet.npc),
    }
    detail:SetText(table.concat(lines, "\n"))
    SetLink(family.url)
end

---------------------------------------------------------------------
-- Searching
---------------------------------------------------------------------
function Window:Apply()
    if not scrollBox then return end
    local families = Pets:Families()
    local family = familyIndex > 0 and families[familyIndex] or nil
    local maxLevel = Pets.db and Pets.db.tameable and UnitLevel("player") or nil
    local results = Pets:Query(searchBox:GetText(), family, maxLevel)
    scrollBox:SetDataProvider(CreateDataProvider(results))
    familyButton:SetText(family and family.name or "All families")
    tameButton:SetText(maxLevel and ("Tameable at " .. maxLevel) or "Any level")
    countText:SetText(("%d of %d pets"):format(#results, Pets:Count()))
end

function Window:SetSearch(text)
    self:Build()
    searchBox:SetText(text or "")
    self:Apply()
end

function Window:IsOpen()
    return container ~= nil and container:IsShown()
end

---------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------
function Window:Build()
    if container then return container end
    container = CreateFrame("Frame", "GGGUIManagerPetsFrame", UIParent)
    container:SetSize(WIDTH, HEIGHT)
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
    title:SetText("Hunter pets")
    countText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    countText:SetPoint("TOPRIGHT", container, "TOPRIGHT", -12, -14)
    local credit = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    credit:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    credit:SetPoint("RIGHT", container, "RIGHT", -12, 0)
    credit:SetJustifyH("LEFT")
    credit:SetText("Data from Beastmaster (beastmaster.io), built on Wowhead and Petopia.")

    searchBox = CreateFrame("EditBox", nil, container, "InputBoxTemplate")
    searchBox:SetSize(140, 22)
    searchBox:SetPoint("TOPLEFT", container, "TOPLEFT", 18, -52)
    searchBox:SetAutoFocus(false)
    searchBox:SetMaxLetters(40)
    searchBox:SetScript("OnTextChanged", function(_, user) if user then Window:Apply() end end)
    searchBox:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() Window:Apply() end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    familyButton = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
    familyButton:SetSize(110, 22)
    familyButton:SetPoint("LEFT", searchBox, "RIGHT", 8, 0)
    familyButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    familyButton:SetScript("OnClick", function(_, mouse)
        local count = #Pets:Families()
        if mouse == "RightButton" then
            familyIndex = (familyIndex - 1) % (count + 1)
        else
            familyIndex = (familyIndex + 1) % (count + 1)
        end
        Window:Apply()
    end)
    familyButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Family", 1, 0.82, 0)
        GameTooltip:AddLine("Click for the next family, right-click for the one before.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    familyButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    tameButton = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
    tameButton:SetSize(90, 22)
    tameButton:SetPoint("LEFT", familyButton, "RIGHT", 4, 0)
    tameButton:SetScript("OnClick", function()
        Pets.db.tameable = not Pets.db.tameable
        Window:Apply()
    end)
    tameButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Tameable", 1, 0.82, 0)
        GameTooltip:AddLine("Show only the pets whose lowest level is not above your own.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tameButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The list.
    scrollBox = CreateFrame("Frame", nil, container, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", container, "TOPLEFT", 8, -82)
    scrollBox:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -26, DETAIL_HEIGHT + 52)
    local scrollBar = CreateFrame("EventFrame", nil, container, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 5, -3)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 5, 3)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

    local divider = Line(container, "ARTWORK", 0.45, 0.4, 0.25, 0.9)
    divider:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 6, DETAIL_HEIGHT + 48)
    divider:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -6, DETAIL_HEIGHT + 48)
    divider:SetHeight(1)

    -- The details of the chosen pet.
    detail = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail:SetPoint("TOPLEFT", container, "BOTTOMLEFT", 14, DETAIL_HEIGHT + 44)
    detail:SetPoint("RIGHT", container, "RIGHT", -14, 0)
    detail:SetHeight(DETAIL_HEIGHT)
    detail:SetJustifyH("LEFT")
    detail:SetJustifyV("TOP")
    detail:SetSpacing(2)

    -- The address to copy.
    local source = Pets:Source()
    linkText = source and source.url or ""
    local linkLabel = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    linkLabel:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 14, 34)
    linkLabel:SetText("Page address. Click the box, press Ctrl+C, then paste it into your browser:")
    linkBox = CreateFrame("EditBox", nil, container, "InputBoxTemplate")
    linkBox:SetSize(WIDTH - 130, 22)
    linkBox:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 18, 8)
    linkBox:SetAutoFocus(false)
    linkBox:SetMaxLetters(300)
    linkBox:SetText(linkText)
    linkBox:SetCursorPosition(0)
    -- Read only: anything typed is put back.
    linkBox:SetScript("OnTextChanged", function(self, user)
        if user then
            self:SetText(linkText)
            self:HighlightText()
        end
    end)
    linkBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    linkBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    linkBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    local homeButton = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
    homeButton:SetSize(96, 22)
    homeButton:SetPoint("LEFT", linkBox, "RIGHT", 6, 0)
    homeButton:SetText("Site address")
    homeButton:SetScript("OnClick", function() SetLink(source and source.url or "") end)
    homeButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Beastmaster", 1, 0.82, 0)
        GameTooltip:AddLine("Put the address of the whole Forever section in the box. Clicking a pet puts its family's page there.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    homeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    container:SetScript("OnShow", function() Window:Apply() end)
    Window:ShowDetail()
    Window:Apply()
    return container
end

-- Used when the drawers are not running: the window floats in the middle of the screen and closes with the same command.
function Window:ToggleFloating(search)
    local frame = self:Build()
    if not floating then
        floating = true
        frame:SetParent(UIParent)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        frame:SetClampedToScreen(true)
    end
    if search then
        self:SetSearch(search)
        frame:Show()
    else
        frame:SetShown(not frame:IsShown())
    end
end
