-- The Looking For Group window: its three pages (listing yourself, browsing
-- groups, the who list) and the tabs down its right side. What there is, which
-- control or line is selected, and showing it. A list counts as one thing, with a
-- selected line of its own. An open menu lies on top: then only it counts.
-- The files after this one: KeyboardNavigator_GroupResults.lua looks after the game's
-- search results, _GroupMoves.lua moves the selection, and _GroupPress.lua presses it
-- and finds everything in the window.
-- The game loads this window when you first open it, so nothing here may touch
-- LFGParentFrame before SetUpGroups.
local ADDON, ns = ...
-- from the files loaded before this one
local Lines     = ns.Lines
local OpenMenu  = ns.OpenMenu
local MenuItems = ns.MenuItems
local MenuIndex = ns.MenuIndex

local marker = ns.NewMarker()
local marked           -- what the frame is on
local tipFor, tipState -- what our tooltip was last shown for
local tipOwner         -- what our tooltip is attached to

local rows = {}          -- list -> place of its selected line
local isList = {}        -- a list is known by the part of it that scrolls
local controls = {}      -- everything that isn't a list, a category or a tab
local onlyEnabled = {}   -- controls that are left out while greyed out
local tabButton = {}     -- tab -> our button that does the same
local boxes = {}         -- target -> the box to type in
local gameTip = {}       -- controls whose own tooltip is worth showing
local hints = {}         -- target -> our tooltip for it

-- What all KeyboardNavigator_Group*.lua files work on. SetUpGroups adds the pages
-- listing, browse and who, and their lists activities, results and people.
local groups = {
    active = false,   -- whether an arrow key was pressed since the window opened
    selected = nil,   -- control, tab or list, or nil to start afresh on this page
    cameFrom = nil,   -- what was selected before going to the tabs
    waitUntil = 0,    -- until when the selected list may be empty
    goOn = nil,       -- what to do after the game has handled the click, or nil
    rows = rows,
    isList = isList,
    controls = controls,
    onlyEnabled = onlyEnabled,
    tabButton = tabButton,
    boxes = boxes,
    gameTip = gameTip,
    hints = hints,
}

local function GroupsOpen()
    return LFGParentFrame ~= nil and LFGParentFrame:IsVisible()
end

---------------------------------------------------------------- lists

