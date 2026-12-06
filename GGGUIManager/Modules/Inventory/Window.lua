local addonName, ns = ...
local Inventory = ns.Inventory

-- The inventory window: a header with the slots used, and a scrolling column of areas. Each area has a title bar (click
-- it to fold the area) and its items as a grid of icons or as a list of icon and name. The item buttons are the game's
-- own bag buttons, so clicking, dragging, splitting, Shift-click linking and tooltips behave as in the bags. A button
-- is moved from one item to another as the list changes, so it is given the bag and slot it now shows.
-- Using an item in combat (right-click) is a protected action that the game's button does not allow from an addon.
-- The Bags window uses secure buttons for that. This window does not yet.

local Window = {}
Inventory.Window = Window

local GAP = 4
local TITLE_HEIGHT = 22
local AREA_GAP = 8
local PINNED_TITLE, PINNED_GAP = 18, 4 -- the ammo and bags areas have a slimmer title bar and less space between them
local LIST_ROW = 24

local container, scroll, child, countText, moneyText, footer
local bagParents, pinnedParents, pool, titles, labels = {}, {}, {}, {}, {}
local childWindows = {} -- [area id] = the child window of a pinned area
local CHILD_WIDTH, CHILD_CHROME = 300, 40 -- width of a child window and the height of its title and edges

-- These areas are pinned to the bottom of the window, outside the scrolling list, in this order from the top down: the
-- ammo, and under it the bags. They stay in view however long the list above them gets. Each is only a bar there: click
-- it and its items open in a child window attached to the side of this one (see ChildWindow).
local PINNED = { ammo = true, bags = true }
local queued, dirty, waitingForCombat = false, false, false

