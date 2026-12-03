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

-- Quest IDs whose every kill objective counts, however many of the monster they want. The Zoning module fills this with
-- the quests of the zone you are in (the trackQuests action). It is not saved. Nil or empty means no quest is singled out.
Quests.include = nil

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
local function MonsterName(text, loose)
    if not (Readable(text) and type(text) == "string") then return nil end
    local pattern = MonsterPattern()
    local name = pattern and text:match(pattern)
    if not name and loose then
        -- Another language or wording: the name is what comes before the count, without a trailing "slain".
        name = text:match("^(.-)%s*[:：]%s*%d+%s*/%s*%d+")
        if name then name = name:gsub("%s+[Ss]lain$", ""):gsub("%s+[Kk]illed$", "") end
    end
    if not name and loose then
        -- This client words them with the count first: "0/3 Mosh'Ogg Spellcrafter slain", "0/8 Rog'mar Trainee fed". The
        -- action word after the name ("slain", "fed", "impaled") is lower case, and a name's words start with a capital.
        name = text:match("^%d+%s*/%s*%d+%s+(.+)$")
        if name then
            local stripped = name:gsub("%s+%l%S*$", "")
            if stripped ~= "" then name = stripped end
        end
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
    local open = {} -- every monster a quest still wants, whether or not it passes the filters below
    local all = db.questAll == true
    for _, quest in ipairs(quests) do
        for _, objective in ipairs(quest.objectives) do
            -- A kill objective is one the game types as a monster, or whose text is the game's "X slain: 0/8" wording.
            if not objective.done then
                local openName = MonsterName(objective.text, objective.kind == "monster")
                if openName then open[openName:lower()] = true end
            end
            local name = (not objective.done)
                and (all or objective.need == 1 or (Quests.include and Quests.include[quest.id]))
                and MonsterName(objective.text, objective.kind == "monster")
            do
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
            -- Until the Zoning module has said which quests are this zone's (it does that a few seconds after login), a
            -- monster a quest still wants stays on the list, or it would come off at every login and go back on.
            local waiting = Quests.include == nil and open[key]
            if entry.source == "quest" and not needed[key] and not waiting then
                db.targets[key] = nil
                removed = removed + 1
                print(ns.PREFIX .. ("no longer tracking %s: the quest does not need it now."):format(entry.name))
            end
        end
    end

    if added > 0 or removed > 0 then Track:Changed() end
    local wanted = 0
    for _ in pairs(needed) do wanted = wanted + 1 end
    Quests.last = { quests = #quests, wanted = wanted, added = added, removed = removed }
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

-- /ggg zoning quests also calls this: for every quest in the log, each objective as the game gives it, what monster name
-- was read from it, and whether the Track list wants it. It changes nothing.
function Quests:Report()
    local ok, quests = pcall(ReadLog)
    if not ok then
        print("  track: could not read the quest log: " .. tostring(quests))
        return
    end
    local db = Track.db
    local include = Quests.include
    local included = 0
    for _ in pairs(include or {}) do included = included + 1 end
    print(("  track: %d quests in the log, %d of them singled out as this zone's, questAll %s, autoQuests %s"):format(
        #quests, included, tostring(db.questAll == true), tostring(db.autoQuests ~= false)))
    for _, quest in ipairs(quests) do
        local title = Readable(quest.title) and tostring(quest.title) or "?"
        print(("  %s%s"):format(title, (include and include[quest.id]) and "  (this zone)" or ""))
        if #quest.objectives == 0 then print("    no objectives read") end
        for _, objective in ipairs(quest.objectives) do
            local name = MonsterName(objective.text, objective.kind == "monster")
            local wanted = name and not objective.done
                and (db.questAll == true or objective.need == 1 or (include and include[quest.id]))
            print(("    [%s] %s  need %s, done %s, monster %s -> %s"):format(tostring(objective.kind),
                Readable(objective.text) and tostring(objective.text) or "?", tostring(objective.need),
                tostring(objective.done), tostring(name), wanted and "track" or "skip"))
        end
    end
    local last = Quests.last
    if last then
        print(("  last sync: %d quests, %d monsters wanted, %d added, %d taken off"):format(last.quests, last.wanted, last.added, last.removed))
    end
end
