-- What Enter does with whatever is selected in the auction house, exactly like a
-- mouse click, and putting an item from your bags up for sale.
local ADDON, ns = ...
-- from the files loaded before this one
local Warn           = ns.Warn
local RefreshAuction = ns.RefreshAuction

local auction      = ns.auction
local rows         = auction.rows
local isMagicList  = auction.isMagicList
local IsList       = auction.IsList
local IsBox        = auction.IsBox
local RowIndex     = auction.RowIndex
local RowButton    = auction.RowButton
local RowInView    = auction.RowInView
local Cell         = auction.Cell
local SalePage     = auction.SalePage
local Current      = auction.Current
local Select       = auction.Select
local SelectRow    = auction.SelectRow
local HookBox      = auction.HookBox
local HookMagicBox = auction.HookMagicBox

local DURATIONS = 3   -- the game offers three lengths for an auction

-- the page with auctions to bid on, buy or cancel, or nil
local function DealPage()
    for _, page in ipairs({ auction.house.ItemBuyFrame, auction.house.AuctionsFrame }) do
        if page:IsVisible() then return page end
    end
    return nil
end

local function DealList(page)
    for _, list in ipairs({ page.ItemList, page.AllAuctionsList, page.BidsList, page.CommoditiesList }) do
        if list:IsVisible() then return list end
    end
    return nil
end

-- a search was sent: wait for its results
local function GoToResults()
    rows[auction.results] = 1
    Select(auction.results)
end

local function WhyNot(button)
    -- the game keeps its reasons in different places, and sometimes has none
    for _, reason in ipairs({ button.disableTooltipTitle or "", button.tooltip or "" }) do
        if type(reason) == "string" and reason ~= "" then return reason end
    end
    return "That isn't possible right now."
end

-- Enter on a category picks it, which also opens what is in it, and searches
-- there; the game's own Search button is far away. Once more lets go of it.
local function PressCategory(button)
    local line = button:GetElementData()
    local place = line.categoryIndex or line.subCategoryIndex or line.subSubCategoryIndex
    local picked = not line.selected
    button:Click()
    if picked and not auction.categories:IsWoWTokenCategorySelected() then
        rows[auction.results] = 1
        auction.house.SearchBar:StartSearch()
    end
    -- other categories opened or closed, so it may have moved
    local index = auction.categories.ScrollBox:FindElementDataIndexByPredicate(function(other)
        return other.type == line.type and place
            == (other.categoryIndex or other.subCategoryIndex or other.subSubCategoryIndex)
    end)
    SelectRow(auction.categories, index or 1)
end

-- an auction was chosen: on to the button that does something with it
local function GoToDeal(page)
    local cancel = page.CancelAuctionButton
    local buyout, bid = page.BuyoutFrame.BuyoutButton, page.BidFrame.BidButton
    for _, button in ipairs({ buyout, bid, cancel }) do
        if button:IsVisible() and button:IsEnabled() then
            Select(button)
            return
        end
    end
    Warn(cancel and cancel:IsVisible() and "You can't cancel this auction." or WhyNot(buyout))
end

local function PressRow(list)
    local index = RowIndex(list)
    if not index then return end
    if not RowInView(list, index) then   -- never unseen
        SelectRow(list, index)
        return
    end
    local button = RowButton(list, index)
    if list == auction.categories then
        PressCategory(button)
        return
    end
    button:Click()
    if list == auction.results then
        rows[auction.house.ItemBuyFrame.ItemList] = nil
        RefreshAuction(true)   -- starts on the page that opened
    elseif list == auction.house.AuctionsFrame.SummaryList then
        for _, other in ipairs(auction.lists) do
            if other ~= list and other:GetParent() == auction.house.AuctionsFrame then rows[other] = nil end
        end
    elseif list == auction.house.CommoditiesBuyFrame.ItemList then   -- as many as up to this price
        Select(auction.house.CommoditiesBuyFrame.BuyDisplay.QuantityInput.InputBox)
    elseif SalePage() then   -- takes over this price
        Select(SalePage().PriceInput.MoneyInputFrame.GoldBox)
    elseif DealPage() then
        GoToDeal(DealPage())
    end
end

local function PressButton(button)
    if not button:IsEnabled() then
        Warn(WhyNot(button))
        return
    end
    local bar = auction.house.SearchBar
    button:Click()
    if button == bar.SearchButton or button == bar.FavoritesSearchButton then
        GoToResults()
    elseif button == auction.filter.ClearFiltersButton then
        Select(auction.filter)
    elseif ns.asking and DealPage() then
        -- the game asks whether you are sure; after that the list is next
        Select(DealList(DealPage()))
    elseif SalePage() and button == SalePage().PostButton and not SalePage():GetItem() then
        Select(SalePage().ItemDisplay.ItemButton)   -- it was posted: on to the next one
    else
        RefreshAuction(true)
    end
end

-- Enter on an Auction Magic line: type in its box, or press its Buy button
local function PressMagic(magic)
    local index = RowIndex(magic)
    if not index then return end
    if not RowInView(magic, index) then   -- never unseen
        SelectRow(magic, index)
        return
    end
    local cell = Cell(magic, RowButton(magic, index))
    if IsBox(cell) then
        HookMagicBox(cell)
        cell:SetFocus()
    else
        PressButton(cell)
    end
end

-- Enter presses whatever is selected, or puts the cursor in it. Returns whether
-- the next step is in the bags.
local function PressInAuction()
    local target = Current()
    if not target then return false end
    local page = SalePage()
    if isMagicList[target] then
        PressMagic(target)
    elseif IsList(target) then
        PressRow(target)
    elseif IsBox(target) then
        HookBox(target)
        target:SetFocus()
    elseif target == auction.filter then
        auction.filter:SetMenuOpen(true)
        RefreshAuction(true)
    elseif auction.filter:IsMenuOpen() then
        target:GetElementDescription():Pick(MenuInputContext.MouseButton, "LeftButton")
    elseif page and target == page.ItemDisplay.ItemButton then
        return true
    elseif page and target == page.Duration.Dropdown then
        page.Duration:SetDuration(page.Duration:GetDuration() % DURATIONS + 1)
        target:GenerateMenu()   -- shows the new one
    else
        PressButton(target)
    end
    return false
end

-- Puts the item of a bag slot up for sale; the game opens the right page and
-- says why when an item can't be sold. Returns whether it worked.
local function PutUpForSale(button)
    local item = ItemLocation:CreateFromBagAndSlot(button:GetBagID(), button:GetID())
    if not item:IsValid() or not C_AuctionHouse.IsSellItemValid(item) then return false end
    AuctionHouseFrame:SetPostItem(item)
    local page = SalePage()
    if not page or page:GetItem() ~= item then
        Warn("That item can't be put up right now. Try again in a moment.")
        return false
    end
    auction.selected = nil
    return true
end

-- shared with the other KeyboardNavigator_Auction files
auction.GoToResults = GoToResults

-- shared with the other KeyboardNavigator files
ns.PressInAuction = PressInAuction
ns.PutUpForSale   = PutUpForSale
