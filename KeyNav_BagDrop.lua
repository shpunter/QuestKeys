-- Getting rid of the selected item: sells it when a vendor is open, otherwise
-- offers to destroy it. Destroying cannot be undone, so it always asks first.
local ADDON, ns = ...
-- from the file loaded before this one
local SelectedButton = ns.SelectedButton

local RARE = 3   -- from this quality up the game makes you type DELETE

local function Warn(text)
    UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1)
end

local function VendorOpen()
    return MerchantFrame:IsShown()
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

local function SellOrDestroy()
    -- every way out says why, so a silent key press means the key never arrived
    local button = SelectedButton()
    if not button then
        Warn("No bag slot is selected.")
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
ns.Warn          = Warn
ns.VendorOpen    = VendorOpen
ns.SellOrDestroy = SellOrDestroy
