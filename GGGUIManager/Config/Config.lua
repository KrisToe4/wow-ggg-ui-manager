local addonName, ns = ...

-- The settings window: one window for everything in the GGG UI Manager. A list of sections runs down the left, one for
-- each part of the manager, and the settings of the chosen section are on the right. The sections themselves are
-- defined in Panels.lua with the small set of controls built here: a header, a note, a checkbox, a number box and a
-- button.
--
-- Settings that a module reads while it runs take effect at once. Settings that only apply when the game starts mark
-- the window with "Some changes need a reload" and a Reload UI button. Opened with /ggg config, or with the button at
-- the minimap (Minimap.lua).
--
-- The window is made from the game's own framed window template, like the other windows in the manager. Nothing of the
-- game's windows is changed.

local Config = {}
ns.Config = Config

local WIDTH, HEIGHT = 720, 560
local LIST_W = 176
local ROW = 26 -- height of one line of controls
local CONTENT_W = WIDTH - LIST_W - 64

local frame, content, reloadText, reloadButton
local listButtons = {}
local panels = {} -- ordered: { id, title, build, view }
local panelsById = {}
local active -- the id of the section shown
local needReload = false

local function Settings()
    return ns.db and ns.db.config
end

---------------------------------------------------------------------
-- The controls
---------------------------------------------------------------------
-- A panel view lays out controls from the top down inside one frame.
local View = {}
View.__index = View

local function NewView(parent)
    local view = setmetatable({}, View)
    view.frame = CreateFrame("Frame", nil, parent)
    view.frame:SetAllPoints(parent)
    view.frame:Hide()
    view.y = 4 -- how far down the next control goes
    view.widgets = {}
    return view
end

local function Tip(widget, title, text)
    if not text then return end
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function View:Header(text)
    self.y = self.y + 6
    local fs = self.frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 4, -self.y)
    fs:SetText(text)
    self.y = self.y + 26
    return fs
end

function View:Note(text)
    local fs = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 6, -self.y)
    fs:SetWidth(CONTENT_W - 12)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    self.y = self.y + math.ceil(fs:GetStringHeight() or 14) + 8
    return fs
end

function View:Space(height)
    self.y = self.y + (height or 8)
end

