-- Keyboard control of these questions: our "Destroy ...?" and the game's "Sell
-- all junk?", "make this inn your new home?", a trainer's "you may only know two
-- professions", "... has challenged you to a duel", "Release Spirit", the
-- spirit healer's offer to resurrect you, another player's offer to do so,
-- "Resurrect now?" at your corpse,
-- "Equipping this item will bind it to you", "Do you want to replace" one
-- enchantment with another, "Enchanting this item will bind it", "Do you really
-- want to reset all of your instances?", "... has been blocked from an action only
-- available to the Blizzard UI", and those of the
-- auction house, the mailbox, the bank and the equipment sets: left and right choose a
-- button, Enter presses the chosen one, Escape closes the question where the game
-- allows it.
-- Destroying starts on No, because it cannot be undone, and so does a duel,
-- because it can pop up just as you press Enter. Binding an item to you cannot be
-- undone either, so that starts on Cancel, and replacing an enchantment loses the
-- old one, so that starts on No. Release Spirit starts on
-- nothing, so Enter still opens chat to ask for a resurrection until an arrow
-- key has chosen a button, and so does another player's offer to resurrect you,
-- because you may want to wait until it is safe. The spirit healer starts on Yes only when it costs
-- nothing. Cancelling an auction loses the deposit, so it starts on No, and so
-- does the warning about a strange price. At the mailbox, paying for what is in a
-- letter, deleting one that isn't empty and sending an item you could still return
-- to its vendor start on No as well, and so do deleting an equipment set and
-- replacing one by a new one of the same name. Buying a bag slot at the bank starts
-- on No too, because you can't sell it again, and so does resetting your instances,
-- because what you did in them is lost. When an addon is blocked the question starts on
-- Ignore, because Disable reloads the UI. The others start on Yes, also bidding
-- and buying out: those take two presses of Enter before the question comes.
-- An invitation to a group can also pop up just as you press Enter. A plain one
-- starts on nothing, like Release Spirit. One that asks for your role has a window of
-- its own: it starts on a role, Enter ticks it, down goes to Accept and Decline and
-- up goes back to the roles. The group leader's "Select Your Role" works the same
-- way, with only Accept below the roles.
-- When the only button is already chosen, left and right stay with the game, so
-- you can still turn with them while "Resurrect now?" is open.
-- While a question is open the bag, quest, talk, trainer, vendor, auction, mail
-- and bank keys stand back. The question itself stands back while a button is selected
-- in the row that opens the game's windows, or someone in your party.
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

local Warn               = ns.Warn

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

-- The windows that ask for your role, and what can be chosen in them: a row of
-- roles and below that a row of buttons. An invitation has Accept and Decline,
-- the group leader's "Select Your Role" only Accept.
local invite = LFGInvitePopup
local poll = RolePollPopup
local ROLE_WINDOWS = {
    [invite] = {
        LFGInvitePopupRoleButtonTank, LFGInvitePopupRoleButtonHealer, LFGInvitePopupRoleButtonDPS,
        LFGInvitePopupAcceptButton, LFGInvitePopupDeclineButton,
    },
    [poll] = {
        RolePollPopupRoleButtonTank, RolePollPopupRoleButtonHealer, RolePollPopupRoleButtonDPS,
        RolePollPopupAcceptButton,
    },
}
local ROLES, ACCEPT, DECLINE = 3, 4, 5
local marker = ns.NewMarker()   -- the roles have no mouse-over look

-- whether a role is needed and your class can take it
local function CanTake(buttons, role)
    return buttons[role].checkButton:IsEnabled()
end

-- the role that is ticked, or else the first you can take; nil when there is none
local function FirstRole(buttons)
    local first
    for role = 1, ROLES do
        if CanTake(buttons, role) then
            if buttons[role].checkButton:GetChecked() then return role end
            first = first or role
        end
    end
    return first
end

-- The chosen button gets the game's own mouse-over look. The game reuses these
-- buttons for its other questions, so the look must always be taken off again.
local lit

local function Unlight()
    if lit then lit:UnlockHighlight() end
    lit = nil
    marker:Hide()
end

local function LightChoice()
    Unlight()
    if choice == NOTHING then return end
    if ROLE_WINDOWS[dialog] then
        marker:PutOn(ROLE_WINDOWS[dialog][choice])
        return
    end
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

-- Moves in a window that asks for your role; stays put at the edges. Accept can be
-- chosen before a role is ticked, so that down never leads to Decline instead.
local function MoveInRoles(buttons, dir)
    if dir == "DOWN" then
        if choice <= ROLES then choice = ACCEPT end
    elseif dir == "UP" then
        if choice > ROLES then choice = FirstRole(buttons) or choice end
    elseif choice > ROLES then
        choice = (dir == "RIGHT" and buttons[DECLINE]) and DECLINE or ACCEPT
    else
        local step = dir == "LEFT" and -1 or 1
        local to = choice + step
        while to >= 1 and to <= ROLES and not CanTake(buttons, to) do to = to + step end
        if to >= 1 and to <= ROLES then choice = to end
    end
    LightChoice()
end

