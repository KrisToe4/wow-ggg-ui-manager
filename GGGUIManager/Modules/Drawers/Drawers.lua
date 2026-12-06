local addonName, ns = ...

-- Drawers: four panels, one in each quadrant of the screen (top left, bottom left, top right, bottom right). Each is the
-- two outer columns of its quadrant and five rows tall, the cells it reserves in the Layout service (D-074, D-076), and
-- holds a set of tabs. The tabs sit at the screen edge all the time. Click a tab and its drawer slides out with that tab's
-- window in it, click the same tab again and the drawer slides back. Click another tab of the same drawer to swap what it
-- shows.
--
-- Lua has no containers of its own. A frame is the container here: the drawer is a plain frame that holds the tab
-- buttons and the window of the open tab as children, and sliding it moves everything together.
--
-- Other modules add a tab with ns.Drawers:Register{ id, title, icon, quadrant, build, dock }:
--   id      a short name, used in commands and in the saved settings
--   title   the name shown in the tab's tooltip
--   icon    a texture path or file ID for the tab button
--   quadrant "top-left", "top-right", "bottom-left" or "bottom-right", the drawer it starts in (the player can move it
--           with /ggg drawers move). Without it, `side` ("left" or "right") puts it in the top drawer of that side.
--   build   returns the window frame, called the first time the tab opens. The drawer sizes it: every drawer in a
--           quadrant has the same size, so a window must lay itself out to fit whatever size it is given and must not set
--           its own size or position.
--   dock    optional, called once with that frame so the module can drop its own dragging and close button
-- The window must not be a protected frame: it is shown and hidden by the slide, and that is blocked in combat for a
-- protected one. Nothing here touches a frame the game owns.
--
-- /ggg drawers             list the tabs
-- /ggg drawers top left|top right|bottom left|bottom right   open or close that drawer
-- /ggg drawers open <id>   open or close a tab
-- /ggg drawers move <id> <quadrant>
-- /ggg drawers pin <id>    pin or unpin a tab
--
-- Pinning: the small P beside a tab button (or a right-click on the button) pins the tab. A pinned tab keeps its window
-- open in a drawer of its own at the screen edge, and stays open whatever else is clicked. Pinned tabs stack inwards in the
-- order they were pinned inside their own quadrant: the first one against the screen edge, the next one beside it, and so
-- on. The ordinary drawer and the tab buttons move inwards to sit beside the last pinned one. Unpinning a tab closes its window.

local Drawers = {}
ns:RegisterModule("Drawers", Drawers)
ns.Drawers = Drawers
Drawers.active = false

local SLIDE_TIME = 0.18 -- seconds for a drawer to slide
local TAB_WIDTH, TAB_HEIGHT, TAB_GAP = 34, 34, 3
local TAB_TOP = 240 -- how far below the top of the screen the first tab button is in a top drawer, clear of the minimap and the buffs
local TAB_TOP_BOTTOM = 8 -- and how far below the top of a bottom drawer

local tabs, byId = {}, {} -- the registered tabs in order, and by id
local drawers = {} -- by quadrant name

-- The four drawers: their quadrant name, the side of the screen they sit on, and the cells they reserve.
local QUADRANTS = { "top-left", "top-right", "bottom-left", "bottom-right" }
local QUADRANT_CELLS = {
    ["top-left"] = "-5,5:-4,1", ["bottom-left"] = "-5,-1:-4,-5",
    ["top-right"] = "4,5:5,1", ["bottom-right"] = "4,-1:5,-5",
}
local QUADRANT_TITLE = {
    ["top-left"] = "top left", ["top-right"] = "top right", ["bottom-left"] = "bottom left", ["bottom-right"] = "bottom right",
}
local QUADRANT_FRAME = {
    ["top-left"] = "TopLeft", ["top-right"] = "TopRight", ["bottom-left"] = "BottomLeft", ["bottom-right"] = "BottomRight",
}

local defaults = {
    assign = {}, -- [tab id] = quadrant name, the drawer the player chose
    sides = {}, -- [quadrant] = { active = tab id, open = true or false }
    pins = {}, -- [quadrant] = { tab id, ... } the pinned tabs in the order they were pinned
}
local SAVED_VERSION = 2 -- version 2 keys everything by quadrant, version 1 by left and right

