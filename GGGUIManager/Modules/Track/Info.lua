local addonName, ns = ...
local Track = ns.Track

-- The monster viewing panel: the bottom third of the tracking tab. Click a name in the list and the panel shows it. The
-- monster itself is in a 3D view on the left that you can turn by dragging, and the details are on the right. The details
-- come from three places: the entry in your list (where it came from and when you last saw it), Questie's database when
-- Questie is installed (level, kind, where it lives, which quests it gives and takes), and the unit itself when it is
-- your target right now (its real level, type and health).

local Info = {}
Track.Info = Info

local MODEL_WIDTH = 130

local RANKS = { [0] = "", "Elite", "Rare Elite", "Boss", "Rare" }

local panel, nameText, subText, bodyText, model, modelNote, scroll, emptyText
local current

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Ago(timestamp)
    if not timestamp then return nil end
    local seconds = math.max(0, time() - timestamp)
    if seconds < 60 then return "just now" end
    if seconds < 3600 then return ("%d minutes ago"):format(math.floor(seconds / 60)) end
    if seconds < 86400 then return ("%d hours ago"):format(math.floor(seconds / 3600)) end
    return ("%d days ago"):format(math.floor(seconds / 86400))
end

---------------------------------------------------------------------
-- Gathering the details
---------------------------------------------------------------------
local function QuestieNpc()
    local lib = _G.LibQuestieDB
    return lib and lib.Npc or nil
end

local function QuestieQuestName(questId)
    local lib = _G.LibQuestieDB
    local quest = lib and lib.Quest
    if not (quest and quest.Get) then return nil end
    local ok, name = pcall(quest.Get, questId, "name")
    return ok and Readable(name) and name or nil
end

local function Get(npc, id, key)
    local ok, value = pcall(npc.Get, id, key)
    if ok and Readable(value) then return value end
end

