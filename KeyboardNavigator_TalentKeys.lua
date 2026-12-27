-- Takes the arrow keys while the talents window is open, and Enter, Ctrl+Enter,
-- Delete and Backspace once something is selected (until then Enter still opens
-- chat). Gives them back when it closes, in combat, and while a question, a
-- quest, an NPC's lines or another window has the keys. Left and right past its
-- edge go to the window beside it. While you type in the search box, that box has
-- the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton   = ns.KeyButton
local SecureClick = ns.SecureClick

-- Talents changed by addon code could stop working, so the game's own secure
-- button does the clicks.
local PRESS = SecureClick("KeyNavButtonTalentPress", ns.PressInTalents)
local APPLY = SecureClick("KeyNavButtonTalentApply", ns.ApplyTalents)
-- A right click takes a point back. With Shift it would also take back all the
-- talents that need this one, so Shift+Enter is not used here.
local BACK = SecureClick("KeyNavButtonTalentBack", ns.TakeBackTalent)

-- The game draws the talents anew whenever they change, some time after the
-- click. So the frame around the selection is simply checked all the time, but
-- only while the keys are here.
local keys = ns.NewWindowKeys("talents", {
    flag = "choosingTalents",
    bind = function(Bind)
        if not ns.TalentsActive() then return end
        Bind("ENTER", PRESS)
        Bind("CTRL-ENTER", APPLY)
        Bind("DELETE", BACK, "RightButton")
        Bind("BACKSPACE", BACK, "RightButton")
    end,
    refresh = function() ns.RefreshTalents(false) end,
    hide = ns.HideTalentMarker,
    lookAgain = 0.05,   -- seconds
})
local UpdateTalentKeys = keys.Update

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonTalent" .. dir, function()
        local moved = ns.MoveInTalents(dir)
        UpdateTalentKeys()   -- the first press also takes Enter
        if not moved then ns.LeaveWindow("talents", dir) end
    end)
end

ns.AddWindow("talents", {
    isOpen = ns.TalentsOpen,
    frames = function() return { PlayerSpellsFrame } end,
    arrive = function(dir)
        if ns.TalentsActive() then ns.RefreshTalents(true) else ns.MoveInTalents(dir) end
    end,
})

-- the game loads the talents window when you first open it or the spell book
EventUtil.ContinueOnAddOnLoaded("Blizzard_PlayerSpells", function()
    local window = PlayerSpellsFrame.TalentsFrame
    window:HookScript("OnShow", UpdateTalentKeys)
    window:HookScript("OnHide", function()
        ns.ForgetTalents()
        UpdateTalentKeys()
    end)
end)
