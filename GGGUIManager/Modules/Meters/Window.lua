local addonName, ns = ...
local Meters = ns.Meters

-- The Meters tab: the damage meter above, the threat list below, and a divider between them that you drag. The bars are
-- plain status bars. Amounts from the game can be secret in combat, so they go straight to the bars and the text.

local Window = {}
Meters.Window = Window

local ROW = 20
local PAD = 10
local HEADER = 30
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local MAX_DAMAGE_ROWS, MAX_THREAT_ROWS = 25, 12

local container, damageHeader, typeButton, sessionButton, resetButton, damageNote, divider, threatHeader, threatNote
local damageRows, threatRows = {}, {}
local damageLimit, threatLimit = 8, 4
local resetArmed = false

local function Texture(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(r, g, b, a)
    return texture
end

local function ClassColour(class)
    local colour = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if colour then return colour.r, colour.g, colour.b end
    return 0.6, 0.6, 0.6
end

---------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------
local function MakeRow(parent, index, withIcon)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW - 2)
    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetStatusBarTexture(BAR_TEXTURE)
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetValue(0)
    row.back = Texture(row.bar, "BACKGROUND", 1, 1, 1, 0.08)
    row.back:SetAllPoints()
    if withIcon then
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ROW - 2, ROW - 2)
        row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 2, 0)
    else
        row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    end
    row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.rank = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.rank:SetPoint("LEFT", row.bar, "LEFT", 3, 0)
    row.name = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.bar, "LEFT", 3, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.value = row.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.value:SetPoint("RIGHT", row.bar, "RIGHT", -3, 0)
    row.value:SetJustifyH("RIGHT")
    row.name:SetPoint("RIGHT", row.value, "LEFT", -4, 0)
    row:Hide()
    return row
end

local function Place(rows, parent, top, count)
    for index, row in ipairs(rows) do
        row:ClearAllPoints()
        if index <= count then
            row:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, top - (index - 1) * ROW)
            row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -PAD, top - (index - 1) * ROW)
        else
            row:Hide()
        end
    end
end

