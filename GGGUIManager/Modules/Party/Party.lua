local addonName, ns = ...

-- Party: your group members as round portraits, one in each of four cells of the layout grid: -3,-2, -2,-3, 2,-3 and
-- 3,-2 (D-074, D-077). The members themselves are in Member.lua. This file holds the module, the placement and the
-- commands. The module reserves the whole U of nine cells, and the other five are kept for later.
--
-- When the Layout module is off the members sit on a curved arc (a bowl shape) just above the target of target and
-- focus frames of the Cluster's old block layout: members 1 to 4 run left to right, the bowl is open at the top, its
-- lowest part is over the target of target and focus frames, and the two outer members sit higher on each side.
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

-- The cell of each member, left to right, and the cells the module reserves.
local MEMBER_CELLS = { "-3,-2", "-2,-3", "2,-3", "3,-2" }
local RESERVED_CELLS = "-3,-2 -3,-3:3,-3 3,-2"
-- A member is the round portrait with its name below (13 pixels) and up to three debuff icons above (18 pixels).
local ABOVE, BELOW = 18, 13

local function ReserveCells()
    local L = ns.Layout
    if not (L and L.active) then return end
    pcall(L.Reserve, L, { owner = "Party", id = "party", cells = RESERVED_CELLS, tier1 = true, coverage = 0.2,
        note = "four frames of about 60 by 90 pixels, one cell each" })
end

-- Where the portrait of a member goes in its cell, as an offset from the top left of the screen (the Cluster container
-- is the screen when its areas come from the layout): the portrait with its name and debuff icons is centred in the cell.
local function CellCentre(index)
    local L = ns.Layout
    if not (L and L.active and L:Get("party") and ns.Cluster and ns.Cluster.fromLayout) then return nil end
    local cells = L.Parse(MEMBER_CELLS[index])
    if not cells then return nil end
    local left, bottom, w, h = L:Box(cells)
    local top = UIParent:GetHeight() - (bottom + h)
    local used = ABOVE + Party.SIZE + BELOW
    return left + w / 2, top + (h - used) / 2 + ABOVE + Party.SIZE / 2
end

local function Build(container, areas)
    if Party.built then return end
    Party.built = true
    for index = 1, #Party.ANGLES do
        local member = Party.CreateMember(container, "party" .. index)
        local cx, cy = CellCentre(index)
        if cx then
            member:SetPoint("CENTER", container, "TOPLEFT", cx, -cy)
        else
            local x, y = MemberCentre(index, areas.targets)
            member:SetPoint("CENTER", container, "TOPLEFT", x, y)
        end
        Party.members[index] = member
    end
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Party:Init(settings)
    self.settings = settings
    ReserveCells() -- before the members are built, which happens below once the Cluster is built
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
    print(ns.PREFIX .. "party members, one in each of the cells -3,-2, -2,-3, 2,-3 and 3,-2")
    print(("  module is %s, %d members built"):format(Party.active and "on" or "off", #Party.members))
    print("  /ggg party preview   show four sample members to see the layout, again to turn it off")
end, "preview (the round party frames)")
