local addonName, ns = ...

-- Cluster: a replacement player and pet layout at the bottom centre of the screen (SDD section 7.1).
-- This file registers the module, builds the container and marks the layout areas. Each part (player frame and
-- later the pet frame, pet bar, party frames and action bars) is its own file that adds itself to Cluster.parts.

local Cluster = {}
ns:RegisterModule("Cluster", Cluster)
ns.Cluster = Cluster

Cluster.parts = {}      -- [name] = { area = "player", defaultFrames = { "PlayerFrame" }, Build = function(container, rect) }
Cluster.partOrder = {}

function Cluster:AddPart(name, part)
    self.parts[name] = part
    self.partOrder[#self.partOrder + 1] = name
end

---------------------------------------------------------------------
-- Layout (CLU-03). All sizes are defaults to adjust after seeing them in the game.
---------------------------------------------------------------------
local GAP = 6
local BUTTON_SIZE, BUTTON_GAP = 32, 2                -- action buttons (CLU-11, CLU-17)
local BAR_W = 3 * BUTTON_SIZE + 2 * BUTTON_GAP        -- one action bar: 3 columns
local BAR_H = 4 * BUTTON_SIZE + 3 * BUTTON_GAP        -- and 4 rows
local UNIT_W = 240                                    -- player area, pet area
local TARGET_H = 44                                   -- the target frame strip above the player and pet
local EXTRA_H = 58                                    -- room under the bars for the player cast bar (16 px), the cooldown row and the three rows of 22 px Hunter buttons (HUN-15, HUN-18)
local MAIN_H = BAR_H + EXTRA_H                        -- height under the target strip
local OFFSET_Y = 0                                    -- distance from the bottom of the screen: the cluster sits right at the bottom edge (it was 24 while the game's experience bar was under it)

-- Rectangles are { x, y, w, h } measured from the container's top left corner, y going down.
local x_bar2 = BAR_W + GAP
local x_player = BAR_W * 2 + GAP * 2 -- the Camp column moved to the Inventory tab (D-055)
local x_pet = x_player + UNIT_W + GAP
local x_bar3 = x_pet + UNIT_W + GAP
local x_bar4 = x_bar3 + BAR_W + GAP
local mainY = TARGET_H + GAP
local barY = mainY + MAIN_H - BAR_H -- the action bars sit on the bottom edge of the cluster, the player and pet areas are taller

local CONTAINER_W = x_bar4 + BAR_W
local CONTAINER_H = TARGET_H + GAP + MAIN_H

Cluster.BUTTON_SIZE, Cluster.BUTTON_GAP = BUTTON_SIZE, BUTTON_GAP
Cluster.BAR_COLUMNS, Cluster.BAR_ROWS = 3, 4

Cluster.areas = {
    targets = { x_player, 0, UNIT_W * 2 + GAP, TARGET_H, "Target frames" },
    bar1    = { 0, barY, BAR_W, BAR_H, "Action bar 1" },
    bar2    = { x_bar2, barY, BAR_W, BAR_H, "Action bar 2" },
    player  = { x_player, mainY, UNIT_W, MAIN_H, "Player" },
    pet     = { x_pet, mainY, UNIT_W, MAIN_H, "Pet and pet bar" },
    bar3    = { x_bar3, barY, BAR_W, BAR_H, "Action bar 3" },
    bar4    = { x_bar4, barY, BAR_W, BAR_H, "Action bar 4" },
}

---------------------------------------------------------------------
-- Areas from the layout grid (D-074, D-075)
---------------------------------------------------------------------
-- The cells the Cluster reserves. They are reserved in Init, before the parts are built, because the parts are built in
-- Init too.
local RESERVATIONS = {
    { "cluster-player", "-1,-4:-1,-5", "player frame, cast bar and class widgets" },
    { "cluster-pet", "1,-4:1,-5", "pet frame and pet bar" },
    { "cluster-bars-left", "-2,-5", "action bars 1 and 2" },
    { "cluster-bars-right", "2,-5", "action bars 3 and 4" },
    { "cluster-targets-left", "-2,-4", "target and target of target" },
    { "cluster-targets-right", "2,-4", "focus and focus target" },
}

local function ReserveCells()
    local L = ns.Layout
    if not (L and L.active) then return end
    for _, entry in ipairs(RESERVATIONS) do
        pcall(L.Reserve, L, { owner = "Cluster", id = entry[1], cells = entry[2], note = entry[3] })
    end
end

-- Rectangles of the areas taken from the reserved cells, as { x, y, w, h, label } measured from the top left of the
-- screen, or nil when a reservation is missing (the Layout module is off) and the old block layout is used instead.
local BAR_GAP = 6 -- space between the two bars of a cell
local function AreasFromLayout()
    local L = ns.Layout
    if not (L and L.active) then return nil end
    local height = UIParent:GetHeight()
    local box = {}
    for _, entry in ipairs(RESERVATIONS) do
        local left, bottom, w, h = L:BoxOf(entry[1])
        if not left then return nil end
        box[entry[1]] = { left, height - (bottom + h), w, h }
    end

    -- Action bars: two bars of 4 columns by 3 rows side by side in one cell. The buttons are the largest size that fits
    -- the width of the cell (28 pixels on a 2550 pixel wide screen), at most as tall as the cell allows.
    local columns, rows, gap = 4, 3, BUTTON_GAP
    local cell = box["cluster-bars-left"]
    local size = math.floor((cell[3] - 8 - BAR_GAP - 2 * (columns - 1) * gap) / (2 * columns))
    size = math.max(16, math.min(size, math.floor((cell[4] - 4 - (rows - 1) * gap) / rows)))
    local barW = columns * size + (columns - 1) * gap
    local barH = rows * size + (rows - 1) * gap
    Cluster.BUTTON_SIZE, Cluster.BAR_COLUMNS, Cluster.BAR_ROWS = size, columns, rows

    local function Bars(id, first, second, names)
        local c = box[id]
        local x = c[1] + (c[3] - (2 * barW + BAR_GAP)) / 2
        local y = c[2] + (c[4] - barH) / 2
        return { x, y, barW, barH, names[1] }, { x + barW + BAR_GAP, y, barW, barH, names[2] }
    end
    local areas = {}
    areas.bar1, areas.bar2 = Bars("cluster-bars-left", "bar1", "bar2", { "Action bar 1", "Action bar 2" })
    areas.bar3, areas.bar4 = Bars("cluster-bars-right", "bar3", "bar4", { "Action bar 3", "Action bar 4" })

    local p, q = box["cluster-player"], box["cluster-pet"]
    areas.player = { p[1], p[2], p[3], p[4], "Player" }
    areas.pet = { q[1], q[2], q[3], q[4], "Pet and pet bar" }

    -- Two target frames side by side in each target cell, along the bottom of the cell next to the action bars.
    local function Targets(id, label)
        local c = box[id]
        local h = math.min(64, c[4] - 8)
        return { c[1] + 4, c[2] + c[4] - h - 4, c[3] - 8, h, label }
    end
    areas.targetsLeft = Targets("cluster-targets-left", "Target frames")
    areas.targetsRight = Targets("cluster-targets-right", "Focus frames")

    return areas
end

---------------------------------------------------------------------
-- Container and placeholders
---------------------------------------------------------------------
local container
local placeholders = {}

local function BuildContainer()
    container = CreateFrame("Frame", "GGGUIManagerClusterContainer", UIParent)
    if Cluster.fromLayout then
        -- The areas come from the grid and are measured from the top left of the screen, so the container is the screen.
        container:SetAllPoints(UIParent)
    else
        container:SetSize(CONTAINER_W, CONTAINER_H)
        container:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, OFFSET_Y)
    end
    container:SetFrameStrata("LOW")

    for name, rect in pairs(Cluster.areas) do
      if rect[5] then
        local box = container:CreateTexture(nil, "BACKGROUND")
        box:SetPoint("TOPLEFT", container, "TOPLEFT", rect[1], -rect[2])
        box:SetSize(rect[3], rect[4])
        box:SetColorTexture(0, 0, 0, 0.35)
        local label = container:CreateFontString(nil, "BACKGROUND", "GameFontDisableSmall")
        label:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
        label:SetText(rect[5])
        placeholders[#placeholders + 1] = box
        placeholders[#placeholders + 1] = label
      end
    end
end

local function ApplyPlaceholders()
    for _, region in ipairs(placeholders) do
        region:SetShown(Cluster.settings.showLayout)
    end
end

---------------------------------------------------------------------
-- Hiding Blizzard's frames (CLU-04, CLU-15)
---------------------------------------------------------------------
-- A hidden frame takes the default frames as children. Moving a protected frame is not allowed in combat,
-- so this runs through ns:AfterCombat. Nothing of Blizzard's code is edited or replaced (INV-02).
local graveyard

local MANAGER_GETTERS = { "GetPlayerBottomManagedFrameContainer", "GetBottomManagedFrameContainer",
    "GetRightManagedFrameContainer" }

-- Some default frames (the pet frame, the cooldown viewers) are "managed frames": whenever one is shown,
-- Blizzard's layout code moves it back out of the hidden frame. So the layout code is told to leave it alone,
-- it is forgotten by the containers that already have it, and if anything moves it back it is buried again.
local function Bury(frame)
    frame:UnregisterAllEvents()
    frame.ignoreFramePositionManager = true
    for _, getter in ipairs(MANAGER_GETTERS) do
        local get = _G[getter]
        local container = get and get()
        if container and container.showingFrames then container.showingFrames[frame] = nil end
    end
    frame:SetParent(graveyard)
    if not frame.gggBuried then
        frame.gggBuried = true
        hooksecurefunc(frame, "SetParent", function(self, parent)
            if parent ~= graveyard and Cluster.settings and Cluster.settings.hideDefaults then
                ns:AfterCombat(function() self:SetParent(graveyard) end)
            end
        end)
    end
end

local function HideFrames(names)
    graveyard = graveyard or CreateFrame("Frame")
    graveyard:Hide()
    for _, frameName in ipairs(names) do
        local frame = _G[frameName]
        if frame then
            local ok, err = pcall(Bury, frame)
            if not ok then print(ns.PREFIX .. ("could not hide %s: %s"):format(frameName, tostring(err))) end
        end
    end
end

-- The game's own experience bar. It is one of the game's status tracking bars (experience, reputation, honor and
-- others), which the game puts into two containers one at a time. Only the experience bar is hidden, because the
-- Cluster player frame has an experience bar of its own (D-048) and the reputation and honor bars are not replaced. The
-- game shows the bar into a container whenever it decides to, so a hook on its OnShow hides it again. Nothing of the
-- game's code is changed (INV-02). It follows the `experience` setting, so turning the Cluster bar off brings the game's
-- bar back. It does not depend on `hideDefaults`.
local CONTAINERS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }

local function ShouldHideGameExperienceBar()
    return Cluster.settings ~= nil and Cluster.settings.experience ~= false and Cluster.RefreshExperience ~= nil
end

function Cluster:UpdateDefaultExperienceBar()
    local info = _G.StatusTrackingBarInfo
    local index = info and info.BarsEnum and info.BarsEnum.Experience
    if not index then return end
    for _, containerName in ipairs(CONTAINERS) do
        local container = _G[containerName]
        local bar = container and container.bars and container.bars[index]
        if bar then
            if not bar.gggExperienceHook then
                bar.gggExperienceHook = true
                bar:HookScript("OnShow", function(self)
                    if ShouldHideGameExperienceBar() then self:Hide() end
                end)
            end
            -- The container carries the thin bar's frame and tick marks as a picture of its own, so while it holds the
            -- experience bar the container is hidden too. A reputation or honor bar put in it later shows as usual.
            if not container.gggExperienceHook then
                container.gggExperienceHook = true
                container:HookScript("OnShow", function(self)
                    if ShouldHideGameExperienceBar() and self.shownBarIndex == index then self:Hide() end
                end)
            end
            if ShouldHideGameExperienceBar() then
                if bar:IsShown() then bar:Hide() end
                if container.shownBarIndex == index and container:IsShown() then container:Hide() end
            elseif container.shownBarIndex == index then
                -- The game's bar comes back when the Cluster bar is turned off.
                if not container:IsShown() then container:Show() end
                if not bar:IsShown() then bar:Show() end
            end
        end
    end
end

-- /ggg cluster xp: what the game's status tracking bars are doing, for finding out why its experience bar shows.
function Cluster.PrintExperienceCheck()
    print(ns.PREFIX .. "experience bar check")
    local info = _G.StatusTrackingBarInfo
    local enum = info and info.BarsEnum
    print(("  Cluster experience setting: %s, Cluster bar built: %s, game's bar hidden by this: %s"):format(
        tostring(Cluster.settings and Cluster.settings.experience ~= false), tostring(Cluster.RefreshExperience ~= nil),
        tostring(ShouldHideGameExperienceBar())))
    if not enum then
        print("  the game's StatusTrackingBarInfo does not exist on this client.")
        return
    end
    local names = {}
    for name, index in pairs(enum) do names[index] = name end
    for _, containerName in ipairs(CONTAINERS) do
        local container = _G[containerName]
        if not container then
            print(("  %s: does not exist"):format(containerName))
        else
            print(("  %s: shown %s, showing bar %s (%s), our hide hook: %s"):format(containerName, tostring(container:IsShown()),
                tostring(container.shownBarIndex), tostring(names[container.shownBarIndex] or "none"),
                tostring(container.gggExperienceHook == true)))
            for index = 1, 6 do
                local bar = container.bars and container.bars[index]
                if bar and bar:IsShown() then
                    print(("    bar %d (%s) is shown, our hide hook: %s"):format(index, tostring(names[index]),
                        tostring(bar.gggExperienceHook == true)))
                end
            end
        end
    end
    local manager = _G.StatusTrackingBarManager
    print(("  StatusTrackingBarManager: %s"):format(manager and ("exists, shown " .. tostring(manager:IsShown())) or "does not exist"))
end

-- Default frames that other modules replace, for example the essential cooldowns viewer. The utility cooldowns
-- viewer is hidden for now and comes into the layout later.
local extraDefaultFrames = { "UtilityCooldownViewer" }

local function HideDefaultFrames()
    local names = {}
    for _, name in ipairs(Cluster.partOrder) do
        for _, frameName in ipairs(Cluster.parts[name].defaultFrames or {}) do names[#names + 1] = frameName end
    end
    for _, frameName in ipairs(extraDefaultFrames) do names[#names + 1] = frameName end
    HideFrames(names)
end

-- Frames the player chose to hide by name (/ggg cluster hideframe <name>), for default pieces this addon does not replace,
-- such as the game's melee and ranged swing timers. They are kept in the settings, not tied to hideDefaults.
local function HideChosenFrames()
    local list = Cluster.settings and Cluster.settings.hiddenFrames
    if not list then return end
    local names = {}
    for name in pairs(list) do names[#names + 1] = name end
    if #names > 0 then HideFrames(names) end
end

-- /ggg cluster find <text>: the frames and bars whose names hold the text, with whether they are shown, to find what
-- to hide. Only frames with a global name can be found, so /fstack names the others.
function Cluster.PrintFrameFind(text)
    text = (text or ""):lower()
    if text == "" then
        print(ns.PREFIX .. "usage: /ggg cluster find <part of a frame name>, for example swing")
        return
    end
    local found = {}
    for name, value in pairs(_G) do
        if type(name) == "string" and name:lower():find(text, 1, true) and type(value) == "table"
            and type(value.IsObjectType) == "function" and not name:find("^GGGUIManager") then
            local ok, shown = pcall(value.IsShown, value)
            found[#found + 1] = ("%s%s"):format(name, ok and (shown and "  (shown)" or "  (hidden)") or "")
        end
    end
    table.sort(found)
    print(ns.PREFIX .. ("%d frames with \"%s\" in the name:"):format(#found, text))
    for index = 1, math.min(#found, 40) do print("  " .. found[index]) end
    if #found > 40 then print("  ... and more, use a longer text") end
end

-- /ggg cluster findtext <text>: the frames that have the text written on them (a title, a label), with the chain of
-- parents up to a frame that has a global name. For a bar whose frame has no name of its own, such as "Main Hand".
function Cluster.PrintTextFind(text)
    text = (text or ""):lower()
    if text == "" then
        print(ns.PREFIX .. "usage: /ggg cluster findtext <text on the bar>, for example Ranged")
        return
    end
    local function ChainOf(frame)
        local parts = {}
        local current = frame
        for _ = 1, 8 do
            if not current then break end
            local name = current.GetName and current:GetName()
            parts[#parts + 1] = name or ("<" .. tostring(current.GetObjectType and current:GetObjectType() or "?") .. ">")
            if name then break end
            current = current.GetParent and current:GetParent()
        end
        return table.concat(parts, " < ")
    end
    local count = 0
    local frame = EnumerateFrames()
    while frame do
        local ok, regions = pcall(function() return { frame:GetRegions() } end)
        if ok then
            for _, region in ipairs(regions) do
                if region.GetObjectType and region:GetObjectType() == "FontString" then
                    local okText, value = pcall(region.GetText, region)
                    if okText and type(value) == "string" and not (issecretvalue and issecretvalue(value))
                        and value:lower():find(text, 1, true) then
                        local okShown, shown = pcall(frame.IsVisible, frame)
                        count = count + 1
                        if count <= 15 then
                            print(("  \"%s\" on %s%s"):format(value, ChainOf(frame), okShown and (shown and "  (visible)" or "  (not visible)") or ""))
                        end
                    end
                end
            end
        end
        frame = EnumerateFrames(frame)
    end
    print(ns.PREFIX .. ("%d frames have \"%s\" written on them."):format(count, text))
end

-- Another module that replaces a default frame (CLU-15) hands its name here. It is hidden with the others when
-- hiding is on.
function Cluster:ReplaceDefaultFrame(frameName)
    extraDefaultFrames[#extraDefaultFrames + 1] = frameName
    if self.built and self.settings.hideDefaults then
        ns:AfterCombat(HideFrames, { frameName })
    end
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
local defaultSettings = { hideDefaults = false, showLayout = true, experience = true, questXP = true }

function Cluster:Init(settings)
    for key, value in pairs(defaultSettings) do
        if settings[key] == nil then settings[key] = value end
    end
    self.settings = settings
    ReserveCells()
    ns:AfterCombat(function() self:Build() end)
end

-- Other modules place their own widgets in the free space of an area once the container exists (CLU-18).
local builtCallbacks = {}

function Cluster:OnBuilt(func)
    if self.built then
        func(container, self.areas)
    else
        builtCallbacks[#builtCallbacks + 1] = func
    end
end

function Cluster:Build()
    if container then return end
    local fromLayout = AreasFromLayout()
    if fromLayout then
        self.areas, self.fromLayout = fromLayout, true
    end
    BuildContainer()
    ApplyPlaceholders()
    for _, name in ipairs(self.partOrder) do
        local part = self.parts[name]
        local ok, err = pcall(part.Build, container, self.areas[part.area])
        if not ok then print(ns.PREFIX .. ("Cluster part %s failed: %s"):format(name, tostring(err))) end
    end
    if self.settings.hideDefaults then HideDefaultFrames() end
    HideChosenFrames()
    C_Timer.After(3, function() ns:AfterCombat(HideChosenFrames) end) -- a frame the game makes a little later
    self.built = true
    -- The game's experience bar, now that the Cluster has its own. Looked at again a few seconds later, in case the
    -- game's bars were not made yet.
    pcall(self.UpdateDefaultExperienceBar, self)
    C_Timer.After(3, function() pcall(Cluster.UpdateDefaultExperienceBar, Cluster) end)
    for _, func in ipairs(builtCallbacks) do
        local ok, err = pcall(func, container, self.areas)
        if not ok then print(ns.PREFIX .. "Cluster callback failed: " .. tostring(err)) end
    end
    builtCallbacks = {}
end

function Cluster:Enable()
    if container then container:Show() end
end

function Cluster:Disable()
    if container then container:Hide() end
    print(ns.PREFIX .. "Cluster is off. Reload the interface to get the default frames back if they were hidden.")
end

---------------------------------------------------------------------
-- /ggg cluster
---------------------------------------------------------------------
local SECRET_CHECKS = {
    { "UnitHealth", function() return UnitHealth("player") end },
    { "UnitHealthMax", function() return UnitHealthMax("player") end },
    { "UnitPower", function() return UnitPower("player") end },
    { "UnitPowerMax", function() return UnitPowerMax("player") end },
    { "UnitName", function() return (UnitName("player")) end },
}

local function RunCheck()
    if not issecretvalue then
        print(ns.PREFIX .. "this client has no issecretvalue, so values are never secret.")
        return
    end
    print(ns.PREFIX .. ("secret value check, %s:"):format(InCombatLockdown() and "in combat" or "out of combat"))
    for _, check in ipairs(SECRET_CHECKS) do
        local ok, value = pcall(check[2])
        local result = not ok and "error" or (issecretvalue(value) and "SECRET" or "readable")
        print(("  %s: %s"):format(check[1], result))
    end
end

local function OnOff(word)
    if word == "on" then return true end
    if word == "off" then return false end
    return nil
end

ns:RegisterCommand("cluster", function(rest)
    local settings = Cluster.settings
    if not settings then
        print(ns.PREFIX .. "Cluster is not running.")
        return
    end
    local word = rest:lower():match("^(%S*)")
    local arg = rest:match("^%S*%s*(%S*)$") -- keeps its case, frame names have it
    if word == "check" then
        RunCheck()
    elseif word == "bars" then
        Cluster.PrintBarsCheck()
    elseif word == "xp" then
        Cluster.PrintExperienceCheck()
    elseif word == "find" then
        Cluster.PrintFrameFind(arg)
    elseif word == "findtext" then
        Cluster.PrintTextFind((rest:match("^%S*%s*(.-)%s*$")))
    elseif word == "hideframe" then
        local name = (arg or ""):match("^%S+")
        Cluster.settings.hiddenFrames = Cluster.settings.hiddenFrames or {}
        if not name then
            print(ns.PREFIX .. "hidden by name:")
            for hidden in pairs(Cluster.settings.hiddenFrames) do print("  " .. hidden) end
            print("  /ggg cluster hideframe <name> hides a frame from now on, /ggg cluster showframe <name> stops that (after a reload).")
        elseif not _G[name] then
            print(ns.PREFIX .. ("there is no frame named %s. /ggg cluster find <text> looks for one."):format(name))
        else
            Cluster.settings.hiddenFrames[name] = true
            ns:AfterCombat(HideChosenFrames)
            print(ns.PREFIX .. ("hiding %s."):format(name))
        end
    elseif word == "showframe" then
        local name = (arg or ""):match("^%S+")
        if name and Cluster.settings.hiddenFrames and Cluster.settings.hiddenFrames[name] then
            Cluster.settings.hiddenFrames[name] = nil
            print(ns.PREFIX .. ("%s will show again after /reload."):format(name))
        else
            print(ns.PREFIX .. "usage: /ggg cluster showframe <name>, for a frame hidden with hideframe")
        end
    elseif word == "petbar" then
        local button = _G.GGGUIManagerClusterPetAction1
        print(ns.PREFIX .. "pet bar check, pet exists: " .. tostring(UnitExists("pet")))
        print(("  ActionButtonUseKeyDown cvar: %s"):format(tostring(GetCVar and GetCVar("ActionButtonUseKeyDown"))))
        if not button then
            print("  button 1 does not exist.")
        else
            print(("  button 1: shown=%s type1=%s action=%s useOnKeyDown=%s"):format(tostring(button:IsShown()),
                tostring(button:GetAttribute("type1")), tostring(button:GetAttribute("action")),
                tostring(button:GetAttribute("useOnKeyDown"))))
            print(("  GetPetActionInfo(1): %s"):format(tostring((GetPetActionInfo(1)))))
            print(("  PetHasActionBar: %s"):format(tostring(PetHasActionBar and PetHasActionBar())))
        end
    elseif word == "pet" then
        print(ns.PREFIX .. "pet happiness search, pet exists: " .. tostring(UnitExists("pet")))
        local found = {}
        for key, value in pairs(_G) do
            if type(key) == "string" and key:lower():find("happi") then
                found[#found + 1] = key .. " (" .. type(value) .. ")"
            end
        end
        for _, tableName in ipairs({ "C_PetInfo", "C_Pet", "C_StableInfo", "C_UnitAuras" }) do
            local t = _G[tableName]
            if type(t) == "table" then
                for key in pairs(t) do
                    if type(key) == "string" and (key:lower():find("happi") or key:lower():find("mood")) then
                        found[#found + 1] = tableName .. "." .. key
                    end
                end
            end
        end
        table.sort(found)
        print("  names with 'happi': " .. (#found > 0 and table.concat(found, ", ") or "none"))
        local face = _G.PetFrameHappiness
        print(("  PetFrameHappiness: exists=%s shown=%s tooltip=%s"):format(tostring(face ~= nil),
            tostring(face and face.IsShown and face:IsShown()), tostring(face and face.tooltip)))
        print("  UnitHappiness: " .. tostring(_G.UnitHappiness) .. ", GetPetLoyalty: " .. tostring(_G.GetPetLoyalty))
        local api = (C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness
        if api then
            local happiness, damage, loyalty = api()
            print(("  GetPetHappiness returns: happiness=%s damage=%s loyalty=%s"):format(
                tostring(happiness), tostring(damage), tostring(loyalty)))
        end
    elseif word == "hide" and OnOff(arg:lower()) ~= nil then
        settings.hideDefaults = OnOff(arg:lower())
        print(ns.PREFIX .. (settings.hideDefaults
            and "default frames will be hidden. Reload the interface to apply."
            or "default frames will show again. Reload the interface to apply."))
    elseif word == "layout" and OnOff(arg:lower()) ~= nil then
        settings.showLayout = OnOff(arg:lower())
        ApplyPlaceholders()
    else
        print(ns.PREFIX .. "usage: /ggg cluster check | pet | petbar | bars | xp | hide on|off | layout on|off")
        print(("  default frames hidden: %s, layout boxes: %s"):format(
            settings.hideDefaults and "yes" or "no", settings.showLayout and "shown" or "hidden"))
    end
end, "check | pet | petbar | bars | hide on|off | layout on|off")
