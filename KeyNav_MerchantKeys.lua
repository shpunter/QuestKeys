-- Takes the arrow keys while a vendor's window is open, and Enter once
-- something is selected, which the button that sells all junk is from the start.
-- Gives them back when it closes, in combat, and while a question is open.
-- The vendor opens your bags as well, so the two share the keys: they start at
-- the vendor, right past its edge goes to the bags, left past theirs comes back.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local AnyBagOpen    = ns.AnyBagOpen
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
local inBags = false   -- whether the keys went over to the bags

local ARROWS = {}
local PRESS = KeyButton("KeyNavButtonShopPress", ns.PressInShop)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateMerchantKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if not AnyBagOpen() then inBags = false end
    local shopping = MerchantFrame:IsVisible() and not inBags and not inCombat
    if shopping and not ns.asking then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.ShopSelected() then
            for _, key in ipairs({ "ENTER", "NUMPADENTER", "SHIFT-ENTER", "SHIFT-NUMPADENTER" }) do
                SetOverrideBindingClick(owner, true, key, PRESS)
            end
        end
    end
    if shopping then
        ns.RefreshShop()
    else
        ns.HideShopMarker()
    end
    if shopping ~= ns.shopping then
        ns.shopping = shopping
        UpdateBagKeys()
    end
end

local function GoToBags()
    if not AnyBagOpen() then return end
    inBags = true
    UpdateMerchantKeys()
    ns.ShowSelection()
    UpdateBagKeys()   -- a slot is selected now, so this also takes Enter
end

-- from the bags back to the vendor, if one is open
local function GoToShop()
    if not MerchantFrame:IsVisible() then return end
    inBags = false
    UpdateMerchantKeys()
    ns.ShowShopSelection()
    UpdateMerchantKeys()   -- something is selected now, so this also takes Enter
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonShop" .. dir, function()
        if ns.MoveInShop(dir) then
            UpdateMerchantKeys()   -- the first press also takes Enter
        elseif dir == "RIGHT" then
            GoToBags()
        end
    end)
end

MerchantFrame:HookScript("OnShow", function()
    UpdateMerchantKeys()
    -- next frame, when the game has drawn the buttons below the items
    C_Timer.After(0, function()
        if not MerchantFrame:IsVisible() or inBags then return end
        ns.SelectSellJunk()
        UpdateMerchantKeys()   -- something is selected now, so this also takes Enter
    end)
end)
MerchantFrame:HookScript("OnHide", function()
    inBags = false
    ns.ForgetShop()
    UpdateMerchantKeys()
end)
-- the game redraws the window for every purchase, page and tab
hooksecurefunc("MerchantFrame_Update", UpdateMerchantKeys)
-- closing the bags hands the keys back to the vendor
for _, frame in ipairs(ns.BAG_FRAMES) do
    frame:HookScript("OnHide", UpdateMerchantKeys)
end

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateMerchantKeys()
end)

-- shared with the other KeyNav files
ns.UpdateMerchantKeys = UpdateMerchantKeys
ns.GoToShop           = GoToShop
