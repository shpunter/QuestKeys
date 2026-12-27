-- The spellbook: the spells on the page you are on, and the row above them with
-- the tabs (General, your class, your pet ...) and the search box. Which of these
-- is selected, moving the selection, and what Enter does with it.
-- The game loads this window when you first open it or the talents, so nothing
-- here may touch PlayerSpellsFrame before that.
-- Turning pages and switching tabs makes the game draw the spells anew. If addon
-- code did that, they could no longer be cast, so those are left to the game's
-- secure code: the functions here only say which of its buttons to click.
local ADDON, ns = ...
-- from the files loaded before this one
local NextButton = ns.NextButton
local Warn       = ns.Warn

local marker = ns.NewMarker()
local active = false   -- whether an arrow key was pressed since the window opened
local selKey           -- selected spell; the game hands its frames out anew
local selTop           -- selected tab or the search box, or nil for a spell
local turning          -- where to land after a page turn: { y = , rightmost = }

local function Window()
    return PlayerSpellsFrame.SpellBookFrame
end

-- the talents are another page of the same window
local function SpellBookOpen()
    return PlayerSpellsFrame ~= nil and Window():IsVisible()
end

---------------------------------------------------------------- what is there

local function Paging()
    return Window().PagedSpellsFrame.PagingControls
end

-- what a spell's frame stands for, the same however often it is drawn anew
local function KeyOf(frame)
    if frame.slotIndex then return frame.spellBank .. ":" .. frame.slotIndex end
    if frame.GetOutfitID then return "outfit:" .. tostring(frame:GetOutfitID()) end
    return nil
end

