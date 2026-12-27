-- BossNav's group finder window, beside the game's Looking For Group window: which
-- filter or line is selected, moving the selection, and what Enter does with it.
-- An arrow goes to whatever is nearest on screen that way; down from the filters
-- goes into the list. Left and right past the edge go to the window beside it.
-- BossNav tells what there is in its global BossNavLFG. Without that addon, or with
-- a version that doesn't have it, nothing here does anything.
local ADDON, ns = ...
-- from the files loaded before this one
local Nearest = ns.Nearest
local Warn    = ns.Warn

local SETTLE = 1   -- seconds Enter doesn't invite after someone else took the selected line

local finder           -- BossNavLFG, once it is there
local marker = ns.NewMarker()
local active = false   -- whether an arrow key was pressed since the window opened
local selected         -- a control, or nil to start afresh
local inList = false   -- whether a line is selected instead
local rowName, rowIndex -- who the selected line is about, and where that line was
local settled = 0      -- from when on Enter invites
local cameFrom         -- the control you were on before going into the list
local marked           -- what the frame is on
local tipFor           -- what our tooltip was last shown for
local tipOwner         -- what our tooltip is attached to

local function FinderOpen()
    return finder ~= nil and finder.window:IsVisible()
end

local function IsBox(target)
    return target:IsObjectType("EditBox")
end

---------------------------------------------------------------- what there is

