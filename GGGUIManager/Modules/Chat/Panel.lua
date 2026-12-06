local addonName, ns = ...
local Chat = ns.Chat

-- The chat windows: one frame that holds three panels stacked from the top and a bar to start typing under them. Each
-- panel is the game's scrolling message window with a small header showing its name and a Channels button. The
-- Channels button opens a small window with the panel's name and a tick box for every group of messages.

local Panel = {}
Chat.Panel = Panel

local WIDTH, HEIGHT = 380, 600 -- only used when the panels float, since a drawer sizes the frame
local BAR_HEIGHT = 32 -- the strip under the panels where the game's chat box is put
local HEADER = 18
Panel.WIDTH, Panel.HEIGHT = WIDTH, HEIGHT

local container
local sections = {} -- [index] = { frame, title, messages }
local editor, editing

local TOOLTIP_LINKS = { item = true, spell = true, quest = true, enchant = true, achievement = true, talent = true, currency = true }

---------------------------------------------------------------------
-- Writing lines
---------------------------------------------------------------------
function Panel:Add(index, entry)
    local section = sections[index]
    if not section then return end
    section.messages:AddMessage(entry.text, entry.r, entry.g, entry.b)
    -- A minimized panel counts the lines it gets while closed, and shows the count by its name.
    if Chat.db.panels[index].minimized then
        section.unread = (section.unread or 0) + 1
        Panel:UpdateTitle(index)
    end
end

-- The panel's name, with the number of new lines after it while it is minimized.
function Panel:UpdateTitle(index)
    local section, panel = sections[index], Chat.db.panels[index]
    if not (section and panel) then return end
    local unread = section.unread or 0
    section.title:SetText(unread > 0 and ("%s |cffffd100(%d)|r"):format(panel.name, unread) or panel.name)
end

-- Shows a panel as open or minimized, and which of its move buttons can be used.
function Panel:ApplyState(index)
    local section, panel = sections[index], Chat.db.panels[index]
    if not (section and panel) then return end
    local minimized = panel.minimized == true
    if not minimized then section.unread = 0 end
    section.messages:SetShown(not minimized)
    section.divider:SetShown(not minimized)
    section.minimize.label:SetText(minimized and "+" or "-")
    section.up:SetAlpha(index == 1 and 0.3 or 1)
    section.down:SetAlpha(index == Chat.PANELS and 0.3 or 1)
    Panel:UpdateTitle(index)
end

function Panel:SetMinimized(index, value)
    Chat.db.panels[index].minimized = value and true or nil
    Panel:ApplyState(index)
    if Panel.Layout then Panel.Layout() end
end

-- Moves a panel up (delta -1) or down (+1) by trading places with its neighbour. Its size and its lines go with it.
function Panel:Move(index, delta)
    local other = index + delta
    if other < 1 or other > Chat.PANELS then return end
    local db = Chat.db
    db.panels[index], db.panels[other] = db.panels[other], db.panels[index]
    db.weights[index], db.weights[other] = db.weights[other], db.weights[index]
    local a, b = sections[index], sections[other]
    if a and b then a.unread, b.unread = b.unread, a.unread end
    if editor and editor:IsShown() then editor:Hide() end -- it was showing a panel by its place
    Panel:Rebuild(index)
    Panel:Rebuild(other)
    Panel:ApplyState(index)
    Panel:ApplyState(other)
    if Panel.Layout then Panel.Layout() end
end

-- Draws a panel again from the saved history, for example after its groups changed.
function Panel:Rebuild(index)
    local section = sections[index]
    if not section then return end
    section.messages:Clear()
    local groups = Chat.db.panels[index].groups
    for _, entry in ipairs(Chat:History()) do
        if groups[entry.group] then section.messages:AddMessage(entry.text, entry.r, entry.g, entry.b) end
    end
end

