-- The game's scrolled lists: their lines, and whether one is in view.
local ADDON, ns = ...

-- whether the middle of a button is inside the visible part of a scrolled list; in
-- screen units, as the button may have a scale of its own
local function InView(scroll, button)
    local _, y
    if button then _, y = button:GetCenter() end
    local top, bottom = scroll:GetTop(), scroll:GetBottom()
    if not (y and top and bottom) then return false end
    local scale = scroll:GetEffectiveScale()
    y = y * button:GetEffectiveScale()
    return y < top * scale and y > bottom * scale
end

-- the lines of a list from top to bottom, without what is folded away
local function Lines(list)
    local lines = {}
    if not list:HasDataProvider() then return lines end
    for _, line in list:GetDataProvider():Enumerate(nil, nil, TreeDataProviderConstants.ExcludeCollapsed) do
        lines[#lines + 1] = line
    end
    return lines
end

-- The selected line's data and its button; no button while scrolled out of view.
-- "RowIndex" is the window's own function that tells which line is selected.
local function SelectedRow(list, RowIndex)
    local lines = Lines(list)
    local index = RowIndex(list, lines)
    if not index then return nil end
    local button = list:FindFrame(lines[index])
    return lines[index], InView(list, button) and button or nil
end

-- shared with the other KeyboardNavigator files
ns.InView      = InView
ns.Lines       = Lines
ns.SelectedRow = SelectedRow
