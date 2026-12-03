local addonName, ns = ...

-- Hunter part: shows "DEAD ZONE" while your target is too close for ranged attacks but too far for melee (HUN-05).
-- The "too close" test uses the game's 9.9 yard check, so it is a little wider than the true 8 yard dead zone.
-- The melee test uses Raptor Strike's range, so the spell has to be in your spellbook.
-- The warning shows in the alert stack of the layout (D-078). If it is pushed down and runs out while you are still in the
-- dead zone, it comes back the next time you enter it.
--
--   /ggg hunter deadzone on | off     turn the warning on or off

local Hunter = ns.Hunter
local DeadZone = {}
Hunter:AddPart("DeadZone", DeadZone)

local MELEE_SPELL = "Raptor Strike"

local frame
local entry -- the place in the alert stack while the warning shows
local suppressed = false -- the warning ran out while still in the dead zone

local InRange = (C_Spell and C_Spell.IsSpellInRange) or IsSpellInRange

local function MeleeRange()
    local ok, result = pcall(InRange, MELEE_SPELL, "target")
    return ok and (result == 1 or result == true)
end

local function TooClose()
    local ok, result = pcall(CheckInteractDistance, "target", 3)
    return ok and result and true or false
end

local function HideWarning()
    if entry then
        local old = entry
        entry = nil
        ns.Alerts:Remove(old)
    end
    if frame then frame:Hide() end
end

local function Update()
    local show = Hunter.active and Hunter.settings.deadzone.enabled
        and UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")
        and TooClose() and not MeleeRange()
    if show then
        if not entry and not suppressed then
            frame:SetSize(ns.Alerts:Width(), 40)
            entry = ns.Alerts:Add({ owner = "Hunter", id = "dead-zone", frame = frame, height = 40,
                onRemove = function() entry, suppressed = nil, true; frame:Hide() end })
            frame:Show()
        end
    else
        suppressed = false
        if entry or frame:IsShown() then HideWarning() end
    end
end

local function Build()
    frame = CreateFrame("Frame", "GGGUIManagerHunterDeadZone", UIParent)
    frame:SetSize(180, 40)
    frame:Hide()

    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.6, 0, 0, 0.55)

    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    text:SetPoint("CENTER")
    text:SetText("DEAD ZONE")
    text:SetTextColor(1, 0.9, 0.9)
end

function DeadZone:Command(arg)
    local settings = Hunter.settings.deadzone
    arg = arg:lower()
    if arg == "on" then
        settings.enabled = true
    elseif arg == "off" then
        settings.enabled = false
        HideWarning()
    end
    print(ns.PREFIX .. "dead zone warning is " .. (settings.enabled and "ON" or "OFF"))
end

function DeadZone:Disable()
    HideWarning()
end

function DeadZone:Init()
    Build()
    local elapsed = 0
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 0.1 then
            elapsed = 0
            Update()
        end
    end)
end