-- Place of a list's selected line, or nil while the list is empty. The results
-- start on the first player, not on the header above.
local function RowIndex(list, lines)
    if #lines == 0 then return nil end
    if rows[list] then return math.min(rows[list], #lines) end
    if list == groups.results then
        for i, line in ipairs(lines) do
            if line:GetData().resultID then return i end
        end
    end
    return 1
end

local function SelectedRow(list)
    return ns.SelectedRow(list, RowIndex)
end

-- For a header that can be folded: whether it is folded now, and the button that
-- changes it. Nil for any other line.
local function Fold(list, line, button)
    if list == groups.people then return nil end
    local data = line:GetData()
    if list == groups.results then
        if data.dividerType then return line:IsCollapsed() or false, button end
    elseif data.showExpandCollapseButton then
        return line:IsCollapsed() or false, button.ExpandOrCollapseButton
    end
    return nil
end

---------------------------------------------------------------- what there is

local function Tabs()
    local list = {}
    for _, tab in ipairs({ LFGParentFrame.ListingTab, LFGParentFrame.BrowsingTab,
        LFGParentFrame.WhoListingTab }) do
        if tab:IsVisible() then list[#list + 1] = tab end
    end
    return list
end

local function IsOpenTab(tab)
    return tab:GetID() == LFGParentFrame.selectedTab
end

-- whether a list that is still empty may stay selected
local function StillComing(list)
    return list == groups.selected and (GetTime() < groups.waitUntil or list == groups.results and groups.browse.searching)
end

-- everything that can be selected on the page, without the tabs
local function Targets()
    local list = {}
    for _, control in ipairs(controls) do
        if control:IsVisible() and (not onlyEnabled[control] or control:IsEnabled()) then
            list[#list + 1] = control
        end
    end
    if groups.listing.CategoryView:IsVisible() then
        for _, button in ipairs(groups.listing.CategoryView.CategoryButtons) do
            if button:IsVisible() then list[#list + 1] = button end
        end
    elseif groups.listing:IsVisible() then
        -- shown while greyed out as well: Enter then says what is missing
        list[#list + 1] = groups.listing.PostButton
    end
    local friendly = groups.listing.NewPlayerFriendlyButton
    if friendly:IsVisible() and friendly.CheckButton:IsEnabled() then list[#list + 1] = friendly end
    for widget in pairs(isList) do
        if widget:IsVisible() and not (widget == groups.results and groups.Secret())
            and (#Lines(widget) > 0 or StillComing(widget)) then
            list[#list + 1] = widget
        end
    end
    return list
end

-- where a page starts
local function Start(targets)
    local function First(...)
        for i = 1, select("#", ...) do
            local target = select(i, ...)
            if target and tContains(targets, target) then return target end
        end
        return targets[1] or Tabs()[1]
    end
    if groups.browse:IsVisible() then return First(groups.results, groups.browse.CategoryDropdown) end
    if groups.who:IsVisible() then return First(groups.people, groups.who.EditBox) end
    local view = groups.listing.ActivityView
    if view:IsVisible() then
        -- the game wants to know your playstyle before anything else
        return First(not view.generalPlaystyle and view.PlayStyleDropdown, groups.activities, view.Comment)
    end
    rows[groups.activities] = nil   -- another category has other lines
    return First(groups.listing.CategoryView.CategoryButtons[1])
end

-- What is selected and everything else there is. When the selected thing is
-- gone, because another page opened, the selection starts afresh.
local function Current()
    local targets = Targets()
    if groups.selected and not tContains(targets, groups.selected)
        and not (tabButton[groups.selected] and groups.selected:IsVisible()) then
        groups.selected = nil
    end
    if not groups.selected then groups.selected = Start(targets) end
    return groups.selected, targets
end

---------------------------------------------------------------- showing it

local function HideGroupTip()
    if tipOwner == marker then
        if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    elseif tipOwner then
        tipOwner:GetScript("OnLeave")(tipOwner)
    end
    tipOwner, tipFor, tipState = nil, nil, nil
end

-- what can change about a selected thing so that it needs another tooltip
local function TipState(target)
    if boxes[target] then return boxes[target]:HasFocus() end
    return target.errorText   -- why you can't list yourself yet
end

-- "line" is the selected line when the target is a list
local function ShowGroupTip(target, line, button)
    HideGroupTip()
    tipFor, tipState = line or target, TipState(target)
    if boxes[target] and tipState then return end   -- you are typing already
    local hint = hints[target]
    if target == groups.results then
        local result = line:GetData().resultID
        if result and C_LFGList.GetSearchResultInfo(result) then
            tipOwner = button
            button:GetScript("OnEnter")(button)   -- who is in this group
        end
        return
    elseif target == groups.people and not button.InviteButton:IsShown() then
        return   -- that's you
    elseif gameTip[target] then
        tipOwner = target
        target:GetScript("OnEnter")(target)
        return
    end
    if not hint then return end
    tipOwner = marker
    GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
    GameTooltip:SetText(hint)
    GameTooltip:Show()
end

local function HideGroupMarker()
    HideGroupTip()
    marker:Hide()
    marked = nil
end

-- Puts the frame on whatever is selected. This runs many times a second, so it
-- only touches what changed. "moved" is whether a key was pressed; otherwise a
-- tooltip the mouse opened is left alone.
local function RefreshGroups(moved)
    if not groups.active or not GroupsOpen() then
        HideGroupMarker()
        return
    end
    local menu, depth = OpenMenu()
    if menu then
        HideGroupTip()
        local items = MenuItems(menu)
        local item = items[1] and items[MenuIndex(items, depth)]
        if not item then
            HideGroupMarker()
        elseif item ~= marked or not marker:IsVisible() then
            marker:PutOn(item)
            marked = item
        end
        return
    end

    local target = Current()
    local button, line = target, nil
    if isList[target] then line, button = SelectedRow(target) end
    if not button then
        HideGroupMarker()
        return
    end
    if button ~= marked or not marker:IsVisible() then
        marker:PutOn(button, target == groups.who.EditBox and -5 or 0)   -- its border sticks out
        if line then
            -- the list cuts off what sticks out, and hands its buttons to other lines
            marker:SetParent(target:GetParent())
            marker:SetFrameLevel(button:GetFrameLevel() + 10)
        end
        marked = button
    end
    local free = not GameTooltip:IsShown() or (tipOwner and GameTooltip:IsOwned(tipOwner))
    if moved or (free and (tipFor ~= (line or target) or tipState ~= TipState(target))) then
        ShowGroupTip(target, line, button)
    end
end

local function ForgetGroups()
    groups.active, groups.selected, groups.cameFrom, groups.goOn, groups.waitUntil = false, nil, nil, nil, 0
    wipe(rows)
    ns.ForgetMenus()
    HideGroupMarker()
end

-- shared with the other KeyboardNavigator_Group files
ns.groups = groups
groups.RowIndex    = RowIndex
groups.SelectedRow = SelectedRow
groups.Fold        = Fold
groups.Tabs        = Tabs
groups.IsOpenTab   = IsOpenTab
groups.Current     = Current

-- shared with the other KeyboardNavigator files
ns.GroupsOpen      = GroupsOpen
ns.GroupsActive    = function() return groups.active end
ns.ForgetGroups    = ForgetGroups
ns.RefreshGroups   = RefreshGroups
ns.HideGroupMarker = HideGroupMarker