---------------------------------------------------------------------
-- The channels window
---------------------------------------------------------------------
local function BuildEditor()
    local frame = CreateFrame("Frame", "GGGUIManagerChatEditor", UIParent, "ButtonFrameTemplate")
    local columns, perColumn = 2, math.ceil(#Chat.GROUPS / 2)
    frame:SetSize(400, 96 + perColumn * 24 + 46)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(frame) end
    if frame.TopTileStreaks then frame.TopTileStreaks:Hide() end
    local close = frame.CloseButton or _G["GGGUIManagerChatEditorCloseButton"]
    if close then close:SetScript("OnClick", function() frame:Hide() end) end
    if frame.Inset then
        frame.Inset:ClearAllPoints()
        frame.Inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -64)
        frame.Inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 8)
    end

    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -38)
    label:SetText("Name")
    local nameBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    nameBox:SetSize(220, 22)
    nameBox:SetPoint("LEFT", label, "RIGHT", 14, 0)
    nameBox:SetAutoFocus(false)
    nameBox:SetMaxLetters(24)
    local function SaveName(box)
        local text = (box:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if editing and text ~= "" then
            Chat.db.panels[editing].name = text
            Panel:UpdateTitle(editing)
        end
        box:ClearFocus()
    end
    nameBox:SetScript("OnEnterPressed", SaveName)
    nameBox:SetScript("OnEditFocusLost", function(box) SaveName(box) end)
    nameBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    frame.nameBox = nameBox

    frame.checks = {}
    for index, group in ipairs(Chat.GROUPS) do
        local column = math.floor((index - 1) / perColumn)
        local row = (index - 1) % perColumn
        local check = CreateFrame("CheckButton", nil, frame)
        check:SetSize(24, 24)
        check:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + column * 190, -(72 + row * 24))
        check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
        check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", check, "RIGHT", 2, 0)
        text:SetWidth(158)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        text:SetText(group.label)
        check:SetScript("OnClick", function(button)
            if not editing then return end
            Chat.db.panels[editing].groups[group.id] = button:GetChecked() and true or nil
            Panel:Rebuild(editing)
        end)
        check.groupId = group.id
        frame.checks[#frame.checks + 1] = check
    end
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 14)
    hint:SetText("A kind of message can be in more than one panel.")
    return frame
end

function Panel:Edit(index)
    if not Chat.db or not Chat.db.panels[index] then return end
    if not editor then
        local ok, result = pcall(BuildEditor)
        if not ok then
            print(ns.PREFIX .. "could not make the channels window: " .. tostring(result))
            return
        end
        editor = result
    end
    editing = index
    local panel = Chat.db.panels[index]
    local title = ("Panel %d channels"):format(index)
    if editor.SetTitle then editor:SetTitle(title) elseif editor.TitleText then editor.TitleText:SetText(title) end
    editor.nameBox:SetText(panel.name)
    for _, check in ipairs(editor.checks) do check:SetChecked(panel.groups[check.groupId] and true or false) end
    editor:Show()
end

---------------------------------------------------------------------
-- The copy window
---------------------------------------------------------------------
-- The game's scrolling message window cannot select text, so the Copy button in a panel's header opens this window: the
-- panel's lines as plain text in a box, all selected, ready for Ctrl+C. Colours, links and icons are taken out so what is
-- pasted reads as ordinary text. Select less with the mouse or Shift and the arrow keys if you only want part of it.
local copyFrame

local function Line(parent, layer, r, g, b, a)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(r, g, b, a)
    return texture
end

local function PlainText(text)
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|T.-|t", "")
    text = text:gsub("|A.-|a", "")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    text = text:gsub("|r", "")
    return text
end

