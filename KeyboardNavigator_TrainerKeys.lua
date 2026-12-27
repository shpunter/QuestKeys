-- Takes the up and down arrows and Enter while a trainer's window is open, and
-- gives them back when it closes, in combat, and while the "Destroy ...?"
-- question is open or another window has the keys. Left and right go to the
-- window beside it, if there is one.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton    = ns.KeyButton
local HideSkillTip = ns.HideSkillTip

local UP    = KeyButton("KeyNavButtonSkillUp", function() ns.MoveSkill(-1) end)
local DOWN  = KeyButton("KeyNavButtonSkillDown", function() ns.MoveSkill(1) end)
local TRAIN = KeyButton("KeyNavButtonSkillTrain", ns.TrainSkill)
local SIDES = {}

local keys = ns.NewWindowKeys("trainer", {
    flag = "training",
    yieldsTo = "question",
    bind = function(Bind)
        Bind("UP", UP)
        Bind("DOWN", DOWN)
        Bind("ENTER", TRAIN)
        for dir, button in pairs(SIDES) do   -- otherwise you still turn with them
            if ns.Beside("trainer", dir) then Bind(dir, button) end
        end
    end,
    hide = HideSkillTip,
})
local UpdateTrainerKeys = keys.Update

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

-- shared with the other KeyboardNavigator files
ns.UpdateTrainerKeys = UpdateTrainerKeys
