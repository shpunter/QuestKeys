-- Moving the selection in the Looking For Group window. An arrow goes to whatever is
-- nearest on screen that way; right past the page's edge goes to the tabs, left comes
-- back. Past the window's own edges they go to the window beside it.
local ADDON, ns = ...
-- from the files loaded before this one
local Nearest    = ns.Nearest
local Lines      = ns.Lines
local OpenMenu   = ns.OpenMenu
local GroupsOpen = ns.GroupsOpen

local groups      = ns.groups
local rows        = groups.rows
local isList      = groups.isList
local tabButton   = groups.tabButton
local RowIndex    = groups.RowIndex
local SelectedRow = groups.SelectedRow
local Fold        = groups.Fold
local Tabs        = groups.Tabs
local IsOpenTab   = groups.IsOpenTab
local Current     = groups.Current
local Touch       = groups.Touch

local PATIENCE = 3   -- seconds an empty list stays selected while its lines may come

-- scrolls to a line of a list and selects it
local function SelectRow(list, index)
    local lines = Lines(list)
    rows[list] = index
    if lines[index] then
        list:ScrollToElementData(lines[index],
            ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    end
    groups.selected = list
end

-- Into a list: to the line you were on. The first time that is where it starts,
-- or its last line when coming from below.
local function Enter(target, dir)
    if not isList[target] then
        groups.selected = target
        return
    end
    local lines = Lines(target)
    local last = dir == "UP" and not rows[target] and #lines
    SelectRow(target, last or RowIndex(target, lines) or 1)
end

-- to a list whose lines are on their way
local function AwaitLines(list)
    rows[list] = nil
    groups.selected, groups.waitUntil = list, GetTime() + PATIENCE
end

-- to the window beside this one, once the game has handled the click
local function Leave(dir)
    groups.goOn = function() ns.LeaveWindow("groups", dir) end
end

-- In the tabs: up and down choose one, left goes back to the page.
local function MoveInTabs(dir)
    if dir == "UP" or dir == "DOWN" then
        groups.selected = Nearest(groups.selected, Tabs(), dir) or groups.selected
    elseif dir == "LEFT" then
        groups.selected, groups.cameFrom = groups.cameFrom, nil
        if tabButton[(Current())] then Leave(dir) end   -- the page is empty
    else
        Leave(dir)
    end
end

-- Arrow key: the first press only shows where you are, the next ones move.
-- Returns the button the game's secure code has to click, or nil: left and right
-- fold a header in a list. GroupsMoved must follow.
local function MoveInGroups(dir)
    groups.goOn = nil
    if not GroupsOpen() then return nil end
    Touch()
    if not groups.active then
        groups.active = true
        return nil
    end
    local menu, depth = OpenMenu()
    if menu then
        ns.MoveInMenu(menu, depth, dir)
        return nil
    end

    local target, targets = Current()
    if tabButton[target] then
        MoveInTabs(dir)
        return nil
    end
    local from = target
    if isList[target] then
        local lines = Lines(target)
        local index = RowIndex(target, lines)
        local line, button = SelectedRow(target)
        if line and not button then   -- scrolled away: only show it
            SelectRow(target, index)
            return nil
        elseif line and (dir == "UP" or dir == "DOWN") then
            local to = index + (dir == "UP" and -1 or 1)
            if lines[to] then
                SelectRow(target, to)
                return nil
            end
        elseif line then
            local folded, foldButton = Fold(target, line, button)
            if folded == (dir == "RIGHT") then return foldButton end
        end
        from = button or target
        tDeleteItem(targets, target)
    end

    local to = Nearest(from, targets, dir)
    if to then
        Enter(to, dir)
    elseif dir == "RIGHT" then
        groups.cameFrom = target
        for _, tab in ipairs(Tabs()) do
            if IsOpenTab(tab) then groups.selected = tab end
        end
    elseif dir == "LEFT" then
        Leave(dir)
    end
    return nil
end

-- shared with the other KeyboardNavigator_Group files
groups.SelectRow  = SelectRow
groups.AwaitLines = AwaitLines

-- shared with the other KeyboardNavigator files
ns.MoveInGroups = MoveInGroups