-- the spells on this page, as the buttons with their icons, in the game's order:
-- the left page from top to bottom, then the right one
local function Spells()
    local list = {}
    for _, frame in Window().PagedSpellsFrame:EnumerateFrames() do
        -- headers and spacers have no data
        if frame.HasValidData and frame:HasValidData() and frame:IsVisible() and frame.Button
            and frame.Button:IsVisible() and frame.Button:GetCenter() then
            list[#list + 1] = frame.Button
        end
    end
    return list
end

-- the selected spell; the first one on the page when it isn't there
local function SelectedSpell(list)
    for _, button in ipairs(list) do
        if KeyOf(button:GetParent()) == selKey then return button end
    end
    return list[1]
end

-- the tabs and the search box, from left to right
local function TopRow()
    local list = {}
    for _, tab in ipairs(Window().CategoryTabSystem.tabs) do
        if tab:IsVisible() and not tab:IsForceDisabled() then list[#list + 1] = tab end
    end
    local box = Window().SearchBox
    if box:IsVisible() then list[#list + 1] = box end
    return list
end

-- nil when the selection is on a spell, also because the tab went away
local function SelectedTop()
    if selTop and tContains(TopRow(), selTop) then return selTop end
    selTop = nil
    return nil
end

local function IsSearchBox(control)
    return control == Window().SearchBox
end

-- middle of a button in screen units
local function Center(button)
    local x, y = button:GetCenter()
    local scale = button:GetEffectiveScale()
    return x * scale, y * scale
end

---------------------------------------------------------------- showing it

local function HideSpellTip()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
end

local function HideSpellBookMarker()
    HideSpellTip()
    marker:Hide()
end

-- The tooltip belongs to our marker: the spells' own mouse-over code also
-- touches the action bars, which addon code must leave alone.
local function ShowSpellTip(button)
    HideSpellTip()
    if IsSearchBox(button) then
        if button:HasFocus() then return end   -- you are typing in it
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText("Enter: type what to search for")
    elseif SelectedTop() then
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText(button:GetTooltipText() or button:GetTabText() or "")
        if not button:IsSelected() then
            GameTooltip:AddLine("Enter opens this tab", 0.1, 1, 0.1)
        end
    else
        local frame = button:GetParent()
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        if frame.slotIndex then
            GameTooltip:SetSpellBookItem(frame.slotIndex, frame.spellBank)
            local info = C_SpellBook.GetSpellBookItemInfo(frame.slotIndex, frame.spellBank)
            if info and not info.isPassive and info.itemType ~= Enum.SpellBookItemType.FutureSpell then
                GameTooltip:AddLine("Alt+Enter puts it on an action bar", 0.1, 1, 0.1)
            end
        else
            GameTooltip:SetText(frame.Name and frame.Name:GetText() or "")
        end
    end
    GameTooltip:Show()
end

-- puts the frame on whatever is selected, wherever it is now
local function RefreshSpellBook()
    local button
    if active and SpellBookOpen() then
        button = SelectedTop() or SelectedSpell(Spells())
    end
    if not button then
        HideSpellBookMarker()
        return nil
    end
    if IsSearchBox(button) then
        marker:PutOn(button, -5)   -- its border sticks out on the left
    elseif SelectedTop() then
        -- a tab is wider than the square frame it draws around its icon
        marker:PutOn(button)
        local art = button.SquareBackgroundActive
        if not (art and art:IsShown()) then art = button.SquareBackground end
        if not (art and art:IsShown()) then art = button.Icon end
        if art and art:IsShown() then
            marker:ClearAllPoints()
            marker:SetPoint("TOPLEFT", art, -2, 2)
            marker:SetPoint("BOTTOMRIGHT", art, 2, -2)
        end
    else
        marker:PutOn(button)
    end
    return button
end

local function ShowSpellBook()
    local button = RefreshSpellBook()
    if button then ShowSpellTip(button) end
end

local function ForgetSpellBook()
    active, selKey, selTop, turning = false, nil, nil, nil
    HideSpellBookMarker()
end

-- The game drew the spells anew: another page, another tab, a search, or a spell
-- learned. After a page turn the row you were on is kept.
local function SpellsChanged()
    if not active or not SpellBookOpen() then return end
    local list = Spells()
    if turning and #list > 0 then
        local best, bestDy, bestX
        for _, button in ipairs(list) do
            local x, y = Center(button)
            local dy = math.floor(math.abs(y - turning.y) + 0.5)
            local better = not best or dy < bestDy
                or (dy == bestDy and (turning.rightmost and x > bestX or not turning.rightmost and x < bestX))
            if better then best, bestDy, bestX = button, dy, x end
        end
        selKey = KeyOf(best:GetParent())
    elseif not SelectedTop() then
        local button = SelectedSpell(list)
        selKey = button and KeyOf(button:GetParent())
    end
    ShowSpellBook()
end

-- once the game has laid out the page a click turned to
local function AfterTurn()
    if not turning then return end
    C_Timer.After(0, function()
        SpellsChanged()
        turning = nil
    end)
end

---------------------------------------------------------------- the keys

-- the tab you are on, or the search box while you look at what was found
local function GoToTop()
    local row = TopRow()
    selTop = row[#row]
    for _, control in ipairs(row) do
        if control.IsSelected and control:IsSelected() then selTop = control end
    end
end

local function GoToSpells()
    local button = SelectedSpell(Spells())
    if not button then return false end
    selTop, selKey = nil, KeyOf(button:GetParent())
    return true
end

-- Left and right go along the row, down goes to the spells.
local function MoveInTop(dir)
    if dir == "LEFT" or dir == "RIGHT" then
        local row = TopRow()
        local to = row[tIndexOf(row, selTop) + (dir == "LEFT" and -1 or 1)]
        if not to then return false end
        selTop = to
    elseif dir == "DOWN" then
        GoToSpells()
    end
    return true
end

-- Up past the top row goes to the tabs. Left and right past the edge of the page
-- turn it when "canTurn" is set, and give the page button to click.
local function MoveInSpells(dir, canTurn)
    local list = Spells()
    local now = SelectedSpell(list)
    if not now then
        GoToTop()
        return true
    end
    local to = NextButton(list, now, dir)
    if to ~= now then
        selKey = KeyOf(to:GetParent())
        return true
    end
    if dir == "UP" then
        GoToTop()
        return true
    elseif dir == "DOWN" then
        return true
    end
    local paging = Paging()
    local page, last = paging:GetCurrentPage(), paging:GetMaxPages()
    local button = dir == "LEFT" and page > 1 and paging.PrevPageButton
        or dir == "RIGHT" and page < last and paging.NextPageButton
    if not button then return false end
    if not canTurn then return false end   -- a held key doesn't turn pages
    local _, y = Center(now)
    turning = { y = y, rightmost = dir == "LEFT" }
    return true, button
end

-- Arrow key: the first press only shows where you are, the next ones move.
-- Returns whether it moved, and the page button the game must click, if any.
local function MoveInSpellBook(dir, canTurn)
    if not SpellBookOpen() then return false end
    local moved, button = true, nil
    if not active then
        active = true
        if not GoToSpells() then GoToTop() end
    elseif SelectedTop() then
        moved = MoveInTop(dir)
    else
        moved, button = MoveInSpells(dir, canTurn)
    end
    ShowSpellBook()
    return moved, button
end

-- Why a spell can't be cast from here, or nil.
local function CantCast(frame)
    if not frame.slotIndex then return nil end   -- an outfit
    local info = C_SpellBook.GetSpellBookItemInfo(frame.slotIndex, frame.spellBank)
    if not info then return "This spell is gone." end
    if info.itemType == Enum.SpellBookItemType.FutureSpell then return "You haven't learned this yet." end
    if info.isPassive then return "This spell always works, there is nothing to cast." end
    if frame.isOffSpec then return "This spell belongs to your other talents." end
    return nil
end

-- Enter: the button the game's secure code has to click, or nil.
local function PressInSpellBook()
    if not active or not SpellBookOpen() then return nil end
    local top = SelectedTop()
    if top and IsSearchBox(top) then
        top:SetFocus()
        HideSpellTip()
        return nil
    elseif top then
        if top:IsSelected() then   -- the tab you are on
            GoToSpells()
            ShowSpellBook()
            return nil
        end
        return top   -- the spells are drawn anew, the selection stays on the tab
    end
    local button = SelectedSpell(Spells())
    if not button then return nil end
    local problem = CantCast(button:GetParent())
    if problem then
        Warn(problem)
        return nil
    end
    return button
end

-- Alt+Enter: takes the selected spell onto the cursor and goes to the action
-- bars to put it there. Picking up doesn't need the game's secure code.
local function PickUpSpell()
    if not active or not SpellBookOpen() or SelectedTop() or InCombatLockdown() then return end
    local button = SelectedSpell(Spells())
    if not button then return end
    local frame = button:GetParent()
    if not frame.slotIndex then
        Warn("Drag this onto an action bar with the mouse.")
        return
    end
    local info = C_SpellBook.GetSpellBookItemInfo(frame.slotIndex, frame.spellBank)
    if not info or info.itemType == Enum.SpellBookItemType.FutureSpell then
        Warn("You haven't learned this yet.")
        return
    elseif info.isPassive then
        Warn("This spell always works, it can't go on an action bar.")
        return
    end
    C_SpellBook.PickupSpellBookItem(frame.slotIndex, frame.spellBank)
    if not GetCursorInfo() then
        Warn("This spell can't go on an action bar.")
        return
    end
    HideSpellTip()
    ns.StartPlacing()
end

-- the cursor went into the search box, maybe with the mouse
local function SearchFocused()
    active, selTop = true, Window().SearchBox
    HideSpellTip()
end

-- left the search box with Down or Enter: on to what was found
local function SearchDone()
    if SelectedTop() and IsSearchBox(selTop) then selTop = nil end
    selKey = nil
    if not GoToSpells() then selTop = Window().SearchBox end
    ShowSpellBook()
end

-- shared with the other KeyboardNavigator files
ns.SpellBookOpen       = SpellBookOpen
ns.SpellBookActive     = function() return active end
ns.RefreshSpellBook    = RefreshSpellBook
ns.ShowSpellBook       = ShowSpellBook
ns.HideSpellBookMarker = HideSpellBookMarker
ns.ForgetSpellBook     = ForgetSpellBook
ns.SpellsChanged       = SpellsChanged
ns.AfterTurn           = AfterTurn
ns.MoveInSpellBook     = MoveInSpellBook
ns.PressInSpellBook    = PressInSpellBook
ns.PickUpSpell         = PickUpSpell
ns.SpellSearchFocused  = SearchFocused
ns.SpellSearchDone     = SearchDone
