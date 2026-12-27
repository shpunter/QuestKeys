-- The Looking For Group window: its three pages (listing yourself, browsing
-- groups, the who list) and the tabs down its right side. Which control or line
-- is selected, moving the selection, and what Enter does with it.
-- An arrow goes to whatever is nearest on screen that way; right past the page's
-- edge goes to the tabs, left comes back. Past the window's own edges they go to
-- the window beside it. A list counts as one thing, with a selected line of its own. An open menu lies on top: then only it counts.
-- The game loads this window when you first open it, so nothing here may touch
-- LFGParentFrame before SetUpGroups.
local ADDON, ns = ...
-- from the files loaded before this one
local InView  = ns.InView
local Nearest = ns.Nearest
local Warn    = ns.Warn

local PATIENCE = 3   -- seconds an empty list stays selected while its lines may come

local NO_ANSWER = 6  -- seconds until a search without an answer is given up

local marker = ns.NewMarker()
local active = false   -- whether an arrow key was pressed since the window opened
local selected         -- control, tab or list, or nil to start afresh on this page
local cameFrom         -- what was selected before going to the tabs
local rows = {}        -- list -> place of its selected line
local waitUntil = 0    -- until when the selected list may be empty
local goOn             -- what to do after the game has handled the click, or nil
local marked           -- what the frame is on
local tipFor, tipState -- what our tooltip was last shown for
local tipOwner         -- what our tooltip is attached to

-- filled by SetUpGroups; a list is known by the part of it that scrolls
local listing, browse, who
local activities, results, people
local controls = {}      -- everything that isn't a list, a category or a tab
local onlyEnabled = {}   -- controls that are left out while greyed out
local isList = {}
local tabButton = {}     -- tab -> our button that does the same
local boxes = {}         -- target -> the box to type in
local gameTip = {}       -- controls whose own tooltip is worth showing
local hints = {}         -- target -> our tooltip for it

local function GroupsOpen()
    return LFGParentFrame ~= nil and LFGParentFrame:IsVisible()
end

---------------------------------------------------------------- open menus

-- The game only tells which menu was opened first, not which submenus are open,
-- so they are remembered here, in the order they opened.
local menus = {}
local menuRow = {}   -- how deep -> place of the selected choice

