-- Putting a spell on the action bars: Alt+Enter in the spellbook takes it onto
-- the cursor and moves the selection to the action bars. There the arrows go
-- from slot to slot over all the bars on screen, Enter puts it in the selected
-- slot and Backspace drops it. Whatever was in that slot comes onto the cursor in
-- its place, to be put somewhere else; once the cursor is empty, the selection
-- goes back to where it came from.
-- The action buttons are the game's secure buttons. Nothing here touches them:
-- the frame around the selection only lies on top of them, and the slots are
-- filled with PlaceAction, which addon code may use out of combat.
local ADDON, ns = ...
-- from the files loaded before this one
local NextButton = ns.NextButton
local Warn       = ns.Warn

local marker = ns.NewMarker()
local placing = false   -- whether the selection is on the action bars
local selButton         -- the selected action button; they stay the same buttons

local BAR_NAMES = ActionButtonUtil and ActionButtonUtil.ActionBarButtonNames or {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
    "MultiBarLeftButton", "MultiBarRightButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}

---------------------------------------------------------------- what is there

-- the action buttons on screen, with the slot each one stands for now
local function Slots()
    local list = {}
    for _, prefix in ipairs(BAR_NAMES) do
        for i = 1, NUM_ACTIONBAR_BUTTONS or 12 do
            local button = _G[prefix .. i]
            if button and button.action and button:IsVisible() and button:GetCenter() then
                list[#list + 1] = button
            end
        end
    end
    return list
end

local function SelectedSlot(list)
    if selButton and tContains(list, selButton) then return selButton end
    return list[1]
end

local function Center(button)
    local x, y = button:GetCenter()
    local scale = button:GetEffectiveScale()
    return x * scale, y * scale
end

-- The bars lie apart, so when nothing is beside you in the row, left and right
-- go to the nearest slot further that way, on whichever bar.
local function Next(list, from, dir)
    local to = NextButton(list, from, dir)
    if to ~= from or (dir ~= "LEFT" and dir ~= "RIGHT") then return to end
    local fx, fy = Center(from)
    local best, bestScore = from, nil
    for _, button in ipairs(list) do
        local x, y = Center(button)
        local ahead = dir == "LEFT" and fx - x or x - fx
        if ahead > 1 then
            local score = ahead * ahead + (y - fy) * (y - fy)
            if not bestScore or score < bestScore then best, bestScore = button, score end
        end
    end
    return best
end

---------------------------------------------------------------- showing it

local function HideBarTip()
    if GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
end

local function HideBarMarker()
    HideBarTip()
    marker:Hide()
end

local function ShowBarTip(button)
    GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
    if HasAction(button.action) then
        GameTooltip:SetAction(button.action)
        GameTooltip:AddLine(" ")
    else
        GameTooltip:SetText(EMPTY or "Empty")
    end
    local hint = GREEN_FONT_COLOR
    if GetCursorInfo() then
        GameTooltip:AddLine(HasAction(button.action) and "Enter puts it here and takes this one"
            or "Enter puts it here", hint.r, hint.g, hint.b)
        GameTooltip:AddLine("Backspace drops it", hint.r, hint.g, hint.b)
    elseif HasAction(button.action) then
        GameTooltip:AddLine("Enter takes this one to move it", hint.r, hint.g, hint.b)
    end
    GameTooltip:Show()
end

-- puts the frame on the selected slot
local function RefreshBars()
    local button = placing and SelectedSlot(Slots())
    if not button then
        HideBarMarker()
        return nil
    end
    selButton = button
    marker:PutOn(button)
    -- on top of the secure button, not inside it
    marker:SetParent(UIParent)
    marker:SetFrameStrata("DIALOG")
    return button
end

local function ShowBars()
    local button = RefreshBars()
    if button then ShowBarTip(button) end
end

---------------------------------------------------------------- the keys

local function StopPlacing()
    if not placing then return end
    placing = false
    HideBarMarker()
    ns.UpdateBagKeys()   -- the keys go back to the window you came from
end

-- with something on the cursor already
local function StartPlacing()
    placing = true
    if not ns.GoToWindow("actionbars") then placing = false end
end

local function MoveInBars(dir)
    if not placing then return false end
    local list = Slots()
    local now = SelectedSlot(list)
    if now then selButton = Next(list, now, dir) end
    ShowBars()
    return true
end

-- Enter: put what is on the cursor in the slot, or take what is there
local function PressInBars()
    if not placing or InCombatLockdown() then return end
    local button = SelectedSlot(Slots())
    if not button then return end
    if GetCursorInfo() then
        PlaceAction(button.action)
    elseif HasAction(button.action) then
        PickupAction(button.action)
    else
        Warn("This slot is empty.")
        return
    end
    -- the cursor changes at once; once it is empty the job is done
    if not GetCursorInfo() then
        StopPlacing()
    else
        ShowBars()
    end
end

-- Backspace: drop what is on the cursor and go back
local function DropFromCursor()
    if not placing then return end
    ClearCursor()
    StopPlacing()
end

-- the cursor emptied some other way, such as a right click
local function CursorChanged()
    if placing and not GetCursorInfo() then StopPlacing() end
end

-- shared with the other KeyboardNavigator files
ns.BarsPlacing     = function() return placing end
ns.StartPlacing    = StartPlacing
ns.StopPlacing     = StopPlacing
ns.RefreshBars     = RefreshBars
ns.ShowBars        = ShowBars
ns.HideBarMarker   = HideBarMarker
ns.MoveInBars      = MoveInBars
ns.PressInBars     = PressInBars
ns.DropFromCursor  = DropFromCursor
ns.BarsCursorChanged = CursorChanged