-- A checkbox. get() says whether it is ticked. set(value) is called with true or false when it is clicked.
-- opts: tip (a tooltip), reload (the change needs a reload), enabled (a function that can switch it off).
function View:Toggle(label, get, set, opts)
    opts = opts or {}
    local check = CreateFrame("CheckButton", nil, self.frame)
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 4, -self.y)
    check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
    local text = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 4, 0)
    text:SetText(label)
    local view = self
    check:SetScript("OnClick", function(button)
        local value = button:GetChecked() and true or false
        local ok, err = pcall(set, value)
        if not ok then print(ns.PREFIX .. "that setting failed: " .. tostring(err)) end
        if opts.reload then Config:NeedReload() end
        view:Refresh()
    end)
    Tip(check, label, opts.tip)
    self.widgets[#self.widgets + 1] = function()
        local ok, value = pcall(get)
        check:SetChecked(ok and value and true or false)
        local usable = true
        if opts.enabled then
            local okEnabled, enabled = pcall(opts.enabled)
            usable = okEnabled and enabled and true or false
        end
        check:SetEnabled(usable)
        text:SetTextColor(usable and 1 or 0.5, usable and 1 or 0.5, usable and 1 or 0.5)
    end
    self.y = self.y + ROW
    return check
end

-- A number box. get() gives the number, set(number) is called when Enter is pressed or the box is left.
function View:Number(label, get, set, minimum, maximum, opts)
    opts = opts or {}
    local text = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 8, -(self.y + 3))
    text:SetText(label)
    local box = CreateFrame("EditBox", nil, self.frame, "InputBoxTemplate")
    box:SetSize(64, 20)
    box:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 320, -self.y)
    box:SetAutoFocus(false)
    box:SetMaxLetters(6)
    box:SetNumeric(true)
    local view = self
    local function Apply()
        local value = tonumber(box:GetText())
        if value then
            value = math.max(minimum, math.min(maximum, value))
            local ok, err = pcall(set, value)
            if not ok then print(ns.PREFIX .. "that setting failed: " .. tostring(err)) end
            if opts.reload then Config:NeedReload() end
        end
        box:ClearFocus()
        view:Refresh()
    end
    box:SetScript("OnEnterPressed", Apply)
    box:SetScript("OnEditFocusLost", Apply)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        view:Refresh()
    end)
    Tip(box, label, opts.tip)
    local range = self.frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    range:SetPoint("LEFT", box, "RIGHT", 8, 0)
    range:SetText(("%d to %d"):format(minimum, maximum))
    self.widgets[#self.widgets + 1] = function()
        local ok, value = pcall(get)
        if not box:HasFocus() then box:SetText(ok and tostring(value or "") or "") end
    end
    self.y = self.y + ROW
    return box
end

-- A text box under its label. get() gives the text, set(text) is called when the box is left. opts.lines is how many lines
-- tall it is (more than one lets Enter start a new line) and opts.maxLetters the longest text.
function View:Text(label, get, set, opts)
    opts = opts or {}
    local lines = opts.lines or 1
    local text = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 8, -(self.y + 3))
    text:SetText(label)
    self.y = self.y + ROW - 4
    local holder = CreateFrame("Frame", nil, self.frame, "BackdropTemplate")
    holder:SetSize(opts.width or 400, 16 * lines + 10)
    holder:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 8, -self.y)
    holder:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    holder:SetBackdropColor(0.04, 0.04, 0.06, 0.9)
    holder:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
    local box = CreateFrame("EditBox", nil, holder)
    box:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -5)
    box:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -6, 5)
    box:SetFontObject(ChatFontNormal or GameFontHighlight)
    box:SetAutoFocus(false)
    box:SetMultiLine(lines > 1)
    box:SetMaxLetters(opts.maxLetters or 255)
    local view = self
    box:SetScript("OnEditFocusLost", function(self)
        local ok, err = pcall(set, self:GetText())
        if not ok then print(ns.PREFIX .. "that setting failed: " .. tostring(err)) end
        view:Refresh()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    if lines == 1 then box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end) end
    Tip(box, label, opts.tip)
    self.widgets[#self.widgets + 1] = function()
        local ok, value = pcall(get)
        if not box:HasFocus() then box:SetText(ok and tostring(value or "") or "") end
    end
    self.y = self.y + 16 * lines + 10 + 8
    return box
end

-- A button. onClick() runs when it is pressed.
function View:Button(label, onClick, opts)
    opts = opts or {}
    local button = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    button:SetSize(opts.width or 230, 22)
    button:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 6, -self.y)
    button:SetText(label)
    local view = self
    button:SetScript("OnClick", function()
        local ok, err = pcall(onClick)
        if not ok then print(ns.PREFIX .. "that button failed: " .. tostring(err)) end
        view:Refresh()
    end)
    Tip(button, label, opts.tip)
    self.y = self.y + ROW
    return button
end

-- Reads every control's value again from the settings.
function View:Refresh()
    for _, refresh in ipairs(self.widgets) do refresh() end
end