-- A drawer is one and a half columns wide. It still reserves its two columns, so the half column next to it stays empty.
local DRAWER_COLUMNS = 1.5

local function SideOfQuadrant(q) return q:find("left", 1, true) and "left" or "right" end

-- The quadrant a tab is in: the one the player chose, else the one it asked for, else the top drawer on its old side.
local function QuadrantOf(tab)
    local q = Drawers.db and Drawers.db.assign[tab.id]
    if not (q and QUADRANT_CELLS[q]) then q = tab.quadrant end
    if not (q and QUADRANT_CELLS[q]) then q = "top-" .. ((tab.side == "left") and "left" or "right") end
    return q
end

-- Where a drawer goes, from the cells it reserved: how far its top is from the top of the screen, its width (one and a
-- half columns of the two it reserves) and its height. Without the Layout module the same cells are worked out here.
local function Geometry(q)
    local L = ns.Layout
    local left, bottom, w, h
    if L and L.active then left, bottom, w, h = L:BoxOf("drawer-" .. q) end
    local height = UIParent:GetHeight()
    if not left then
        w, h = UIParent:GetWidth() / 5, height / 2
        bottom = q:find("top", 1, true) and height / 2 or 0
    end
    return height - (bottom + h), w / 2 * DRAWER_COLUMNS, h
end

---------------------------------------------------------------------
-- Pinned tabs
---------------------------------------------------------------------
local pinHolders = {} -- [tab id] = the frame a pinned tab's window sits in

-- How far in from the screen edge the pinned tabs reach in a quadrant: one drawer width for each tab that is pinned and shown.
local function PinnedWidth(q)
    local list = Drawers.db and Drawers.db.pins and Drawers.db.pins[q]
    local d = drawers[q]
    local count = 0
    for _, id in ipairs(list or {}) do
        if pinHolders[id] and pinHolders[id]:IsShown() then count = count + 1 end
    end
    return count * (d and d.width or 0)
end

---------------------------------------------------------------------
-- Position and sliding
---------------------------------------------------------------------
local function ApplyPosition(d)
    local holder = d.holder
    local p = d.progress
    local eased = p * p * (3 - 2 * p)
    local hidden = (1 - eased) * d.width
    local base = PinnedWidth(d.q) -- the ordinary drawer sits inside the pinned ones
    holder:ClearAllPoints()
    -- The drawer keeps the size of its reserved cells and slides out sideways from the screen edge.
    if d.side == "left" then
        holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", base - hidden, -d.top)
    else
        holder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", hidden - base, -d.top)
    end
end

local function HideContent(d)
    local tab = d.active and byId[d.active]
    if tab and tab.frame then tab.frame:Hide() end
end

local function Save(d)
    if Drawers.db then Drawers.db.sides[d.q] = { active = d.active, open = d.target == 1 } end
end

-- A tab can hold protected buttons (the Inventory item buttons), and then the game does not let addon code move or re-anchor
-- the drawer in combat. So in combat the drawers stay as they are: a slide that is under way pauses, and a request to open,
-- close or move a tab waits and is carried out when combat ends.
-- In combat, is this frame one the game won't let addon code move or show? (Protected, or holding a protected frame.)
local function Protected(frame)
    if not frame then return false end
    local ok, protected = pcall(frame.IsProtected, frame)
    return ok and protected == true
end

-- Can the drawer holding this tab move right now? Out of combat always. In combat only when the drawer, the tab's window
-- and the window it replaces are all free of protected frames (the Inventory item buttons make theirs protected).
local function CanMove(tab)
    if not InCombatLockdown() then return true end
    local d = drawers[QuadrantOf(tab)]
    if not d or Protected(d.holder) or Protected(tab.frame) then return false end
    local old = d.active and byId[d.active]
    return not (old and Protected(old.frame))
end

local told = false
local function WaitForCombat()
    if not told then
        told = true
        print(ns.PREFIX .. "the drawer moves when combat ends.")
        ns:AfterCombat(function() told = false end)
    end
end

