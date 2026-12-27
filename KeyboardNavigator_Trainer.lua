-- The skills in a trainer's window: moving the game's own selection up or down
-- and pressing its Train button, exactly like mouse clicks.
-- The game loads this window when you first visit a trainer, so nothing here
-- may touch ClassTrainerFrame before a trainer is open.
local ADDON, ns = ...
-- from the files loaded before this one
local InView = ns.InView
local Warn   = ns.Warn

local tipButton     -- skill button our tooltip is showing for

-- The skills from top to bottom, without category headers and what is folded
-- away under them. A profession's next rank has a button of its own above the
-- list; the others only have one while scrolled into view.
local function Skills()
    local list = {}
    local step = ClassTrainerFrame.skillStepButton
    if step:IsShown() then
        list[1] = { place = step.displayIndex, skill = step:GetID(), button = step }
    end
    local scroll = ClassTrainerFrame.ScrollBox
    if not scroll:HasDataProvider() then return list end
    for _, node in scroll:EnumerateDataProviderEntireRange() do
        local data = node:GetData()
        local category = data.categoryNode
        if data.skillIndex and not (category and category:IsCollapsed()) then
            list[#list + 1] = { place = data.displayIndex, skill = data.skillIndex, node = node }
        end
    end
    return list
end

-- place of the selected skill in the list, or nil when none is selected
local function SelectedIndex(list)
    for i, line in ipairs(list) do
        if line.place == ClassTrainerFrame.selectedService then return i end
    end
    return nil
end

local function SkillType(line)
    return (select(2, GetTrainerServiceInfo(line.skill)))
end

-- where to start: the first skill you can learn, or simply the first one
local function StartIndex(list)
    for i, line in ipairs(list) do
        if SkillType(line) == "available" then return i end
    end
    return 1
end

local function Button(line)
    return line.button or ClassTrainerFrame.ScrollBox:FindFrame(line.node)
end

local function Visible(line)
    return line.button or InView(ClassTrainerFrame.ScrollBox, Button(line))
end

local function HideSkillTip()
    if tipButton and GameTooltip:IsOwned(tipButton) then
        tipButton:GetScript("OnLeave")(tipButton)
    end
    tipButton = nil
end

-- scrolls to a skill, selects it and shows its tooltip
local function Select(line)
    HideSkillTip()
    if line.node then
        ClassTrainerFrame.ScrollBox:ScrollToElementData(line.node,
            ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    end
    local button = Button(line)
    if not button then return end
    button:Click()
    tipButton = button
    button:GetScript("OnEnter")(button)   -- as if the mouse were over it
end

-- Arrow key: moves the selection. With none, or one scrolled out of sight, the
-- first press only shows where you are.
local function MoveSkill(step)
    local list = Skills()
    if #list == 0 then return end
    local i = SelectedIndex(list)
    if not i then
        i = StartIndex(list)
    elseif Visible(list[i]) then
        i = math.max(1, math.min(i + step, #list))
    end
    Select(list[i])
end

local function WhyNot(line)
    local kind = SkillType(line)
    if kind == "used" then return "You already know this." end
    if kind ~= "available" then return "You don't meet the requirements yet." end
    local _, isProfession = GetTrainerServiceCost(line.skill)
    if isProfession and select(2, GetProfessions()) then
        return TRAINER_CANNOT_EXCEED_MAX_PROFESSIONS
    end
    return "You can't afford this yet."
end

-- Enter: trains the selected skill. Training costs money, so a skill that is
-- not in sight is only shown first.
local function TrainSkill()
    local list = Skills()
    if #list == 0 then return end
    local i = SelectedIndex(list)
    if not i or not Visible(list[i]) then
        Select(list[i or StartIndex(list)])
    elseif ClassTrainerTrainButton:IsEnabled() then
        HideSkillTip()   -- the list moves up once the skill is learned
        ClassTrainerTrainButton:Click()
    else
        Warn(WhyNot(list[i]))
    end
end

-- shared with the other KeyboardNavigator files
ns.MoveSkill    = MoveSkill
ns.TrainSkill   = TrainSkill
ns.HideSkillTip = HideSkillTip
