-- Takes the up and down arrows and Enter while a trainer's window is open, and
-- gives them back when it closes, in combat, and while the "Destroy ...?"
-- question is open or another window has the keys. Left and right go to the
-- window beside it, if there is one.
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
local SIDES = {}

-- gives the keys out again from scratch, for whatever is open now
local function UpdateTrainerKeys()
    local hasKeys = ns.HasKeys("trainer")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local training = hasKeys and not inCombat and not ns.asking
    if training then
        SetOverrideBindingClick(owner, true, "UP", UP)
        SetOverrideBindingClick(owner, true, "DOWN", DOWN)
        SetOverrideBindingClick(owner, true, "ENTER", TRAIN)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", TRAIN)
        for dir, button in pairs(SIDES) do   -- otherwise you still turn with them
            if ns.Beside("trainer", dir) then SetOverrideBindingClick(owner, true, dir, button) end
        end
    else
        HideSkillTip()
    end
    if training ~= ns.training then
        ns.training = training
        UpdateBagKeys()
    end
end

for _, dir in ipairs({ "LEFT", "RIGHT" }) do
    SIDES[dir] = KeyButton("KeyNavButtonSkill" .. dir, function()
        -- that window may have closed
        if not ns.LeaveWindow("trainer", dir) then UpdateTrainerKeys() end
    end)
end

ns.AddWindow("trainer", {
    isOpen = function() return ClassTrainerFrame ~= nil and ClassTrainerFrame:IsVisible() end,
    frames = function() return { ClassTrainerFrame } end,
    arrive = function() ns.MoveSkill(0) end,
})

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

-- shared with the other KeyboardNavigator files
ns.UpdateTrainerKeys = UpdateTrainerKeys