---------------------------------------------------------------------
-- The damage part
---------------------------------------------------------------------
function Window:DrawDamage()
    if not container then return end
    typeButton:SetText(Meters.Damage:TypeName())
    sessionButton:SetText(Meters.Damage:SessionName())
    local rows, max, problem = Meters.Damage:Read(damageLimit)
    if not rows then
        damageNote:SetText(problem or "")
        damageNote:Show()
        for _, row in ipairs(damageRows) do row:Hide() end
        return
    end
    damageNote:SetShown(#rows == 0)
    if #rows == 0 then damageNote:SetText("Nothing recorded yet.") end
    for index, row in ipairs(damageRows) do
        local data = rows[index]
        if data and index <= damageLimit then
            row:Show()
            local r, g, b = ClassColour(data.class)
            row.bar:SetStatusBarColor(r, g, b, data.isMe and 1 or 0.8)
            if not pcall(row.bar.SetMinMaxValues, row.bar, 0, max) then row.bar:SetMinMaxValues(0, 1) end
            if not pcall(row.bar.SetValue, row.bar, data.amount) then row.bar:SetValue(0) end
            row.rank:SetText(data.rank .. ".")
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", row.bar, "LEFT", 22, 0)
            row.name:SetPoint("RIGHT", row.value, "LEFT", -4, 0)
            if not pcall(row.name.SetText, row.name, data.name) then row.name:SetText("?") end
            if not pcall(row.value.SetText, row.value, data.text) then row.value:SetText("") end
            if data.icon then pcall(row.icon.SetTexture, row.icon, data.icon) else row.icon:SetTexture(nil) end
        else
            row:Hide()
        end
    end
end

---------------------------------------------------------------------
-- The threat part
---------------------------------------------------------------------
local function PercentColour(scaled)
    if scaled >= 95 then return 1, 0.2, 0.2 end
    if scaled >= 85 then return 1, 0.55, 0.1 end
    if scaled >= 70 then return 1, 0.9, 0.2 end
    return 0.9, 0.9, 0.9
end

function Window:DrawThreat()
    if not container then return end
    local threat = Meters.Threat
    local entries = threat.entries
    if threat.targetName then
        threatHeader:SetText("Threat on |cffffffff" .. threat.targetName .. "|r")
    else
        threatHeader:SetText("Threat")
    end
    threatNote:SetShown(#entries == 0)
    if #entries == 0 then
        threatNote:SetText("Target an enemy to see who has its attention.")
    end
    for index, row in ipairs(threatRows) do
        local data = entries[index]
        if data and index <= threatLimit then
            row:Show()
            local r, g, b = ClassColour(data.class)
            row.bar:SetStatusBarColor(r, g, b, data.unit == "player" and 1 or 0.75)
            row.bar:SetMinMaxValues(0, 100)
            row.bar:SetValue(data.scaled or 0)
            row.rank:SetText(index .. ".")
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", row.bar, "LEFT", 22, 0)
            row.name:SetPoint("RIGHT", row.value, "LEFT", -4, 0)
            row.name:SetText((data.isTanking and "|cffff5555[T]|r " or "") .. data.name)
            if data.scaled then
                local pr, pg, pb = PercentColour(data.scaled)
                row.value:SetTextColor(pr, pg, pb)
                row.value:SetText(math.floor(data.scaled + 0.5) .. "%")
            else
                row.value:SetTextColor(0.6, 0.6, 0.6)
                row.value:SetText(data.restricted and "hidden" or "-")
            end
        else
            row:Hide()
        end
    end
end

---------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------
function Window:Layout()
    if not container then return end
    local height = container:GetHeight()
    if not height or height < 100 then return end
    local body = height - HEADER - PAD
    local split = math.min(0.8, math.max(0.25, Meters.db.split or 0.6))
    local damageHeight = math.floor(body * split)
    local threatTop = HEADER + damageHeight + 10 -- below the divider

    -- damage: a header line of buttons, then rows
    damageHeader:ClearAllPoints()
    damageHeader:SetPoint("TOPLEFT", container, "TOPLEFT", PAD, -HEADER)
    damageHeader:SetPoint("TOPRIGHT", container, "TOPRIGHT", -PAD, -HEADER)
    damageLimit = math.max(1, math.min(MAX_DAMAGE_ROWS, math.floor((damageHeight - 28) / ROW)))
    Place(damageRows, container, -(HEADER + 28), damageLimit)

    divider:ClearAllPoints()
    divider:SetPoint("TOPLEFT", container, "TOPLEFT", PAD, -(HEADER + damageHeight + 2))
    divider:SetPoint("TOPRIGHT", container, "TOPRIGHT", -PAD, -(HEADER + damageHeight + 2))

    threatHeader:ClearAllPoints()
    threatHeader:SetPoint("TOPLEFT", container, "TOPLEFT", PAD + 2, -(threatTop + 2))
    threatHeader:SetPoint("TOPRIGHT", container, "TOPRIGHT", -PAD, -(threatTop + 2))
    threatLimit = math.max(1, math.min(MAX_THREAT_ROWS, math.floor((height - threatTop - 26 - PAD) / ROW)))
    Place(threatRows, container, -(threatTop + 22), threatLimit)

    damageNote:ClearAllPoints()
    damageNote:SetPoint("TOPLEFT", container, "TOPLEFT", PAD + 4, -(HEADER + 36))
    damageNote:SetPoint("TOPRIGHT", container, "TOPRIGHT", -PAD - 4, -(HEADER + 36))
    threatNote:ClearAllPoints()
    threatNote:SetPoint("TOPLEFT", container, "TOPLEFT", PAD + 4, -(threatTop + 26))
    threatNote:SetPoint("TOPRIGHT", container, "TOPRIGHT", -PAD - 4, -(threatTop + 26))
    self:DrawDamage()
    self:DrawThreat()
end

function Window:IsShown()
    return container ~= nil and container:IsVisible()
end

---------------------------------------------------------------------
-- Building
---------------------------------------------------------------------
local function TypeMenu(owner)
    local function Pick(key) Meters.Damage:SetType(key) end
    if _G.MenuUtil and MenuUtil.CreateContextMenu then
        local ok = pcall(MenuUtil.CreateContextMenu, owner, function(_, root)
            for _, info in ipairs(Meters.Damage.TYPES) do
                local key = info[1]
                root:CreateRadio(info[2], function() return (Meters.db.damageType or "DamageDone") == key end, function() Pick(key) end)
            end
        end)
        if ok then return end
    end
    -- no menu in this client: step to the next type
    local types = Meters.Damage.TYPES
    Pick(types[(Meters.Damage:TypeIndex() % #types) + 1][1])
end

function Window:Build()
    if container then return container end
    container = CreateFrame("Frame", "GGGUIManagerMetersFrame", UIParent)
    container:SetSize(380, 500)
    container:SetFrameStrata("MEDIUM")
    container:Hide()
    Texture(container, "BACKGROUND", 0.03, 0.03, 0.05, 0.92):SetAllPoints()
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = Texture(container, "BORDER", 0.45, 0.4, 0.25, 0.9)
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
    title:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -8)
    title:SetText("Battle Report")

    -- damage header: type, session, reset
    damageHeader = CreateFrame("Frame", nil, container)
    damageHeader:SetHeight(24)
    typeButton = CreateFrame("Button", nil, damageHeader, "UIPanelButtonTemplate")
    typeButton:SetSize(170, 22)
    typeButton:SetPoint("LEFT", damageHeader, "LEFT", 0, 0)
    typeButton:SetScript("OnClick", function(self) TypeMenu(self) end)
    typeButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("What the meter shows", 1, 0.82, 0)
        GameTooltip:AddLine("Click to pick damage, DPS, healing, HPS, absorbs, interrupts, dispels, damage taken, avoidable damage taken, deaths or enemy damage taken.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    typeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    sessionButton = CreateFrame("Button", nil, damageHeader, "UIPanelButtonTemplate")
    sessionButton:SetSize(80, 22)
    sessionButton:SetPoint("LEFT", typeButton, "RIGHT", 4, 0)
    sessionButton:SetScript("OnClick", function()
        Meters.db.session = Meters.db.session == "overall" and "current" or "overall"
        Meters:MarkDamage()
    end)
    sessionButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Session", 1, 0.82, 0)
        GameTooltip:AddLine("Switches between the fight you are in (or the last one) and everything since the last reset.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    sessionButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    resetButton = CreateFrame("Button", nil, damageHeader, "UIPanelButtonTemplate")
    resetButton:SetSize(60, 22)
    resetButton:SetPoint("RIGHT", damageHeader, "RIGHT", 0, 0)
    resetButton:SetText("Reset")
    resetButton:SetScript("OnClick", function(self)
        if InCombatLockdown() then return end
        if not resetArmed then
            resetArmed = true
            self:SetText("Sure?")
            C_Timer.After(3, function() resetArmed = false; self:SetText("Reset") end)
        else
            resetArmed = false
            self:SetText("Reset")
            if C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then pcall(C_DamageMeter.ResetAllCombatSessions) end
            Meters:MarkDamage()
        end
    end)
    resetButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Reset", 1, 0.82, 0)
        GameTooltip:AddLine("Clears the game's damage meter data for every session. Click twice.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    resetButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    for index = 1, MAX_DAMAGE_ROWS do damageRows[index] = MakeRow(container, index, true) end
    damageNote = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    damageNote:SetJustifyH("LEFT")
    damageNote:SetJustifyV("TOP")

    -- the divider, dragged up and down
    divider = CreateFrame("Button", nil, container)
    divider:SetHeight(8)
    local line = Texture(divider, "ARTWORK", 0.45, 0.4, 0.25, 0.7)
    line:SetPoint("LEFT")
    line:SetPoint("RIGHT")
    line:SetHeight(2)
    divider:SetScript("OnMouseDown", function(self)
        self:SetScript("OnUpdate", function()
            local _, cursor = GetCursorPosition()
            local top = container:GetTop()
            if not top then return end
            local y = top - cursor / container:GetEffectiveScale()
            local body = container:GetHeight() - HEADER - PAD
            Meters.db.split = math.min(0.8, math.max(0.25, (y - HEADER) / body))
            Window:Layout()
        end)
    end)
    divider:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    divider:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Drag to resize the two meters", 1, 1, 1)
        GameTooltip:Show()
    end)
    divider:SetScript("OnLeave", function() GameTooltip:Hide() end)

    threatHeader = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    threatHeader:SetJustifyH("LEFT")
    for index = 1, MAX_THREAT_ROWS do threatRows[index] = MakeRow(container, index, false) end
    threatNote = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    threatNote:SetJustifyH("LEFT")
    threatNote:SetJustifyV("TOP")

    container:SetScript("OnSizeChanged", function() Window:Layout() end)
    container:SetScript("OnShow", function()
        Meters:MarkDamage()
        Meters:MarkThreat()
        Window:Layout()
    end)
    Window:Layout()
    return container
end
