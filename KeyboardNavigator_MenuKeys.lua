-- Alt+Ctrl+Left and Alt+Ctrl+Right select a button in the row that opens the
-- game's windows, whatever else is open. Enter then presses it and Escape leaves
-- it alone; so does waiting a few seconds, so that Enter opens chat again.
-- Meanwhile all other keys of this addon stand back, as they do for a question.
-- In combat the keys are the game's.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton

local owner = CreateFrame("Frame")       -- Alt+Ctrl+arrows, always
local menuOwner = CreateFrame("Frame")   -- Enter and Escape, while one is selected
local inCombat = InCombatLockdown()

local PATIENCE = 5   -- seconds until an untouched selection goes away
local timer

local function LeaveMenu()
    if not ns.inMenu then return end
    ns.inMenu = false
    if timer then timer:Cancel() end
    timer = nil
    ns.HideMenuMarker()
    if InCombatLockdown() then return end
    ClearOverrideBindings(menuOwner)
    ns.UpdateAllKeys()
end

-- Windows opened by addon code can stop working, so the game's own secure button
-- does the click.
local PRESS = "KeyNavButtonMenuPress"
local press = CreateFrame("Button", PRESS, nil, "SecureActionButtonTemplate")
press:RegisterForClicks("AnyDown")
press:SetAttribute("useOnKeyDown", true)
press:SetAttribute("type", "click")
press:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    self:SetAttribute("clickbutton", ns.MenuButton())
end)
press:SetScript("PostClick", LeaveMenu)

local LEAVE = KeyButton("KeyNavButtonMenuLeave", LeaveMenu)

local function TakeEnter()
    ClearOverrideBindings(menuOwner)
    for _, key in ipairs({ "ENTER", "NUMPADENTER", "ALT-CTRL-ENTER", "ALT-CTRL-NUMPADENTER" }) do
        if ns.MenuButton() == MainMenuMicroButton then
            -- This one ignores clicks without the mouse over it, so Enter becomes
            -- the game's own key for it. Like Escape, that first closes what is
            -- open; the selection stays until the game menu shows.
            SetOverrideBinding(menuOwner, true, key, "TOGGLEGAMEMENU")
        else
            SetOverrideBindingClick(menuOwner, true, key, PRESS)
        end
    end
    SetOverrideBindingClick(menuOwner, true, "ESCAPE", LEAVE)
end

local function Move(step)
    if InCombatLockdown() or inCombat then return end
    -- the first press only selects
    if not ns.SelectInMenu(ns.inMenu, step) then
        LeaveMenu()
        return
    end
    if not ns.inMenu then
        ns.LeaveParty()
        ns.inMenu = true
        ns.UpdateAllKeys()
    end
    TakeEnter()
    ns.ShowMenuMarker()
    if timer then timer:Cancel() end
    timer = C_Timer.NewTimer(PATIENCE, LeaveMenu)
end

local LEFT  = KeyButton("KeyNavButtonMenuLeft", function() Move(-1) end)
local RIGHT = KeyButton("KeyNavButtonMenuRight", function() Move(1) end)

local function UpdateMenuKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if inCombat then
        LeaveMenu()
        return
    end
    SetOverrideBindingClick(owner, true, "ALT-CTRL-LEFT", LEFT)
    SetOverrideBindingClick(owner, true, "ALT-CTRL-RIGHT", RIGHT)
end

GameMenuFrame:HookScript("OnShow", LeaveMenu)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateMenuKeys()
end)
UpdateMenuKeys()

-- shared with the other KeyboardNavigator files
ns.LeaveMenu = LeaveMenu
