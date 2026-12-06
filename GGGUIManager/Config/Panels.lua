local addonName, ns = ...
local Config = ns.Config

-- The sections of the settings window, one for each part of the manager. The controls are the ones made in Config.lua.
-- A setting that a module reads while it runs is changed directly. Where a module already has a command that applies a
-- change properly, the button or checkbox runs that command instead, so the module stays the one place that knows how
-- to apply it. The sections look up their modules when they are first opened, so the order the files load in does not
-- matter.

-- Runs a /ggg command as if it was typed.
local function Run(command)
    local handler = SlashCmdList and SlashCmdList.GGGUIMANAGER
    if handler then handler(command) end
end

local function ModuleSettings(name)
    return ns.modules[name] and ns:ModuleDB(name) or nil
end

---------------------------------------------------------------------
-- General: which modules are on, and the minimap button
---------------------------------------------------------------------
local DESCRIPTIONS = {
    Cluster = "the player, pet and target frames and the four action bars, in one group",
    Hunter = "hunter tools: ammo, pet alerts, dead zone, macros, ranges and the shot timer",
    Camp = "the camp area of the Inventory tab: hearthstone, sleeping bag, campfire kits, food and drink",
    Party = "party members as round portraits on a curved arc",
    Bags = "one combined bag window, junk selling and the remembered bank",
    FriendOrFoe = "friends' alts, the foes list and foe alerts",
    Track = "a list of monsters and players to watch for, and from quests",
    Gathering = "counts what you gather (herbs, ore, skins) and alerts for names you watch, as a tab of the right drawer",
    Fishing = "extends Gathering with fishing casts, catches and junk",
    Drawers = "four drawers, one in each quadrant at the screen edges, that hold tabs, such as the track window",
    Zoning = "actions that run when you enter a new zone, each switched on or off in the settings window",
    Layout = "the 10 by 10 screen grid and the cells modules reserve, with a grid overlay and a survey",
    Objectives = "the quest objectives tracker as a tab of the left drawer",
    Meters = "the Battle Report: the damage meter and a threat list with an aggro warning, as a tab of the left drawer that opens when combat starts",
    Pets = "a database of tameable hunter pets, with the source's credit and address",
    Inventory = "everything you carry, grouped into areas, as a tab of the right drawer",
    Chat = "replacement chat panels in the left drawer, each showing the channels you choose",
    Layers = "a probe for the layer refresh warning",
    Startup = "the login message",
}

Config:AddPanel("general", "General", function(view)
    view:Header("Modules")
    view:Note("Each module is a part of the manager. A change here takes effect after a reload.")
    for _, name in ipairs(ns.moduleOrder) do
        local module = ns.modules[name]
        if ns:ModuleIsForThisClass(module) then
            view:Toggle(name .. "  |cff999999" .. (DESCRIPTIONS[name] or "") .. "|r",
                function() return ns:ModuleDB(name).enabled end,
                function(value) ns:ModuleDB(name).enabled = value end,
                { reload = true, tip = "Switches the " .. name .. " module on or off. It applies after a reload." })
        end
    end
    view:Space(10)
    view:Header("Minimap button")
    view:Toggle("Show the minimap button",
        function() return not ns.db.config.minimap.hide end,
        function(value)
            ns.db.config.minimap.hide = not value
            if ns.MinimapButton then ns.MinimapButton:Refresh() end
        end,
        { tip = "The button at the minimap that opens this window. Addons that collect minimap buttons, such as OneForAll, can gather it." })
    view:Space(10)
    view:Button("Show the login message again", function() Run("startup") end)
end)

