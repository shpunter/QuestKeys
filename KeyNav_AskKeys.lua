-- Keyboard control of these questions: our "Destroy ...?" and the game's "Sell
-- all junk?", "make this inn your new home?", a trainer's "you may only know two
-- professions", "... has challenged you to a duel", "Release Spirit", the
-- spirit healer's offer to resurrect you, "Resurrect now?" at your corpse,
-- "Equipping this item will bind it to you", and those of the auction house and the mailbox: left and right choose a button, Enter presses the chosen one, Escape
-- closes the question where the game allows it.
-- Destroying starts on No, because it cannot be undone, and so does a duel,
-- because it can pop up just as you press Enter. Binding an item to you cannot be
-- undone either, so that starts on Cancel. Release Spirit starts on
-- nothing, so Enter still opens chat to ask for a resurrection until an arrow
-- key has chosen a button. The spirit healer starts on Yes only when it costs
-- nothing. Cancelling an auction loses the deposit, so it starts on No, and so
-- does the warning about a strange price. At the mailbox, paying for what is in a
-- letter, deleting one that isn't empty and sending an item you could still return
-- to its vendor start on No as well. The others start on Yes, also bidding
-- and buying out: those take two presses of Enter before the question comes.
-- When the only button is already chosen, left and right stay with the game, so
-- you can still turn with them while "Resurrect now?" is open.
-- While a question is open the bag, quest, talk, trainer, vendor, auction and
-- mail keys stand back. The question itself stands back while a button is selected
-- in the row that opens the game's windows.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton          = ns.KeyButton
local UpdateBagKeys      = ns.UpdateBagKeys
local UpdateQuestKeys    = ns.UpdateQuestKeys
local UpdateTalkKeys     = ns.UpdateTalkKeys
local UpdateTrainerKeys  = ns.UpdateTrainerKeys
local UpdateMerchantKeys = ns.UpdateMerchantKeys
local UpdateAuctionKeys  = ns.UpdateAuctionKeys
local UpdateMailKeys     = ns.UpdateMailKeys

local YES_BUTTON, NO_BUTTON = 1, 2
local NOTHING = 0       -- no button is chosen yet
local MAX_BUTTONS = 4   -- the most this window can have; unused ones are hidden

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
local dialog           -- the open question, or nil
local choice = NO_BUTTON
-- A duel can come while another question is open. The newest one has the keys,
-- the older ones wait here and get them back when it closes.
local waiting = {}

-- The chosen button gets the game's own mouse-over look. The game reuses these
-- buttons for its other questions, so the look must always be taken off again.
local lit

local function Unlight()
    if lit then lit:UnlockHighlight() end
    lit = nil
end

local function LightChoice()
    Unlight()
    if choice == NOTHING then return end
    lit = dialog:GetButton(choice)
    lit:LockHighlight()
end

local UpdateAskKeys

-- chooses the first button that is showing, looking from one index to another
local function ChooseShown(from, to, step)
    for index = from, to, step do
        local button = dialog:GetButton(index)
        if button and button:IsShown() then
            choice = index
            UpdateAskKeys()   -- the first choice also takes Enter
            return
        end
    end
end

-- with nothing chosen yet, left takes the leftmost button and right the rightmost
local LEFT = KeyButton("KeyNavButtonAskLeft", function()
    if not dialog then return end
    if choice == NOTHING then
        ChooseShown(1, MAX_BUTTONS, 1)
    else
        ChooseShown(choice - 1, 1, -1)
    end
end)
local RIGHT = KeyButton("KeyNavButtonAskRight", function()
    if not dialog then return end
    if choice == NOTHING then
        ChooseShown(MAX_BUTTONS, 1, -1)
    else
        ChooseShown(choice + 1, MAX_BUTTONS, 1)
    end
end)
local PRESS = KeyButton("KeyNavButtonAskPress", function()
    if dialog and choice ~= NOTHING then dialog:GetButton(choice):Click() end
end)

-- Equipping or using an item may be refused to addon code, so for the questions
-- about binding one the game's own secure button presses the chosen button.
local SECURE_PRESS = "KeyNavButtonAskSecurePress"
local securePress = CreateFrame("Button", SECURE_PRESS, nil, "SecureActionButtonTemplate")
securePress:RegisterForClicks("AnyDown")
securePress:SetAttribute("useOnKeyDown", true)
securePress:SetAttribute("type", "click")
securePress:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local button = dialog and choice ~= NOTHING and dialog:GetButton(choice) or nil
    self:SetAttribute("clickbutton", button)
end)

local BINDS_ITEM = {
    EQUIP_BIND            = true,
    EQUIP_BIND_REFUNDABLE = true,   -- could still be returned to its vendor
    EQUIP_BIND_TRADEABLE  = true,   -- could still be traded to your group
    USE_BIND              = true,
}

