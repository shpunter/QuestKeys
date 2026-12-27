-- The talents window: the three trees, the Primary and Secondary tabs with the
-- Activate button above them, and Apply Changes and undo below them. Which of
-- these is selected, moving the selection, and what Enter does with it.
-- The game loads this window when you first open it, so nothing here may touch
-- PlayerSpellsFrame before that. The talents' own mouse-over is not called here:
-- it would leave addon data in the game's code, also in the action bars'.
local ADDON, ns = ...
-- from the files loaded before this one
local NextButton = ns.NextButton
local Warn       = ns.Warn

local marker = ns.NewMarker()
local active = false   -- whether an arrow key was pressed since the window opened
local selNode          -- selected talent; the game hands its buttons out anew
local selControl       -- selected button above or below the trees, or nil for a talent
local marked           -- what the frame is on
local tipState         -- what our tooltip was last shown for

local function Window()
    return PlayerSpellsFrame.TalentsFrame
end

-- the spell book is another page of the same window
local function TalentsOpen()
    return PlayerSpellsFrame ~= nil and Window():IsVisible()
end

---------------------------------------------------------------- what is there

-- the talents on screen, from top to bottom and from left to right
local function Talents()
    local list = {}
    for button in Window():EnumerateAllTalentButtons() do
        local node = button:GetNodeInfo()
        if node and node.isVisible and button:IsVisible() and button:GetCenter() then
            list[#list + 1] = button
        end
    end
    table.sort(list, function(a, b)
        local one, other = a:GetNodeInfo(), b:GetNodeInfo()
        if one.posY ~= other.posY then return one.posY < other.posY end
        return one.posX < other.posX
    end)
    return list
end

-- the header of the tree a talent is in
local function Tree(button)
    for _, header in ipairs(Window().treeHeaders or {}) do
        if tContains(button:GetNodeInfo().groupIDs, header.displayInfo.groupID) then return header end
    end
    return nil
end

-- The tabs, unless there is only one to use, and the button that activates the
-- talents you are looking at.
local function Above()
    local list = {}
    local window = Window()
    for _, tab in ipairs(window.TabSystem.tabs) do
        if tab:IsVisible() and not tab:IsForceDisabled() then list[#list + 1] = tab end
    end
    if #list < 2 then list = {} end
    local activate = window.ActiveSpec.ActivateButton
    if activate:IsVisible() then list[#list + 1] = activate end
    return list
end

-- only while there are changes to apply or undo
local function Below()
    local list = {}
    local window = Window()
    for _, button in ipairs({ window.ApplyButton, window.UndoButton }) do
        if button:IsVisible() and button:IsEnabled() then list[#list + 1] = button end
    end
    return list
end

-- nil when the selection is in the trees, also because the button is gone
local function SelectedControl()
    if not selControl then return nil end
    if tContains(Above(), selControl) or tContains(Below(), selControl) then return selControl end
    selControl = nil
    return nil
end

-- the selected talent; the first one when none is selected
local function SelectedTalent()
    local button = selNode and Window():GetTalentButtonByNodeID(selNode)
    if button and button:IsVisible() and button:GetNodeInfo() then return button end
    return Talents()[1]
end

---------------------------------------------------------------- showing it

local function CanAdd(button)
    return button.CanPurchaseRank and button:CanPurchaseRank() and true or false
end

local function CanTakeBack(button)
    return button:CanRefundRank() and true or false
end

-- what the talent still needs, in the game's words
local function Needs(button)
    local node, config = button:GetNodeInfo(), Window():GetConfigID()
    local tree = Tree(button)
    local needs, enough, lines, gate = {}, {}, {}, nil
    for _, id in ipairs(node.conditionIDs) do
        local need = C_Traits.GetConditionInfo(config, id, false, tree and tree.displayInfo.displayName)
        if need and need.isMet then
            if need.isSufficient then enough[need.type] = true end
        elseif need and need.tooltipText then
            if not need.isGate then
                needs[#needs + 1] = need
            elseif not gate or need.spentAmountRequired > gate.spentAmountRequired then
                gate = need   -- of the points to spend first only the highest counts
            end
        end
    end
    needs[#needs + 1] = gate
    for _, need in ipairs(needs) do
        if not enough[need.type] then lines[#lines + 1] = need.tooltipText end
    end
    if not node.meetsEdgeRequirements then
        lines[#lines + 1] = RED_FONT_COLOR:WrapTextInColorCode("Needs the talent whose arrow points here.")
    end
    return lines
end

-- The game's AppendInfo would keep every talent passed in a hidden list, and
-- show them all at once when spell data loads. So the lines are copied here;
-- RefreshTalents shows the tooltip again once the data is loaded.
local function AddRank(entry, node)
    local data = C_TooltipInfo.GetTraitEntry(entry.entryID, entry.rank + (node.ranksIncreased or 0))
    if not data then return end
    for _, line in ipairs(data.lines) do
        local left = line.leftColor or NORMAL_FONT_COLOR
        if line.rightText then
            local right = line.rightColor or NORMAL_FONT_COLOR
            GameTooltip:AddDoubleLine(line.leftText or "", line.rightText,
                left.r, left.g, left.b, right.r, right.g, right.b)
        elseif line.leftText then
            GameTooltip:AddLine(line.leftText, left.r, left.g, left.b, line.wrapText or false)
        end
    end
end

local function ShowTalentTip(button)
    local node = button:GetNodeInfo()
    GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
    GameTooltip:SetText(button:GetName(), 1, 1, 1)
    GameTooltip:AddLine(TALENT_BUTTON_TOOLTIP_RANK_FORMAT:format(node.currentRank, node.maxRanks), 1, 1, 1)
    if node.activeEntry then
        GameTooltip:AddLine(" ")
        AddRank(node.activeEntry, node)
    end
    if node.nextEntry and node.ranksPurchased > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(TALENT_BUTTON_TOOLTIP_NEXT_RANK, 1, 1, 1)
        AddRank(node.nextEntry, node)
    end
    if not button:IsInspecting() then
        local lines = Needs(button)
        local function Hint(text) lines[#lines + 1] = GREEN_FONT_COLOR:WrapTextInColorCode(text) end
        if CanAdd(button) then Hint("Enter adds a point") end
        if CanTakeBack(button) then Hint("Delete takes a point back") end
        if Window().ApplyButton:IsEnabled() then Hint("Ctrl+Enter applies your changes") end
        if #lines > 0 then GameTooltip:AddLine(" ") end
        for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end

-- everything that changes what the tooltip says
local function TipState(button)
    local node, spell = button:GetNodeInfo(), button:GetSpellID()
    local loaded = not spell or C_Spell.IsSpellDataCached(spell)
    if not loaded then C_Spell.RequestLoadSpellData(spell) end
    return strjoin(":", tostringall(button:GetNodeID(), Window():GetConfigID(), node.currentRank,
        node.isAvailable, node.meetsEdgeRequirements, CanAdd(button), CanTakeBack(button),
        Window().ApplyButton:IsEnabled(), loaded))
end

local function HideTalentTip()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    tipState = nil
end

local function HideTalentMarker()
    HideTalentTip()
    marker:Hide()
    marked = nil
end

-- Puts the frame on whatever is selected. This runs many times a second, so it
-- only touches what changed. "moved" is whether a key was pressed; otherwise a
-- tooltip the mouse opened is left alone.
local function RefreshTalents(moved)
    local control = active and SelectedControl()
    local target = control or (active and SelectedTalent())
    if not target then
        HideTalentMarker()
        return
    end
    if target ~= marked or not marker:IsVisible() then
        marker:PutOn(target)
        marked = target
    end
    if control then
        HideTalentTip()
        return
    end
    local state = TipState(target)
    local free = not GameTooltip:IsShown() or GameTooltip:IsOwned(marker)
    if moved or (free and state ~= tipState) then
        ShowTalentTip(target)
        tipState = state
    end
end

local function ForgetTalents()
    active, selNode, selControl = false, nil, nil
    HideTalentMarker()
end

---------------------------------------------------------------- the keys

-- the Activate button if it is there, or else the tab you are on
local function GoAbove()
    local activate = Window().ActiveSpec.ActivateButton
    for _, control in ipairs(Above()) do
        if control == activate or control:IsSelected() then selControl = control end
    end
end

-- These two return false when there is nothing further that way.
local function MoveInControls(control, dir)
    local above = Above()
    local isAbove = tContains(above, control)
    if dir == "LEFT" or dir == "RIGHT" then
        local list = isAbove and above or Below()
        selControl = list[tIndexOf(list, control) + (dir == "LEFT" and -1 or 1)] or control
        return selControl ~= control
    elseif dir == (isAbove and "DOWN" or "UP") then
        selControl = nil
    end
    return true
end

-- Left and right go along the row, also into the next tree. Up and down stay in
-- the tree, and past its ends go to the buttons there.
local function MoveInTrees(dir)
    local now = SelectedTalent()
    if not now then
        GoAbove()
        return selControl ~= nil
    end
    local list = Talents()
    if dir == "UP" or dir == "DOWN" then
        local tree, same = Tree(now), {}
        for _, button in ipairs(list) do
            if Tree(button) == tree then same[#same + 1] = button end
        end
        list = same
    end
    local to = NextButton(list, now, dir)
    selNode = to:GetNodeID()
    if to ~= now then return true end
    if dir == "UP" then
        GoAbove()
    elseif dir == "DOWN" then
        selControl = Below()[1]
    end
    return selControl ~= nil
end

-- Arrow key: the first press only shows where you are, the next ones move.
-- False when there is nothing further that way.
local function MoveInTalents(dir)
    if not TalentsOpen() then return false end
    local moved = true
    if not active then
        active = true
    elseif SelectedControl() then
        moved = MoveInControls(selControl, dir)
    else
        moved = MoveInTrees(dir)
    end
    RefreshTalents(true)
    return moved
end

-- Why nothing can be changed here at all, or nil.
local function Locked()
    if Window():IsInspecting() then return "These are someone else's talents." end
    if Window():IsLocked() then return "Activate these talents first." end
    return nil
end

local function PressTalent(button)
    if CanAdd(button) then return button end
    if Locked() then
        Warn(Locked())
    elseif button:IsMaxed() then
        Warn("This talent has all its points.")
    elseif not button:CanAfford() then
        Warn("You have no talent points left.")
    else
        Warn("You can't learn this talent yet.")
    end
    return nil
end

-- Enter: the button the game's secure code has to click, or nil.
local function PressInTalents()
    if not active or not TalentsOpen() then return nil end
    local control = SelectedControl()
    if not control then
        local talent = SelectedTalent()
        return talent and PressTalent(talent)
    end
    if control.IsSelected and control:IsSelected() then   -- the tab you are on
        selControl = nil
        RefreshTalents(true)
        return nil
    end
    return control
end

-- Delete: the talent to take a point from, or nil.
local function TakeBackTalent()
    if not active or not TalentsOpen() or SelectedControl() then return nil end
    local talent = SelectedTalent()
    if not talent then return nil end
    if CanTakeBack(talent) then return talent end
    if Locked() then
        Warn(Locked())
    elseif talent:GetNodeInfo().ranksPurchased == 0 then
        Warn("This talent has no points to take back.")
    else
        Warn("You can't take this point back.")
    end
    return nil
end

-- Ctrl+Enter: the Apply Changes button, or nil.
local function ApplyTalents()
    if not TalentsOpen() then return nil end
    local button = Window().ApplyButton
    if button:IsVisible() and button:IsEnabled() then return button end
    if Locked() then
        Warn(Locked())
    elseif Window():HasAnyConfigChanges() then
        Warn("You can't apply your changes right now.")
    else
        Warn("There are no changes to apply.")
    end
    return nil
end

-- shared with the other KeyboardNavigator files
ns.TalentsOpen      = TalentsOpen
ns.TalentsActive    = function() return active end
ns.RefreshTalents   = RefreshTalents
ns.HideTalentMarker = HideTalentMarker
ns.ForgetTalents    = ForgetTalents
ns.MoveInTalents    = MoveInTalents
ns.PressInTalents   = PressInTalents
ns.TakeBackTalent   = TakeBackTalent
ns.ApplyTalents     = ApplyTalents