local function OnUpdate(holder, elapsed)
    if InCombatLockdown() and Protected(holder) then return end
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
        GameTooltip:SetOwner(self, SideOfQuadrant(QuadrantOf(tab)) == "left" and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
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
        GameTooltip:SetOwner(self, SideOfQuadrant(QuadrantOf(tab)) == "left" and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
        GameTooltip:AddLine(Drawers:IsPinned(tab.id) and "Unpin" or "Pin", 1, 0.82, 0)
        GameTooltip:AddLine(Drawers:IsPinned(tab.id) and "Closes this tab's window." or "Keeps this tab open, stacked inwards in the order pinned.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button.gggPin = pin
    return button
end

-- Puts every tab button of this drawer in its place along the drawer's inner edge, and marks the open one.
local function Layout(d)
    local index = 0
    for _, tab in ipairs(tabs) do
        if QuadrantOf(tab) == d.q then
            if not tab.button then tab.button = MakeButton(d, tab) end
            local button = tab.button
            button:SetParent(d.holder)
            button:ClearAllPoints()
            local y = -((d.q:find("top", 1, true) and TAB_TOP or TAB_TOP_BOTTOM) + index * (TAB_HEIGHT + TAB_GAP))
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

local function MakeDrawer(q)
    local holder = CreateFrame("Frame", "GGGUIManagerDrawer" .. QUADRANT_FRAME[q], UIParent)
    -- The fullscreen layer is above everything the game and the rest of this addon draw on the usual layers (low to
    -- dialog), so nothing shows through the drawer. Only the game's fullscreen dialogs and tooltips are above it.
    holder:SetFrameStrata("FULLSCREEN")
    local top, width, height = Geometry(q)
    holder:SetSize(width, height)
    local d = { q = q, side = SideOfQuadrant(q), holder = holder, progress = 0, target = 0, top = top, width = width,
        height = height }
    holder.drawer = d
    drawers[q] = d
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
    local q = QuadrantOf(tab)
    local d = drawers[q]
    local saved = Drawers.db.sides[q]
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
-- Puts the pinned drawers of a quadrant in their places, first pinned against the screen edge and each next one inside it.
local function PlacePins(q)
    local d = drawers[q]
    if not d then return end
    local index = 0
    for _, id in ipairs(Drawers.db.pins[q]) do
        local holder = pinHolders[id]
        if holder and holder:IsShown() then
            holder:ClearAllPoints()
            holder:SetSize(d.width, d.height)
            local x = index * d.width
            if d.side == "left" then
                holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -d.top)
            else
                holder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -x, -d.top)
            end
            index = index + 1
        end
    end
    ApplyPosition(d)
    Layout(d)
end

-- Puts a tab's window into its own pinned drawer and shows it. Out of combat only.
local function ShowPinned(tab)
    local frame = EnsureFrame(tab)
    if not frame then return false end
    local holder = pinHolders[tab.id]
    if not holder then
        holder = CreateFrame("Frame", "GGGUIManagerPin" .. tab.id, UIParent)
        holder:SetFrameStrata("FULLSCREEN")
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
    local q = QuadrantOf(tab)
    local d = drawers[q]
    if value then
        if d.active == id then
            -- It was open in the ordinary drawer: that drawer closes, and the window moves to its pinned place.
            d.holder:SetScript("OnUpdate", nil)
            d.progress, d.target = 0, 0
            d.active = nil
            Save(d)
        end
        if not ShowPinned(tab) then return false end
        table.insert(self.db.pins[q], id)
    else
        for _, list in pairs(self.db.pins) do
            for index = #list, 1, -1 do
                if list[index] == id then table.remove(list, index) end
            end
        end
        if pinHolders[id] then pinHolders[id]:Hide() end
        if tab.frame then tab.frame:Hide() end
    end
    PlacePins(q)
    return true
end

-- Brings a pin back at login, once the tab has been registered.
local function RestorePin(tab)
    if not Drawers.db then return end
    if InCombatLockdown() then
        ns:AfterCombat(RestorePin, tab)
        return
    end
    for q, list in pairs(Drawers.db.pins) do
        for _, id in ipairs(list) do
            if id == tab.id and not (pinHolders[id] and pinHolders[id]:IsShown()) then
                if ShowPinned(tab) then PlacePins(q) end
            end
        end
    end
end

---------------------------------------------------------------------
-- The minimap
---------------------------------------------------------------------
-- The game's minimap cluster hangs on the left edge of the top right drawer, so it slides in with the drawer and stays in
-- view when the drawer opens. The first try (D-063) only set a point on the cluster, and the game put it back: the cluster
-- is an Edit Mode system frame, and while it counts as being in its default position the right-hand managed frame
-- container owns its anchors. So it is taken out of that container the same way Edit Mode does when you drag it
-- (ignoreFramePositionManager, out of the container, parent UIParent), and the Edit Mode calls that would put it back are
-- hooked so it is moved again.
local MINIMAP_QUADRANT = "top-right"
local MINIMAP_GAP = 4 -- pixels between the cluster and the drawer's edge

local minimapHooked = false
local collectorOffset, collectorHooked -- see PlaceCollector

-- OneForAll's button collector (the card button that opens the bar of other addons' minimap buttons) is anchored to the
-- screen, not to the minimap, so it stayed behind when the minimap moved. It is hung on the same drawer edge, at the same
-- distance from the screen's top right corner that it has when the drawer is closed. The offset is read the first time the
-- button is seen, from where OneForAll put it. OneForAll's own drag-to-move is not supported once this is on.
local function PlaceCollector()
    local button = _G.OneForAllMinimapCollector
    local d = drawers[MINIMAP_QUADRANT]
    if not (button and d and Drawers.db and Drawers.db.minimap) then return end
    local scale = button:GetScale() or 1
    if not collectorOffset then
        local right, top = button:GetRight(), button:GetTop()
        if not (right and top) then return end
        -- Measured from the closed drawer's edge: the right edge of the screen, and the top of the drawer.
        local holderTop = UIParent:GetTop() - d.top
        collectorOffset = { (right * scale - UIParent:GetRight()) / scale, (top * scale - holderTop) / scale }
    end
    if not collectorHooked then
        collectorHooked = true
        hooksecurefunc(button, "SetPoint", function() C_Timer.After(0, PlaceCollector) end)
    end
    local point, relativeTo = button:GetPoint(1)
    if button:GetNumPoints() == 1 and relativeTo == d.holder and point == "TOPRIGHT" then return end
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", d.holder, "TOPLEFT", collectorOffset[1], collectorOffset[2])
end

