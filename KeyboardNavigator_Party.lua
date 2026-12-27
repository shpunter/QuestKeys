-- The portraits of your party: which one is selected, moving the selection, and
-- the menu that the right mouse button opens on them. While that menu is open the
-- selection moves in it instead.
local ADDON, ns = ...

local marker = ns.NewMarker()
local selected       -- portrait, or nil
local person         -- GUID of who it showed when it was selected
local marked         -- what the frame is on

-- your party's portraits on screen, in reading order; also the raid-style ones
local function Members()
    local list = {}
    local function Add(frame)
        if frame:IsVisible() and frame:GetCenter() and UnitExists(frame:GetAttribute("unit") or "") then
            list[#list + 1] = frame
        end
    end
    if not PartyFrame then return list end
    for frame in PartyFrame.PartyMemberFramePool:EnumerateActive() do Add(frame) end
    if CompactPartyFrame then
        for _, frame in ipairs(CompactPartyFrame.memberUnitFrames) do Add(frame) end
    end
    -- you as well: the raid-style ones can show you already, the others never do
    if #list > 0 and PlayerFrame then
        local shown = false
        for _, frame in ipairs(list) do
            if UnitIsUnit(frame:GetAttribute("unit"), "player") then shown = true break end
        end
        if not shown then Add(PlayerFrame) end
    end
    table.sort(list, function(a, b)
        local ax, ay = a:GetCenter()
        local bx, by = b:GetCenter()
        if math.abs(ay - by) > 1 then return ay > by end
        return ax < bx
    end)
    return list
end

-- The selected portrait, or nil when it is gone or shows someone else now.
local function SelectedMember()
    if not selected or not selected:IsVisible() then return nil end
    local unit = selected:GetAttribute("unit")
    return unit and UnitGUID(unit) == person and selected or nil
end

local function HidePartyMarker()
    marker:Hide()
    marked = nil
end

-- puts the frame on the selected portrait, or on the selected choice of its menu
local function RefreshPartyMarker()
    local target = SelectedMember()
    local menu, depth = ns.OpenMenu()
    if target and menu then
        local items = ns.MenuItems(menu)
        target = items[1] and items[ns.MenuIndex(items, depth)]
    end
    if not target then
        HidePartyMarker()
    elseif target ~= marked or not marker:IsVisible() then
        marker:PutOn(target)
        marked = target
    end
end

local function ForgetParty()
    selected, person = nil, nil
    HidePartyMarker()
end

-- Up and down: the first press selects the first portrait from that side, the next
-- ones move; stays put at the ends. Left and right are for submenus.
local function MoveInParty(dir)
    local now = SelectedMember()
    local menu, depth = ns.OpenMenu()
    if now and menu then
        local items = ns.MenuItems(menu)
        local item = items[1] and items[ns.MenuIndex(items, depth)]
        if dir ~= "RIGHT" or (item and item:GetElementDescription():CanOpenSubmenu()) then
            ns.MoveInMenu(menu, depth, dir)
        end
    elseif dir == "UP" or dir == "DOWN" then
        local list = Members()
        local place = now and tIndexOf(list, now)
        local to
        if place then
            to = list[place + (dir == "UP" and -1 or 1)] or now
        else
            to = list[dir == "UP" and #list or 1]
        end
        selected = to
        person = to and UnitGUID(to:GetAttribute("unit"))
    end
    RefreshPartyMarker()
end

-- The button the game's secure code has to click, or nil: the portrait with the
-- right mouse button, or a choice in its menu.
local function PressInParty()
    local now = SelectedMember()
    if not now then return nil end
    local menu, depth = ns.OpenMenu()
    if menu then return ns.PressInMenu(menu, depth) end
    return now
end

-- The game opens the menu at the mouse, which can be anywhere. It belongs beside
-- the portrait, on the side with more room.
local function PlacePartyMenu()
    local menu, depth = ns.OpenMenu()
    local now = SelectedMember()
    if not menu or depth ~= 1 or not now then return end
    local x = now:GetCenter() * now:GetEffectiveScale()
    menu:ClearAllPoints()
    if x > UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2 then
        menu:SetPoint("TOPRIGHT", now, "TOPLEFT")
    else
        menu:SetPoint("TOPLEFT", now, "TOPRIGHT")
    end
end

-- shared with the other KeyboardNavigator files
ns.HasParty           = function() return #Members() > 0 end
ns.SelectedMember     = SelectedMember
ns.RefreshPartyMarker = RefreshPartyMarker
ns.ForgetParty        = ForgetParty
ns.MoveInParty        = MoveInParty
ns.PressInParty       = PressInParty
ns.PlacePartyMenu     = PlacePartyMenu
