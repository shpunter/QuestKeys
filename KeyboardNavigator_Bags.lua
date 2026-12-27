-- The selected slot in the open bags: finding the slots, moving the selection
-- in a direction, and showing it with a frame and the item's tooltip.
-- Works for the combined backpack and for separate bags.
local ADDON, ns = ...

-- every window that can hold bag slots; the game shows one set or the other
local BAG_FRAMES = { ContainerFrameCombinedBags }
for i = 1, 7 do
    BAG_FRAMES[#BAG_FRAMES + 1] = _G["ContainerFrame" .. i]
end

-- The selection is a place, not a button: the game hands its slot buttons out
-- anew when a bag changes, so the button is looked up each time.
local selBag, selSlot
local tipButton     -- slot button our tooltip is showing for

local function AnyBagOpen()
    for _, frame in ipairs(BAG_FRAMES) do
        if frame:IsVisible() then return true end
    end
    return false
end

-- The slot buttons on screen, without the padlocked ones. The Bag addon's buttons
-- among them, such as "Disenchant all", are selected like slots; Enter presses
-- them. They have "bagAction" set and are never items.
local function Slots()
    local list = {}
    for _, frame in ipairs(BAG_FRAMES) do
        if frame:IsVisible() then
            for _, button in frame:EnumerateValidItems() do
                if button and button:IsVisible() and not button:IsExtended()
                    and button:GetCenter() then
                    list[#list + 1] = button
                end
            end
        end
    end
    for _, button in ipairs(BagTrash_ActionButtons and BagTrash_ActionButtons() or {}) do
        if button:IsVisible() and button:GetCenter() then list[#list + 1] = button end
    end
    return list
end

local function IsItem(button)
    return not button.bagAction and button:HasItem()
end

local function SelectedButton(list)
    if not selBag then return nil end
    for _, button in ipairs(list or Slots()) do
        if button:GetBagID() == selBag and button:GetID() == selSlot then return button end
    end
    return nil
end

-- middle of a button in screen units, so differently scaled bags compare
local function Center(button)
    local x, y = button:GetCenter()
    local scale = button:GetEffectiveScale()
    return x * scale, y * scale
end

-- whether the first of two places comes before the second in reading order
local function ComesBefore(x, y, otherX, otherY)
    if math.abs(y - otherY) > 1 then return y > otherY end
    return x < otherX
end

-- first item in reading order; the first slot when the bags are empty
local function FirstButton(list)
    local best, bestHas, bestX, bestY
    for _, button in ipairs(list) do
        local x, y = Center(button)
        local has = IsItem(button)
        local better
        if button.bagAction then better = false
        elseif not best then better = true
        elseif has ~= bestHas then better = has
        else better = ComesBefore(x, y, bestX, bestY) end
        if better then best, bestHas, bestX, bestY = button, has, x, y end
    end
    return best
end

-- Nearest slot in a direction; stays put at the edges. Left and right keep to
-- the row. Up and down prefer the column, but a short row still catches you.
local function NextButton(list, from, dir)
    local fx, fy = Center(from)
    local rowSlack = from:GetHeight() * from:GetEffectiveScale() * 0.6
    local best, bestScore = from, nil
    for _, button in ipairs(list) do
        local x, y = Center(button)
        local dx, dy = x - fx, y - fy
        local ahead, aside
        if dir == "LEFT" then ahead, aside = -dx, math.abs(dy)
        elseif dir == "RIGHT" then ahead, aside = dx, math.abs(dy)
        elseif dir == "UP" then ahead, aside = dy, math.abs(dx)
        else ahead, aside = -dy, math.abs(dx) end
        -- A wide button, such as the Bag addon's "Disenchant all", is beside you
        -- only past its edge, not past its middle: going up or down is measured to
        -- its nearest end. Square slots stay as they are.
        if not (dir == "LEFT" or dir == "RIGHT") then
            local scale = button:GetEffectiveScale()
            local extra = (button:GetWidth() - button:GetHeight()) * scale / 2
            if extra > 0 then aside = math.max(0, aside - extra) end
        end
        local sideways = dir == "LEFT" or dir == "RIGHT"
        if ahead > 1 and not (sideways and aside > rowSlack) then
            local score = ahead + 2 * aside
            if not bestScore or score < bestScore then best, bestScore = button, score end
        end
    end
    return best
end

-- a frame to put around a selected button
local function NewMarker()
    local marker = CreateFrame("Frame")
    marker:Hide()
    local ring = marker:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\SelectedSlot")   -- white, rounded corners
    ring:SetVertexColor(0.2, 0.9, 1)
    ring:SetAllPoints()

    -- left and right move those sides of the frame to the right, for a button
    -- that looks narrower or wider than it is
    function marker:PutOn(button, left, right)
        -- on a wide button only the middle stretches, not the corners
        if button:GetWidth() > 1.5 * button:GetHeight() then
            ring:SetTextureSliceMargins(10, 10, 10, 10)
        else
            ring:ClearTextureSlice()
        end
        self:SetParent(button)
        self:SetFrameLevel(button:GetFrameLevel() + 10)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", button, -2 + (left or 0), 2)
        self:SetPoint("BOTTOMRIGHT", button, 2 + (right or 0), -2)
        self:Show()
    end
    return marker
end

local marker = NewMarker()

-- Whether a tooltip we opened is gone, though nothing else on screen needs it.
-- The game takes the tooltip for whatever passes under the mouse in the world,
-- such as a player walking by, and then fades it out. UIParent owns it then.
local function TipLost()
    return not GameTooltip:IsShown() or GameTooltip:IsOwned(UIParent)
end

local function HideBagTip()
    if tipButton and GameTooltip:IsOwned(tipButton) then tipButton:OnLeave() end
    tipButton = nil
end

local function HideMarker()
    marker:Hide()
    HideBagTip()
end

-- puts the frame on the selected slot, wherever its button is now
local function RefreshMarker()
    local button = SelectedButton()
    if not button then
        HideMarker()
        return
    end
    marker:PutOn(button)
end

-- The window a slot is shown in: one of the Bag addon's, or else its bag.
local function WindowOf(button)
    if BagTrash_WindowOf then return BagTrash_WindowOf(button) end
    return button:GetParent()
end

-- The items in a window in reading order, with the given slot among them even
-- when it is empty.
local function ItemsIn(window, list, also)
    local items = {}
    for _, button in ipairs(list) do
        if (button == also or IsItem(button)) and WindowOf(button) == window then
            items[#items + 1] = button
        end
    end
    table.sort(items, function(a, b)
        local ax, ay = Center(a)
        local bx, by = Center(b)
        return ComesBefore(ax, ay, bx, by)
    end)
    return items
end

-- the window of the selection and its place there in reading order, from 1
local selWindow, selIndex

local function NoteWindow(button, list)
    selWindow = WindowOf(button)
    selIndex = 1
    for i, item in ipairs(ItemsIn(selWindow, list or Slots(), button)) do
        if item == button then selIndex = i end
    end
end

local function Select(button, list)
    selBag, selSlot = button:GetBagID(), button:GetID()
    NoteWindow(button, list)
    RefreshMarker()
    HideBagTip()
    if button:HasItem() then
        tipButton = button
        button:OnEnter()   -- tooltip, as if the mouse were over it
    end
end

-- brings the tooltip back when the game took it
local function RestoreTip()
    if not (tipButton and marker:IsVisible() and TipLost()) then return end
    local button = SelectedButton()
    tipButton = button and button:HasItem() and button or nil   -- it may be sold by now
    if tipButton then
        GameTooltip:Hide()   -- also ends the fading
        tipButton:OnEnter()
    end
end

-- The game takes it in here. Taking it back at once, before anything is drawn,
-- keeps it from blinking.
hooksecurefunc(GameTooltip, "SetWorldCursor", RestoreTip)

-- for whatever else hides it; runs only while the marker shows
local LOOK_AGAIN = 0.05   -- seconds
local waited = 0
marker:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    RestoreTip()
end)

-- Arrow key: the first press selects the first item, the next ones move.
-- False when there is nothing further that way.
local function MoveSelection(dir)
    local list = Slots()
    if #list == 0 then return false end
    local now = SelectedButton(list)
    local button = now and NextButton(list, now, dir) or FirstButton(list)
    Select(button)
    return button ~= now
end

-- shows the selected slot with its tooltip; the first item when none is selected
local function ShowSelection()
    local list = Slots()
    if #list > 0 then Select(SelectedButton(list) or FirstButton(list)) end
end

local function ClearSelection()
    selBag, selSlot = nil, nil
    selWindow, selIndex = nil, nil
    HideMarker()
end

-- The selection stays in its window of the Bag addon when what is in the selected
-- slot goes to another one: a mark changed, the item was disenchanted, sold or
-- used up and something else or nothing is there now. It goes to the item that
-- took its place in reading order, or to the last one when it was the last. When
-- nothing is left in that window, to the first item of the main bag. Called once
-- the Bag addon has placed the slots anew.
local function KeepWindow()
    local list = Slots()
    local button = SelectedButton(list)
    if not (button and selWindow) then return end
    if WindowOf(button) == selWindow then
        NoteWindow(button, list)   -- items before it may have come or gone
        return
    end
    local items, to = ItemsIn(selWindow, list), nil
    if #items > 0 then
        to = items[math.min(selIndex, #items)]
    else
        local main = {}
        for _, slot in ipairs(list) do
            if WindowOf(slot) == ContainerFrameCombinedBags then main[#main + 1] = slot end
        end
        to = FirstButton(#main > 0 and main or list)
    end
    if marker:IsShown() then
        Select(to, list)
    else   -- hidden in combat and while another window has the keys
        selBag, selSlot = to:GetBagID(), to:GetID()
        NoteWindow(to, list)
    end
end

-- Changes the selected item's mark with one of the Bag addon's functions, which
-- puts the slots in their windows at once.
local function MarkSelected(toggle)
    local button = SelectedButton()
    if not button then return end
    if button.bagAction then
        ns.Warn("Select an item to mark it.")
        return
    end
    local problem = toggle(button)
    if problem then
        ns.Warn(problem)
    else
        KeepWindow()
    end
end

-- shared with the other KeyboardNavigator files
ns.BAG_FRAMES     = BAG_FRAMES
ns.AnyBagOpen     = AnyBagOpen
ns.SelectedButton = SelectedButton
ns.NextButton     = NextButton
ns.MoveSelection  = MoveSelection
ns.ShowSelection  = ShowSelection
ns.MarkSelected   = MarkSelected
ns.KeepWindow     = KeepWindow
ns.NewMarker      = NewMarker
ns.TipLost        = TipLost
ns.RefreshMarker  = RefreshMarker
ns.HideMarker     = HideMarker
ns.ClearSelection = ClearSelection
