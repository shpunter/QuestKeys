-- The reward choices on the game's own "Complete Quest" window: which one is
-- chosen, choosing the next one in a direction, and completing the quest.
-- Everything goes through the game's own buttons, exactly like a mouse click.
local ADDON, ns = ...

local COLUMNS = 2   -- the game lays the choices out two to a row

local tipButton     -- reward button our tooltip is showing for

-- the reward buttons you can choose between, in the game's order
local function Choices()
    local list = {}
    local frame = QuestInfoFrame and QuestInfoFrame.rewardsFrame
    for _, button in ipairs(frame and frame.RewardButtons or {}) do
        if button.type == "choice" and button:IsVisible() then
            list[#list + 1] = button
        end
    end
    return list
end

-- place of the chosen reward in the list, or nil when none is chosen yet
local function ChosenIndex(list)
    for i, button in ipairs(list) do
        if button:GetID() == QuestInfoFrame.itemChoice then return i end
    end
    return nil
end

-- where an arrow leads from choice i of n; stays put at the edges
local function NextIndex(i, n, dir)
    local col = (i - 1) % COLUMNS
    if dir == "LEFT" then return col > 0 and i - 1 or i end
    if dir == "RIGHT" then return (col < COLUMNS - 1 and i < n) and i + 1 or i end
    if dir == "UP" then return i > COLUMNS and i - COLUMNS or i end
    -- down: a short last row still catches you (2 -> 3 when there are three)
    local row, lastRow = math.ceil(i / COLUMNS), math.ceil(n / COLUMNS)
    return row < lastRow and math.min(i + COLUMNS, n) or i
end

-- long quest texts push the buttons below the visible part
local function ScrollTo(scroll, button)
    local top, bottom = button:GetTop(), button:GetBottom()
    local viewTop, viewBottom = scroll:GetTop(), scroll:GetBottom()
    if not (top and bottom and viewTop and viewBottom) then return end
    local move = 0
    if bottom < viewBottom then move = viewBottom - bottom + 10
    elseif top > viewTop then move = viewTop - top - 10 end
    if move == 0 then return end
    local to = scroll:GetVerticalScroll() + move
    scroll:SetVerticalScroll(math.max(0, math.min(to, scroll:GetVerticalScrollRange())))
end

-- the item's tooltip, as if the mouse were over it
local function ShowTip(button)
    tipButton = button
    button:OnEnter()
end

local function HideTip()
    if tipButton and GameTooltip:IsOwned(tipButton) then tipButton:OnLeave() end
    tipButton = nil
end

-- Arrow key: the first press chooses the first reward, the next ones move.
local function MoveChoice(dir)
    local list = Choices()
    if #list == 0 then return end
    local now = ChosenIndex(list)
    local button = list[now and NextIndex(now, #list, dir) or 1]
    button:Click()
    ScrollTo(QuestRewardScrollFrame, button)
    ShowTip(button)
end

-- Enter: with no reward chosen the game itself says to choose one first.
local function CompleteQuest()
    QuestFrameCompleteQuestButton:Click()
end

-- shared with the other KeyboardNavigator files
ns.MoveChoice = MoveChoice
ns.CompleteQuest = CompleteQuest
ns.HideTip = HideTip
ns.ScrollTo = ScrollTo
