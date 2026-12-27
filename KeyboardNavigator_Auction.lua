-- Everything you can press in the auction house: which control or line is
-- selected, moving the selection and pressing it, exactly like a mouse click.
-- The window has many pages, so there is no fixed order: an arrow goes to
-- whatever is nearest on screen that way. A list counts as one thing, with a
-- selected line of its own.
-- The game loads this window when you first visit an auctioneer, so nothing
-- here may touch AuctionHouseFrame before SetUpAuction.
local ADDON, ns = ...
-- from the files loaded before this one
local InView  = ns.InView
local Warn    = ns.Warn
local TipLost = ns.TipLost

local DURATIONS = 3   -- the game offers three lengths for an auction

local marker = ns.NewMarker()
local selected        -- control or list, or nil to start afresh on this page
local rows = {}       -- list -> place of its selected line
local fromMenu        -- whether the filter menu was open a moment ago
local marked          -- what the frame is on: a control or a list's line
local tipFor          -- what our tooltip was last shown for
local tipOpened       -- whether that had a tooltip at all

-- filled by SetUpAuction
local house, searchBox, results, categories, filter
local isMagicList = {}   -- Auction Magic's lists of items a vendor pays more for, if that addon is on
local isMagic = {}       -- everything in Auction Magic's windows, its lists too
local magicCol = "BUY"   -- on a line of those lists: its quantity box ("QTY") or its Buy button ("BUY")
local endsAt = {}        -- control -> the one lying on its right end
local controls = {}   -- everything that isn't a list, a column header or in the menu
local lists = {}
local onlyEnabled = {}   -- controls that are left out while greyed out
local flush = {}         -- number boxes whose border doesn't stick out on the left
local hints = {}         -- control -> what Enter does there

---------------------------------------------------------------- what there is

local function AuctionOpen()
    return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsVisible()
end

local function IsList(target)
    return target.ScrollBox ~= nil
end

local function IsBox(target)
    return target:GetObjectType() == "EditBox"
end

-- only the headers of columns know what they sort by
local function IsHeader(target)
    return target.sortOrder ~= nil
end

local function Count(list)
    return list.ScrollBox:GetDataProviderSize()
end

-- place of a list's selected line, or nil while the list is empty
local function RowIndex(list)
    local count = Count(list)
    return count > 0 and math.min(rows[list] or 1, count) or nil
end

-- only lines scrolled into view have a button
local function RowButton(list, index)
    local data = list.ScrollBox:FindElementData(index)
    return data and list.ScrollBox:FindFrame(data)
end

local function RowInView(list, index)
    return InView(list.ScrollBox, RowButton(list, index))
end

-- A line of Auction Magic's lists is never selected itself, only its quantity
-- box or its Buy button; anything else is the line.
local function Cell(list, button)
    if not isMagicList[list] or not button then return button end
    local cell = magicCol == "QTY" and button.Qty or button.BuyBtn
    return cell or button
end

-- the page for selling an item, or nil; stacking items have a page of their own
local function SalePage()
    for _, page in ipairs({ house.ItemSellFrame, house.CommoditiesSellFrame }) do
        if page:IsVisible() then return page end
    end
    return nil
end

-- the page with auctions to bid on, buy or cancel, or nil
local function DealPage()
    for _, page in ipairs({ house.ItemBuyFrame, house.AuctionsFrame }) do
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

