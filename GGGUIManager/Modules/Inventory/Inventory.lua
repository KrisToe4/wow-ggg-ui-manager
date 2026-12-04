local addonName, ns = ...

-- Inventory: everything you carry, grouped into areas in a tab of the right drawer. Where an item sits in your bags
-- does not matter here. Every item is one button, there are no empty slots, and each item lands in one area from the
-- top down: quest items, consumables, tradeskill tools (Tools.lua), weapons and armor, trade goods, everything else, and junk (grey items).
-- Each area is sorted by name for now. Other sorts come later (the sort setting is already kept per area).
--
-- This sits beside the Bags module (the BagBuddy window). It reads the same bags and changes nothing in them, so the
-- two can run together. Bags stays the one that sells junk, pins items and remembers the bank.
--
-- /ggg inventory                open or close the tab
-- /ggg inventory area <id> show|hide|grid|list   change one area

local Inventory = {}
ns:RegisterModule("Inventory", Inventory)
ns.Inventory = Inventory
Inventory.active = false

-- The areas, top to bottom. classes are item class IDs (see Inventory:AreaOf).
Inventory.AREAS = {
    { id = "camp", title = "Camp", special = true }, -- the Camp module's buttons, not a list (see Window.lua)
    { id = "quest", title = "Quest items" },
    { id = "consumable", title = "Consumables" },
    { id = "gear", title = "Weapons and armor" },
    { id = "ammo", title = "Ammo" },
    { id = "tools", title = "Tradeskill tools" },
    { id = "trade", title = "Trade goods" },
    { id = "other", title = "Other" },
    { id = "junk", title = "Junk" },
    { id = "bags", title = "Bags", special = true }, -- the bag slots themselves, to change the bags (see Window.lua)
}

Inventory.SORTS = { name = "Name" } -- more to come

local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- Item class IDs. Written as numbers because they are the same in every client of this family.
local CLASS = { consumable = 0, weapon = 2, projectile = 6, gem = 3, armor = 4, reagent = 5, tradegoods = 7, recipe = 9, quest = 12 }

---------------------------------------------------------------------
-- Reading the bags
---------------------------------------------------------------------
function Inventory:AreaOf(info, bag, slot, classID, name, subClassID)
    if classID == CLASS.quest then return "quest" end
    if C_Container.GetContainerItemQuestInfo then
        local ok, quest = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
        if ok and quest and (quest.isQuestItem or quest.questID) then return "quest" end
    end
    if info.quality == 0 then return "junk" end
    if ns.InventoryTools and ns.InventoryTools.Skill(name, classID, subClassID) then return "tools" end
    if classID == CLASS.consumable then return "consumable" end
    if classID == CLASS.weapon or classID == CLASS.armor then return "gear" end
    if classID == CLASS.projectile then return "ammo" end
    if classID == CLASS.tradegoods or classID == CLASS.reagent or classID == CLASS.gem or classID == CLASS.recipe then
        return "trade"
    end
    return "other"
end

