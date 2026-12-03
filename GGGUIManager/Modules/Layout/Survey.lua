local addonName, ns = ...
local Layout = ns.Layout

-- A look at where the components sit now, before they reserve cells themselves. It measures the frame of each known
-- component against the grid and reports which cells it touches and how much of each cell its frame covers, and what
-- breaks the rules: anything permanent in the centre, a ring cell covered by more than 25 percent, and a component in the
-- drawer columns that is not a drawer.
--
-- A frame is measured as a whole rectangle, so the cover is more than what is really drawn when a component has gaps in it
-- (the Cluster has some). The numbers are an upper limit. Frames that are hidden or empty at the moment are measured too.

local Survey = {}
Layout.Survey = Survey
Survey.observed = {}

local COLS, ROWS = Layout.COLS, Layout.ROWS
local MIN_SHARE = 0.05 -- a cell counts as touched from this much of it covered

-- id, owner, reserved (the id of the reservation the component belongs in, so the survey can say when it reaches
-- outside it), tier1 (a Tier 1 component), alert (shows in the notification area, so the centre is allowed), exempt
-- (follows a unit or opens on demand, so no cell rules apply), and the names of the frames (or a prefix, to take every frame whose name starts with it).
Survey.known = {
    { id = "cluster-player", owner = "Cluster", reserved = "cluster-player", frames = { "GGGUIManagerClusterPlayer",
        "GGGUIManagerClusterPlayerCast", "GGGUIManagerHunterAspects", "GGGUIManagerHunterTracking", "GGGUIManagerHunterTraps",
        "GGGUIManagerHunterFeignDeath", "GGGUIManagerHunterCooldowns", "GGGUIManagerHunterAmmo" } },
    { id = "cluster-pet", owner = "Cluster", reserved = "cluster-pet", frames = { "GGGUIManagerClusterPet",
        "GGGUIManagerClusterPetBar", "GGGUIManagerHunterPetActions", "GGGUIManagerHunterPetBig" } },
    { id = "cluster-bars-left", owner = "Cluster", reserved = "cluster-bars-left",
        frames = { "GGGUIManagerClusterActionBar1", "GGGUIManagerClusterActionBar2" } },
    { id = "cluster-bars-right", owner = "Cluster", reserved = "cluster-bars-right",
        frames = { "GGGUIManagerClusterActionBar3", "GGGUIManagerClusterActionBar4" } },
    { id = "cluster-targets-left", owner = "Cluster", reserved = "cluster-targets-left",
        frames = { "GGGUIManagerClusterTarget", "GGGUIManagerClusterTargettarget" } },
    { id = "cluster-targets-right", owner = "Cluster", reserved = "cluster-targets-right",
        frames = { "GGGUIManagerClusterFocus", "GGGUIManagerClusterFocustarget" } },
    { id = "party", owner = "Party", tier1 = true, prefix = "GGGUIManagerParty" },
    { id = "hunter-dead-zone", owner = "Hunter", alert = true, frames = { "GGGUIManagerHunterDeadZone" } },
    { id = "hunter-nameplate", owner = "Hunter", exempt = true, frames = { "GGGUIManagerHunterNameplate" } },
    { id = "track-bars", owner = "Track", alert = true, frames = { "GGGUIManagerTrackBar1", "GGGUIManagerTrackBar2", "GGGUIManagerTrackBar3" } },
    { id = "foe-notices", owner = "FriendOrFoe", alert = true, frames = { "GGGFriendOrFoeNoticeBar1", "GGGFriendOrFoeNoticeBar2", "GGGFriendOrFoeNoticeBar3", "GGGUIManagerMetersAlert" } },
}

