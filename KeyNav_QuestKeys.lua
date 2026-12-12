-- The keys for the three quest windows: Enter accepts an offered quest,
-- continues to hand one in and completes it; the arrow keys choose the reward,
-- or between Continue and Cancel when handing one in.
-- They are given back when the window closes, in combat, and while the
-- "Destroy ...?" question is open. Meanwhile the bag keys stand back.
-- Your saved key bindings never change.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local HideTip       = ns.HideTip
local MoveChoice    = ns.MoveChoice
local UpdateBagKeys = ns.UpdateBagKeys
local Warn          = ns.Warn

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButton" .. dir, function() MoveChoice(dir) end)
end

local ACCEPT = KeyButton("KeyNavButtonAccept", function()
    QuestFrameAcceptButton:Click()
end)

-- Handing a quest in: left and right choose Continue or Cancel, Enter presses
-- the chosen one, which gets the game's own mouse-over look.
local onCancel = false
local lit

local function UnlightChoice()
    if lit then lit:UnlockHighlight() end
    lit = nil
end

local function LightChoice()
    UnlightChoice()
    lit = onCancel and QuestFrameGoodbyeButton or QuestFrameCompleteButton
    lit:LockHighlight()
end

local TO_CONTINUE = KeyButton("KeyNavButtonToContinue", function()
    onCancel = false
    LightChoice()
end)
local TO_CANCEL = KeyButton("KeyNavButtonToCancel", function()
    onCancel = true
    LightChoice()
end)
local CONTINUE = KeyButton("KeyNavButtonContinue", function()
    if onCancel then
        QuestFrameGoodbyeButton:Click()
    elseif QuestFrameCompleteButton:IsEnabled() then
        QuestFrameCompleteButton:Click()
    else
        Warn("You haven't finished this quest yet.")
    end
end)
local COMPLETE = KeyButton("KeyNavButtonComplete", ns.CompleteQuest)

-- what Enter does in the quest window that is open, or nil when none is
local function EnterAction()
    if QuestFrameDetailPanel:IsVisible() then return ACCEPT end
    if QuestFrameProgressPanel:IsVisible() then return CONTINUE end
    if QuestFrameRewardPanel:IsVisible() then return COMPLETE end
    return nil
end

-- gives the keys out again from scratch, for whatever is open now
local function UpdateQuestKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    UnlightChoice()
    local enter = EnterAction()
    if inCombat or ns.asking then enter = nil end
    if enter then
        SetOverrideBindingClick(owner, true, "ENTER", enter)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", enter)
    end
    if enter == CONTINUE then
        SetOverrideBindingClick(owner, true, "LEFT", TO_CONTINUE)
        SetOverrideBindingClick(owner, true, "RIGHT", TO_CANCEL)
        LightChoice()
    end
    if enter == COMPLETE and GetNumQuestChoices() > 0 then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
    end
    local questing = enter ~= nil
    if questing ~= ns.questing then
        ns.questing = questing
        UpdateBagKeys()
    end
end

-- every quest starts on Continue again
QuestFrameProgressPanel:HookScript("OnHide", function() onCancel = false end)
for _, panel in ipairs({ QuestFrameDetailPanel, QuestFrameProgressPanel, QuestFrameRewardPanel }) do
    panel:HookScript("OnShow", UpdateQuestKeys)
    panel:HookScript("OnHide", UpdateQuestKeys)
end
QuestFrameRewardPanel:HookScript("OnHide", HideTip)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateQuestKeys()
end)

-- shared with the other KeyNav files
ns.UpdateQuestKeys = UpdateQuestKeys
