local addonName, ns = ...
local Meters = ns.Meters

-- The damage meter data, read from C_DamageMeter. In combat the game returns "secret" values: the numbers and, for some
-- sources, the names. A secret value can be given to a bar or to text but not compared, added or divided, so nothing here
-- does arithmetic or comparison on the amounts. Everything that touches them is wrapped in pcall.

local Damage = {}
Meters.Damage = Damage

-- key, name shown, the game's enum name. Dps and Hps put the per second value first, like the game's own meter.
local TYPES = {
    { "DamageDone", "Damage done" },
    { "Dps", "Damage per second", perSecond = true },
    { "HealingDone", "Healing done" },
    { "Hps", "Healing per second", perSecond = true },
    { "Absorbs", "Absorbs" },
    { "Interrupts", "Interrupts" },
    { "Dispels", "Dispels" },
    { "DamageTaken", "Damage taken" },
    { "AvoidableDamageTaken", "Avoidable damage taken" },
    { "Deaths", "Deaths" },
    { "EnemyDamageTaken", "Enemy damage taken" },
}
Damage.TYPES = TYPES

local function Readable(value)
    if issecretvalue and issecretvalue(value) then return false end
    return value ~= nil
end

local function Enum(group, key, fallback)
    local table_ = _G.Enum and _G.Enum[group]
    return table_ and table_[key] or fallback
end

function Damage:TypeIndex()
    local key = Meters.db and Meters.db.damageType or "DamageDone"
    for index, info in ipairs(TYPES) do
        if info[1] == key then return index end
    end
    return 1
end

function Damage:TypeName()
    return TYPES[self:TypeIndex()][2]
end

function Damage:SetType(key)
    Meters.db.damageType = key
    Meters:MarkDamage()
end

function Damage:SessionName()
    return Meters.db.session == "overall" and "Overall" or "Current"
end

function Damage:SessionType()
    if Meters.db.session == "overall" then return Enum("DamageMeterSessionType", "Overall", 0) end
    return Enum("DamageMeterSessionType", "Current", 1)
end

-- Is the game's meter on, and can the player use it? Returns true, or false and a sentence that says why not.
function Damage:Available()
    if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then
        return false, "This client has no damage meter data."
    end
    if C_DamageMeter.IsDamageMeterAvailable then
        local ok, available, reason = pcall(C_DamageMeter.IsDamageMeterAvailable)
        if ok and available == false then
            return false, "The game says the damage meter is not available" .. ((Readable(reason) and reason ~= "") and (": " .. tostring(reason)) or ".")
        end
    end
    if C_CVar and C_CVar.GetCVarBool and C_CVar.GetCVarBool("damageMeterEnabled") ~= true then
        return false, "The game's damage meter is switched off. Turn it on in the game's options (Gameplay Enhancements), this tab shows its data and the game's own frame stays hidden."
    end
    return true
end

local function Abbreviate(value)
    if AbbreviateLargeNumbers then return AbbreviateLargeNumbers(value) end
    if AbbreviateNumbers then return AbbreviateNumbers(value) end
    return tostring(value)
end

-- "12.3K (456)" for a plain amount, with the per second value in brackets, or the other way round for DPS and HPS.
local function ValueText(source, perSecondFirst)
    local first, second = source.totalAmount, source.amountPerSecond
    if perSecondFirst then first, second = second, first end
    local ok, text = pcall(function() return ("%s (%s)"):format(Abbreviate(first), Abbreviate(second)) end)
    if ok then return text end
    ok, text = pcall(Abbreviate, first)
    if ok then return text end
    return ""
end

-- The rows to draw, at most `limit`: { name, class, icon, text, amount, isMe }, and the largest amount for the bars.
-- The local player is kept in view, in the last row, when the list is longer than the room.
function Damage:Read(limit)
    local available, why = self:Available()
    if not available then return nil, nil, why end
    local info = TYPES[self:TypeIndex()]
    local typeValue = Enum("DamageMeterType", info[1], nil)
    if typeValue == nil then return nil, nil, "This client does not know the " .. info[2] .. " meter type." end
    local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, self:SessionType(), typeValue)
    if not ok or type(session) ~= "table" then return nil, nil, "The game gave no data for this view yet." end
    local sources = session.combatSources
    if type(sources) ~= "table" or #sources == 0 then return {}, session.maxAmount, nil end

    local rows, mine = {}, nil
    for index, source in ipairs(sources) do
        local row = {
            name = source.name, class = source.classFilename, icon = source.specIconID,
            text = ValueText(source, info.perSecond), amount = source.totalAmount, isMe = source.isLocalPlayer == true,
            rank = index,
        }
        if index <= limit then rows[#rows + 1] = row end
        if row.isMe then mine = row end
    end
    if mine and mine.rank > limit and #rows > 0 then rows[#rows] = mine end
    return rows, session.maxAmount, nil
end

function Damage:Describe()
    local available, why = self:Available()
    if not available then return why end
    local rows, max, problem = self:Read(100)
    if not rows then return problem end
    local secret = (#rows > 0 and not Readable(rows[1].amount)) and "the amounts are secret right now (in combat)" or "the amounts are readable"
    return ("%s, %s session: %d sources, %s."):format(self:TypeName(), self:SessionName():lower(), #rows, secret)
end
