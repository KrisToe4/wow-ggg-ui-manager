local addonName, ns = ...
local Track = ns.Track

-- The alert bars for tracked names. When the scanner finds a tracked monster or player, a blue bar appears near the top
-- of the screen with its name, where and when it was last seen, and a sound plays. Clicking the bar targets it with a
-- secure macro (/targetexact). The addon can never target by itself, because the game needs a real click for that.
-- Right-click a bar or click its x to dismiss it, and Shift + drag to move the bars. The design is the one the
-- FriendOrFoe alert bars use, including the combat rules below.
--
-- Secure-frame notes: the click buttons are protected, so they are never shown, hidden or re-pointed in combat. A frame
-- that a protected frame is anchored to becomes protected too (the game then blocks Show and Hide in combat), so each
-- button is a child of its bar but anchored to the screen and never to the bar. The buttons are laid out by number from
-- the saved position, and dragging the bars is done here. The macro text is only written out of combat. An alert that
-- arrives in combat is queued, and the bar appears when combat ends.

local Bars = {}
Track.Bars = Bars

local MAX_BARS, BAR_W, BAR_H, BAR_GAP = 3, 330, 54, 4
local DEFAULT_X, DEFAULT_Y = 370, -60 -- from the top centre of the screen, beside where the FriendOrFoe bars sit
-- A name pops up at most once every POPUP_INTERVAL seconds, counted from when its bar appeared, whether the bar was dismissed,
-- ran out or is still up (D-072). A bar that is already up is only kept alive, it is not shown again.
local POPUP_INTERVAL = 60
local DISMISS_COOLDOWN = 0 -- dismissing or running out adds no quiet time of its own
local DEFAULT_DURATION = 30

local HOW = { sighted = "In sight", heard = "Heard nearby" }

local bars = {}
local container
local cooldown = {} -- [key] = GetTime() until which no new bar is raised for that name
local pending = {} -- alerts that arrived in combat: [key] = alert
local previewing = false
local drag -- while the bars are being dragged: where the cursor and the bars started

---------------------------------------------------------------------
-- Sound and text
---------------------------------------------------------------------
function Bars:PlaySound()
    if not Track.db.sound then return end
    local id = SOUNDKIT and (SOUNDKIT.READY_CHECK or SOUNDKIT.RAID_WARNING)
    local played = false
    if id and PlaySound then
        local ok, result = pcall(PlaySound, id, "Master")
        played = ok and result ~= false
    end
    if not played and PlaySoundFile then
        pcall(PlaySoundFile, "Sound\\Interface\\RaidWarning.ogg", "Master")
    end
end

local function Ago(timestamp)
    if not timestamp then return nil end
    local seconds = math.max(0, time() - timestamp)
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return ("%dm ago"):format(math.floor(seconds / 60)) end
    if seconds < 86400 then return ("%dh ago"):format(math.floor(seconds / 3600)) end
    return ("%dd ago"):format(math.floor(seconds / 86400))
end

local function MacroOf(alert)
    if alert.preview then return nil end
    return "/targetexact " .. (alert.targetName or alert.name)
end

local function Paint(bar)
    local alert = bar.alert
    if not alert then return end
    bar.kind:SetText("|cff66ccffTRACK|r  " .. (HOW[alert.how] or "Found") .. (alert.preview and "  |cff999999(preview)|r" or ""))
    local detail = ""
    if alert.level then detail = "  |cff999999Lv " .. alert.level .. (alert.class and (" " .. alert.class) or "") .. "|r" end
    bar.name:SetText("|cffffd100" .. alert.name .. "|r" .. detail)
    local when = Ago(alert.previousSeen)
    local seen = when and ("Last seen " .. when .. (alert.previousZone and (" in " .. alert.previousZone) or "")) or "First sighting"
    if alert.questTitle then seen = "Quest: " .. alert.questTitle end
    bar.status:SetText("|cffffffff" .. seen .. "|r" .. (MacroOf(alert) and "  |cff999999-  click to target|r" or ""))
end

-- Writes the secure attributes. Out of combat only; returns whether it applied.
local function ApplyMacro(bar)
    if InCombatLockdown() then return false end
    local macro = bar.alert and MacroOf(bar.alert) or nil
    if macro then
        bar.click:SetAttribute("type1", "macro")
        bar.click:SetAttribute("macrotext", macro)
    else
        bar.click:SetAttribute("type1", nil)
        bar.click:SetAttribute("macrotext", nil)
    end
    bar.macro = macro
    return true
end

---------------------------------------------------------------------
-- Position
---------------------------------------------------------------------
local function Offsets()
    local point = Track.db and Track.db.barPoint
    return (point and point[1]) or DEFAULT_X, (point and point[2]) or DEFAULT_Y
end

-- Puts each protected click button over its bar, anchored to the screen. Out of combat only.
local function LayoutClicks()
    if InCombatLockdown() then
        Bars.layoutPending = true
        return
    end
    Bars.layoutPending = false
    local x, y = Offsets()
    for index, bar in ipairs(bars) do
        local top = y - (index - 1) * (BAR_H + BAR_GAP)
        bar.click:ClearAllPoints()
        bar.click:SetPoint("TOPLEFT", UIParent, "TOP", x - BAR_W / 2 + 2, top - 2)
        bar.click:SetPoint("BOTTOMRIGHT", UIParent, "TOP", x + BAR_W / 2 - 26, top - BAR_H + 2)
    end
