-- The pins of your quests on the world map: which one is selected, moving the
-- selection in a direction, and showing it with a ring and a tooltip.
-- The game's own mouse-over is not called here: it would leave addon data in the
-- map's code, and the game then blocks the map from drawing its pins in combat.
local ADDON, ns = ...

-- The selection is a quest and a place, not a pin: the game hands its pins out
-- anew whenever the quest log changes. One quest can have two pins.
local selQuest, selX, selY

-- the ring around the selected pin; the tooltip belongs to it as well
local ring = CreateFrame("Frame")
ring:Hide()
ring:SetSize(28, 28)   -- the pins are 20 wide, the border starts at their edge
local circle = ring:CreateTexture(nil, "OVERLAY")
circle:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\SelectedPin")   -- gold
circle:SetAllPoints()

-- every quest pin of this map, also those zoomed out of sight
local function Pins()
    local list = {}
    for pin in WorldMapFrame:EnumeratePinsByTemplate("QuestPinTemplate") do
        if pin:IsVisible() and pin:GetCenter() then list[#list + 1] = pin end
    end
    return list
end

local function HasMapPins()
    return #Pins() > 0
end

local PinsInSight   -- below

local function HasPinsInSight()
    return #PinsInSight() > 0
end

-- middle of a pin in screen units
local function Center(pin)
    local x, y = pin:GetCenter()
    local scale = pin:GetEffectiveScale()
    return x * scale, y * scale
end

local function InSight(pin)
    local view = WorldMapFrame.ScrollContainer
    local left, bottom, width, height = view:GetRect()
    if not left then return false end
    local scale = view:GetEffectiveScale()
    local x, y = Center(pin)
    x, y = x / scale, y / scale
    return x > left and x < left + width and y > bottom and y < bottom + height
end

function PinsInSight()
    local list = {}
    for _, pin in ipairs(Pins()) do
        if InSight(pin) then list[#list + 1] = pin end
    end
    return list
end

-- the selected quest's pin, the one nearest to where it was
local function SelectedPin(list)
    if not selQuest then return nil end
    local best, bestGap
    for _, pin in ipairs(list) do
        if pin:GetQuestID() == selQuest then
            local x, y = pin:GetPosition()
            local gap = (x - selX) ^ 2 + (y - selY) ^ 2
            if not best or gap < bestGap then best, bestGap = pin, gap end
        end
    end
    return best
end

-- where to start: the quest you are tracking, or else the topmost pin
local function FirstPin(list)
    local tracked = C_SuperTrack.GetSuperTrackedQuestID()
    local top, topY
    for _, pin in ipairs(list) do
        if pin:GetQuestID() == tracked then return pin end
        local _, y = Center(pin)
        if not top or y > topY then top, topY = pin, y end
    end
    return top
end

-- Nearest pin in the quarter of the map that lies in a direction; stays put
-- when there is none. This way the arrows can reach every pin.
local function NextPin(list, from, dir)
    local fx, fy = Center(from)
    local best, bestGap = from, nil
    for _, pin in ipairs(list) do
        local x, y = Center(pin)
        local dx, dy = x - fx, y - fy
        local ahead, aside
        if dir == "LEFT" then ahead, aside = -dx, math.abs(dy)
        elseif dir == "RIGHT" then ahead, aside = dx, math.abs(dy)
        elseif dir == "UP" then ahead, aside = dy, math.abs(dx)
        else ahead, aside = -dy, math.abs(dx) end
        if ahead > 0 and ahead >= aside then
            local gap = dx * dx + dy * dy
            if not bestGap or gap < bestGap then best, bestGap = pin, gap end
        end
    end
    return best
end

-- the quest's name and what is left to do
local function ShowTip(questID)
    local title = C_QuestLog.GetTitleForQuestID(questID)
    if not title then return end
    GameTooltip:SetOwner(ring, "ANCHOR_RIGHT")
    GameTooltip:SetText(SetQuestTitleLevelAndDifficultyColor(questID, title))
    if C_QuestLog.IsComplete(questID) then
        GameTooltip:AddLine(QUEST_DASH .. QUEST_WATCH_QUEST_READY, 1, 1, 1, true)
    else
        for _, goal in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
            if goal.text and goal.text ~= "" and not goal.finished then
                GameTooltip:AddLine(QUEST_DASH .. goal.text, 1, 1, 1, true)
            end
        end
    end
    GameTooltip:Show()
end

local function HideMapMarker()
    if GameTooltip:IsOwned(ring) then GameTooltip:Hide() end
    ring:Hide()
end

-- puts the ring and the tooltip on the selected quest, wherever its pin is now
local function RefreshMapMarker()
    local pin = SelectedPin(PinsInSight())
    if not pin then
        HideMapMarker()
        return
    end
    ring:SetParent(pin)
    ring:SetFrameLevel(9500)   -- above all pins, they often overlap
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", pin)
    ring:Show()
    -- a tooltip the mouse opened is left alone
    if GameTooltip:IsOwned(ring) or not GameTooltip:IsShown() then ShowTip(selQuest) end
end

local function Select(pin)
    selQuest = pin:GetQuestID()
    selX, selY = pin:GetPosition()
    RefreshMapMarker()
    ShowTip(selQuest)
end

-- Arrow key: the first press selects, the next ones move. With the selected pin
-- zoomed out of sight it starts again. False when there is nothing further that
-- way.
local function MoveOnMap(dir)
    local list = PinsInSight()
    if #list == 0 then return false end
    local now = SelectedPin(list)
    local pin = now and NextPin(list, now, dir) or FirstPin(list)
    Select(pin)
    return pin ~= now
end

-- shows the selected pin with its tooltip; the first one when none is in sight
local function ShowOnMap()
    local list = PinsInSight()
    local pin = SelectedPin(list) or FirstPin(list)
    if pin then Select(pin) end
end

-- Enter: a left click on the pin, which tracks the quest or stops tracking it.
-- A pin that is not in sight is never clicked.
local function PressOnMap()
    local list = PinsInSight()
    local pin = SelectedPin(list)
    if pin then
        pin:OnClick("LeftButton")
    elseif #list > 0 then
        Select(FirstPin(list))
    end
end

local function MapSelected()
    return selQuest ~= nil
end

local function ForgetMap()
    selQuest, selX, selY = nil, nil, nil
    HideMapMarker()
end

-- shared with the other KeyboardNavigator files
ns.HasMapPins       = HasMapPins
ns.HasPinsInSight   = HasPinsInSight
ns.MoveOnMap        = MoveOnMap
ns.ShowOnMap        = ShowOnMap
ns.PressOnMap       = PressOnMap
ns.MapSelected      = MapSelected
ns.RefreshMapMarker = RefreshMapMarker
ns.HideMapMarker    = HideMapMarker
ns.ForgetMap        = ForgetMap
ns.NextPin          = NextPin
