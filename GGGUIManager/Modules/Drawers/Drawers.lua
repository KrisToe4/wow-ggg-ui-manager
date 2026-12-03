local addonName, ns = ...

-- Drawers: a panel on the left edge of the screen and one on the right. Each holds a set of tabs. The tabs sit at the
-- screen edge all the time. Click a tab and its drawer slides out with that tab's window in it, click the same tab
-- again and the drawer slides back. Click another tab of the same drawer to swap what it shows.
--
-- Lua has no containers of its own. A frame is the container here: the drawer is a plain frame that holds the tab
-- buttons and the window of the open tab as children, and sliding it moves everything together.
--
-- Other modules add a tab with ns.Drawers:Register{ id, title, icon, side, width, height, build, dock }:
--   id      a short name, used in commands and in the saved settings
--   title   the name shown in the tab's tooltip
--   icon    a texture path or file ID for the tab button
--   side    "left" or "right", where it starts (the player can move it with /ggg drawers move)
--   build   returns the window frame, called the first time the tab opens. The drawer sizes it: every drawer runs the
--           full height of the screen and every tab has the same width, so a window must lay itself out to fit
--           whatever size it is given and must not set its own size or position.
--   dock    optional, called once with that frame so the module can drop its own dragging and close button
-- The window must not be a protected frame: it is shown and hidden by the slide, and that is blocked in combat for a
-- protected one. Nothing here touches a frame the game owns.
--
-- /ggg drawers             list the tabs
-- /ggg drawers left|right  open or close that drawer
-- /ggg drawers open <id>   open or close a tab
-- /ggg drawers move <id> left|right
-- /ggg drawers pin <id>    pin or unpin a tab
-- /ggg drawers minimap on|off   the minimap moves in from the right edge so the right drawer does not cover it (on)
--
-- Pinning: the small P beside a tab button (or a right-click on the button) pins the tab. A pinned tab keeps its window
-- open in a drawer of its own at the screen edge, and stays open whatever else is clicked. Pinned tabs stack inwards in the
-- order they were pinned: the first one against the screen edge, the next one beside it, and so on. The ordinary drawer
-- and the tab buttons move inwards to sit beside the last pinned one. Unpinning a tab closes its window.

local Drawers = {}
ns:RegisterModule("Drawers", Drawers)
ns.Drawers = Drawers
Drawers.active = false

local SLIDE_TIME = 0.18 -- seconds for a drawer to slide
local TAB_WIDTH, TAB_HEIGHT, TAB_GAP = 34, 34, 3
local TAB_TOP = 240 -- how far below the top of the screen the first tab button is, clear of the minimap and the buffs
Drawers.WIDTH = 380 -- the width of every drawer, whichever tab is open

local tabs, byId = {}, {} -- the registered tabs in order, and by id
local drawers = {} -- ["left"] and ["right"]

local defaults = {
    assign = {}, -- [tab id] = "left" or "right", the side the player chose
    sides = {}, -- [side] = { active = tab id, open = true or false }
    pins = {}, -- [side] = { tab id, ... } the pinned tabs in the order they were pinned
}

local function SideOf(tab)
    local side = (Drawers.db and Drawers.db.assign[tab.id]) or tab.side or "right"
    if side ~= "left" then side = "right" end
    return side
end

---------------------------------------------------------------------
-- Pinned tabs
---------------------------------------------------------------------
local pinHolders = {} -- [tab id] = the frame a pinned tab's window sits in

-- How far in from the screen edge the pinned tabs reach on a side: one drawer width for each tab that is pinned and shown.
local function PinnedWidth(side)
    local list = Drawers.db and Drawers.db.pins and Drawers.db.pins[side]
    local count = 0
    for _, id in ipairs(list or {}) do
        if pinHolders[id] and pinHolders[id]:IsShown() then count = count + 1 end
    end
    return count * Drawers.WIDTH
end

