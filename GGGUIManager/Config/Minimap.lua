local addonName, ns = ...

-- The minimap button: click it to open the settings window. It sits on the edge of the minimap and can be dragged
-- around it. It is built the way the LibDBIcon addon library builds its buttons, size, border and name included, so the
-- addons that gather minimap buttons into a tray (OneForAll's "Collect minimap buttons", for one) pick it up with the
-- others. That collector looks for frames on the minimap whose name starts with "LibDBIcon10_".
--
-- It can be hidden in the settings window (General). Where it sits is kept as an angle around the minimap.

local Button = {}
ns.MinimapButton = Button

local NAME = "LibDBIcon10_GGGUIManager"
local ICON = "Interface\\Icons\\INV_Misc_Gear_01"

local button

local function Settings()
    return ns.db and ns.db.config and ns.db.config.minimap
end

-- Puts the button on the edge of the minimap at its saved angle.
local function UpdatePosition()
    if not button then return end
    local settings = Settings()
    local angle = math.rad(settings and settings.angle or 215)
    local radius = (Minimap:GetWidth() or 140) / 2 + 5
    button:ClearAllPoints() -- a collector can replace this while it holds the button, which is fine
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- While the button is being dragged: it follows the cursor around the minimap.
local function Dragging()
    local centreX, centreY = Minimap:GetCenter()
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not centreX then return end
    local settings = Settings()
    if settings then
        settings.angle = math.deg(math.atan2(cursorY / scale - centreY, cursorX / scale - centreX))
    end
    UpdatePosition()
end

local function ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("GGG UI Manager", 1, 0.41, 0.71)
    GameTooltip:AddLine("Click: open the settings", 1, 1, 1)
    GameTooltip:AddLine("Drag: move around the minimap", 0.75, 0.75, 0.75)
    GameTooltip:Show()
end

local function Create()
    if button then return end
    button = CreateFrame("Button", NAME, Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("AnyUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- The same layers a LibDBIcon button has: a dark disc, the icon and the round border.
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    icon:SetPoint("TOPLEFT", 7, -6)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function()
        if ns.Config then ns.Config:Toggle() end
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", Dragging)
        GameTooltip:Hide()
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    UpdatePosition()
end

-- Shows or hides the button as the setting says.
function Button:Refresh()
    if not button then return end
    local settings = Settings()
    button:SetShown(not (settings and settings.hide))
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    local ok, err = pcall(function()
        Create()
        Button:Refresh()
    end)
    if not ok then print(ns.PREFIX .. "the minimap button failed: " .. tostring(err)) end
end)
