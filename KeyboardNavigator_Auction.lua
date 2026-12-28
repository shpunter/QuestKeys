-- Everything you can press in the auction house: what there is, which control or
-- line is selected, and showing it. A list counts as one thing, with a selected
-- line of its own. The files after this one: KeyboardNavigator_AuctionMoves.lua moves
-- the selection, _AuctionPress.lua presses it, exactly like a mouse click, and
-- _AuctionSetUp.lua finds everything in the window.
-- The game loads this window when you first visit an auctioneer, so nothing
-- here may touch AuctionHouseFrame before SetUpAuction.
local ADDON, ns = ...
-- from the files loaded before this one
local InView  = ns.InView
local TipLost = ns.TipLost

local marker = ns.NewMarker()
local fromMenu        -- whether the filter menu was open a moment ago
local marked          -- what the frame is on: a control or a list's line
local tipFor          -- what our tooltip was last shown for
local tipOpened       -- whether that had a tooltip at all

local rows = {}          -- list -> place of its selected line
local isMagicList = {}   -- Auction Magic's lists of items a vendor pays more for, if that addon is on
local isMagic = {}       -- everything in Auction Magic's windows, its lists too
local controls = {}      -- everything that isn't a list, a column header or in the menu
local onlyEnabled = {}   -- controls that are left out while greyed out
local flush = {}         -- number boxes whose border doesn't stick out on the left
local hints = {}         -- control -> what Enter does there

-- What all KeyboardNavigator_Auction*.lua files work on. SetUpAuction adds house,
-- searchBox, results, categories and filter, which are parts of the window.
local auction = {
    selected = nil,      -- control or list, or nil to start afresh on this page
    lists = {},
    magicCol = "BUY",    -- on an Auction Magic line: its quantity box ("QTY") or its Buy button ("BUY")
    rows = rows,
    isMagicList = isMagicList,
    isMagic = isMagic,
    controls = controls,
    onlyEnabled = onlyEnabled,
    flush = flush,
    hints = hints,
}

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
    local cell = auction.magicCol == "QTY" and button.Qty or button.BuyBtn
    return cell or button
end

-- the page for selling an item, or nil; stacking items have a page of their own
local function SalePage()
    for _, page in ipairs({ auction.house.ItemSellFrame, auction.house.CommoditiesSellFrame }) do
        if page:IsVisible() then return page end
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
    local dialog = auction.house.BuyDialog
    if dialog:IsVisible() then
        for _, button in ipairs({ dialog.BuyNowButton, dialog.CancelButton, dialog.OkayButton }) do
            if button:IsVisible() then list[#list + 1] = button end
        end
        return list
    end
    if auction.filter:IsMenuOpen() then return MenuItems() end

    for _, control in ipairs(controls) do
        if control:IsVisible() and (not onlyEnabled[control] or control:IsEnabled()) then
            list[#list + 1] = control
        end
    end
    for _, widget in ipairs(auction.lists) do
        if widget:IsVisible() then
            if Count(widget) > 0 then
                list[#list + 1] = widget
                if widget.tableBuilder then
                    for header in widget.tableBuilder:EnumerateHeaders() do
                        if header:IsVisible() and header:IsEnabled() then list[#list + 1] = header end
                    end
                end
            elseif widget == auction.selected then   -- its lines are still on their way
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
    local dialog = auction.house.BuyDialog
    if dialog:IsVisible() then
        return dialog.OkayButton:IsVisible() and dialog.OkayButton or dialog.BuyNowButton
    end
    if auction.filter:IsMenuOpen() then
        fromMenu = true
        return targets[1]
    end
    if fromMenu then
        fromMenu = false
        if auction.filter:IsVisible() then return auction.filter end
    end
    if auction.house.ItemBuyFrame:IsVisible() then return auction.house.ItemBuyFrame.ItemList end
    if auction.house.CommoditiesBuyFrame:IsVisible() then
        return auction.house.CommoditiesBuyFrame.BuyDisplay.QuantityInput.InputBox
    end
    if auction.results:IsVisible() then return Count(auction.results) > 0 and auction.results or auction.searchBox end
    if SalePage() then return StartOfSale(SalePage()) end
    if auction.house.AuctionsFrame:IsVisible() then return auction.house.AuctionsFrame.SummaryList end
    return targets[1]
end

-- What is selected and everything else there is. When the selected thing is
-- gone, because another page opened, the selection starts afresh.
local function Current()
    local targets = Targets()
    if auction.selected and not tContains(targets, auction.selected) then auction.selected = nil end
    if not auction.selected then auction.selected = Start(targets) end
    return auction.selected, targets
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
    if flush[button] then
        marker:SetPoint("BOTTOMRIGHT", button, 2, 1)   -- the bottom 3 of the box are empty
    end
    if IsList(target) then
        -- the list cuts off what sticks out, and hands its buttons to other lines
        marker:SetParent(target)
        marker:SetFrameLevel(button:GetFrameLevel() + 10)
    end
    -- a category's button is wider than it looks; the glow of the picked one fits what
    -- you see, and the game moves it along when the button gets another category
    local shape = target == auction.categories and button.SelectedTexture
    if shape then
        marker:ClearAllPoints()
        marker:SetPoint("TOPLEFT", shape, -2, 2)
        marker:SetPoint("BOTTOMRIGHT", shape, 2, -2)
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

local function ForgetAuction()
    auction.selected, fromMenu = nil, nil
    wipe(rows)
    HideAuctionMarker()
end

-- shared with the other KeyboardNavigator_Auction files
ns.auction = auction
auction.IsList    = IsList
auction.IsBox     = IsBox
auction.Count     = Count
auction.RowIndex  = RowIndex
auction.RowButton = RowButton
auction.RowInView = RowInView
auction.Cell      = Cell
auction.SalePage  = SalePage
auction.Current   = Current

-- shared with the other KeyboardNavigator files
ns.AuctionOpen       = AuctionOpen
ns.ForgetAuction     = ForgetAuction
ns.RefreshAuction    = RefreshAuction
ns.HideAuctionMarker = HideAuctionMarker
