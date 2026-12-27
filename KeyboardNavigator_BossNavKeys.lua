-- Takes the arrow keys while BossNav's window (the dungeon map with its Dungeons,
-- Quests, Loot and Profs tabs) is open, and Enter once something is selected.
-- Gives them back when it closes, in combat, and while a question, a quest, an
-- NPC's lines or another window has the keys. Left and right past the edge go to
-- the window beside it.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton   = ns.KeyButton
local ClickButton = ns.ClickButton

local PRESS
ns.bossnaving = false   -- kept by keys.Update

-- BossNav redraws its lists while you are there (kills, loot, the dungeon you
-- walk to). So the frame around the selection is simply checked all the time,
-- but only while the keys are here.
local keys = ns.NewWindowKeys("bossnav", {
    flag = "bossnaving",
    bind = function(Bind)
        if ns.BossNavActive() then Bind("ENTER", PRESS) end
    end,
    refresh = function() ns.RefreshBossNav() end,
    hide = ns.HideBossNavMarker,
    lookAgain = 0.1,   -- seconds
})
local UpdateBossNavKeys = keys.Update

-- A button may open the world map, which addon code may not do in every case, so
-- the game's own secure button does the clicks.
PRESS = ClickButton("KeyNavButtonBossNavPress", function()
    return ns.PressInBossNav()
end, function() ns.BossNavPressed() end)

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonBossNav" .. dir, function()
        if ns.MoveInBossNav(dir) then
            UpdateBossNavKeys()   -- the first press also takes Enter
        else
            ns.LeaveWindow("bossnav", dir)
        end
    end)
end

ns.AddWindow("bossnav", {
    isOpen = ns.BossNavOpen,
    frames = function() return { BossNavMapFrame } end,
    arrive = ns.ArriveInBossNav,
})

EventUtil.ContinueOnAddOnLoaded("BossNav", function()
    local window = BossNavMapFrame
    if not window then return end
    window:HookScript("OnShow", UpdateBossNavKeys)
    window:HookScript("OnHide", function()
        ns.ForgetBossNav()
        UpdateBossNavKeys()
    end)
end)