local function BuildCopy()
    local frame = CreateFrame("Frame", "GGGUIManagerChatCopy", UIParent)
    frame:SetSize(520, 380)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    local background = Line(frame, "BACKGROUND", 0.03, 0.03, 0.05, 0.97)
    background:SetAllPoints()
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = Line(frame, "BORDER", 0.45, 0.4, 0.25, 0.9)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT")
            edge:SetPoint(side .. "RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side)
            edge:SetPoint("BOTTOM" .. side)
            edge:SetWidth(1)
        end
    end
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 2, 2)
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -34)
    hint:SetText("Everything is selected. Press Ctrl+C to copy it, or select just the part you want first.")

    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -54)
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal or GameFontHighlight)
    box:SetMaxLetters(0)
    scroll:SetScrollChild(box)
    -- Used only to measure how tall the text is, since the box has to be as tall as its text to scroll.
    local measure = frame:CreateFontString(nil, "OVERLAY")
    measure:SetFontObject(ChatFontNormal or GameFontHighlight)
    measure:SetJustifyH("LEFT")
    measure:SetAlpha(0)
    measure:SetPoint("TOPLEFT", frame, "TOPLEFT", -2000, 0)
    local function Fit()
        local width = math.max(100, scroll:GetWidth() - 4)
        box:SetWidth(width)
        measure:SetWidth(width)
        measure:SetText(box:GetText() ~= "" and box:GetText() or " ")
        box:SetHeight(math.max(scroll:GetHeight(), measure:GetStringHeight() + 12))
    end
    box:SetScript("OnTextChanged", Fit)
    scroll:SetScript("OnSizeChanged", Fit)
    box:SetScript("OnEscapePressed", function() frame:Hide() end)
    box:SetScript("OnCursorChanged", function(self, _, y, _, lineHeight)
        -- Keeps the line being edited or selected in view.
        y = -y
        local top, view = scroll:GetVerticalScroll(), scroll:GetHeight()
        if y < top then
            scroll:SetVerticalScroll(y)
        elseif y + lineHeight > top + view then
            scroll:SetVerticalScroll(y + lineHeight - view)
        end
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, box:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(maxScroll, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    frame.box, frame.scroll, frame.fit = box, scroll, Fit
    table.insert(UISpecialFrames, "GGGUIManagerChatCopy")
    return frame
end

-- Opens the copy window with the lines of one panel.
function Panel:Copy(index)
    local panel = Chat.db and Chat.db.panels[index]
    if not panel then return end
    if not copyFrame then
        local ok, result = pcall(BuildCopy)
        if not ok then
            print(ns.PREFIX .. "could not make the copy window: " .. tostring(result))
            return
        end
        copyFrame = result
    end
    local lines = {}
    for _, entry in ipairs(Chat:History()) do
        if panel.groups[entry.group] then lines[#lines + 1] = PlainText(entry.text) end
    end
    copyFrame.title:SetText("Copy from " .. panel.name)
    copyFrame:Show()
    copyFrame.box:SetText(#lines > 0 and table.concat(lines, "\n") or "(nothing in this panel yet)")
    copyFrame.fit()
    -- Selected, with the end (the newest lines) in view.
    copyFrame.box:SetFocus()
    copyFrame.box:HighlightText()
    C_Timer.After(0, function()
        local scroll = copyFrame.scroll
        scroll:SetVerticalScroll(math.max(0, copyFrame.box:GetHeight() - scroll:GetHeight()))
    end)
end

---------------------------------------------------------------------
-- The panels
---------------------------------------------------------------------
local function OpenInput()
    if ChatFrameUtil and ChatFrameUtil.OpenChat then
        ChatFrameUtil.OpenChat("")
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat("")
    end
end

local function HeaderButton(parent, text, width, tip, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, HEADER)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetPoint("CENTER")
    button.label:SetText(text)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self)
        self.label:SetTextColor(1, 0.82, 0)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(type(tip) == "function" and tip() or tip)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.label:SetTextColor(1, 1, 1)
        GameTooltip:Hide()
    end)
    return button
end

local function MakeSection(index)
    local frame = CreateFrame("Frame", nil, container)
    frame:SetHeight(100) -- placed and sized by LayoutSections, since the height of the frame comes from the drawer

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -4)
    title:SetText(Chat.db.panels[index].name)
    local minimize = HeaderButton(frame, "-", 16, function()
        return Chat.db.panels[index].minimized and "Open this panel" or "Minimize this panel"
    end, function() Panel:SetMinimized(index, not Chat.db.panels[index].minimized) end)
    minimize:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -1)
    local copy = HeaderButton(frame, "Copy", 32, "Copy text from this panel: opens its lines in a box you can select from", function() Panel:Copy(index) end)
    copy:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -112, -1)
    local down = HeaderButton(frame, "v", 16, "Move this panel down", function() Panel:Move(index, 1) end)
    down:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -76, -1)
    local up = HeaderButton(frame, "^", 16, "Move this panel up", function() Panel:Move(index, -1) end)
    up:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -92, -1)
    local edit = CreateFrame("Button", nil, frame)
    edit:SetSize(70, HEADER)
    edit:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -1)
    local editText = edit:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    editText:SetPoint("RIGHT")
    editText:SetText("Channels")
    edit:SetScript("OnClick", function() Panel:Edit(index) end)
    edit:SetScript("OnEnter", function() editText:SetTextColor(1, 0.82, 0) end)
    edit:SetScript("OnLeave", function() editText:SetTextColor(1, 1, 1) end)
    local divider = Line(frame, "ARTWORK", 1, 1, 1, 0.14)
    divider:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -HEADER)
    divider:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -HEADER)
    divider:SetHeight(1)

    local messages = CreateFrame("ScrollingMessageFrame", nil, frame)
    messages:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -(HEADER + 3))
    messages:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 4)
    messages:SetFontObject(ChatFontNormal or GameFontNormal)
    messages:SetJustifyH("LEFT")
    messages:SetFading(false)
    messages:SetMaxLines(500)
    messages:SetIndentedWordWrap(true)
    messages:SetHyperlinksEnabled(true)
    messages:EnableMouseWheel(true)
    messages:SetScript("OnMouseWheel", function(self, delta)
        local steps = IsShiftKeyDown() and 10 or 3
        for _ = 1, steps do
            if delta > 0 then self:ScrollUp() else self:ScrollDown() end
        end
    end)
    -- The game's own code that answers a click on a name (Whisper in the menu) asks the frame it was clicked in for its
    -- edit box. This frame has none, so it borrows the one of the main chat window, which the panel's box is made from.
    local function BorrowBox(self)
        if not self.editBox and DEFAULT_CHAT_FRAME then self.editBox = DEFAULT_CHAT_FRAME.editBox end
    end
    BorrowBox(messages)
    messages:SetScript("OnHyperlinkClick", function(self, link, text, button)
        BorrowBox(self)
        pcall(SetItemRef, link, text, button, self)
    end)
    messages:SetScript("OnHyperlinkEnter", function(self, link)
        local kind = link:match("^(%a+):")
        if kind and TOOLTIP_LINKS[kind] then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() end
        end
    end)
    messages:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)

    sections[index] = { frame = frame, title = title, messages = messages, divider = divider, minimize = minimize,
        up = up, down = down, unread = 0 }
