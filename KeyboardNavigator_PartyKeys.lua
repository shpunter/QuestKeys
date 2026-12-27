-- Hold P and press up or down to select someone in your party. Then P can be let
-- go: up and down go on, Enter opens the menu that the right mouse button opens,
-- and in there the arrows choose and Enter presses. Escape goes back, and waiting a
-- few seconds without an open menu leaves the party as well.
-- Meanwhile all other keys of this addon stand back, as they do for a question.
-- In combat the keys are the game's.
-- When P also uses an action button, that has to wait until P is let go, and
-- doesn't happen when an arrow was pressed meanwhile. That is only so while you are
-- in a party and out of combat.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton

local HOLD = "P"
local PATIENCE = 5        -- seconds until an untouched selection goes away
local LOOK_AGAIN = 0.05   -- seconds

local holdOwner = CreateFrame("Frame")    -- P itself
local partyOwner = CreateFrame("Frame")   -- the other keys, while P is held or someone is selected
local inCombat = InCombatLockdown()
local held = false        -- whether P is down
local used = false        -- whether an arrow was pressed since P went down
local leaveAt = 0
local menuWasOpen = false

---------------------------------------------------------------- what P does otherwise

local BARS = {
    ACTIONBUTTON          = "ActionButton",
    MULTIACTIONBAR1BUTTON = "MultiBarBottomLeftButton",
    MULTIACTIONBAR2BUTTON = "MultiBarBottomRightButton",
    MULTIACTIONBAR3BUTTON = "MultiBarRightButton",
    MULTIACTIONBAR4BUTTON = "MultiBarLeftButton",
    MULTIACTIONBAR5BUTTON = "MultiBar5Button",
    MULTIACTIONBAR6BUTTON = "MultiBar6Button",
    MULTIACTIONBAR7BUTTON = "MultiBar7Button",
}

-- the action button that P is set to in the game's key bindings, or nil
local function ActionButton()
    local bar, number = GetBindingAction(HOLD):match("^(.*BUTTON)(%d+)$")
    return bar and BARS[bar] and _G[BARS[bar] .. number]
end

-- Only the game's own secure button may use an action.
local ACTION = "KeyNavButtonPartyAction"
local action = CreateFrame("Button", ACTION, nil, "SecureActionButtonTemplate")
action:RegisterForClicks("AnyUp")
action:SetAttribute("useOnKeyDown", false)
action:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local button = not used and ActionButton()
    used = false
    self:SetAttribute("type", button and "action" or nil)
    self:SetAttribute("action", button and button.action or nil)
end)

local function InParty()
    return IsInGroup() and not IsInRaid()
end

local function UpdateHoldKey()
    if InCombatLockdown() then return end
    ClearOverrideBindings(holdOwner)
    if not inCombat and InParty() and ActionButton() then
        SetOverrideBindingClick(holdOwner, true, HOLD, ACTION)
    end
end

---------------------------------------------------------------- the selection

local function LeaveParty()
    if not ns.inParty then return end
    ns.inParty = false
    ns.ForgetParty()
    if InCombatLockdown() then return end
    ClearOverrideBindings(partyOwner)
    ns.UpdateAllKeys()
end

local TakeKeys

-- Enter: the game's secure button does the click, because addon code may not open
-- this menu without breaking some of its choices.
local PRESS = ns.ClickButton("KeyNavButtonPartyPress", function(mouseButton)
    -- the menu opened or closed just now, and Enter was still for the other
    if (mouseButton == "RightButton") == (ns.OpenMenu() ~= nil) then return nil end
    return ns.PressInParty()
end, function()
    if not ns.inParty then return end
    if not ns.OpenMenu() then   -- a choice was made
        LeaveParty()
        return
    end
    if not menuWasOpen then ns.PlacePartyMenu() end
    TakeKeys()
end)

local ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonParty" .. dir, function()
        if InCombatLockdown() or not ns.inParty then return end
        if held then used = true end
        ns.MoveInParty(dir)
        TakeKeys()
    end)
end

-- back from a submenu, from the menu, and then out of the party
local LEAVE = KeyButton("KeyNavButtonPartyLeave", function()
    local menu = ns.OpenMenu()
    if not menu then
        LeaveParty()
        return
    end
    menu:Close()
    ns.RefreshPartyMarker()
    TakeKeys()
end)

function TakeKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(partyOwner)
    menuWasOpen = ns.OpenMenu() ~= nil
    leaveAt = GetTime() + PATIENCE
    SetOverrideBindingClick(partyOwner, true, "UP", ARROWS.UP)
    SetOverrideBindingClick(partyOwner, true, "DOWN", ARROWS.DOWN)
    if menuWasOpen then
        SetOverrideBindingClick(partyOwner, true, "LEFT", ARROWS.LEFT)
        SetOverrideBindingClick(partyOwner, true, "RIGHT", ARROWS.RIGHT)
    end
    if ns.SelectedMember() then
        local mouseButton = menuWasOpen and "LeftButton" or "RightButton"
        SetOverrideBindingClick(partyOwner, true, "ENTER", PRESS, mouseButton)
        SetOverrideBindingClick(partyOwner, true, "NUMPADENTER", PRESS, mouseButton)
        SetOverrideBindingClick(partyOwner, true, "ESCAPE", LEAVE)
    end
    ns.RefreshPartyMarker()
end

local function PressedHold()
    used = false
    if ns.inParty or GetCurrentKeyBoardFocus() or IsModifierKeyDown() or ns.OpenMenu()
        or not ns.HasParty() then
        return
    end
    ns.LeaveMenu()
    ns.inParty = true
    ns.UpdateAllKeys()   -- the others let go of the arrows
    TakeKeys()
end

-- Portraits come and go, and menus close by themselves.
local function LookAgain()
    local menuOpen = ns.OpenMenu() ~= nil
    if not ns.SelectedMember() then
        -- nobody yet, or not the same person any more: then their menu goes too
        if menuOpen and menuWasOpen then Menu.GetManager():CloseMenus() end
        if not held or menuWasOpen then LeaveParty() end
    elseif menuOpen ~= menuWasOpen then
        TakeKeys()
    elseif not menuOpen and not held and GetTime() > leaveAt then
        LeaveParty()
    else
        ns.RefreshPartyMarker()
    end
end

-- There is no event for a key that has another use, so P is looked at all the time,
-- but only in a party and out of combat.
local waited = 0
holdOwner:SetScript("OnUpdate", function(_, elapsed)
    if inCombat or InCombatLockdown() then return end
    local down = InParty() and IsKeyDown(HOLD) or false
    if down ~= held then
        held = down
        if held then PressedHold() end
    end
    if not ns.inParty then return end
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    LookAgain()
end)

local lastBinding
holdOwner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
holdOwner:RegisterEvent("PLAYER_REGEN_ENABLED")
holdOwner:RegisterEvent("PLAYER_ENTERING_WORLD")
holdOwner:RegisterEvent("GROUP_ROSTER_UPDATE")
holdOwner:RegisterEvent("UPDATE_BINDINGS")
holdOwner:SetScript("OnEvent", function(_, event)
    if event == "UPDATE_BINDINGS" then
        -- our own changes may cause this event as well
        local binding = GetBindingAction(HOLD)
        if binding == lastBinding then return end
        lastBinding = binding
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat, held = true, false
        LeaveParty()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
    end
    UpdateHoldKey()
end)

-- shared with the other KeyboardNavigator files
ns.LeaveParty = LeaveParty