local function PlaceMinimap()
    local cluster = MinimapCluster
    local d = drawers[MINIMAP_QUADRANT]
    if not (Drawers.db and Drawers.db.minimap and cluster and d) then return end
    PlaceCollector()
    if InCombatLockdown() and Protected(cluster) then
        ns:AfterCombat(PlaceMinimap)
        return
    end
    cluster.ignoreFramePositionManager = true
    local container = cluster.GetManagedFrameContainer and cluster:GetManagedFrameContainer()
    if container and container.RemoveManagedFrame then pcall(container.RemoveManagedFrame, container, cluster) end
    if cluster:GetParent() ~= UIParent then cluster:SetParent(UIParent) end
    -- Already hanging on the drawer: nothing to do.
    local point, relativeTo, relativePoint = cluster:GetPoint(1)
    if cluster:GetNumPoints() == 1 and relativeTo == d.holder and point == "TOPRIGHT" and relativePoint == "TOPLEFT" then return end
    -- The Edit Mode versions of these keep its own books on where a system frame is; the base ones just move the frame.
    local clear = cluster.ClearAllPointsBase or cluster.ClearAllPoints
    local set = cluster.SetPointBase or cluster.SetPoint
    clear(cluster)
    set(cluster, "TOPRIGHT", d.holder, "TOPLEFT", -MINIMAP_GAP, -MINIMAP_GAP)
end

local function HookMinimap()
    if minimapHooked or not MinimapCluster then return end
    minimapHooked = true
    for _, name in ipairs({ "ApplySystemAnchor", "UpdateSystem" }) do
        if type(MinimapCluster[name]) == "function" then
            hooksecurefunc(MinimapCluster, name, function() C_Timer.After(0, PlaceMinimap) end)
        end
    end