---------------------------------------------------------------------
-- Cluster
---------------------------------------------------------------------
Config:AddPanel("cluster", "Cluster", function(view)
    local settings = ModuleSettings("Cluster")
    view:Header("Cluster")
    view:Note("The player, pet and target frames and the four action bars, as one group at the bottom of the screen.")
    if not settings then
        view:Note("The Cluster module is not running.")
        return
    end
    view:Toggle("Hide the game's own frames that Cluster replaces",
        function() return settings.hideDefaults end,
        function(value) settings.hideDefaults = value end,
        { reload = true, tip = "Hides the game's player, pet and target frames, its action bars and the cooldown viewers. Applies after a reload." })
    view:Toggle("Show the layout boxes behind each area",
        function() return settings.showLayout end,
        function(value) Run("cluster layout " .. (value and "on" or "off")) end,
        { tip = "The dark boxes and labels that show where each part of Cluster sits." })
    view:Toggle("Experience bar in the player's name area",
        function() return settings.experience ~= false end,
        function(value)
            settings.experience = value
            if ns.Cluster and ns.Cluster.RefreshExperience then ns.Cluster.RefreshExperience() end
            if ns.Cluster and ns.Cluster.UpdateDefaultExperienceBar then ns.Cluster:UpdateDefaultExperienceBar() end
        end,
        { tip = "The bar fills from left to right behind your name, with your level at the right end. It hides itself at the highest level. While it is on, the game's own experience bar is hidden (the reputation and honor bars stay), and turning it off brings that bar back." })
    view:Toggle("Show the experience finished quests would give",
        function() return settings.questXP ~= false end,
        function(value)
            settings.questXP = value
            if ns.Cluster and ns.Cluster.RefreshExperience then ns.Cluster.RefreshExperience() end
        end,
        { tip = "A gold part of the experience bar reaching as far as your experience would if you handed in every quest that is finished. The bar's tooltip gives the amount." })
    view:Space(10)
    view:Header("Checks")
    view:Button("Check for hidden (secret) values", function() Run("cluster check") end,
        { tip = "Prints whether the game hides health, power and names from addons right now." })
    view:Button("Check the action bars", function() Run("cluster bars") end,
        { tip = "Prints the slots and the game's default bar names the action bars use." })
end)

---------------------------------------------------------------------
-- Hunter
---------------------------------------------------------------------
Config:AddPanel("hunter", "Hunter", function(view)
    local hunter = ns.Hunter
    view:Header("Hunter")
    if not (hunter and hunter.settings) then
        view:Note("Hunter tools are for hunters. This character is not a hunter.")
        return
    end
    local settings = hunter.settings
    view:Toggle("Pet alerts (unhappy pet, training points to spend)",
        function() return settings.pet.alerts end,
        function(value) settings.pet.alerts = value end)
    view:Toggle("Dead zone warning",
        function() return settings.deadzone.enabled end,
        function(value) Run("hunter deadzone " .. (value and "on" or "off")) end,
        { tip = "Warns while a target is too close for your ranged attacks." })
    view:Toggle("Range and shot timer bar on your target's nameplate",
        function() return settings.nameplate.enabled end,
        function(value) Run("hunter nameplate " .. (value and "on" or "off")) end)
    view:Space(8)
    view:Header("Ammo")
    view:Number("Warn when ammo falls to", function() return settings.ammo.warn end,
        function(value) settings.ammo.warn = value end, 0, 5000)
    view:Number("Critical warning at", function() return settings.ammo.critical end,
        function(value) settings.ammo.critical = value end, 0, 5000)
    view:Space(8)
    view:Header("Actions")
    view:Button("Create or update the hunter macros", function() Run("hunter macros") end)
end)

---------------------------------------------------------------------
-- Camp
---------------------------------------------------------------------
Config:AddPanel("camp", "Camp", function(view)
    view:Header("Camp")
    view:Note("The Camp area at the top of the Inventory tab: hearthstone, sleeping bag, toy, campsite objects, and the best food and drink in your bags. It needs the Inventory module. Its size, folding and visibility are set in the Inventory section.")
    view:Button("Show what the camp row found", function() Run("camp") end)
    view:Button("Scan your bags for camp items", function() Run("camp scan") end,
        { tip = "Lists the camp items the game reports in your bags. If a camp kit is missing from the row, this shows its real name and ID." })
    view:Button("Scan every item in your bags", function() Run("camp scan all") end)
end)

