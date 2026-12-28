-- Auction Magic's lists of what you put up for auction and what you bought. Up and down
-- go through the lines; above the first and below the last one are the tabs, where left
-- and right pick one and Enter opens it. Left and right past the edge go to the window
-- beside it. Beside the auction house the window opens by itself, right above it: up past
-- the top of the auction house leads here, down from the tabs goes back.
-- While the auction house is open, Enter on something still up for auction cancels it.
-- Opened with its button or /amposted it has the keys at once, on its open tab, and lies over the auction
-- house, so nothing there can be selected until it closes.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton
local InView    = ns.InView
local TipLost   = ns.TipLost

local PRESS
local marker = ns.NewMarker()
local window            -- Auction Magic makes it when it is first opened
local tab               -- number of the selected tab, or nil while a line is selected
local row = 1           -- place of the selected line
local selected          -- its record
local opened = false    -- whether you opened it yourself
local marked            -- what the frame is on
local tipFor            -- the record our tooltip was last shown for

---------------------------------------------------------------- what is selected

local function PostedOpen()
    return window ~= nil and window:IsVisible()
end

local function Count()
    return window.ScrollBox:GetDataProviderSize()
end

local function OpenTab()
    return PanelTemplates_GetSelectedTab(window) or 1
end

-- Lines come and go, and an empty list has none. The list is also sorted again as prices
-- come in: the selection stays on its record then, so that Enter never cancels another.
-- One that is over left for the end of the list: the next line takes its place.
local function Check()
    if Count() == 0 then tab = tab or OpenTab() end
    if not tab and selected and not selected.state and window.ScrollBox:FindElementData(row) ~= selected then
        row = window.ScrollBox:FindElementDataIndexByPredicate(function(record)
            return record == selected
        end) or row
    end
    row = math.max(1, math.min(row, Count()))
    selected = not tab and window.ScrollBox:FindElementData(row) or nil
end

-- the selected line's record, and its button if it is in view
local function SelectedLine()
    local record = window.ScrollBox:FindElementData(row)
    local button = record and window.ScrollBox:FindFrame(record)
    return record, InView(window.ScrollBox, button) and button or nil
end

---------------------------------------------------------------- showing it

local function HideTip()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    tipFor = nil
end

local function HidePostedMarker()
    HideTip()
    marker:Hide()
    marked = nil
end

-- "moved" is whether a key was pressed; otherwise a tooltip the mouse opened is left alone
local function RefreshPosted(moved)
    if not PostedOpen() then return HidePostedMarker() end
    Check()
    local record, button
    if tab then button = window.TabButtons[tab] else record, button = SelectedLine() end
    if not button then return HidePostedMarker() end
    if button ~= marked or not marker:IsShown() then
        marker:PutOn(button)
        if record then marker:SetParent(window.ScrollBox) end   -- its buttons go to other lines
        marker:SetFrameLevel(button:GetFrameLevel() + 10)
        marked = button
    end
    if not record then return HideTip() end
    local lost = TipLost()
    if moved or (lost or GameTooltip:IsOwned(marker)) and tipFor ~= record or lost and tipFor then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        window.ShowRecord(record)
        tipFor = record
    end
end

---------------------------------------------------------------- moving and pressing

local function SelectLine(index)
    tab, row, selected = nil, index, nil
    window.ScrollBox:ScrollToElementDataIndex(index,
        ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
end

-- Arrow key. False when there is nothing further that way.
local function MoveInPosted(dir)
    Check()
    local step = (dir == "UP" or dir == "LEFT") and -1 or 1
    if dir == "LEFT" or dir == "RIGHT" then
        if not (tab and window.TabButtons[tab + step]) then return false end
        tab = tab + step
    elseif tab then
        if dir == "DOWN" or Count() == 0 then return false end
        SelectLine(row)
    elseif not select(2, SelectedLine()) then   -- scrolled away: only show it
        SelectLine(row)
    elseif row + step >= 1 and row + step <= Count() then
        SelectLine(row + step)
    else
        if ns.repeating then return true end    -- a held key stops at the end of the list
        tab = OpenTab()
    end
    RefreshPosted(true)
    return true
end

-- can Enter do something with the lines shown?
local function LinesPress()
    return ns.AuctionOpen() and window.RowsClickable ~= nil and window.RowsClickable()
end

local function PressLine()
    if ns.repeating or not LinesPress() then return end    -- one auction for each press
    Check()
    local record, button = SelectedLine()
    if button then
        button:Click()
    elseif record then   -- never unseen
        SelectLine(row)
        RefreshPosted(true)
    end
end

local function PressInPosted()
    if not PostedOpen() then return end
    if not tab then return PressLine() end
    local button = window.TabButtons[tab]
    if not button or not button:IsEnabled() then return end   -- the open one is switched off
    button:Click()
    row = 1
    RefreshPosted(true)
end

---------------------------------------------------------------- the keys

local keys = ns.NewWindowKeys("posted", {
    bind = function(Bind)
        if tab or LinesPress() then Bind("ENTER", PRESS) end
    end,
    refresh = function() RefreshPosted(false) end,
    hide = HidePostedMarker,
    lookAgain = 0.05,   -- seconds
})

ns.AddWindow("posted", {
    quiet = true,   -- the auction house opens it and comes first
    isOpen = PostedOpen,
    frames = function() return { window } end,
    arrive = function(dir)
        if dir == "UP" then tab = OpenTab() end   -- they are the nearest from below
        RefreshPosted(true)
    end,
})

PRESS = KeyButton("KeyNavButtonPostedPress", PressInPosted)
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonPosted" .. dir, function()
        if not PostedOpen() then return end
        if MoveInPosted(dir) then
            keys.Update()   -- Enter doesn't work on every line
        elseif opened and ns.AuctionOpen() then
            return          -- it covers the auction house
        elseif dir == "DOWN" then
            if not ns.repeating then ns.GoToWindow("auction", dir) end
        else
            ns.LeaveWindow("posted", dir)
        end
    end)
end

-- Auction Magic says so each time it opens the window or makes it full size. "asked":
-- because you wanted it, not because the auction house opened.
EventRegistry:RegisterCallback("AuctionMagic.PostedOpened", function(_, frame, asked)
    if not frame.TabButtons then return end
    if not window then
        window = frame
        window:HookScript("OnHide", function()
            tab, row, selected, opened = nil, 1, nil, false
            HidePostedMarker()
            ns.UpdateBagKeys()   -- this updates all windows
        end)
    end
    opened = asked
    if asked then
        tab, row = OpenTab(), 1
        ns.GoToWindow("posted")
    end
    ns.UpdateBagKeys()
end, "KeyboardNavigatorPosted")
