local addonName, ns = ...

-- Party member: one round, clickable member of the arc. A round portrait in the middle, a health ring around it,
-- a thinner power ring inside that, the name under it, the level in a corner, and up to three debuff icons above.
-- The rings are ordinary status bars cut to a ring shape with a mask texture, so they fill from the bottom
-- upward like a liquid. They are given the health and power values untouched, which keeps them working when the
-- game hides those numbers as secret values (the same as the target frames, D-013).
--
-- The whole member is a secure unit button: left-click targets the member and right-click opens the unit menu,
-- both in combat. A secure unit watch shows it only while the member exists, also in combat.

local Party = ns.Party

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local MAX_AURAS = 3
local AURA_SIZE = 16
local DEFAULT_COLOUR = { 0.1, 0.75, 0.2 }

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function ClassColour(unit)
    local ok, isPlayer = pcall(UnitIsPlayer, unit)
    if ok and Readable(isPlayer) and isPlayer then
        local okClass, _, token = pcall(UnitClass, unit)
        if okClass and Readable(token) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token] then
            local c = RAID_CLASS_COLORS[token]
            return { c.r, c.g, c.b }
        end
    end
    return DEFAULT_COLOUR
end

-- A mask texture shaped like `shape` ("Disc" or "Ring") laid over the whole of `frame`, applied to each region given.
local function AddMask(frame, shape, ...)
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(Party.TEXTURES .. shape, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(frame)
    for _, region in ipairs({ ... }) do region:AddMaskTexture(mask) end
    return mask
end

-- A ring-shaped status bar of `size` pixels, centred in `parent`.
local function CreateRingBar(parent, size)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(size, size)
    bar:SetPoint("CENTER", parent, "CENTER")
    bar:SetOrientation("VERTICAL")
    bar:SetStatusBarTexture(BAR_TEXTURE)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.08, 0.08, 0.08, 0.85)
    AddMask(bar, "Ring", back, bar:GetStatusBarTexture())
    return bar
end

