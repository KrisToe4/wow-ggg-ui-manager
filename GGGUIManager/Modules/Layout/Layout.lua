local addonName, ns = ...

-- Layout: the screen as a 10 by 10 grid, and a place where modules reserve the cells their components use (D-073).
--
-- The grid. The screen is cut into 10 columns and 10 rows. Cells are named by column and row counted away from the middle
-- with no zero: columns -5 to -1 then 1 to 5 from left to right, rows 5 to 1 then -1 to -5 from top to bottom. So 1,1 is
-- the square up and to the right of the middle, and -5,5 is the top left corner.
--
-- The zones.
--   centre  the 16 cells from -2,-2 to 2,2. Nothing permanent goes here. Messages that can be dismissed are fine.
--   tier1   the 20 cells of the ring around it, out to -3,-3 and 3,3. Things you want to see or click at all times,
--           in combat too (party frames, for one). A permanent component should cover at most 25 percent of the world in
--           each cell.
--   drawer  the two outer columns on each side (-5, -4, 4 and 5), the full height. The Drawers module holds them.
--   free    the rest of each quadrant: three cells wide and two tall at the top and at the bottom of the screen.
--   Tier 1 components may also sit in free cells, but the less the better.
--
-- Exceptions. Components that open on demand (windows and dialogs) and ones that follow a unit (nameplates) are not
-- held to the cell rules. A module records them with Layout:Exempt. Alerts (tracking, friend or foe, aggro, dead zone)
-- stack downward from the notification area, the two cells -1,2 and 1,2, which is allowed to be in the centre because
-- alerts are temporary. Modules record that they use it with Layout:AlertUser.
--
-- Reserving. A module reserves cells for each component when it starts, and modules start in load order, so the first to
-- ask holds the cells. A reservation is any shape made of whole cells that touch along their sides. A component does not
-- have to fill its cells, but no other component can use them. If the cells asked for are taken, in the centre or in the
-- drawer columns, the reservation slides to the nearest free cells of the same shape (D-073).
--
-- This file is the grid and the reservations. Overlay.lua draws it. Survey.lua looks at where the components are now.
--
-- /ggg layout grid            show or hide the grid over the screen
-- /ggg layout list            what is reserved
-- /ggg layout survey          where the components are now, and what breaks the rules
-- /ggg layout set <id> <cells>   use these cells for a component, such as 3,-3:5,-4 (a block) or 1,1 2,1 (cells)
-- /ggg layout set <id> clear

local Layout = {}
ns:RegisterModule("Layout", Layout)
ns.Layout = Layout

Layout.COLS, Layout.ROWS = 10, 10
local COLS, ROWS = Layout.COLS, Layout.ROWS

---------------------------------------------------------------------
-- Cell names
---------------------------------------------------------------------
-- A cell is { c, r }: column 1 to 10 from the left, row 1 to 10 from the top.
function Layout.ColName(c) return c <= 5 and c - 6 or c - 5 end
function Layout.RowName(r) return r <= 5 and 6 - r or 5 - r end
local ColName, RowName = Layout.ColName, Layout.RowName

local function ColIndex(x)
    if x == 0 or x < -5 or x > 5 then return nil end
    return x < 0 and x + 6 or x + 5
end
local function RowIndex(y)
    if y == 0 or y < -5 or y > 5 then return nil end
    return y > 0 and 6 - y or 5 - y
end

local function Key(c, r) return c * 100 + r end
Layout.Key = Key

function Layout.CellName(cell)
    return ColName(cell[1]) .. "," .. RowName(cell[2])
end

-- Which zone a cell is in: "centre", "tier1", "drawer" or "free".
function Layout.Zone(c, r)
    local ax, ay = math.abs(ColName(c)), math.abs(RowName(r))
    if ax <= 2 and ay <= 2 then return "centre" end
    if ax <= 3 and ay <= 3 then return "tier1" end
    if ax >= 4 then return "drawer" end
    return "free"
end

-- "top left", "top right", "bottom left" or "bottom right".
function Layout.Quadrant(c, r)
    return (r <= 5 and "top" or "bottom") .. " " .. (c <= 5 and "left" or "right")
end

