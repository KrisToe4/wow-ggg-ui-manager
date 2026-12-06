local addonName, ns = ...

-- Fishing: the fishing part of the gathering log. It extends the Gathering module, so it needs that module on. It adds
-- Fishing to the kinds of the Gathering window and counts what the fishing adds to it:
--
--   casts    every time you cast a line
--   catches  every time something came in on the line (one loot line is one catch, whatever the stack)
--   junk     the catches of gray quality, which can be grouped into one line "Junk" in the list so they do not fill it
--
-- A fish bite is not a unit or an event an addon can read, so a cast that caught nothing counts as a cast only.
--
-- /ggg fish          open the Gathering window on the Fishing list
-- /ggg fish junk on|off   group the gray items into one line

local Fishing = {}
ns:RegisterModule("Fishing", Fishing)
ns.Fishing = Fishing
Fishing.active = false
Fishing.session = { casts = 0, catches = 0, junk = 0 }

local defaults = {
    casts = 0,
    catches = 0,
    junk = 0,
    groupJunk = true, -- gray catches are counted as one line, "Junk"
}

local JUNK = "Junk"

local function Percent(part, whole)
    if whole <= 0 then return 0 end
    return math.floor(part / whole * 100 + 0.5)
end

-- The line under the totals of the window, for the view the window shows. The zone view uses the all-time numbers.
local function Stat(view)
    local numbers = view == "session" and Fishing.session or Fishing.db
    return ("Casts %d, catches %d (%d%%), junk %d"):format(numbers.casts, numbers.catches,
        Percent(numbers.catches, numbers.casts), numbers.junk)
end

function Fishing:Init(settings)
    for key, value in pairs(defaults) do
        if settings[key] == nil then settings[key] = value end
    end
    self.db = settings
    return true
end

function Fishing:Enable()
    if self.active then return end
    local Gathering = ns.Gathering
    if not (Gathering and Gathering.active) then
        print(ns.PREFIX .. "Fishing needs the Gathering module. Turn it on in the settings window and reload.")
        return
    end
    self.active = true
    Gathering:RegisterKind{
        id = "fishing", title = "Fish", icon = "Interface\\Icons\\Trade_Fishing",
        spells = { 7620, 7731, 7732, 18248, 33095 },
        window = 40, -- a line that bites can take a while, and the catch comes after the bite
        stat = Stat,
        mapItem = function(name, quality)
            if Fishing.db.groupJunk and quality == 0 then return JUNK end
            return name
        end,
    }
    Gathering:Listen("cast", function(kindID)
        if kindID ~= "fishing" then return end
        Fishing.db.casts = Fishing.db.casts + 1
        Fishing.session.casts = Fishing.session.casts + 1
    end)
    Gathering:Listen("gathered", function(kindID, _, _, quality)
        if kindID ~= "fishing" then return end
        Fishing.db.catches = Fishing.db.catches + 1
        Fishing.session.catches = Fishing.session.catches + 1
        if quality == 0 then
            Fishing.db.junk = Fishing.db.junk + 1
            Fishing.session.junk = Fishing.session.junk + 1
        end
    end)
end

-- The events belong to Gathering, which stops counting after a reload.
function Fishing:Disable()
    if self.active then
        print(ns.PREFIX .. "Fishing: turned off. The counting stops after /reload.")
    end
end

---------------------------------------------------------------------
-- Commands: /ggg fish
---------------------------------------------------------------------
ns:RegisterCommand("fish", function(rest)
    if not (Fishing.db and Fishing.active) then
        print(ns.PREFIX .. "Fishing is not running.")
        return
    end
    local word, arg = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "" then
        ns.Gathering.Window:Toggle("fishing")
    elseif word == "junk" and (arg == "on" or arg == "off") then
        Fishing.db.groupJunk = arg == "on"
        print(ns.PREFIX .. "grouping gray catches into one line: " .. arg .. " (it applies to catches from now on)")
    else
        print(ns.PREFIX .. "fishing commands:")
        print("  /ggg fish   open the Gathering window on the fish")
        print("  /ggg fish junk on|off   count gray catches as one line, Junk")
        print(("  Casts %d, catches %d, junk %d (all time)"):format(Fishing.db.casts, Fishing.db.catches, Fishing.db.junk))
    end
end, "fishing casts and catches (/ggg fish help)")