local function Targets()
    local list = {}
    for _, control in ipairs(finder.Controls()) do
        if control:IsVisible() then list[#list + 1] = control end
    end
    return list
end

-- The place of the selected line, or nil while the list is empty. Every search
-- brings new lines, so it stays with the person, not with the place.
local function RowIndex()
    local list = finder.Listings()
    if #list == 0 then return nil end
    for i, entry in ipairs(list) do
        if entry.name == rowName then
            if i ~= rowIndex then
                rowIndex = i
                finder.ScrollTo(i)
            end
            return i
        end
    end
    if rowName then settled = GetTime() + SETTLE end   -- they are gone
    rowIndex = math.min(rowIndex or 1, #list)
    rowName = list[rowIndex].name
    finder.ScrollTo(rowIndex)
    return rowIndex
end

local function SelectRow(index)
    rowIndex, rowName = index, finder.Listings()[index].name
    settled = 0
    inList, selected = true, nil
    finder.ScrollTo(index)
end

local function SelectControl(control)
    inList, selected = false, control
end

-- Makes sure that something is selected which is still there. The window starts on
-- the list; when that is empty, on Reload.
local function Check()
    if inList and not RowIndex() then inList = false end
    if inList then return end
    if selected and selected:IsVisible() then return end
    local index = RowIndex()
    if index then
        SelectRow(index)
    else
        SelectControl(finder.reload:IsVisible() and finder.reload or Targets()[1])
    end
end

---------------------------------------------------------------- showing it

local function HideFinderTip()
    if tipOwner and GameTooltip:IsOwned(tipOwner) then GameTooltip:Hide() end
    tipOwner, tipFor = nil, nil
end

local function ShowFinderTip(target)
    HideFinderTip()
    tipFor = target
    if inList then return end
    if IsBox(target) then
        if target:HasFocus() then return end   -- you are typing already
        tipOwner = marker
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText("Enter: type a level")
        GameTooltip:Show()
    elseif target ~= finder.reload and target:GetScript("OnEnter") then
        tipOwner = target
        target:GetScript("OnEnter")(target)   -- the name of a class
    end
end

local function HideFinderMarker()
    HideFinderTip()
    marker:Hide()
    marked = nil
end

-- Puts the frame on whatever is selected. This runs many times a second, so it
-- only touches what changed.
local function RefreshFinder()
    if not active or not FinderOpen() then
        HideFinderMarker()
        return
    end
    Check()
    local target = selected
    if inList then target = finder.Line(rowIndex) end
    if not target then   -- scrolled out of view with the mouse wheel
        HideFinderMarker()
        return
    end
    if target ~= marked or not marker:IsVisible() then
        marker:PutOn(target, IsBox(target) and -5 or 0)   -- its border sticks out
        marked = target
    end
    if tipFor ~= target then
        ShowFinderTip(target)
    elseif IsBox(target) and target:HasFocus() and tipOwner then
        ShowFinderTip(target)   -- only hides it
    end
end

local function ForgetFinder()
    active, selected, inList, cameFrom = false, nil, false, nil
    rowName, rowIndex, settled = nil, nil, 0
    HideFinderMarker()
end

---------------------------------------------------------------- moving

local function MoveInList(dir)
    if dir == "LEFT" or dir == "RIGHT" then return false end
    local line = finder.Line(rowIndex)
    if not line then   -- scrolled away: only show it
        finder.ScrollTo(rowIndex)
        return true
    end
    local to = rowIndex + (dir == "UP" and -1 or 1)
    if finder.Listings()[to] then
        SelectRow(to)
    elseif dir == "UP" then
        local control = cameFrom and cameFrom:IsVisible() and cameFrom or Nearest(line, Targets(), "UP")
        if control then SelectControl(control) end
    end
    return true
end

-- Arrow key: the first press only shows where you are, the next ones move.
-- Returns false when there is nothing further that way in this window.
local function MoveInFinder(dir)
    if not FinderOpen() then return true end
    if not active then
        active = true
        return true
    end
    Check()
    if inList then return MoveInList(dir) end
    if not selected then return dir == "UP" or dir == "DOWN" end
    local to = Nearest(selected, Targets(), dir)
    if to then
        SelectControl(to)
        return true
    end
    local index = dir == "DOWN" and RowIndex()
    if index then
        cameFrom = selected
        SelectRow(index)
    end
    return dir == "UP" or dir == "DOWN"
end

---------------------------------------------------------------- pressing

local function PressLine()
    local entry = finder.Listings()[rowIndex]
    local line, invite = finder.Line(rowIndex)
    if not line then   -- never unseen
        finder.ScrollTo(rowIndex)
    elseif GetTime() < settled then
        Warn("The list just changed. Press Enter again to invite " .. entry.name .. ".")
    elseif not invite:IsShown() then
        Warn("That's a group. You can write to it in the game's window.")
    elseif not invite:IsEnabled() then
        Warn(entry.name .. " is already invited.")
    else
        return invite
    end
    return nil
end

-- Enter. Returns the button the game's secure code has to click, or nil.
local function PressInFinder()
    if not active or not FinderOpen() then return nil end
    Check()
    if inList then return PressLine() end
    local target = selected
    if not target then return nil end
    if IsBox(target) then
        target:SetFocus()
        return nil
    end
    -- Reload only passes the click on to the game's own button
    if target == finder.reload then target = target:GetAttribute("clickbutton") end
    if target and not target:IsEnabled() then
        Warn("Still searching.")
        return nil
    end
    return target
end

---------------------------------------------------------------- typing

-- While you type, the box has all keys. Up and down leave it; Enter is done typing.
local hooked = {}
local function HookBoxes()
    for _, box in ipairs(finder.Controls()) do
        if IsBox(box) and not hooked[box] then
            hooked[box] = true
            box:HookScript("OnEditFocusGained", function()
                if not FinderOpen() then return end
                SelectControl(box)
                if active and not ns.finding then ns.GoToWindow("finder") end   -- you clicked in it
            end)
            box:HookScript("OnArrowPressed", function(_, key)
                if not ns.finding or (key ~= "UP" and key ~= "DOWN") then return end
                box:ClearFocus()
                active = true
                MoveInFinder(key)
                ns.UpdateFinderKeys()
            end)
        end
    end
end

-- once, when BossNav has loaded; returns its window, or nil if it has none for us
local function SetUpFinder()
    finder = BossNavLFG
    return finder and finder.window
end

-- shared with the other KeyboardNavigator files
ns.FinderOpen       = FinderOpen
ns.FinderActive     = function() return active end
ns.SetUpFinder      = SetUpFinder
ns.HookFinderBoxes  = HookBoxes
ns.ForgetFinder     = ForgetFinder
ns.RefreshFinder    = RefreshFinder
ns.HideFinderMarker = HideFinderMarker
ns.MoveInFinder     = MoveInFinder
ns.PressInFinder    = PressInFinder