---------------------------------------------------------------------
-- Sections
---------------------------------------------------------------------
-- Adds a section. build(view) puts its controls in view. The sections show in the order they were added.
function Config:AddPanel(id, title, build)
    local panel = { id = id, title = title, build = build }
    panels[#panels + 1] = panel
    panelsById[id] = panel
end

local function BuildView(panel)
    if panel.view then return panel.view end
    local view = NewView(content)
    panel.view = view
    local ok, err = pcall(panel.build, view)
    if not ok then
        view:Note("|cffff5555This section failed to build: " .. tostring(err) .. "|r")
    end
    return view
end

function Config:Select(id)
    local panel = panelsById[id] or panels[1]
    if not panel or not frame then return end
    active = panel.id
    for _, other in ipairs(panels) do
        if other.view then other.view.frame:Hide() end
    end
    local view = BuildView(panel)
    view.frame:Show()
    view:Refresh()
    for _, button in ipairs(listButtons) do
        button.selected:SetShown(button.panelId == panel.id)
    end
    local settings = Settings()
    if settings then settings.panel = panel.id end
end

function Config:NeedReload()
    needReload = true
    if reloadText then reloadText:Show() end
    if reloadButton then reloadButton:Show() end
end

---------------------------------------------------------------------
-- The window
---------------------------------------------------------------------
local function Build()
    frame = CreateFrame("Frame", "GGGUIManagerConfigFrame", UIParent, "ButtonFrameTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    local settings = Settings()
    local point = settings and settings.window
    if point then
        frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, relative, x, y = self:GetPoint()
        if Settings() then Settings().window = { p, relative, x, y } end
    end)
    frame:Hide()

    -- The same visual changes the game makes to its own side windows.
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
    local title = ("GGG UI Manager  %s"):format(tostring(ns.version))
    if frame.SetTitle then frame:SetTitle(title) elseif frame.TitleText then frame.TitleText:SetText(title) end
    if frame.TopTileStreaks then frame.TopTileStreaks:Hide() end
    local close = frame.CloseButton or _G["GGGUIManagerConfigFrameCloseButton"]
    if close then
        -- The template's button goes through the game's panel manager, which does nothing in combat.
        close:SetScript("OnClick", function() frame:Hide() end)
    end
    local inset = frame.Inset or frame
    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -26)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 38)
    end

    -- The list of sections down the left, and a thin line between it and the controls.
    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -8)
    list:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 8)
    list:SetWidth(LIST_W)
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.12)
    line:SetWidth(1)
    line:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
    line:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
    for index, panel in ipairs(panels) do
        local button = CreateFrame("Button", nil, list)
        button:SetSize(LIST_W, 26)
        button:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(index - 1) * 28)
        button.panelId = panel.id
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        highlight:SetBlendMode("ADD")
        highlight:SetAllPoints()
        button.selected = button:CreateTexture(nil, "BACKGROUND")
        button.selected:SetAllPoints()
        button.selected:SetColorTexture(1, 0.82, 0, 0.3)
        button.selected:Hide()
        local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        text:SetPoint("LEFT", button, "LEFT", 10, 0)
        text:SetText(panel.title)
        button:SetScript("OnClick", function() Config:Select(panel.id) end)
        listButtons[#listButtons + 1] = button
    end

    -- Where the chosen section's controls go.
    content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", inset, "TOPLEFT", LIST_W + 24, -8)
    content:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -10, 8)

    -- Shown when something needs a reload.
    reloadText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    reloadText:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 16)
    reloadText:SetText("Some changes need a reload to take effect.")
    reloadText:SetShown(needReload)
    reloadButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    reloadButton:SetSize(110, 22)
    reloadButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 8)
    reloadButton:SetText("Reload UI")
    reloadButton:SetScript("OnClick", function() ReloadUI() end)
    reloadButton:SetShown(needReload)

    frame:SetScript("OnShow", function()
        if SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) end
        Config:Select(active or (Settings() and Settings().panel) or "general")
    end)
    frame:SetScript("OnHide", function()
        if SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end
    end)
    -- Escape closes it like other windows. This window is not protected, so listing it is safe.
    tinsert(UISpecialFrames, "GGGUIManagerConfigFrame")
end

-- Opens the window, to a section if one is named, or closes it when it is open.
function Config:Toggle(id)
    if not frame then
        local ok, err = pcall(Build)
        if not ok then
            frame = nil
            print(ns.PREFIX .. "could not make the settings window: " .. tostring(err))
            return
        end
    end
    if id and panelsById[id] then
        if not frame:IsShown() then frame:Show() end
        Config:Select(id)
        return
    end
    frame:SetShown(not frame:IsShown())
end

function Config:IsShown()
    return frame and frame:IsShown()
end

ns:RegisterCommand("config", function(rest)
    local id = (rest or ""):lower():match("^%s*(%S*)")
    Config:Toggle(id ~= "" and id or nil)
end, "open the settings window (config <section> opens that section)")
