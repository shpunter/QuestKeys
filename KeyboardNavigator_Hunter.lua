-- Auction Magic's Hunter window: at the top Add and the update button, up from them the
-- cross that closes it, below them one
-- card for each item you hunt. A card has two lines: the quantity box and Buy, and below them
-- the button that changes the sweet price and, after pressing it, right of it the boxes for
-- gold, silver and copper. Left and right go along a line, and with
-- several columns on to the card beside it. Up and down go from line to line and card to card;
-- on the way up you pass the cross that removes the item. The prices
-- are only to read. Further left and right are the windows beside this one.
-- Enter on a box lets you type. Enter again goes on from the quantity to Buy, and from a coin
-- of the sweet price to the next; after the copper it saves the price.
-- Ctrl+Backspace, which is Auction Magic's own, stops buying.
-- The window has the keys as soon as it opens, and when an item is added to it.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton
local InView    = ns.InView
local TipLost   = ns.TipLost
local Warn      = ns.Warn

local marker = ns.NewMarker()
local window             -- Auction Magic makes it with the auction house
-- What is selected: "add", "update" or, above them, "close" at the top; "remove" or one
-- of LINES on a card
local part = "add"
local card = 1           -- place of the card
local last = { "quantity", "edit" }    -- by line of a card: where up and down lead to
local marked             -- what the frame is on
local tipFor             -- the text our tooltip shows

local LINES = { { "quantity", "buy" }, { "edit", "gold", "silver", "copper" } }    -- of a card
local READ_ONLY = { "edit" }    -- the second line while the sweet price isn't changed
local COINS = { gold = 1, silver = 2, copper = 3 }                 -- places of the sweet price's boxes
local AT_TOP = { add = true, update = true, close = true }
local HINTS = {
    add = "Enter: add the item that is open at the auction house",
    update = "Enter: look up the prices of these items again",
    close = "Enter: close the Hunter window",
    remove = "Enter: stop hunting this item",
    quantity = "Enter: type how many to buy",
    gold = "Enter: type the gold of your sweet price",
    silver = "Enter: type the silver of your sweet price",
    copper = "Enter: type the copper of your sweet price",
}

---------------------------------------------------------------- what is selected

local function HunterOpen()
    return window ~= nil and window:IsVisible()
end

local function Cards()
    return window.ScrollBox:GetDataProviderSize()
end

-- a card's frame, or nil while it is scrolled far away
local function CardFrame()
    local hunt = window.ScrollBox:FindElementData(card)
    return hunt and window.ScrollBox:FindFrame(hunt)
end

-- is the sweet price of the card being changed?
local function Editing()
    local frame = CardFrame()
    return frame ~= nil and frame.Sweet ~= nil and frame.Sweet[1]:IsShown()
end

-- items are removed, and the boxes of the sweet price come and go
local function Check()
    if AT_TOP[part] then return end
    if Cards() == 0 then part = "add" return end
    card = math.max(1, math.min(card, Cards()))
    if COINS[part] and not Editing() then part = "edit" end
end

-- The selected button if it is in view, and the scrolled list it is in, if any.
local function Selected()
    if part == "add" then return window.Add end
    if part == "update" then return window.Update end
    if part == "close" then return window.CloseButton end
    local frame = CardFrame()
    if not frame then return nil end
    local display = frame.Display
    local button = part == "edit" and frame.Edit or COINS[part] and frame.Sweet[COINS[part]] or part == "quantity" and display.Quantity or part == "buy" and display.Buy or display.Remove
    return InView(window.ScrollBox, button) and button or nil, window.ScrollBox
end

---------------------------------------------------------------- showing it

local function HideTip()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    tipFor = nil
end

local function HideHunterMarker()
    HideTip()
    marker:Hide()
    marked = nil
end

-- "moved" is whether a key was pressed; otherwise a tooltip the mouse opened is left alone
local function RefreshHunter(moved)
    if not HunterOpen() then return HideHunterMarker() end
    Check()
    local button, list = Selected()
    if not button then return HideHunterMarker() end
    if button ~= marked or not marker:IsShown() then
        marker:PutOn(button, COINS[part] and -4)     -- the border of these boxes sticks out at the left
        if part == "quantity" then
            marker:SetPoint("BOTTOMRIGHT", button, 2, 1)   -- the bottom 3 of the box are empty
        end
        if list then marker:SetParent(list) end   -- it cuts off what sticks out, and reuses its buttons
        marker:SetFrameLevel(button:GetFrameLevel() + 10)
        marked = button
    end
    local text = HINTS[part]
    if part == "edit" then text = Editing() and "Enter: save your sweet price" or "Enter: change your sweet price" end
    if not text then return HideTip() end
    if moved or (TipLost() or GameTooltip:IsOwned(marker)) and tipFor ~= text then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText(text)
        GameTooltip:Show()
        tipFor = text
    end
end

---------------------------------------------------------------- moving