end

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
        Layout(drawers[QuadrantOf(def)])
        Restore(def)
        RestorePin(def)
        Drawers:RecordTab(def)
    end
end

-- Tells the Layout service which drawer a tab is in, for /ggg layout list.
function Drawers:RecordTab(tab)
    if ns.Layout and ns.Layout.active then
        pcall(ns.Layout.Tab, ns.Layout, "Drawers", tab.id, QUADRANT_TITLE[QuadrantOf(tab)])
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
    if not CanMove(tab) then
        WaitForCombat()
        ns:AfterCombat(function() Drawers:ToggleTab(id) end)
        return true
    end
    if self:IsPinned(id) then return true end -- a pinned tab stays open
    local d = drawers[QuadrantOf(tab)]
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
    local d = drawers[QuadrantOf(tab)]
    return d ~= nil and d.active == id and d.target == 1
end

-- `noQueue`: when the drawer can't move in combat, say so with false and do nothing, instead of waiting for combat to end.
function Drawers:OpenTab(id, noQueue)
    local tab = byId[id]
    if tab and not CanMove(tab) then
        if noQueue then return false end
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

function Drawers:ToggleDrawer(q)
    local d = drawers[q]
    if not d then return false end
    if InCombatLockdown() then
        WaitForCombat()
        ns:AfterCombat(function() Drawers:ToggleDrawer(q) end)
        return true
    end
    if d.target == 1 then
        Slide(d, 0)
        Save(d)
        Layout(d)
        return true
    end
    local tab = d.active and byId[d.active]
    if not (tab and QuadrantOf(tab) == q) then
        tab = nil
        for _, candidate in ipairs(tabs) do
            if QuadrantOf(candidate) == q then tab = candidate break end
        end
    end
    if not tab then return false end
    return self:ToggleTab(tab.id)
end

function Drawers:Move(id, q)
    local tab = byId[id]
    if not tab then return false, "unknown" end
    if not QUADRANT_CELLS[q] then return false, "quadrant" end
    if InCombatLockdown() then return false, "combat" end
    if self:IsPinned(id) then self:SetPinned(id, false) end
    local from = drawers[QuadrantOf(tab)]
    self.db.assign[id] = q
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
    local to = drawers[q]
    if to then Layout(to) end
    self:RecordTab(tab)
    return true
end

-- The tabs as { id, title, quadrant, side, pinned, open } for the settings window and the list command.
function Drawers:List()
    local list = {}
    for _, tab in ipairs(tabs) do
        local q = QuadrantOf(tab)
        local d = drawers[q]
        list[#list + 1] = {
            id = tab.id, title = tab.title or tab.id, quadrant = q, side = SideOfQuadrant(q), pinned = self:IsPinned(tab.id),
            open = self:IsPinned(tab.id) or (d ~= nil and d.active == tab.id and d.target == 1),
        }
    end
    return list
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Drawers:Init(settings)
    for key in pairs(defaults) do
        if settings[key] == nil then settings[key] = {} end
    end
    if settings.version ~= SAVED_VERSION then
        -- The drawers used to be one on each side, saved as left and right. The tabs go to their quadrant's drawer.
        settings.assign, settings.sides, settings.pins = {}, {}, {}
        settings.version = SAVED_VERSION
    end
    for _, q in ipairs(QUADRANTS) do settings.pins[q] = settings.pins[q] or {} end
    if settings.minimap == nil then settings.minimap = true end -- the minimap follows the top right drawer
    self.db = settings
    return true
end