---------------------------------------------------------------------
-- Position and sliding
---------------------------------------------------------------------
local function ApplyPosition(d)
    local holder = d.holder
    local p = d.progress
    local eased = p * p * (3 - 2 * p)
    local hidden = (1 - eased) * holder:GetWidth()
    local base = PinnedWidth(d.side) -- the ordinary drawer sits inside the pinned ones
    holder:ClearAllPoints()
    -- Both top and bottom corners are anchored, so the drawer runs the full height of the screen.
    if d.side == "left" then
        holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", base - hidden, 0)
        holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", base - hidden, 0)
    else
        holder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", hidden - base, 0)
        holder:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", hidden - base, 0)
    end
    if d.side == "right" then Drawers:UpdateMinimap() end
end

local function HideContent(d)
    local tab = d.active and byId[d.active]
    if tab and tab.frame then tab.frame:Hide() end
end

local function Save(d)
    if Drawers.db then Drawers.db.sides[d.side] = { active = d.active, open = d.target == 1 } end
end

-- A tab can hold protected buttons (the Inventory item buttons), and then the game does not let addon code move or re-anchor
-- the drawer in combat. So in combat the drawers stay as they are: a slide that is under way pauses, and a request to open,
-- close or move a tab waits and is carried out when combat ends.
local told = false
local function WaitForCombat()
    if not told then
        told = true
        print(ns.PREFIX .. "the drawer moves when combat ends.")
        ns:AfterCombat(function() told = false end)
    end
end

local function OnUpdate(holder, elapsed)
    if InCombatLockdown() then return end
    local d = holder.drawer
    local step = elapsed / SLIDE_TIME
    if d.target > d.progress then
        d.progress = math.min(d.target, d.progress + step)
    else
        d.progress = math.max(d.target, d.progress - step)
    end
    ApplyPosition(d)
    if d.progress == d.target then
        holder:SetScript("OnUpdate", nil) -- it only runs while a drawer is sliding
        if d.target == 0 then HideContent(d) end
    end
end

local function Slide(d, target)
    d.target = target
    if d.progress == target then
        ApplyPosition(d)
        if target == 0 then HideContent(d) end
        return
    end
    d.holder:SetScript("OnUpdate", OnUpdate)
end

