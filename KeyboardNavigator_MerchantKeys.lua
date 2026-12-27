-- Takes the arrow keys while a vendor's window is open, and Enter once
-- something is selected, which the button that sells all junk is from the start.
-- Gives them back when it closes, in combat, and while a question is open or
-- another window has the keys.
-- The vendor opens your bags as well. The keys start at the vendor; left and
-- right past its edge go to the window beside it, such as the bags.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton

local PRESS = KeyButton("KeyNavButtonShopPress", ns.PressInShop)

local keys = ns.NewWindowKeys("shop", {
    flag = "shopping",
    yieldsTo = "nothing",
    bind = function(Bind)
        if not ns.ShopSelected() then return end
        Bind("ENTER", PRESS)
        Bind("SHIFT-ENTER", PRESS)
    end,
    refresh = function() ns.RefreshShop() end,
    hide = ns.HideShopMarker,
})
local UpdateMerchantKeys = keys.Update

ns.AddWindow("shop", {
    isOpen = function() return MerchantFrame:IsVisible() end,
    frames = function() return { MerchantFrame } end,
    arrive = ns.ShowShopSelection,
})

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonShop" .. dir, function()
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

-- shared with the other KeyboardNavigator files
ns.UpdateMerchantKeys = UpdateMerchantKeys
