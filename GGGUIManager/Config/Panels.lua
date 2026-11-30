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
    Camp = "the camp row: hearthstone, sleeping bag, campfire kits, food and drink",
    Party = "party members as round portraits on a curved arc",
    Bags = "one combined bag window, junk selling and the remembered bank",
    FriendOrFoe = "friends' alts, the foes list and foe alerts",
    Track = "a list of monsters and players to watch for, and from quests",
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
    view:Button("Move the dead zone box", function() Run("hunter deadzone unlock") end,
        { tip = "Drag the box where you want it, then press Lock below." })
    view:Button("Lock the dead zone box", function() Run("hunter deadzone lock") end)
end)

---------------------------------------------------------------------
-- Camp
---------------------------------------------------------------------
Config:AddPanel("camp", "Camp", function(view)
    view:Header("Camp")
    view:Note("The camp row beside the player area: hearthstone, sleeping bag, toy, campsite objects, and the best food and drink in your bags. It has no settings of its own.")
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
    view:Number("Seconds a bar stays", function() return track.db.duration end,
        function(value) track.db.duration = value end, 5, 300)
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
