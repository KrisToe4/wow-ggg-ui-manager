local addonName, ns = ...

-- Inventory: the list of tradeskill tools, the things you carry to do a skill rather than to use up or wear. They get an
-- area of their own in the Inventory tab. Several of them can be held in a weapon slot (the pick, the hammer, the knife),
-- so they would otherwise be listed with the weapons and armor.
--
-- The names are written from what the game calls these items, in lower case, and are not yet checked against this
-- client. An item is a tool when its name is in NAMES or matches a pattern in PATTERNS, or when it is a fishing pole by
-- item type. Adding a tool is one line. /ggg inventory tools lists what the bags hold that counts as one, so a tool that
-- is missing can be told apart from one that is misnamed here.

local Tools = {}
ns.InventoryTools = Tools

-- [lower case name] = the skill it is for.
Tools.NAMES = {
    ["blacksmith hammer"] = "Blacksmithing",
    ["mining pick"] = "Mining",
    ["skinning knife"] = "Skinning",
    ["finkle's skinner"] = "Skinning",
    ["arclight spanner"] = "Engineering",
    ["gyromatic micro-adjustor"] = "Engineering",
    ["gnomish army knife"] = "Engineering",
    ["thieves' tools"] = "Lockpicking",
    ["jeweler's kit"] = "Jewelcrafting",
    ["nat pagle's extreme angler fc-5000"] = "Fishing",
    ["seth's graphite fishing pole"] = "Fishing",
    ["big iron fishing pole"] = "Fishing",
    ["darkwood fishing pole"] = "Fishing",
    ["strong fishing pole"] = "Fishing",
    ["arcanite fishing pole"] = "Fishing",
    ["fishing pole"] = "Fishing",
}

-- { pattern on the lower case name, skill }.
Tools.PATTERNS = {
    { "^runed .+ rod$", "Enchanting" }, -- Runed Copper Rod up to the Eternium one
    { "fishing pole$", "Fishing" },
}

local FISHING_CLASS, FISHING_SUBCLASS = 2, 20 -- item class Weapon, subclass Fishing Pole

-- The skill a tool is for, or nil when the item is not a tool.
function Tools.Skill(name, classID, subClassID)
    if classID == FISHING_CLASS and subClassID == FISHING_SUBCLASS then return "Fishing" end
    if type(name) ~= "string" then return nil end
    local lower = name:lower()
    if Tools.NAMES[lower] then return Tools.NAMES[lower] end
    for _, rule in ipairs(Tools.PATTERNS) do
        if lower:find(rule[1]) then return rule[2] end
    end
    return nil
end
