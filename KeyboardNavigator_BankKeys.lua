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

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
local mouseButton   -- what Enter was last set up to click with

local UpdateBankKeys

-- Items come and go, and the game hands out its buttons anew. So the frame around
-- the selection is simply checked all the time, but only while the keys are here.
local LOOK_AGAIN = 0.05   -- seconds
local watch = CreateFrame("Frame")
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    if ns.BankMouseButton() ~= mouseButton then
        UpdateBankKeys()
    else
        ns.RefreshBank(false)
    end
end)

-- The game doesn't let addon code buy bag slots, so its own secure button does the
-- clicks.
local PRESS = ClickButton("KeyNavButtonBankPress", ns.PressInBank, function()
    ns.BankPressed()
    UpdateBankKeys()
end)

local ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonBank" .. dir, function()
        if ns.MoveInBank(dir) then
            UpdateBankKeys()   -- Enter may need the other mouse button now
        else
            ns.LeaveWindow("bank", dir)
        end
    end)
end

-- gives the keys out again from scratch, for whatever is open now
function UpdateBankKeys()
    local hasKeys = ns.HasKeys("bank")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local banking = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if banking then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        mouseButton = ns.BankMouseButton()
        for _, key in ipairs({ "ENTER", "NUMPADENTER", "SHIFT-ENTER", "SHIFT-NUMPADENTER" }) do
            SetOverrideBindingClick(owner, true, key, PRESS, mouseButton)
        end
        ns.RefreshBank(false)
    else
        ns.HideBankMarker()
    end
    watch:SetShown(banking)
    if banking ~= ns.banking then
        ns.banking = banking
        UpdateBagKeys()
    end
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

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateBankKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateBankKeys = UpdateBankKeys