EventRegistry:RegisterCallback("MenuProxy.OnShow", function(_, menu)
    tDeleteItem(menus, menu)
    menus[#menus + 1] = menu
end, menus)

-- the innermost open menu and how deep it is, or nil
local function OpenMenu()
    for i = #menus, 1, -1 do
        if not menus[i]:IsVisible() then table.remove(menus, i) end
    end
    for depth in pairs(menuRow) do
        if depth > #menus then menuRow[depth] = nil end
    end
    return menus[#menus], #menus
end

-- the choices in a menu, from top to bottom
local function MenuItems(menu)
    local list = {}
    for _, item in ipairs({ menu:GetChildren() }) do
        if item:IsVisible() and item.GetElementDescription and item:IsObjectType("Button")
            and item:IsEnabled() and item:GetTop() then
            list[#list + 1] = item
        end
    end
    table.sort(list, function(a, b) return a:GetTop() > b:GetTop() end)
    return list
end

-- place of the selected choice; it starts on the one that is in effect now
local function MenuIndex(items, depth)
    if not menuRow[depth] then
        menuRow[depth] = 1
        for i, item in ipairs(items) do
            local choice = item:GetElementDescription()
            if choice:IsRadio() and choice:IsSelected() then
                menuRow[depth] = i
                break
            end
        end
    end
    return math.min(menuRow[depth], #items)
end

---------------------------------------------------------------- lists

-- the lines of a list from top to bottom, without what is folded away
local function Lines(list)
    local lines = {}
    if not list:HasDataProvider() then return lines end
    for _, line in list:GetDataProvider():Enumerate(nil, nil, TreeDataProviderConstants.ExcludeCollapsed) do
        lines[#lines + 1] = line
    end
    return lines
end

-- Place of a list's selected line, or nil while the list is empty. The results
-- start on the first player, not on the header above.
local function RowIndex(list, lines)
    if #lines == 0 then return nil end
    if rows[list] then return math.min(rows[list], #lines) end
    if list == results then
        for i, line in ipairs(lines) do
            if line:GetData().resultID then return i end
        end
    end
    return 1
end

-- the selected line's data and its button; no button while scrolled out of view
local function SelectedRow(list)
    local lines = Lines(list)
    local index = RowIndex(list, lines)
    if not index then return nil end
    local button = list:FindFrame(lines[index])
    return lines[index], InView(list, button) and button or nil
end

-- For a header that can be folded: whether it is folded now, and the button that
-- changes it. Nil for any other line.
local function Fold(list, line, button)
    if list == people then return nil end
    local data = line:GetData()
    if list == results then
        if data.dividerType then return line:IsCollapsed() or false, button end
    elseif data.showExpandCollapseButton then
        return line:IsCollapsed() or false, button.ExpandOrCollapseButton
    end
    return nil
end

---------------------------------------------------------------- boss fights

-- During a boss fight or a PvP match the game keeps what it knows about a listing
-- secret from addons. Lines that were filled while our keys scrolled the results
-- count as addon data, so the game's own code would raise an error on them, even
-- with the window closed: every line listens for changes to its listing. So once
-- our keys were used here, the lines are deaf until the secrecy ends, and the
-- keys leave the results alone.
local LINE_EVENT = "LFG_LIST_SEARCH_RESULT_UPDATED"
local touched = false   -- whether our keys were ever used in this window
local secrecy = false   -- whether it is on, or about to be
local deaf = false      -- whether the lines are deaf now
local missed = false    -- whether the results have to be filled again afterwards
local resultLines = {}  -- every line the game has made for the results

local function Secret()
    return secrecy or C_ChatInfo.InChatMessagingLockdown()
end

local function Deafen(line)
    line:UnregisterEvent(LINE_EVENT)
    line:EnableMouse(false)   -- its tooltip and a click on it need the secrets too
end

local function DeafenLines()
    if deaf or not touched or not Secret() then return end
    deaf = true
    for line in pairs(resultLines) do Deafen(line) end
end

-- our keys are about to change something in this window
local function Touch()
    touched = true
    DeafenLines()
end

-- the secrecy is over: the lines listen again and show what they missed
local function WakeLines()
    if not deaf or Secret() then return end
    deaf = false
    for line in pairs(resultLines) do
        line:RegisterEvent(LINE_EVENT)
        line:EnableMouse(true)
    end
    if missed then
        missed = false
        browse:UpdateResultList()
        return
    end
    browse:ValidateSelection()
    results:ForEachFrame(function(line)
        if resultLines[line] then LFGBrowseSearchEntry_Update(line) end
    end)
end

-- comes just before the secrecy starts and after it ends
local function SecrecyChanged(_, _, kind, state)
    if kind ~= Enum.AddOnRestrictionType.Chat then return end
    secrecy = state ~= Enum.AddOnRestrictionState.Inactive
    if secrecy then
        DeafenLines()
    else
        C_Timer.After(0, WakeLines)
    end
end

local function LineFilled(line)
    resultLines[line] = true
    if deaf then Deafen(line) end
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
    return list == selected and (GetTime() < waitUntil or list == results and browse.searching)
end

-- everything that can be selected on the page, without the tabs
local function Targets()
    local list = {}
    for _, control in ipairs(controls) do
        if control:IsVisible() and (not onlyEnabled[control] or control:IsEnabled()) then
            list[#list + 1] = control
        end
    end
    if listing.CategoryView:IsVisible() then
        for _, button in ipairs(listing.CategoryView.CategoryButtons) do
            if button:IsVisible() then list[#list + 1] = button end
        end
    elseif listing:IsVisible() then
        -- shown while greyed out as well: Enter then says what is missing
        list[#list + 1] = listing.PostButton
    end
    local friendly = listing.NewPlayerFriendlyButton
    if friendly:IsVisible() and friendly.CheckButton:IsEnabled() then list[#list + 1] = friendly end
    for widget in pairs(isList) do
        if widget:IsVisible() and not (widget == results and Secret())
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
    if browse:IsVisible() then return First(results, browse.CategoryDropdown) end
    if who:IsVisible() then return First(people, who.EditBox) end
    local view = listing.ActivityView
    if view:IsVisible() then
        -- the game wants to know your playstyle before anything else
        return First(not view.generalPlaystyle and view.PlayStyleDropdown, activities, view.Comment)
    end
    rows[activities] = nil   -- another category has other lines
    return First(listing.CategoryView.CategoryButtons[1])
end

-- What is selected and everything else there is. When the selected thing is
-- gone, because another page opened, the selection starts afresh.
local function Current()
    local targets = Targets()
    if selected and not tContains(targets, selected)
        and not (tabButton[selected] and selected:IsVisible()) then
        selected = nil
    end
    if not selected then selected = Start(targets) end
    return selected, targets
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
    if target == results then
        local result = line:GetData().resultID
        if result and C_LFGList.GetSearchResultInfo(result) then
            tipOwner = button
            button:GetScript("OnEnter")(button)   -- who is in this group
        end
        return
    elseif target == people and not button.InviteButton:IsShown() then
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
    if not active or not GroupsOpen() then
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
        marker:PutOn(button, target == who.EditBox and -5 or 0)   -- its border sticks out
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
    active, selected, cameFrom, goOn, waitUntil = false, nil, nil, nil, 0
    rows, menuRow = {}, {}
    HideGroupMarker()
end

---------------------------------------------------------------- moving

-- scrolls to a line of a list and selects it
local function SelectRow(list, index)
    local lines = Lines(list)
    rows[list] = index
    if lines[index] then
        list:ScrollToElementData(lines[index],
            ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    end
    selected = list
end

-- Into a list: to the line you were on. The first time that is where it starts,
-- or its last line when coming from below.
local function Enter(target, dir)
    if not isList[target] then
        selected = target
        return
    end
    local lines = Lines(target)
    local last = dir == "UP" and not rows[target] and #lines
    SelectRow(target, last or RowIndex(target, lines) or 1)
end

-- to a list whose lines are on their way
local function AwaitLines(list)
    rows[list] = nil
    selected, waitUntil = list, GetTime() + PATIENCE
end

-- Up and down choose, right opens what is behind a choice and left goes back.
local function MoveInMenu(menu, depth, dir)
    local items = MenuItems(menu)
    if #items == 0 then
        menu:Close()
        return
    end
    local index = MenuIndex(items, depth)
    if dir == "UP" then
        menuRow[depth] = math.max(1, index - 1)
    elseif dir == "DOWN" then
        menuRow[depth] = math.min(#items, index + 1)
    elseif dir == "RIGHT" and items[index]:GetElementDescription():CanOpenSubmenu() then
        items[index]:GetElementDescription():ForceOpenSubmenu()
    elseif dir == "LEFT" or depth == 1 then
        menu:Close()
    end
end

-- to the window beside this one, once the game has handled the click
local function Leave(dir)
    goOn = function() ns.LeaveWindow("groups", dir) end
end

-- In the tabs: up and down choose one, left goes back to the page.
local function MoveInTabs(dir)
    if dir == "UP" or dir == "DOWN" then
        selected = Nearest(selected, Tabs(), dir) or selected
    elseif dir == "LEFT" then
        selected, cameFrom = cameFrom, nil
        if tabButton[(Current())] then Leave(dir) end   -- the page is empty
    else
        Leave(dir)
    end
end

-- Arrow key: the first press only shows where you are, the next ones move.
-- Returns the button the game's secure code has to click, or nil: left and right
-- fold a header in a list. GroupsMoved must follow.
local function MoveInGroups(dir)
    goOn = nil
    if not GroupsOpen() then return nil end
    Touch()
    if not active then
        active = true
        return nil
    end
    local menu, depth = OpenMenu()
    if menu then
        MoveInMenu(menu, depth, dir)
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
        cameFrom = target
        for _, tab in ipairs(Tabs()) do
            if IsOpenTab(tab) then selected = tab end
        end
    elseif dir == "LEFT" then
        Leave(dir)
    end
    return nil
end

---------------------------------------------------------------- searching

-- Once you are listed the game searches for the same activities by itself. That
-- is not during a key press, and what was chosen with our keys counts as addon
-- data by then, so the game may refuse its own search without noticing: the page
-- would say "Searching..." forever and Refresh would stay greyed out. So the
-- search is sent here, while Enter is still being handled.
local ahead        -- our search: "sent", "found" or "failed"; nil when it is dealt with
local giveUp       -- timer, while a search has no answer

local function StopWaiting()
    if giveUp then giveUp:Cancel() end
    giveUp = nil
end

-- ends "Searching..." with what is known now
local function EndSearch(failed)
    StopWaiting()
    Touch()
    browse.searching, browse.searchFailed = false, failed
    if Secret() then   -- the list can't be filled now
        missed = true
        browse.SearchingSpinner:Hide()
        browse.RefreshButton:Enable()
        return
    end
    browse:UpdateResultList()
end

local function AwaitAnswer()
    StopWaiting()
    giveUp = C_Timer.NewTimer(NO_ANSWER, function()
        giveUp, ahead = nil, nil
        if not browse.searching then return end
        EndSearch(true)
        if not browse:IsVisible() then return end
        selected = browse.RefreshButton
        Warn("The search got no answer. Refresh the list.")
    end)
end

-- right after List Self was pressed
local function SearchAhead()
    local ids = {}
    for id, chosen in pairs(listing.activities) do
        if chosen then ids[#ids + 1] = id end
    end
    local category = listing:GetCategorySelection()
    if not category or #ids == 0 then return end   -- you took yourself off the list
    ahead = "sent"
    browse.searching, browse.searchFailed = true, false   -- keeps the game from sending another
    AwaitAnswer()
    C_LFGList.Search(category, 0, 0, nil, false, nil, ids)
end

-- the game has tried to search
local function GameSearched()
    if not browse.searching then return end
    if ahead == "found" or ahead == "failed" then
        -- Ours was answered before you were listed, so nothing more will come.
        -- The game tries twice in a row: wait until it is done.
        C_Timer.After(0, function()
            if not ahead then return end
            local failed = ahead == "failed"
            ahead = nil
            EndSearch(failed)
        end)
        return
    end
    ahead = nil
    if not giveUp then AwaitAnswer() end
end

local function SearchAnswered(_, event)
    StopWaiting()
    if ahead then ahead = event == "LFG_LIST_SEARCH_FAILED" and "failed" or "found" end
end

---------------------------------------------------------------- pressing

-- why you can't list yourself yet
local function WhyNotPost()
    local view = listing.ActivityView
    if listing.PostButton.errorText then return listing.PostButton.errorText end
    if not listing:IsAnyActivitySelected() then return "Choose at least one activity first." end
    if view.commentRequired and view.Comment.EditBox:GetText() == "" then
        return "Write a description first."
    end
    return "Nothing has changed yet."
end

-- a player or group was chosen: on to the button that does something with it
local function GoToAnswer()
    for _, button in ipairs({ browse.GroupInviteButton, browse.SendMessageButton }) do
        if button:IsEnabled() then
            selected = button
            return
        end
    end
end

local function PressRow(list, wantMenu)
    local line, button = SelectedRow(list)
    if not line then return nil end
    if not button then   -- never unseen
        SelectRow(list, RowIndex(list, Lines(list)))
        return nil
    end
    if list == people then
        if wantMenu then return button end
        if button.InviteButton:IsShown() then return button.InviteButton end
        Warn("That's you.")
        return nil
    elseif list == activities then
        return button.CheckButton
    elseif line:GetData().dividerType then
        return button
    elseif button.hasSelf then
        Warn("This is your own listing.")
        return nil
    elseif button.isDelisted then
        Warn("This listing is gone. Refresh the list.")
        return nil
    elseif wantMenu then
        return button
    elseif browse.selectionBehavior:IsElementDataSelected(line) then
        GoToAnswer()   -- another click would let go of it
        return nil
    end
    goOn = GoToAnswer
    return button
end

local function PressInMenu(menu, depth)
    local items = MenuItems(menu)
    local item = items[1] and items[MenuIndex(items, depth)]
    if not item then return nil end
    local choice = item:GetElementDescription()
    if choice:CanOpenSubmenu() and not choice:HasResponder() then
        choice:ForceOpenSubmenu()
        return nil
    end
    return item
end

local function PressTab(tab)
    if IsOpenTab(tab) then   -- you are there already
        selected, cameFrom = cameFrom, nil
        return nil
    end
    goOn = function() selected, cameFrom = nil, nil end
    return tabButton[tab]
end

-- Enter, or Shift+Enter for a player's menu. Returns the button the game's secure
-- code has to click, or nil. GroupsPressed must follow.
local function PressInGroups(wantMenu)
    goOn = nil
    if not active or not GroupsOpen() then return nil end
    local menu, depth = OpenMenu()
    if menu then return PressInMenu(menu, depth) end

    local target = Current()
    if not target then return nil end
    if wantMenu and target ~= people and target ~= results then
        Warn("Press Enter alone here.")
        return nil
    end
    if isList[target] then return PressRow(target, wantMenu) end
    if tabButton[target] then return PressTab(target) end
    if boxes[target] then
        if boxes[target]:IsEnabled() then
            boxes[target]:SetFocus()
        else
            Warn(LFG_AUTHENTICATOR_DESCRIPTION_BOX)
        end
        return nil
    end
    if not target:IsEnabled() then
        Warn(target == listing.PostButton and WhyNotPost()
            or target == browse.RefreshButton and "Still searching."
            or "That isn't possible right now.")
        return nil
    end
    if target.SetMenuOpen then
        target:SetMenuOpen(true)
        return nil
    end
    if target == listing.PostButton then goOn = SearchAhead end
    if target == who.WhoSearch then goOn = function() AwaitLines(people) end end
    return target
end

-- after the game has handled the click
local function GroupsMoved()
    local after = goOn
    goOn = nil
    if after then after() end
end

local function GroupsPressed()
    GroupsMoved()
    -- a search was sent: wait for its results
    if browse and browse:IsVisible() and browse.searching and not OpenMenu() then
        AwaitLines(results)
    end
    RefreshGroups(true)
end

---------------------------------------------------------------- typing

-- While you type, the box has all keys. Up and down leave it; in your description
-- only from its beginning and its end.
local function HookBox(target, box)
    boxes[target] = box
    box:HookScript("OnEditFocusGained", function()
        if not GroupsOpen() then return end
        selected = target
        if active and not ns.grouping then ns.GoToWindow("groups") end   -- you clicked in it
    end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not ns.grouping or (key ~= "UP" and key ~= "DOWN") then return end
        if box:IsMultiLine() and box:GetCursorPosition() ~= (key == "UP" and 0 or #box:GetText()) then
            return
        end
        box:ClearFocus()
        active = true
        MoveInGroups(key)
        ns.UpdateGroupKeys()
        RefreshGroups(true)
    end)
end

-- once, when the game has loaded the window
local function SetUpGroups()
    listing, browse, who = LFGListingFrame, LFGBrowseFrame, LFGWhoListFrame
    local view, solo, group = listing.ActivityView, listing.SoloRoleButtons, listing.GroupRoleButtons
    activities, results, people = view.ScrollBox, browse.ScrollBox, who.ScrollBox
    isList = { [activities] = true, [results] = true, [people] = true }

    -- The tabs can't be clicked by code, and the game's hidden buttons for them
    -- (LFGParentFrameTab1 to 3) only raise an error. So these buttons of ours run
    -- the game's functions directly, with no code of ours in between.
    for tab, open in pairs({
        ListingTab    = LFGParentFrameTab1_OnClick,
        BrowsingTab   = LFGParentFrameTab2_OnClick,
        WhoListingTab = LFGParentFrameTab3_OnClick,
    }) do
        local button = CreateFrame("Button")
        button:SetScript("OnClick", open)
        tabButton[LFGParentFrame[tab]] = button
        hints[LFGParentFrame[tab]] = LFGParentFrame[tab].tooltipText
    end

    local function Add(control, hint)
        controls[#controls + 1] = control
        hints[control] = hint
    end
    local function AddEnabled(control, hint)
        Add(control, hint)
        onlyEnabled[control] = true
    end

    -- listing yourself; the categories and List Self are in Targets
    for _, button in ipairs({ solo.Tank, solo.Healer, solo.DPS, group.RolePollButton }) do
        Add(button)
        gameTip[button] = true
    end
    Add(group.RoleDropdown)
    gameTip[listing.NewPlayerFriendlyButton] = true
    gameTip[listing.PostButton] = true
    Add(view.PlayStyleDropdown)
    Add(view.LevelRangesCheckbox.Checkbox)
    Add(view.Comment, "Enter: type a description")
    Add(view.VoiceChatDropdown)
    AddEnabled(listing.BackButton)
    HookBox(view.Comment, view.Comment.EditBox)

    -- browsing
    Add(browse.CategoryDropdown)
    AddEnabled(browse.ActivityDropdown)
    Add(browse.RefreshButton)   -- greyed out while searching; Enter then says so
    gameTip[browse.RefreshButton] = true
    Add(browse.OptionsButton, OPTIONS)
    AddEnabled(browse.SendMessageButton)
    AddEnabled(browse.GroupInviteButton)

    hooksecurefunc("LFGBrowseSearchEntry_Init", LineFilled)
    local secrets = CreateFrame("Frame")
    secrets:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    secrets:SetScript("OnEvent", SecrecyChanged)

    hooksecurefunc("LFGBrowse_DoSearch", GameSearched)
    local answers = CreateFrame("Frame")
    answers:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    answers:RegisterEvent("LFG_LIST_SEARCH_FAILED")
    answers:SetScript("OnEvent", SearchAnswered)

    -- the who list
    Add(who.EditBox, "Enter: type who to search for")
    Add(who.WhoSearch, SEARCH)
    Add(who.FilterDropdown)
    hints[people] = "Enter invites, Shift+Enter shows more"
    HookBox(who.EditBox, who.EditBox)
    who.EditBox:HookScript("OnEnterPressed", function()   -- the game itself starts the search
        if GroupsOpen() then AwaitLines(people) end
    end)
end

-- shared with the other KeyboardNavigator files
ns.OpenMenu        = OpenMenu
ns.MenuItems       = MenuItems
ns.MenuIndex       = MenuIndex
ns.MoveInMenu      = MoveInMenu
ns.PressInMenu     = PressInMenu
ns.GroupsOpen      = GroupsOpen
ns.GroupsActive    = function() return active end
ns.SetUpGroups     = SetUpGroups
ns.ForgetGroups    = ForgetGroups
ns.RefreshGroups   = RefreshGroups
ns.HideGroupMarker = HideGroupMarker
ns.MoveInGroups    = MoveInGroups
ns.PressInGroups   = PressInGroups
ns.GroupsMoved     = GroupsMoved
ns.GroupsPressed   = GroupsPressed