---------------------------------------------------------------------
-- Party
---------------------------------------------------------------------
Config:AddPanel("party", "Party", function(view)
    view:Header("Party")
    view:Note("Your party members as round portraits on a curved arc, just above the target of target and focus frames. It has no settings of its own yet.")
    view:Button("Preview the party arc", function() Run("party preview") end,
        { tip = "Shows four sample members so you can see the layout when you are not in a group. Press again to turn it off." })
end)

---------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------
Config:AddPanel("bags", "Bags", function(view)
    local bags = ns.Bags
    view:Header("Bags")
    if not (bags and bags.db) then
        view:Note("The Bags module is not running.")
        return
    end
    if bags.blocked then
        view:Note("The BagBuddy addon is running, so the Bags module stays off. Switch BagBuddy off and reload.")
    end
    view:Toggle("Sell grey items automatically at vendors",
        function() return bags.db.autoSell end,
        function(value) bags.db.autoSell = value end)
    view:Space(8)
    view:Header("Windows")
    view:Button("Open or close the bag window", function() Run("bags") end)
    view:Button("Choose what each bag holds", function() Run("bags filters") end)
    view:Button("Pinned items", function() Run("bags pinned") end,
        { tip = "Items kept in fixed backpack slots." })
    view:Button("Sell list", function() Run("bags selllist") end,
        { tip = "Items sold at vendors along with the grey items." })
    view:Button("Remembered bank", function() Run("bags bank") end,
        { tip = "A read only view of your bank from the last time it was open." })
    view:Space(8)
    view:Header("Actions")
    view:Button("List the grey items in your bags", function() Run("bags junk") end)
    view:Button("Put the bag window back in the default spot", function() Run("bags reset") end)
end)

---------------------------------------------------------------------
-- FriendOrFoe
---------------------------------------------------------------------
local FOE_SWITCHES = {
    { "enabled", "All foe alert bars" },
    { "sound", "The alert sound" },
    { "sighted", "A foe's nameplate shows, or you mouse over or target them" },
    { "say", "A foe speaks in /say" },
    { "yell", "A foe speaks in /yell" },
    { "guild", "A foe joins your guild" },
    { "channel", "A foe joins a channel you are in" },
    { "whisper", "A foe whispers you" },
    { "group", "A foe joins your party or raid" },
}

Config:AddPanel("foe", "Friends and foes", function(view)
    local foe = ns.FriendOrFoe
    view:Header("Foe alerts")
    if not (foe and foe.db) then
        view:Note("The FriendOrFoe module is not running.")
        return
    end
    if foe.blocked then
        view:Note("Another copy (the old FriendBook or the standalone FriendOrFoe addon) is running, so the module stays off.")
    end
    view:Note("When someone on your foes list does one of these things, a red bar appears with a sound. Click it to target them.")
    local function Alerts()
        foe.db.alerts = foe.db.alerts or {}
        return foe.db.alerts
    end
    for _, switch in ipairs(FOE_SWITCHES) do
        local key = switch[1]
        view:Toggle(switch[2], function() return Alerts()[key] ~= false end,
            function(value) Alerts()[key] = value end)
    end
    view:Space(8)
    view:Header("Actions")
    view:Button("Show sample alert bars", function() Run("foe alerts test") end)
    view:Button("Open the Foes window", function() Run("foe dislikes") end)
    view:Button("Add your target to the foes", function() Run("foe dislike") end)
    view:Button("Read the friend list now", function() Run("foe scan") end,
        { tip = "Saves the characters your Battle.net friends are playing right now." })
end)

