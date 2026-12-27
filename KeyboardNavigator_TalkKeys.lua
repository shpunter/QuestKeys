-- Takes the up and down arrows and Enter while an NPC offers lines to pick, and
-- gives them back when the window closes, in combat, and while the
-- "Destroy ...?" question is open. Meanwhile the bag keys stand back.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local LightLine     = ns.LightLine
local UnlightLine   = ns.UnlightLine
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local UP   = KeyButton("KeyNavButtonTalkUp", function() ns.MoveLine(-1) end)
local DOWN = KeyButton("KeyNavButtonTalkDown", function() ns.MoveLine(1) end)
local PICK = KeyButton("KeyNavButtonTalkPick", ns.PickLine)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateTalkKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local talking = false
    if inCombat or ns.asking then
        UnlightLine()
    else
        talking = LightLine()
    end
    if talking then
        SetOverrideBindingClick(owner, true, "UP", UP)
        SetOverrideBindingClick(owner, true, "DOWN", DOWN)
        SetOverrideBindingClick(owner, true, "ENTER", PICK)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", PICK)
    end
    if talking ~= ns.talking then
        ns.talking = talking
        UpdateBagKeys()
    end
end

local function Closed()
    ns.ForgetLine()
    UpdateTalkKeys()
end

-- The game fills the gossip window after showing it, and again for every page.
hooksecurefunc(GossipFrame, "Update", UpdateTalkKeys)
GossipFrame:HookScript("OnHide", Closed)
-- scrolling hands the buttons to other lines
GossipFrame.GreetingPanel.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnUpdate, function()
    if ns.talking and not inCombat then LightLine() end
end, owner)

-- The quest list is filled when it shows, and by a direct call when it changes.
QuestFrameGreetingPanel:HookScript("OnShow", UpdateTalkKeys)
QuestFrameGreetingPanel:HookScript("OnHide", Closed)
hooksecurefunc("QuestFrameGreetingPanel_OnShow", UpdateTalkKeys)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateTalkKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateTalkKeys = UpdateTalkKeys
