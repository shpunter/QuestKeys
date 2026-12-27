-- Takes the arrow keys while you are in BossNav's group finder window, and Enter
-- once something is selected. That window opens beside the game's Looking For Group
-- window, which has the keys first: right past its tabs leads here, left goes back.
-- Gives them back when it closes, in combat, and while a question, a quest, an NPC's
-- lines or another window has the keys. While you type in a level box, that has them.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local ClickButton   = ns.ClickButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
ns.finding = false

-- Every search brings new lines. So the frame around the selection is simply
-- checked all the time, but only while the keys are here.
local LOOK_AGAIN = 0.05   -- seconds
local watch = CreateFrame("Frame")
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    ns.RefreshFinder()
end)

-- Searching may be refused to addon code, so the game's own secure button does
-- the clicks.
local PRESS = ClickButton("KeyNavButtonFinderPress", function()
    return ns.PressInFinder()
end, ns.RefreshFinder)

local UpdateFinderKeys

local ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonFinder" .. dir, function()
        if ns.MoveInFinder(dir) then
            UpdateFinderKeys()   -- the first press also takes Enter
        else
            ns.LeaveWindow("finder", dir)
        end
    end)
end

-- gives the keys out again from scratch, for whatever is open now
function UpdateFinderKeys()
    local hasKeys = ns.HasKeys("finder")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local finding = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if finding then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.FinderActive() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
        end
        ns.RefreshFinder()
    else
        ns.HideFinderMarker()
    end
    watch:SetShown(finding)
    if finding ~= ns.finding then
        ns.finding = finding
        UpdateBagKeys()
    end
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

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateFinderKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateFinderKeys = UpdateFinderKeys