-- Returns { [areaId] = { entry, ... } } with each entry { bag, slot, name, count, quality, icon, link, itemID },
-- every area sorted, plus the total of items and slots.
function Inventory:Read()
    local areas = {}
    for _, area in ipairs(self.AREAS) do areas[area.id] = {} end
    local used, total = 0, 0
    self.missing = false
    -- What you wear, including the ammo slot (0), so those items can be marked wherever else you carry them.
    local equipped = {}
    for slot = 0, 19 do
        local id = GetInventoryItemID("player", slot)
        if id then equipped[id] = true end
    end
    -- Items the Camp area shows as buttons are left out of the other areas, while that area is on.
    local camp = ns.Camp and ns.Camp.active and self.db.areas.camp.shown and ns.CampItems or nil
    for bag = 0, LAST_BAG do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        total = total + slots
        -- A quiver or ammo pouch reports a bag family: 1 for arrows, 2 for bullets.
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        local pouch = type(family) == "number" and bit.band(family, 3) ~= 0
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and Readable(info.itemID) then
                used = used + 1
                local classID, subClassID
                if GetItemInfoInstant then classID, subClassID = select(6, GetItemInfoInstant(info.itemID)) end
                local name = info.itemName
                if not (Readable(name) and type(name) == "string") and info.hyperlink then
                    name = GetItemInfo(info.hyperlink)
                end
                if type(name) ~= "string" then
                    name = "?"
                    self.missing = true -- not loaded yet, so the list is drawn again when the game has it
                end
                local skip = camp and camp.Special({ id = info.itemID }) ~= nil
                local entry = {
                    bag = bag, slot = slot, name = name, count = info.stackCount or 1, quality = info.quality or 1,
                    icon = info.iconFileID, link = info.hyperlink, itemID = info.itemID,
                    pouch = pouch, equipped = equipped[info.itemID] == true,
                }
                if not skip then
                    local list = areas[self:AreaOf(info, bag, slot, classID, name, subClassID)]
                    list[#list + 1] = entry
                end
            end
        end
    end
    for id, list in pairs(areas) do self:Sort(list, self.db.areas[id].sort) end
    return areas, used, total
end

-- An area's items as groups to draw, each { label, items }. Ammo is split by where it is carried when its split
-- setting is on. Every other area is one group without a label.
function Inventory:Groups(def, setting, list)
    if def.id == "ammo" and setting.split then
        local pouch, other = {}, {}
        for _, entry in ipairs(list) do
            local target = entry.pouch and pouch or other
            target[#target + 1] = entry
        end
        local groups = {}
        if #pouch > 0 then groups[#groups + 1] = { label = "In a quiver or ammo pouch", items = pouch } end
        if #other > 0 then groups[#groups + 1] = { label = "In other bags", items = other } end
        return groups
    end
    return { { items = list } }
end

function Inventory:Sort(list, sort)
    -- Only "name" exists for now. Equal names keep a steady order by bag position.
    table.sort(list, function(a, b)
        local x, y = a.name:lower(), b.name:lower()
        if x ~= y then return x < y end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
end

---------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------
function Inventory:Area(id)
    return self.db.areas[id]
end

function Inventory:Init(settings)
    settings.areas = settings.areas or {}
    for _, area in ipairs(self.AREAS) do
        local a = settings.areas[area.id] or {}
        settings.areas[area.id] = a
        if a.shown == nil then a.shown = true end
        if a.mode == nil then a.mode = "grid" end
        if a.iconSize == nil then a.iconSize = (area.id == "junk") and 24 or (settings.iconSize or 34) end
        -- The junk area was a list at first. Small icons suit it better, so it is moved over once.
        if area.id == "junk" and not settings.junkGridDone then
            settings.junkGridDone = true
            a.mode = "grid"
            a.iconSize = 24
        end
        -- The ammo and bags areas stay at the bottom of the window and are made smaller to leave room for the lists above
        -- them, so their icons go to 24 once (the size can still be changed in the settings window).
        if (area.id == "ammo" or area.id == "bags") and not settings.compactPinnedDone then
            a.iconSize = 24
            if area.id == "bags" then settings.compactPinnedDone = true end
        end
        if a.collapsed == nil then a.collapsed = false end
        if a.split == nil then a.split = true end
        if area.id == "camp" and not settings.campSized then settings.campSized = true a.iconSize = 30 end
        if a.sort == nil then a.sort = "name" end
    end
    if settings.markEquipped == nil then settings.markEquipped = true end
    if settings.hideBagBar == nil then settings.hideBagBar = true end
    if settings.openWithBags == nil then settings.openWithBags = true end
    if settings.hideCombined == nil then settings.hideCombined = true end
    self.db = settings
    return true
end

---------------------------------------------------------------------
-- Hiding the game's bag bar
---------------------------------------------------------------------
-- The Bags area of the window has the real bag slots, so the game's own row of bag buttons is not needed. It is hidden
-- with an OnShow hook that hides it again if the game shows it. The keys that open the bags still work. If this client
-- has no BagsBar frame, the separate bag buttons are hidden one by one.
local hidingBagBar = false
local hooked = {}
local LOOSE_BUTTONS = { "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot",
    "CharacterBag3Slot", "CharacterReagentBag0Slot", "BagBarExpandToggle" }

local function SuppressBagFrame(frame)
    if hidingBagBar and frame:IsShown() then pcall(frame.Hide, frame) end
end

function Inventory:ApplyBagBar()
    hidingBagBar = self.db.hideBagBar ~= false
    if not hidingBagBar then return end
    local frames = {}
    if _G.BagsBar then
        frames[1] = _G.BagsBar
    else
        for _, name in ipairs(LOOSE_BUTTONS) do
            if _G[name] then frames[#frames + 1] = _G[name] end
        end
    end
    for _, frame in ipairs(frames) do
        if not hooked[frame] then
            hooked[frame] = true
            frame:HookScript("OnShow", SuppressBagFrame)
        end
        SuppressBagFrame(frame)
    end
end

---------------------------------------------------------------------
-- Opening with the bags
---------------------------------------------------------------------
-- The tab opens and closes along with the bags, however they are opened: the bag keys, the vendor window, the combined
-- bags or all bags mode. With the Bags module the bag window is one frame, so its OnShow and OnHide are followed. Without
-- it, the game's own functions that open and close the bags are followed instead. It is set up once, a moment after
-- login, when the Bags module has made its window.
local followed = false

local function WithBags(open)
    -- In combat the bags open as the game's own bag window (see FollowBags), so the tab does not queue up behind them.
    if InCombatLockdown() then return end
    if not (Inventory.active and Inventory.db.openWithBags and ns.Drawers and ns.Drawers:Has("inventory")) then return end
    if open then ns.Drawers:OpenTab("inventory") else ns.Drawers:CloseTab("inventory") end
end

-- The combined bag window (the Bags module's) stays closed by default: the bag keys, the vendor window and the rest open
-- this tab instead. The button in the tab opens the window on purpose (windowWanted), and then it behaves as usual.
local windowWanted = false
local realShow, realHide
local suppressPending = false

local function Suppressed()
    return Inventory.active and Inventory.db.hideCombined ~= false and not windowWanted
end

local function SetTab(open)
    if not (ns.Drawers and ns.Drawers:Has("inventory")) then return end
    if open then ns.Drawers:OpenTab("inventory") else ns.Drawers:CloseTab("inventory") end
end

-- Tells the bag key button whether to leave the window alone. Secure attributes can't change in combat, so a change
-- made then waits for the end of combat.
function Inventory:ApplySuppress()
    local toggler = _G.GGGUIManagerBagsToggle
    if not toggler then return end
    if InCombatLockdown() then
        suppressPending = true
        return
    end
    suppressPending = false
    toggler:SetAttribute("ggg-suppress", Suppressed() and true or nil)
end

-- The button in the tab: opens the combined bag window, or closes it again.
function Inventory:ToggleBagWindow()
    local Bags, window = ns.Bags, _G.GGGUIManagerBagsFrame
    if not (Bags and window) then
        print(ns.PREFIX .. "the combined bag window needs the Bags module.")
        return
    end
    if window:IsShown() then
        if realHide then realHide(Bags) else Bags:Hide() end
    else
        windowWanted = true
        self:ApplySuppress()
        if realShow then realShow(Bags) else Bags:Show() end
    end
end

function Inventory:FollowBags()
    if followed then return end
    local window = _G.GGGUIManagerBagsFrame
    if window then
        followed = true
        local Bags = ns.Bags
        if Bags then
            realShow, realHide = Bags.Show, Bags.Hide
            local realToggle = Bags.Toggle
            Bags.Show = function(self, ...)
                if Suppressed() then SetTab(true) else return realShow(self, ...) end
            end
            Bags.Hide = function(self, ...)
                if Suppressed() then SetTab(false) else return realHide(self, ...) end
            end
            Bags.Toggle = function(self, ...)
                if Suppressed() then
                    SetTab(not (ns.Drawers and ns.Drawers:IsTabOpen("inventory")))
                else
                    return realToggle(self, ...)
                end
            end
        end
        -- The bag keys click a secure button (GGGUIManagerBagsToggle) that shows or hides the window. While the window
        -- is kept closed, its snippet is told to do nothing (the "ggg-suppress" attribute, which can only be changed out
        -- of combat) and the click toggles the tab instead, in a plain PostClick script that works in combat too.
        local toggler = _G.GGGUIManagerBagsToggle
        if toggler then
            -- A secure attribute can't be set in combat, so if the game is in combat now this waits for its end.
            ns:AfterCombat(function()
                -- In combat the tab can't open (it holds protected item buttons), so the bag key shows the bag window
                -- instead. PlayerInCombat() is available to secure snippets.
                toggler:SetAttribute("_onclick", [[
                    if self:GetAttribute("ggg-suppress") and not PlayerInCombat() then return end
                    local window = self:GetFrameRef("window")
                    if window:IsShown() then window:Hide() else window:Show() end
                ]])
                Inventory:ApplySuppress()
            end)
            toggler:HookScript("PostClick", function(self)
                if self:GetAttribute("ggg-suppress") and not InCombatLockdown() then
                    SetTab(not (ns.Drawers and ns.Drawers:IsTabOpen("inventory")))
                end
            end)
        end
        window:HookScript("OnShow", function()
            if InCombatLockdown() then
                -- opened by the bag key in combat: it stays a normal window until it is closed, and the key goes back to
                -- opening the tab once combat is over and the window is closed
                windowWanted = true
                Inventory:ApplySuppress()
                return
            end
            WithBags(true)
        end)
        window:HookScript("OnHide", function()
            if windowWanted then windowWanted = false Inventory:ApplySuppress() return end
            WithBags(false)
        end)
        Inventory:ApplySuppress()
        return
    end
    followed = true
    local function Follow(name, open, toggle)
        if type(_G[name]) ~= "function" then return end
        hooksecurefunc(name, function()
            if toggle then
                if ns.Drawers and ns.Drawers:IsTabOpen("inventory") then WithBags(false) else WithBags(true) end
            else
                WithBags(open)
            end
        end)
    end
    Follow("ToggleAllBags", nil, true)
    Follow("ToggleBackpack", nil, true)
    Follow("OpenAllBags", true)
    Follow("OpenBackpack", true)
    Follow("CloseAllBags", false)
    Follow("CloseBackpack", false)
end

---------------------------------------------------------------------
-- The free slot count on the tab
---------------------------------------------------------------------
-- The tab's button shows how many slots are free. Slots in a quiver or an ammo pouch are not counted, since they hold
-- nothing but ammo. A reagent bag's free slots are counted.
local AMMO_FAMILIES = 3 -- bag family bits: 1 is a quiver, 2 an ammo pouch

function Inventory:FreeSlots()
    local free = 0
    for bag = 0, LAST_BAG do
        local numFree, family = C_Container.GetContainerNumFreeSlots(bag)
        if type(numFree) == "number" and not (type(family) == "number" and bit.band(family, AMMO_FAMILIES) ~= 0) then
            free = free + numFree
        end
    end
    return free
end

function Inventory:UpdateBadge()
    if not (self.active and ns.Drawers and ns.Drawers:Has("inventory")) then return end
    local ok, free = pcall(self.FreeSlots, self)
    if not ok then return end
    -- White normally, yellow when it is getting low, red when the bags are full.
    local r, g, b = 1, 1, 1
    if free == 0 then r, g, b = 1, 0.25, 0.25 elseif free <= 5 then r, g, b = 1, 0.82, 0.1 end
    ns.Drawers:SetBadge("inventory", tostring(free), r, g, b)
end

function Inventory:Enable()
    if self.active then return end
    self.active = true
    local ok, err = pcall(function()
        if not (ns.Drawers and ns.Drawers.active) then
            print(ns.PREFIX .. "Inventory needs the Drawers module, which is off.")
            return
        end
        local window = self.Window
        local events = CreateFrame("Frame")
        for _, event in ipairs({ "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN",
            "GET_ITEM_INFO_RECEIVED", "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "UNIT_INVENTORY_CHANGED" }) do
            pcall(events.RegisterEvent, events, event)
        end
        pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
        pcall(events.RegisterEvent, events, "PLAYER_MONEY")
        events:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_MONEY" then window:UpdateMoney() return end
            if event == "PLAYER_REGEN_ENABLED" then
                if suppressPending then Inventory:ApplySuppress() end
                return
            end
            if event == "BAG_UPDATE_DELAYED" or event == "PLAYER_ENTERING_WORLD" then Inventory:UpdateBadge() end
            window:Refresh()
        end)
        self.events = events
        ns.Drawers:Register({
            id = "inventory", title = "Inventory", icon = "Interface\\Icons\\INV_Misc_Bag_08", quadrant = "bottom-right",
            build = function() return window:Build() end,
        })
        self:ApplyBagBar()
        self:UpdateBadge()
        C_Timer.After(3, function()
            pcall(Inventory.UpdateBadge, Inventory)
            pcall(Inventory.ApplyBagBar, Inventory)
            pcall(Inventory.FollowBags, Inventory)
        end)
    end)
    if not ok then print(ns.PREFIX .. "Inventory failed to start: " .. tostring(err)) end
end

function Inventory:Disable()
    if self.active then print(ns.PREFIX .. "Inventory: turned off. The tab goes away after /reload.") end
end

---------------------------------------------------------------------
-- Commands: /ggg inventory
---------------------------------------------------------------------
ns:RegisterCommand("inventory", function(rest)
    if not (Inventory.db and Inventory.active) then
        print(ns.PREFIX .. "Inventory is not running.")
        return
    end
    local word, id, action = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)%s*(%S*)")
    if word == "" then
        if ns.Drawers and ns.Drawers:Has("inventory") then ns.Drawers:ToggleTab("inventory") end
    elseif word == "tools" then
        local found = 0
        for bag = 0, LAST_BAG do
            for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and Readable(info.itemID) then
                    local classID, subClassID
                    if GetItemInfoInstant then classID, subClassID = select(6, GetItemInfoInstant(info.itemID)) end
                    local name = info.hyperlink and GetItemInfo(info.hyperlink)
                    local skill = ns.InventoryTools.Skill(name, classID, subClassID)
                    if skill then
                        found = found + 1
                        print(("  %s (id %d): %s"):format(tostring(name), info.itemID, skill))
                    end
                end
            end
        end
        print(ns.PREFIX .. ("%d tools in your bags. To add one, put its lower case name in Modules/Inventory/Tools.lua."):format(found))
    elseif word == "withbags" and (id == "on" or id == "off") then
        Inventory.db.openWithBags = id == "on"
        print(ns.PREFIX .. "the tab " .. (id == "on" and "opens and closes with the bags." or "no longer follows the bags."))
    elseif word == "combined" and (id == "show" or id == "hide") then
        Inventory.db.hideCombined = id == "hide"
        Inventory:ApplySuppress()
        print(ns.PREFIX .. (id == "hide" and "the combined bag window stays closed. The button in the tab opens it."
            or "the combined bag window opens with the bags again."))
    elseif word == "bagbar" and (id == "show" or id == "hide") then
        Inventory.db.hideBagBar = id == "hide"
        Inventory:ApplyBagBar()
        print(ns.PREFIX .. (id == "hide" and "the game's bag bar is hidden." or "the game's bag bar comes back after /reload."))
    elseif word == "area" and Inventory.db.areas[id] then
        local a = Inventory.db.areas[id]
        if action == "show" or action == "hide" then
            a.shown = action == "show"
        elseif action == "grid" or action == "list" then
            a.mode = action
        else
            print(ns.PREFIX .. id .. ": " .. (a.shown and "shown" or "hidden") .. ", " .. a.mode .. ", sorted by " .. a.sort)
            return
        end
        Inventory.Window:Refresh(true)
    else
        print(ns.PREFIX .. "inventory commands:")
        print("  /ggg inventory   open or close the tab")
        print("  /ggg inventory area <camp|quest|consumable|gear|ammo|tools|trade|other|junk|bags> show|hide|grid|list")
        print("  /ggg inventory tools   list the tradeskill tools found in your bags")
        print("  /ggg inventory combined hide|show   keep the combined bag window closed (the tab has a button for it)")
        print("  /ggg inventory withbags on|off   open and close the tab along with the bags")
        print("  /ggg inventory bagbar hide|show   the game's own row of bag buttons (show needs /reload)")
    end
end, "the inventory tab (/ggg inventory help)")