end

-- The frame the drawer holds. Made the first time it is asked for, then filled from the history so far.
function Panel:Build()
    if container then return container end
    container = CreateFrame("Frame", "GGGUIManagerChatFrame", UIParent)
    container:SetSize(WIDTH, HEIGHT)
    container:SetFrameStrata("MEDIUM")
    container:Hide()
    local background = Line(container, "BACKGROUND", 0.03, 0.03, 0.05, 0.88)
    background:SetAllPoints()
    -- A thin border.
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = Line(container, "BORDER", 0.45, 0.4, 0.25, 0.9)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT")
            edge:SetPoint(side .. "RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side)
            edge:SetPoint("BOTTOM" .. side)
            edge:SetWidth(1)
        end
    end
    local count = Chat.PANELS
    for index = 1, count do MakeSection(index) end
    for index = 2, count do
        local split = Line(container, "ARTWORK", 0.45, 0.4, 0.25, 0.9)
        split:SetPoint("TOPLEFT", sections[index].frame, "TOPLEFT")
        split:SetPoint("TOPRIGHT", sections[index].frame, "TOPRIGHT")
        split:SetHeight(1)
    end
    -- The panels share the height that is left above the chat box strip, in the proportions saved in Chat.db.weights.
    -- A minimized panel is just its header, and the others share what is left. Drag the thin strip on a line between two
    -- open panels to move it; double-click a strip to make the open panels equal again.
    local MIN_HEIGHT = 50
    local COLLAPSED = HEADER + 2
    local heights = {} -- the pixel height of each panel as laid out last
    local handles = {}
    local function Open(index)
        return not Chat.db.panels[index].minimized
    end
    -- The height the open panels share, how many are open, and the total of their weights.
    local function Share()
        local collapsed, open, total = 0, 0, 0
        for index = 1, count do
            if Open(index) then
                open = open + 1
                total = total + Chat.db.weights[index]
            else
                collapsed = collapsed + COLLAPSED
            end
        end
        return container:GetHeight() - BAR_HEIGHT - collapsed, open, total
    end
    local function LayoutSections()
        local available, open, total = Share()
        if open > 0 and available < MIN_HEIGHT * open then return end
        local top, used, seen = 0, 0, 0
        for index = 1, count do
            local height
            if Open(index) then
                seen = seen + 1
                height = math.max(MIN_HEIGHT, math.floor(available * Chat.db.weights[index] / total))
                if seen == open then height = math.max(MIN_HEIGHT, available - used) end
                used = used + height
            else
                height = COLLAPSED
            end
            heights[index] = height
            local frame = sections[index].frame
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -top)
            frame:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -top)
            frame:SetHeight(height)
            top = top + height
        end
        for index = 2, count do
            if handles[index] then handles[index]:SetShown(Open(index) and Open(index - 1)) end
        end
    end
    Panel.Layout = LayoutSections

    -- The heights are taken once when the drag starts and every step works from those, not from the heights laid out a
    -- moment ago. Those are rounded down to whole pixels, so reading them back every frame made the lower lines creep up.
    local start, startAvailable = {}, 1
    local function DragStart()
        local available, _, total = Share()
        startAvailable = available
        for i = 1, count do
            start[i] = Open(i) and (available * Chat.db.weights[i] / total) or COLLAPSED
        end
    end

    local function DragStep(handle)
        local index = handle.index
        local scale = container:GetEffectiveScale()
        local _, cursor = GetCursorPosition()
        local offset = container:GetTop() - cursor / scale -- the mouse, measured down from the top of the container
        local above = 0
        for i = 1, index - 2 do above = above + start[i] end
        local below = above + start[index - 1] + start[index]
        offset = math.max(above + MIN_HEIGHT, math.min(below - MIN_HEIGHT, offset))
        local weights = Chat.db.weights
        for i = 1, count do
            if Open(i) then weights[i] = start[i] / startAvailable end
        end
        weights[index - 1] = (offset - above) / startAvailable
        weights[index] = (below - offset) / startAvailable
        LayoutSections()
    end

    for index = 2, count do
        local handle = CreateFrame("Button", nil, container)
        handles[index] = handle
        handle.index = index
        handle:SetFrameLevel(container:GetFrameLevel() + 20)
        handle:SetHeight(8)
        handle:SetPoint("TOPLEFT", sections[index].frame, "TOPLEFT", 0, 4)
        handle:SetPoint("TOPRIGHT", sections[index].frame, "TOPRIGHT", 0, 4)
        handle:RegisterForClicks("LeftButtonUp")
        handle:RegisterForDrag("LeftButton")
        local glow = Line(handle, "HIGHLIGHT", 1, 0.82, 0, 0.35)
        glow:SetAllPoints()
        handle:SetScript("OnDragStart", function(self)
            DragStart()
            self:SetScript("OnUpdate", DragStep)
        end)
        handle:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        handle:SetScript("OnDoubleClick", function()
            for i = 1, count do Chat.db.weights[i] = 1 end
            LayoutSections()
        end)
        handle:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetText("Drag to resize the panels")
            GameTooltip:AddLine("Double-click to make them all the same height", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        handle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    container:SetScript("OnSizeChanged", LayoutSections)
    LayoutSections()

    local bar = CreateFrame("Button", nil, container)
    bar:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 2, 2)
    bar:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -2, 2)
    bar:SetHeight(BAR_HEIGHT - 4)
    local barBackground = Line(bar, "BACKGROUND", 0.12, 0.12, 0.16, 0.9)
    barBackground:SetAllPoints()
    local highlight = Line(bar, "HIGHLIGHT", 1, 1, 1, 0.1)
    highlight:SetAllPoints()
    local barText = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    barText:SetPoint("LEFT", bar, "LEFT", 8, 0)
    barText:SetText("Click here, or press Enter, to type")
    bar:SetScript("OnClick", OpenInput)

    for index = 1, count do
        Panel:Rebuild(index)
        Panel:ApplyState(index)
    end
    LayoutSections()
    return container