---------------------------------------------------------------------
-- Tab buttons
---------------------------------------------------------------------
local function MakeButton(d, tab)
    local button = CreateFrame("Button", nil, d.holder)
    button:SetSize(TAB_WIDTH, TAB_HEIGHT)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.92)
    button.gggSelected = button:CreateTexture(nil, "BORDER")
    button.gggSelected:SetAllPoints()
    button.gggSelected:SetColorTexture(1, 0.82, 0, 0.30)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    icon:SetTexture(tab.icon or "Interface\\Icons\\INV_Misc_Note_01")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.gggIcon = icon
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.15)
    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            Drawers:SetPinned(tab.id, not Drawers:IsPinned(tab.id))
        else
            Drawers:ToggleTab(tab.id)
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, SideOf(tab) == "left" and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
        GameTooltip:AddLine(tab.title or tab.id, 1, 0.82, 0)
        if Drawers:IsPinned(tab.id) then
            GameTooltip:AddLine("Pinned: it stays open", 0.55, 1, 0.55)
            GameTooltip:AddLine("Right-click, or the P, to unpin and close it", 0.8, 0.8, 0.8)
        else
            GameTooltip:AddLine("Click to open or close", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Right-click, or the P, to pin it open", 0.8, 0.8, 0.8)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The pin: a small strip on the tab's inner side.
    local pin = CreateFrame("Button", nil, button)
    pin:SetSize(14, TAB_HEIGHT)
    local pinBg = pin:CreateTexture(nil, "BACKGROUND")
    pinBg:SetAllPoints()
    pinBg:SetColorTexture(0.06, 0.06, 0.08, 0.92)
    pin.label = pin:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pin.label:SetPoint("CENTER")
    pin.label:SetText("P")
    local pinHighlight = pin:CreateTexture(nil, "HIGHLIGHT")
    pinHighlight:SetAllPoints()
    pinHighlight:SetColorTexture(1, 1, 1, 0.15)
    pin:SetScript("OnClick", function() Drawers:SetPinned(tab.id, not Drawers:IsPinned(tab.id)) end)
    pin:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, SideOf(tab) == "left" and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
        GameTooltip:AddLine(Drawers:IsPinned(tab.id) and "Unpin" or "Pin", 1, 0.82, 0)
        GameTooltip:AddLine(Drawers:IsPinned(tab.id) and "Closes this tab's window." or "Keeps this tab open, stacked inwards in the order pinned.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button.gggPin = pin
    return button
end

-- Puts every tab button of this side in its place along the drawer's inner edge, and marks the open one.
local function Layout(d)
    local index = 0
    for _, tab in ipairs(tabs) do
        if SideOf(tab) == d.side then
            if not tab.button then tab.button = MakeButton(d, tab) end
            local button = tab.button
            button:SetParent(d.holder)
            button:ClearAllPoints()
            local y = -(TAB_TOP + index * (TAB_HEIGHT + TAB_GAP))
            if d.side == "left" then
                button:SetPoint("TOPLEFT", d.holder, "TOPRIGHT", 0, y)
            else
                button:SetPoint("TOPRIGHT", d.holder, "TOPLEFT", 0, y)
            end
            button:Show()
            local pinned = Drawers:IsPinned(tab.id)
            button.gggSelected:SetShown(pinned or (d.active == tab.id and d.target == 1))
            local pin = button.gggPin
            if pin then
                pin:ClearAllPoints()
                if d.side == "left" then
                    pin:SetPoint("LEFT", button, "RIGHT", 1, 0)
                else
                    pin:SetPoint("RIGHT", button, "LEFT", -1, 0)
                end
                if pinned then pin.label:SetTextColor(1, 0.82, 0) else pin.label:SetTextColor(0.5, 0.5, 0.5) end
            end
            Drawers:ApplyBadge(tab)
            index = index + 1
        elseif tab.button and tab.button:GetParent() == d.holder then
            tab.button:Hide()
        end
    end
end

---------------------------------------------------------------------
-- Showing a tab's window
---------------------------------------------------------------------
local function EnsureFrame(tab)
    if tab.frame then return tab.frame end
    local ok, frame = pcall(tab.build)
    if not ok or not frame then
        print(ns.PREFIX .. ("drawer tab %s could not be made: %s"):format(tab.id, tostring(frame)))
        return nil
    end
    tab.frame = frame
    if tab.dock then
        local okDock, err = pcall(tab.dock, frame)
        if not okDock then print(ns.PREFIX .. ("drawer tab %s: %s"):format(tab.id, tostring(err))) end
    end
    return frame
end

-- Puts a tab's window into the drawer and shows it in place of the one before. The slide is a separate step.
local function Select(d, tab)
    local frame = EnsureFrame(tab)
    if not frame then return false end
    local old = d.active and byId[d.active]
    if old and old ~= tab and old.frame then old.frame:Hide() end
    frame:SetParent(d.holder)
    frame:SetFrameStrata("FULLSCREEN") -- a window sets its own layer when it is made, so it is set again here
    frame:ClearAllPoints()
    frame:SetAllPoints(d.holder)
    d.active = tab.id
    frame:Show()
    ApplyPosition(d)
    return true
end

local function MakeDrawer(side)
    local holder = CreateFrame("Frame", "GGGUIManagerDrawer" .. (side == "left" and "Left" or "Right"), UIParent)
    -- The fullscreen layer is above everything the game and the rest of this addon draw on the usual layers (low to
    -- dialog), so nothing shows through the drawer. Only the game's fullscreen dialogs and tooltips are above it.
    holder:SetFrameStrata("FULLSCREEN")
    holder:SetWidth(Drawers.WIDTH)
    local d = { side = side, holder = holder, progress = 0, target = 0 }
    holder.drawer = d
    drawers[side] = d
    ApplyPosition(d)
    return d
end

-- Brings back what was open when the game was last closed, once the tab it was showing has been registered.
local Restore
function Restore(tab)
    if InCombatLockdown() then
        ns:AfterCombat(Restore, tab)
        return
    end
    local side = SideOf(tab)
    local d = drawers[side]
    local saved = Drawers.db.sides[side]
    if d and saved and saved.open and saved.active == tab.id and d.progress == 0 and d.target == 0 then
        if Select(d, tab) then
            d.progress, d.target = 1, 1
            ApplyPosition(d)
            Layout(d)
        end
    end
end

---------------------------------------------------------------------
-- Pinning
---------------------------------------------------------------------
-- Puts the pinned drawers of a side in their places, first pinned against the screen edge and each next one inside it.
local function PlacePins(side)
    local index = 0
    for _, id in ipairs(Drawers.db.pins[side]) do
        local holder = pinHolders[id]
        if holder and holder:IsShown() then
            holder:ClearAllPoints()
            local x = index * Drawers.WIDTH
            if side == "left" then
                holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, 0)
                holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, 0)
            else
                holder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -x, 0)
                holder:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -x, 0)
            end
            index = index + 1
        end
    end
    local d = drawers[side]
    if d then
        ApplyPosition(d)
        Layout(d)
    end