end

function Bars:ApplyPosition()
    if not container then return end
    local x, y = Offsets()
    container:ClearAllPoints()
    container:SetPoint("TOP", UIParent, "TOP", x, y)
    LayoutClicks()
end

---------------------------------------------------------------------
-- The bars
---------------------------------------------------------------------
local function ReleaseBar(bar, cool)
    if bar.key and cool and cool > 0 then cooldown[bar.key] = GetTime() + cool end
    bar.alert, bar.key, bar.expires = nil, nil, nil
    bar:Hide()
end

local function CreateBar(index)
    local bar = CreateFrame("Frame", "GGGUIManagerTrackBar" .. index, container,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    bar:SetSize(BAR_W, BAR_H)
    bar:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -(index - 1) * (BAR_H + BAR_GAP))
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
    bar:SetBackdropColor(0.04, 0.06, 0.10, 0.94)
    bar:SetBackdropBorderColor(0.4, 0.8, 1, 0.95)

    bar.kind = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bar.kind:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -7)
    bar.kind:SetJustifyH("LEFT")

    bar.name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.name:SetPoint("TOPLEFT", bar.kind, "BOTTOMLEFT", 0, -3)
    bar.name:SetPoint("RIGHT", bar, "RIGHT", -28, 0)
    bar.name:SetJustifyH("LEFT")
    bar.name:SetWordWrap(false)

    bar.status = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.status:SetPoint("TOPLEFT", bar.name, "BOTTOMLEFT", 0, -3)
    bar.status:SetPoint("RIGHT", bar, "RIGHT", -28, 0)
    bar.status:SetJustifyH("LEFT")
    bar.status:SetWordWrap(false)

    -- The time left, as a strip along the bottom edge.
    bar.timer = bar:CreateTexture(nil, "ARTWORK")
    bar.timer:SetHeight(3)
    bar.timer:SetPoint("BOTTOMLEFT", 2, 2)
    bar.timer:SetColorTexture(0.4, 0.8, 1, 0.9)

    bar.hover = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    bar.hover:SetPoint("TOPLEFT", 2, -2)
    bar.hover:SetPoint("BOTTOMRIGHT", -2, 2)
    bar.hover:SetColorTexture(1, 1, 1, 0.07)
    bar.hover:Hide()

    -- The protected click button. It stays shown, and its parent bar decides whether it can be seen.
    local click = CreateFrame("Button", "GGGUIManagerTrackClick" .. index, bar, "SecureActionButtonTemplate")
    click:SetFrameLevel(bar:GetFrameLevel() + 2)
    -- Register both down and up and force release-click, otherwise the secure action can silently never fire.
    click:RegisterForClicks("AnyDown", "AnyUp")
    click:SetAttribute("useOnKeyDown", false)
    click:RegisterForDrag("LeftButton")
    click:SetScript("OnDragStart", function()
        if InCombatLockdown() or not IsShiftKeyDown() then return end
        local cursorX, cursorY = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        local x, y = Offsets()
        drag = { cx = cursorX / scale, cy = cursorY / scale, x = x, y = y }
    end)
    click:SetScript("OnDragStop", function() drag = nil end)
    click:SetScript("OnEnter", function() bar.hover:Show() end)
    click:SetScript("OnLeave", function() bar.hover:Hide() end)
    click:SetScript("PostClick", function(_, button, down)
        if down then return end -- with both down and up registered this fires twice
        if button == "RightButton" and bar.alert then
            if bar.alert.preview then previewing = false end
            ReleaseBar(bar, 30)
        end
    end)
    bar.click = click

    -- Dismiss x (not secure).
    local close = CreateFrame("Button", nil, bar)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetFrameLevel(bar:GetFrameLevel() + 4)
    close.text = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    close.text:SetPoint("CENTER")
    close.text:SetText("x")
    close.text:SetTextColor(0.7, 0.7, 0.7)
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(0.4, 0.8, 1) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(0.7, 0.7, 0.7) end)
    close:SetScript("OnClick", function()
        if bar.alert and bar.alert.preview then previewing = false end
        ReleaseBar(bar, DISMISS_COOLDOWN)
    end)
    bar.close = close

    bar:Hide()
    return bar
end

local function FindBar(key)
    for _, bar in ipairs(bars) do
        if bar.alert and bar.key == key and not bar.alert.preview then return bar end
    end
end

-- A bar to put an alert in. In combat the macro cannot be written, so only a free bar that already holds the right
-- macro will do.
local function FreeBar(wantedMacro)
    local combat = InCombatLockdown()
    for _, bar in ipairs(bars) do
        if not bar.alert and (not combat or bar.macro == wantedMacro) then return bar end
    end
    if combat then return nil end
    -- All slots busy: recycle the one closest to running out (never a preview bar).
    local oldest
    for _, bar in ipairs(bars) do
        if not bar.alert.preview and (not oldest or (bar.expires or 0) < (oldest.expires or 0)) then oldest = bar end
    end
    return oldest
