local addonName, ns = ...
local Track = ns.Track

-- Tracking from quests: when a quest in your log needs you to kill a specific monster, that monster is added to the
-- list, and it comes off the list again when the objective is done or the quest is gone from your log.
--
-- A "specific" monster is one the quest wants once ("Foreman Marcrid slain: 0/1"). A quest that wants eight of a common
-- monster ("Defias Smuggler slain: 0/8") would make a bar appear for every one you walk past, so those are left out
-- unless you turn on /ggg track quests all on. A name you removed yourself stays off for that quest. A name you
-- typed yourself is never taken off by this.
--
-- It reads the quest log with C_QuestLog (the older quest log functions are the fallback) and runs after the log
-- changes. Every read is guarded, because the game can hide some values.

local Quests = {}
Track.Quests = Quests

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- The game's own "%s slain: %d/%d" text turned into a pattern that captures the monster's name.
local monsterPattern
local function MonsterPattern()
    if monsterPattern == nil then
        local text = QUEST_MONSTERS_KILLED
        if type(text) == "string" and text:find("%s", 1, true) then
            local escaped = text:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
            escaped = escaped:gsub("%%s", "(.+)"):gsub("%%d", "%%d+")
            monsterPattern = "^" .. escaped .. "$"
        else
            monsterPattern = false
        end
    end
    return monsterPattern
end

-- The monster's name from an objective's text, or nil when it is not a kill objective we can read.
local function MonsterName(text)
    if not (Readable(text) and type(text) == "string") then return nil end
    local pattern = MonsterPattern()
    local name = pattern and text:match(pattern)
    if not name then
        -- Another language or wording: the name is what comes before the count, without a trailing "slain".
        name = text:match("^(.-)%s*[:：]%s*%d+%s*/%s*%d+")
        if name then name = name:gsub("%s+[Ss]lain$", ""):gsub("%s+[Kk]illed$", "") end
    end
    if not name then return nil end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    return name
end

-- Every quest in the log as { id, title, objectives = { { text, kind, done, need } } }. Returns the list.
local function ReadLog()
    local quests = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives then
        for index = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
            local info = C_QuestLog.GetInfo(index)
            if info and not info.isHeader and info.questID then
                local list = {}
                for _, objective in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do
                    local need = objective.numRequired
                    if not Readable(need) and Readable(objective.text) then
                        need = tonumber((objective.text or ""):match("%d+%s*/%s*(%d+)"))
                    end
                    list[#list + 1] = { text = objective.text, kind = objective.type, done = objective.finished, need = need }
                end
                quests[#quests + 1] = { id = info.questID, title = info.title, objectives = list }
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        for index = 1, (GetNumQuestLogEntries() or 0) do
            local title, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(index)
            if title and not isHeader then
                local list = {}
                for j = 1, (GetNumQuestLeaderBoards and GetNumQuestLeaderBoards(index) or 0) do
                    local text, kind, done = GetQuestLogLeaderBoard(j, index)
                    local need = Readable(text) and type(text) == "string" and tonumber(text:match("%d+%s*/%s*(%d+)")) or nil
                    list[#list + 1] = { text = text, kind = kind, done = done, need = need }
                end
                quests[#quests + 1] = { id = questID or title, title = title, objectives = list }
            end
        end
    end
    return quests
end

-- Compares the quest log with the list. manual is true when you asked for it, which also forgets the names you had
-- removed. Returns how many names were added and taken off.
function Quests:Sync(manual)
    local db = Track.db
    if not db then return 0, 0 end
    local ok, quests = pcall(ReadLog)
    if not ok then
        if manual then print(ns.PREFIX .. "could not read the quest log: " .. tostring(quests)) end
        return 0, 0
    end
    if manual then wipe(db.questIgnored) end

    -- What the quests want right now.
    local needed = {}
    local all = db.questAll == true
    for _, quest in ipairs(quests) do
        for _, objective in ipairs(quest.objectives) do
            if objective.kind == "monster" and not objective.done and (all or objective.need == 1) then
                local name = MonsterName(objective.text)
                if name then
                    local key = name:lower()
                    if not needed[key] then needed[key] = { name = name, questID = quest.id, title = quest.title } end
                end
            end
        end
    end

    local added, removed = 0, 0
    for key, want in pairs(needed) do
        local entry = db.targets[key]
        if not entry then
            if not db.questIgnored[key .. ":" .. tostring(want.questID)] then
                db.targets[key] = { name = want.name, added = time(), seen = 0, source = "quest",
                    questID = want.questID, questTitle = want.title }
                added = added + 1
                print(ns.PREFIX .. ("tracking %s for the quest %s."):format(want.name, tostring(want.title)))
            end
        elseif entry.source == "quest" then
            entry.questID, entry.questTitle = want.questID, want.title
        end
    end

    -- Names this took from quests that no longer need them. Nothing is taken off while the log reads empty, because
    -- the log is empty for a moment after logging in.
    if #quests > 0 or manual then
        for key, entry in pairs(db.targets) do
            if entry.source == "quest" and not needed[key] then
                db.targets[key] = nil
                removed = removed + 1
                print(ns.PREFIX .. ("no longer tracking %s: the quest does not need it now."):format(entry.name))
            end
        end
    end

    if added > 0 or removed > 0 then Track:Changed() end
    if manual and added == 0 and removed == 0 then
        print(ns.PREFIX .. (all and "no kill objectives to add from your quests."
            or "no specific monsters to add from your quests. /ggg track quests all on includes every kill objective."))
    end
    return added, removed
end

---------------------------------------------------------------------
-- Keeping it up to date
---------------------------------------------------------------------
local queued = false
local function Queue()
    if queued or not (Track.db and Track.db.autoQuests ~= false) then return end
    queued = true
    -- The quest log changes in bursts, so wait a moment and read it once.
    C_Timer.After(1.5, function()
        queued = false
        local ok, err = pcall(Quests.Sync, Quests, false)
        if not ok and not Quests.failedOnce then
            Quests.failedOnce = true
            print(ns.PREFIX .. "a quest check failed: " .. tostring(err))
        end
    end)
end

function Quests:Start()
    if self.started then return end
    self.started = true
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
        "PLAYER_ENTERING_WORLD" }) do
        pcall(events.RegisterEvent, events, event) -- an event this client lacks is skipped
    end
    events:SetScript("OnEvent", Queue)
    Queue()
end
