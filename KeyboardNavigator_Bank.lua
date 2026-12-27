-- The bank window: the items in it, the bag slots below them and the button that
-- buys one, the search box, the button that sorts, the tabs down the right side and
-- the question about sorting. Which of these is selected, moving the selection, and
-- what Enter does with it.
-- An arrow goes to whatever is nearest on screen that way.
local ADDON, ns = ...
-- from the files loaded before this one
local Nearest = ns.Nearest
local Warn    = ns.Warn

local PANEL   = BankFrame.BankPanel
local SEARCH  = BankFrame.BankItemSearchBox
local SORT    = PANEL.AutoSortButton
local BUY     = PANEL.PurchaseButton                              -- a bag slot
local BUY_TAB = PANEL.PurchasePrompt.TabCostFrame.PurchaseButton  -- instead of items, where you have none yet
local MONEY   = PANEL.MoneyFrame
local SORTING = BankCleanUpConfirmationPopup                      -- "are you sure" about sorting

local LAST_BAG = 4   -- the backpack is 0

local marker = ns.NewMarker()
-- The selection is a place, not a button: the game hands its buttons out anew
-- whenever something changes, so the button is looked up each time.
local selected         -- key of the selected thing, or nil to start afresh
local answer           -- the same for the question about sorting
local goOn             -- what to do after the game has handled the click, or nil
local bagFor           -- the bag slot to put a bag in, while you choose one in your bags
local marked           -- what the frame is on
local tipFor, tipState -- what our tooltip was last shown for

local function BankOpen()
    return BankFrame:IsVisible()
end

---------------------------------------------------------------- what there is