function Party.CreateMember(container, unit)
    local size = Party.SIZE
    local member = CreateFrame("Button", "GGGUIManagerParty" .. unit:gsub("^%l", string.upper), container,
        "SecureUnitButtonTemplate")
    member:SetSize(size, size)
    member:SetAttribute("unit", unit)
    member:SetAttribute("*type1", "target")
    member:SetAttribute("*type2", "togglemenu")
    member:SetAttribute("useOnKeyDown", false) -- the clicks are registered on release (D-018)
    member:RegisterForClicks("AnyUp")
    member.unit = unit

    -- Soft glows around the outside: white for the current target, and a colour for a debuff you can dispel.
    local glowSize = size * 1.18
    member.targetGlow = member:CreateTexture(nil, "BACKGROUND", nil, -2)
    member.targetGlow:SetTexture(Party.TEXTURES .. "Ring")
    member.targetGlow:SetSize(glowSize, glowSize)
    member.targetGlow:SetPoint("CENTER")
    member.targetGlow:SetVertexColor(1, 1, 1, 0.9)
    member.targetGlow:Hide()
    member.dispelGlow = member:CreateTexture(nil, "BACKGROUND", nil, -1)
    member.dispelGlow:SetTexture(Party.TEXTURES .. "Ring")
    member.dispelGlow:SetSize(glowSize * 0.97, glowSize * 0.97)
    member.dispelGlow:SetPoint("CENTER")
    member.dispelGlow:Hide()

    -- The round dark disc behind everything.
    local back = member:CreateTexture(nil, "BACKGROUND")
    back:SetTexture(Party.TEXTURES .. "Disc")
    back:SetAllPoints()
    back:SetVertexColor(0, 0, 0, 0.6)

    -- Rings: health on the outside, power inside it, then the portrait. A ring is 8 percent of its size thick.
    member.health = CreateRingBar(member, size)
    member.power = CreateRingBar(member, size * 0.80)
    member.power:SetFrameLevel(member.health:GetFrameLevel())

    member.portrait = member:CreateTexture(nil, "ARTWORK")
    member.portrait:SetSize(size * 0.62, size * 0.62)
    member.portrait:SetPoint("CENTER")
    AddMask(member, "Disc", member.portrait):SetAllPoints(member.portrait)

    -- Text sits in its own frame above the rings.
    local text = CreateFrame("Frame", nil, member)
    text:SetAllPoints()
    text:SetFrameLevel(member.health:GetFrameLevel() + 3)
    member.name = text:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    member.name:SetPoint("TOP", member, "BOTTOM", 0, -1)
    member.name:SetWidth(size + 24)
    member.name:SetHeight(12)
    member.level = text:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    member.level:SetPoint("BOTTOMRIGHT", member, "BOTTOMRIGHT", 3, 0)
    member.level:SetTextColor(1, 0.82, 0)

    -- Debuff icons in a short row above the member.
    member.auras = {}
    for index = 1, MAX_AURAS do
        local icon = CreateFrame("Frame", nil, member)
        icon:SetSize(AURA_SIZE, AURA_SIZE)
        icon:SetPoint("BOTTOM", member, "TOP", (index - (MAX_AURAS + 1) / 2) * (AURA_SIZE + 2), 2)
        icon.texture = icon:CreateTexture(nil, "ARTWORK")
        icon.texture:SetAllPoints()
        icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:Hide()
        member.auras[index] = icon
    end

    ---------------------------------------------------------------
    -- Updating
    ---------------------------------------------------------------
    local function UpdateHealth()
        local colour = ClassColour(unit)
        member.health:SetStatusBarColor(colour[1], colour[2], colour[3])
        member.health:SetMinMaxValues(0, UnitHealthMax(unit))
        member.health:SetValue(UnitHealth(unit))
    end

    local function UpdatePower()
        local okType, powerType, token = pcall(UnitPowerType, unit)
        local colour = okType and Readable(token) and PowerBarColor and PowerBarColor[token]
            or (okType and Readable(powerType) and PowerBarColor and PowerBarColor[powerType])
        if colour then member.power:SetStatusBarColor(colour.r, colour.g, colour.b)
        else member.power:SetStatusBarColor(0.3, 0.5, 1) end
        member.power:SetMinMaxValues(0, UnitPowerMax(unit))
        member.power:SetValue(UnitPower(unit))
    end

    local function UpdateTexts()
        member.name:SetText(UnitName(unit))
        local okLevel, level = pcall(UnitLevel, unit)
        if okLevel and Readable(level) and type(level) == "number" then
            member.level:SetText(level < 0 and "??" or tostring(level))
        else
            member.level:SetText("")
        end
    end

    local function UpdatePortrait()
        pcall(SetPortraitTexture, member.portrait, unit)
        -- Greyed out while the member is offline or dead.
        local gone = false
        local okConnected, connected = pcall(UnitIsConnected, unit)
        if okConnected and Readable(connected) and not connected then gone = true end
        local okDead, dead = pcall(UnitIsDeadOrGhost, unit)
        if okDead and Readable(dead) and dead then gone = true end
        member.portrait:SetDesaturated(gone)
        member.portrait:SetAlpha(gone and 0.6 or 1)
    end

    local function UpdateTargetGlow()
        local ok, same = pcall(UnitIsUnit, unit, "target")
        member.targetGlow:SetShown(ok and Readable(same) and same and true or false)
    end

    -- Shows up to three harmful effects, and a coloured glow when one of them can be dispelled. Aura details can be
    -- secret values in combat. They are passed straight to the icon and only readable ones are examined.
    local function UpdateAuras()
        local dispel
        for index = 1, MAX_AURAS do
            local icon = member.auras[index]
            local texture, dispelName
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local data = C_UnitAuras.GetAuraDataByIndex(unit, index, "HARMFUL")
                if data ~= nil then texture, dispelName = data.icon, data.dispelName end
                if data ~= nil then
                    icon.texture:SetTexture(texture)
                    icon:Show()
                else
                    icon:Hide()
                end
            else
                local _, tex, _, debuffType = UnitDebuff(unit, index)
                if tex then
                    icon.texture:SetTexture(tex)
                    icon:Show()
                    texture, dispelName = tex, debuffType
                else
                    icon:Hide()
                end
            end
            if not dispel and Readable(dispelName) and type(dispelName) == "string" then dispel = dispelName end
        end
        local colour = dispel and DebuffTypeColor and DebuffTypeColor[dispel]
        if colour then
            member.dispelGlow:SetVertexColor(colour.r, colour.g, colour.b, 0.95)
            member.dispelGlow:Show()
        else
            member.dispelGlow:Hide()
        end
    end

    -- A failing update is reported once per member and never raises an error (INV-07, INV-08).
    local failedOnce = false
    local function Safe(func)
        local ok, err = pcall(func)
        if not ok and not failedOnce then
            failedOnce = true
            print(ns.PREFIX .. ("party frame %s update failed: %s"):format(unit, tostring(err)))
        end
    end

    function member:Refresh()
        if self.preview then return end
        if not UnitExists(unit) then return end
        Safe(UpdateHealth)
        Safe(UpdatePower)
        Safe(UpdateTexts)
        Safe(UpdatePortrait)
        Safe(UpdateTargetGlow)
        Safe(UpdateAuras)
    end

    ---------------------------------------------------------------
    -- Events
    ---------------------------------------------------------------
    local events = CreateFrame("Frame")
    local unitEvents = {
        UNIT_HEALTH = function() Safe(UpdateHealth) end,
        UNIT_MAXHEALTH = function() Safe(UpdateHealth) end,
        UNIT_POWER_UPDATE = function() Safe(UpdatePower) end,
        UNIT_MAXPOWER = function() Safe(UpdatePower) end,
        UNIT_DISPLAYPOWER = function() Safe(UpdatePower) end,
        UNIT_AURA = function() Safe(UpdateAuras) end,
        UNIT_NAME_UPDATE = function() Safe(UpdateTexts) end,
        UNIT_LEVEL = function() Safe(UpdateTexts) end,
        UNIT_PORTRAIT_UPDATE = function() Safe(UpdatePortrait) end,
        UNIT_CONNECTION = function() Safe(UpdatePortrait) end,
        UNIT_FLAGS = function() Safe(UpdatePortrait) end,
    }
    local wholeEvents = { GROUP_ROSTER_UPDATE = true, PLAYER_ENTERING_WORLD = true }

    function member:Enable()
        for event in pairs(unitEvents) do pcall(events.RegisterUnitEvent, events, event, unit) end
        for event in pairs(wholeEvents) do pcall(events.RegisterEvent, events, event) end
        pcall(events.RegisterEvent, events, "PLAYER_TARGET_CHANGED")
        if not self.preview and not self.watching then
            RegisterUnitWatch(self)
            self.watching = true
        end
        self:Refresh()
    end

    -- Switching off hides it. A secure frame cannot be hidden in combat, so the module's off switch works out
    -- of combat and the watch is released first.
    function member:Disable()
        events:UnregisterAllEvents()
        if InCombatLockdown() then return end
        if self.watching then
            UnregisterUnitWatch(self)
            self.watching = false
        end
        self:Hide()
    end

    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_TARGET_CHANGED" then
            Safe(UpdateTargetGlow)
        elseif wholeEvents[event] then
            member:Refresh()
        elseif unitEvents[event] then
            unitEvents[event]()
        end
    end)
    member:HookScript("OnShow", function(self) self:Refresh() end)

    ---------------------------------------------------------------
    -- Preview, for seeing the layout when you are not in a group
    ---------------------------------------------------------------
    function member:SetPreview(on)
        self.preview = on or nil
        if on then
            if self.watching then
                UnregisterUnitWatch(self)
                self.watching = false
            end
            self:Show()
            local index = tonumber(unit:match("%d+")) or 1
            self.health:SetMinMaxValues(0, 100)
            self.health:SetValue(100 - index * 18)
            self.health:SetStatusBarColor(0.1, 0.75, 0.2)
            self.power:SetMinMaxValues(0, 100)
            self.power:SetValue(40 + index * 12)
            self.power:SetStatusBarColor(0.3, 0.5, 1)
            self.name:SetText("Party " .. index)
            self.level:SetText(tostring(58 + index))
            pcall(SetPortraitTexture, self.portrait, "player")
            self.portrait:SetDesaturated(false)
            self.portrait:SetAlpha(1)
            self.targetGlow:SetShown(index == 2)
            if index == 3 then
                self.dispelGlow:SetVertexColor(0.2, 0.6, 1, 0.95)
                self.dispelGlow:Show()
            else
                self.dispelGlow:Hide()
            end
            for slot, icon in ipairs(self.auras) do
                icon.texture:SetTexture(136116)
                icon:SetShown(slot <= index % 4)
            end
        else
            for _, icon in ipairs(self.auras) do icon:Hide() end
            self.targetGlow:Hide()
            self.dispelGlow:Hide()
            if Party.active and not self.watching then
                RegisterUnitWatch(self) -- shows or hides it with its unit again
                self.watching = true
            else
                self:Hide()
            end
            self:Refresh()
        end
    end

    return member
end
