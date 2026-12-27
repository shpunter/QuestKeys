-- The character window: your equipment, the items that fit a slot, the pages to
-- the right of it (stats, equipment sets, titles, pet), the other pages of the
-- window (reputation, skills, PvP, currency, statistics) and the tabs down its
-- right side. Which of these is selected, moving the selection, and what Enter,
-- Shift+Enter and Delete do with it.
-- An arrow goes to whatever is nearest on screen that way; right past the edge
-- goes to the tabs, left comes back. Past the window's own edges they go to the
-- window beside it. A list counts as one thing, with a selected line of its own. The items that fit a slot lie on top: then only they count.
-- The slots' own mouse-over is not called here: it would leave addon data in the
-- game's code and change the cursor.
local ADDON, ns = ...
-- from the files loaded before this one
local InView  = ns.InView
local Nearest = ns.Nearest
local Warn    = ns.Warn

local LOOK_AHEAD = 2   -- lines kept in view around the selected one; lists fade at their ends

local marker = ns.NewMarker()
local active = false   -- whether an arrow key was pressed since the window opened
local selected         -- slot, button, tab or list, or nil to start afresh on this page
local cameFrom         -- what was selected before going to the tabs
local selItem          -- selected button among the items that fit a slot
local rows = {}        -- list -> place of its selected line
local goOn             -- what to do after the game has handled the click, or nil
local marked           -- what the frame is on
local tipFor, tipState -- what our tooltip was last shown for
local tipOwner         -- what our tooltip is attached to

local sets     = PaperDollFrame.EquipmentManagerPane
local titles   = PaperDollFrame.TitleManagerPane
local stats    = CharacterStatsPaneScrollBox.ScrollBox
local petStats = CharacterStatsPanePetScrollBox.ScrollBox
local toggle   = CharacterFrame.RightPaneToggleButton
local gear, weapons = PaperDollItemsFrame.EquipmentSlots, PaperDollItemsFrame.WeaponSlots

local isSlot = { [CharacterAmmoSlot] = true }
for _, slot in ipairs(gear) do isSlot[slot] = true end
for _, slot in ipairs(weapons) do isSlot[slot] = true end

local function CharacterOpen()
    return CharacterFrame:IsVisible()
end

---------------------------------------------------------------- lists