end

function Panel:IsOpen()
    return container ~= nil and container:IsShown()
end

---------------------------------------------------------------------
-- The game's chat box
---------------------------------------------------------------------
-- The chat box you type in is put along the bottom of the panels, over the "click here to type" strip. When it opens
-- while the drawer is closed, the drawer slides open so the box is on screen, and slides shut again when the box closes.
local autoOpened = false

local function AttachEditBox(box)
    local frame = Panel:Build()
    box:SetFrameStrata("FULLSCREEN_DIALOG") -- one layer above the drawers, so it is drawn over the panels
    box:Raise()
    box:ClearAllPoints()
    box:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, 2)
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    box:SetHeight(BAR_HEIGHT - 4)
end

-- Puts the box in place and opens the drawer if it is shut. The game's own code runs ActivateChat, which shows the box
-- and then sets its layer back to DIALOG, below the drawers, so this is also run after that function, not only when the
-- box is shown.
local function BoxOpened(box)
    pcall(AttachEditBox, box)
    if ns.Drawers and ns.Drawers:Has("chat") and not Panel:IsOpen() then
        autoOpened = true
        ns.Drawers:ToggleTab("chat")
    end
end

local activateHooked = false

function Panel:HookEditBoxes()
    if not activateHooked then
        local util = _G.ChatFrameUtil
        if util and type(util.ActivateChat) == "function" then
            activateHooked = true
            hooksecurefunc(util, "ActivateChat", function(box) if box and box.gggPanelHook then BoxOpened(box) end end)
        elseif type(_G.ChatEdit_ActivateChat) == "function" then
            activateHooked = true
            hooksecurefunc("ChatEdit_ActivateChat", function(box) if box and box.gggPanelHook then BoxOpened(box) end end)
        end
    end
    for index = 1, NUM_CHAT_WINDOWS or 10 do
        local box = _G["ChatFrame" .. index .. "EditBox"]
        if box and not box.gggPanelHook then
            box.gggPanelHook = true
            box:HookScript("OnShow", BoxOpened)
            box:HookScript("OnHide", function()
                if autoOpened then
                    autoOpened = false
                    if Panel:IsOpen() and ns.Drawers then ns.Drawers:ToggleTab("chat") end
                end
            end)
        end
    end
end
