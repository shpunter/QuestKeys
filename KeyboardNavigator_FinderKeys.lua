-- Takes the arrow keys while you are in BossNav's group finder window, and Enter
-- once something is selected. That window opens beside the game's Looking For Group
-- window, which has the keys first: right past its tabs leads here, left goes back.
-- Gives them back when it closes, in combat, and while a question, a quest, an NPC's
-- lines or another window has the keys. While you type in a level box, that has them.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton   = ns.KeyButton
local ClickButton = ns.ClickButton

local PRESS
ns.finding = false   -- kept by keys.Update

-- Every search brings new lines. So the frame around the selection is simply
-- checked all the time, but only while the keys are here.
local keys = ns.NewWindowKeys("finder", {
    flag = "finding",
    bind = function(Bind)
        if ns.FinderActive() then Bind("ENTER", PRESS) end
    end,
    refresh = function() ns.RefreshFinder() end,
    hide = ns.HideFinderMarker,
    lookAgain = 0.05,   -- seconds
})
local UpdateFinderKeys = keys.Update

-- Searching may be refused to addon code, so the game's own secure button does
-- the clicks.
PRESS = ClickButton("KeyNavButtonFinderPress", function()
    return ns.PressInFinder()
end, ns.RefreshFinder)

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonFinder" .. dir, function()
        if ns.MoveInFinder(dir) then
            UpdateFinderKeys()   -- the first press also takes Enter
        else
            ns.LeaveWindow("finder", dir)
        end
    end)
end

ns.AddWindow("finder", {
    quiet = true,   -- the game's window opens with it and comes first
    isOpen = ns.FinderOpen,
    frames = function() return { BossNavLFG.window } end,
    arrive = function(dir)
        if not ns.FinderActive() then ns.MoveInFinder(dir) end
        ns.RefreshFinder()
    end,
})

EventUtil.ContinueOnAddOnLoaded("BossNav", function()
    local window = ns.SetUpFinder()
    if not window then return end
    window:HookScript("OnShow", function()
        ns.HookFinderBoxes()
        UpdateFinderKeys()
    end)
    window:HookScript("OnHide", function()
        ns.ForgetFinder()
        UpdateFinderKeys()
    end)
end)

-- shared with the other KeyboardNavigator files
ns.UpdateFinderKeys = UpdateFinderKeys
