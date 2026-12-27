-- Takes the arrow keys and Enter while the bank is open, and gives them back when it
-- closes, in combat, and while a question, a quest, an NPC's lines or another window
-- has the keys. While you type in the search box, that box has the keys.
-- The bank opens your bags as well. The keys start here; left and right past its
-- edge go to the window beside it, such as the bags.
-- In the bags Enter puts the selected item into the bank.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local ClickButton   = ns.ClickButton
local UpdateBagKeys = ns.UpdateBagKeys

local PRESS
local mouseButton   -- what Enter was last set up to click with
local UpdateBankKeys
ns.banking = nil   -- kept by keys.Update

-- Items come and go, and the game hands out its buttons anew. So the frame around
-- the selection is simply checked all the time, but only while the keys are here.
local keys = ns.NewWindowKeys("bank", {
    flag = "banking",
    bind = function(Bind)
        mouseButton = ns.BankMouseButton()
        Bind("ENTER", PRESS, mouseButton)
        Bind("SHIFT-ENTER", PRESS, mouseButton)
    end,
    refresh = function() ns.RefreshBank(false) end,
    hide = ns.HideBankMarker,
    lookAgain = 0.05,   -- seconds
    look = function()
        if ns.BankMouseButton() ~= mouseButton then
            UpdateBankKeys()
        else
            ns.RefreshBank(false)
        end
    end,
})
UpdateBankKeys = keys.Update

-- The game doesn't let addon code buy bag slots, so its own secure button does the
-- clicks.
PRESS = ClickButton("KeyNavButtonBankPress", ns.PressInBank, function()
    ns.BankPressed()
    UpdateBankKeys()
end)

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonBank" .. dir, function()
        if ns.MoveInBank(dir) then
            UpdateBankKeys()   -- Enter may need the other mouse button now
        else
            ns.LeaveWindow("bank", dir)
        end
    end)
end

ns.AddWindow("bank", {
    isOpen = ns.BankOpen,
    frames = function() return { BankFrame } end,
    arrive = function() ns.RefreshBank(true) end,
})

BankFrame:HookScript("OnShow", UpdateBankKeys)
BankFrame:HookScript("OnHide", function()
    ns.ForgetBank()
    UpdateBankKeys()
    UpdateBagKeys()   -- also when the bags had the keys
end)
