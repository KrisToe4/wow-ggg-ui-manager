local addonName, ns = ...
local Pets = ns.Pets

-- Pet skills: which pet abilities the hunter has learned, and which beasts of a zone could teach one that is missing.
-- The Zoning module's trackPetSkills action uses this.
--
-- A hunter learns a pet ability by taming a beast that knows it, so a beast is worth taming when it knows an ability (at
-- a rank) that the hunter does not. What the hunter knows is read from three places and kept, because no one of them is
-- always available:
--   * the abilities in the spell book, and the abilities of the pet that is out (the pet's own book),
--   * the list in the Beast Training window, read each time that window opens.
-- Everything read is saved (Pets.db.skills, the highest rank seen for each ability) and only ever goes up. Until one
-- of these has been read at least once, nothing is known, and the action says so and adds no beasts, rather than
-- treating every ability as new.
--
-- /ggg pets skills   what is known, where it was read, and which beasts the current zone would add.

local SKIP = { ["faster attack"] = true, ["slower attack"] = true, ["unknown"] = true } -- speed notes, not abilities
local ROMAN = { I = 1, V = 5, X = 10 }
local PER_SKILL = 2 -- beasts added for each missing ability

local scanQueued = false

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function RomanToNumber(text)
    local total, previous = 0, 0
    for index = #text, 1, -1 do
        local value = ROMAN[text:sub(index, index)]
        if not value then return nil end
        if value < previous then total = total - value else total = total + value end
        previous = value
    end
    return total > 0 and total or nil
end

-- "Cower III" becomes "cower", 3. A name with no rank is rank 1.
local function ParseSkill(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local name, roman = text:match("^(.-)%s+([IVX]+)$")
    if name and RomanToNumber(roman) then return name, RomanToNumber(roman) end
    return text, 1
end

---------------------------------------------------------------------
-- Reading what the hunter knows
---------------------------------------------------------------------
-- Raises the saved rank of an ability. Only abilities the pet data lists are kept, so another book's spells don't pile up.
local function Learn(name, rank)
    if not (Pets.db and Readable(name) and type(name) == "string") then return false end
    local key = name:lower()
    if not Pets.abilityNames or not Pets.abilityNames[key] then return false end
    rank = tonumber(rank) or 1
    Pets.db.skills = Pets.db.skills or {}
    if (Pets.db.skills[key] or 0) < rank then Pets.db.skills[key] = rank end
    return true
end

local function RankOf(subName)
    if not (Readable(subName) and type(subName) == "string") then return 1 end
    return tonumber(subName:match("(%d+)")) or 1
end

-- Every spell in one book, by slot, until the game has no more.
local function ReadBook(bank, source)
    local found = 0
    local getName = (C_SpellBook and C_SpellBook.GetSpellBookItemName) or _G.GetSpellBookItemName
    if not getName then return 0 end
    for slot = 1, 1500 do
        local ok, name, subName = pcall(getName, slot, bank)
        if not ok or not Readable(name) or name == nil or name == "" then break end
        if Learn(name, RankOf(subName)) then found = found + 1 end
    end
    if found > 0 then Pets.db.skillsFrom = Pets.db.skillsFrom or {} Pets.db.skillsFrom[source] = date("%Y-%m-%d") end
    return found
end

-- The Beast Training window: its list holds the abilities the hunter has learned, with the rank known.
local function ReadBeastTraining()
    local found = 0
    if type(_G.GetNumCrafts) ~= "function" or type(_G.GetCraftInfo) ~= "function" then return 0 end
    local okCount, count = pcall(_G.GetNumCrafts)
    if not okCount or type(count) ~= "number" then return 0 end
    for index = 1, count do
        local ok, name, subName = pcall(_G.GetCraftInfo, index)
        if ok and Learn(name, RankOf(subName)) then found = found + 1 end
    end
    if found > 0 then Pets.db.skillsFrom = Pets.db.skillsFrom or {} Pets.db.skillsFrom.beastTraining = date("%Y-%m-%d") end
    return found
end

function Pets:ScanSkills()
    if not self.db then return end
    pcall(function() self:AbilityNames() end)
    local playerBank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or "spell"
    local petBank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet) or "pet"
    pcall(ReadBook, playerBank, "spellbook")
    pcall(ReadBook, petBank, "pet")
    pcall(ReadBeastTraining)
end

local function QueueScan()
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(1, function()
        scanQueued = false
        Pets:ScanSkills()
    end)
end

---------------------------------------------------------------------
-- The ability names in the pet data
---------------------------------------------------------------------
-- A set of lower case names, built once from the data. Also tells which beasts know which abilities.
function Pets:AbilityNames()
    if self.abilityNames then return self.abilityNames end
    local names = {}
    for _, pet in ipairs(self:Query("", nil, nil)) do
        for part in (pet.abilities or ""):gmatch("[^,]+") do
            local name = ParseSkill(part)
            if name and not SKIP[name:lower()] then names[name:lower()] = name end
        end
    end
    self.abilityNames = names
    return names
end

---------------------------------------------------------------------
-- Which beasts would teach something new
---------------------------------------------------------------------
local function ZoneKey(text)
    text = (text or ""):gsub("%s*%b()%s*$", "")
    return (text:gsub("^%s+", ""):gsub("%s+$", "")):lower()
end

-- True when the data has read something about what the hunter knows.
function Pets:SkillsKnown()
    return self.db and self.db.skills and next(self.db.skills) ~= nil
end

-- The beasts of a zone that the hunter can tame (at or under their level) and that know an ability the hunter has not
-- learned, or has learned only at a lower rank. Returns a list of { name, level, skills = { "Claw II", ... } }, with up
-- to PER_SKILL beasts for each missing ability, or nil and the reason when the hunter's skills have never been read.
function Pets:SkillBeastsIn(zone, level)
    if not self:SkillsKnown() then
        return nil, "what your pets know has not been read yet. Open Beast Training once (or call your pet), then try again."
    end
    local known = self.db.skills
    local key = ZoneKey(zone)
    local candidates = {}
    for _, pet in ipairs(self:Query("", nil, level)) do
        local here = ZoneKey(pet.zone) == key
        if not here then
            local tail = (pet.zone or ""):match(",%s*(.+)$")
            here = tail and ZoneKey(tail) == key
        end
        if here then
            local missing = {}
            for part in (pet.abilities or ""):gmatch("[^,]+") do
                local name, rank = ParseSkill(part)
                if name and not SKIP[name:lower()] and (known[name:lower()] or 0) < rank then
                    missing[#missing + 1] = { key = name:lower() .. " " .. rank, text = name .. (rank > 1 and (" " .. part:match("([IVX]+)%s*$")) or "") }
                end
            end
            if #missing > 0 then candidates[#candidates + 1] = { pet = pet, missing = missing } end
        end
    end
    -- Beasts that teach the most come first, then the ones nearest the hunter's level, so the best ones are picked.
    table.sort(candidates, function(a, b)
        if #a.missing ~= #b.missing then return #a.missing > #b.missing end
        if a.pet.low ~= b.pet.low then return a.pet.low > b.pet.low end
        return a.pet.name < b.pet.name
    end)
    local taken, picks, chosen = {}, {}, {}
    for _, candidate in ipairs(candidates) do
        local useful = false
        for _, skill in ipairs(candidate.missing) do
            if (taken[skill.key] or 0) < PER_SKILL then useful = true end
        end
        local nameKey = candidate.pet.name:lower()
        if useful and not chosen[nameKey] then
            chosen[nameKey] = true
            local texts = {}
            for _, skill in ipairs(candidate.missing) do
                taken[skill.key] = (taken[skill.key] or 0) + 1
                texts[#texts + 1] = skill.text
            end
            picks[#picks + 1] = { name = candidate.pet.name, level = candidate.pet.level, family = candidate.pet.family.name,
                skills = texts }
        end
    end
    return picks
end

---------------------------------------------------------------------
-- Events and the report
---------------------------------------------------------------------
function Pets:StartSkillWatch()
    if self.skillWatch then return end
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "UNIT_PET", "PET_BAR_UPDATE", "CRAFT_SHOW",
        "CRAFT_UPDATE", "TRAINER_UPDATE" }) do
        pcall(events.RegisterEvent, events, event) -- an event this client lacks is skipped
    end
    events:SetScript("OnEvent", QueueScan)
    self.skillWatch = events
    QueueScan()
end

function Pets:SkillReport(zone, level)
    self:ScanSkills()
    print(ns.PREFIX .. "pet skills report")
    local from = {}
    for source, day in pairs(self.db.skillsFrom or {}) do from[#from + 1] = source .. " " .. day end
    table.sort(from)
    print("  read from: " .. (#from > 0 and table.concat(from, ", ") or "nowhere yet. Open Beast Training, or call your pet."))
    local names = {}
    for key, rank in pairs(self.db.skills or {}) do names[#names + 1] = ("%s %d"):format(self.abilityNames[key] or key, rank) end
    table.sort(names)
    print(("  known: %s"):format(#names > 0 and table.concat(names, ", ") or "nothing"))
    local picks, why = self:SkillBeastsIn(zone, level)
    if not picks then
        print("  " .. why)
        return
    end
    print(("  in %s at level %d: %d beasts"):format(tostring(zone), level, #picks))
    for _, pick in ipairs(picks) do
        print(("    %s (level %s, %s): %s"):format(pick.name, tostring(pick.level), pick.family, table.concat(pick.skills, ", ")))
    end
end
