-- Getting rid of the selected item: sells it when a vendor is open, puts it up
-- for sale at the auction house, puts it into the letter you are writing at a
-- mailbox, otherwise offers to destroy it. Destroying
-- cannot be undone, so it always asks first. Also checks whether the selected
-- item is one to disenchant.
local ADDON, ns = ...
-- from the file loaded before this one
local SelectedButton = ns.SelectedButton

local DISENCHANT = 13262   -- the spell
local UNCOMMON = 2   -- from this quality up equipment can be disenchanted
local RARE = 3   -- from this quality up the game makes you type DELETE

local function Warn(text)
    UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1)
end

local function VendorOpen()
    return MerchantFrame:IsShown()
end

-- Whether the item is marked as protected in the Bag addon; says so if it is.
local function Protected(bag, slot)
    if not (BagTrash_IsProtected and BagTrash_IsProtected(bag, slot)) then return false end
    Warn("This item is protected. Backspace removes the protection.")
    return true
end

-- identifies this very item, so a moved or swapped one is never destroyed
local function ItemGUID(bag, slot)
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    return C_Item.DoesItemExist(location) and C_Item.GetItemGUID(location) or nil
end

StaticPopupDialogs["KEYNAV_DESTROY"] = {
    text = "Destroy %s?%s",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, item)
        -- only a plain Enter or click may destroy, never another Shift+Enter or
        -- Alt+Enter; returning true keeps the question open
        if IsModifierKeyDown() then return true end
        if CursorHasItem() or ItemGUID(item.bag, item.slot) ~= item.guid then
            Warn("That item has moved. Nothing was destroyed.")
            return
        end
        C_Container.PickupContainerItem(item.bag, item.slot)
        if CursorHasItem() then DeleteCursorItem() end
    end,
    hideOnEscape = 1,
    showAlert = 1,
    exclusive = 1,
    whileDead = 1,
    timeout = 0,
}

-- the selected item's bag, slot and info; nothing when it can't be touched now
local function SelectedItem()
    -- every way out says why, so a silent key press means the key never arrived
    local button = SelectedButton()
    if not button then
        Warn("No bag slot is selected.")
        return
    end
    if button.bagAction then
        Warn("Enter presses this button.")
        return
    end
    -- something on the cursor would turn this into a different action
    if CursorHasItem() or SpellIsTargeting() then
        Warn("Put down what is on your cursor first.")
        return
    end
    local bag, slot = button:GetBagID(), button:GetID()
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then
        Warn("This slot is empty.")
        return
    elseif info.isLocked then
        Warn("That item is busy. Try again in a moment.")
        return
    end
    return bag, slot, info
end

-- The spell to cast and the bag and slot to cast it on, or nothing. Only
-- equipment passes: on anything else the spell would stay on the cursor and hit
-- the next item you use.
local function ItemToDisenchant()
    if not C_SpellBook.IsSpellKnown(DISENCHANT) then
        Warn("You don't know how to disenchant.")
        return
    end
    if VendorOpen() or ns.AuctionOpen() or ns.MailOpen() then
        Warn("Close the vendor, auction house or mailbox to disenchant.")
        return
    end
    local bag, slot, info = SelectedItem()
    if not bag or Protected(bag, slot) then return end
    local class = select(6, C_Item.GetItemInfoInstant(info.itemID))
    if (class ~= Enum.ItemClass.Weapon and class ~= Enum.ItemClass.Armor)
        or (info.quality or 0) < UNCOMMON then
        Warn("This item can't be disenchanted.")
        return
    end
    return DISENCHANT, bag, slot
end

local function SellOrDestroy()
    local bag, slot, info = SelectedItem()
    if not bag then return end
    -- sending it in a letter is allowed
    if not ns.SendPageOpen() and Protected(bag, slot) then return end

    if VendorOpen() then
        if MerchantFrame.selectedTab ~= 1 then
            Warn("Switch to the vendor's first tab to sell.")
        elseif info.hasNoValue then
            Warn("The vendor doesn't buy this item.")
        else
            C_Container.UseContainerItem(bag, slot)
        end
        return
    end

    if ns.AuctionOpen() then
        ns.SellAtAuction(SelectedButton())
        return
    end

    if ns.SendPageOpen() then
        ns.AttachToMail(SelectedButton())
        return
    end

    if (info.quality or 0) >= RARE then
        Warn("Rare item: drag it out of the bag to destroy it.")
        return
    end
    local name = info.hyperlink
    if info.stackCount > 1 then name = name .. " x" .. info.stackCount end
    local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
    local note = quest and quest.isQuestItem and "\n\nThis is a quest item." or ""
    StaticPopup_Show("KEYNAV_DESTROY", name, note,
        { bag = bag, slot = slot, guid = ItemGUID(bag, slot) })
end

-- shared with the other KeyNav files
ns.Warn             = Warn
ns.VendorOpen       = VendorOpen
ns.Protected        = Protected
ns.SellOrDestroy    = SellOrDestroy
ns.ItemToDisenchant = ItemToDisenchant