local ROLE_ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ROLE_ARROWS[dir] = KeyButton("KeyNavButtonInvite" .. dir, function()
        local buttons = ROLE_WINDOWS[dialog]
        if buttons then MoveInRoles(buttons, dir) end
    end)
end

-- what Enter has to click in a window that asks for your role, or nil
local function RoleWindowButton(buttons)
    if choice == ACCEPT and not buttons[ACCEPT]:IsEnabled() then
        Warn(FirstRole(buttons) and "Choose a role first." or "They don't need a role you can take.")
        return nil
    end
    return buttons[choice]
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

-- Equipping, using or enchanting an item, buying bank slots and joining with a role may
-- be refused to addon code, so for the questions about that the game's own secure button presses the chosen button.
local SECURE_PRESS = "KeyNavButtonAskSecurePress"
local securePress = CreateFrame("Button", SECURE_PRESS, nil, "SecureActionButtonTemplate")
securePress:RegisterForClicks("AnyDown")
securePress:SetAttribute("useOnKeyDown", true)
securePress:SetAttribute("type", "click")
securePress:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local button
    if ROLE_WINDOWS[dialog] then
        button = RoleWindowButton(ROLE_WINDOWS[dialog])
    elseif dialog and choice ~= NOTHING then
        button = dialog:GetButton(choice)
    end
    self:SetAttribute("clickbutton", button)
end)

-- None of these can be undone, so they all start on No or Cancel.
local ONLY_SECURE = {
    EQUIP_BIND                 = true,
    EQUIP_BIND_REFUNDABLE      = true,   -- could still be returned to its vendor
    EQUIP_BIND_TRADEABLE       = true,   -- could still be traded to your group
    USE_BIND                   = true,
    BIND_ENCHANT               = true,
    REPLACE_ENCHANT            = true,   -- also poisons, sharpening stones and the like
    REPLACE_TRADESKILL_ENCHANT = true,   -- from the professions window
    TRADE_REPLACE_ENCHANT      = true,   -- on an item someone trades with you
    CONFIRM_BUY_BANK_TAB       = true,   -- a bag slot at the bank
    ACCOUNT_BANK_DEPOSIT_NO_REFUND_CONFIRM = true,   -- could still be returned to its vendor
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
    if not dialog or inCombat or ns.inMenu or ns.inParty then
        Unlight()   -- in combat the question is for the mouse
        return
    end
    if ROLE_WINDOWS[dialog] then
        for key, button in pairs(ROLE_ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        SetOverrideBindingClick(owner, true, "ENTER", SECURE_PRESS)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", SECURE_PRESS)
        LightChoice()
        return
    end
    if HasOtherButton() then
        SetOverrideBindingClick(owner, true, "LEFT", LEFT)
        SetOverrideBindingClick(owner, true, "RIGHT", RIGHT)
    end
    if choice ~= NOTHING then
        local press = ONLY_SECURE[dialog.which] and SECURE_PRESS or PRESS
        SetOverrideBindingClick(owner, true, "ENTER", press)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", press)
    end
    LightChoice()
end

-- for the other files, a selection in that row or in your party counts as a question too
local function UpdateAllKeys()
    ns.asking = dialog ~= nil or ns.inMenu or ns.inParty or false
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
    ns.LeaveParty()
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
    if ONLY_SECURE[which] then return NO_BUTTON end   -- binds it, replaces its enchantment or costs money
    if which == "DUEL_REQUESTED" then return NO_BUTTON end
    if which == "CONFIRM_RESET_INSTANCES" then return NO_BUTTON end   -- from your portrait's menu
    -- an addon was blocked: Disable turns it off and reloads the UI, so start on Ignore
    if which == "ADDON_ACTION_FORBIDDEN" then return NO_BUTTON end
    if which == "DEATH" then return NOTHING end   -- Release Spirit
    -- another player wants to resurrect you
    if which == "RESURRECT" or which == "RESURRECT_NO_SICKNESS" or which == "RESURRECT_NO_TIMER" then
        return NOTHING
    end
    if which == "PARTY_INVITE" then return NOTHING end   -- an invitation without roles
    -- your group is full, or was listed too long, and left the list; only have Okay
    if which == "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS"
        or which == "LFG_LIST_ENTRY_EXPIRED_TIMEOUT" then
        return YES_BUTTON
    end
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
    if which == "CONFIRM_SAVE_EQUIPMENT_SET" then return YES_BUTTON end
    if which == "CONFIRM_DELETE_EQUIPMENT_SET" or which == "CONFIRM_OVERWRITE_EQUIPMENT_SET" then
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

-- The game fills the invitation after showing it. Not all roles may be needed, and
-- when only one is left it is ticked already.
hooksecurefunc("LFGInvitePopup_Update", function()
    if invite:IsShown() then Asked(invite, FirstRole(ROLE_WINDOWS[invite]) or ACCEPT) end
end)
invite:HookScript("OnHide", function() Answered(invite) end)

-- The group leader asks everyone for a role. The game ticks the role you have
-- already before it shows the window.
poll:HookScript("OnShow", function()
    Asked(poll, FirstRole(ROLE_WINDOWS[poll]) or ACCEPT)
end)
poll:HookScript("OnHide", function() Answered(poll) end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateAskKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateAllKeys = UpdateAllKeys
