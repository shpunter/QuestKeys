-- Moving the selection in the auction house, also out of a box you type in. The
-- window has many pages, so there is no fixed order: an arrow goes to whatever is
-- nearest on screen that way.
local ADDON, ns = ...
-- from the files loaded before this one
local Nearest        = ns.Nearest
local Sides          = ns.Sides
local AuctionOpen    = ns.AuctionOpen
local RefreshAuction = ns.RefreshAuction

local auction     = ns.auction
local rows        = auction.rows
local isMagicList = auction.isMagicList
local isMagic     = auction.isMagic
local IsList      = auction.IsList
local Count       = auction.Count
local RowIndex    = auction.RowIndex
local RowButton   = auction.RowButton
local RowInView   = auction.RowInView
local Cell        = auction.Cell
local Current     = auction.Current

local endsAt = {}   -- control -> the one lying on its right end

---------------------------------------------------------------- moving

local function Select(target)
    auction.selected = target
    RefreshAuction(true)
end

-- scrolls to a line of a list and selects it
local function SelectRow(list, index)
    rows[list] = index
    list.ScrollBox:ScrollToElementDataIndex(index,
        ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    Select(list)
end

-- the sides of a control; some have another one lying on their right end
local function SidesOf(control)
    return Sides(control, endsAt[control])
end

-- for a list that is its selected line when leaving it, all of it when going there
local function SidesFrom(target)
    if IsList(target) then
        local index = RowIndex(target)
        return SidesOf(index and RowInView(target, index) and Cell(target, RowButton(target, index)) or target.ScrollBox)
    end
    return SidesOf(target)
end

-- only the headers of columns know what they sort by
local function IsHeader(target)
    return target.sortOrder ~= nil
end

-- whether one of the two is in Auction Magic's windows and the other isn't
local function IsAcross(from, target)
    return (isMagic[from] or false) ~= (isMagic[target] or false)
end

-- What is different here in finding what is nearest.
local RULES = {
    SidesFrom = SidesFrom,
    SidesTo = function(target) return SidesOf(IsList(target) and target.ScrollBox or target) end,
    -- A list is nearer than its headers, unless you are in those. To and from
    -- Auction Magic's windows only sideways, but then at any height.
    Skips = function(from, target, sideways)
        if sideways then return IsHeader(target) and not IsHeader(from) end
        return IsAcross(from, target)
    end,
    -- column headers make one list start lower than the other
    AnyHeight = function(from, target)
        return IsAcross(from, target) or IsList(from) and IsList(target)
    end,
    IsWide = IsList,
}

-- Into a list: from above its first line in view, from below the last one. From
-- the side the line you were on, or else the one at the same height.
local function EnterList(list, from, dir)
    local index = RowIndex(list)
    local sideways = dir == "LEFT" or dir == "RIGHT"
    -- Auction Magic's lines: from the left onto the box, from the right onto Buy
    if isMagicList[list] and sideways then auction.magicCol = dir == "RIGHT" and "QTY" or "BUY" end
    if sideways and rows[list] and RowInView(list, index) then
        SelectRow(list, index)
        return
    end
    local a = SidesFrom(from)
    local best, bestGap
    for i = 1, Count(list) do
        local b = RowInView(list, i) and SidesOf(RowButton(list, i))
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
        if dir == "RIGHT" and auction.magicCol == "QTY" then
            auction.magicCol = "BUY"
            RefreshAuction(true)
            return true
        elseif dir == "LEFT" and auction.magicCol == "BUY" then
            auction.magicCol = "QTY"
            RefreshAuction(true)
            return true
        end
    end
    if IsList(target) and (dir == "UP" or dir == "DOWN") then
        local index = RowIndex(target)
        if not index then
            if target == auction.results and dir == "UP" then   -- nothing was found
                Select(auction.searchBox)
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

    local to = Nearest(target, targets, dir, RULES)
    if dir == "LEFT" and to == auction.categories then   -- the way back comes first
        for _, page in ipairs({ auction.house.ItemBuyFrame, auction.house.CommoditiesBuyFrame }) do
            if page.BackButton:IsVisible() and target ~= page.BackButton then to = page.BackButton end
        end
    end
    if not to then
        if auction.house.BuyDialog:IsVisible() then return true end   -- answer it first
        if auction.filter:IsMenuOpen() and (dir == "LEFT" or dir == "RIGHT") then
            auction.filter:CloseMenu()
            RefreshAuction(true)
            return true
        end
        return false
    end
    if IsList(to) then EnterList(to, target, dir) else Select(to) end
    return true
end

---------------------------------------------------------------- typing

-- While you type, the box has all keys. Up and down leave it, and so does Enter,
-- which goes on to the next thing to fill in or press.
local hooked = {}
local function HookBox(box, onEnter)
    if hooked[box] then return end
    hooked[box] = true
    box:HookScript("OnEditFocusGained", function()
        if not AuctionOpen() then return end
        auction.selected = box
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
local function HookMagicBox(box)
    if hooked[box] then return end
    hooked[box] = true
    box:HookScript("OnEditFocusGained", function(self)
        local magic = AuctionOpen() and MagicListOf(self)
        if not magic then return end
        local row = self:GetParent()
        local index = row.GetElementDataIndex and row:GetElementDataIndex()
        if index then rows[magic] = index end
        auction.selected, auction.magicCol = magic, "QTY"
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
        auction.magicCol = "BUY"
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

-- shared with the other KeyboardNavigator_Auction files
auction.endsAt       = endsAt
auction.Select       = Select
auction.SelectRow    = SelectRow
auction.HookBox      = HookBox
auction.HookMagicBox = HookMagicBox
auction.Chain        = Chain

-- shared with the other KeyboardNavigator files
ns.MoveInAuction = MoveInAuction