---------------------------------------------------------------------
-- Zoning
---------------------------------------------------------------------
Config:AddPanel("zoning", "Zoning", function(view)
    local zoning = ns.Zoning
    view:Header("Zoning")
    if not (zoning and zoning.db and zoning.active) then
        view:Note("The Zoning module is not running.")
        return
    end
    view:Note("Actions that run when you enter a new zone. Switch each one on or off here.")
    for _, action in ipairs(zoning:Actions()) do
        local id = action.id
        view:Toggle(action.label, function() return zoning:IsEnabled(id) end,
            function(value) zoning:SetEnabled(id, value) end,
            { tip = action.description, enabled = function() return (zoning:IsAvailable(id)) end })
        local usable, reason = zoning:IsAvailable(id)
        if not usable then view:Note("   Not working now: " .. tostring(reason) .. ".") end
    end
    view:Space(8)
    view:Button("Run the actions for this zone now", function() Run("zoning run") end)
    view:Button("Show the zone and the actions in chat", function() Run("zoning") end)
end)

---------------------------------------------------------------------
-- Objectives
---------------------------------------------------------------------
Config:AddPanel("objectives", "Quest objectives", function(view)
    local objectives = ns.Objectives
    view:Header("Quest objectives")
    if not (objectives and objectives.db and objectives.active) then
        view:Note("The Objectives module is not running.")
        return
    end
    view:Note("Your tracked quests and their objectives, as a tab in the left drawer. Click a quest to open it in the quest log, Shift-click to link it in chat, right-click to stop tracking it.")
    view:Toggle("Show every quest, not only the tracked ones", function() return objectives.db.showAll == true end,
        function(value) Run("objectives " .. (value and "all" or "tracked")) end)
    view:Toggle("Hide the game's own quest tracker", function() return objectives.db.hideDefault ~= false end,
        function(value) Run("objectives default " .. (value and "hide" or "show")) end,
        { reload = true, tip = "The game's tracker is made invisible. The quest item buttons that sit in it go with it." })
    view:Space(8)
    view:Button("Open the objectives tab", function() Run("objectives") end)
end)