function Drawers:Enable()
    if self.active then return end
    self.active = true
    if ns.Layout and ns.Layout.active then
        pcall(function(L)
            -- One drawer for each quadrant: two columns wide and five rows tall (D-074).
            for _, q in ipairs(QUADRANTS) do
                L:Reserve({ owner = "Drawers", id = "drawer-" .. q, cells = QUADRANT_CELLS[q] })
            end
        end, ns.Layout)
    end
    local ok, err = pcall(function()
        for _, q in ipairs(QUADRANTS) do MakeDrawer(q) end
        for _, q in ipairs(QUADRANTS) do Layout(drawers[q]) end
        for _, tab in ipairs(tabs) do
            Restore(tab)
            RestorePin(tab)
            Drawers:RecordTab(tab)
        end
    end)
    if not ok then
        self.active = false
        print(ns.PREFIX .. "Drawers failed to start: " .. tostring(err))
        return
    end
    local okMap, errMap = pcall(function()
        HookMinimap()
        PlaceMinimap()
        -- The game lays its frames out again a moment after login.
        C_Timer.After(3, PlaceMinimap)
        C_Timer.After(8, PlaceMinimap) -- OneForAll's collector button may be made later than that
    end)
    if not okMap then print(ns.PREFIX .. "the minimap could not be moved: " .. tostring(errMap)) end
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
    -- A quadrant is written "top left" or "top-left".
    local function Quadrant(a, b)
        if QUADRANT_CELLS[a] then return a end
        if (a == "top" or a == "bottom") and (b == "left" or b == "right") then return a .. "-" .. b end
    end
    local q = Quadrant(word, arg1)
    if q then
        if not Drawers:ToggleDrawer(q) then print(ns.PREFIX .. ("the %s drawer has no tabs."):format(QUADRANT_TITLE[q])) end
    elseif word == "open" and arg1 ~= "" then
        if not Drawers:ToggleTab(arg1) then print(ns.PREFIX .. ("no drawer tab called %s."):format(arg1)) end
    elseif word == "pin" and arg1 ~= "" then
        if not Drawers:Has(arg1) then
            print(ns.PREFIX .. ("no drawer tab called %s."):format(arg1))
        else
            Drawers:SetPinned(arg1, not Drawers:IsPinned(arg1))
            print(ns.PREFIX .. (Drawers:IsPinned(arg1) and ("%s is pinned."):format(arg1) or ("%s is unpinned."):format(arg1)))
        end
    elseif word == "minimap" and (arg1 == "on" or arg1 == "off") then
        Drawers.db.minimap = arg1 == "on"
        if Drawers.db.minimap then
            PlaceMinimap()
            print(ns.PREFIX .. "the minimap follows the top right drawer.")
        else
            print(ns.PREFIX .. "the minimap goes back to where the game puts it after /reload.")
        end
    elseif word == "minimap" then
        print(ns.PREFIX .. "the minimap follows the top right drawer: " .. (Drawers.db.minimap and "on" or "off"))
        print("  /ggg drawers minimap on|off")
    elseif word == "move" and arg1 ~= "" then
        local first, second = (rest or ""):lower():match("^%s*%S+%s+%S+%s+(%S+)%s*(%S*)")
        local target = Quadrant(first or "", second or "")
        local ok, why = Drawers:Move(arg1, target)
        if ok then
            print(ns.PREFIX .. ("moved %s to the %s drawer."):format(arg1, QUADRANT_TITLE[target]))
        elseif why == "unknown" then
            print(ns.PREFIX .. ("no drawer tab called %s."):format(arg1))
        elseif why == "combat" then
            print(ns.PREFIX .. "a tab can't be moved in combat.")
        else
            print(ns.PREFIX .. "usage: /ggg drawers move <tab> top left|top right|bottom left|bottom right")
        end
    else
        local list = Drawers:List()
        print(ns.PREFIX .. ("%d drawer tabs:"):format(#list))
        for _, info in ipairs(list) do
            print(("  %s (%s) in the %s drawer%s%s"):format(info.id, info.title, QUADRANT_TITLE[info.quadrant],
                info.pinned and ", pinned" or "", (info.open and not info.pinned) and ", open" or ""))
        end
        print("  /ggg drawers top left|top right|bottom left|bottom right   open or close that drawer")
        print("  /ggg drawers open <tab>   open or close a tab")
        print("  /ggg drawers move <tab> <quadrant>   such as top left")
        print("  /ggg drawers pin <tab>   pin a tab open, or unpin it (the P beside a tab button does the same)")
        print("  /ggg drawers minimap on|off   the minimap slides in with the top right drawer")
    end
end, "four drawers, one per quadrant, with tabs (/ggg drawers help)")
