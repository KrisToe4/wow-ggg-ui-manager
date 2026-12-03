local addonName, ns = ...

-- Meters (the tab is called Battle Report): the game's damage meter and a threat list as one tab of the left drawer.
--
-- The tab has two parts, one above the other with a divider you can drag. The top part shows the game's own damage meter
-- data (C_DamageMeter): a type (damage, DPS, healing, HPS, absorbs, interrupts, dispels, damage taken, avoidable damage
-- taken, deaths, enemy damage taken) and a session (current or overall). The bottom part is a threat list for your
-- target, read from UnitDetailedThreatSituation like the ForeverThreat addon does, with an aggro warning.
--
-- The game's own Damage Meter frame is hidden while this module runs (D-069). ForeverThreat is not touched: turn its
-- window off yourself if you do not want both.
--
-- In combat the game hands addons its damage numbers as "secret" values. They can be shown but not compared or added,
-- so the damage part only passes them to bars and text and never does arithmetic on them.
--
-- /ggg meters                      open or close the tab
-- /ggg meters type <name>          damage, dps, healing, hps, absorbs, interrupts, dispels, taken, avoidable, deaths, enemy
-- /ggg meters session current|overall
-- /ggg meters reset                clear the game's damage meter data
-- /ggg meters warn on|off          the aggro warning
-- /ggg meters sound on|off         the aggro sound
-- /ggg meters auto on|off         open and switch to the tab when combat starts (on)
-- /ggg meters blizzard hide|show   the game's own meter (show needs /reload)
-- /ggg meters check                what the game reports right now, for finding problems

local Meters = {}
ns:RegisterModule("Meters", Meters)
ns.Meters = Meters
Meters.active = false

local dirtyDamage, dirtyThreat = false, false

-- The tab is called Battle Report. The module keeps the name Meters, which is also its command.

function Meters:MarkDamage() dirtyDamage = true end
function Meters:MarkThreat() dirtyThreat = true end

---------------------------------------------------------------------
-- Hiding the game's damage meter
---------------------------------------------------------------------
-- Hidden outside combat. In combat it is made see-through and hidden when the fight ends, the same way as the game's
-- quest tracker in the Objectives module.
local hiding, hooked = false, false

local function Suppress(frame)
    if not hiding then return end
    if InCombatLockdown() then
        pcall(frame.SetAlpha, frame, 0)
        ns:AfterCombat(function()
            if hiding and frame:IsShown() then pcall(frame.Hide, frame) end
        end)
    elseif frame:IsShown() then
        pcall(frame.Hide, frame)
    end
end

function Meters:ApplyBlizzard()
    hiding = self.db.hideBlizzard ~= false
    if not hiding then return end
    local frame = _G.DamageMeter
    if not frame then return end
    if not hooked then
        hooked = true
        frame:HookScript("OnShow", Suppress)
        hooksecurefunc(frame, "SetAlpha", function(self, alpha)
            if hiding and alpha ~= 0 and InCombatLockdown() then self:SetAlpha(0) end
        end)
    end
    Suppress(frame)
end

---------------------------------------------------------------------
-- The aggro warning
---------------------------------------------------------------------
local alert
local alertToken = 0