-- selects something and scrolls to it
local function Select(newPart, newCard)
    part, card = newPart, newCard or card
    if AT_TOP[part] then return end
    window.ScrollBox:ScrollToElementDataIndex(card,
        ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    Check()
end

local function MoveAtTop(dir)
    if part == "close" then
        if dir == "DOWN" then part = "update" end
        return dir == "DOWN"
    end
    if dir == "UP" then part = "close" return true end
    if dir == "DOWN" then
        if Cards() == 0 then return false end
        Select("quantity", 1)
        return true
    end
    if dir == "LEFT" and part == "update" then part = "add" return true end
    if dir == "RIGHT" and part == "add" then part = "update" return true end
    return false
end

-- the parts of a line, from left to right
local function Parts(line)
    return line == 2 and not Editing() and READ_ONLY or LINES[line]
end

-- the line a part is in and its place there; nil for the cross
local function PlaceOf(which)
    for line = 1, #LINES do
        local place = tIndexOf(Parts(line), which)
        if place then return line, place end
    end
end

local function MoveOnCard(dir)
    local line, at = PlaceOf(part)
    if line then last[line] = part end
    local columns = window.Columns or 1
    if dir == "LEFT" or dir == "RIGHT" then
        local to = line and Parts(line)[at + (dir == "LEFT" and -1 or 1)]
        if to then
            Select(to)
            return true
        end
        -- on to the card beside this one: its near end, or its cross
        local place = (card - 1) % columns + 1
        local beside = dir == "LEFT" and place > 1 and card - 1
            or dir == "RIGHT" and place < columns and card < Cards() and card + 1
        if not beside then return false end
        Select(not line and part or LINES[line][dir == "LEFT" and #LINES[line] or 1], beside)
    elseif dir == "DOWN" then
        if not line then Select(last[1])
        elseif line < #LINES then Select(last[line + 1])
        elseif math.ceil(card / columns) < math.ceil(Cards() / columns) then   -- the last row may be shorter
            Select(last[1], math.min(card + columns, Cards()))
        end
    elseif line then
        Select(line > 1 and last[line - 1] or "remove")
    elseif card > columns then
        Select(last[#LINES], card - columns)
    else
        part = "add"
    end
    return true
end

-- Arrow key. False when there is nothing further that way.
local function MoveInHunter(dir)
    Check()
    local moved
    if AT_TOP[part] then
        moved = MoveAtTop(dir)
    elseif not Selected() then   -- scrolled away: only show it
        Select(part)
        moved = true
    else
        moved = MoveOnCard(dir)
    end
    if moved then RefreshHunter(true) end
    return moved
end

---------------------------------------------------------------- typing and pressing

-- While you type, the box has all keys. Up and down leave it, and Enter goes on to the next
-- part of the card.
-- The cards are reused as the list scrolls, so a box stands for the item it is on now.
local hooked = {}
local function HookBox(box, boxPart)
    if hooked[box] then return end
    hooked[box] = true
    box:HookScript("OnEditFocusGained", function()
        if not HunterOpen() then return end
        local frame = box:GetParent():GetParent()
        part, card = boxPart, frame.GetElementDataIndex and frame:GetElementDataIndex() or card
        if not ns.HasKeys("hunter") then ns.GoToWindow("hunter") end   -- you clicked in it
    end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not HunterOpen() or (key ~= "UP" and key ~= "DOWN") then return end
        box:ClearFocus()
        MoveInHunter(key)
    end)
    box:HookScript("OnEnterPressed", function()
        if not HunterOpen() then return end
        box:ClearFocus()
        -- Auction Magic saved the price after the copper: then only the button is left
        local line, at = PlaceOf(boxPart)
        local to = line and Parts(line)[at + 1] or "edit"
        Select(to)
        RefreshHunter(true)
        local next = COINS[to] and Selected()
        if next then next:SetFocus() end     -- on to the next coin: go on typing
    end)
end

-- all boxes of a card: Tab goes from coin to coin
local function HookBoxes(frame)
    HookBox(frame.Display.Quantity, "quantity")
    for coin, place in pairs(COINS) do HookBox(frame.Sweet[place], coin) end
end

local function PressInHunter()
    if not HunterOpen() then return end
    Check()
    local button = Selected()
    if not button then   -- never unseen
        Select(part)
    elseif part == "quantity" or COINS[part] then
        HookBoxes(CardFrame())
        button:SetFocus()
        return
    elseif not button:IsEnabled() then
        local why = button.disableTooltipTitle
        Warn(why and why ~= "" and why or "That isn't possible right now.")
    else
        if not AT_TOP[part] then HookBoxes(CardFrame()) end    -- the edit button starts typing
        button:Click()
        if part == "remove" then
            part = "quantity"      -- of the item that takes its place
        end
    end
    RefreshHunter(true)
end

---------------------------------------------------------------- the keys

local PRESS = KeyButton("KeyNavButtonHunterPress", PressInHunter)

local keys = ns.NewWindowKeys("hunter", {
    bind = function(Bind) Bind("ENTER", PRESS) end,
    refresh = function() RefreshHunter(false) end,
    hide = HideHunterMarker,
    lookAgain = 0.05,   -- seconds
})

ns.AddWindow("hunter", {
    isOpen = HunterOpen,
    frames = function() return { window } end,
    arrive = function() RefreshHunter(true) end,
})

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonHunter" .. dir, function()
        if not HunterOpen() or MoveInHunter(dir) then return end
        if dir == "LEFT" or dir == "RIGHT" then ns.LeaveWindow("hunter", dir) end
    end)
end

-- Auction Magic says so when the window opens, and when an item was added to it.
EventRegistry:RegisterCallback("AuctionMagic.HunterOpened", function(_, frame, added)
    if not window then
        window = frame
        window:HookScript("OnHide", function()
            part, card, last = "add", 1, { "quantity", "edit" }
            HideHunterMarker()
            ns.UpdateBagKeys()   -- this updates all windows
        end)
    end
    -- next frame, when the press in the auction house that did this is over
    C_Timer.After(0, function()
        if not HunterOpen() then return end
        if added then
            Select("quantity", Cards())
        elseif AT_TOP[part] and Cards() > 0 then
            Select("quantity", 1)
        end
        ns.GoToWindow("hunter")
    end)
end, "KeyboardNavigatorHunter")
