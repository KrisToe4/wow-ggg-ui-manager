local addonName, ns = ...

-- Cluster helper: one secure unit frame with a name, a health bar and a power bar. The player frame and the pet
-- frame (and later the party frames) are built with it.
-- Health and power values are passed straight to the bars and text and nothing else is done with them, because
-- this client returns them as secret values (CLU-12, D-013).

local Cluster = ns.Cluster

local TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local HEALTH_COLOR = { 0.1, 0.75, 0.2 }
local FRAME_HEIGHT = 62
Cluster.UNIT_FRAME_HEIGHT = FRAME_HEIGHT -- the pet bar sits under the pet frame

-- options: globalName, unit, container, rect, hideWhenMissing (true for units that may not exist, such as a pet),
-- happiness (true to show the pet happiness label and colour the name), experience (true for the player: the name
-- area becomes the experience bar, filling from left to right behind the name, with the level at its right end)
function Cluster.CreateUnitFrame(options)
    local unit = options.unit
    local container, rect = options.container, options.rect

    local button = CreateFrame("Button", options.globalName, container, "SecureUnitButtonTemplate")
    button:SetPoint("TOPLEFT", container, "TOPLEFT", rect[1], -rect[2])
    button:SetSize(rect[3], FRAME_HEIGHT)
    button:SetAttribute("unit", unit)
    button:SetAttribute("*type1", "target")
    button:SetAttribute("*type2", "togglemenu")
    button:RegisterForClicks("AnyUp")

    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.6)

    -- The experience bar (player only): the rested part, then the earned part on top of it, in the band the name
    -- sits in. The name and level are on a frame above both bars so the text stays readable.
    local xpBar, restedBar, questBar, levelText
    local pendingXP = 0 -- experience from the quests that are ready to turn in, for the tooltip
    local textParent = button
    if options.experience then
        restedBar = CreateFrame("StatusBar", nil, button)
        restedBar:SetStatusBarTexture(TEXTURE)
        restedBar:SetStatusBarColor(0.1, 0.45, 0.9)
        restedBar:SetPoint("TOPLEFT", button, "TOPLEFT", 4, -3)
        restedBar:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, -3)
        restedBar:SetHeight(17)
        restedBar:SetMinMaxValues(0, 1)
        restedBar:SetValue(0)
        local xpBack = restedBar:CreateTexture(nil, "BACKGROUND")
        xpBack:SetAllPoints()
        xpBack:SetColorTexture(0.05, 0.03, 0.08, 0.85)

        -- Between the rested part and the earned part: how far the experience would reach if every finished quest was
        -- handed in. It is gold, so the stretch from the purple edge to the gold edge is what the quests would add.
        questBar = CreateFrame("StatusBar", nil, button)
        questBar:SetStatusBarTexture(TEXTURE)
        questBar:SetStatusBarColor(1, 0.82, 0.1)
        questBar:SetPoint("TOPLEFT", restedBar, "TOPLEFT")
        questBar:SetPoint("BOTTOMRIGHT", restedBar, "BOTTOMRIGHT")
        -- Stacked on purpose, one level each: rested at the bottom, then the quests, then what you have earned on top.
        -- Frames at the same level can draw in either order, which could hide the purple part under the gold.
        questBar:SetFrameLevel(restedBar:GetFrameLevel() + 1)
        questBar:SetMinMaxValues(0, 1)
        questBar:SetValue(0)

        xpBar = CreateFrame("StatusBar", nil, button)
        xpBar:SetStatusBarTexture(TEXTURE)
        xpBar:SetStatusBarColor(0.58, 0.2, 0.75)
        xpBar:SetPoint("TOPLEFT", restedBar, "TOPLEFT")
        xpBar:SetPoint("BOTTOMRIGHT", restedBar, "BOTTOMRIGHT")
        xpBar:SetFrameLevel(restedBar:GetFrameLevel() + 2)
        xpBar:SetMinMaxValues(0, 1)
        xpBar:SetValue(0)

        textParent = CreateFrame("Frame", nil, button)
        textParent:SetAllPoints(button)
        textParent:SetFrameLevel(xpBar:GetFrameLevel() + 3)
        levelText = textParent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        levelText:SetPoint("RIGHT", xpBar, "RIGHT", -5, 0)
    end

    local name = textParent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if xpBar then
        name:SetPoint("LEFT", xpBar, "LEFT", 5, 0)
        name:SetPoint("RIGHT", levelText, "LEFT", -6, 0)
    else
        name:SetPoint("TOPLEFT", button, "TOPLEFT", 4, -4)
        name:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, -4)
    end
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)

    -- Optional happiness label on the right of the name line, and the name coloured to match (pets only).
    local happinessLabel
    if options.happiness then
        happinessLabel = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        happinessLabel:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, -6)
        name:ClearAllPoints()
        name:SetPoint("TOPLEFT", button, "TOPLEFT", 4, -4)
        name:SetPoint("RIGHT", happinessLabel, "LEFT", -4, 0)
    end

    local health = CreateFrame("StatusBar", nil, button)
    health:SetStatusBarTexture(TEXTURE)
    health:SetStatusBarColor(unpack(HEALTH_COLOR))
    health:SetPoint("TOPLEFT", button, "TOPLEFT", 4, -22)
    health:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, -22)
    health:SetHeight(22)
    local healthText = health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    healthText:SetPoint("CENTER")

    local power = CreateFrame("StatusBar", nil, button)
    power:SetStatusBarTexture(TEXTURE)
    power:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 0, -2)
    power:SetPoint("TOPRIGHT", health, "BOTTOMRIGHT", 0, -2)
    power:SetHeight(12)
    local powerText = power:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    powerText:SetPoint("CENTER")

    local function UpdateName()
        local unitName = UnitName(unit)
        name:SetText(unitName)
    end

    local function UpdateHealth()
        health:SetMinMaxValues(0, UnitHealthMax(unit))
        health:SetValue(UnitHealth(unit))
        healthText:SetFormattedText("%s / %s", UnitHealth(unit), UnitHealthMax(unit))
    end

    local function UpdatePowerType()
        local powerType, token = UnitPowerType(unit)
        local color = (token and PowerBarColor[token]) or PowerBarColor[powerType] or { r = 0.5, g = 0.5, b = 0.5 }
        power:SetStatusBarColor(color.r, color.g, color.b)
    end

    local function UpdatePower()
        power:SetMinMaxValues(0, UnitPowerMax(unit))
        power:SetValue(UnitPower(unit))
        powerText:SetFormattedText("%s / %s", UnitPower(unit), UnitPowerMax(unit))
    end

    -- The experience bar and the level. The numbers can be hidden "secret" values, so they go straight to the bars and
    -- only readable ones are used for the rested part and the tooltip.
    local function Readable(value)
        return value ~= nil and not (issecretvalue and issecretvalue(value))
    end

    local function ExperienceShown()
        return not (Cluster.settings and Cluster.settings.experience == false)
    end

    local function MaxLevel()
        local ok, value = pcall(function() return (GetMaxPlayerLevel and GetMaxPlayerLevel()) or MAX_PLAYER_LEVEL end)
        return ok and Readable(value) and tonumber(value) or nil
    end

    -- The experience that every finished quest in the log would give when handed in, as the game reports each reward
    -- (it already allows for quests that give less at a higher level).
    local function PendingQuestExperience()
        if not (Cluster.settings and Cluster.settings.questXP ~= false) then return 0 end
        if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.IsComplete
            and GetQuestLogRewardXP) then
            return 0
        end
        local total = 0
        for index = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
            local info = C_QuestLog.GetInfo(index)
            if info and not info.isHeader and not info.isHidden and info.questID then
                local okComplete, complete = pcall(C_QuestLog.IsComplete, info.questID)
                if okComplete and complete == true then
                    local okXP, xp = pcall(GetQuestLogRewardXP, info.questID)
                    if okXP and Readable(xp) and type(xp) == "number" and xp > 0 then total = total + xp end
                end
            end
        end
        return total
    end

    local function UpdateExperience()
        if not xpBar then return end
        local okLevel, level = pcall(UnitLevel, "player")
        level = okLevel and Readable(level) and tonumber(level) or nil
        levelText:SetText(level and ("Level " .. level) or "")

        local maxLevel = MaxLevel()
        local disabled = IsXPUserDisabled and IsXPUserDisabled()
        if not ExperienceShown() or disabled or (level and maxLevel and level >= maxLevel) then
            xpBar:Hide()
            restedBar:Hide()
            questBar:Hide()
            pendingXP = 0
            return
        end
        xpBar:Show()
        xpBar:SetMinMaxValues(0, UnitXPMax("player"))
        xpBar:SetValue(UnitXP("player"))
        local rested = GetXPExhaustion and GetXPExhaustion() or nil
        local current, maximum = UnitXP("player"), UnitXPMax("player")

        pendingXP = PendingQuestExperience()
        if pendingXP > 0 and Readable(current) and Readable(maximum) and maximum > 0 then
            questBar:SetMinMaxValues(0, maximum)
            questBar:SetValue(math.min(maximum, current + pendingXP))
            questBar:Show()
        else
            pendingXP = 0
            questBar:Hide()
        end
        if Readable(rested) and Readable(current) and Readable(maximum) and rested and maximum > 0 then
            restedBar:SetMinMaxValues(0, maximum)
            restedBar:SetValue(math.min(maximum, current + rested))
        else
            restedBar:SetMinMaxValues(0, 1)
            restedBar:SetValue(0)
        end
        restedBar:Show()
    end

    local function ShowExperienceTooltip(self)
        local okLevel, level = pcall(UnitLevel, "player")
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(("Level %s"):format(okLevel and Readable(level) and tostring(level) or "?"), 1, 0.82, 0)
        local current, maximum = UnitXP("player"), UnitXPMax("player")
        if xpBar and xpBar:IsShown() and Readable(current) and Readable(maximum) and maximum > 0 then
            GameTooltip:AddLine(("Experience: %s / %s (%d%%)"):format(BreakUpLargeNumbers(current),
                BreakUpLargeNumbers(maximum), math.floor(current / maximum * 100)), 1, 1, 1)
            local rested = GetXPExhaustion and GetXPExhaustion() or nil
            if Readable(rested) and rested and rested > 0 then
                GameTooltip:AddLine(("Rested: %s (%d%%)"):format(BreakUpLargeNumbers(rested),
                    math.floor(rested / maximum * 100)), 0.3, 0.6, 1)
            end
            GameTooltip:AddLine(("To go: %s"):format(BreakUpLargeNumbers(maximum - current)), 0.7, 0.7, 0.7)
            if pendingXP > 0 then
                GameTooltip:AddLine(("Finished quests: +%s (%d%%), %d%% after handing them in"):format(
                    BreakUpLargeNumbers(pendingXP), math.floor(pendingXP / maximum * 100),
                    math.min(100, math.floor((current + pendingXP) / maximum * 100))), 1, 0.82, 0.1)
                if current + pendingXP >= maximum then
                    GameTooltip:AddLine(("Enough for a level, with %s over"):format(
                        BreakUpLargeNumbers(current + pendingXP - maximum)), 0.3, 1, 0.3)
                end
            end
        end
        GameTooltip:Show()
    end

    -- 1 = unhappy, 2 = content, 3 = happy. A pet that has no happiness (for example a warlock pet) shows nothing.
    local HAPPINESS = {
        [1] = { "Unhappy", 1, 0.2, 0.2 },
        [2] = { "Content", 1, 0.85, 0.1 },
        [3] = { "Happy", 0.2, 0.9, 0.2 },
    }

    local function UpdateHappiness()
        local happiness = ns.GetPetMood()
        local entry = happiness and HAPPINESS[happiness]
        if entry then
            name:SetTextColor(entry[2], entry[3], entry[4])
            happinessLabel:SetText(entry[1])
            happinessLabel:SetTextColor(entry[2], entry[3], entry[4])
        else
            name:SetTextColor(1, 1, 1)
            happinessLabel:SetText("")
        end
    end

    -- A failing update is reported once per frame and never raises an error (INV-07, INV-08).
    local failedOnce = false
    local function Safe(func)
        local ok, err = pcall(func)
        if not ok and not failedOnce then
            failedOnce = true
            print(ns.PREFIX .. ("%s frame update failed: %s"):format(unit, tostring(err)))
        end
    end

    local function UpdateAll()
        if not UnitExists(unit) then return end
        Safe(UpdateName)
        Safe(UpdateHealth)
        Safe(UpdatePowerType)
        Safe(UpdatePower)
        if happinessLabel then Safe(UpdateHappiness) end
        if xpBar then Safe(UpdateExperience) end
    end

    local handlers = {
        UNIT_HEALTH = function() Safe(UpdateHealth) end,
        UNIT_MAXHEALTH = function() Safe(UpdateHealth) end,
        UNIT_POWER_UPDATE = function() Safe(UpdatePower) end,
        UNIT_POWER_FREQUENT = function() Safe(UpdatePower) end,
        UNIT_MAXPOWER = function() Safe(UpdatePower) end,
        UNIT_DISPLAYPOWER = function() Safe(UpdatePowerType); Safe(UpdatePower) end,
        UNIT_NAME_UPDATE = function() Safe(UpdateName) end,
    }

    if happinessLabel then
        handlers.UNIT_HAPPINESS = function() Safe(UpdateHappiness) end
    end

    -- The experience events are not tied to a unit, so they are registered on their own.
    local xpHandlers = {}
    if xpBar then
        handlers.UNIT_LEVEL = function() Safe(UpdateExperience) end
        for _, event in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING",
            "ENABLE_XP_GAIN", "DISABLE_XP_GAIN", "PLAYER_MAX_LEVEL_UPDATE" }) do
            xpHandlers[event] = function() Safe(UpdateExperience) end
        end
        -- The quest log changes in bursts, so the finished-quest part is worked out once, a moment after the last change.
        local questQueued = false
        local function QueueQuestExperience()
            if questQueued then return end
            questQueued = true
            C_Timer.After(0.3, function()
                questQueued = false
                Safe(UpdateExperience)
            end)
        end
        for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED",
            "UNIT_QUEST_LOG_CHANGED" }) do
            xpHandlers[event] = QueueQuestExperience
        end
        -- The settings window switches the bar on and off through this.
        Cluster.RefreshExperience = function() Safe(UpdateExperience) end
    end

    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    for event in pairs(handlers) do
        -- An event this client does not have is skipped quietly (INV-08).
        pcall(events.RegisterUnitEvent, events, event, unit)
    end
    for event in pairs(xpHandlers) do
        pcall(events.RegisterEvent, events, event) -- an event this client lacks is skipped (INV-08)
    end
    if options.hideWhenMissing then
        -- The pet is summoned, dismissed or replaced: refresh everything.
        events:RegisterUnitEvent("UNIT_PET", "player")
    end
    events:SetScript("OnEvent", function(_, event)
        local handler = handlers[event] or xpHandlers[event]
        if handler then handler() else UpdateAll() end
    end)

    -- The secure unit watch shows and hides the frame when the unit appears or goes, even in combat.
    if options.hideWhenMissing then
        RegisterUnitWatch(button)
    end
    button:HookScript("OnShow", UpdateAll)
    if xpBar then
        button:HookScript("OnEnter", function(self)
            local ok = pcall(ShowExperienceTooltip, self)
            if not ok then GameTooltip:Hide() end
        end)
        button:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    -- The happiness event may not fire for every change on this client, so the happiness is also checked once a
    -- second while the frame is showing (throttled, INV-05).
    if happinessLabel then
        local elapsed = 0
        button:HookScript("OnUpdate", function(_, dt)
            elapsed = elapsed + dt
            if elapsed >= 1 then
                elapsed = 0
                Safe(UpdateHappiness)
            end
        end)
    end

    UpdateAll()
    return button
end