function Meters:Alert(text)
    if not alert then
        alert = CreateFrame("Frame", "GGGUIManagerMetersAlert", UIParent)
        alert:SetFrameStrata("FULLSCREEN_DIALOG")
        local back = alert:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.5, 0, 0, 0.55)
        alert.text = alert:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        alert.text:SetAllPoints()
        alert.text:SetTextColor(1, 0.9, 0.85)
        alert:Hide()
    end
    -- It shows in the alert stack (D-078), a new one in place of one that is still up.
    alert:SetSize(ns.Alerts:Width(), 44)
    if alert.entry then ns.Alerts:Remove(alert.entry) end
    alert.text:SetText(text)
    alert:SetAlpha(1)
    alert.entry = ns.Alerts:Add({ owner = "Meters", id = "aggro", frame = alert, height = 44,
        onRemove = function() alert:Hide() end })
    alert:Show()
    alertToken = alertToken + 1
    local token = alertToken
    C_Timer.After(2.5, function()
        if token == alertToken then
            if alert.entry then ns.Alerts:Remove(alert.entry) end
            alert.entry = nil
            alert:Hide()
        end
    end)
    if self.db.sound ~= false then
        local kit = (_G.SOUNDKIT and _G.SOUNDKIT.RAID_WARNING) or 8959
        pcall(PlaySound, kit, "SFX")
    end
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Meters:Init(settings)
    if settings.hideBlizzard == nil then settings.hideBlizzard = true end
    if settings.warn == nil then settings.warn = true end
    if settings.sound == nil then settings.sound = true end
    if settings.split == nil then settings.split = 0.6 end
    if settings.autoOpen == nil then settings.autoOpen = true end
    self.db = settings
    return true
end

function Meters:Enable()
    if self.active then return end
    self.active = true
    if ns.Layout and ns.Layout.active then
        pcall(function(L)
            L:AlertUser("Meters", "meters-aggro")
        end, ns.Layout)
    end
    local ok, err = pcall(function()
        if not (ns.Drawers and ns.Drawers.active) then
            print(ns.PREFIX .. "Meters needs the Drawers module, which is off, so the game's own damage meter stays.")
            return
        end
        ns.Drawers:Register({
            id = "meters", title = "Battle Report", icon = "Interface\\Icons\\INV_Sword_04", quadrant = "top-left",
            build = function() return Meters.Window:Build() end,
        })

        local events = CreateFrame("Frame")
        for _, event in ipairs({ "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_RESET" }) do
            pcall(events.RegisterEvent, events, event)
        end
        events:SetScript("OnEvent", function() dirtyDamage = true end)
        local threatEvents = CreateFrame("Frame")
        for _, event in ipairs({ "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "PLAYER_TARGET_CHANGED",
            "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD" }) do
            pcall(threatEvents.RegisterEvent, threatEvents, event)
        end
        threatEvents:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" then
                Meters.Threat:ResetHolder()
            end
            dirtyThreat = true
            if event == "PLAYER_ENTERING_WORLD" then dirtyDamage = true end
            -- Combat starts: open the tab and switch to it, when the drawer is allowed to move in combat. If it is not
            -- (a protected tab such as the Inventory is in the way) nothing is queued, a late tab is no use.
            if event == "PLAYER_REGEN_DISABLED" and Meters.db.autoOpen ~= false and ns.Drawers and ns.Drawers:Has("meters") then
                ns.Drawers:OpenTab("meters", true)
            end
        end)

        -- A throttled driver: the data is read at most five times a second, and only drawn while the tab is open.
        local driver = CreateFrame("Frame")
        local elapsed = 0
        driver:SetScript("OnUpdate", function(_, step)
            elapsed = elapsed + step
            if elapsed < 0.2 then return end
            elapsed = 0
            if dirtyThreat then
                dirtyThreat = false
                local ok2, err2 = pcall(Meters.Threat.Update, Meters.Threat)
                if not ok2 then Meters.lastError = tostring(err2) end
                if Meters.Window:IsShown() then pcall(Meters.Window.DrawThreat, Meters.Window) end
            end
            if dirtyDamage and Meters.Window:IsShown() then
                dirtyDamage = false
                local ok2, err2 = pcall(Meters.Window.DrawDamage, Meters.Window)
                if not ok2 then Meters.lastError = tostring(err2) end
            end
        end)

        self:ApplyBlizzard()
        C_Timer.After(3, function() pcall(Meters.ApplyBlizzard, Meters) end)
    end)
    if not ok then print(ns.PREFIX .. "Meters failed to start: " .. tostring(err)) end
end

function Meters:Disable()
    if self.active then print(ns.PREFIX .. "Meters: turned off. The tab goes away after /reload.") end
end