end

-- Puts a tab's window into its own pinned drawer and shows it. Out of combat only.
local function ShowPinned(tab)
    local frame = EnsureFrame(tab)
    if not frame then return false end
    local holder = pinHolders[tab.id]
    if not holder then
        holder = CreateFrame("Frame", "GGGUIManagerPin" .. tab.id, UIParent)
        holder:SetFrameStrata("FULLSCREEN")
        holder:SetWidth(Drawers.WIDTH)
        pinHolders[tab.id] = holder
    end
    frame:SetParent(holder)
    frame:SetFrameStrata("FULLSCREEN")
    frame:ClearAllPoints()
    frame:SetAllPoints(holder)
    holder:Show()
    frame:Show()
    return true
end

function Drawers:IsPinned(id)
    if not (self.db and self.db.pins) then return false end
    for _, list in pairs(self.db.pins) do
        for _, pinnedId in ipairs(list) do
            if pinnedId == id then return true end
        end
    end
    return false
end

-- Pins a tab or unpins it. Pinning closes the tab in the ordinary drawer if it was open there, and shows it in a pinned
-- drawer of its own. Unpinning closes it.
function Drawers:SetPinned(id, value)
    local tab = byId[id]
    if not (self.active and tab) then return false end
    value = value and true or false
    if self:IsPinned(id) == value then return true end
    if InCombatLockdown() then
        WaitForCombat()
        ns:AfterCombat(function() Drawers:SetPinned(id, value) end)
        return true
    end
    local side = SideOf(tab)
    local d = drawers[side]
    if value then
        if d.active == id then
            -- It was open in the ordinary drawer: that drawer closes, and the window moves to its pinned place.
            d.holder:SetScript("OnUpdate", nil)
            d.progress, d.target = 0, 0
            d.active = nil
            Save(d)
        end
        if not ShowPinned(tab) then return false end
        table.insert(self.db.pins[side], id)
    else
        for _, list in pairs(self.db.pins) do
            for index = #list, 1, -1 do
                if list[index] == id then table.remove(list, index) end
            end
        end
        if pinHolders[id] then pinHolders[id]:Hide() end
        if tab.frame then tab.frame:Hide() end
    end
    PlacePins(side)
    return true
end

