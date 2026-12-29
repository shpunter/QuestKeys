-- The professions window: the page you are on (the overview with its skill
-- buttons, or a profession's recipes with the create buttons below them) and the
-- tabs down its right side. Which of these is selected, moving the selection,
-- and what Enter does with it.
-- The game loads this window when you first open it, so nothing here may touch
-- ProfessionsFrame before that.
local ADDON, ns = ...
-- from the files loaded before this one
local InView     = ns.InView
local NextButton = ns.NextButton
local Warn       = ns.Warn

local PLAYER_SPELLS = Enum.SpellBookSpellBank.Player

local marker = ns.NewMarker()
local active = false    -- whether an arrow key was pressed since the window opened
local inTabs = false    -- whether the selection is in the tabs or on the page
local selTab            -- selected tab
local selCard           -- selected skill button on the overview
local selHeader         -- selected category in the recipes, or nil for a recipe
local selControl        -- selected create button, number box or button beside the reagents, or nil for the list
local selTop            -- selected search box, filter or its reset cross, or nil for the list

---------------------------------------------------------------- the tabs

local function OnOverview()
    return ProfessionsFrame.BookPage:IsShown()
end

local function Tabs()
    local list = { ProfessionsFrame.ProfessionsOverviewTab }
    for _, tab in ipairs(ProfessionsFrame.rightProfessionTabs) do
        if tab:IsShown() then list[#list + 1] = tab end
    end
    return list
end

-- whether a tab's page is the one on screen
local function IsOpenTab(tab)
    if tab == ProfessionsFrame.ProfessionsOverviewTab then return OnOverview() end
    return not OnOverview() and Professions.IsSelectedProfession(tab.skillLine)
end

-- place of the selected tab; of the open one when none is selected
local function TabIndex(list)
    for i, tab in ipairs(list) do
        if tab == selTab then return i end
    end
    for i, tab in ipairs(list) do
        if IsOpenTab(tab) then return i end
    end
    return 1
end

---------------------------------------------------------------- the overview

-- the skill buttons on screen, professions from top to bottom
local function Cards()
    local list = {}
    local content = ProfessionsFrame.BookPage.ProfessionsContentFrame
    for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2",
        "SecondaryProfession1", "SecondaryProfession2", "SecondaryProfession3" }) do
        for _, button in ipairs(content[key].spellButtons) do
            if button:IsVisible() then list[#list + 1] = button end
        end
    end
    return list
end

local function SelectedCard(list)
    for _, button in ipairs(list) do
        if button == selCard then return button end
    end
    return list[1]
end

---------------------------------------------------------------- the recipes

local function RecipeList()
    return ProfessionsFrame.CraftingPage.RecipeList
end

-- categories and recipes from top to bottom, without what is folded away
local function Lines()
    local list = {}
    local scroll = RecipeList().ScrollBox
    if not scroll:IsVisible() or not scroll:HasDataProvider() then return list end
    local provider = scroll:GetDataProvider()
    for _, node in provider:Enumerate(nil, nil, TreeDataProviderConstants.ExcludeCollapsed) do
        local data = node:GetData()
        if data.recipeInfo or data.categoryInfo then list[#list + 1] = node end
    end
    return list
end

-- The game builds the list anew after every craft, so a category is remembered
-- by name. Learned and unlearned recipes can have the same one.
local function HeaderKey(node)
    local data = node:GetData()
    return data.categoryInfo and data.categoryInfo.categoryID .. ":" .. tostring(data.group)
end

-- Place of the selection. A recipe is the game's own selection; when it is
-- folded away its category takes over.
local function LineIndex(list)
    if selHeader then
        for i, node in ipairs(list) do
            if HeaderKey(node) == selHeader then return i end
        end
    end
    local node = RecipeList().selectionBehavior:GetFirstSelectedElementData()
    while node do
        for i, line in ipairs(list) do
            if line == node then return i end
        end
        node = node:GetParent()
    end
    return 1
end

local function LineButton(node)
    return RecipeList().ScrollBox:FindFrame(node)
end

local function LineInView(node)
    return InView(RecipeList().ScrollBox, LineButton(node))
end

-- scrolls to a line and selects it; a recipe also shows its details
local function SelectLine(node)
    local list = RecipeList()
    list.ScrollBox:ScrollToElementData(node,
        ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    selHeader = HeaderKey(node)
    if selHeader or list.selectionBehavior:IsElementDataSelected(node) then return end
    local button = LineButton(node)
    if button then button:Click() end
end

-- Selects the topmost recipe, not the one the game remembers from last time; the
-- topmost category when all of them are folded.
local function SelectFirstLine()
    local lines = Lines()
    local first = lines[1]
    for _, node in ipairs(lines) do
        if node:GetData().recipeInfo then
            first = node
            break
        end
    end
    if first then SelectLine(first) end
end

---------------------------------------------------------------- search and filter

local function SearchBox()
    return RecipeList().SearchBox
end

local function Filter()
    return RecipeList().FilterDropdown
end

-- what is on screen above the list, from left to right; the cross that resets
-- the filters only shows while they aren't the usual ones
local function TopRow()
    local list = {}
    for _, control in ipairs({ SearchBox(), Filter(), Filter().ResetButton }) do
        if control and control:IsVisible() then list[#list + 1] = control end
    end
    return list
end

-- nil when the selection isn't up there, also because the cross went away
local function SelectedTop()
    return selTop and selTop:IsVisible() and selTop or nil
end

-- the innermost open part of the filter menu and how deep it is, or nil
local function FilterMenu()
    if OnOverview() or not Filter():IsMenuOpen() or not ns.OpenMenu then return nil end
    return ns.OpenMenu()
end

local function TopHint(control)
    if control == SearchBox() then return "Enter: type what to search for" end
    if control == Filter() then return "Enter opens the filters" end
    return "Enter resets the filters"
end

---------------------------------------------------------------- the create buttons

-- what is on screen below the recipe, from left to right
local function Controls()
    local page = ProfessionsFrame.CraftingPage
    local list = {}
    for _, control in ipairs({ page.CreateAllButton, page.CreateMultipleInputBox, page.CreateButton }) do
        if control:IsVisible() then list[#list + 1] = control end
    end
    return list
end

-- Auction Magic's "Buy reagents", beside the reagents and so above the create
-- buttons; nil without that addon, or when the recipe has no reagents
local function BuyButton()
    local button = AuctionMagicBuyReagents
    return button and button:IsVisible() and button or nil
end

-- What Auction Magic has beside the reagents, from top to bottom: "Buy reagents", and
-- at each reagent a button to hunt it
local function ReagentButtons()
    local list = { BuyButton() }
    for _, button in ipairs(AuctionMagicHuntReagents or {}) do
        if button:IsVisible() then list[#list + 1] = button end
    end
    return list
end

-- nil when the selection is in the list, also because the control is gone:
-- not every recipe can be made several times
local function SelectedControl()
    return selControl and selControl:IsVisible() and selControl or nil
end

local function IsNumberBox(control)
    return control == ProfessionsFrame.CraftingPage.CreateMultipleInputBox
end

---------------------------------------------------------------- showing it

local function HideProfessionTip()
    local buy = AuctionMagicBuyReagents   -- also when it just went away
    if GameTooltip:IsOwned(marker) or (buy and GameTooltip:IsOwned(buy)) then GameTooltip:Hide() end
    for _, button in ipairs(AuctionMagicHuntReagents or {}) do
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end
end

-- The tooltip belongs to our marker: the skill buttons' own mouse-over code
-- also touches the action bars, which addon code must leave alone.
local function ShowProfessionTip(button)
    HideProfessionTip()
    if inTabs then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText(button.tooltipText)
        GameTooltip:Show()
    elseif OnOverview() then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetSpellBookItem(ProfessionsBook_GetSpellBookItemSlot(button), PLAYER_SPELLS)
        GameTooltip:Show()
    elseif FilterMenu() then
        return   -- the menu speaks for itself
    elseif SelectedTop() then
        if button == SearchBox() and button:HasFocus() then return end   -- you are typing in it
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText(TopHint(button))
        GameTooltip:Show()
    elseif tContains(ReagentButtons(), button) then
        button:GetScript("OnEnter")(button)   -- its own: what it buys and for how much, or hunts
    elseif IsNumberBox(button) then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText("Up and Down change how many to make")
        GameTooltip:Show()
    end
end

local function HideProfessionMarker()
    HideProfessionTip()
    marker:Hide()
end

-- puts the frame on whatever is selected, wherever it is now
local function RefreshProfession()
    local button
    if active then
        if inTabs then
            local tabs = Tabs()
            button = tabs[TabIndex(tabs)]
        elseif OnOverview() then
            button = SelectedCard(Cards())
        elseif FilterMenu() then
            local menu, depth = FilterMenu()
            local items = ns.MenuItems(menu)
            button = items[1] and items[ns.MenuIndex(items, depth)]
        elseif SelectedTop() then
            button = SelectedTop()
        elseif SelectedControl() then
            button = SelectedControl()
        else
            local lines = Lines()
            local node = lines[LineIndex(lines)]
            button = node and LineInView(node) and LineButton(node)
        end
    end
    if not button then
        HideProfessionMarker()
        return nil
    end
    if inTabs then
        -- the window covers the tab's left edge, and its right edge is empty
        marker:PutOn(button, 3, -3.5)
    elseif IsNumberBox(button) or button == SearchBox() then
        marker:PutOn(button, -5)   -- its border sticks out on the left
    else
        marker:PutOn(button)
    end
    if not inTabs and not OnOverview() and not FilterMenu() and not SelectedTop()
        and not SelectedControl() then
        -- the list cuts off what sticks out, and hands its buttons to other lines
        marker:SetParent(RecipeList())
        marker:SetFrameLevel(button:GetFrameLevel() + 10)
    end
    return button
end

local function ShowProfession()
    local button = RefreshProfession()
    if button then ShowProfessionTip(button) end
end

-- onto the page: the skill buttons, or the recipes; when nothing is found
-- there, the search box. The tabs when the overview is empty.
local function LeaveTabs()
    if OnOverview() then
        inTabs = #Cards() == 0
    else
        inTabs = false
        if #Lines() == 0 then selTop = SearchBox() end
    end
end

-- Another page opened: start on it, in the recipes on the first one. Until you press an
-- arrow key the game's own selection stays.
local function ProfessionPageChanged()
    selTab, selCard, selHeader, selControl, selTop = nil, nil, nil, nil, nil
    LeaveTabs()
    if active and not OnOverview() then SelectFirstLine() end
    HideProfessionTip()
end

local function ForgetProfession()
    active = false
    selTab, selCard, selHeader, selControl, selTop = nil, nil, nil, nil, nil
    HideProfessionMarker()
end

---------------------------------------------------------------- the keys

-- These four return false when there is nothing further that way.
local function MoveInTabs(dir)
    local tabs = Tabs()
    if dir == "LEFT" then
        local controls = Controls()
        local control = controls[#controls] or ReagentButtons()[1]
        if control then
            inTabs, selControl = false, control
        else
            LeaveTabs()
        end
        return not inTabs
    elseif dir == "RIGHT" then
        return false
    end
    local i = TabIndex(tabs) + (dir == "UP" and -1 or 1)
    selTab = tabs[math.max(1, math.min(i, #tabs))]
    return true
end

local function GoToTabs()
    inTabs, selTab, selControl, selTop = true, nil, nil, nil
end

local function MoveOnOverview(dir)
    local cards = Cards()
    local now = SelectedCard(cards)
    local button = now and NextButton(cards, now, dir)
    if dir == "RIGHT" and button == now then
        GoToTabs()
        return true
    end
    selCard = button
    return button ~= now
end

-- from the list to the create buttons; to those beside the reagents when there are none
local function GoToControls()
    selControl = Controls()[1] or ReagentButtons()[1]
    if selControl then selTop = nil end
end

-- returns false when the list is empty
local function GoToRecipes()
    local lines = Lines()
    if #lines == 0 then return false end
    selControl, selTop = nil, nil
    SelectLine(lines[LineIndex(lines)])   -- it may have been scrolled away
    return true
end

-- The search box, the filter and its reset cross: left and right go along them,
-- right past the last one to the tabs, down to the list.
local function MoveInTop(dir)
    if dir == "LEFT" or dir == "RIGHT" then
        local row = TopRow()
        local i = (tIndexOf(row, SelectedTop()) or 1) + (dir == "LEFT" and -1 or 1)
        if i < 1 then return false end
        if i > #row then
            GoToTabs()
        else
            selTop = row[i]
        end
    elseif dir == "DOWN" then
        if not GoToRecipes() then GoToControls() end
    end
    return true
end

-- Up and down choose, right opens what is behind a choice, left goes back.
-- Leaving the menu goes back to the filter.
local function MoveInFilterMenu(dir)
    local menu, depth = FilterMenu()
    selTop = Filter()
    ns.MoveInMenu(menu, depth, dir)
    return true
end

-- Left and right go along the create buttons, up goes to the buttons beside the
-- reagents, or back to the list without them. In the number box up and down change the
-- number. Beside the reagents up and down go from "Buy reagents" along the buttons that
-- hunt one, further down to the create buttons; left, and up from the first, to the list.
local function MoveInControls(dir)
    local control = SelectedControl()
    local beside = ReagentButtons()
    local place = tIndexOf(beside, control)
    if place then
        local nextTo = dir == "UP" and beside[place - 1] or dir == "DOWN" and beside[place + 1]
        if dir == "RIGHT" then
            GoToTabs()
        elseif nextTo then
            selControl = nextTo
        elseif dir == "DOWN" then
            local controls = Controls()
            selControl = controls[#controls] or control
        else
            GoToRecipes()
        end
    elseif dir == "LEFT" or dir == "RIGHT" then
        local controls = Controls()
        local i = tIndexOf(controls, control) + (dir == "LEFT" and -1 or 1)
        if i < 1 then
            GoToRecipes()
        elseif i > #controls then
            GoToTabs()
        else
            selControl = controls[i]
        end
    elseif IsNumberBox(control) then
        if not control:IsEnabled() then return true end
        if dir == "UP" then control:Increment() else control:Decrement() end
    elseif dir == "UP" then
        if #beside > 0 then selControl = beside[#beside] else GoToRecipes() end
    end
    return true
end

local function MoveInRecipes(dir)
    if dir == "RIGHT" then
        GoToControls()
        if not selControl then GoToTabs() end
    elseif dir == "LEFT" then
        return false
    else
        local lines = Lines()
        if #lines == 0 then
            if dir == "UP" then selTop = SearchBox() end
            return true
        end
        local i = LineIndex(lines)
        -- one scrolled out of sight is only shown first
        if LineInView(lines[i]) then
            if dir == "DOWN" and i == #lines then
                GoToControls()
                return true
            elseif dir == "UP" and i == 1 then
                selTop = SearchBox()
                return true
            end
            i = math.max(1, math.min(i + (dir == "UP" and -1 or 1), #lines))
        end
        SelectLine(lines[i])
    end
    return true
end

-- Arrow key: the first press only shows where you are, the next ones move.
-- Right past the edge of the page goes to the tabs, left comes back. On a
-- profession's page the create buttons are in between, and the search box and
-- the filter are above the list. False when there is nothing further that way.
local function MoveInProfessions(dir)
    local moved = true
    if not active then
        active = true
        ProfessionPageChanged()
    elseif FilterMenu() then   -- it lies on top of everything else
        moved = MoveInFilterMenu(dir)
    elseif inTabs then
        moved = MoveInTabs(dir)
    elseif OnOverview() then
        moved = MoveOnOverview(dir)
    elseif SelectedTop() then
        moved = MoveInTop(dir)
    elseif SelectedControl() then
        moved = MoveInControls(dir)
    else
        selControl, selTop = nil, nil
        moved = MoveInRecipes(dir)
    end
    ShowProfession()
    return moved
end

-- What the game's secure button must do to use a skill: cast its spell, or
-- click its button when that profession is already open behind the overview.
local function UseSkill(slot, skillLine, button)
    local info = C_SpellBook.GetSpellBookItemInfo(slot, PLAYER_SPELLS)
    if not info or not info.spellID then return nil end
    if info.isPassive then
        Warn("This skill always works, there is nothing to press.")
        return nil
    end
    if Professions.IsSelectedProfession(skillLine)
        and C_TradeSkillUI.CanTradeSkillShowCraftingUI(info.spellID) then
        return "click", button
    end
    return "spell", info.spellID
end

local function PressTab()
    local tabs = Tabs()
    local tab = tabs[TabIndex(tabs)]
    if IsOpenTab(tab) then
        LeaveTabs()
        ShowProfession()
        return nil
    elseif tab == ProfessionsFrame.ProfessionsOverviewTab then
        return "overview"
    end
    local button
    for _, card in ipairs(Cards()) do
        if card:GetID() == 1 and card:GetParent().skillLine == tab.skillLine then button = card end
    end
    return UseSkill(tab.spellOffsetIndex + 1, tab.skillLine, button)
end

local function PressCreate(button)
    if button:IsEnabled() then return "click", button end
    Warn(button.tooltipText or "You can't make this right now.")
    return nil
end

local function PressRecipe()
    local lines = Lines()
    local node = lines[LineIndex(lines)]
    if not node then return nil end
    if not LineInView(node) then   -- crafting uses up reagents: never unseen
        SelectLine(node)
        ShowProfession()
        return nil
    end
    if HeaderKey(node) then   -- folds the category, or unfolds it
        selHeader = HeaderKey(node)
        LineButton(node):Click()
        return nil
    end
    local create = ProfessionsFrame.CraftingPage.CreateButton
    if not create:IsShown() then
        Warn(node:GetData().recipeInfo.learned and "You can't make this here."
            or "You haven't learned this yet.")
        return nil
    end
    return PressCreate(create)
end

-- Enter in the search box puts the cursor in it, on the filter opens its menu,
-- and on the cross resets the filters.
local function PressTop(control)
    if control == SearchBox() then
        control:SetFocus()
        HideProfessionTip()
        return nil
    elseif control == Filter() then
        if not control:IsEnabled() then
            Warn("The filters can't be changed right now.")
            return nil
        end
        control:SetMenuOpen(true)
        ShowProfession()
        return nil
    end
    selTop = Filter()   -- the cross goes away
    return "click", control
end

-- Enter: what the secure button has to do, as its type of action and what to
-- do it with; nil when there is nothing left for it to do.
local function PressInProfessions()
    if not active then return nil end
    local menu, depth = FilterMenu()
    if menu then
        local item = ns.PressInMenu(menu, depth)
        ShowProfession()   -- a submenu may have opened
        if item then return "click", item end
        return nil
    end
    if inTabs then return PressTab() end
    if not OnOverview() then
        if SelectedTop() then return PressTop(SelectedTop()) end
        local control = SelectedControl()
        if not control then return PressRecipe() end
        if control == BuyButton() then
            if control:IsEnabled() then return "click", control end
            Warn(AuctionHouseFrame and AuctionHouseFrame:IsShown() and "There is nothing to buy right now."
                or "Open the auction house to buy reagents.")
            return nil
        end
        if tContains(ReagentButtons(), control) then
            if control:IsEnabled() then return "click", control end
            Warn(control.disableTooltipTitle)
            return nil
        end
        -- the number box makes as many as it says, like the button beside it
        return PressCreate(IsNumberBox(control) and ProfessionsFrame.CraftingPage.CreateButton or control)
    end
    local card = SelectedCard(Cards())
    if not card then return nil end
    return UseSkill(ProfessionsBook_GetSpellBookItemSlot(card), card:GetParent().skillLine, card)
end

-- a recipe was selected, maybe with the mouse
local function RecipeSelected()
    selHeader = nil
end

-- the cursor went into the search box, maybe with the mouse
local function SearchFocused()
    active, inTabs, selControl, selTop = true, false, nil, SearchBox()
    HideProfessionTip()
end

-- Enter in the search box: on to what was found, once the list shows it
local function SearchDone()
    C_Timer.After(0, function()
        if not ProfessionsFrame:IsVisible() or OnOverview() or SelectedTop() ~= SearchBox() then return end
        if GoToRecipes() then ShowProfession() end
    end)
end

-- shared with the other KeyboardNavigator files
ns.ProfessionActive      = function() return active end
ns.ProfessionPageChanged = ProfessionPageChanged
ns.RefreshProfession     = RefreshProfession
ns.ShowProfession        = ShowProfession
ns.HideProfessionMarker  = HideProfessionMarker
ns.ForgetProfession      = ForgetProfession
ns.MoveInProfessions     = MoveInProfessions
ns.PressInProfessions    = PressInProfessions
ns.RecipeSelected        = RecipeSelected
ns.SearchFocused         = SearchFocused
ns.SearchDone            = SearchDone