---------------------------------------------------------------------
-- Commands: /ggg meters
---------------------------------------------------------------------
local TYPE_WORDS = {
    damage = "DamageDone", dps = "Dps", healing = "HealingDone", hps = "Hps", absorbs = "Absorbs", interrupts = "Interrupts",
    dispels = "Dispels", taken = "DamageTaken", avoidable = "AvoidableDamageTaken", deaths = "Deaths", enemy = "EnemyDamageTaken",
}

ns:RegisterCommand("meters", function(rest)
    if not (Meters.db and Meters.active) then
        print(ns.PREFIX .. "Meters is not running.")
        return
    end
    local word, arg = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
    if word == "" then
        if ns.Drawers and ns.Drawers:Has("meters") then ns.Drawers:ToggleTab("meters") end
    elseif word == "type" and TYPE_WORDS[arg] then
        Meters.Damage:SetType(TYPE_WORDS[arg])
        print(ns.PREFIX .. "meters: showing " .. Meters.Damage:TypeName())
    elseif word == "session" and (arg == "current" or arg == "overall") then
        Meters.db.session = arg
        dirtyDamage = true
        print(ns.PREFIX .. "meters: the " .. arg .. " session.")
    elseif word == "reset" then
        if InCombatLockdown() then
            print(ns.PREFIX .. "meters: not in combat.")
        elseif C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then
            pcall(C_DamageMeter.ResetAllCombatSessions)
            dirtyDamage = true
            print(ns.PREFIX .. "meters: the game's damage meter data is cleared.")
        end
    elseif (word == "warn" or word == "sound") and (arg == "on" or arg == "off") then
        Meters.db[word] = arg == "on"
        print(ns.PREFIX .. ("meters: the aggro %s is %s."):format(word == "warn" and "warning" or "sound", arg))
    elseif word == "auto" and (arg == "on" or arg == "off") then
        Meters.db.autoOpen = arg == "on"
        print(ns.PREFIX .. "meters: the tab " .. (arg == "on" and "opens when combat starts." or "no longer opens by itself."))
    elseif word == "blizzard" and (arg == "hide" or arg == "show") then
        Meters.db.hideBlizzard = arg == "hide"
        Meters:ApplyBlizzard()
        print(ns.PREFIX .. (arg == "hide" and "the game's damage meter is hidden." or "the game's damage meter comes back after /reload."))
    elseif word == "check" then
        Meters:Check()
    else
        print(ns.PREFIX .. "meters commands:")
        print("  /ggg meters   open or close the tab")
        print("  /ggg meters type damage|dps|healing|hps|absorbs|interrupts|dispels|taken|avoidable|deaths|enemy")
        print("  /ggg meters session current|overall")
        print("  /ggg meters reset   clear the game's damage meter data")
        print("  /ggg meters warn on|off   /ggg meters sound on|off   the aggro warning and its sound")
        print("  /ggg meters auto on|off   open the tab when combat starts")
        print("  /ggg meters blizzard hide|show   the game's own meter (show needs /reload)")
        print("  /ggg meters check   what the game reports right now")
    end
end, "damage meter and threat list, a tab of the left drawer (/ggg meters help)")

-- What the game says, in a few lines, for finding out why a meter stays empty.
function Meters:Check()
    local p = ns.PREFIX
    local available, why = false, "?"
    if C_DamageMeter and C_DamageMeter.IsDamageMeterAvailable then
        local ok, a, b = pcall(C_DamageMeter.IsDamageMeterAvailable)
        if ok then available, why = a, b end
    end
    local cvar = C_CVar and C_CVar.GetCVarBool and C_CVar.GetCVarBool("damageMeterEnabled")
    print(p .. ("meters: damage meter available %s%s, setting damageMeterEnabled %s, game frame hidden %s."):format(
        tostring(available), available and "" or (" (" .. tostring(why) .. ")"), tostring(cvar), tostring(hiding)))
    print(p .. "meters damage: " .. Meters.Damage:Describe())
    print(p .. "meters threat: " .. Meters.Threat:Describe())
    if Meters.lastError then print(p .. "meters last error: " .. Meters.lastError) end
end
