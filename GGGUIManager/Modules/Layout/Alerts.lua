local addonName, ns = ...
local Layout = ns.Layout

-- The alert stack: where the alert-type frames show (D-074, D-078). Tracking bars, friend or foe notices, the aggro
-- warning and the dead zone warning all show in the notification area, the two cells -1,2 and 1,2, and grow downward
-- from it into the centre. Alerts are temporary, which the centre allows.
--
-- Two columns, one in each cell, filled in turn: the first alert takes the left column, the second the right, the third
-- the left again and pushes the first one down, and so on, with no limit on rows. An alert that has been pushed down
-- lasts at most DECAY seconds more. An alert that was never pushed stays until its owner removes it.
--
-- An owner adds a frame with Alerts:Add and takes it away with Alerts:Remove. The stack places the frame (the top left
-- of the frame goes to the top left of its slot) and the owner shows and hides it. A frame with protected parts, such as
-- the tracking bars with their secure click buttons, is added with secure = true and a `place` function that puts the
-- protected parts. Protected frames can't be moved in combat, so in combat nothing is pushed down in a column that holds
-- one. A new alert goes below it instead, and the stack settles when combat ends.
--
--   Alerts:Add{ owner, id, frame, height, secure, place = function(x, y) end, onRemove = function(reason) end }
--   Alerts:Remove(entry)
--   Alerts:Width()   the width a frame in the stack has

local Alerts = {}
Layout.Alerts = Alerts
ns.Alerts = Alerts

local DECAY = 30 -- seconds an alert lasts once something pushed it down
local PAD = 4    -- space at the side of a column
local GAP = 4    -- space between two alerts in a column

local columns = { {}, {} } -- the entries of each column, the top one first
local nextColumn = 1

-- The left edge of the area, how far its top is from the top of the screen, and the width of one column (UIParent units).
local function Geometry()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local left, bottom, w, h
    if Layout.active then left, bottom, w, h = Layout:BoxOf("alerts") end
    if left then return left, height - (bottom + h), w / 2 end
    local cell = width / Layout.COLS
    return width / 2 - cell, height * 0.3, cell -- the cells -1,2 and 1,2 worked out here when there is no reservation
end

function Alerts:Width()
    local _, _, column = Geometry()
    return math.floor(column - 2 * PAD)
end

function Alerts:Relayout()
    local left, top, column = Geometry()
    local combat = InCombatLockdown()
    for index = 1, 2 do
        local x = left + (index - 1) * column + PAD
        local y = top
        for _, entry in ipairs(columns[index]) do
            if entry.secure and combat then
                self.waiting = true -- placed when combat ends
            else
                entry.frame:ClearAllPoints()
                entry.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
                if entry.place then pcall(entry.place, x, y) end
            end
            y = y + entry.height + GAP
        end
    end
end

function Alerts:Add(spec)
    if type(spec) ~= "table" or not spec.frame then return nil end
    local entry = {
        owner = spec.owner, id = spec.id, frame = spec.frame, height = spec.height or 40, secure = spec.secure and true or false,
        place = spec.place, onRemove = spec.onRemove,
    }
    local index = nextColumn
    nextColumn = index == 1 and 2 or 1
    local list = columns[index]
    local blocked = false
    if InCombatLockdown() then
        blocked = entry.secure
        for _, other in ipairs(list) do
            if other.secure then blocked = true end
        end
    end
    if blocked then
        list[#list + 1] = entry
    else
        local now = GetTime()
        for _, other in ipairs(list) do other.pushedAt = other.pushedAt or now end
        table.insert(list, 1, entry)
    end
    self:Relayout()
    return entry
end

function Alerts:Remove(entry)
    if not entry then return end
    for index = 1, 2 do
        local list = columns[index]
        for position = #list, 1, -1 do
            if list[position] == entry then
                table.remove(list, position)
                self:Relayout()
                return
            end
        end
    end
end

-- Alerts that were pushed down go after DECAY seconds. The owner is told so it can hide the frame.
local driver = CreateFrame("Frame")
local elapsed = 0
driver:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.5 then return end
    elapsed = 0
    local now = GetTime()
    local removed = {}
    for index = 1, 2 do
        local list = columns[index]
        for position = #list, 1, -1 do
            local entry = list[position]
            if entry.pushedAt and now - entry.pushedAt >= DECAY then
                table.remove(list, position)
                removed[#removed + 1] = entry
            end
        end
    end
    if #removed > 0 then
        for _, entry in ipairs(removed) do
            if entry.onRemove then pcall(entry.onRemove, "decayed", entry) end
        end
        Alerts:Relayout()
    end
end)

driver:RegisterEvent("PLAYER_REGEN_ENABLED")
driver:SetScript("OnEvent", function()
    if Alerts.waiting then
        Alerts.waiting = false
        Alerts:Relayout()
    end
end)