-- Brings a pin back at login, once the tab has been registered.
local function RestorePin(tab)
    if not Drawers.db then return end
    if InCombatLockdown() then
        ns:AfterCombat(RestorePin, tab)
        return
    end
    for side, list in pairs(Drawers.db.pins) do
        for _, id in ipairs(list) do
            if id == tab.id and not (pinHolders[id] and pinHolders[id]:IsShown()) then
                if ShowPinned(tab) then PlacePins(side) end
            end
        end
    end
end

---------------------------------------------------------------------
-- The minimap steps aside for the right drawer
---------------------------------------------------------------------
-- The minimap sits in the top right corner, where the right drawer slides over it. So the minimap is moved in from the
-- right edge by however far the pinned drawers and the ordinary drawer reach in, and moves back as they go. Only its
-- anchor offset changes. The anchor the game gave it (its place in Edit Mode, or wherever it was) is read and remembered,
-- and read again whenever something else has moved it, so this adds to the game's place and never replaces it.
local minimapState = {}

function Drawers:UpdateMinimap()
    local frame = _G.MinimapCluster
    local d = drawers.right
    if not (frame and d and self.db) then return end
    local p = d.progress
    local eased = p * p * (3 - 2 * p)
    local inset = (self.db.minimap ~= false) and (PinnedWidth("right") + eased * Drawers.WIDTH) or 0
    if inset == minimapState.last and minimapState.set then return end
    if InCombatLockdown() then
        if not minimapState.waiting then
            minimapState.waiting = true
            ns:AfterCombat(function()
                minimapState.waiting = false
                Drawers:UpdateMinimap()
            end)
        end
        return
    end
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if not point then return end
    local set = minimapState.set
    if not minimapState.base or not set or point ~= set.point or math.abs(x - set.x) > 0.5 or math.abs(y - set.y) > 0.5 then
        minimapState.base = { point, relative, relativePoint, x, y } -- something else placed it: that is the new home
    end
    local base = minimapState.base
    if not (base[3] and base[3]:find("RIGHT")) then return end -- only a minimap anchored to the right moves
    local newX = base[4] - inset
    frame:ClearAllPoints()
    frame:SetPoint(base[1], base[2], base[3], newX, base[5])
    minimapState.set = { point = base[1], x = newX, y = base[5] }
    minimapState.last = inset
end

-- The game places its frames again at login and when the layout changes, so the minimap is looked at again then.
local minimapEvents = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    pcall(minimapEvents.RegisterEvent, minimapEvents, event)
end
minimapEvents:SetScript("OnEvent", function()
    minimapState.last = nil
    C_Timer.After(1, function() if Drawers.active then Drawers:UpdateMinimap() end end)
end)

