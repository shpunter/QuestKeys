-- BossNav's own window (the dungeon map with its Dungeons, Quests, Loot and Profs
-- tabs): which of its buttons is selected, moving the selection, and what Enter
-- does with it.
-- Anything you can click there can be selected: tabs, column headers, the lines of
-- every list, the map button at the end of a line, the boxes under the map. An arrow
-- goes to whatever is nearest on screen that way. At the end of a list that goes on
-- out of view, it scrolls the list as the mouse wheel would, so the next line comes
-- into view and is selected. The quest page can be selected too: up and down then
-- read on through its text.
-- Nothing here knows the window's insides, only what is on screen, so BossNav
-- needs nothing for it. Without that addon nothing here does anything.
local ADDON, ns = ...

local marker = ns.NewMarker()
local active = false   -- whether an arrow key was pressed since the window opened
local selected         -- a button, or a page to read; nil to start afresh
local lastRect         -- where the selection was, to find another one near it
local tipFor, tipKey   -- what we last showed the tooltip of, and what it said then

local function Window()
    return BossNavMapFrame
end

local function WindowOpen()
    local window = Window()
    return window ~= nil and window:IsVisible()
end

---------------------------------------------------------------- what is on screen

local function Rect(frame)
    local left, bottom, width, height = frame:GetRect()
    if not left or width <= 0 or height <= 0 then return nil end
    local scale = frame:GetEffectiveScale()
    return { left = left * scale, right = (left + width) * scale,
        bottom = bottom * scale, top = (bottom + height) * scale }
end

local function Center(r)
    return (r.left + r.right) / 2, (r.bottom + r.top) / 2
end

local function Inside(x, y, r)
    return x >= r.left and x <= r.right and y >= r.bottom and y <= r.top
end

local function IsAncestor(frame, of)
    local parent = of:GetParent()
    while parent do
        if parent == frame then return true end
        parent = parent:GetParent()
    end
    return false
end

-- The nearest frame up from this one that scrolls with the mouse wheel, or nil.
local function WheelOf(frame)
    local window = Window()
    local f = frame
    while f and f ~= window do
        if f:IsMouseWheelEnabled() and f:GetScript("OnMouseWheel") then return f end
        f = f:GetParent()
    end
    return nil
end

-- A page that scrolls with the wheel (the quest page): a frame with the wheel that
-- holds a ScrollFrame with more in it than fits. It has its scroll frame, else nil.
local function PageScroll(frame)
    if frame:IsObjectType("Button") then return nil end
    if not (frame:IsMouseWheelEnabled() and frame:GetScript("OnMouseWheel")) then return nil end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsObjectType("ScrollFrame") and child:GetVerticalScrollRange() > 0.5 then
            return child
        end
    end
    return nil
end

-- Whether a button is out of view in a scrolling page, or under something drawn
-- over the map (the item card or the quest page hide the boss pins).
local function Hidden(target, r)
    local x, y = Center(r)
    local f = target:GetParent()
    while f do
        if f:IsObjectType("ScrollFrame") then
            local view = Rect(f)
            if not view or not Inside(x, y, view) then return true end
        end
        f = f:GetParent()
    end
    local canvas = BossNavCanvas
    if not (canvas and IsAncestor(canvas, target)) then return false end
    local level = target:GetFrameLevel()
    for _, over in ipairs({ canvas:GetChildren() }) do
        if over:IsVisible() and over:GetFrameLevel() > level and not IsAncestor(over, target) then
            local cover = Rect(over)
            if cover and Inside(x, y, cover) then return true end
        end
    end
    return false
end

local function IsButton(frame)
    return frame:IsObjectType("Button") and frame:IsEnabled() and frame:IsMouseEnabled()
        and frame:GetScript("OnClick") ~= nil
end

local function IsTarget(frame)
    if not frame:IsVisible() then return false end
    if not IsButton(frame) and not PageScroll(frame) then return false end
    local r = Rect(frame)
    return r ~= nil and not Hidden(frame, r)
