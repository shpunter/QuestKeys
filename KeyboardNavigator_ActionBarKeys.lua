-- Takes the arrow keys, Enter and Backspace while a spell from the spellbook is
-- being put on the action bars. Gives them back once that is done, in combat, and
-- while a question, a quest or an NPC's lines have the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local ARROWS = {}
local PRESS = KeyButton("KeyNavButtonBarsPress", ns.PressInBars)
local DROP  = KeyButton("KeyNavButtonBarsDrop", ns.DropFromCursor)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateActionBarKeys()
    local hasKeys = ns.HasKeys("actionbars")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local placing = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if placing then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        SetOverrideBindingClick(owner, true, "ENTER", PRESS)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
        SetOverrideBindingClick(owner, true, "BACKSPACE", DROP)
        ns.ShowBars()
    else
        ns.HideBarMarker()
    end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonBars" .. dir, function()
        ns.MoveInBars(dir)
    end)
end

ns.AddWindow("actionbars", {
    isOpen = ns.BarsPlacing,
    frames = function() return {} end,   -- never beside another window
    arrive = function() ns.ShowBars() end,
})

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:RegisterEvent("CURSOR_CHANGED")
owner:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
owner:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
owner:SetScript("OnEvent", function(_, event)
    if event == "CURSOR_CHANGED" then
        ns.BarsCursorChanged()
        return
    elseif event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED" then
        if ns.BarsPlacing() and not inCombat and ns.HasKeys("actionbars") then ns.ShowBars() end
        return
    end
    inCombat = event == "PLAYER_REGEN_DISABLED"
    if inCombat and ns.BarsPlacing() then
        ns.StopPlacing()   -- the bars can't be changed in combat
        return
    end
    UpdateActionBarKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateActionBarKeys = UpdateActionBarKeys