end

local function Duration()
    return tonumber(Track.db.duration) or DEFAULT_DURATION
end

local function FillBar(bar, alert)
    bar.alert = alert
    bar.key = alert.key
    bar.expires = GetTime() + (alert.preview and 86400 or Duration())
    ApplyMacro(bar)
    Paint(bar)
    bar:Show()
end

---------------------------------------------------------------------
-- Raising an alert
---------------------------------------------------------------------
-- target is { key, entry }. how is "sighted" or "heard". info can carry targetName (what the macro uses), level and
-- class. previousSeen and previousZone come from before this sighting. Returns "shown", "updated", "queued" or nil.
function Bars:Raise(key, entry, how, info)
    if not Track.db or not Track.db.alerts then return nil end
    info = info or {}
    local alert = {
        key = key, name = entry.name, how = how, targetName = info.targetName, level = info.level, class = info.class,
        previousSeen = info.previousSeen, previousZone = info.previousZone, questTitle = entry.questTitle,
    }
    local now = GetTime()

    -- Already on screen: just keep it alive.
    local bar = FindBar(key)
    if bar then
        bar.expires = now + Duration()
        return "updated"
    end
    if (cooldown[key] or 0) > now then return nil end

    local free = FreeBar(MacroOf(alert))
    if not free then
        -- No usable bar in combat, so queue until combat ends. A queued name still gets a sound and a chat line.
        if not pending[key] then
            pending[key] = alert
            print(ns.PREFIX .. ("tracking: %s is nearby. The bar will appear when combat ends."):format(alert.name))
            self:PlaySound()
        end
        return "queued"
    end
    if free.alert then ReleaseBar(free, 0) end
    FillBar(free, alert)
    cooldown[key] = now + POPUP_INTERVAL
    print(ns.PREFIX .. ("tracking: %s is %s."):format(alert.name, alert.how == "heard" and "nearby" or "in sight"))
    self:PlaySound()
    return "shown"
end

-- Called when combat ends. The scanner looks at everything in view again and raises what is still there.
function Bars:FlushPending()
    if InCombatLockdown() then return end
    wipe(pending)
    if self.layoutPending then LayoutClicks() end
    for _, bar in ipairs(bars) do
        local wanted = bar.alert and MacroOf(bar.alert) or nil
        if bar.alert and bar.macro ~= wanted then ApplyMacro(bar) end
    end
end

---------------------------------------------------------------------
-- Preview
---------------------------------------------------------------------
function Bars:Preview()
    if InCombatLockdown() then
        print(ns.PREFIX .. "the track bars cannot be previewed in combat.")
        return
    end
    previewing = not previewing
    for index, bar in ipairs(bars) do
        if bar.alert and bar.alert.preview then ReleaseBar(bar, 0); ApplyMacro(bar) end
        if previewing and index == 1 then
            FillBar(bar, { key = "preview", name = "Sample Monster", how = "sighted", level = 60, class = "Elite",
                previousSeen = time() - 1800, previousZone = "Tanaris", preview = true })
        end
    end
    print(ns.PREFIX .. (previewing and "track bar preview on. Shift + drag to move it. /ggg track test again turns it off."
        or "track bar preview off."))
end

---------------------------------------------------------------------
-- Start
---------------------------------------------------------------------
function Bars:Init()
    if container then return end
    container = CreateFrame("Frame", "GGGUIManagerTrackBars", UIParent)
    container:SetSize(BAR_W, MAX_BARS * (BAR_H + BAR_GAP))
    container:SetFrameStrata("HIGH")
    container:SetClampedToScreen(true)
    self.container = container
    for index = 1, MAX_BARS do bars[index] = CreateBar(index) end
    self.bars = bars
    self:ApplyPosition()

    local since = 0
    container:SetScript("OnUpdate", function(_, elapsed)
        if drag then
            if InCombatLockdown() then
                drag = nil
            else
                local cursorX, cursorY = GetCursorPosition()
                local scale = UIParent:GetEffectiveScale()
                Track.db.barPoint = { drag.x + (cursorX / scale - drag.cx), drag.y + (cursorY / scale - drag.cy) }
                Bars:ApplyPosition()
            end
        end
        since = since + elapsed
        if since < 0.1 then return end
        since = 0
        local now = GetTime()
        for _, bar in ipairs(bars) do
            if bar.alert and bar:IsShown() then
                if bar.alert.preview then
                    bar.timer:SetWidth(BAR_W - 4)
                else
                    local left = (bar.expires or now) - now
                    if left <= 0 then
                        ReleaseBar(bar, DISMISS_COOLDOWN)
                    else
                        bar.timer:SetWidth(math.max(1, (BAR_W - 4) * math.min(1, left / Duration())))
                    end
                end
            end
        end
    end)

    -- A zone change forgets what was queued and what was cooling down.
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if Bars.layoutPending then LayoutClicks() end
            return
        end
        wipe(pending)
        wipe(cooldown)
    end)
end