---------------------------------------------------------------------
-- Writing shapes
---------------------------------------------------------------------
-- A block from one corner to the other, as a list of cells.
function Layout.Rect(x1, y1, x2, y2)
    local c1, c2, r1, r2 = ColIndex(x1), ColIndex(x2), RowIndex(y1), RowIndex(y2)
    if not (c1 and c2 and r1 and r2) then return nil end
    local cells = {}
    for r = math.min(r1, r2), math.max(r1, r2) do
        for c = math.min(c1, c2), math.max(c1, c2) do cells[#cells + 1] = { c, r } end
    end
    return cells
end

-- "3,-3:5,-4" is a block, "1,1" a cell, and they can be listed with spaces: "1,1 2,1 3,-3:5,-4".
function Layout.Parse(text)
    if type(text) ~= "string" then return nil, "no cells" end
    local cells, seen = {}, {}
    local function Add(list)
        for _, cell in ipairs(list) do
            local key = Key(cell[1], cell[2])
            if not seen[key] then seen[key] = true; cells[#cells + 1] = cell end
        end
    end
    for token in text:gmatch("%S+") do
        local x1, y1, x2, y2 = token:match("^(-?%d+),(-?%d+):(-?%d+),(-?%d+)$")
        if not x1 then
            x1, y1 = token:match("^(-?%d+),(-?%d+)$")
            x2, y2 = x1, y1
        end
        if not x1 then return nil, "can't read " .. token end
        local rect = Layout.Rect(tonumber(x1), tonumber(y1), tonumber(x2), tonumber(y2))
        if not rect then return nil, token .. " is off the grid (columns and rows run -5 to -1 and 1 to 5)" end
        Add(rect)
    end
    if #cells == 0 then return nil, "no cells" end
    return cells
end

-- The cells as short text, "1,1 2,1 3,-3:5,-4" style, one block per run in a row.
function Layout.Describe(cells)
    local names = {}
    for _, cell in ipairs(cells) do names[#names + 1] = Layout.CellName(cell) end
    table.sort(names)
    if #names > 8 then
        local minC, maxC, minR, maxR = 99, 0, 99, 0
        for _, cell in ipairs(cells) do
            minC, maxC = math.min(minC, cell[1]), math.max(maxC, cell[1])
            minR, maxR = math.min(minR, cell[2]), math.max(maxR, cell[2])
        end
        return ("%d cells within %s to %s"):format(#cells,
            ColName(minC) .. "," .. RowName(minR), ColName(maxC) .. "," .. RowName(maxR))
    end
    return table.concat(names, " ")
end

---------------------------------------------------------------------
-- Screen positions
---------------------------------------------------------------------
-- The bounding box of cells in screen units (the UIParent's own), as left, bottom, width, height.
function Layout:Box(cells)
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local cw, ch = width / COLS, height / ROWS
    local minC, maxC, minR, maxR = 99, 0, 99, 0
    for _, cell in ipairs(cells) do
        minC, maxC = math.min(minC, cell[1]), math.max(maxC, cell[1])
        minR, maxR = math.min(minR, cell[2]), math.max(maxR, cell[2])
    end
    return (minC - 1) * cw, height - maxR * ch, (maxC - minC + 1) * cw, (maxR - minR + 1) * ch
end

-- The box of one cell.
function Layout:CellBox(c, r)
    return self:Box({ { c, r } })
end

---------------------------------------------------------------------
-- Reservations
---------------------------------------------------------------------
local reserved = {} -- [Key(c, r)] = the reservation that holds the cell
local list = {}     -- reservations in the order they were made
Layout.reserved, Layout.list = reserved, list

local function Contiguous(cells)
    local have = {}
    for _, cell in ipairs(cells) do have[Key(cell[1], cell[2])] = true end
    local start = cells[1]
    local seen, queue, count = { [Key(start[1], start[2])] = true }, { start }, 1
    while #queue > 0 do
        local cell = table.remove(queue)
        for _, step in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local c, r = cell[1] + step[1], cell[2] + step[2]
            local key = Key(c, r)
            if have[key] and not seen[key] then
                seen[key] = true
                count = count + 1
                queue[#queue + 1] = { c, r }
            end
        end
    end
    return count == #cells
end

-- Can these cells be used by this owner? Nobody holds them, they are in the grid, none is in the centre, and the drawer
-- columns belong to the Drawers module.
local function Fits(cells, owner, id, centreOk)
    for _, cell in ipairs(cells) do
        local c, r = cell[1], cell[2]
        if c < 1 or c > COLS or r < 1 or r > ROWS then return false end
        local zone = Layout.Zone(c, r)
        if zone == "centre" and not centreOk then return false end
        if zone == "drawer" and owner ~= "Drawers" then return false end
        local held = reserved[Key(c, r)]
        if held and held.id ~= id then return false end
    end
    return true
end

-- The nearest cells of the same shape that fit, looking outwards one step at a time.
local function Slide(cells, owner, id, centreOk)
    for distance = 1, 12 do
        for dc = -distance, distance do
            local rest = distance - math.abs(dc)
            for _, dr in ipairs(rest == 0 and { 0 } or { rest, -rest }) do
                local moved = {}
                for _, cell in ipairs(cells) do moved[#moved + 1] = { cell[1] + dc, cell[2] + dr } end
                if Fits(moved, owner, id, centreOk) then return moved end
            end
        end
    end
    return nil
end

function Layout:Release(id)
    for index = #list, 1, -1 do
        if list[index].id == id then
            for _, cell in ipairs(list[index].cells) do reserved[Key(cell[1], cell[2])] = nil end
            table.remove(list, index)
        end
    end
end

-- Reserves the cells of one component. spec:
--   owner     the module's name
--   id        the component's name, unique
--   cells     a list of cells ({ c, r }), a block from Layout.Rect, or text such as "3,-3:5,-4"
--   tier1     true for a component you need at all times
--   centre    true only for the notification area, which may sit in the centre cells
--   note      a short text for /ggg layout list, such as what the component holds
--   coverage  how much of each of its cells the component covers, 0 to 1 (default 1), for the 25 percent check
-- Returns the reservation { owner, id, cells, slid, tier1, coverage }, or nil and a reason. A saved override from
-- /ggg layout set replaces the cells asked for.
function Layout:Reserve(spec)
    if type(spec) ~= "table" or not spec.owner or not spec.id then return nil, "needs an owner and an id" end
    local cells, why = spec.cells, nil
    local override = self.db and self.db.overrides and self.db.overrides[spec.id]
    if override then
        cells, why = Layout.Parse(override)
        if not cells then
            print(ns.PREFIX .. ("layout: the saved cells for %s are no good (%s), using the module's own."):format(spec.id, why))
            cells = spec.cells
        end
    end
    if type(cells) == "string" then cells, why = Layout.Parse(cells) end
    if type(cells) ~= "table" or #cells == 0 then return nil, why or "no cells" end
    if not Contiguous(cells) then return nil, "the cells are not one piece" end

    self:Release(spec.id)
    local use, slid = cells, false
    if not Fits(cells, spec.owner, spec.id, spec.centre) then
        use = Slide(cells, spec.owner, spec.id, spec.centre)
        slid = true
        if not use then
            print(ns.PREFIX .. ("layout: no room for %s (%s)."):format(spec.id, spec.owner))
            return nil, "no room"
        end
    end
    local reservation = {
        owner = spec.owner, id = spec.id, cells = use, slid = slid, asked = cells,
        tier1 = spec.tier1 and true or false, centre = spec.centre and true or false, note = spec.note,
        coverage = math.min(1, math.max(0, tonumber(spec.coverage) or 1)),
    }
    for _, cell in ipairs(use) do reserved[Key(cell[1], cell[2])] = reservation end
    list[#list + 1] = reservation
    if slid then
        print(ns.PREFIX .. ("layout: %s (%s) asked for %s, which is taken, so it moved to %s."):format(
            spec.id, spec.owner, Layout.Describe(cells), Layout.Describe(use)))
    end
    return reservation
end

function Layout:Get(id)
    for _, reservation in ipairs(list) do
        if reservation.id == id then return reservation end
    end
end

-- The screen box of a reserved component, as left, bottom, width, height. Nil when nothing is reserved under that id.
function Layout:BoxOf(id)
    local reservation = self:Get(id)
    if not reservation then return nil end
    return self:Box(reservation.cells)
end

---------------------------------------------------------------------
-- Exceptions, alert users, drawer tabs and parts inside other components. These are records for /ggg layout list and
-- the survey. They hold no cells.
---------------------------------------------------------------------
Layout.exempt, Layout.alertUsers, Layout.tabs, Layout.inside = {}, {}, {}, {}

local function Record(where, owner, id, extra)
    for _, entry in ipairs(where) do
        if entry.id == id then entry.owner, entry.extra = owner, extra; return end
    end
    where[#where + 1] = { owner = owner, id = id, extra = extra }
end

-- A component that opens on demand, or follows a unit, and so keeps out of the cell rules.
function Layout:Exempt(owner, id, why) Record(self.exempt, owner, id, why) end
-- A component that shows its alerts in the notification area.
function Layout:AlertUser(owner, id) Record(self.alertUsers, owner, id, nil) end
-- A drawer tab and the quadrant whose drawer it belongs in ("top left", "bottom left", "top right", "bottom right").
function Layout:Tab(owner, id, quadrant) Record(self.tabs, owner, id, quadrant) end
-- A part that is drawn inside a component of another reservation, such as the Hunter widgets in the player component.
function Layout:Inside(owner, id, parent) Record(self.inside, owner, id, parent) end

---------------------------------------------------------------------
-- The rules, for reservations
---------------------------------------------------------------------
-- Messages about what breaks the rules among the reservations. The cells in the centre can't be reserved at all, and the
-- drawer columns can't be reserved by anyone but Drawers, so what is left is the 25 percent limit and tier 1 components
-- outside the ring.
function Layout:CheckReservations()
    local problems = {}
    for _, reservation in ipairs(list) do
        local ring, outside = 0, 0
        for _, cell in ipairs(reservation.cells) do
            local zone = Layout.Zone(cell[1], cell[2])
            if zone == "tier1" then
                ring = ring + 1
                if reservation.coverage > 0.25 then
                    problems[#problems + 1] = ("%s covers %d%% of ring cell %s, more than 25%%."):format(
                        reservation.id, math.floor(reservation.coverage * 100 + 0.5), Layout.CellName(cell))
                end
            elseif reservation.tier1 and zone ~= "drawer" then
                outside = outside + 1
            end
        end
        if reservation.tier1 and outside > 0 then
            problems[#problems + 1] = ("%s is tier 1 and holds %d cell(s) outside the ring."):format(reservation.id, outside)
        end
    end
    return problems
end

---------------------------------------------------------------------
-- Module functions
---------------------------------------------------------------------
function Layout:Init(settings)
    settings.overrides = settings.overrides or {}
    self.db = settings
    return true
end

function Layout:Enable()
    if self.active then return end
    self.active = true
    -- The notification area: two cells in the centre, where alerts stack downward (D-074).
    self:Reserve({ owner = "Alerts", id = "alerts", cells = "-1,2 1,2", centre = true,
        note = "alerts stack downward, an alert pushed down lasts 30 seconds at most" })
    self:Exempt("Config", "config-window", "opens on demand")
end

ns:RegisterCommand("layout", function(rest)
    if not (Layout.db and Layout.active) then
        print(ns.PREFIX .. "Layout is not running.")
        return
    end
    local word, a, b = (rest or ""):match("^%s*(%S*)%s*(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "grid" then
        if Layout.Overlay then Layout.Overlay:Toggle() end
    elseif word == "list" then
        print(ns.PREFIX .. ("layout: %d reservations."):format(#list))
        for _, reservation in ipairs(list) do
            print(("  %s (%s): %s%s%s"):format(reservation.id, reservation.owner, Layout.Describe(reservation.cells),
                reservation.slid and "  |cffffaa33(moved)|r" or "", reservation.note and ("  - " .. reservation.note) or ""))
        end
        local function Records(title, where, format)
            if #where == 0 then return end
            print(("  %s:"):format(title))
            for _, entry in ipairs(where) do print("    " .. format(entry)) end
        end
        Records("drawer tabs", Layout.tabs, function(e) return ("%s (%s): %s drawer"):format(e.id, e.owner, e.extra) end)
        Records("alerts shown in the notification area", Layout.alertUsers, function(e) return ("%s (%s)"):format(e.id, e.owner) end)
        Records("drawn inside another component", Layout.inside, function(e) return ("%s (%s) in %s"):format(e.id, e.owner, e.extra) end)
        Records("exempt from the cell rules", Layout.exempt, function(e) return ("%s (%s): %s"):format(e.id, e.owner, e.extra or "") end)
    elseif word == "survey" or word == "check" then
        if Layout.Survey then Layout.Survey:Run() end
    elseif word == "set" and a ~= "" then
        if b:lower() == "clear" then
            Layout.db.overrides[a] = nil
            print(ns.PREFIX .. ("layout: the saved cells for %s are cleared. They apply after /reload."):format(a))
        elseif b ~= "" then
            local cells, why = Layout.Parse(b)
            if not cells then
                print(ns.PREFIX .. "layout: " .. tostring(why))
            elseif not Contiguous(cells) then
                print(ns.PREFIX .. "layout: the cells must be one piece, touching along their sides.")
            else
                Layout.db.overrides[a] = b
                print(ns.PREFIX .. ("layout: %s will use %s. It applies after /reload."):format(a, Layout.Describe(cells)))
            end
        else
            print(ns.PREFIX .. "layout: /ggg layout set <id> <cells>, or /ggg layout set <id> clear")
        end
    else
        print(ns.PREFIX .. "layout commands:")
        print("  /ggg layout grid   show or hide the grid over the screen")
        print("  /ggg layout list   what is reserved")
        print("  /ggg layout survey   where the components are now, and what breaks the rules")
        print("  /ggg layout set <id> <cells>   such as 3,-3:5,-4 or 1,1 2,1 (applies after /reload)")
        print("  /ggg layout set <id> clear")
    end
end, "the 10 by 10 screen grid and the cells modules reserve (/ggg layout help)")
