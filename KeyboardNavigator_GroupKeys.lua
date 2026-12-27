-- Takes the arrow keys while the Looking For Group window is open, and Enter and
-- Shift+Enter once something is selected (until then Enter still opens chat).
-- Gives them back when it closes, in combat, and while a question, a quest, an
-- NPC's lines or another window has the keys. While you type in one of its boxes,
-- that box has the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local ClickButton = ns.ClickButton

local PRESS
ns.grouping = nil   -- kept by keys.Update

-- Results arrive, groups disappear, the game opens another page. So the frame
-- around the selection is simply checked all the time, but only while the keys
-- are here.
local keys = ns.NewWindowKeys("groups", {
    flag = "grouping",
    bind = function(Bind)
        if not ns.GroupsActive() then return end
        Bind("ENTER", PRESS)
        Bind("SHIFT-ENTER", PRESS, "RightButton")
    end,
    refresh = function() ns.RefreshGroups(false) end,
    hide = ns.HideGroupMarker,
    lookAgain = 0.05,   -- seconds
})
local UpdateGroupKeys = keys.Update

-- Listing yourself, searching and whispering may be refused to addon code, so the
-- game's own secure button does the clicks.
-- A right click on a player opens the game's menu for them.
PRESS = ClickButton("KeyNavButtonGroupPress", function(mouseButton)
    return ns.PressInGroups(mouseButton == "RightButton")
end, ns.GroupsPressed)

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = ClickButton("KeyNavButtonGroup" .. dir, function()
        return ns.MoveInGroups(dir)
    end, function()
        ns.GroupsMoved()
        UpdateGroupKeys()   -- the first press also takes Enter
        if ns.grouping then ns.RefreshGroups(true) end
    end)
end

ns.AddWindow("groups", {
    isOpen = ns.GroupsOpen,
    frames = function() return { LFGParentFrame } end,
    arrive = function(dir)
        if not ns.GroupsActive() then ns.MoveInGroups(dir) end
        ns.RefreshGroups(true)
    end,
})

-- the game loads this window when you first open it
EventUtil.ContinueOnAddOnLoaded("Blizzard_GroupFinder_VanillaStyle", function()
    ns.SetUpGroups()
    LFGParentFrame:HookScript("OnShow", UpdateGroupKeys)
    LFGParentFrame:HookScript("OnHide", function()
        ns.ForgetGroups()
        UpdateGroupKeys()
    end)
end)

-- shared with the other KeyboardNavigator files
ns.UpdateGroupKeys = UpdateGroupKeys