---------------------------------------------------------------------
-- Public functions
---------------------------------------------------------------------
function Drawers:Register(def)
    if type(def) ~= "table" or type(def.id) ~= "string" or type(def.build) ~= "function" then
        error("Drawers:Register needs a table with an id and a build function")
    end
    if byId[def.id] then return end
    tabs[#tabs + 1] = def
    byId[def.id] = def
    if self.active then
        Layout(drawers[SideOf(def)])
        Restore(def)
        RestorePin(def)
    end
end

-- A short text on the tab's button in place of its icon (a count, for example), or nothing when text is nil. r, g, b is
-- its colour. A tab's module sets it and changes it whenever the number changes.
function Drawers:SetBadge(id, text, r, g, b)
    local tab = byId[id]
    if not tab then return end
    tab.badge, tab.badgeColor = text, { r or 1, g or 1, b or 1 }
    self:ApplyBadge(tab)
end

function Drawers:ApplyBadge(tab)
    local button = tab.button
    if not button then return end
    if not button.gggBadge then
        button.gggBadge = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
        button.gggBadge:SetPoint("CENTER", button, "CENTER", 0, -2)
        button.gggBadge:SetDrawLayer("OVERLAY", 7)
        button.gggBadge:SetShadowOffset(1, -1)
        button.gggBadge:SetShadowColor(0, 0, 0, 1)
    end
    local text = tab.badge
    button.gggBadge:SetText(text or "")
    if tab.badgeColor then button.gggBadge:SetTextColor(unpack(tab.badgeColor)) end
    -- The count sits on top of the icon, which stays visible.
    button.gggIcon:SetAlpha(1)
end

-- True when this tab exists and the drawers are running, so a module can send its own toggle here.
function Drawers:Has(id)
    return self.active and byId[id] ~= nil
end

function Drawers:ToggleTab(id)
    local tab = byId[id]
    if not (self.active and tab) then return false end
    if InCombatLockdown() then
        WaitForCombat()
        ns:AfterCombat(function() Drawers:ToggleTab(id) end)
        return true
    end
    if self:IsPinned(id) then return true end -- a pinned tab stays open
    local d = drawers[SideOf(tab)]
    if d.active == id and d.target == 1 then
        Slide(d, 0)
    elseif Select(d, tab) then
        Slide(d, 1)
    end
    Save(d)
    Layout(d)
    return true
end

-- True when the tab is the one showing in its drawer and the drawer is open.
function Drawers:IsTabOpen(id)
    local tab = byId[id]
    if not (self.active and tab) then return false end
    if self:IsPinned(id) then return true end
    local d = drawers[SideOf(tab)]
    return d ~= nil and d.active == id and d.target == 1
end

function Drawers:OpenTab(id)
    if InCombatLockdown() then
        WaitForCombat()
        ns:AfterCombat(function() Drawers:OpenTab(id) end)
        return true
    end
    if byId[id] and not self:IsTabOpen(id) then return self:ToggleTab(id) end
    return false
end

function Drawers:CloseTab(id)
    if InCombatLockdown() then
        if self:IsTabOpen(id) then
            WaitForCombat()
            ns:AfterCombat(function() Drawers:CloseTab(id) end)
        end
        return true
    end
    if self:IsTabOpen(id) then return self:ToggleTab(id) end
    return false
end

function Drawers:ToggleSide(side)
    local d = drawers[side]
    if not d then return false end
    if InCombatLockdown() then
        WaitForCombat()
        ns:AfterCombat(function() Drawers:ToggleSide(side) end)
        return true
    end
    if d.target == 1 then
        Slide(d, 0)
        Save(d)
        Layout(d)
        return true
    end
    local tab = d.active and byId[d.active]
    if not (tab and SideOf(tab) == side) then
        tab = nil
        for _, candidate in ipairs(tabs) do
            if SideOf(candidate) == side then tab = candidate break end
        end
    end
    if not tab then return false end
    return self:ToggleTab(tab.id)
end

function Drawers:Move(id, side)
    local tab = byId[id]
    if not tab then return false, "unknown" end
    if side ~= "left" and side ~= "right" then return false, "side" end
    if InCombatLockdown() then return false, "combat" end
    if self:IsPinned(id) then self:SetPinned(id, false) end
    local from = drawers[SideOf(tab)]
    self.db.assign[id] = side
    if from and from.active == id then
        -- The drawer it was in closes at once, so the window is free to go into the other one.
        from.holder:SetScript("OnUpdate", nil)
        from.progress, from.target = 0, 0
        ApplyPosition(from)
        if tab.frame then tab.frame:Hide() end
        from.active = nil
        Save(from)
    end
    if from then Layout(from) end
    local to = drawers[side]
    if to then Layout(to) end
    return true
end

-- The tabs as { id, title, side, open } for the settings window and the list command.
function Drawers:List()
    local list = {}
    for _, tab in ipairs(tabs) do
        local side = SideOf(tab)
        local d = drawers[side]
        list[#list + 1] = {
            id = tab.id, title = tab.title or tab.id, side = side, pinned = self:IsPinned(tab.id),
            open = self:IsPinned(tab.id) or (d ~= nil and d.active == tab.id and d.target == 1),
        }
    end
    return list
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Drawers:Init(settings)
    for key, value in pairs(defaults) do
        if settings[key] == nil then settings[key] = {} end
    end
    settings.pins.left = settings.pins.left or {}
    settings.pins.right = settings.pins.right or {}
    self.db = settings
    return true
end

function Drawers:Enable()
    if self.active then return end
    self.active = true
    local ok, err = pcall(function()
        MakeDrawer("left")
        MakeDrawer("right")
        for _, tab in ipairs(tabs) do SideOf(tab) end
        Layout(drawers.left)
        Layout(drawers.right)
        for _, tab in ipairs(tabs) do
            Restore(tab)
            RestorePin(tab)
        end
    end)
    if not ok then
        self.active = false
        print(ns.PREFIX .. "Drawers failed to start: " .. tostring(err))
    end
end

-- The tabs' windows are children of the drawers, so the drawers stay until the next reload.
function Drawers:Disable()
    if self.active then print(ns.PREFIX .. "Drawers: turned off. The drawers go away after /reload.") end
end

---------------------------------------------------------------------
-- Commands: /ggg drawers
---------------------------------------------------------------------
ns:RegisterCommand("drawers", function(rest)
    if not (Drawers.db and Drawers.active) then
        print(ns.PREFIX .. "Drawers is not running.")
        return
    end
    local word, arg1, arg2 = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)%s*(%S*)")
    if word == "left" or word == "right" then
        if not Drawers:ToggleSide(word) then print(ns.PREFIX .. ("the %s drawer has no tabs."):format(word)) end
    elseif word == "open" and arg1 ~= "" then
        if not Drawers:ToggleTab(arg1) then print(ns.PREFIX .. ("no drawer tab called %s."):format(arg1)) end
    elseif word == "minimap" and (arg1 == "on" or arg1 == "off") then
        Drawers.db.minimap = arg1 == "on"
        minimapState.last = nil
        Drawers:UpdateMinimap()
        print(ns.PREFIX .. (arg1 == "on" and "the minimap moves in when the right drawer opens." or "the minimap stays where the game put it."))
    elseif word == "pin" and arg1 ~= "" then
        if not Drawers:Has(arg1) then
            print(ns.PREFIX .. ("no drawer tab called %s."):format(arg1))
        else
            Drawers:SetPinned(arg1, not Drawers:IsPinned(arg1))
            print(ns.PREFIX .. (Drawers:IsPinned(arg1) and ("%s is pinned."):format(arg1) or ("%s is unpinned."):format(arg1)))
        end
    elseif word == "move" and arg1 ~= "" then
        local ok, why = Drawers:Move(arg1, arg2)
        if ok then
            print(ns.PREFIX .. ("moved %s to the %s drawer."):format(arg1, arg2))
        elseif why == "unknown" then
            print(ns.PREFIX .. ("no drawer tab called %s."):format(arg1))
        else
            print(ns.PREFIX .. "usage: /ggg drawers move <tab> left|right")
        end
    else
        local list = Drawers:List()
        print(ns.PREFIX .. ("%d drawer tabs:"):format(#list))
        for _, info in ipairs(list) do
            print(("  %s (%s) on the %s%s%s"):format(info.id, info.title, info.side, info.pinned and ", pinned" or "",
                (info.open and not info.pinned) and ", open" or ""))
        end
        print("  /ggg drawers left|right   open or close that drawer")
        print("  /ggg drawers open <tab>   open or close a tab")
        print("  /ggg drawers move <tab> left|right")
        print("  /ggg drawers pin <tab>   pin a tab open, or unpin it (the P beside a tab button does the same)")
        print("  /ggg drawers minimap on|off   the minimap moves in so the right drawer does not cover it")
    end
end, "left and right drawers with tabs (/ggg drawers help)")