end

local function Collect(frame, list)
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsVisible() then
            if IsTarget(child) then list[#list + 1] = child end
            Collect(child, list)
        end
    end
end

local function Targets()
    local list = {}
    Collect(Window(), list)
    return list
end

-- Lines of the same list: same parent, same size, one under the other.
local function SameList(a, b)
    if a:GetParent() ~= b:GetParent() or not IsButton(a) or not IsButton(b) then return false end
    local ra, rb = Rect(a), Rect(b)
    return ra and rb and math.abs((ra.right - ra.left) - (rb.right - rb.left)) < 1
        and math.abs((ra.top - ra.bottom) - (rb.top - rb.bottom)) < 1
        and math.abs(ra.left - rb.left) < 1
end

-- also the map buttons at the end of the lines of one list
local function InOneList(a, b)
    if SameList(a, b) then return true end
    local pa, pb = a:GetParent(), b:GetParent()
    return pa ~= pb and pa ~= nil and pb ~= nil and SameList(pa, pb)
end

-- what a line says: all its texts, to tell where a list scrolled to
local function Says(button)
    local parts = {}
    for _, region in ipairs({ button:GetRegions() }) do
        if region:IsObjectType("FontString") and region:IsShown() then
            parts[#parts + 1] = region:GetText() or ""
        end
    end
    return table.concat(parts, "\1")
end

-- the lines of the list a line is in, from the top down
local function ListOf(line, targets)
    local list = {}
    for _, target in ipairs(targets) do
        if target == line or SameList(line, target) then list[#list + 1] = target end
    end
    table.sort(list, function(a, b) return a:GetTop() > b:GetTop() end)
    return list
end

---------------------------------------------------------------- nearest that way

local function Gap(low1, high1, low2, high2)
    return math.max(0, low2 - high1, low1 - high2)
end

-- Nearest target in a direction, or nil. What lines up with the selection comes
-- first, so that left and right stay on the same line across the columns; only
-- when nothing does is the nearest of the rest taken.
local function Nearest(from, targets, dir)
    local a = Rect(from)
    if not a then return nil end
    local ax, ay = Center(a)
    local sideways = dir == "LEFT" or dir == "RIGHT"
    local best, bestScore, bestInLine
    for _, target in ipairs(targets) do
        -- a page is never the next step from something on it
        local b = target ~= from and not (PageScroll(target) and IsAncestor(target, from)) and Rect(target)
        if b then
            local bx, by = Center(b)
            local ahead, aside, askew
            if dir == "RIGHT" and bx > ax + 1 then
                ahead = math.max(0, b.left - a.right)
            elseif dir == "LEFT" and bx < ax - 1 then
                ahead = math.max(0, a.left - b.right)
            elseif dir == "UP" and by > ay + 1 then
                ahead = math.max(0, b.bottom - a.top)
            elseif dir == "DOWN" and by < ay - 1 then
                ahead = math.max(0, a.bottom - b.top)
            end
            if ahead then
                if sideways then
                    aside = Gap(a.bottom, a.top, b.bottom, b.top)
                    askew = math.abs(ay - by)
                else
                    aside = Gap(a.left, a.right, b.left, b.right)
                    -- from a wide line to narrow tabs: the one at its left end
                    askew = math.min(math.abs(ax - bx), math.abs(a.left - b.left))
                end
                local inLine = aside == 0
                local score = ahead + 3 * aside + 0.1 * askew
                if not best or (inLine and not bestInLine)
                    or (inLine == bestInLine and score < bestScore) then
                    best, bestScore, bestInLine = target, score, inLine
                end
            end
        end
    end
    return best
end

---------------------------------------------------------------- showing it

local function Run(frame, script)
    if ExecuteFrameScript then
        pcall(ExecuteFrameScript, frame, script, false)
    else
        local handler = frame:GetScript(script)
        if handler then handler(frame, false) end
    end
end

-- tooltip and mouse-over look, as if the mouse were over it
local function HideTip()
    if tipFor and tipFor:IsVisible() then Run(tipFor, "OnLeave") end
    tipFor, tipKey = nil, nil
end

local function ShowTip(target)
    HideTip()
    if not IsButton(target) then return end
    tipFor, tipKey = target, Says(target)
    Run(target, "OnEnter")
end

local function HideWindowMarker()
    HideTip()
    marker:Hide()
end

-- With a box, the frame also takes in the label beside it.
local function PutMarker(target)
    local right = 0
    local label = target:IsObjectType("CheckButton") and (target.label or target.text or target.Text)
    if label and label.IsShown and label:IsShown() and label:GetLeft() and target:GetRight() then
        local labelRight = label:GetLeft() + math.min(label:GetWidth(), label:GetStringWidth() or 0)
        right = math.max(0, labelRight - target:GetRight() + 2)
    end
    marker:PutOn(target, 0, right)
end

local function Select(target)
    selected = target
    lastRect = Rect(target)
    PutMarker(target)
    ShowTip(target)
end

-- Where to start: the line BossNav itself shows as picked, the one farthest left;
-- else the first line of the first list.
local function Start(targets)
    local best, bestLeft
    for _, target in ipairs(targets) do
        if target.activeBg and target.activeBg:IsShown() then
            local left = target:GetLeft()
            if not bestLeft or left < bestLeft then best, bestLeft = target, left end
        end
    end
    if best then return best end
    for _, target in ipairs(targets) do
        if #ListOf(target, targets) > 2 then return ListOf(target, targets)[1] end
    end
    return targets[1]
end

-- Makes sure that something is selected which is still there: else the nearest
-- thing to where it was. Returns the targets, when it had to look.
local function Check()
    if selected and IsTarget(selected) then return nil end
    local targets = Targets()
    local to
    if lastRect then
        local x, y = Center(lastRect)
        local bestGap
        for _, target in ipairs(targets) do
            local tx, ty = Center(Rect(target))
            local gap = (tx - x) ^ 2 + (ty - y) ^ 2
            if not bestGap or gap < bestGap then to, bestGap = target, gap end
        end
    end
    to = to or Start(targets)
    if to then Select(to) else selected = nil end
    return targets
end

-- Puts the frame on whatever is selected. Lists redraw all the time and the same
-- line may show something else, so this runs often but only touches what changed.
local function RefreshWindow()
    if not active or not WindowOpen() then
        HideWindowMarker()
        return
    end
    if Check() then return end   -- selected anew
    if not selected then
        HideWindowMarker()
        return
    end
    if not marker:IsVisible() or marker:GetParent() ~= selected then PutMarker(selected) end
    lastRect = Rect(selected) or lastRect
    if IsButton(selected) and (tipFor ~= selected or tipKey ~= Says(selected)) then
        ShowTip(selected)   -- the line shows something else now
    end
end

local function ForgetWindow()
    active, selected, lastRect = false, nil, nil
    HideWindowMarker()
end

---------------------------------------------------------------- scrolling

local function Wheel(frame, dir)
    local handler = frame:GetScript("OnMouseWheel")
    if handler then handler(frame, dir == "UP" and 1 or -1) end
end

-- the selected page reads on; false at its end
local function ReadOn(page, dir)
    local scroll = PageScroll(page)
    local before = scroll:GetVerticalScroll()
    Wheel(page, dir)
    return math.abs(scroll:GetVerticalScroll() - before) > 0.5
end

-- How many lines a list moved, from what its lines said before and say now;
-- 0 when it didn't, nil when that can't be told.
local function Shift(old, new, dir)
    local same = #old == #new
    for i = 1, #old do
        if old[i] ~= new[i] then same = false end
    end
    if same then return 0 end
    for k = 1, #old - 1 do
        local fits, compared = true, 0
        for i = 1, #old - k do
            local before, now
            if dir == "DOWN" then before, now = old[i + k], new[i] else before, now = old[i], new[i + k] end
            if now ~= nil then
                compared = compared + 1
                if before ~= now then fits = false break end
            end
        end
        if fits and compared > 0 then return k end
    end
    return nil
end

-- The selection is at the end of what is in view of a scrolling list or page:
-- scrolls it one turn of the wheel and selects what came into view next.
-- Returns whether it scrolled.
local function ScrollOn(dir, targets)
    local wheel = WheelOf(selected)
    if not wheel then return false end
    local scroll = PageScroll(wheel)
    if scroll then   -- the buttons on a page move with it
        local before = scroll:GetVerticalScroll()
        Wheel(wheel, dir)
        if math.abs(scroll:GetVerticalScroll() - before) <= 0.5 then return false end
        local to = Nearest(selected, Targets(), dir)
        if to and WheelOf(to) == wheel then Select(to) else RefreshWindow() end
        return true
    end
    -- The lines of a list stay where they are and show other things. On the map
    -- button at the end of a line, its line scrolls, and the button stays selected.
    local line, onButton = selected, false
    if selected:GetParent() and IsButton(selected:GetParent()) then
        line, onButton = selected:GetParent(), true
    end
    local lines = ListOf(line, targets)
    if #lines < 2 then return false end
    local place = tIndexOf(lines, line)
    local old = {}
    for i, line in ipairs(lines) do old[i] = Says(line) end
    Wheel(wheel, dir)
    local now = ListOf(line, Targets())
    local new = {}
    for i, line in ipairs(now) do new[i] = Says(line) end
    local k = Shift(old, new, dir)
    if k == 0 or #now == 0 then return false end
    if not k then   -- jumped too far to tell: the end it went to
        place = dir == "DOWN" and #now or 1
    elseif dir == "DOWN" then
        place = place - k + 1
    else
        place = place + k - 1
    end
    local to = now[math.max(1, math.min(place, #now))]
    if onButton then
        for _, child in ipairs({ to:GetChildren() }) do
            if IsTarget(child) then
                to = child
                break
            end
        end
    end
    Select(to)
    return true
end

---------------------------------------------------------------- moving

-- Arrow key: the first press only shows where you are, the next ones move.
-- Returns false when there is nothing further that way in this window.
local function MoveInWindow(dir)
    if not WindowOpen() then return true end
    if not active then
        active = true
        RefreshWindow()
        return true
    end
    local targets = Check() or Targets()
    if not selected then return false end
    local vertical = dir == "UP" or dir == "DOWN"
    if vertical and PageScroll(selected) and ReadOn(selected, dir) then return true end
    local to = Nearest(selected, targets, dir)
    if vertical and not (to and InOneList(selected, to)) and ScrollOn(dir, targets) then
        return true
    end
    if not to then return false end
    Select(to)
    return true
end

-- An arrow led here from the window beside it: the selection, or where to start.
local function ArriveInWindow()
    active = true
    RefreshWindow()
end

---------------------------------------------------------------- pressing

-- Enter. Returns the button the game's secure code has to click, or nil.
local function PressInWindow()
    if not active or not WindowOpen() then return nil end
    Check()
    if not selected or not IsButton(selected) then return nil end
    return selected
end

-- after a click the window is often drawn anew
local function Pressed()
    RefreshWindow()
    if selected and IsButton(selected) then ShowTip(selected) end
end

-- shared with the other KeyboardNavigator files
ns.BossNavOpen          = WindowOpen
ns.BossNavActive        = function() return active end
ns.ForgetBossNav        = ForgetWindow
ns.RefreshBossNav       = RefreshWindow
ns.HideBossNavMarker    = HideWindowMarker
ns.MoveInBossNav        = MoveInWindow
ns.ArriveInBossNav      = ArriveInWindow
ns.PressInBossNav       = PressInWindow
ns.BossNavPressed       = Pressed
