-- What Enter does with whatever is selected in the Looking For Group window, typing
-- in its boxes, and finding everything in it once the game has loaded it.
local ADDON, ns = ...
-- from the files loaded before this one
local Warn          = ns.Warn
local Lines         = ns.Lines
local OpenMenu      = ns.OpenMenu
local GroupsOpen    = ns.GroupsOpen
local RefreshGroups = ns.RefreshGroups
local MoveInGroups  = ns.MoveInGroups

local groups      = ns.groups
local isList      = groups.isList
local tabButton   = groups.tabButton
local controls    = groups.controls
local onlyEnabled = groups.onlyEnabled
local boxes       = groups.boxes
local gameTip     = groups.gameTip
local hints       = groups.hints
local RowIndex    = groups.RowIndex
local SelectedRow = groups.SelectedRow
local IsOpenTab   = groups.IsOpenTab
local Current     = groups.Current
local SelectRow   = groups.SelectRow
local AwaitLines  = groups.AwaitLines
local SearchAhead = groups.SearchAhead

---------------------------------------------------------------- pressing

-- why you can't list yourself yet
local function WhyNotPost()
    local view = groups.listing.ActivityView
    if groups.listing.PostButton.errorText then return groups.listing.PostButton.errorText end
    if not groups.listing:IsAnyActivitySelected() then return "Choose at least one activity first." end
    if view.commentRequired and view.Comment.EditBox:GetText() == "" then
        return "Write a description first."
    end
    return "Nothing has changed yet."
end

-- a player or group was chosen: on to the button that does something with it
local function GoToAnswer()
    for _, button in ipairs({ groups.browse.GroupInviteButton, groups.browse.SendMessageButton }) do
        if button:IsEnabled() then
            groups.selected = button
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
    if list == groups.people then
        if wantMenu then return button end
        if button.InviteButton:IsShown() then return button.InviteButton end
        Warn("That's you.")
        return nil
    elseif list == groups.activities then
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
    elseif groups.browse.selectionBehavior:IsElementDataSelected(line) then
        GoToAnswer()   -- another click would let go of it
        return nil
    end
    groups.goOn = GoToAnswer
    return button
end

local function PressTab(tab)
    if IsOpenTab(tab) then   -- you are there already
        groups.selected, groups.cameFrom = groups.cameFrom, nil
        return nil
    end
    groups.goOn = function() groups.selected, groups.cameFrom = nil, nil end
    return tabButton[tab]
end

-- Enter, or Shift+Enter for a player's menu. Returns the button the game's secure
-- code has to click, or nil. GroupsPressed must follow.
local function PressInGroups(wantMenu)
    groups.goOn = nil
    if not groups.active or not GroupsOpen() then return nil end
    local menu, depth = OpenMenu()
    if menu then return ns.PressInMenu(menu, depth) end

    local target = Current()
    if not target then return nil end
    if wantMenu and target ~= groups.people and target ~= groups.results then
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
        Warn(target == groups.listing.PostButton and WhyNotPost()
            or target == groups.browse.RefreshButton and (groups.Secret() and groups.HIDDEN or "Still searching.")
            or "That isn't possible right now.")
        return nil
    end
    if target.SetMenuOpen then
        target:SetMenuOpen(true)
        return nil
    end
    if target == groups.listing.PostButton then groups.goOn = SearchAhead end
    if target == groups.who.WhoSearch then groups.goOn = function() AwaitLines(groups.people) end end
    return target
end

-- after the game has handled the click
local function GroupsMoved()
    local after = groups.goOn
    groups.goOn = nil
    if after then after() end
end

local function GroupsPressed()
    GroupsMoved()
    -- a search was sent: wait for its results
    if groups.browse and groups.browse:IsVisible() and groups.browse.searching and not groups.Secret()
        and not OpenMenu() then
        AwaitLines(groups.results)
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
        groups.selected = target
        if groups.active and not ns.grouping then ns.GoToWindow("groups") end   -- you clicked in it
    end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not ns.grouping or (key ~= "UP" and key ~= "DOWN") then return end
        if box:IsMultiLine() and box:GetCursorPosition() ~= (key == "UP" and 0 or #box:GetText()) then
            return
        end
        box:ClearFocus()
        groups.active = true
        MoveInGroups(key)
        ns.UpdateGroupKeys()
        RefreshGroups(true)
    end)
end

---------------------------------------------------------------- what is in the window

-- once, when the game has loaded the window
local function SetUpGroups()
    local listing, browse, who = LFGListingFrame, LFGBrowseFrame, LFGWhoListFrame
    groups.listing, groups.browse, groups.who = listing, browse, who
    local view, solo, group = listing.ActivityView, listing.SoloRoleButtons, listing.GroupRoleButtons
    groups.activities, groups.results, groups.people = view.ScrollBox, browse.ScrollBox, who.ScrollBox
    for _, list in ipairs({ groups.activities, groups.results, groups.people }) do
        isList[list] = true
    end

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

    groups.WatchResults()

    -- the who list
    Add(who.EditBox, "Enter: type who to search for")
    Add(who.WhoSearch, SEARCH)
    Add(who.FilterDropdown)
    hints[groups.people] = "Enter invites, Shift+Enter shows more"
    HookBox(who.EditBox, who.EditBox)
    who.EditBox:HookScript("OnEnterPressed", function()   -- the game itself starts the search
        if GroupsOpen() then AwaitLines(groups.people) end
    end)
end

-- shared with the other KeyboardNavigator files
ns.SetUpGroups   = SetUpGroups
ns.PressInGroups = PressInGroups
ns.GroupsMoved   = GroupsMoved
ns.GroupsPressed = GroupsPressed
