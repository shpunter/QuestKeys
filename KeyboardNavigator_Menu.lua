-- The row of small buttons that open the game's windows (character, spells,
-- talents, quests ...): which one is selected, moving the selection, and showing
-- it with a frame and a tooltip.
-- The buttons' own mouse-over is not called here: it would leave addon data in
-- the game's code.
local ADDON, ns = ...

local selected   -- stays after the menu is left, to start there the next time
local marker = ns.NewMarker()

-- the buttons you can press now, in the order you see them
local function Buttons()
    local list = {}
    if not MicroMenu then return list end
    for _, button in ipairs({ MicroMenu:GetChildren() }) do
        if button.layoutIndex and button:IsVisible() and button:IsEnabled()
            and button:GetCenter() then
            list[#list + 1] = button
        end
    end
    table.sort(list, function(a, b) return a.layoutIndex < b.layoutIndex end)
    if #list > 1 then
        -- Edit Mode can turn the row around, or make it a column
        local firstX, firstY = list[1]:GetCenter()
        local lastX, lastY = list[#list]:GetCenter()
        if (lastX - firstX) - (lastY - firstY) < 0 then
            local turned = {}
            for i = #list, 1, -1 do turned[#turned + 1] = list[i] end
            list = turned
        end
    end
    return list
end

local function IndexOf(list, button)
    for i, other in ipairs(list) do
        if other == button then return i end
    end
    return nil
end

local function HideMenuMarker()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    marker:Hide()
end

local function ShowMenuMarker()
    marker:PutOn(selected)
    GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
    GameTooltip:SetText(selected.tooltipText or "", 1, 1, 1)
    GameTooltip:Show()
end

-- Moves the selection by step, and stays put at the ends. With move false it only
-- selects: the button of the last time, or else the first one. Returns whether
-- there is anything to select.
local function SelectInMenu(move, step)
    local list = Buttons()
    if #list == 0 then return false end
    local now = IndexOf(list, selected)
    if not now then
        selected = list[1]
    elseif move then
        selected = list[now + step] or selected
    end
    return true
end

-- the selected button, or nil when it cannot be pressed any more
local function MenuButton()
    return selected and selected:IsVisible() and selected:IsEnabled() and selected or nil
end

-- shared with the other KeyboardNavigator files
ns.SelectInMenu   = SelectInMenu
ns.MenuButton     = MenuButton
ns.ShowMenuMarker = ShowMenuMarker
ns.HideMenuMarker = HideMenuMarker
