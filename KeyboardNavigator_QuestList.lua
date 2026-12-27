-- The quest log beside the world map: its headers and quests from top to bottom,
-- and, while a quest's details are shown, the buttons Back, Abandon, Share and
-- Track. Which one is selected, moving the selection and showing it with a frame.
-- Pressing is a click by the game's own secure button (KeyboardNavigator_MapKeys.lua): from
-- addon code the details would leave addon data in the map's code, and the game
-- then blocks the map from drawing its pins in combat.
local ADDON, ns = ...

local inList = false   -- whether the keys are in the list rather than on the map
local selKey           -- the selected line: "q" .. quest ID or "h" .. header name
local selControl       -- with the details shown: the selected button, or nil

local marker = ns.NewMarker()

local SCROLL_STEP = 40   -- how far Up and Down scroll the details

local function LogShown()
    return QuestMapFrame ~= nil and QuestMapFrame:IsVisible()
end

local function DetailsShown()
    return LogShown() and QuestMapFrame.DetailsFrame:IsVisible()
end

local function Key(button)
    if button.questID then return "q" .. button.questID end
    return "h" .. (button:GetText() or button.questLogIndex or "")
end

-- headers and quests as shown, from top to bottom; also those scrolled away
local function Lines()
    local list = {}
    if not LogShown() or not QuestScrollFrame:IsVisible() then return list end
    local pools = { QuestScrollFrame.titleFramePool, QuestScrollFrame.headerFramePool,
        QuestScrollFrame.campaignHeaderFramePool, QuestScrollFrame.campaignHeaderMinimalFramePool,
        QuestScrollFrame.covenantCallingsHeaderFramePool }
    for _, pool in pairs(pools) do
        for button in pool:EnumerateActive() do
            if button:IsShown() and button:GetTop() then list[#list + 1] = button end
        end
    end
    table.sort(list, function(a, b) return a:GetTop() > b:GetTop() end)
    return list
end

-- Back at the top, then the buttons at the bottom from left to right
local function Controls()
    local list = {}
    if not DetailsShown() then return list end
    local details = QuestMapFrame.DetailsFrame
    for _, button in ipairs({ details.BackFrame.BackButton, details.AbandonButton,
            details.ShareButton, details.TrackButton }) do
        if button:IsVisible() and button:IsEnabled() then list[#list + 1] = button end
    end
    return list
end

local function HasQuestList()
    return #Lines() > 0 or #Controls() > 0
end

local function LineIndex(list)
    for i, button in ipairs(list) do
        if Key(button) == selKey then return i end
    end
    return nil
end

-- where to start: the quest you are tracking, or else the top line
local function StartIndex(list)
    local tracked = C_SuperTrack.GetSuperTrackedQuestID()
    for i, button in ipairs(list) do
        if tracked and button.questID == tracked then return i end
    end
    return 1
end

-- scrolls the list just far enough to show the whole line
local function ScrollTo(button, first)
    local view = QuestScrollFrame
    local top, bottom = button:GetTop(), button:GetBottom()
    local viewTop, viewBottom = view:GetTop(), view:GetBottom()
    if not (top and viewTop) then return end
    local offset = view:GetVerticalScroll()
    if first then
        offset = 0   -- also shows what is above the first line
    elseif top > viewTop then
        offset = offset - (top - viewTop)
    elseif bottom < viewBottom then
        offset = offset + math.min(viewBottom - bottom, viewTop - top)   -- its top stays in sight
    end
    offset = math.max(0, math.min(offset, view:GetVerticalScrollRange()))
    if offset ~= view:GetVerticalScroll() then view:SetVerticalScroll(offset) end
end

local function HideListMarker()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    marker:Hide()
end

local function ShowHint(button)
    if GameTooltip:IsShown() and not GameTooltip:IsOwned(marker) then return end   -- the mouse's
    GameTooltip:SetOwner(marker, "ANCHOR_LEFT")
    if button.questID then
        GameTooltip:SetText("Enter: details   Shift+Enter: track", 1, 1, 1)
    elseif button.questLogIndex and not DetailsShown() then
        GameTooltip:SetText("Enter: fold or unfold", 1, 1, 1)
    else
        GameTooltip:Hide()
        return
    end
    GameTooltip:Show()
end

-- the selected line or button, as it is now; nil when there is none
local function SelectedButton()
    if not inList then return nil end
    if DetailsShown() then
        return selControl and tContains(Controls(), selControl) and selControl or nil
    end
    local list = Lines()
    local i = LineIndex(list)
    return i and list[i]
end

-- puts the frame on the selection, wherever its button is now
local function RefreshList()
    local button = SelectedButton()
    if not button then
        HideListMarker()
        return
    end
    marker:PutOn(button)
    if not DetailsShown() then
        marker:SetParent(QuestScrollFrame)   -- the list cuts off what is scrolled away
        marker:SetFrameLevel(button:GetFrameLevel() + 10)
    end
    if not GameTooltip:IsShown() or GameTooltip:IsOwned(marker) then ShowHint(button) end
end

local function SelectLine(list, i)
    selKey = Key(list[i])
    ScrollTo(list[i], i == 1)
    RefreshList()
end

local function SelectControl(button)
    selControl = button
    RefreshList()
end

-- Shows the selection; when there is none yet, the start: the details start on
-- Back, the list on the quest you are tracking.
local function ShowList()
    inList = true
    if DetailsShown() then
        local controls = Controls()
        if not tContains(controls, selControl) then selControl = controls[1] end
        RefreshList()
        return
    end
    local list = Lines()
    if #list == 0 then return end
    SelectLine(list, LineIndex(list) or StartIndex(list))
end

-- An arrow in the list. False when there is nothing further that way.
local function MoveInList(dir)
    inList = true
    if DetailsShown() then
        if dir == "UP" or dir == "DOWN" then
            local view = QuestMapFrame.DetailsFrame.ScrollFrame
            local offset = view:GetVerticalScroll() + (dir == "UP" and -SCROLL_STEP or SCROLL_STEP)
            view:SetVerticalScroll(math.max(0, math.min(offset, view:GetVerticalScrollRange())))
            RefreshList()
            return true
        end
        local controls = Controls()
        local i = tIndexOf(controls, selControl)
        if not i then
            SelectControl(controls[1])
            return controls[1] ~= nil
        end
        local to = i + (dir == "LEFT" and -1 or 1)
        if not controls[to] then return false end
        SelectControl(controls[to])
        return true
    end
    local list = Lines()
    if #list == 0 then return false end
    local i = LineIndex(list)
    if not i then
        SelectLine(list, StartIndex(list))
        return true
    end
    if dir == "LEFT" or dir == "RIGHT" then return false end
    local to = i + (dir == "UP" and -1 or 1)
    if not list[to] then
        ScrollTo(list[i], i == 1)   -- at the end it still shows the whole line
        return false
    end
    SelectLine(list, to)
    return true
end

-- what Enter clicks: the selected line or button, once it is in sight; nil
-- otherwise, and then the selection is shown instead
local function ListTarget()
    local button = SelectedButton()
    if not button then
        ShowList()
        return nil
    end
    return button
end

-- the selection is gone when the details open or close
local function DetailsChanged()
    selControl = nil
    if not inList then return end
    if DetailsShown() then
        selControl = QuestMapFrame.DetailsFrame.BackFrame.BackButton
    end
    RefreshList()
end

local function InList()
    return inList
end

local function ListSelected()
    return SelectedButton() ~= nil
end

local function LeaveList()
    inList = false
    HideListMarker()
end

local function ForgetList()
    inList, selKey, selControl = false, nil, nil
    HideListMarker()
end

-- shared with the other KeyboardNavigator files
ns.HasQuestList    = HasQuestList
ns.ShowList        = ShowList
ns.MoveInList      = MoveInList
ns.ListTarget      = ListTarget
ns.RefreshList     = RefreshList
ns.HideListMarker  = HideListMarker
ns.DetailsChanged  = DetailsChanged
ns.InList          = InList
ns.ListSelected    = ListSelected
ns.LeaveList       = LeaveList
ns.ForgetList      = ForgetList
