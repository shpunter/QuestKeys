-- Everything you can press in a vendor's window: which button is selected,
-- moving the selection (also over to the next page) and pressing it, exactly
-- like a mouse click. From top to bottom there are rows of items, the row with
-- repairing, selling junk and the last item you sold, and the tab to switch to.
local ADDON, ns = ...
-- from the files loaded before this one
local Warn = ns.Warn

local BUY_TAB = 1

local marker = ns.NewMarker()
local selected      -- button, or nil; the game never hands these out anew
local selectedTab   -- the tab it was selected on
local tipOwner      -- what our tooltip is attached to

-- the buttons below the items, and why one of them can be greyed out
local EXTRAS = {
    MerchantRepairItemButton, MerchantRepairAllButton, MerchantGuildBankRepairButton,
    MerchantSellAllJunkButton, MerchantBuyBackItemItemButton,
}
local WHY_NOT = {
    [MerchantRepairAllButton]       = "Nothing needs repairing.",
    [MerchantGuildBankRepairButton] = "Nothing needs repairing.",
    [MerchantSellAllJunkButton]     = "You have no junk to sell.",
}
local SELL_JUNK = MerchantSellAllJunkButton
local LAST_SOLD = MerchantBuyBackItemItemButton
local TABS = { [MerchantFrameTab1] = true, [MerchantFrameTab2] = true }

local isItem = {}
for i = 1, math.max(MERCHANT_ITEMS_PER_PAGE, BUYBACK_ITEMS_PER_PAGE) do
    isItem[_G["MerchantItem" .. i .. "ItemButton"]] = true
end

local function CenterX(button)
    return button:GetCenter() * button:GetEffectiveScale()
end

