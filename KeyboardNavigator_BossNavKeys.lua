-- Takes the arrow keys while BossNav's window (the dungeon map with its Dungeons,
-- Quests, Loot and Profs tabs) is open, and Enter once something is selected.
-- Gives them back when it closes, in combat, and while a question, a quest, an
-- NPC's lines or another window has the keys. Left and right past the edge go to
-- the window beside it.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local ClickButton   = ns.ClickButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
ns.bossnaving = false

-- BossNav redraws its lists while you are there (kills, loot, the dungeon you
-- walk to). So the frame around the selection is simply checked all the time,
-- but only while the keys are here.
local LOOK_AGAIN = 0.1   -- seconds
local watch = CreateFrame("Frame")
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    ns.RefreshBossNav()
end)

-- A button may open the world map, which addon code may not do in every case, so
-- the game's own secure button does the clicks.
local PRESS = ClickButton("KeyNavButtonBossNavPress", function()
    return ns.PressInBossNav()
end, function() ns.BossNavPressed() end)

local UpdateBossNavKeys

local ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonBossNav" .. dir, function()
        if ns.MoveInBossNav(dir) then
            UpdateBossNavKeys()   -- the first press also takes Enter
        else
            ns.LeaveWindow("bossnav", dir)
        end
    end)
end

-- gives the keys out again from scratch, for whatever is open now
function UpdateBossNavKeys()
    local hasKeys = ns.HasKeys("bossnav")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local here = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if here then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.BossNavActive() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
        end
        ns.RefreshBossNav()
    else
        ns.HideBossNavMarker()
    end
    watch:SetShown(here)
    if here ~= ns.bossnaving then
        ns.bossnaving = here
        UpdateBagKeys()
    end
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

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateBossNavKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateBossNavKeys = UpdateBossNavKeys