---------------------------------------------------------------------
-- Inventory
---------------------------------------------------------------------
Config:AddPanel("inventory", "Inventory", function(view)
    local inventory = ns.Inventory
    view:Header("Inventory")
    if not (inventory and inventory.db and inventory.active) then
        view:Note("The Inventory module is not running.")
        return
    end
    view:Note("Everything you carry, grouped into areas, as a tab in the right drawer. Where an item sits in your bags does not matter, and empty slots are not shown. Each area is sorted by name. Click an area's title bar in the tab to fold it.")
    view:Toggle("Open and close the tab with the bags", function() return inventory.db.openWithBags ~= false end,
        function(value) inventory.db.openWithBags = value end,
        { tip = "When the bags are opened or closed (the bag keys, a vendor window, combined bags or all bags), this tab opens or closes too." })
    view:Toggle("Keep the combined bag window closed", function() return inventory.db.hideCombined ~= false end,
        function(value) inventory.db.hideCombined = value inventory:ApplySuppress() end,
        { tip = "The bag keys and vendor windows open this tab only. The Combined bags button in the tab opens the window when you want it." })
    view:Toggle("Hide the game's own row of bag buttons", function() return inventory.db.hideBagBar ~= false end,
        function(value) Run("inventory bagbar " .. (value and "hide" or "show")) end,
        { reload = true, tip = "The Bags area at the bottom of the tab has the bag slots instead. The keys that open the bags still work." })
    view:Toggle("Mark equipped items with a green frame", function() return inventory.db.markEquipped end,
        function(value) inventory.db.markEquipped = value inventory.Window:Refresh(true) end,
        { tip = "Marks items you are wearing or have in the ammo slot. It also marks other copies of them in your bags." })
    for _, def in ipairs(inventory.AREAS) do
        local area = inventory.db.areas[def.id]
        view:Header(def.title)
        view:Toggle("Show this area", function() return area.shown end,
            function(value) area.shown = value inventory.Window:Refresh(true) end)
        if def.id == "camp" then
            view:Note("These are buttons that use the item when clicked, so they stay a grid of icons. Items shown here are left out of the other areas.")
        elseif def.id == "bags" then
            view:Note("The backpack and your bag slots, to change the bags: drop a bag on a slot, or click one to pick it up and click another slot to swap. Each shows how many of its slots are free.")
        else
            local button = view:Button("", function()
                area.mode = area.mode == "grid" and "list" or "grid"
                inventory.Window:Refresh(true)
            end, { tip = "Switches this area between a grid of icons and a list of icons with names." })
            view.widgets[#view.widgets + 1] = function()
                button:SetText("Display: " .. (area.mode == "grid" and "grid of icons" or "list with names"))
            end
        end
        view:Number("Icon size in the grid", function() return area.iconSize end,
            function(value) area.iconSize = value inventory.Window:Refresh(true) end, 16, 48)
        if def.id == "ammo" then
            view:Toggle("Split by quiver or ammo pouch and other bags", function() return area.split end,
                function(value) area.split = value inventory.Window:Refresh(true) end)
        end
        view:Toggle("Start folded", function() return area.collapsed end,
            function(value) area.collapsed = value inventory.Window:Refresh(true) end)
    end
    view:Space(8)
    view:Button("Open the inventory tab", function() Run("inventory") end)
end)

---------------------------------------------------------------------
-- Pets
---------------------------------------------------------------------
Config:AddPanel("pets", "Hunter pets", function(view)
    local pets = ns.Pets
    view:Header("Hunter pets")
    if not (pets and pets.db and pets.active) then
        view:Note("The Pets module is not running.")
        return
    end
    view:Note(("A database of %d tameable pets in %d families, with their levels, where to find them, what they eat and what they know. It opens as a tab in the right-hand drawer, or with /ggg pets."):format(pets:Count(), #pets:Families()))
    view:Button("Open the pet window", function() Run("pets") end)
    view:Space(8)
    view:Header("Where the data comes from")
    view:Note("Beastmaster (beastmaster.io), a fan project for hunters. It builds on Wowhead's Classic hunter pet guides and on Petopia, made by Sandra \"Mania\" Powers. It is not affiliated with Blizzard Entertainment. The data was read from the site on 2026-11-30.")
    view:Button("Show the source in chat", function() Run("pets credits") end)
end)

---------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------
Config:AddPanel("chat", "Chat", function(view)
    local chat = ns.Chat
    view:Header("Chat")
    if not (chat and chat.db and chat.active) then
        view:Note("The Chat module is not running.")
        return
    end
    view:Note("The chat panels live in the left drawer. Each shows the kinds of messages you choose for it. Each header has buttons to minimize a panel and to move it up or down. The game's own chat windows are not changed. Typing uses the game's chat box: press Enter or click the bar under the panels.")
    view:Toggle("Show the time before each new line", function() return chat.db.timestamps == true end,
        function(value) chat.db.timestamps = value end)
    view:Toggle("Hide the game's own chat windows", function() return chat.db.hideDefault ~= false end,
        function(value) Run("chat default " .. (value and "hide" or "show")) end,
        { reload = true, tip = "Turns the game's chat windows and their tabs invisible. The chat box you type in stays. The combat log window goes with them." })
    view:Space(8)
    view:Header("Panels")
    for index = 1, chat.PANELS do
        view:Button(("Choose channels for panel %d"):format(index), function() chat.Panel:Edit(index) end,
            { tip = ("Panel %d is called %s now."):format(index, chat.db.panels[index].name) })
    end
    view:Space(8)
    view:Button("Open or close the chat drawer", function() Run("chat") end)
    view:Button("Put a sample line in each panel", function() Run("chat test") end)
end)

---------------------------------------------------------------------
-- Drawers
---------------------------------------------------------------------
Config:AddPanel("drawers", "Drawers", function(view)
    local drawers = ns.Drawers
    view:Header("Drawers")
    if not (drawers and drawers.db and drawers.active) then
        view:Note("The Drawers module is not running.")
        return
    end
    view:Note("Four drawers, one in each quadrant of the screen, hold tabs. Click a tab at the screen edge to slide its drawer open, and click it again to close it.")
    for _, name in ipairs({ "top left", "top right", "bottom left", "bottom right" }) do
        view:Button(("Open or close the %s drawer"):format(name), function() Run("drawers " .. name) end)
    end
    view:Space(8)
    view:Header("Tabs")
    local list = drawers:List()
    if #list == 0 then view:Note("No tabs yet. Modules add their windows here.") end
    local ORDER = { "top-left", "top-right", "bottom-left", "bottom-right" }
    local function Next(q)
        for index, name in ipairs(ORDER) do
            if name == q then return ORDER[index % #ORDER + 1] end
        end
        return ORDER[1]
    end
    local function Words(q) return (q:gsub("-", " ")) end
    for _, info in ipairs(list) do
        view:Button(("Move %s to the %s drawer"):format(info.title, Words(Next(info.quadrant))), function()
            -- The tab's drawer is read again here, since it may have been moved since the section was drawn.
            for _, now in ipairs(drawers:List()) do
                if now.id == info.id then Run(("drawers move %s %s"):format(info.id, Words(Next(now.quadrant)))) end
            end
        end, { tip = ("%s is in the %s drawer now. Pressing this moves it to the next one."):format(info.title, Words(info.quadrant)) })
    end
end)

---------------------------------------------------------------------
-- Track
---------------------------------------------------------------------
Config:AddPanel("track", "Track", function(view)
    local track = ns.Track
    view:Header("Track")
    if not (track and track.db) then
        view:Note("The Track module is not running.")
        return
    end
    view:Note("Names of monsters and players you want to know about. When one turns up near you, a blue bar appears with a sound.")
    view:Toggle("Show the alert bars", function() return track.db.alerts end,
        function(value) track.db.alerts = value end)
    view:Toggle("Play the alert sound", function() return track.db.sound end,
        function(value) track.db.sound = value end)
    view:Toggle("Alert for common monsters", function() return not track.db.skipCommon end,
        function(value) track.db.skipCommon = not value end,
        { tip = "Off: no bar for an ordinary monster (not a rare, elite or boss) that a quest, the zone or a pet skill put on the list. Names you typed or added from your target always alert." })
    view:Number("Seconds a bar stays", function() return track.db.duration end,
        function(value) track.db.duration = value end, 5, 300)
    view:Space(8)
    view:Header("Click macro")
    view:Note("Clicking a bar targets the monster first. These macro lines then run, so you can add your own actions. {name} is the monster's name. Macro lines such as /cast Hunter's Mark, /petattack or /say Found {name}! work. The game limits a macro to 255 characters.")
    view:Text("Macro lines run after the click targets", function() return track.db.clickMacro end,
        function(value)
            track.db.clickMacro = value or ""
            if track.Bars then track.Bars:ReapplyMacros() end
        end, { lines = 4, maxLetters = 255 })
    view:Space(8)
    view:Header("Quests")
    view:Toggle("Keep the list in step with my quests", function() return track.db.autoQuests ~= false end,
        function(value) track.db.autoQuests = value end,
        { tip = "Adds the specific monsters your quests want killed, and takes them off again when the quest no longer needs them." })
    view:Toggle("Also take monsters a quest wants many of", function() return track.db.questAll == true end,
        function(value) Run("track quests all " .. (value and "on" or "off")) end,
        { tip = "A quest that wants eight of a common monster would raise a bar for each one you pass, so this is off by default." })
    view:Space(8)
    view:Header("Actions")
    view:Button("Open the track window", function() Run("track") end)
    view:Button("Read my quests now", function() Run("track quests") end)
    view:Button("Show a sample bar", function() Run("track test") end)
end)

---------------------------------------------------------------------
-- Gathering and Fishing
---------------------------------------------------------------------
Config:AddPanel("gathering", "Gathering", function(view)
    local gathering = ns.Gathering
    view:Header("Gathering")
    if not (gathering and gathering.db) then
        view:Note("The Gathering module is not running.")
        return
    end
    view:Note("Counts what herbs, ore and skinning give you, in a tab of the right drawer. Alerts show in the notification area. The game does not tell addons about nodes you cannot see, so the node alert works on a node you point at.")
    view:Header("Kinds this character gathers")
    view:Note("Switch off what this character does not use. A hunter who only fishes can switch off the other three. It is kept for each character.")
    for _, id in ipairs(gathering.order) do
        view:Toggle(gathering.kinds[id].title .. " (" .. id .. ")", function() return gathering:KindOn(id) end,
            function(value) gathering:SetKindOn(id, value) end)
    end
    view:Space(8)
    view:Header("Alerts")
    view:Toggle("Show alert bars for watched names", function() return gathering.db.alerts end,
        function(value) gathering.db.alerts = value end)
    view:Toggle("Alert when I point at a watched node", function() return gathering.db.nodeAlerts end,
        function(value) gathering.db.nodeAlerts = value end)
    view:Toggle("Play the alert sound", function() return gathering.db.sound end,
        function(value) gathering.db.sound = value end)
    view:Number("Seconds a bar stays", function() return gathering.db.duration end,
        function(value) gathering.db.duration = value end, 2, 60)
    view:Space(8)
    view:Header("Watched names")
    view:Note("The names of items or nodes to alert for, one at a time: /ggg gather watch add Rosecap")
    view:Button("Show the watched names", function() Run("gather watch") end)
    view:Space(8)
    view:Header("Actions")
    view:Button("Open the gathering window", function() Run("gather") end)
    view:Button("Show a sample bar", function() Run("gather test") end)
    view:Button("Clear this session's counts", function() Run("gather clear") end)
end)

Config:AddPanel("fishing", "Fishing", function(view)
    local fishing = ns.Fishing
    view:Header("Fishing")
    if not (fishing and fishing.db) then
        view:Note("The Fishing module is not running.")
        return
    end
    view:Note("Adds fishing to the Gathering window: your casts, your catches and how many were junk. It needs the Gathering module.")
    view:Toggle("Group gray catches into one line", function() return fishing.db.groupJunk end,
        function(value) fishing.db.groupJunk = value end,
        { tip = "Gray items are counted as one line, Junk, so they do not fill the list. It applies to catches from now on." })
    view:Space(8)
    view:Button("Open the fishing list", function() Run("fish") end)
end)

---------------------------------------------------------------------
-- Layers
---------------------------------------------------------------------
Config:AddPanel("layers", "Layers", function(view)
    local layers = ns.modules.Layers
    view:Header("Layers")
    view:Note("A probe that watches for the layer refresh warning and logs what the game does, so the warning can be built properly later. It has no effect on play.")
    if not (layers and layers.settings) then
        view:Note("The Layers module is not running.")
        return
    end
    view:Toggle("Watch for the layer refresh warning",
        function() return layers.settings.armed end,
        function(value) Run("layers probe " .. (value and "on" or "off")) end)
    view:Space(8)
    view:Button("Print the last lines of the log", function() Run("layers log") end)
    view:Button("Add a note to the log", function() Run("layers note") end,
        { tip = "Use it the moment a warning shows, so the log has a marker next to it." })
    view:Button("Clear the log", function() Run("layers clear") end)
end)

---------------------------------------------------------------------
-- About
---------------------------------------------------------------------
Config:AddPanel("about", "About and commands", function(view)
    view:Header("GGG UI Manager")
    view:Note(("Version %s. Good Girl Gamer UI Manager: one addon that arranges the game's interface, built from modules."):format(tostring(ns.version)))
    view:Header("Commands")
    local lines = {
        "/ggg help   the list of commands",
        "/ggg modules   which modules are on",
        "/ggg config   this window",
    }
    for _, command in ipairs(ns.CommandList or {}) do
        if command.name ~= "config" then
            lines[#lines + 1] = ("/ggg %s   %s"):format(command.name, command.help or "")
        end
    end
    view:Note(table.concat(lines, "\n"))
end)