-- whether left or right could choose a button other than the present one
local function HasOtherButton()
    for index = 1, MAX_BUTTONS do
        local button = dialog:GetButton(index)
        if index ~= choice and button and button:IsShown() then return true end
    end
    return false
end

function UpdateAskKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if not dialog or inCombat or ns.inMenu then
        Unlight()   -- in combat the question is for the mouse
        return
    end
    if HasOtherButton() then
        SetOverrideBindingClick(owner, true, "LEFT", LEFT)
        SetOverrideBindingClick(owner, true, "RIGHT", RIGHT)
    end
    if choice ~= NOTHING then
        local press = BINDS_ITEM[dialog.which] and SECURE_PRESS or PRESS
        SetOverrideBindingClick(owner, true, "ENTER", press)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", press)
    end
    LightChoice()
end

-- for the other files, a selection in that row counts as a question too
local function UpdateAllKeys()
    ns.asking = dialog ~= nil or ns.inMenu or false
    UpdateBagKeys()
    UpdateQuestKeys()
    UpdateTalkKeys()
    UpdateTrainerKeys()
    UpdateMerchantKeys()
    UpdateAuctionKeys()
    UpdateMailKeys()
    UpdateAskKeys()
end

local function Asked(shown, firstChoice)
    ns.LeaveMenu()   -- the newest has the keys
    Unlight()
    if dialog and dialog ~= shown then
        table.insert(waiting, { dialog = dialog, choice = choice })
    end
    dialog, choice = shown, firstChoice
    UpdateAllKeys()
end

local function Answered(hidden)
    if hidden ~= dialog then
        for i = #waiting, 1, -1 do
            if waiting[i].dialog == hidden then table.remove(waiting, i) end
        end
        return
    end
    Unlight()
    local older = table.remove(waiting)
    if older then
        dialog, choice = older.dialog, older.choice
        UpdateAskKeys()
        return
    end
    dialog = nil
    UpdateAllKeys()
end

local question = StaticPopupDialogs["KEYNAV_DESTROY"]
question.OnShow = function(shown) Asked(shown, NO_BUTTON) end
question.OnHide = Answered

-- The game asks many things with this same window; only these are ours.
-- Returns the button to start on, or nil when the question is not ours.
local function FirstChoice(which, data)
    if which == "CONFIRM_BINDER" then return YES_BUTTON end   -- an innkeeper's new home
    if which == "CONFIRM_PROFESSION" then return YES_BUTTON end   -- a trainer's new profession
    if BINDS_ITEM[which] then return NO_BUTTON end   -- equipping or using binds it to you
    if which == "DUEL_REQUESTED" then return NO_BUTTON end
    if which == "DEATH" then return NOTHING end   -- Release Spirit
    if which == "RECOVER_CORPSE" then return YES_BUTTON end   -- at your corpse; only has Accept
    -- The spirit healer: the game has one question for low levels, who pay
    -- nothing, and others that warn of sickness or damaged items.
    if which == "XP_LOSS_NO_SICKNESS_NO_DURABILITY" then return YES_BUTTON end
    if which:find("^XP_LOSS") then return NO_BUTTON end
    if which == "BUYOUT_AUCTION" or which == "BID_AUCTION" then return YES_BUTTON end
    if which == "CANCEL_AUCTION" or which == "AUCTION_HOUSE_POST_WARNING" then return NO_BUTTON end
    if which == "AUCTION_HOUSE_POST_ERROR" then return YES_BUTTON end   -- only has Okay
    if which == "COD_CONFIRMATION" or which == "DELETE_MAIL" or which == "DELETE_MONEY"
        or which == "CONFIRM_MAIL_ITEM_UNREFUNDABLE" then
        return NO_BUTTON
    end
    if which == "COD_ALERT" then return YES_BUTTON end   -- only has Close
    if which == "GENERIC_CONFIRMATION" and data
        and data.text == SELL_ALL_JUNK_ITEMS_POPUP then
        return YES_BUTTON
    end
    return nil
end

local hooked = {}
hooksecurefunc("StaticPopup_Show", function(which, _, _, data)
    local firstChoice = FirstChoice(which, data)
    if not firstChoice then return end
    local shown = StaticPopup_FindVisible(which, data)
    if not shown then return end
    if not hooked[shown] then
        hooked[shown] = true
        -- A frame inside the window is hidden together with it. The window's own
        -- script won't do: the game replaces it while a buyout is on its way.
        local inside = CreateFrame("Frame", nil, shown)
        inside.ignoreInLayout = true
        inside:SetScript("OnHide", function() Answered(shown) end)
    end
    Asked(shown, firstChoice)
end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateAskKeys()
end)

-- shared with the other KeyNav files
ns.UpdateAllKeys = UpdateAllKeys