local function Texture(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(r, g, b, a)
    return texture
end

---------------------------------------------------------------------
-- Item buttons
---------------------------------------------------------------------
-- The frame that holds the buttons of one bag. pinnedHost is the body of a child window for the pinned areas.
local function BagParent(bag, pinnedHost)
    local parents, host = bagParents, child
    if pinnedHost then
        pinnedParents[pinnedHost] = pinnedParents[pinnedHost] or {}
        parents, host = pinnedParents[pinnedHost], pinnedHost
    end
    local parent = parents[bag]
    if parent then return parent end
    parent = CreateFrame("Frame", nil, host)
    parent:SetAllPoints(host)
    parent:SetID(bag)
    -- The stock item button template asks its parent a few questions about itself.
    parent.GetBagID = function() return bag end
    parent.IsCombinedBagContainer = function() return true end
    parent.IsBackpack = function() return bag == 0 end
    parent.MatchesBagID = function(_, id) return id == bag end
    parents[bag] = parent
    return parent
end

local function NewButton(index)
    local button = CreateFrame("ItemButton", "GGGUIManagerInventoryItem" .. index, BagParent(0),
        "ContainerFrameItemButtonTemplate, SecureActionButtonTemplate")
    -- Using an item (right-click) is protected, so addon code can't do it from the stock click handler. The game's secure
    -- action does it instead, as a "/use bag slot" macro that Fill points at the slot. Everything else about a click
    -- (picking up, splitting, linking, dressing up) is still the stock handler, run from PreClick. This is the same way
    -- the Bags module does it. Clicks with Shift, Ctrl or Alt held are left to the stock handler.
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetAttribute("useOnKeyDown", false)
    for _, modifier in ipairs({ "shift-", "ctrl-", "alt-", "ctrl-shift-", "alt-shift-", "alt-ctrl-", "alt-ctrl-shift-" }) do
        button:SetAttribute(modifier .. "type2", "noop")
        button:SetAttribute(modifier .. "type1", "noop")
    end
    local stockOnClick = button.OnClick
    button.OnClick = function(self, mouseButton, down)
        if down ~= nil then return end -- the real click script passes `down`; drag handlers call this without it
        stockOnClick(self, mouseButton)
    end
    button:SetScript("PreClick", function(self, mouseButton)
        local modified = IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown()
        if mouseButton == "RightButton" and not modified then return end -- the secure action uses the item
        if mouseButton == "LeftButton" and not modified then
            -- While a spell is waiting for a target (Disenchant, enchants...), a left-click hands it the item. That is
            -- the protected use action too, so the secure macro does it, switched on for this click only.
            local targeting = (SpellCanTargetItem and SpellCanTargetItem()) or (SpellCanTargetItemID and SpellCanTargetItemID())
            if not InCombatLockdown() then self:SetAttribute("type1", targeting and "macro" or nil) end
            if targeting then return end
        end
        stockOnClick(self, mouseButton)
    end)
    -- The game's blue "new item" glow is wider than the button and covers its neighbours, so it is kept off.
    for _, name in ipairs({ "NewItemTexture", "BattlepayItemTexture" }) do
        local glow = button[name]
        if glow then
            glow:Hide()
            glow:HookScript("OnShow", glow.Hide)
        end
    end
    for _, name in ipairs({ "flashAnim", "newitemglowAnim" }) do
        local animation = button[name]
        if animation and animation.HookScript then
            animation:HookScript("OnPlay", animation.Stop)
        end
    end
    -- A green frame for what you have equipped. It stays inside the button so it never covers a neighbour.
    button.gggEquipped = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = button:CreateTexture(nil, "OVERLAY", nil, 3)
        edge:SetColorTexture(0.2, 1, 0.3, 1)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT")
            edge:SetPoint(side .. "RIGHT")
            edge:SetHeight(2)
        else
            edge:SetPoint("TOP" .. side)
            edge:SetPoint("BOTTOM" .. side)
            edge:SetWidth(2)
        end
        edge:Hide()
        button.gggEquipped[#button.gggEquipped + 1] = edge
    end
    button.gggLabel = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    button.gggLabel:SetJustifyH("LEFT")
    button.gggLabel:SetWordWrap(false)
    pool[index] = button
    return button
end

local function Fill(button, entry, size, list, pinnedHost, hostWidth)
    local parent = BagParent(entry.bag, pinnedHost)
    if button:GetParent() ~= parent then button:SetParent(parent) end
    button:SetID(entry.slot)
    button.gggBag, button.gggSlot = entry.bag, entry.slot
    button:SetAttribute("macrotext", "/use " .. entry.bag .. " " .. entry.slot)
    button:SetAttribute("type2", "macro")
    button:SetSize(size, size)
    SetItemButtonTexture(button, entry.icon)
    SetItemButtonCount(button, entry.count)
    if SetItemButtonQuality then SetItemButtonQuality(button, entry.quality, entry.link) end
    local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
    SetItemButtonDesaturated(button, info and info.isLocked or false)
    button.hasItem = 1
    if button.NewItemTexture then button.NewItemTexture:Hide() end
    if button.BattlepayItemTexture then button.BattlepayItemTexture:Hide() end
    for _, name in ipairs({ "flashAnim", "newitemglowAnim" }) do
        if button[name] and button[name]:IsPlaying() then button[name]:Stop() end
    end
    local cooldown = button.Cooldown or _G[button:GetName() .. "Cooldown"]
    if cooldown and CooldownFrame_Set then
        local ok, start, duration, enable = pcall(C_Container.GetContainerItemCooldown, entry.bag, entry.slot)
        if ok then CooldownFrame_Set(cooldown, start or 0, duration or 0, (enable == true or enable == 1) and 1 or 0) end
    end
    local mark = entry.equipped and Inventory.db.markEquipped
    for _, edge in ipairs(button.gggEquipped) do edge:SetShown(mark and true or false) end
    if list then
        local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
        button.gggLabel:ClearAllPoints()
        button.gggLabel:SetPoint("LEFT", button, "RIGHT", 6, 0)
        button.gggLabel:SetWidth((hostWidth or child:GetWidth()) - size - 12)
        button.gggLabel:SetText(entry.name)
        if color then button.gggLabel:SetTextColor(color.r, color.g, color.b) else button.gggLabel:SetTextColor(1, 1, 1) end
        button.gggLabel:Show()
    else
        button.gggLabel:Hide()
    end
end

---------------------------------------------------------------------
-- Title bars
---------------------------------------------------------------------
local function Title(index)
    local bar = titles[index]
    if bar then return bar end
    bar = CreateFrame("Button", nil, child)
    bar:SetHeight(TITLE_HEIGHT)
    bar.bg = Texture(bar, "BACKGROUND", 0.45, 0.4, 0.25, 0.25)
    bar.bg:SetAllPoints()
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bar.text:SetPoint("LEFT", bar, "LEFT", 8, 0)
    local highlight = Texture(bar, "HIGHLIGHT", 1, 1, 1, 0.08)
    highlight:SetAllPoints()
    bar:SetScript("OnClick", function(self)
        if PINNED[self.areaId] then
            Window:ToggleChild(self.areaId)
            return
        end
        local area = Inventory.db.areas[self.areaId]
        area.collapsed = not area.collapsed
        Window:Refresh(true)
    end)
    bar:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.areaTitle, 1, 0.82, 0)
        if PINNED[self.areaId] then
            GameTooltip:AddLine("Click to open or close its window at the side of this one.", 1, 1, 1)
        else
            GameTooltip:AddLine("Click to fold or open this area.", 1, 1, 1)
        end
        GameTooltip:AddLine("Its look is set in the settings window.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
    titles[index] = bar
    return bar
end

---------------------------------------------------------------------
-- The bag slots
---------------------------------------------------------------------
-- One button for the backpack and one for each bag slot, so the bags can be changed here: drop a bag on a slot, or pick
-- one up with a click and click another slot. Each shows how many slots are free in it.
local bagButtons = {}

local function InventorySlot(bag)
    local get = (C_Container and C_Container.ContainerIDToInventoryID) or ContainerIDToInventoryID
    if not get or bag == 0 then return nil end
    local ok, slot = pcall(get, bag)
    return ok and slot or nil
end

-- The bags to show, in order: the backpack, then every bag slot the client has.
local function BagList()
    local list = { 0 }
    for bag = 1, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        if InventorySlot(bag) then list[#list + 1] = bag end
    end
    return list
end

local function UpdateBag(button)
    local bag = button.bag
    local total = C_Container.GetContainerNumSlots(bag) or 0
    local free = C_Container.GetContainerNumFreeSlots(bag) or 0
    local texture
    if bag == 0 then
        texture = "Interface\\Buttons\\Button-Backpack-Up"
    else
        texture = GetInventoryItemTexture("player", button.slot)
    end
    if texture then
        button.icon:SetTexture(texture)
        button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        button.icon:SetAlpha(1)
    else
        button.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
        button.icon:SetTexCoord(0, 1, 0, 1)
        button.icon:SetAlpha(0.5)
    end
    button.free:SetText(total > 0 and free or "")
end

local function BagTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if self.bag == 0 then
        GameTooltip:AddLine(BACKPACK_TOOLTIP or "Backpack", 1, 1, 1)
    elseif not GameTooltip:SetInventoryItem("player", self.slot) then
        GameTooltip:AddLine("Empty bag slot", 1, 1, 1)
        GameTooltip:AddLine("Drop a bag here to equip it.", 0.7, 0.7, 0.7)
    end
    local total = C_Container.GetContainerNumSlots(self.bag) or 0
    if total > 0 then
        GameTooltip:AddLine(("%d of %d slots free"):format(C_Container.GetContainerNumFreeSlots(self.bag) or 0, total), 0.6, 1, 0.6)
    end
    if self.bag > 0 then
        GameTooltip:AddLine("Click to pick the bag up, then click another slot to swap. Shift-click to link it.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

local function BagClick(self)
    if self.bag == 0 then
        if CursorHasItem() then PutItemInBackpack() end
        return
    end
    if IsShiftKeyDown() then
        local link = GetInventoryItemLink("player", self.slot)
        if link and ChatEdit_InsertLink then pcall(ChatEdit_InsertLink, link) end
    elseif InCombatLockdown() then
        print(ns.PREFIX .. "bags cannot be changed in combat.")
    elseif CursorHasItem() then
        PutItemInBag(self.slot)
    else
        PickupBagFromSlot(self.slot)
    end
end

local function BagButton(bag)
    local button = bagButtons[bag]
    if button then return button end
    button = CreateFrame("Button", nil, child)
    button.bag = bag
    button.slot = InventorySlot(bag)
    Texture(button, "BACKGROUND", 0, 0, 0, 0.6):SetAllPoints()
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    button.free = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    button.free:SetPoint("BOTTOMRIGHT", -2, 2)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints()
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", BagClick)
    button:SetScript("OnEnter", BagTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        if self.bag > 0 and not InCombatLockdown() then PickupBagFromSlot(self.slot) end
    end)
    button:SetScript("OnReceiveDrag", function(self)
        if self.bag == 0 then PutItemInBackpack() elseif not InCombatLockdown() then PutItemInBag(self.slot) end
    end)
    bagButtons[bag] = button
    return button
end

local function Label(index)
    local label = labels[index]
    if not label then
        label = child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        label:SetJustifyH("LEFT")
        labels[index] = label
    end
    return label
end

---------------------------------------------------------------------
-- The child windows of the pinned areas
---------------------------------------------------------------------
-- A child window belongs to the inventory window: it is its child frame, so it goes when the inventory closes, and it
-- sits against the side of it that faces the middle of the screen. Ammo is at the bottom and Bags stacks above it when
-- both are open. Its body holds the area's buttons, laid out by Draw.
local function ChildWindow(id, title)
    local window = childWindows[id]
    if window then return window end
    window = CreateFrame("Frame", "GGGUIManagerInventory" .. id:gsub("^%l", string.upper) .. "Window", container)
    window:SetFrameStrata("MEDIUM")
    window:SetSize(CHILD_WIDTH, 60)
    window:Hide()
    Texture(window, "BACKGROUND", 0.03, 0.03, 0.05, 0.92):SetAllPoints()
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = Texture(window, "BORDER", 0.45, 0.4, 0.25, 0.9)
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
    local text = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOPLEFT", window, "TOPLEFT", 10, -8)
    text:SetText(title)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function()
        window:Hide()
        Window:PlaceChildren()
    end)
    window.body = CreateFrame("Frame", nil, window)
    window.body:SetPoint("TOPLEFT", window, "TOPLEFT", 8, -30)
    window.body:SetSize(CHILD_WIDTH - 16, 10)
    childWindows[id] = window
    return window
end

-- Puts the open child windows against the side of the inventory window that faces the middle of the screen.
function Window:PlaceChildren()
    if not container then return end
    local centre = container:GetCenter()
    local right = centre and centre > UIParent:GetWidth() / 2
    local previous
    for _, def in ipairs(Inventory.AREAS) do
        local window = childWindows[def.id]
        if window and window:IsShown() then
            window:ClearAllPoints()
            if right then
                if previous then
                    window:SetPoint("BOTTOMRIGHT", previous, "TOPRIGHT", 0, 4)
                else
                    window:SetPoint("BOTTOMRIGHT", container, "BOTTOMLEFT", -4, 0)
                end
            else
                if previous then
                    window:SetPoint("BOTTOMLEFT", previous, "TOPLEFT", 0, 4)
                else
                    window:SetPoint("BOTTOMLEFT", container, "BOTTOMRIGHT", 4, 0)
                end
            end
            previous = window
        end
    end
end

function Window:ToggleChild(id)
    local window = childWindows[id]
    if not window then return end
    window:SetShown(not window:IsShown())
    Window:PlaceChildren()
end

-- What the bar of a pinned area says after its name: how much ammo there is, or how many bag slots are free.
local function PinnedSummary(def, list, bagList)
    if def.id == "bags" then
        local free = 0
        for _, bag in ipairs(bagList) do free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0) end
        return ("%d free"):format(free)
    end
    local total = 0
    for _, entry in ipairs(list) do total = total + (entry.count or 1) end
    return tostring(total)
end

---------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------
local function Draw()
    dirty = false
    if not container then return end
    -- The item buttons are secure, so they can't be moved, resized or pointed at another slot in combat. The window is
    -- drawn again when combat ends.
    if InCombatLockdown() then
        if not waitingForCombat then
            waitingForCombat = true
            ns:AfterCombat(function()
                waitingForCombat = false
                if container and container:IsShown() then Draw() else dirty = true end
            end)
        end
        return
    end
    local ok, areas, used, total = pcall(Inventory.Read, Inventory)
    if not ok then
        countText:SetText("could not read the bags")
        return
    end
    countText:SetText(("%d of %d slots used"):format(used, total))

    local width = child:GetWidth()
    local y, buttonIndex, titleIndex, labelIndex = 0, 0, 0, 0
    local yFoot = 0 -- how far down the pinned areas' bars are in the footer
    -- The Camp module's buttons live in this window. They are made once, the first time they are wanted.
    local camp = ns.Camp and ns.Camp.active and ns.Camp or nil
    if camp and not camp:Holder() then
        camp:Attach(child)
        camp.OnChanged = function() Window:Refresh() end
    end
    local campPlaced, bagsPlaced = false, false
    local bagList = BagList()
    for _, window in pairs(childWindows) do window.used = false end
    for _, def in ipairs(Inventory.AREAS) do
        local setting = Inventory.db.areas[def.id]
        local list = areas[def.id]
        local count = #list
        local pinned = PINNED[def.id]
        local host = pinned and footer or child
        if def.id == "camp" then
            count = camp and camp:Holder() and camp:ShownCount() or 0
            if count > 0 then camp:SetLayout(setting.iconSize, math.max(1, math.floor((width + GAP) / (setting.iconSize + GAP)))) end
        elseif def.id == "bags" then
            count = #bagList
        end
        if setting.shown and count > 0 then
            titleIndex = titleIndex + 1
            local bar = Title(titleIndex)
            if bar:GetParent() ~= host then bar:SetParent(host) end
            bar.areaId, bar.areaTitle = def.id, def.title
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -(pinned and yFoot or y))
            bar:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, -(pinned and yFoot or y))
            bar:SetHeight(pinned and PINNED_TITLE or TITLE_HEIGHT)
            if pinned then
                bar.text:SetText(("%s  |cff999999%s|r"):format(def.title, PinnedSummary(def, list, bagList)))
            else
                bar.text:SetText(("%s %s  |cff999999%d|r"):format(setting.collapsed and "+" or "-", def.title, count))
            end
            bar:Show()

            if pinned then
                -- Only the bar is in the footer. The buttons are laid out in the body of the area's child window.
                yFoot = yFoot + PINNED_TITLE + PINNED_GAP
                local window = ChildWindow(def.id, def.title)
                window.used = true
                local body = window.body
                local bodyWidth = body:GetWidth()
                local size = setting.iconSize
                local py = 0
                if def.id == "bags" then
                    local columns = math.max(1, math.floor((bodyWidth + GAP) / (size + GAP)))
                    for position, bag in ipairs(bagList) do
                        local button = BagButton(bag)
                        if button:GetParent() ~= body then button:SetParent(body) end
                        UpdateBag(button)
                        button:SetSize(size, size)
                        button:ClearAllPoints()
                        button:SetPoint("TOPLEFT", body, "TOPLEFT", ((position - 1) % columns) * (size + GAP),
                            -(math.floor((position - 1) / columns) * (size + GAP)))
                        button:Show()
                    end
                    bagsPlaced = true
                    py = math.ceil(#bagList / columns) * (size + GAP)
                else
                    local isList = setting.mode == "list"
                    local step = isList and LIST_ROW or (size + GAP)
                    local iconSize = isList and (LIST_ROW - 2) or size
                    local columns = isList and 1 or math.max(1, math.floor((bodyWidth + GAP) / (size + GAP)))
                    for _, group in ipairs(Inventory:Groups(def, setting, list)) do
                        if group.label then
                            labelIndex = labelIndex + 1
                            local label = Label(labelIndex)
                            if label:GetParent() ~= body then label:SetParent(body) end
                            label:ClearAllPoints()
                            label:SetPoint("TOPLEFT", body, "TOPLEFT", 4, -py)
                            label:SetText(group.label .. "  " .. #group.items)
                            label:Show()
                            py = py + 16
                        end
                        for position, entry in ipairs(group.items) do
                            buttonIndex = buttonIndex + 1
                            local button = pool[buttonIndex] or NewButton(buttonIndex)
                            Fill(button, entry, iconSize, isList, body, bodyWidth)
                            local column = (position - 1) % columns
                            local row = math.floor((position - 1) / columns)
                            button:ClearAllPoints()
                            button:SetPoint("TOPLEFT", body, "TOPLEFT", column * step, -(py + row * step))
                            button:Show()
                        end
                        py = py + math.ceil(#group.items / columns) * step + 4
                    end
                end
                py = math.max(py, 10)
                body:SetHeight(py)
                window:SetHeight(py + CHILD_CHROME)
            else
                y = y + TITLE_HEIGHT + 4
                if def.id == "camp" then
                    if not setting.collapsed then
                        -- The holder is a plain frame. Out of combat it is moved. In combat it stays where it is.
                        local holder = camp:Holder()
                        if not InCombatLockdown() or holder:GetNumPoints() == 0 then
                            holder:ClearAllPoints()
                            holder:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                        else
                            ns:AfterCombat(function() Window:Refresh(true) end)
                        end
                        campPlaced = true
                        y = y + camp:Height() + 4
                    end
                elseif not setting.collapsed then
                    local size = setting.iconSize
                    local isList = setting.mode == "list"
                    local step = isList and LIST_ROW or (size + GAP)
                    local iconSize = isList and (LIST_ROW - 2) or size
                    local columns = isList and 1 or math.max(1, math.floor((width + GAP) / (size + GAP)))
                    for _, group in ipairs(Inventory:Groups(def, setting, list)) do
                        if group.label then
                            labelIndex = labelIndex + 1
                            local label = Label(labelIndex)
                            if label:GetParent() ~= child then label:SetParent(child) end
                            label:ClearAllPoints()
                            label:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -y)
                            label:SetText(group.label .. "  " .. #group.items)
                            label:Show()
                            y = y + 16
                        end
                        for position, entry in ipairs(group.items) do
                            buttonIndex = buttonIndex + 1
                            local button = pool[buttonIndex] or NewButton(buttonIndex)
                            Fill(button, entry, iconSize, isList)
                            local column = (position - 1) % columns
                            local row = math.floor((position - 1) / columns)
                            button:ClearAllPoints()
                            button:SetPoint("TOPLEFT", child, "TOPLEFT", column * step, -(y + row * step))
                            button:Show()
                        end
                        y = y + math.ceil(#group.items / columns) * step + 4
                    end
                end
                y = y + AREA_GAP
            end
        end
    end
    for _, window in pairs(childWindows) do
        if not window.used then window:Hide() end
    end
    Window:PlaceChildren()
    -- The pinned areas get a strip along the bottom, and the scrolling list ends above it.
    local footerHeight = math.max(0, yFoot - PINNED_GAP)
    footer:SetHeight(math.max(footerHeight, 1))
    footer.line:SetShown(footerHeight > 0)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", container, "TOPLEFT", 10, -62)
    scroll:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -28, 8 + footerHeight + (footerHeight > 0 and 8 or 0))
    if camp and camp:Holder() then camp:Holder():SetShown(campPlaced) end
    for _, button in pairs(bagButtons) do
        if not bagsPlaced then button:Hide() end
    end
    for index = titleIndex + 1, #titles do titles[index]:Hide() end
    for index = labelIndex + 1, #labels do labels[index]:Hide() end
    for index = buttonIndex + 1, #pool do pool[index]:Hide() end
    child:SetHeight(math.max(y, 1))
    if Inventory.missing then Window:Refresh() end -- some names were not loaded yet
end

-- Bag events come in bursts, so the window is drawn once a moment later, and only while it is open.
function Window:Refresh(now)
    if not container then return end
    if not container:IsShown() then
        dirty = true
        return
    end
    if now == true then
        Draw()
        return
    end
    if queued then return end
    queued = true
    C_Timer.After(0.15, function()
        queued = false
        Draw()
    end)
end

-- The gold, silver and copper the character carries, with the coin icons.
function Window:UpdateMoney()
    if not moneyText then return end
    local money = GetMoney and GetMoney() or 0
    local gold, silver, copper = math.floor(money / 10000), math.floor(money / 100) % 100, money % 100
    local parts = {}
    local function Add(amount, color, icon)
        parts[#parts + 1] = ("|cff%s%s|r|TInterface\\MoneyFrame\\UI-%sIcon:14:14:2:0|t"):format(color, BreakUpLargeNumbers and BreakUpLargeNumbers(amount) or amount, icon)
    end
    if gold > 0 then Add(gold, "ffd100", "Gold") end
    if gold > 0 or silver > 0 then Add(silver, "c7c7cf", "Silver") end
    Add(copper, "eda55f", "Copper")
    moneyText:SetText(table.concat(parts, " "))
end

function Window:Build()
    if container then return container end
    container = CreateFrame("Frame", "GGGUIManagerInventoryFrame", UIParent)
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
    title:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -10)
    title:SetText("Inventory")
    countText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    countText:SetPoint("LEFT", title, "RIGHT", 10, -2)

    -- The money row under the title.
    moneyText = container:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    moneyText:SetPoint("TOPRIGHT", container, "TOPRIGHT", -12, -38)
    moneyText:SetJustifyH("RIGHT")
    local moneyLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    moneyLabel:SetPoint("TOPLEFT", container, "TOPLEFT", 12, -40)
    moneyLabel:SetText("Money")
    Window:UpdateMoney()

    local bagWindow = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
    bagWindow:SetSize(110, 22)
    bagWindow:SetPoint("TOPRIGHT", container, "TOPRIGHT", -10, -8)
    bagWindow:SetText("Combined bags")
    bagWindow:SetScript("OnClick", function() ns.Inventory:ToggleBagWindow() end)
    bagWindow:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Combined bags window")
        GameTooltip:AddLine("Opens or closes the single bag window of the Bags module.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    bagWindow:SetScript("OnLeave", function() GameTooltip:Hide() end)

    scroll = CreateFrame("ScrollFrame", "GGGUIManagerInventoryScroll", container, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", container, "TOPLEFT", 10, -62)
    scroll:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -28, 8)
    footer = CreateFrame("Frame", nil, container)
    footer:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 10, 8)
    footer:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -28, 8)
    footer:SetHeight(1)
    footer.line = Texture(footer, "ARTWORK", 0.45, 0.4, 0.25, 0.9)
    footer.line:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, 4)
    footer.line:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 4)
    footer.line:SetHeight(1)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(340, 10)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(_, width)
        if width and width > 0 then child:SetWidth(width) end
        if container:IsShown() then Draw() end
    end)

    container:SetScript("OnShow", function() Window:UpdateMoney() Draw() end)
    return container
end