-- Everything that can be selected, as { key, button, kind }, and the same by key.
-- The items come first, in the game's order.
local function Targets()
    local list, byKey = {}, {}
    local function Add(key, button, kind)
        if not button or not button:IsVisible() or not button:GetCenter() then return end
        local target = { key = key, button = button, kind = kind }
        list[#list + 1] = target
        byKey[key] = target
    end
    if SORTING:IsVisible() then
        Add("accept", SORTING.AcceptButton)
        Add("cancel", SORTING.CancelButton)
        Add("dontAsk", SORTING.HidePopupCheckbox.Checkbox)
        return list, byKey
    end

    for button in PANEL:EnumerateValidItems() do
        Add("item:" .. button:GetBankTabID() .. ":" .. button:GetContainerSlotID(), button, "item")
    end
    table.sort(list, function(a, b)
        local bagA, bagB = a.button:GetBankTabID(), b.button:GetBankTabID()
        if bagA ~= bagB then return bagA < bagB end
        return a.button:GetContainerSlotID() < b.button:GetContainerSlotID()
    end)
    for button in BankFrame.itemButtonBagPool:EnumerateActive() do
        Add("bag:" .. button.bagSlotID, button, "bag")
    end
    for tab in BankFrame.bankPageTabPool:EnumerateActive() do
        -- the one you are on does nothing
        if tab.bankType ~= PANEL:GetActiveBankType() or tab.pageNumber ~= PANEL.currentPage then
            Add("tab:" .. tab.bankType .. ":" .. tab.pageNumber, tab, "tab")
        end
    end
    Add("search", SEARCH)
    Add("sort", SORT)
    Add("buy", BUY)
    Add("buyTab", BUY_TAB)
    Add("withdraw", MONEY.WithdrawButton)
    Add("deposit", MONEY.DepositButton)
    return list, byKey
end

local function ItemInfo(button)
    return C_Container.GetContainerItemInfo(button:GetBankTabID(), button:GetContainerSlotID())
end

-- the first item, of those that match what you searched for; else the first slot
local function Start(list)
    for _, target in ipairs(list) do
        local info = target.kind == "item" and ItemInfo(target.button)
        if info and not info.isFiltered then return target end
    end
    return list[1]
end

-- What is selected and everything else there is. When the selected thing is gone,
-- because another page opened, the selection starts afresh.
local function Current()
    local list, byKey = Targets()
    if SORTING:IsVisible() then
        local target = byKey[answer] or list[1]
        answer = target and target.key
        return target, list
    end
    answer = nil
    local target = byKey[selected] or Start(list)
    selected = target and target.key
    return target, list
end

-- "locked" until you buy it, "empty", or "bag" when there is one in it
local function BagState(button)
    if button.DisabledOverlay:IsShown() then return "locked" end
    local location = ItemLocation:CreateFromBagAndSlot(button:GetBagAndSlot())
    return C_Item.DoesItemExist(location) and "bag" or "empty"
end

---------------------------------------------------------------- showing it

local function HideBankTip()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    tipFor, tipState = nil, nil
end

-- what can change about a selected thing so that it needs another tooltip
local function TipState(target)
    if target.kind == "item" then
        local info = ItemInfo(target.button)
        return info and info.hyperlink
    end
    if target.kind == "bag" then return BagState(target.button) end
    if target.key == "search" then return SEARCH:HasFocus() end
    return nil
end

local BAG_HINTS = {
    locked = "Enter buys the next bag slot",
    empty  = "Enter: choose a bag from your bags",
    bag    = "Enter takes the bag out, if it is empty",
}

-- The buttons' own mouse-over is not called here: it would leave addon data in the
-- game's code and change the cursor.
local function ShowBankTip(target)
    HideBankTip()
    tipFor, tipState = target.key, TipState(target)
    local button = target.button
    GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
    if target.kind == "item" then
        if not tipState then
            GameTooltip:Hide()
            return
        end
        GameTooltip:SetBagItem(button:GetBankTabID(), button:GetContainerSlotID())
    elseif target.kind == "bag" then
        if tipState == "bag" then
            GameTooltip:SetBagItem(button:GetBagAndSlot())
        else
            GameTooltip:SetText(button.tooltipText or "")
        end
        GameTooltip:AddLine(GREEN_FONT_COLOR:WrapTextInColorCode(BAG_HINTS[tipState]))
    elseif target.kind == "tab" then
        GameTooltip:SetText(button.tooltipText or "")
    elseif target.key == "search" and not tipState then
        GameTooltip:SetText("Enter: type what to search for")
    elseif target.key == "sort" then
        GameTooltip:SetText(BAG_CLEANUP_BANK)
    else
        GameTooltip:Hide()
        return
    end
    GameTooltip:Show()
end

local function HideBankMarker()
    HideBankTip()
    marker:Hide()
    marked = nil
end

-- Puts the frame on whatever is selected. This runs many times a second, so it
-- only touches what changed. "moved" is whether a key was pressed; otherwise a
-- tooltip the mouse opened is left alone.
local function RefreshBank(moved)
    bagFor = nil   -- the keys are back here
    local target = BankOpen() and Current()
    if not target then
        HideBankMarker()
        return
    end
    if target.button ~= marked or not marker:IsVisible() then
        -- the border of the search box sticks out on the left
        marker:PutOn(target.button, target.key == "search" and -5 or 0)
        marked = target.button
    end
    local free = not GameTooltip:IsShown() or GameTooltip:IsOwned(marker)
    if moved or (free and (tipFor ~= target.key or tipState ~= TipState(target))) then
        ShowBankTip(target)
    end
end

local function ForgetBank()
    selected, answer, goOn, bagFor = nil, nil, nil, nil
    HideBankMarker()
end

---------------------------------------------------------------- moving

-- Arrow key. False when there is nothing further that way.
local function MoveInBank(dir)
    local now, list = Current()
    if not now then return false end
    local buttons, targetOf = {}, {}
    for i, target in ipairs(list) do
        buttons[i] = target.button
        targetOf[target.button] = target
    end
    local to = targetOf[Nearest(now.button, buttons, dir)]
    if not to then return SORTING:IsVisible() end   -- that question has to be answered
    if SORTING:IsVisible() then answer = to.key else selected = to.key end
    RefreshBank(true)
    return true
end

---------------------------------------------------------------- pressing

-- Moves the bag in a bank slot to your own bags. The game refuses when there is
-- still something in it, and says so.
local function TakeBagOut(button)
    for bag = 0, LAST_BAG do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if free > 0 and (family or 0) == 0 then   -- not a quiver or the like
            local slot = C_Container.GetContainerFreeSlots(bag)[1]
            C_Container.PickupContainerItem(button:GetBagAndSlot())
            if CursorHasItem() then C_Container.PickupContainerItem(bag, slot) end
            if CursorHasItem() then ClearCursor() end
            return
        end
    end
    Warn("Your bags are full.")
end

local function PressBag(button)
    local state = BagState(button)
    if state == "locked" then
        if BUY:IsVisible() then return BUY end
        Warn("You can't buy this slot.")
    elseif state == "bag" then
        TakeBagOut(button)
    else
        goOn = function()
            if not ns.GoToWindow("bags") then
                Warn("Open your bags first.")
                return
            end
            bagFor = { button:GetBagAndSlot() }
        end
    end
    return nil
end

local function PressTab(tab)
    -- Left to addon code, this would stop you from using items in your bags later.
    if tab.bankType ~= PANEL:GetActiveBankType() then
        Warn("Only the mouse can switch to this bank.")
        return
    end
    local page = tab.pageNumber
    goOn = function()
        EventRegistry:TriggerEvent("BankPanelMixin.PageSelected", page)
        selected = nil
    end
end

-- Which mouse button Enter stands for: a right click takes an item out, all the
-- rest is a left click.
local function BankMouseButton()
    local target = BankOpen() and Current()
    return target and target.kind == "item" and "RightButton" or "LeftButton"
end

-- Enter: the button the game's secure code has to click, or nil. BankPressed must
-- follow.
local function PressInBank(mouseButton)
    goOn = nil
    local target = BankOpen() and Current()
    if not target or mouseButton ~= BankMouseButton() then return nil end
    if IsModifierKeyDown() then
        Warn("Press Enter alone here.")
        return nil
    end
    if CursorHasItem() or SpellIsTargeting() then
        Warn("Put down what is on your cursor first.")
        return nil
    end
    local button = target.button
    if target.kind == "item" then
        local info = ItemInfo(button)
        if info and not info.isLocked then return button end
        Warn(info and "That item is busy. Try again in a moment." or "This slot is empty.")
    elseif target.kind == "bag" then
        return PressBag(button)
    elseif target.kind == "tab" then
        PressTab(button)
    elseif button == SEARCH then
        SEARCH:SetFocus()
    elseif not button:IsEnabled() then
        Warn("That isn't possible right now.")
    else
        return button
    end
    return nil
end

-- after the game has handled the click
local function BankPressed()
    local after = goOn
    goOn = nil
    if after then after() end
end

-- From the bags: puts the selected bag in the bank slot you chose before. False
-- when you didn't choose one, so the item goes into the bank as usual.
local function PlaceBankBag(button)
    local to = bagFor
    bagFor = nil
    if not to or not BankOpen() then return false end
    local bag, slot = button:GetBagID(), button:GetID()
    local info = C_Container.GetContainerItemInfo(bag, slot)
    local class = info and select(6, C_Item.GetItemInfoInstant(info.itemID))
    if CursorHasItem() or SpellIsTargeting() then
        Warn("Put down what is on your cursor first.")
    elseif class ~= Enum.ItemClass.Container and class ~= Enum.ItemClass.Quiver then
        Warn("That isn't a bag.")
        bagFor = to   -- choose another one
    elseif info.isLocked then
        Warn("That item is busy. Try again in a moment.")
        bagFor = to
    else
        C_Container.PickupContainerItem(bag, slot)
        if CursorHasItem() then C_Container.PickupContainerItem(to[1], to[2]) end
        if CursorHasItem() then ClearCursor() end
    end
    return true
end

---------------------------------------------------------------- typing

-- While you type, the box has all keys. Enter goes on to the first item found, up
-- and down leave the box.
SEARCH:HookScript("OnEditFocusGained", function()
    if not BankOpen() then return end
    selected = "search"
    if not ns.banking and not InCombatLockdown() then ns.GoToWindow("bank") end   -- you clicked in it
end)
SEARCH:HookScript("OnArrowPressed", function(_, key)
    if not ns.banking or (key ~= "UP" and key ~= "DOWN") then return end
    SEARCH:ClearFocus()
    MoveInBank(key)
end)
SEARCH:HookScript("OnEnterPressed", function()
    if BankOpen() then selected = nil end
end)

-- shared with the other KeyboardNavigator files
ns.BankOpen        = BankOpen
ns.ForgetBank      = ForgetBank
ns.RefreshBank     = RefreshBank
ns.HideBankMarker  = HideBankMarker
ns.MoveInBank      = MoveInBank
ns.BankMouseButton = BankMouseButton
ns.PressInBank     = PressInBank
ns.BankPressed     = BankPressed
ns.PlaceBankBag    = PlaceBankBag