-- All lists in the window; the last two belong to other parts of the game's
-- code. A list is known by the part of it that scrolls.
local function Lists()
    local list = { stats, petStats, sets.ScrollBox, titles.ScrollBox,
        ReputationFrame.ScrollBox, SkillsFrame.ScrollBox }
    if TokenFrame then list[#list + 1] = TokenFrame.ScrollBox end
    if StatisticsFrame then list[#list + 1] = StatisticsFrame.ScrollBox end
    return list
end

local function IsList(target)
    return tContains(Lists(), target)
end

local function IsStats(list)
    return list == stats or list == petStats
end

-- the lines of a list from top to bottom, without what is folded away
local function Lines(list)
    local lines = {}
    if not list:HasDataProvider() then return lines end
    for _, line in list:GetDataProvider():Enumerate(nil, nil, TreeDataProviderConstants.ExcludeCollapsed) do
        lines[#lines + 1] = line
    end
    return lines
end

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

-- whether a line is the one the game has chosen
local function IsChosen(list, line)
    if list == sets.ScrollBox then
        return sets.selectedSetID ~= nil and sets.equipmentSetIDs[line.index] == sets.selectedSetID
    elseif list == titles.ScrollBox then
        return line.playerTitle.id == titles.selected
    elseif list == ReputationFrame.ScrollBox then
        return line.factionIndex == C_Reputation.GetSelectedFaction()
    elseif list == SkillsFrame.ScrollBox then
        return line.skillIndex == C_SkillInfo.GetSelectedSkill()
    elseif TokenFrame and list == TokenFrame.ScrollBox then
        return line.currencyIndex == TokenFrame.selectedID
    end
    return false
end

-- whether choosing a line shows its details to the right of the list
local function HasDetails(list, line)
    if list == ReputationFrame.ScrollBox then return not line.isHeader or line.isHeaderWithRep end
    return (list == SkillsFrame.ScrollBox or (TokenFrame and list == TokenFrame.ScrollBox))
        and not line.isHeader
end

-- the headers between the stats say nothing
local function CanSelect(list, line)
    return not (IsStats(list) and line.isHeader)
end

-- Place of a list's selected line, or nil while the list is empty. It starts on
-- the chosen line if there is one.
local function RowIndex(list, lines)
    local row = rows[list]
    if not row then
        for i, line in ipairs(lines) do
            if IsChosen(list, line) then row = i end
        end
    end
    row = math.min(row or 1, #lines)
    for i = math.max(row, 1), #lines do
        if CanSelect(list, lines[i]) then return i end
    end
    for i = row, 1, -1 do
        if CanSelect(list, lines[i]) then return i end
    end
    return nil
end

-- the selected line's data and its button; no button while scrolled out of view
local function SelectedRow(list)
    local lines = Lines(list)
    local index = RowIndex(list, lines)
    if not index then return nil end
    local button = list:FindFrame(lines[index])
    return lines[index], InView(list, button) and button or nil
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
    selected = list
end

---------------------------------------------------------------- the items that fit a slot

-- The slot whose items are open, or nil. The game also opens them while you hold
-- Alt over a slot; those are for the mouse.
local function OpenSlot()
    local slot = EquipmentFlyoutFrame:IsVisible() and EquipmentFlyoutFrame.button
    if slot and isSlot[slot] and slot.popoutButton and slot.popoutButton.flyoutLocked then
        return slot
    end
    selItem = nil
    return nil
end

local function IsItem(button)
    return button.location ~= nil and button.location < EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION
end

-- the items, and the buttons that turn the page when there are many
local function FlyoutButtons()
    local list = {}
    for _, button in ipairs(EquipmentFlyoutFrame.buttons) do
        if button:IsVisible() then list[#list + 1] = button end
    end
    local pages = EquipmentFlyoutFrame.NavigationFrame
    for _, button in ipairs({ pages.PrevButton, pages.NextButton }) do
        if button:IsVisible() and button:IsEnabled() then list[#list + 1] = button end
    end
    return list
end

-- The selected one and all of them. It starts on the first item, not on the
-- button that puts what you wear in your bags.
local function SelectedItem()
    local list = FlyoutButtons()
    if not (selItem and tContains(list, selItem)) then
        selItem = list[1]
        for _, button in ipairs(list) do
            if IsItem(button) then
                selItem = button
                break
            end
        end
    end
    return selItem, list
end

local BACK = { LEFT = "RIGHT", RIGHT = "LEFT", UP = "DOWN", DOWN = "UP" }

-- Returns the button that closes them when you go back towards the slot, or nil.
local function MoveInFlyout(slot, dir)
    local now, list = SelectedItem()
    local to = now and Nearest(now, list, dir)
    if to then
        selItem = to
    elseif dir == BACK[slot.flyoutDirection] then
        return slot.popoutButton
    end
    return nil
end

-- whether the game has anything to show for a slot
local function HasFlyout(slot)
    if GetInventoryItemTexture("player", slot:GetID()) then return true end
    if sets:IsShown() and (sets.selectedSetID or GearManagerPopupFrame:IsShown()) then return true end
    local items = {}
    GetInventoryItemsForSlot(slot:GetID(), items)
    return next(items) ~= nil
end

---------------------------------------------------------------- what there is

local function Tabs()
    local list = {}
    for _, tab in ipairs(CharacterFrame.ModeTabs.Tabs) do
        if tab:IsVisible() then list[#list + 1] = tab end
    end
    return list
end

local function IsTab(target)
    return tContains(CharacterFrame.ModeTabs.Tabs, target)
end

local function IsOpenTab(tab)
    return tab.frameName == CharacterFrame.activeSubframe
end

-- everything that can be selected on the page, without the tabs
local function Targets()
    local list = {}
    local function Add(target)
        if target and target:IsVisible() and (not target.IsEnabled or target:IsEnabled()) then
            list[#list + 1] = target
        end
    end
    local function AddAll(targets)
        for _, target in ipairs(targets) do Add(target) end
    end
    if GearManagerPopupFrame:IsVisible() then   -- naming a set
        local box = GearManagerPopupFrame.BorderBox
        AddAll({ box.IconSelectorEditBox, box.OkayButton, box.CancelButton })
        return list
    end
    Add(toggle)
    AddAll(gear)
    AddAll(weapons)
    Add(CharacterAmmoSlot)
    AddAll(PaperDollSidebarTabs.Tabs)
    AddAll({ sets.NewSet, sets.EquipSet, sets.SaveSet })
    local faction = ReputationFrame.ReputationDetailFrame
    AddAll({ faction.AtWarCheckbox, faction.MakeInactiveCheckbox, faction.WatchFactionCheckbox,
        faction.ViewRenownButton })
    if TokenFrame then
        local currency = TokenFrame.DetailFrame
        AddAll({ currency.InactiveCheckbox, currency.BackpackCheckbox,
            currency.CurrencyTransferToggleButton })
    end
    for _, scroll in ipairs(Lists()) do
        if scroll:IsVisible() and RowIndex(scroll, Lines(scroll)) then list[#list + 1] = scroll end
    end
    return list
end

-- where a page starts; one with nothing to choose starts in the tabs
local function Start(targets)
    if GearManagerPopupFrame:IsVisible() then return targets[1] end
    if tContains(targets, CharacterHeadSlot) then return CharacterHeadSlot end
    for _, target in ipairs(targets) do
        if IsList(target) then return target end
    end
    for _, tab in ipairs(Tabs()) do
        if IsOpenTab(tab) then return tab end
    end
    return targets[1]
end

-- What is selected and everything else there is. When the selected thing is
-- gone, because another page opened, the selection starts afresh.
local function Current()
    local targets = Targets()
    if selected and not tContains(targets, selected)
        and not (IsTab(selected) and selected:IsVisible()) then
        selected = nil
    end
    if not selected then selected = Start(targets) end
    return selected, targets
end

---------------------------------------------------------------- showing it

local function HideCharacterTip()
    if tipOwner == marker then
        if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    elseif tipOwner then
        local leave = tipOwner:GetScript("OnLeave")
        if leave then leave(tipOwner) end
    end
    tipOwner, tipFor, tipState = nil, nil, nil
end

-- whether using what you wear in a slot does anything
local function CanUse(slot)
    local item = GetInventoryItemID("player", slot:GetID())
    return item ~= nil and C_Item.GetItemSpell(item) ~= nil
end

-- what can change about a selected thing so that it needs another tooltip
local function TipState(target)
    if isSlot[target] then return GetInventoryItemLink("player", target:GetID()) end
    if target == selItem then return target.location end
    return target.tooltipText
end

local SPECIAL_TEXT = {
    [EQUIPMENTFLYOUT_PLACEINBAGS_LOCATION]  = EQUIPMENT_MANAGER_PLACE_IN_BAGS,
    [EQUIPMENTFLYOUT_IGNORESLOT_LOCATION]   = EQUIPMENT_MANAGER_IGNORE_SLOT,
    [EQUIPMENTFLYOUT_UNIGNORESLOT_LOCATION] = EQUIPMENT_MANAGER_UNIGNORE_SLOT,
}

local function Hint(text)
    GameTooltip:AddLine(GREEN_FONT_COLOR:WrapTextInColorCode(text))
end

-- "line" is the selected line when the target is a list, and "button" its button
local function ShowCharacterTip(target, line, button)
    HideCharacterTip()
    tipFor, tipState = line or target, TipState(target)
    local isSet = target == sets.ScrollBox
    if not (isSlot[target] or target == selItem or IsTab(target) or isSet) then
        local enter = button:GetScript("OnEnter")
        if enter then
            tipOwner = button
            enter(button)
        end
        return
    end
    tipOwner = marker
    GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
    if isSlot[target] then
        ItemUtil.DisplayEquipSlotTooltip(marker, GameTooltip, target:GetID(), true, target.checkRelic)
        if target.popoutButton and HasFlyout(target) then Hint("Enter shows what fits here") end
        if CanUse(target) then Hint("Shift+Enter uses it") end
    elseif target == selItem then
        if IsItem(target) then
            if not target.setTooltip then return end   -- not loaded yet
            target.setTooltip()
            GameTooltip_ShowCompareItem(GameTooltip)
        else
            local page = target == EquipmentFlyoutFrame.NavigationFrame.PrevButton and PREVIOUS or NEXT
            GameTooltip:SetText(SPECIAL_TEXT[target.location or 0] or page, 1, 1, 1)
        end
    elseif isSet then
        GameTooltip:SetEquipmentSet(sets.equipmentSetIDs[line.index])
        Hint(IsChosen(target, line) and "Enter puts it on" or "Enter chooses it")
        Hint("Delete deletes it")
    else
        GameTooltip:SetText(target.tooltipText or "")
    end
    GameTooltip:Show()
end

local function HideCharacterMarker()
    HideCharacterTip()
    marker:Hide()
    marked = nil
end

-- Puts the frame on whatever is selected. This runs many times a second, so it
-- only touches what changed. "moved" is whether a key was pressed; otherwise a
-- tooltip the mouse opened is left alone.
local function RefreshCharacter(moved)
    if not active or not CharacterOpen() then
        HideCharacterMarker()
        return
    end
    local target
    if OpenSlot() then
        target = SelectedItem()
    else
        target = Current()
    end
    local button, line = target, nil
    if target and IsList(target) then line, button = SelectedRow(target) end
    if not button then
        HideCharacterMarker()
        return
    end
    if button ~= marked or not marker:IsVisible() then
        marker:PutOn(button)
        if line then
            -- the list cuts off what sticks out, and hands its buttons to other lines
            marker:SetParent(target:GetParent())
            marker:SetFrameStrata(button:GetFrameStrata())   -- some lists lie above their page
            marker:SetFrameLevel(button:GetFrameLevel() + 10)
        end
        marked = button
    end
    local free = not GameTooltip:IsShown() or (tipOwner and GameTooltip:IsOwned(tipOwner))
    if moved or (free and (tipFor ~= (line or target) or tipState ~= TipState(target))) then
        ShowCharacterTip(target, line, button)
    end
end

local function ForgetCharacter()
    active, selected, cameFrom, selItem, goOn = false, nil, nil, nil, nil
    rows = {}
    HideCharacterMarker()
end

---------------------------------------------------------------- moving

-- Into a list: to the line you were on. The first time that is where it starts,
-- or its last line when coming from below.
local function Enter(target, dir)
    if not IsList(target) then
        selected = target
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
    goOn = function() ns.LeaveWindow("character", dir) end
end

-- In the tabs: up and down choose one, left goes back to the page.
local function MoveInTabs(dir)
    if dir == "UP" or dir == "DOWN" then
        selected = Nearest(selected, Tabs(), dir) or selected
    elseif dir == "LEFT" then
        selected, cameFrom = cameFrom, nil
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
    goOn = nil
    if not CharacterOpen() then return nil end
    if not active then
        active = true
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
        cameFrom = target
        for _, tab in ipairs(Tabs()) do
            if IsOpenTab(tab) then selected = tab end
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
        selected, cameFrom = cameFrom, nil
        return nil
    end
    local toEquipment = tab.frameName == "PaperDollFrame" and CharacterMicroButton:IsEnabled()
    goOn = function()
        if not toEquipment then ToggleCharacter(tab.frameName, true) end
        selected, cameFrom = nil, nil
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
    goOn = nil
    if not active or not CharacterOpen() then return nil end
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
    if not active or not CharacterOpen() or OpenSlot() then return nil end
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
    goOn = nil
    if not active or not CharacterOpen() or OpenSlot() then return nil end
    if Current() ~= sets.ScrollBox then
        Warn("Only equipment sets can be deleted here.")
        return nil
    end
    local _, button = SelectedRow(sets.ScrollBox)
    return button and button.DeleteButton
end

-- after the game has handled the click
local function CharacterPressed()
    local after = goOn
    goOn = nil
    if after then after() end
end

-- shared with the other KeyboardNavigator files
ns.CharacterOpen       = CharacterOpen
ns.CharacterActive     = function() return active end
ns.ForgetCharacter     = ForgetCharacter
ns.RefreshCharacter    = RefreshCharacter
ns.HideCharacterMarker = HideCharacterMarker
ns.MoveInCharacter     = MoveInCharacter
ns.PressInCharacter    = PressInCharacter
ns.UseInCharacter      = UseInCharacter
ns.DeleteInCharacter   = DeleteInCharacter
ns.CharacterPressed    = CharacterPressed
