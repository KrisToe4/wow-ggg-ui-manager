local addonName, ns = ...
local Meters = ns.Meters

-- The threat list for your target and the aggro warning. It reads UnitDetailedThreatSituation for you and each group
-- member, the same call the ForeverThreat addon uses. The game may hand some of the numbers back as secret values. Those
-- rows are kept but show no number, and a secret value is never compared.

local Threat = {}
Meters.Threat = Threat

Threat.entries = {}
Threat.targetName = nil
Threat.restricted = false
Threat.holder = nil -- who held aggro the last time we looked: "me", another name, or nil

local function Readable(value)
    if issecretvalue and issecretvalue(value) then return false end
    return value ~= nil
end

-- A call whose answer is only used when it is not secret.
local function Safe(func, ...)
    local ok, a, b, c, d, e = pcall(func, ...)
    if not ok then return nil end
    return a, b, c, d, e
end

local function GroupUnits()
    local units = { "player" }
    if IsInRaid and IsInRaid() then
        for index = 1, math.min(GetNumGroupMembers() or 0, 40) do units[#units + 1] = "raid" .. index end
    elseif IsInGroup and IsInGroup() then
        for index = 1, 4 do units[#units + 1] = "party" .. index end
    end
    return units
end

local function Entry(unit, source)
    if not unit then return nil end
    local exists = Safe(UnitExists, unit)
    if not (Readable(exists) and exists) then return nil end
    if unit ~= "player" then
        local same = Safe(UnitIsUnit, unit, "player")
        if Readable(same) and same == true then return nil end -- the raid list holds you as well
    end
    local name = Safe(UnitName, unit)
    local _, class = Safe(UnitClass, unit)
    local entry = { unit = unit, name = Readable(name) and name or "?", class = Readable(class) and class or nil }
    local ok, isTanking, status, scaled, rawPct, rawThreat = pcall(UnitDetailedThreatSituation, unit, source)
    if ok then
        if Readable(isTanking) then entry.isTanking = isTanking and true or false elseif isTanking ~= nil then entry.restricted = true end
        if Readable(status) then entry.status = status elseif status ~= nil then entry.restricted = true end
        if Readable(scaled) then entry.scaled = scaled elseif scaled ~= nil then entry.restricted = true end
        if Readable(rawThreat) then entry.rawThreat = rawThreat end
    end
    if entry.status == nil and not entry.restricted then
        local fallback = Safe(UnitThreatSituation, unit, source)
        if Readable(fallback) then entry.status = fallback end
    end
    if entry.isTanking == nil and entry.status ~= nil then entry.isTanking = entry.status >= 3 end
    return entry
end

local function Before(a, b)
    if (a.isTanking == true) ~= (b.isTanking == true) then return a.isTanking == true end
    local sa, sb = a.scaled or -1, b.scaled or -1
    if sa ~= sb then return sa > sb end
    return a.name < b.name
end

function Threat:ResetHolder()
    self.holder = nil
end

function Threat:Update()
    local source
    local exists = Safe(UnitExists, "target")
    local hostile = Safe(UnitCanAttack, "player", "target")
    if Readable(exists) and exists and Readable(hostile) and hostile then source = "target" end

    local entries, restricted = {}, false
    self.targetName = nil
    if source then
        local name = Safe(UnitName, "target")
        self.targetName = Readable(name) and name or nil
        for _, unit in ipairs(GroupUnits()) do
            local entry = Entry(unit, source)
            if entry then
                entries[#entries + 1] = entry
                if entry.restricted then restricted = true end
            end
        end
        table.sort(entries, Before)
    end
    self.entries, self.restricted = entries, restricted

    -- Aggro warning: another member held aggro on this target, and now you do. The first pull is silent.
    local holder
    for _, entry in ipairs(entries) do
        if entry.isTanking then
            holder = entry.unit == "player" and "me" or entry.name
            break
        end
    end
    if holder and holder ~= self.holder then
        if holder == "me" and self.holder and self.holder ~= "me" and Meters.db.warn ~= false then
            Meters:Alert("AGGRO!")
        end
        self.holder = holder
    end
end

function Threat:Describe()
    self:Update()
    if #self.entries == 0 then return "no hostile target, so nothing to read." end
    local parts = {}
    for _, entry in ipairs(self.entries) do
        parts[#parts + 1] = ("%s %s"):format(entry.name, entry.scaled and (math.floor(entry.scaled) .. "%") or (entry.restricted and "secret" or "no value"))
    end
    return ("target %s: %s."):format(tostring(self.targetName or "?"), table.concat(parts, ", "))
end
