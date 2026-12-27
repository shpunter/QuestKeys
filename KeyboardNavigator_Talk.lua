-- The lines you can pick when talking to an NPC: which one is selected, moving
-- the selection up or down, and picking it, exactly like a mouse click.
-- The game has two windows for this that look alike: the gossip window, and a
-- list on the quest window for NPCs that have nothing but quests.
local ADDON, ns = ...
-- from the file loaded before this one
local ScrollTo = ns.ScrollTo

local LINE_TYPES = {
    [GOSSIP_BUTTON_TYPE_OPTION]          = "option",
    [GOSSIP_BUTTON_TYPE_ACTIVE_QUEST]    = "active",
    [GOSSIP_BUTTON_TYPE_AVAILABLE_QUEST] = "available",
}

-- Each window lists its lines from top to bottom. A line's key stays the same
-- when the game redraws the window; its button may not.

-- The gossip window only has buttons for the lines scrolled into view.
local gossip = { frame = GossipFrame, scroll = GossipFrame.GreetingPanel.ScrollBox }

function gossip.Lines()
    local list = {}
    if not gossip.scroll:HasDataProvider() then return list end
    for _, data in gossip.scroll:EnumerateDataProviderEntireRange() do
        local kind = LINE_TYPES[data.buttonType]
        if kind then
            local id = data.info.questID or data.info.gossipOptionID or data.info.orderIndex
            list[#list + 1] = { key = kind .. id, data = data }
        end
    end
    return list
end

function gossip.Button(line)
    return gossip.scroll:FindFrame(line.data)
end

function gossip.Reveal(line)
    gossip.scroll:ScrollToElementData(line.data, ScrollBoxConstants.AlignNearest, 0,
        ScrollBoxConstants.NoScrollInterpolation)
end

local greeting = { frame = QuestFrameGreetingPanel, scroll = QuestGreetingScrollFrame }

function greeting.Lines()
    local list = {}
    for button in QuestFrameGreetingPanel.titleButtonPool:EnumerateActive() do
        local id, active = button:GetID(), button.isActive == 1
        local quest
        if active then quest = GetActiveQuestID(id)
        else quest = select(5, GetAvailableQuestInfo(id)) end
        list[#list + 1] = {
            key = (active and "active" or "available") .. (quest or id),
            button = button, id = id, active = active,
        }
    end
    -- the game shows the quests you already have first
    table.sort(list, function(a, b)
        if a.active ~= b.active then return a.active end
        return a.id < b.id
    end)
    return list
end

function greeting.Button(line)
    return line.button
end

function greeting.Reveal(line)
    ScrollTo(greeting.scroll, line.button)
end

local function OpenWindow()
    if gossip.frame:IsVisible() then return gossip end
    if greeting.frame:IsVisible() then return greeting end
    return nil
end

local selected   -- key of the selected line, or nil

-- The selected line gets the game's own mouse-over look. The game reuses these
-- buttons for other lines, so the look must always be taken off again.
local lit

local function UnlightLine()
    if lit then lit:UnlockHighlight() end
    lit = nil
end

-- the open window, its lines and the place of the selected one; the first line
-- when none is selected or the selected one is gone; nil without any lines
local function Selection()
    local window = OpenWindow()
    local lines = window and window.Lines() or {}
    if #lines == 0 then return nil end
    for i, line in ipairs(lines) do
        if line.key == selected then return window, lines, i end
    end
    selected = lines[1].key
    return window, lines, 1
end

-- lights up the selected line; false when there is nothing to pick
local function LightLine()
    UnlightLine()
    local window, lines, i = Selection()
    if not window then return false end
    lit = window.Button(lines[i])
    if lit then lit:LockHighlight() end
    return true
end

-- whether the middle of a button is inside the visible part of a scrolled list
local function InView(scroll, button)
    local _, y
    if button then _, y = button:GetCenter() end
    local top, bottom = scroll:GetTop(), scroll:GetBottom()
    return y and top and bottom and y < top and y > bottom
end

-- A long text can push the selected line out of sight. Then a key press first
-- brings it into view, so nothing is ever picked unseen.
local function MoveLine(step)
    local window, lines, i = Selection()
    if not window then return end
    if InView(window.scroll, window.Button(lines[i])) then
        i = math.max(1, math.min(i + step, #lines))
        selected = lines[i].key
    end
    window.Reveal(lines[i])
    LightLine()
end

local function PickLine()
    local window, lines, i = Selection()
    if not window then return end
    if InView(window.scroll, window.Button(lines[i])) then
        window.Button(lines[i]):Click()
    else
        window.Reveal(lines[i])
        LightLine()
    end
end

local function ForgetLine()
    selected = nil
    UnlightLine()
end

-- shared with the other KeyboardNavigator files
ns.InView      = InView
ns.LightLine   = LightLine
ns.UnlightLine = UnlightLine
ns.MoveLine    = MoveLine
ns.PickLine    = PickLine
ns.ForgetLine  = ForgetLine