function Survey:Add(entry)
    self.known[#self.known + 1] = entry
end

-- left, bottom, right, top of a frame in the UIParent's units, or nil.
local function Rect(frame)
    if not (frame and frame.GetRect) then return nil end
    local left, bottom, width, height = frame:GetRect()
    if not left or not width or width <= 1 or height <= 1 then return nil end
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return left * scale, bottom * scale, (left + width) * scale, (bottom + height) * scale
end

local function Frames(entry)
    local found = {}
    for _, name in ipairs(entry.frames or {}) do
        local frame = _G[name]
        if type(frame) == "table" then found[#found + 1] = frame end
    end
    if entry.prefix then
        for name, value in pairs(_G) do
            if type(name) == "string" and name:sub(1, #entry.prefix) == entry.prefix and type(value) == "table"
                and value.GetRect and value.GetObjectType and value:GetObjectType() ~= "FontString" then
                found[#found + 1] = value
            end
        end
    end
    return found
end

-- The share of each cell the frames cover: { [cell key] = 0 to 1 }.
local function Cover(frames)
    local cells = {}
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local cw, ch = width / COLS, height / ROWS
    local used = 0
    for _, frame in ipairs(frames) do
        local left, bottom, right, top = Rect(frame)
        if left then
            used = used + 1
            for r = 1, ROWS do
                local cellTop, cellBottom = height - (r - 1) * ch, height - r * ch
                local overlapY = math.min(top, cellTop) - math.max(bottom, cellBottom)
                if overlapY > 0 then
                    for c = 1, COLS do
                        local cellLeft, cellRight = (c - 1) * cw, c * cw
                        local overlapX = math.min(right, cellRight) - math.max(left, cellLeft)
                        if overlapX > 0 then
                            local key = Layout.Key(c, r)
                            cells[key] = math.min(1, (cells[key] or 0) + (overlapX * overlapY) / (cw * ch))
                        end
                    end
                end
            end
        end
    end
    return cells, used
end

local function KeyName(key)
    return Layout.ColName(math.floor(key / 100)) .. "," .. Layout.RowName(key % 100)
end

function Survey:Run()
    local p = ns.PREFIX
    wipe(self.observed)
    print(p .. "layout survey: where the components are now (the whole frame counts as covered).")
    local problems = {}
    for _, entry in ipairs(self.known) do
        local frames = Frames(entry)
        local cells, used = Cover(frames)
        if used == 0 then
            print(("  %s (%s): not on screen, or not made yet."):format(entry.id, entry.owner))
        else
            local counts = { centre = 0, tier1 = 0, drawer = 0, free = 0 }
            local centre, strong = {}, {}
            local touched = {}
            for key, share in pairs(cells) do
                if share >= MIN_SHARE then
                    touched[key] = share
                    local c, r = math.floor(key / 100), key % 100
                    local zone = Layout.Zone(c, r)
                    counts[zone] = counts[zone] + 1
                    if zone == "centre" and not entry.alert and not entry.exempt then centre[#centre + 1] = KeyName(key) end
                    if zone == "tier1" and share > 0.25 and not entry.alert and not entry.exempt then
                        strong[#strong + 1] = KeyName(key)
                    end
                    if zone == "drawer" and entry.owner ~= "Drawers" and not entry.exempt then
                        problems[#problems + 1] = ("%s reaches into the drawer cell %s."):format(entry.id, KeyName(key))
                    end
                end
            end
            if entry.reserved then
                local held = Layout:Get(entry.reserved)
                if held then
                    local mine = {}
                    for _, cell in ipairs(held.cells) do mine[Layout.Key(cell[1], cell[2])] = true end
                    local outside = {}
                    for key in pairs(touched) do
                        if not mine[key] then outside[#outside + 1] = KeyName(key) end
                    end
                    if #outside > 0 then
                        table.sort(outside)
                        problems[#problems + 1] = ("%s reaches outside its reserved cells into %s."):format(entry.id, table.concat(outside, " "))
                    end
                end
            end
            self.observed[entry.id] = { id = entry.id, owner = entry.owner, tier1 = entry.tier1, cells = touched }
            local total = counts.centre + counts.tier1 + counts.drawer + counts.free
            print(("  %s (%s)%s: %d cells, %d in the ring, %d free, %d in the centre, %d in the drawer columns."):format(
                entry.id, entry.owner, entry.tier1 and " tier 1" or "", total, counts.tier1, counts.free, counts.centre, counts.drawer))
            if #centre > 0 then
                table.sort(centre)
                problems[#problems + 1] = ("%s sits in %d centre cell(s): %s."):format(entry.id, #centre, table.concat(centre, " "))
            end
            if #strong > 0 then
                table.sort(strong)
                problems[#problems + 1] = ("%s covers more than 25%% of %d ring cell(s): %s."):format(entry.id, #strong, table.concat(strong, " "))
            end
            if entry.tier1 and counts.free + counts.drawer > 0 then
                problems[#problems + 1] = ("%s is tier 1 and also reaches %d cell(s) outside the ring."):format(entry.id, counts.free + counts.drawer)
            end
        end
    end
    -- two components on one cell
    local owners = {}
    for id, found in pairs(self.observed) do
        for key, share in pairs(found.cells) do
            if share > 0.25 then
                owners[key] = owners[key] or {}
                owners[key][#owners[key] + 1] = id
            end
        end
    end
    for key, ids in pairs(owners) do
        if #ids > 1 then
            table.sort(ids)
            problems[#problems + 1] = ("cell %s is shared by %s."):format(KeyName(key), table.concat(ids, " and "))
        end
    end
    for _, text in ipairs(Layout:CheckReservations()) do problems[#problems + 1] = text end

    table.sort(problems)
    if #problems == 0 then
        print(p .. "layout survey: nothing breaks the rules.")
    else
        print(p .. ("layout survey: %d things break the rules."):format(#problems))
        for _, text in ipairs(problems) do print("  - " .. text) end
    end
    if Layout.Overlay then Layout.Overlay:Redraw() end
end