-- Questie's record for a name: the ID it picked (the first with that name), how many share the name, and its fields.
local function FromQuestie(name)
    local npc = QuestieNpc()
    if not (npc and npc.IdsByName) then return nil end
    local ok, ids = pcall(npc.IdsByName, name)
    if not ok or type(ids) ~= "table" or not ids[1] then return nil end
    local id = ids[1]
    local data = { id = id, same = #ids }
    data.subName = Get(npc, id, "subName")
    data.minLevel, data.maxLevel = Get(npc, id, "minLevel"), Get(npc, id, "maxLevel")
    data.rank = Get(npc, id, "rank")
    data.zoneID = Get(npc, id, "zoneID")
    data.friendly = Get(npc, id, "friendlyToFaction")
    data.spawns = Get(npc, id, "spawns")
    data.starts, data.ends = Get(npc, id, "questStarts"), Get(npc, id, "questEnds")
    return data
end

-- The unit, when it is your target now and has this name.
local function TargetMatching(name)
    local okExists, exists = pcall(UnitExists, "target")
    if not (okExists and Readable(exists) and exists) then return nil end
    local okName, targetName = pcall(UnitName, "target")
    if not (okName and Readable(targetName) and type(targetName) == "string" and targetName:lower() == name:lower()) then
        return nil
    end
    return "target"
end

local function ZoneName(zoneId)
    local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(zoneId)
    return Readable(name) and name or ("zone " .. tostring(zoneId))
end

local function ZoneLines(data)
    local lines = {}
    local zones = {}
    for zoneId, points in pairs(data.spawns or {}) do
        if type(points) == "table" then zones[#zones + 1] = { id = zoneId, count = #points, first = points[1] } end
    end
    table.sort(zones, function(a, b) return a.count > b.count end)
    for index = 1, math.min(#zones, 5) do
        local zone = zones[index]
        local where = ""
        if zone.first and zone.first[1] and zone.first[2] then
            where = ("  |cff999999e.g. %d, %d|r"):format(zone.first[1], zone.first[2])
        end
        lines[#lines + 1] = ("  %s  |cff999999%d spawn%s|r%s"):format(ZoneName(zone.id), zone.count, zone.count == 1 and "" or "s", where)
    end
    if #zones > 5 then lines[#lines + 1] = ("  |cff999999and %d more zones|r"):format(#zones - 5) end
    return lines
end

local function QuestLines(label, ids)
    if type(ids) ~= "table" or #ids == 0 then return nil end
    local lines = { ("%s %d quest%s:"):format(label, #ids, #ids == 1 and "" or "s") }
    for index = 1, math.min(#ids, 4) do
        lines[#lines + 1] = "  " .. (QuestieQuestName(ids[index]) or ("Quest " .. ids[index]))
    end
    if #ids > 4 then lines[#lines + 1] = ("  |cff999999and %d more|r"):format(#ids - 4) end
    return table.concat(lines, "\n")
end

local function LevelText(minLevel, maxLevel)
    if not minLevel or minLevel == 0 then return nil end
    if not maxLevel or maxLevel == minLevel then return "Level " .. minLevel end
    return ("Level %d-%d"):format(minLevel, maxLevel)
end

---------------------------------------------------------------------
-- The beast data (Beastmaster, read into the Pets module)
---------------------------------------------------------------------
-- Rare beasts of the zone come from the Pets module's Beastmaster data (ns.PetData), not from Questie. Each pet is a row
-- "id|rarity|name|level|skin|where|speed|diet|abilities" under its family. The rows are indexed by lower case name the
-- first time they are needed.
local beastIndex

local function Split(row)
    local fields, from = {}, 1
    while true do
        local at = row:find("|", from, true)
        if not at then
            fields[#fields + 1] = row:sub(from)
            break
        end
        fields[#fields + 1] = row:sub(from, at - 1)
        from = at + 1
    end
    return fields
end

local function BeastIndex()
    if beastIndex then return beastIndex end
    beastIndex = {}
    local data = ns.PetData
    for _, family in ipairs(data and data.families or {}) do
        for _, row in ipairs(family.pets or {}) do
            local f = Split(row)
            local beast = {
                id = tonumber(f[1]), rarity = f[2], name = f[3], level = f[4], skin = f[5], where = f[6],
                speed = f[7], diet = f[8], abilities = f[9], family = family,
            }
            local key = (beast.name or ""):lower()
            beastIndex[key] = beastIndex[key] or {}
            table.insert(beastIndex[key], beast)
        end
    end
    return beastIndex
end

-- The beast for a tracked name. When several share the name, the one found in the entry's zone wins, then the rare one.
local function FromBeastmaster(entry)
    local list = BeastIndex()[entry.name:lower()]
    if not list then return nil end
    local best, bestScore = nil, -1
    for _, beast in ipairs(list) do
        local score = 0
        if entry.zone and beast.where and beast.where:find(entry.zone, 1, true) then score = score + 2 end
        if beast.rarity == "R" then score = score + 1 end
        if score > bestScore then best, bestScore = beast, score end
    end
    return best
end

local RARITY = { N = "Normal", R = "Rare", E = "Elite" }

---------------------------------------------------------------------
-- Showing it
---------------------------------------------------------------------
local function ShowModel(unit, questie)
    model:ClearModel()
    modelNote:SetText("")
    if unit then
        local ok = pcall(model.SetUnit, model, unit)
        if ok then return end
    end
    if questie and questie.id then
        local ok = pcall(model.SetCreature, model, questie.id)
        if ok then
            if questie.same > 1 then modelNote:SetText(("%d creatures share this name, showing the first"):format(questie.same)) end
            return
        end
    end
    modelNote:SetText(_G.LibQuestieDB and "No model found for this name." or "Target it, or install Questie, to see a model.")
end

local function Fill(entry)
    -- A rare beast of the zone is described from the Beastmaster data. Everything else, and any beast that data lacks, from Questie.
    local beast = (entry.source == "zone" or entry.source == "petskill") and FromBeastmaster(entry) or nil
    local questie = (not beast) and FromQuestie(entry.name) or nil
    local unit = TargetMatching(entry.name)
    local parts = {}

    -- Title block
    nameText:SetText(entry.name)
    local sub = {}
    if unit then
        local level = UnitLevel(unit)
        if Readable(level) and level then sub[#sub + 1] = level > 0 and ("Level " .. level) or "Level ??" end
        local classification = UnitClassification and UnitClassification(unit)
        if Readable(classification) and classification and classification ~= "normal" then
            sub[#sub + 1] = classification:gsub("^%l", string.upper):gsub("elite", " elite")
        end
        local kind = UnitCreatureType and UnitCreatureType(unit)
        if Readable(kind) and kind then sub[#sub + 1] = kind end
        local family = UnitCreatureFamily and UnitCreatureFamily(unit)
        if Readable(family) and family then sub[#sub + 1] = family end
    elseif beast then
        sub[#sub + 1] = "Level " .. tostring(beast.level)
        sub[#sub + 1] = (RARITY[beast.rarity] or "")
        sub[#sub + 1] = beast.family.name
    elseif questie then
        local level = LevelText(questie.minLevel, questie.maxLevel)
        if level then sub[#sub + 1] = level end
        local rank = questie.rank and RANKS[questie.rank]
        if rank and rank ~= "" then sub[#sub + 1] = rank end
    end
    subText:SetText(table.concat(sub, "  "))

    -- Where it comes from in your list
    parts[#parts + 1] = "|cffffd100Your list|r"
    if entry.source == "quest" then
        parts[#parts + 1] = "  For the quest " .. tostring(entry.questTitle or "?")
    elseif entry.source == "zone" then
        parts[#parts + 1] = "  A rare beast of " .. tostring(entry.zone or "this zone")
    elseif entry.source == "petskill" then
        parts[#parts + 1] = "  Knows pet skills you lack: " .. tostring(entry.skills or "?")
    else
        parts[#parts + 1] = "  Added by you"
    end
    local when = Ago(entry.lastSeen)
    if when then
        parts[#parts + 1] = ("  Last seen %s%s"):format(when, entry.lastZone and (" in " .. entry.lastZone) or "")
        parts[#parts + 1] = ("  Found %d time%s"):format(entry.seen or 0, (entry.seen or 0) == 1 and "" or "s")
    else
        parts[#parts + 1] = "  Not seen yet"
    end
    if entry.added then parts[#parts + 1] = "  Added " .. date("%Y-%m-%d", entry.added) end

    if unit then
        parts[#parts + 1] = ""
        parts[#parts + 1] = "|cffffd100Your target right now|r"
        local health, maxHealth = UnitHealth(unit), UnitHealthMax(unit)
        if Readable(health) and Readable(maxHealth) and maxHealth and maxHealth > 0 then
            parts[#parts + 1] = ("  Health %d of %d"):format(health, maxHealth)
        end
        local reaction = UnitReaction and UnitReaction("player", unit)
        if Readable(reaction) and reaction then
            parts[#parts + 1] = "  " .. (reaction >= 5 and "Friendly" or reaction == 4 and "Neutral" or "Hostile")
        end
    end

    if beast then
        parts[#parts + 1] = ""
        parts[#parts + 1] = "|cffffd100From Beastmaster|r"
        local family = beast.family
        parts[#parts + 1] = ("  Family: %s%s"):format(family.name, family.role and (" (" .. family.role .. ")") or "")
        if beast.skin and beast.skin ~= "" then parts[#parts + 1] = "  Skin: " .. beast.skin end
        if beast.where and beast.where ~= "" then parts[#parts + 1] = "  Found in: " .. beast.where end
        if beast.speed and beast.speed ~= "" and beast.speed ~= "Unknown" then parts[#parts + 1] = "  Attack speed: " .. beast.speed end
        if family.diet and family.diet ~= "" then parts[#parts + 1] = "  Eats: " .. family.diet end
        if family.ability and family.ability ~= "" then parts[#parts + 1] = "  Family ability: " .. family.ability end
        if beast.abilities and beast.abilities ~= "" then
            parts[#parts + 1] = "  Knows: " .. beast.abilities:gsub(";", ", ")
        end
        if family.modifier then parts[#parts + 1] = "  Damage modifier: " .. family.modifier end
        if beast.id then parts[#parts + 1] = "  NPC id: " .. beast.id end
        local source = ns.PetData and ns.PetData.source
        parts[#parts + 1] = "|cff999999" .. (source and source.url or "beastmaster.io") .. "|r"
    elseif questie then
        parts[#parts + 1] = ""
        parts[#parts + 1] = "|cffffd100From Questie|r"
        if questie.subName and questie.subName ~= "" then parts[#parts + 1] = "  <" .. questie.subName .. ">" end
        if questie.zoneID then parts[#parts + 1] = "  Lives mostly in " .. ZoneName(questie.zoneID) end
        local zones = ZoneLines(questie)
        if #zones > 0 then
            parts[#parts + 1] = "  Found in:"
            for _, line in ipairs(zones) do parts[#parts + 1] = line end
        end
        if questie.friendly then
            parts[#parts + 1] = "  Friendly to " .. (questie.friendly == "AH" and "both factions" or questie.friendly == "A" and "the Alliance" or "the Horde")
        end
        local starts, ends = QuestLines("Gives", questie.starts), QuestLines("Takes in", questie.ends)
        if starts then parts[#parts + 1] = "  " .. starts:gsub("\n", "\n  ") end
        if ends then parts[#parts + 1] = "  " .. ends:gsub("\n", "\n  ") end
    elseif not _G.LibQuestieDB then
        parts[#parts + 1] = ""
        parts[#parts + 1] = "|cff999999Questie is not loaded, so there are no more details.|r"
    else
        parts[#parts + 1] = ""
        parts[#parts + 1] = "|cff999999Questie has no creature with this exact name.|r"
    end
    bodyText:SetText(table.concat(parts, "\n"))
    ShowModel(unit, beast and { id = beast.id, same = 1 } or questie)
end


---------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------
-- Makes the panel as a child of the tracking window. The window places it and sets its height (a third of the window).
function Info:Attach(parent)
    if panel then return panel end
    panel = CreateFrame("Frame", nil, parent)
    local background = panel:CreateTexture(nil, "BACKGROUND")
    background:SetColorTexture(0, 0, 0, 0.45)
    background:SetAllPoints()
    local line = panel:CreateTexture(nil, "BORDER")
    line:SetColorTexture(0.45, 0.4, 0.25, 0.9)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(1)

    -- The 3D view on the left. Dragging inside it turns the model.
    model = CreateFrame("PlayerModel", nil, panel)
    model:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
    model:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 4)
    model:SetWidth(MODEL_WIDTH)
    model:EnableMouse(true)
    model:SetScript("OnMouseDown", function(self)
        self.dragFrom = GetCursorPosition()
        self.dragFacing = self:GetFacing() or 0
    end)
    model:SetScript("OnMouseUp", function(self) self.dragFrom = nil end)
    model:SetScript("OnUpdate", function(self)
        if self.dragFrom then
            local x = GetCursorPosition()
            self:SetFacing(self.dragFacing + (x - self.dragFrom) * 0.015)
        end
    end)
    modelNote = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    modelNote:SetPoint("BOTTOM", model, "BOTTOM", 0, 2)
    modelNote:SetWidth(MODEL_WIDTH - 8)

    -- The details on the right: the name and kind, then a block of text that scrolls with the mouse wheel.
    nameText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameText:SetPoint("TOPLEFT", model, "TOPRIGHT", 8, -2)
    nameText:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    subText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -2)
    subText:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)

    scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", subText, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    bodyText = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bodyText:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
    bodyText:SetJustifyH("LEFT")
    bodyText:SetJustifyV("TOP")
    bodyText:SetSpacing(2)
    scroll:SetScript("OnSizeChanged", function(self, width)
        child:SetWidth(math.max(1, width))
        bodyText:SetWidth(math.max(1, width))
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(maxScroll, math.max(0, self:GetVerticalScroll() - delta * 24)))
    end)
    Info.child = child

    emptyText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", panel, "CENTER", 0, 0)
    emptyText:SetText("Click a name above to see it here.")
    Info:Clear()
    return panel
end

-- The text's real height, so the scroll knows how far it can go.
local function Measure()
    if Info.child and bodyText then
        Info.child:SetHeight(math.max(1, bodyText:GetStringHeight()))
        scroll:SetVerticalScroll(0)
    end
end

local function SetEmpty(empty)
    if not panel then return end
    emptyText:SetShown(empty)
    model:SetShown(not empty)
    nameText:SetShown(not empty)
    subText:SetShown(not empty)
    scroll:SetShown(not empty)
    modelNote:SetShown(not empty)
end

function Info:Clear()
    current = nil
    SetEmpty(true)
end

-- Shows a tracked entry in the panel.
function Info:Show(entry)
    if not panel or type(entry) ~= "table" or not entry.name then return end
    current = entry
    SetEmpty(false)
    local ok, err = pcall(Fill, entry)
    if not ok then
        nameText:SetText(entry.name)
        subText:SetText("")
        bodyText:SetText("Could not read the details: " .. tostring(err))
    end
    Measure()
end

-- Brings the panel up to date when the target changes (the model switches to the real unit).
function Info:Update()
    if current and panel and panel:IsVisible() then
        pcall(Fill, current)
        Measure()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:SetScript("OnEvent", function() Info:Update() end)
