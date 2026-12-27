-- Which of the open windows has the keys. The one you opened last does; left and
-- right past a window's edge go to the window beside it. The bags and BossNav's group
-- finder open together with other windows, so they only get the keys when nothing
-- else is open or when you go there. When a window closes, the one that had the keys
-- before is next.
-- A question, a quest and an NPC's lines come before all of these.
local ADDON, ns = ...

local windows = {}   -- name -> what AddWindow was told
local names = {}     -- in the order they were added
local order = {}     -- names of the open ones; the last has the keys

-- "window" has these functions: isOpen; frames, a list of what it consists of on
-- screen; and arrive, which shows the selection when an arrow leads there. With
-- "quiet" set it doesn't take the keys from other windows when it opens.
function ns.AddWindow(name, window)
    windows[name] = window
    names[#names + 1] = name
end

-- finds out what opened and closed since the last time
local function LookAgain()
    for _, name in ipairs(names) do
        local open, place = windows[name].isOpen(), tIndexOf(order, name)
        if open and not place then
            table.insert(order, windows[name].quiet and 1 or #order + 1, name)
        elseif place and not open then
            table.remove(order, place)
        end
    end
end

function ns.HasKeys(name)
    LookAgain()
    return order[#order] == name
end

-- Middle of a window from left to right, in screen units. A part put out of sight
-- does not count: the Bag addon keeps the reagent bag open far left of the screen,
-- and that would put the bags to the left of every other window.
local function CenterX(name)
    local low, high
    local screenRight = UIParent:GetRight() * UIParent:GetEffectiveScale()
    for _, frame in ipairs(windows[name].frames()) do
        local left, _, width = frame:GetRect()
        if left and frame:IsVisible() then
            local scale = frame:GetEffectiveScale()
            local from, to = left * scale, (left + width) * scale
            if to > 0 and from < screenRight then
                low = math.min(low or math.huge, from)
                high = math.max(high or -math.huge, to)
            end
        end
    end
    return low and (low + high) / 2 or 0
end

-- the open window beside another one, or nil
local function Beside(name, dir)
    if dir ~= "LEFT" and dir ~= "RIGHT" then return nil end
    LookAgain()
    local row, x = {}, {}
    for i, other in ipairs(order) do
        row[i] = other
        x[other] = CenterX(other)
    end
    table.sort(row, function(a, b)
        if x[a] ~= x[b] then return x[a] < x[b] end
        return a < b
    end)
    local place = tIndexOf(row, name)
    return place and row[place + (dir == "LEFT" and -1 or 1)]
end

-- Gives the keys to an open window and shows its selection. Returns whether it
-- could. "dir" is the arrow that led there, if one did.
local function GoToWindow(name, dir)
    if InCombatLockdown() then return false end
    LookAgain()
    local place = tIndexOf(order, name)
    if not place then return false end
    table.remove(order, place)
    order[#order + 1] = name
    ns.UpdateBagKeys()   -- this updates all windows
    windows[name].arrive(dir)
    ns.UpdateBagKeys()   -- something is selected now, so this also takes Enter
    return true
end

-- An arrow found nothing further that way in a window: on to the one beside it.
-- Returns whether there is one. A key that is only held stops at the edge, so that
-- you don't end up in another window by accident.
local function LeaveWindow(name, dir)
    if ns.repeating then return false end
    local to = Beside(name, dir)
    return to ~= nil and GoToWindow(to, dir)
end

-- shared with the other KeyboardNavigator files
ns.Beside      = Beside
ns.GoToWindow  = GoToWindow
ns.LeaveWindow = LeaveWindow
