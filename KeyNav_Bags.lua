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

-- the slot buttons on screen, without the padlocked ones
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
    return list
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

-- first item in reading order; the first slot when the bags are empty
local function FirstButton(list)
    local best, bestHas, bestX, bestY
    for _, button in ipairs(list) do
        local x, y = Center(button)
        local has = button:HasItem() and true or false
        local better
        if not best then better = true
        elseif has ~= bestHas then better = has
        elseif math.abs(y - bestY) > 1 then better = y > bestY
        else better = x < bestX end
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

local function Select(button)
    selBag, selSlot = button:GetBagID(), button:GetID()
    RefreshMarker()
    HideBagTip()
    if button:HasItem() then
        tipButton = button
        button:OnEnter()   -- tooltip, as if the mouse were over it
    end
end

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
    HideMarker()
end

-- shared with the other KeyNav files
ns.BAG_FRAMES     = BAG_FRAMES
ns.AnyBagOpen     = AnyBagOpen
ns.SelectedButton = SelectedButton
ns.NextButton     = NextButton
ns.MoveSelection  = MoveSelection
ns.ShowSelection  = ShowSelection
ns.NewMarker      = NewMarker
ns.RefreshMarker  = RefreshMarker
ns.HideMarker     = HideMarker
ns.ClearSelection = ClearSelection
