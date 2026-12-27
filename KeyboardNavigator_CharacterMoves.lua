-- Moving the selection in the character window, and what Enter, Shift+Enter and
-- Delete do with it.
-- An arrow goes to whatever is nearest on screen that way; right past the edge
-- goes to the tabs, left comes back. Past the window's own edges they go to the
-- window beside it.
local ADDON, ns = ...
-- from the files loaded before this one
local Nearest       = ns.Nearest
local Lines         = ns.Lines
local Warn          = ns.Warn
local CharacterOpen = ns.CharacterOpen

local character    = ns.character
local rows         = character.rows
local sets         = character.sets
local weapons      = character.weapons
local isSlot       = character.isSlot
local IsList       = character.IsList
local IsStats      = character.IsStats
local IsChosen     = character.IsChosen
local CanSelect    = character.CanSelect
local RowIndex     = character.RowIndex
local SelectedRow  = character.SelectedRow
local OpenSlot     = character.OpenSlot
local SelectedItem = character.SelectedItem
local HasFlyout    = character.HasFlyout
local Tabs         = character.Tabs
local IsTab        = character.IsTab
local IsOpenTab    = character.IsOpenTab
local Current      = character.Current
local CanUse       = character.CanUse

local LOOK_AHEAD = 2   -- lines kept in view around the selected one; lists fade at their ends

---------------------------------------------------------------- lists

-- For a header that can be folded: whether it is folded now, and the button that
-- changes it. Nil for any other line.
local function Fold(list, line, button)
    local folded
    if StatisticsFrame and list == StatisticsFrame.ScrollBox then
        if not line:GetData().isCategory then return nil end
        folded = line:IsCollapsed()
    elseif IsStats(list) or not line.isHeader then
        return nil
    elseif TokenFrame and list == TokenFrame.ScrollBox then
        folded = not line.isHeaderExpanded
    else
        folded = line.isCollapsed
    end
    return folded or false, button.ToggleCollapseButton or button
end

-- whether choosing a line shows its details to the right of the list
local function HasDetails(list, line)
    if list == ReputationFrame.ScrollBox then return not line.isHeader or line.isHeaderWithRep end
    return (list == SkillsFrame.ScrollBox or (TokenFrame and list == TokenFrame.ScrollBox))
        and not line.isHeader
end

