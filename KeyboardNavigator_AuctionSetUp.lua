-- Finding everything in the auction house that can be selected: once when the game
-- has loaded the window, and on every visit what other addons put there.
local ADDON, ns = ...
-- from the files loaded before this one
local RefreshAuction = ns.RefreshAuction

local auction     = ns.auction
local isMagicList = auction.isMagicList
local isMagic     = auction.isMagic
local endsAt      = auction.endsAt
local controls    = auction.controls
local onlyEnabled = auction.onlyEnabled
local flush       = auction.flush
local hints       = auction.hints
local HookBox     = auction.HookBox
local Chain       = auction.Chain
local GoToResults = auction.GoToResults

-- once, when the game has loaded the window
local function SetUpAuction()
    local house = AuctionHouseFrame
    auction.house = house
    local bar, buy, stack = house.SearchBar, house.ItemBuyFrame, house.CommoditiesBuyFrame
    local mine = house.AuctionsFrame
    auction.searchBox, auction.filter = bar.SearchBox, bar.FilterButton
    auction.results, auction.categories = house.BrowseResultsFrame.ItemList, house.CategoriesList
    auction.lists = { auction.categories, auction.results, buy.ItemList, stack.ItemList, house.ItemSellList,
        house.CommoditiesSellList, mine.SummaryList, mine.AllAuctionsList, mine.BidsList,
        mine.ItemList, mine.CommoditiesList }

    local function Add(control, hint)
        controls[#controls + 1] = control
        hints[control] = hint
    end
    local function AddEnabled(control)
        Add(control)
        onlyEnabled[control] = true
    end

    Add(auction.searchBox, "Enter: type what to search for")
    AddEnabled(bar.FavoritesSearchButton)
    Add(auction.filter)
    Add(auction.filter.ClearFiltersButton, "Clear the filters")
    Add(bar.SearchButton)
    for _, tab in ipairs({ house.BuyTab, house.SellTab, house.AuctionsTab, mine.AuctionsTab, mine.BidsTab }) do
        AddEnabled(tab)   -- the tab you are on is switched off
    end
    for _, list in ipairs(auction.lists) do
        if list.RefreshFrame then AddEnabled(list.RefreshFrame.RefreshButton) end
    end

    Add(buy.BackButton)
    Add(stack.BackButton)
    Add(buy.ItemDisplay.FavoriteButton, "Favorite")
    Add(stack.BuyDisplay.ItemDisplay.FavoriteButton, "Favorite")
    Add(stack.BuyDisplay.QuantityInput.InputBox, "Enter: type how many to buy")
    Add(stack.BuyDisplay.BuyButton)
    flush[stack.BuyDisplay.QuantityInput.InputBox] = true
    Chain({ stack.BuyDisplay.QuantityInput.InputBox }, stack.BuyDisplay.BuyButton)

    for _, page in ipairs({ buy, mine }) do
        local amount = page.BidFrame.BidAmount
        local boxes = { amount.gold, amount.silver, amount.copper }
        for _, box in ipairs(boxes) do AddEnabled(box) end
        Add(page.BidFrame.BidButton)
        Add(page.BuyoutFrame.BuyoutButton)
        Chain(boxes, page.BidFrame.BidButton)
    end
    Add(mine.CancelAuctionButton)

    for _, page in ipairs({ house.ItemSellFrame, house.CommoditiesSellFrame }) do
        Add(page.ItemDisplay.ItemButton, "Enter: choose an item from your bags")
        local boxes = { page.QuantityInput.InputBox }
        for _, price in ipairs({ page.SecondaryPriceInput or false, page.PriceInput }) do
            if price then
                local money = price.MoneyInputFrame
                boxes[#boxes + 1] = money.GoldBox
                boxes[#boxes + 1] = money.SilverBox
                boxes[#boxes + 1] = money.CopperBox
            end
        end
        for _, box in ipairs(boxes) do
            AddEnabled(box)
            flush[box] = true
        end
        AddEnabled(page.QuantityInput.MaxButton)
        Add(page.Duration.Dropdown, "Enter changes how long it stays up")
        Add(page.PostButton)
        if page.BuyoutModeCheckButton then Add(page.BuyoutModeCheckButton) end
        Chain(boxes, page.PostButton)
    end

    HookBox(auction.searchBox, GoToResults)   -- the game itself starts the search
end

-- the words another addon put next to its checkbox, if any
local function CheckLabel(check)
    for _, region in ipairs({ check:GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            local text = region:GetText()
            if text and text ~= "" then return text end
        end
    end
    return nil
end

-- Checkboxes other addons put on the search bar, such as "Vendor > AH". They
-- may be made after SetUpAuction, so this looks again on every visit.
local function AddAddonChecks()
    for _, child in ipairs({ auction.house.SearchBar:GetChildren() }) do
        if child:GetObjectType() == "CheckButton" and not tContains(controls, child) then
            controls[#controls + 1] = child
            local label = CheckLabel(child)
            hints[child] = label and ("Enter: tick or untick " .. label) or "Enter: tick or untick"
        end
    end
end

-- Auction Magic's windows beside the auction house: a panel with a spending
-- limit, boxes for the least profit and buttons, and under it a window per category with a title that folds
-- it, a Scan button and a list. It makes them on the first visit.
local function AddMagic()
    local panel = AuctionMagicFrame
    if not (panel and panel.Windows) then return end
    -- The button that opens them lies on the auction house's title bar, so it counts
    -- as part of the auction house: up from the search bar leads there.
    local toggle = panel.ToggleButton
    if toggle and not tContains(controls, toggle) then
        controls[#controls + 1] = toggle
        hints[toggle] = "Enter: open or close Auction Magic"
    end
    local function Add(control, hint)
        if not control or isMagic[control] then return end
        isMagic[control] = true
        controls[#controls + 1] = control
        hints[control] = hint
    end
    if panel.LimitBox and not isMagic[panel.LimitBox] then
        Add(panel.LimitBox, "Enter: type the most to spend, such as 1g 20s")
        HookBox(panel.LimitBox)
    end
    for i, box in ipairs(panel.ProfitBoxes or {}) do   -- gold, silver and copper
        Add(box, "Enter: type the least profit, in " .. (({ "gold", "silver", "copper" })[i] or "coins"))
        HookBox(box)
    end
    for _, button in ipairs(panel.Buttons or {}) do Add(button) end
    for _, window in ipairs(panel.Windows) do
        Add(window.Title, "Enter: fold or unfold " .. window.category)
        Add(window.ScanButton, "Enter: scan " .. window.category .. ", or stop")
        endsAt[window.Title] = window.ScanButton
        local list = window.Body
        if list and list.ScrollBox and not isMagic[list] then
            isMagic[list], isMagicList[list] = true, true
            auction.lists[#auction.lists + 1] = list
        end
    end
end

-- What opens Auction Magic's Hunter window (KeyboardNavigator_Hunter.lua) and adds an item
-- to it. These buttons lie on the auction house itself.
local function AddHunter()
    local hunter = AuctionMagicHunterFrame
    if not (hunter and hunter.ToggleButton) or tContains(controls, hunter.ToggleButton) then return end
    controls[#controls + 1] = hunter.ToggleButton
    hints[hunter.ToggleButton] = "Enter: open or close the Hunter window"
    for _, button in ipairs(hunter.HuntButtons) do
        controls[#controls + 1] = button
        hints[button] = "Enter: add this item to the Hunter window"
        onlyEnabled[button] = true   -- greyed out once it is there
    end
end

-- Auction Magic's row of buttons under "Create Auction", which put up one of an item for
-- less than the lowest price. They stay selectable while greyed out: Enter says why.
local function AddCuts()
    for _, button in ipairs(AuctionMagicCutButtons or {}) do
        if not tContains(controls, button) then
            controls[#controls + 1] = button
            hints[button] = "Enter: put up one for " .. button.cut .. "c less than the lowest price"
        end
    end
end

-- every visit starts on the search box
local function StartAuction()
    AddAddonChecks()
    AddMagic()
    AddHunter()
    AddCuts()
    auction.selected = auction.searchBox
    RefreshAuction(false)
end

-- shared with the other KeyboardNavigator files
ns.SetUpAuction = SetUpAuction
ns.StartAuction = StartAuction
