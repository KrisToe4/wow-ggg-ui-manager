local addonName, ns = ...

-- Party: your group members as round portraits on a curved arc (a bowl shape) just above the target of target
-- and focus frames of the Cluster, close to where the eyes are. The members themselves are in Member.lua. This
-- file holds the module, the arc layout and the commands.
--
-- Party members 1 to 4 run left to right along the arc. The bowl is open at the top. Its lowest part is over the
-- target of target and focus frames, and the two outer members sit higher on each side.
--
-- /ggg party           what the module shows and the commands
-- /ggg party preview   show four sample members to see the layout when you are not in a group

local Party = {}
ns:RegisterModule("Party", Party)
ns.Party = Party
Party.members = {}
Party.active = false
Party.previewing = false

---------------------------------------------------------------------
-- Layout. These are defaults to adjust after seeing them in the game.
---------------------------------------------------------------------
Party.SIZE = 60 -- width and height of one round member
Party.RADIUS = 170 -- radius of the arc
Party.ANGLES = { -60, -21, 21, 60 } -- degrees from straight down, one for each member
Party.NAME_HEIGHT = 14 -- room under each member for the name
Party.GAP = 6 -- space between the target strip and the arc
Party.TEXTURES = "Interface\\AddOns\\GGGUIManager\\Textures\\"

-- The centre of member `index` as an offset from the top left of the Cluster container. A positive y is above it.
local function MemberCentre(index, targetsRect)
    local angles = Party.ANGLES
    local lowest = 90
    for _, angle in ipairs(angles) do
        if math.abs(angle) < lowest then lowest = math.abs(angle) end
    end
    local radians = math.rad(angles[index])
    local lowestCos = math.cos(math.rad(lowest))
    local x = targetsRect[1] + targetsRect[3] / 2 + Party.RADIUS * math.sin(radians)
    local y = Party.NAME_HEIGHT + Party.GAP + Party.SIZE / 2 + Party.RADIUS * (lowestCos - math.cos(radians))
    return x, y
end

local function Build(container, areas)
    if Party.built then return end
    Party.built = true
    local targets = areas.targets
    for index = 1, #Party.ANGLES do
        local member = Party.CreateMember(container, "party" .. index)
        local x, y = MemberCentre(index, targets)
        member:SetPoint("CENTER", container, "TOPLEFT", x, y)
        Party.members[index] = member
    end
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Party:Init(settings)
    self.settings = settings
    if ns.Cluster then
        ns.Cluster:OnBuilt(function(container, areas)
            local ok, err = pcall(Build, container, areas)
            if not ok then print(ns.PREFIX .. "Party failed to build: " .. tostring(err)) end
            if not Party.active then Party:Hide() end
        end)
        -- The default party frames are hidden with the other default frames when Cluster hides them.
        ns.Cluster:ReplaceDefaultFrame("PartyFrame")
    end
    return true
end

function Party:Enable()
    Party.active = true
    for _, member in ipairs(Party.members) do member:Enable() end
end

function Party:Hide()
    for _, member in ipairs(Party.members) do member:Disable() end
end

function Party:Disable()
    Party.active = false
    Party:Hide()
end

---------------------------------------------------------------------
-- Preview
---------------------------------------------------------------------
local function SetPreview(on)
    if InCombatLockdown() then
        print(ns.PREFIX .. "Party: the preview cannot change in combat.")
        return
    end
    if not Party.built then
        print(ns.PREFIX .. "Party: the layout is not built yet. Is Cluster on?")
        return
    end
    Party.previewing = on
    for _, member in ipairs(Party.members) do member:SetPreview(on) end
    print(ns.PREFIX .. (on and "Party: preview on. /ggg party preview again turns it off."
        or "Party: preview off."))
end

ns:RegisterCommand("party", function(rest)
    local word = (rest or ""):lower():match("^%s*(%S*)")
    if word == "preview" then
        SetPreview(not Party.previewing)
        return
    end
    print(ns.PREFIX .. "party members on a curved arc above the target of target and focus frames")
    print(("  module is %s, %d members built"):format(Party.active and "on" or "off", #Party.members))
    print("  /ggg party preview   show four sample members to see the layout, again to turn it off")
end, "preview (the round party arc)")
