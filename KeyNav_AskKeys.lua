-- Keyboard control of three questions, our "Destroy ...?" and the game's "Sell
-- all junk?" and "make this inn your new home?": left and right choose Yes or
-- No, Enter presses the chosen one, Escape closes it (the game does that).
-- Destroying starts on No, because it cannot be undone; the others start on Yes.
-- While a question is open the bag, quest, talk, trainer and vendor keys
-- stand back.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton          = ns.KeyButton
local UpdateBagKeys      = ns.UpdateBagKeys
local UpdateQuestKeys    = ns.UpdateQuestKeys
local UpdateTalkKeys     = ns.UpdateTalkKeys
local UpdateTrainerKeys  = ns.UpdateTrainerKeys
local UpdateMerchantKeys = ns.UpdateMerchantKeys

local YES_BUTTON, NO_BUTTON = 1, 2

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
local dialog           -- the open question, or nil
local choice = NO_BUTTON

-- The chosen button gets the game's own mouse-over look. The game reuses these
-- buttons for its other questions, so the look must always be taken off again.
local lit

local function Unlight()
    if lit then lit:UnlockHighlight() end
    lit = nil
end

local function Choose(index)
    if not dialog then return end
    Unlight()
    choice = index
    lit = dialog:GetButton(index)
    lit:LockHighlight()
end

local CHOOSE_YES = KeyButton("KeyNavButtonAskYes", function() Choose(YES_BUTTON) end)
local CHOOSE_NO  = KeyButton("KeyNavButtonAskNo", function() Choose(NO_BUTTON) end)
local PRESS      = KeyButton("KeyNavButtonAskPress", function()
    if dialog then dialog:GetButton(choice):Click() end
end)

local function UpdateAskKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if not dialog or inCombat then
        Unlight()   -- in combat the question is for the mouse
        return
    end
    SetOverrideBindingClick(owner, true, "LEFT", CHOOSE_YES)
    SetOverrideBindingClick(owner, true, "RIGHT", CHOOSE_NO)
    SetOverrideBindingClick(owner, true, "ENTER", PRESS)
    SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
    Choose(choice)
end

local function Asked(shown, firstChoice)
    Unlight()
    dialog, choice = shown, firstChoice
    ns.asking = true
    UpdateBagKeys()
    UpdateQuestKeys()
    UpdateTalkKeys()
    UpdateTrainerKeys()
    UpdateMerchantKeys()
    UpdateAskKeys()
end

local function Answered(hidden)
    if hidden ~= dialog then return end
    dialog = nil
    ns.asking = false
    Unlight()
    UpdateAskKeys()
    UpdateBagKeys()
    UpdateQuestKeys()
    UpdateTalkKeys()
    UpdateTrainerKeys()
    UpdateMerchantKeys()
end

local question = StaticPopupDialogs["KEYNAV_DESTROY"]
question.OnShow = function(shown) Asked(shown, NO_BUTTON) end
question.OnHide = Answered

-- The game asks many things with this same window; only these two are ours.
local function IsOurs(which, data)
    if which == "CONFIRM_BINDER" then return true end   -- an innkeeper's new home
    return which == "GENERIC_CONFIRMATION" and data
        and data.text == SELL_ALL_JUNK_ITEMS_POPUP
end

local hooked = {}
hooksecurefunc("StaticPopup_Show", function(which, _, _, data)
    if not IsOurs(which, data) then return end
    local shown = StaticPopup_FindVisible(which, data)
    if not shown then return end
    if not hooked[shown] then
        hooked[shown] = true
        shown:HookScript("OnHide", Answered)
    end
    Asked(shown, YES_BUTTON)
end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateAskKeys()
end)