-- scrolls to a line of a list and selects it
local function SelectRow(list, index)
    local lines = Lines(list)
    rows[list] = index
    for _, i in ipairs({ index - LOOK_AHEAD, index + LOOK_AHEAD, index }) do
        if lines[i] then
            list:ScrollToElementData(lines[i],
                ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
        end
    end
    character.selected = list
end

---------------------------------------------------------------- moving

local BACK = { LEFT = "RIGHT", RIGHT = "LEFT", UP = "DOWN", DOWN = "UP" }

-- Returns the button that closes them when you go back towards the slot, or nil.
local function MoveInFlyout(slot, dir)
    local now, list = SelectedItem()
    local to = now and Nearest(now, list, dir)
    if to then
        character.selItem = to
    elseif dir == BACK[slot.flyoutDirection] then
        return slot.popoutButton
    end
    return nil
end

-- Into a list: to the line you were on. The first time that is where it starts,
-- or its last line when coming from below.
local function Enter(target, dir)
    if not IsList(target) then
        character.selected = target
        return
    end
    local lines = Lines(target)
    if dir == "UP" and not rows[target] then rows[target] = #lines end
    SelectRow(target, RowIndex(target, lines))
end

-- the window has two halves: your equipment or a list, and what belongs to it
local function IsRight(frame)
    local x, edge = frame:GetCenter(), CharacterFrame.RightPaneHost:GetLeft()
    return x ~= nil and edge ~= nil and x > edge
end

-- The weapons overlap the ends of the columns beside them, so the way there and
-- back is fixed.
local function Jump(from, dir)
    if dir == "DOWN" and from == CharacterWristSlot then
        return CharacterMainHandSlot
    elseif dir == "DOWN" and from == CharacterTrinket1Slot then
        return CharacterRangedSlot:IsVisible() and CharacterRangedSlot or CharacterSecondaryHandSlot
    elseif dir == "UP" and from == CharacterMainHandSlot then
        return CharacterWristSlot
    elseif dir == "UP" and (tContains(weapons, from) or from == CharacterAmmoSlot) then
        return CharacterTrinket1Slot
    end
    return nil
end

-- the thing in the other half that is nearest in height
local function Across(from, targets)
    local _, y = from:GetCenter()
    local best, bestGap
    for _, target in ipairs(targets) do
        local _, other = target:GetCenter()
        if y and other and IsRight(target) ~= IsRight(from) then
            local gap = math.abs(other - y)
            if not bestGap or gap < bestGap then best, bestGap = target, gap end
        end
    end
    return best
end

-- Where an arrow leads, or nil. Up and down stay in their half; left and right
-- cross over, also when nothing there is at the same height.
local function Neighbour(from, targets, dir)
    if dir == "UP" or dir == "DOWN" then
        local jump = Jump(from, dir)
        if jump then return jump end
        local half = {}
        for _, target in ipairs(targets) do
            if IsRight(target) == IsRight(from) then half[#half + 1] = target end
        end
        return Nearest(from, half, dir)
    end
    local to = Nearest(from, targets, dir)
    if not to and IsRight(from) == (dir == "LEFT") then to = Across(from, targets) end
    return to
end

-- to the window beside this one, once the game has handled the click
local function Leave(dir)
    character.goOn = function() ns.LeaveWindow("character", dir) end
end

-- In the tabs: up and down choose one, left goes back to the page.
local function MoveInTabs(dir)
    if dir == "UP" or dir == "DOWN" then
        character.selected = Nearest(character.selected, Tabs(), dir) or character.selected
    elseif dir == "LEFT" then
        character.selected, character.cameFrom = character.cameFrom, nil
        if IsTab((Current())) then Leave(dir) end   -- nothing to choose on the page
    else
        Leave(dir)
    end
end

-- Within a list. Returns whether the arrow was for the list, and the button the
-- game's secure code has to click: left and right fold a header, and right shows
-- a line's details before going there.
local function MoveInList(list, dir)
    local lines = Lines(list)
    local index = RowIndex(list, lines)
    local line, button = SelectedRow(list)
    if not line then return false end
    if not button then   -- scrolled away: only show it
        SelectRow(list, index)
        return true
    end
    if dir == "UP" or dir == "DOWN" then
        local step = dir == "UP" and -1 or 1
        local to = index + step
        while lines[to] and not CanSelect(list, lines[to]) do to = to + step end
        if not lines[to] then return false end
        SelectRow(list, to)
        return true
    end
    local folded, foldButton = Fold(list, line, button)
    if folded == (dir == "RIGHT") then return true, foldButton end
    if dir == "RIGHT" and HasDetails(list, line)
        and not (IsChosen(list, line) and not CharacterFrame:IsRightPaneCollapsed()) then
        return true, button
    end
    return false
end

-- Arrow key: the first press only shows where you are, the next ones move.
-- Returns the button the game's secure code has to click, or nil.
-- CharacterPressed must follow.
local function MoveInCharacter(dir)
    character.goOn = nil
    if not CharacterOpen() then return nil end
    if not character.active then
        character.active = true
        return nil
    end
    local slot = OpenSlot()
    if slot then return MoveInFlyout(slot, dir) end

    local target, targets = Current()
    if not target then return nil end
    if IsTab(target) then
        MoveInTabs(dir)
        return nil
    end
    local from = target
    if IsList(target) then
        local done, click = MoveInList(target, dir)
        if done then return click end
        local _, button = SelectedRow(target)
        from = button or target
        tDeleteItem(targets, target)
    end

    local to = Neighbour(from, targets, dir)
    if to then
        Enter(to, dir)
    elseif dir == "RIGHT" then
        character.cameFrom = target
        for _, tab in ipairs(Tabs()) do
            if IsOpenTab(tab) then character.selected = tab end
        end
    elseif dir == "LEFT" then
        Leave(dir)
    end
    return nil
end

---------------------------------------------------------------- pressing

-- The tabs can't be clicked by code. The button that opens this window leads back
-- to your equipment, so the game does that itself; the other pages are opened here.
local function PressTab(tab)
    if IsOpenTab(tab) then   -- you are there already
        character.selected, character.cameFrom = character.cameFrom, nil
        return nil
    end
    local toEquipment = tab.frameName == "PaperDollFrame" and CharacterMicroButton:IsEnabled()
    character.goOn = function()
        if not toEquipment then ToggleCharacter(tab.frameName, true) end
        character.selected, character.cameFrom = nil, nil
    end
    return toEquipment and CharacterMicroButton or nil
end

local function PressSlot(slot)
    -- an item to wear, or an enchantment or poison that asks for an item
    if CursorHasItem() or SpellIsTargeting() then return slot end
    if not slot.popoutButton then
        Warn("Choose your ammunition in your bags.")
        return nil
    end
    if not HasFlyout(slot) then
        Warn("You have nothing that fits here.")
        return nil
    end
    return slot.popoutButton
end

local function PressRow(list)
    local line, button = SelectedRow(list)
    if not line then return nil end
    if not button then   -- never unseen
        SelectRow(list, RowIndex(list, Lines(list)))
        return nil
    end
    if IsStats(list) then return nil end   -- only to read
    local folded, foldButton = Fold(list, line, button)
    if folded ~= nil and not line.isHeaderWithRep then return foldButton end
    if list == sets.ScrollBox and IsChosen(list, line) then
        if sets.EquipSet:IsEnabled() then return sets.EquipSet end
        Warn("You are wearing this set already.")
        return nil
    end
    return button
end

-- Enter: the button the game's secure code has to click, or nil.
-- CharacterPressed must follow.
local function PressInCharacter()
    character.goOn = nil
    if not character.active or not CharacterOpen() then return nil end
    if OpenSlot() then return (SelectedItem()) end
    local target = Current()
    if not target then return nil end
    if IsTab(target) then return PressTab(target) end
    if isSlot[target] then return PressSlot(target) end
    if IsList(target) then return PressRow(target) end
    if target:IsObjectType("EditBox") then
        target:SetFocus()
        return nil
    end
    return target
end

-- Shift+Enter: the number of the slot whose item the game has to use, or nil.
local function UseInCharacter()
    if not character.active or not CharacterOpen() or OpenSlot() then return nil end
    local target = Current()
    if not isSlot[target] then
        Warn("Press Enter alone here.")
    elseif not CanUse(target) then
        Warn("There is nothing to use here.")
    else
        return target:GetID()
    end
    return nil
end

-- Delete: the button that deletes the selected equipment set, or nil. The game
-- asks first.
local function DeleteInCharacter()
    character.goOn = nil
    if not character.active or not CharacterOpen() or OpenSlot() then return nil end
    if Current() ~= sets.ScrollBox then
        Warn("Only equipment sets can be deleted here.")
        return nil
    end
    local _, button = SelectedRow(sets.ScrollBox)
    return button and button.DeleteButton
end

-- after the game has handled the click
local function CharacterPressed()
    local after = character.goOn
    character.goOn = nil
    if after then after() end
end

-- shared with the other KeyboardNavigator files
ns.MoveInCharacter   = MoveInCharacter
ns.PressInCharacter  = PressInCharacter
ns.UseInCharacter    = UseInCharacter
ns.DeleteInCharacter = DeleteInCharacter
ns.CharacterPressed  = CharacterPressed
