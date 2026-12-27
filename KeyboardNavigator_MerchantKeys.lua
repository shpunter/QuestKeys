-- Takes the arrow keys while a vendor's window is open, and Enter once
-- something is selected, which the button that sells all junk is from the start.
-- Gives them back when it closes, in combat, and while a question is open or
-- another window has the keys.
-- The vendor opens your bags as well. The keys start at the vendor; left and
-- right past its edge go to the window beside it, such as the bags.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local ARROWS = {}
local PRESS = KeyButton("KeyNavButtonShopPress", ns.PressInShop)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateMerchantKeys()
    local hasKeys = ns.HasKeys("shop")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local shopping = hasKeys and not inCombat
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

ns.AddWindow("shop", {
    isOpen = function() return MerchantFrame:IsVisible() end,
    frames = function() return { MerchantFrame } end,
    arrive = ns.ShowShopSelection,
})

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonShop" .. dir, function()
        if ns.MoveInShop(dir) then
            UpdateMerchantKeys()   -- the first press also takes Enter
        else
            ns.LeaveWindow("shop", dir)
        end
    end)
end

MerchantFrame:HookScript("OnShow", function()
    UpdateMerchantKeys()
    -- next frame, when the game has drawn the buttons below the items
    C_Timer.After(0, function()
        if not ns.HasKeys("shop") then return end
        ns.SelectSellJunk()
        UpdateMerchantKeys()   -- something is selected now, so this also takes Enter
    end)
end)
MerchantFrame:HookScript("OnHide", function()
    ns.ForgetShop()
    UpdateMerchantKeys()
end)
-- the game redraws the window for every purchase, page and tab
hooksecurefunc("MerchantFrame_Update", UpdateMerchantKeys)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateMerchantKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateMerchantKeys = UpdateMerchantKeys