-- The rows from top to bottom, each from left to right, and how many of them
-- hold items. The game hides empty places; a row without anything is left out.
local function Rows()
    local rows = {}
    local function Add(buttons)
        if #buttons == 0 then return end
        table.sort(buttons, function(a, b) return CenterX(a) < CenterX(b) end)
        rows[#rows + 1] = buttons
    end
    for i = 1, math.max(MERCHANT_ITEMS_PER_PAGE, BUYBACK_ITEMS_PER_PAGE), 2 do
        local row = {}
        for k = i, i + 1 do
            local button = _G["MerchantItem" .. k .. "ItemButton"]
            if button:IsVisible() then row[#row + 1] = button end
        end
        Add(row)
    end
    local itemRows = #rows
    local extras, tabs = {}, {}
    for _, button in ipairs(EXTRAS) do
        if button:IsVisible() then extras[#extras + 1] = button end
    end
    for tab in pairs(TABS) do   -- the tab you are on is switched off
        if tab:IsVisible() and tab:IsEnabled() then tabs[#tabs + 1] = tab end
    end
    Add(extras)
    Add(tabs)
    return rows, itemRows
end

-- The selected button with its row and its place in there, or nil. When an
-- item is gone the last one takes over, but never a button of another kind.
local function Selected(rows, itemRows)
    if selectedTab ~= MerchantFrame.selectedTab then selected = nil end
    if not selected then return nil end
    if not rows then rows, itemRows = Rows() end
    for r, row in ipairs(rows) do
        for i, button in ipairs(row) do
            if button == selected then return button, r, i end
        end
    end
    local last = isItem[selected] and itemRows > 0 and rows[itemRows]
    selected = last and last[#last] or nil
    if selected then return selected, itemRows, #last end
    return nil
end

local function HideShopTip()
    if tipOwner and GameTooltip:IsOwned(tipOwner) then GameTooltip:Hide() end
    tipOwner = nil
end

-- An item's tooltip belongs to our marker, not to its button: the button's own
-- mouse-over code would also turn the mouse pointer into a purse.
local function ShowShopTip(button)
    HideShopTip()
    if isItem[button] or button == LAST_SOLD then
        local buying = button ~= LAST_SOLD and MerchantFrame.selectedTab == BUY_TAB
        local index = button == LAST_SOLD and GetNumBuybackItems() or button:GetID()
        if index == 0 then return end
        tipOwner = marker
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        if buying then
            GameTooltip:SetMerchantItem(index)
            GameTooltip_ShowCompareItem(GameTooltip)
        else
            GameTooltip:SetBuybackItem(index)
        end
    elseif not TABS[button] then   -- a tab's tooltip is empty
        tipOwner = button
        button:GetScript("OnEnter")(button)
    end
end

local function HideShopMarker()
    HideShopTip()
    marker:Hide()
end

-- after the game redrew the window: the same place may hold another item now
local function RefreshShop()
    local button = Selected()
    if not button then
        HideShopMarker()
        return
    end
    marker:PutOn(button)
    if tipOwner and GameTooltip:IsOwned(tipOwner) then ShowShopTip(button) end
end

local function Select(button)
    selected, selectedTab = button, MerchantFrame.selectedTab
    marker:PutOn(button)
    ShowShopTip(button)
end

-- shows the selected button with its tooltip; the first one when none is selected
local function ShowShopSelection()
    local rows, itemRows = Rows()
    local button = Selected(rows, itemRows) or (rows[1] and rows[1][1])
    if button then Select(button) end
end

-- what a vendor starts on: selling junk, also when there is none right now
local function SelectSellJunk()
    if not Selected() and SELL_JUNK:IsVisible() then Select(SELL_JUNK) end
end

local function ForgetShop()
    selected = nil
    HideShopMarker()
end

-- selects the button of a row that is closest to a place from left to right
local function SelectNearest(row, x)
    local best
    for _, button in ipairs(row) do
        if not best or math.abs(CenterX(button) - x) < math.abs(CenterX(best) - x) then
            best = button
        end
    end
    Select(best)
end

-- Arrow key: moves the selection, or selects the first item when there is none. Up and
-- down also turn the pages. Up from the very first row goes round to the
-- buttons below the items, so they are never far away.
-- False when there is nothing further that way.
local function MoveInShop(dir)
    local rows, itemRows = Rows()
    if #rows == 0 then return false end
    local button, r, i = Selected(rows, itemRows)
    if not button then
        Select(rows[1][1])
        return true
    end
    if dir == "LEFT" or dir == "RIGHT" then
        local to = rows[r][dir == "LEFT" and i - 1 or i + 1]
        if to then Select(to) end
        return to ~= nil
    end

    local x = CenterX(button)
    local turn
    if dir == "DOWN" and r == itemRows then turn = MerchantNextPageButton end
    if dir == "UP" and r == 1 and itemRows > 0 then turn = MerchantPrevPageButton end
    if turn and turn:IsVisible() and turn:IsEnabled() then
        turn:Click()
        rows, itemRows = Rows()
        r = dir == "DOWN" and 1 or itemRows
    elseif dir == "DOWN" then
        r = r + 1
    else
        r = r > 1 and r - 1 or itemRows + 1
    end
    if not rows[r] then return false end
    SelectNearest(rows[r], x)
    return true
end

-- Enter presses the selected button, which for an item means buying it.
-- Shift+Enter opens the game's own "how many" box for items that stack. The
-- other bag keys must not buy something you meant to sell.
local function PressInShop()
    local button = Selected()
    if not button then return end
    local askHowMany = IsShiftKeyDown() and isItem[button]
        and MerchantFrame.selectedTab == BUY_TAB
        and GetMerchantItemMaxStack(button:GetID()) > 1
    if IsModifierKeyDown() and not askHowMany then
        Warn("Press Enter alone here. To sell, move right to your bags.")
    elseif isItem[button] then
        button:Click("RightButton")
    elseif button == LAST_SOLD and GetNumBuybackItems() == 0 then
        Warn("There is nothing to buy back.")
    elseif not button:IsEnabled() then
        Warn(WHY_NOT[button] or "That isn't possible right now.")
    else
        button:Click()
    end
end

-- shared with the other KeyboardNavigator files
ns.ShopSelected      = Selected
ns.ShowShopSelection = ShowShopSelection
ns.SelectSellJunk    = SelectSellJunk
ns.RefreshShop       = RefreshShop
ns.HideShopMarker    = HideShopMarker
ns.ForgetShop        = ForgetShop
ns.MoveInShop        = MoveInShop
ns.PressInShop       = PressInShop
