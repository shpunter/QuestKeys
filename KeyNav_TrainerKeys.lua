-- Takes the up and down arrows and Enter while a trainer's window is open, and
-- gives them back when it closes, in combat, and while the "Destroy ...?"
-- question is open. Meanwhile the bag keys stand back.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local HideSkillTip  = ns.HideSkillTip
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local UP    = KeyButton("KeyNavButtonSkillUp", function() ns.MoveSkill(-1) end)
local DOWN  = KeyButton("KeyNavButtonSkillDown", function() ns.MoveSkill(1) end)
local TRAIN = KeyButton("KeyNavButtonSkillTrain", ns.TrainSkill)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateTrainerKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local open = ClassTrainerFrame and ClassTrainerFrame:IsVisible() or false
    local training = open and not inCombat and not ns.asking
    if training then
        SetOverrideBindingClick(owner, true, "UP", UP)
        SetOverrideBindingClick(owner, true, "DOWN", DOWN)
        SetOverrideBindingClick(owner, true, "ENTER", TRAIN)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", TRAIN)
    end
    if training ~= ns.training then
        ns.training = training
        UpdateBagKeys()
    end
end

-- the game loads the trainer window when you first visit a trainer
EventUtil.ContinueOnAddOnLoaded("Blizzard_TrainerUI", function()
    ClassTrainerFrame:HookScript("OnShow", UpdateTrainerKeys)
    ClassTrainerFrame:HookScript("OnHide", function()
        HideSkillTip()
        UpdateTrainerKeys()
    end)
end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateTrainerKeys()
end)

-- shared with the other KeyNav files
ns.UpdateTrainerKeys = UpdateTrainerKeys
