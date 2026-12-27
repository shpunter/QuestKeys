-- The character window: your equipment, the items that fit a slot, the pages to
-- the right of it (stats, equipment sets, titles, pet), the other pages of the
-- window (reputation, skills, PvP, currency, statistics) and the tabs down its
-- right side. What there is, which of these is selected, and showing it. A list
-- counts as one thing, with a selected line of its own. The items that fit a slot
-- lie on top: then only they count. KeyboardNavigator_CharacterMoves.lua moves the
-- selection and presses it.
-- The slots' own mouse-over is not called here: it would leave addon data in the
-- game's code and change the cursor.
local ADDON, ns = ...
-- from the files loaded before this one
local Lines = ns.Lines

local marker = ns.NewMarker()
local marked           -- what the frame is on
local tipFor, tipState -- what our tooltip was last shown for
local tipOwner         -- what our tooltip is attached to

local rows = {}        -- list -> place of its selected line

local sets     = PaperDollFrame.EquipmentManagerPane
local titles   = PaperDollFrame.TitleManagerPane
local stats    = CharacterStatsPaneScrollBox.ScrollBox
local petStats = CharacterStatsPanePetScrollBox.ScrollBox
local toggle   = CharacterFrame.RightPaneToggleButton
local gear, weapons = PaperDollItemsFrame.EquipmentSlots, PaperDollItemsFrame.WeaponSlots

local isSlot = { [CharacterAmmoSlot] = true }
for _, slot in ipairs(gear) do isSlot[slot] = true end
for _, slot in ipairs(weapons) do isSlot[slot] = true end

-- what both character files work on
local character = {
    active = false,   -- whether an arrow key was pressed since the window opened
    selected = nil,   -- slot, button, tab or list, or nil to start afresh on this page
    cameFrom = nil,   -- what was selected before going to the tabs
    selItem = nil,    -- selected button among the items that fit a slot
    goOn = nil,       -- what to do after the game has handled the click, or nil
    rows = rows,
    sets = sets,
    weapons = weapons,
    isSlot = isSlot,
}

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

local function SelectedRow(list)
    return ns.SelectedRow(list, RowIndex)
end

---------------------------------------------------------------- the items that fit a slot

-- The slot whose items are open, or nil. The game also opens them while you hold
-- Alt over a slot; those are for the mouse.
local function OpenSlot()
    local slot = EquipmentFlyoutFrame:IsVisible() and EquipmentFlyoutFrame.button
    if slot and isSlot[slot] and slot.popoutButton and slot.popoutButton.flyoutLocked then
        return slot
    end
    character.selItem = nil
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
    if not (character.selItem and tContains(list, character.selItem)) then
        character.selItem = list[1]
        for _, button in ipairs(list) do
            if IsItem(button) then
                character.selItem = button
                break
            end
        end
    end
    return character.selItem, list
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
    if character.selected and not tContains(targets, character.selected)
        and not (IsTab(character.selected) and character.selected:IsVisible()) then
        character.selected = nil
    end
    if not character.selected then character.selected = Start(targets) end
    return character.selected, targets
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
    if target == character.selItem then return target.location end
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
    if not (isSlot[target] or target == character.selItem or IsTab(target) or isSet) then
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
    elseif target == character.selItem then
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
    if not character.active or not CharacterOpen() then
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
    character.active, character.selected, character.cameFrom, character.selItem, character.goOn = false, nil, nil, nil, nil
    wipe(rows)
    HideCharacterMarker()
end

-- for KeyboardNavigator_CharacterMoves.lua
ns.character = character
character.IsList       = IsList
character.IsStats      = IsStats
character.IsChosen     = IsChosen
character.CanSelect    = CanSelect
character.RowIndex     = RowIndex
character.SelectedRow  = SelectedRow
character.OpenSlot     = OpenSlot
character.SelectedItem = SelectedItem
character.HasFlyout    = HasFlyout
character.Tabs         = Tabs
character.IsTab        = IsTab
character.IsOpenTab    = IsOpenTab
character.Current      = Current
character.CanUse       = CanUse

-- shared with the other KeyboardNavigator files
ns.CharacterOpen       = CharacterOpen
ns.CharacterActive     = function() return character.active end
ns.ForgetCharacter     = ForgetCharacter
ns.RefreshCharacter    = RefreshCharacter
ns.HideCharacterMarker = HideCharacterMarker
