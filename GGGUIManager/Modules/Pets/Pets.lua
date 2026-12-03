local addonName, ns = ...

-- Pets: a browsable database of the tameable hunter pets of WoW Forever. Each pet has its level range, rarity, family,
-- skin, where it is found, attack speed, diet and the abilities it knows, and each family has its role and damage
-- modifier. The window is a tab in the right-hand drawer (Window.lua).
--
-- THE DATA IS NOT MINE. It comes from Beastmaster (https://beastmaster.io/forever/), a fan project, which in turn
-- builds on Wowhead's Classic hunter pet guides and on Petopia, the pet database made by Sandra "Mania" Powers. It
-- was read from the site's public pages on 2026-11-30 (site version
-- v1.39.599) and is stored in Data.lua with that credit. The window, the commands and the credits line always name the
-- source and show its address, because WoW cannot open a browser. The address is shown in a box to copy.
--
-- /ggg pets                 open or close the pet window
-- /ggg pets <text>          open it with a search for a name, zone, skin or ability
-- /ggg pets credits         the source, with the address to copy
-- /ggg pets help

local Pets = {}
ns:RegisterModule("Pets", Pets)
ns.Pets = Pets
Pets.active = false

-- Rarity: the colours are the game's item quality colours.
Pets.RARITY = {
    N = { name = "Normal", r = 1, g = 1, b = 1 },
    R = { name = "Rare", r = 0.0, g = 0.44, b = 0.87 },
    E = { name = "Elite", r = 0.64, g = 0.21, b = 0.93 },
}

local DIETS = { Br = "Bread", Ch = "Cheese", Fi = "Fish", Fr = "Fruit", Fu = "Fungus", Me = "Meat" }

local list -- every pet, sorted by level then name
local families = {}

---------------------------------------------------------------------
-- The data
---------------------------------------------------------------------
function Pets:Source()
    return ns.PetData and ns.PetData.source
end

-- Reads the stored rows into tables the first time they are needed.
local function Load()
    if list then return end
    list = {}
    local data = ns.PetData
    if not data then return end
    for _, family in ipairs(data.families) do
        families[#families + 1] = family
        family.url = data.source.url .. "family/" .. family.id
        for _, row in ipairs(family.pets) do
            local npc, rarity, name, level, skin, zone, speed, diet, abilities = strsplit("|", row)
            local low, high = (level or ""):match("^(%d+)%-?(%d*)$")
            low = tonumber(low) or 0
            high = tonumber(high) or low
            local foods = {}
            for code in (diet or ""):gmatch("%a%a") do foods[#foods + 1] = DIETS[code] or code end
            abilities = (abilities or ""):gsub(";", ", ")
            list[#list + 1] = {
                family = family, npc = npc, rarity = rarity, name = name, level = level, low = low, high = high,
                skin = skin or "", zone = zone or "", speed = speed or "", diet = table.concat(foods, ", "),
                abilities = abilities,
                search = (name .. " " .. (skin or "") .. " " .. (zone or "") .. " " .. family.name .. " " .. abilities):lower(),
            }
        end
    end
    table.sort(list, function(a, b)
        if a.low ~= b.low then return a.low < b.low end
        return a.name < b.name
    end)
end

function Pets:Families()
    Load()
    return families
end

-- The pets that match a text search, one family (or nil for all) and a level the pet must be tameable at (or nil).
function Pets:Query(text, family, maxLevel)
    Load()
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local result = {}
    for _, pet in ipairs(list) do
        if (not family or pet.family == family)
            and (not maxLevel or pet.low <= maxLevel)
            and (text == "" or pet.search:find(text, 1, true)) then
            result[#result + 1] = pet
        end
    end
    return result
end

-- The names of the rare pets found in a zone, as the game gives the zone's name. A pet's zone in the data can carry a
-- note in brackets ("Zul'Gurub (Raid)") or a place before the zone ("Spirit Den, Stranglethorn Vale"), so both forms
-- are matched. Used by the Zoning module.
local zoneIndex

local function ZoneKey(text)
    text = (text or ""):gsub("%s*%b()%s*$", "")
    return (text:gsub("^%s+", ""):gsub("%s+$", "")):lower()
end

function Pets:RareNamesIn(zone)
    Load()
    if not zoneIndex then
        zoneIndex = {}
        local function Put(key, name)
            if key == "" then return end
            zoneIndex[key] = zoneIndex[key] or {}
            zoneIndex[key][name:lower()] = name
        end
        for _, pet in ipairs(list) do
            if pet.rarity == "R" then
                Put(ZoneKey(pet.zone), pet.name)
                local tail = pet.zone:match(",%s*(.+)$")
                if tail then Put(ZoneKey(tail), pet.name) end
            end
        end
    end
    local names = {}
    for _, name in pairs(zoneIndex[ZoneKey(zone)] or {}) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function Pets:Count()
    Load()
    return #list
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Pets:Init(settings)
    if settings.tameable == nil then settings.tameable = false end
    self.db = settings
    return true
end

function Pets:Enable()
    if self.active then return end
    self.active = true
    local ok, err = pcall(function()
        local window = self.Window
        if self.StartSkillWatch then self:StartSkillWatch() end
        if ns.Drawers and ns.Drawers.active then
            ns.Drawers:Register({
                id = "pets", title = "Hunter pets", icon = "Interface\\Icons\\Ability_Hunter_BeastTaming", quadrant = "bottom-right",
                build = function() return window:Build() end,
            })
        end
    end)
    if not ok then print(ns.PREFIX .. "Pets failed to start: " .. tostring(err)) end
end

function Pets:Disable()
    if self.active then print(ns.PREFIX .. "Pets: turned off. The window goes away after /reload.") end
end

-- Opens the window, with a search if one is given.
function Pets:Open(search)
    local window = self.Window
    if ns.Drawers and ns.Drawers:Has("pets") then
        if search then
            window:SetSearch(search)
            if not window:IsOpen() then ns.Drawers:ToggleTab("pets") end
        else
            ns.Drawers:ToggleTab("pets")
        end
    else
        window:ToggleFloating(search)
    end
end

---------------------------------------------------------------------
-- Commands: /ggg pets
---------------------------------------------------------------------
function Pets:PrintCredits()
    local source = self:Source()
    if not source then
        print(ns.PREFIX .. "the pet data is missing.")
        return
    end
    print(ns.PREFIX .. ("Pet data from %s, read on %s (site version %s)."):format(source.name, source.fetched, source.version))
    for _, line in ipairs(source.credits) do print("  " .. line) end
    print("  Address to copy into a browser: " .. source.url)
    print("  The pet window shows it in a box you can copy with Ctrl+C.")
end

ns:RegisterCommand("pets", function(rest)
    if not (Pets.db and Pets.active) then
        print(ns.PREFIX .. "Pets is not running.")
        return
    end
    local text = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local lower = text:lower()
    if lower == "" then
        Pets:Open(nil)
    elseif lower == "credits" or lower == "credit" or lower == "link" then
        Pets:PrintCredits()
    elseif lower == "skills" then
        local zone = (ns.Zoning and ns.Zoning.zone) or GetRealZoneText() or ""
        Pets:SkillReport(zone, UnitLevel("player"))
    elseif lower == "help" then
        print(ns.PREFIX .. "pets commands:")
        print("  /ggg pets   open or close the pet window")
        print("  /ggg pets <text>   search by name, zone, skin or ability")
        print("  /ggg pets credits   where the data comes from, with the address")
        print("  /ggg pets skills   the pet abilities you know, and the beasts of this zone that would teach a new one")
    else
        Pets:Open(text)
    end
end, "the hunter pet database (/ggg pets help)")