-- the choices in the open filter menu
local function MenuItems()
    local list = {}
    local menu = Menu.GetManager():GetOpenMenu()
    if not menu then return list end
    for _, frame in ipairs({ menu:GetChildren() }) do
        if frame:IsVisible() and frame.GetElementDescription then
            if frame.MinLevel then
                list[#list + 1] = frame.MinLevel
                list[#list + 1] = frame.MaxLevel
            elseif frame:GetElementDescription():IsCheckbox() then
                list[#list + 1] = frame
            end
        end
    end
    return list
end

-- Everything that can be selected now. The game's "Buy now?" window and the
-- filter menu lie on top, so while one is open nothing else counts.
local function Targets()
    local list = {}
    local dialog = house.BuyDialog
    if dialog:IsVisible() then
        for _, button in ipairs({ dialog.BuyNowButton, dialog.CancelButton, dialog.OkayButton }) do
            if button:IsVisible() then list[#list + 1] = button end
        end
        return list
    end
    if filter:IsMenuOpen() then return MenuItems() end

    for _, control in ipairs(controls) do
        if control:IsVisible() and (not onlyEnabled[control] or control:IsEnabled()) then
            list[#list + 1] = control
        end
    end
    for _, widget in ipairs(lists) do
        if widget:IsVisible() then
            if Count(widget) > 0 then
                list[#list + 1] = widget
                if widget.tableBuilder then
                    for header in widget.tableBuilder:EnumerateHeaders() do
                        if header:IsVisible() and header:IsEnabled() then list[#list + 1] = header end
                    end
                end
            elseif widget == selected then   -- its lines are still on their way
                list[#list + 1] = widget
            end
        end
    end
    return list
end

---------------------------------------------------------------- where it starts

-- where a sale starts: choosing an item, then how many and for how much
local function StartOfSale(page)
    if not page:GetItem() then return page.ItemDisplay.ItemButton end
    if page.QuantityInput:IsVisible() then return page.QuantityInput.InputBox end
    return page.PriceInput.MoneyInputFrame.GoldBox
end

local function Start(targets)
    local dialog = house.BuyDialog
    if dialog:IsVisible() then
        return dialog.OkayButton:IsVisible() and dialog.OkayButton or dialog.BuyNowButton
    end
    if filter:IsMenuOpen() then
        fromMenu = true
        return targets[1]
    end
    if fromMenu then
        fromMenu = false
        if filter:IsVisible() then return filter end
    end
    if house.ItemBuyFrame:IsVisible() then return house.ItemBuyFrame.ItemList end
    if house.CommoditiesBuyFrame:IsVisible() then
        return house.CommoditiesBuyFrame.BuyDisplay.QuantityInput.InputBox
    end
    if results:IsVisible() then return Count(results) > 0 and results or searchBox end
    if SalePage() then return StartOfSale(SalePage()) end
    if house.AuctionsFrame:IsVisible() then return house.AuctionsFrame.SummaryList end
    return targets[1]
end

-- What is selected and everything else there is. When the selected thing is
-- gone, because another page opened, the selection starts afresh.
local function Current()
    local targets = Targets()
    if selected and not tContains(targets, selected) then selected = nil end
    if not selected then selected = Start(targets) end
    return selected, targets
end

---------------------------------------------------------------- showing it

local function HideAuctionTip()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    tipFor, tipOpened = nil, false
end

-- The tooltip belongs to our marker, not to the line: the line's own mouse-over
-- code would also change the mouse pointer.
local function ShowAuctionTip(target, rowData)
    HideAuctionTip()
    tipFor = rowData or target
    if rowData then
        if not (rowData.itemLink or rowData.itemKey) then return end
        AuctionHouseUtil.SetAuctionHouseTooltip(marker, rowData)
        if GameTooltip:IsOwned(marker) and GameTooltip:IsShown() then
            GameTooltip_ShowCompareItem(GameTooltip)
        end
        return
    end
    local page = SalePage()
    local item = page and target == page.ItemDisplay.ItemButton and page:GetItem()
    if item and item:IsValid() then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(C_Item.GetItemLink(item))
        GameTooltip:Show()
    elseif hints[target] then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText(hints[target])
        GameTooltip:Show()
    end
end

local function HideAuctionMarker()
    HideAuctionTip()
    marker:Hide()
    marked = nil
end

local function PutMarker(target, button)
    if IsBox(button) and not flush[button] then
        marker:PutOn(button, -5)   -- its border sticks out on the left
    else
        marker:PutOn(button)
    end
    if IsList(target) then
        -- the list cuts off what sticks out, and hands its buttons to other lines
        marker:SetParent(target)
        marker:SetFrameLevel(button:GetFrameLevel() + 10)
    end
end

-- Puts the frame on whatever is selected, wherever it is now. This runs many
-- times a second, so it only touches what changed. "moved" is whether a key was
-- pressed; otherwise a tooltip the mouse opened is left alone.
local function RefreshAuction(moved)
    local target = Current()
    local button = target
    if target and IsList(target) then
        local index = RowIndex(target)
        button = index and RowInView(target, index) and RowButton(target, index) or nil
    end
    if not button then
        HideAuctionMarker()
        return
    end
    local cell = Cell(target, button)
    if cell ~= marked or not marker:IsShown() then
        PutMarker(target, cell)
        marked = cell
    end
    local rowData = IsList(target) and button.rowData or nil
    if isMagicList[target] then   -- its lines keep the auction house's own result
        local data = button.GetElementData and button:GetElementData()
        rowData = data and data.result or nil
    end
    local lost = TipLost()
    local free = lost or GameTooltip:IsOwned(marker)
    if moved or (free and tipFor ~= (rowData or target)) or (lost and tipOpened) then
        ShowAuctionTip(target, rowData)
        tipOpened = GameTooltip:IsOwned(marker) and GameTooltip:IsShown()
    end
end

-- The game takes the tooltip for things in the world in here. Taking it back at
-- once, before anything is drawn, keeps it from blinking.
hooksecurefunc(GameTooltip, "SetWorldCursor", function()
    if tipOpened and marker:IsVisible() then RefreshAuction(false) end
end)

---------------------------------------------------------------- moving

local function Select(target)
    selected = target
    RefreshAuction(true)
end

-- scrolls to a line of a list and selects it
local function SelectRow(list, index)
    rows[list] = index
    list.ScrollBox:ScrollToElementDataIndex(index,
        ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    Select(list)
end

-- the sides of something in screen units, so differently scaled things compare
local function Sides(frame)
    local left, bottom, width, height = frame:GetRect()
    if not left then return nil end
    local over = endsAt[frame] and endsAt[frame]:GetLeft()
    if over then width = over - left end
    local scale = frame:GetEffectiveScale()
    return { left = left * scale, right = (left + width) * scale,
        bottom = bottom * scale, top = (bottom + height) * scale, scale = scale }
end

-- for a list that is its selected line when leaving it, all of it when going there
local function SidesFrom(target)
    if IsList(target) then
        local index = RowIndex(target)
        return Sides(index and RowInView(target, index) and Cell(target, RowButton(target, index)) or target.ScrollBox)
    end
    return Sides(target)
end

-- how far apart two stretches are, 0 when they overlap
local function Gap(low1, high1, low2, high2)
    return math.max(0, low2 - high1, low1 - high2)
end

-- Nearest thing in a direction, or nil. Left and right keep to the same height,
-- except between lists: column headers make one start lower than the other.
local function Nearest(from, targets, dir)
    local a = SidesFrom(from)
    if not a then return nil end
    local sideways = dir == "LEFT" or dir == "RIGHT"
    -- the cross that clears the filters overlaps its button
    local slack = (sideways and 15 or 3) * a.scale
    local best, bestScore
    for _, target in ipairs(targets) do
        local b = target ~= from and Sides(IsList(target) and target.ScrollBox or target)
        -- a list is nearer than its headers, unless you are in those
        if b and sideways and IsHeader(target) and not IsHeader(from) then b = nil end
        -- to and from Auction Magic's windows only sideways, but then at any height
        local across = (isMagic[from] or false) ~= (isMagic[target] or false)
        if across and not sideways then b = nil end
        if b then
            local ahead, aside, askew
            if dir == "LEFT" then ahead = a.left - b.right
            elseif dir == "RIGHT" then ahead = b.left - a.right
            elseif dir == "UP" then ahead = b.bottom - a.top
            else ahead = a.bottom - b.top end
            if sideways then
                aside = Gap(a.bottom, a.top, b.bottom, b.top)
                askew = math.abs(a.bottom + a.top - b.bottom - b.top) / 2
            else
                aside = Gap(a.left, a.right, b.left, b.right)
                askew = math.abs(a.left + a.right - b.left - b.right) / 2
            end
            if IsList(target) then askew = 0 end
            if ahead >= -slack and (not sideways or aside == 0 or across or IsList(from) and IsList(target)) then
                local score = math.max(0, ahead) + aside + 0.1 * askew
                if not bestScore or score < bestScore then best, bestScore = target, score end
            end
        end
    end
    return best
end

-- Into a list: from above its first line in view, from below the last one. From
-- the side the line you were on, or else the one at the same height.
local function EnterList(list, from, dir)
    local index = RowIndex(list)
    local sideways = dir == "LEFT" or dir == "RIGHT"
    -- Auction Magic's lines: from the left onto the box, from the right onto Buy
    if isMagicList[list] and sideways then magicCol = dir == "RIGHT" and "QTY" or "BUY" end
    if sideways and rows[list] and RowInView(list, index) then
        SelectRow(list, index)
        return
    end
    local a = SidesFrom(from)
    local best, bestGap
    for i = 1, Count(list) do
        local b = RowInView(list, i) and Sides(RowButton(list, i))
        if b then
            local gap
            if dir == "DOWN" then gap = i
            elseif dir == "UP" then gap = -i
            else gap = math.abs(a.bottom + a.top - b.bottom - b.top) end
            if not bestGap or gap < bestGap then best, bestGap = i, gap end
        end
    end
    SelectRow(list, best or index)
end

-- Arrow key. False when there is nothing further that way.
local function MoveInAuction(dir)
    local target, targets = Current()
    if not target then return false end
    -- on an Auction Magic line, left and right go between its box and its Buy button
    if isMagicList[target] and RowIndex(target) and RowInView(target, RowIndex(target)) then
        if dir == "RIGHT" and magicCol == "QTY" then
            magicCol = "BUY"
            RefreshAuction(true)
            return true
        elseif dir == "LEFT" and magicCol == "BUY" then
            magicCol = "QTY"
            RefreshAuction(true)
            return true
        end
    end
    if IsList(target) and (dir == "UP" or dir == "DOWN") then
        local index = RowIndex(target)
        if not index then
            if target == results and dir == "UP" then   -- nothing was found
                Select(searchBox)
                return true
            end
        elseif not RowInView(target, index) then   -- scrolled away: only show it
            SelectRow(target, index)
            return true
        else
            local to = index + (dir == "UP" and -1 or 1)
            if to >= 1 and to <= Count(target) then
                SelectRow(target, to)
                return true
            end
        end
    end

    local to = Nearest(target, targets, dir)
    if dir == "LEFT" and to == categories then   -- the way back comes first
        for _, page in ipairs({ house.ItemBuyFrame, house.CommoditiesBuyFrame }) do
            if page.BackButton:IsVisible() and target ~= page.BackButton then to = page.BackButton end
        end
    end
    if not to then
        if house.BuyDialog:IsVisible() then return true end   -- answer it first
        if filter:IsMenuOpen() and (dir == "LEFT" or dir == "RIGHT") then
            filter:CloseMenu()
            RefreshAuction(true)
            return true
        end
        return false
    end
    if IsList(to) then EnterList(to, target, dir) else Select(to) end
    return true
end

---------------------------------------------------------------- pressing

-- a search was sent: wait for its results
local function GoToResults()
    rows[results] = 1
    Select(results)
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
    if picked and not categories:IsWoWTokenCategorySelected() then
        rows[results] = 1
        house.SearchBar:StartSearch()
    end
    -- other categories opened or closed, so it may have moved
    local index = categories.ScrollBox:FindElementDataIndexByPredicate(function(other)
        return other.type == line.type and place
            == (other.categoryIndex or other.subCategoryIndex or other.subSubCategoryIndex)
    end)
    SelectRow(categories, index or 1)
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
    if list == categories then
        PressCategory(button)
        return
    end
    button:Click()
    if list == results then
        rows[house.ItemBuyFrame.ItemList] = nil
        RefreshAuction(true)   -- starts on the page that opened
    elseif list == house.AuctionsFrame.SummaryList then
        for _, other in ipairs(lists) do
            if other ~= list and other:GetParent() == house.AuctionsFrame then rows[other] = nil end
        end
    elseif list == house.CommoditiesBuyFrame.ItemList then   -- as many as up to this price
        Select(house.CommoditiesBuyFrame.BuyDisplay.QuantityInput.InputBox)
    elseif SalePage() then   -- takes over this price
        Select(SalePage().PriceInput.MoneyInputFrame.GoldBox)
    elseif DealPage() then
        GoToDeal(DealPage())
    end
end

local HookBox, HookMagicBox

local function PressButton(button)
    if not button:IsEnabled() then
        Warn(WhyNot(button))
        return
    end
    local bar = house.SearchBar
    button:Click()
    if button == bar.SearchButton or button == bar.FavoritesSearchButton then
        GoToResults()
    elseif button == filter.ClearFiltersButton then
        Select(filter)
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
    elseif target == filter then
        filter:SetMenuOpen(true)
        RefreshAuction(true)
    elseif filter:IsMenuOpen() then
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
    selected = nil
    return true
end

---------------------------------------------------------------- typing

-- While you type, the box has all keys. Up and down leave it, and so does Enter,
-- which goes on to the next thing to fill in or press.
local hooked = {}
function HookBox(box, onEnter)
    if hooked[box] then return end
    hooked[box] = true
    box:HookScript("OnEditFocusGained", function()
        if not AuctionOpen() then return end
        selected = box
        if not ns.auctioning then ns.GoToWindow("auction") end   -- you clicked in it
    end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not ns.auctioning or (key ~= "UP" and key ~= "DOWN") then return end
        box:ClearFocus()
        MoveInAuction(key)
    end)
    box:HookScript("OnEnterPressed", function()
        if not AuctionOpen() then return end
        box:ClearFocus()
        if onEnter then onEnter() end
    end)
end

-- the list whose line a quantity box is on now
local function MagicListOf(box)
    local frame = box:GetParent()
    while frame do
        if isMagicList[frame] then return frame end
        frame = frame:GetParent()
    end
    return nil
end

-- The quantity box of an Auction Magic line. Its lines are reused as the list
-- scrolls, so the box stands for whichever line it is on when you type in it.
-- Up and down leave it for the line above or below; Enter goes on to its Buy.
function HookMagicBox(box)
    if hooked[box] then return end
    hooked[box] = true
    box:HookScript("OnEditFocusGained", function(self)
        local magic = AuctionOpen() and MagicListOf(self)
        if not magic then return end
        local row = self:GetParent()
        local index = row.GetElementDataIndex and row:GetElementDataIndex()
        if index then rows[magic] = index end
        selected, magicCol = magic, "QTY"
        if not ns.auctioning then ns.GoToWindow("auction") end   -- you clicked in it
        RefreshAuction(true)
    end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not ns.auctioning or (key ~= "UP" and key ~= "DOWN") then return end
        box:ClearFocus()
        MoveInAuction(key)
    end)
    box:HookScript("OnEnterPressed", function()
        local magic = AuctionOpen() and MagicListOf(box)
        if not magic then return end
        box:ClearFocus()
        magicCol = "BUY"
        Select(magic)
    end)
end

-- boxes to fill in one after the other, and the button at the end
local function Chain(boxes, button)
    for i, box in ipairs(boxes) do
        HookBox(box, function()
            for k = i + 1, #boxes do
                if boxes[k]:IsVisible() and boxes[k]:IsEnabled() then
                    boxes[k]:SetFocus()
                    return
                end
            end
            Select(button)
        end)
    end
end

-- once, when the game has loaded the window
local function SetUpAuction()
    house = AuctionHouseFrame
    local bar, buy, stack = house.SearchBar, house.ItemBuyFrame, house.CommoditiesBuyFrame
    local mine = house.AuctionsFrame
    searchBox, filter = bar.SearchBox, bar.FilterButton
    results, categories = house.BrowseResultsFrame.ItemList, house.CategoriesList
    lists = { categories, results, buy.ItemList, stack.ItemList, house.ItemSellList,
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

    Add(searchBox, "Enter: type what to search for")
    AddEnabled(bar.FavoritesSearchButton)
    Add(filter)
    Add(filter.ClearFiltersButton, "Clear the filters")
    Add(bar.SearchButton)
    for _, tab in ipairs({ house.BuyTab, house.SellTab, house.AuctionsTab, mine.AuctionsTab, mine.BidsTab }) do
        AddEnabled(tab)   -- the tab you are on is switched off
    end
    for _, list in ipairs(lists) do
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

    HookBox(searchBox, GoToResults)   -- the game itself starts the search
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
    for _, child in ipairs({ house.SearchBar:GetChildren() }) do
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
            lists[#lists + 1] = list
        end
    end
end

-- every visit starts on the search box
local function StartAuction()
    AddAddonChecks()
    AddMagic()
    selected = searchBox
    RefreshAuction(false)
end

local function ForgetAuction()
    selected, fromMenu = nil, nil
    rows = {}
    HideAuctionMarker()
end

-- shared with the other KeyboardNavigator files
ns.Nearest           = Nearest
ns.AuctionOpen       = AuctionOpen
ns.SetUpAuction      = SetUpAuction
ns.StartAuction      = StartAuction
ns.ForgetAuction     = ForgetAuction
ns.RefreshAuction    = RefreshAuction
ns.HideAuctionMarker = HideAuctionMarker
ns.MoveInAuction     = MoveInAuction
ns.PressInAuction    = PressInAuction
ns.PutUpForSale      = PutUpForSale
