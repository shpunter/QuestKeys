-- The places on a flight master's map: which one is selected, moving the selection
-- in a direction, and showing it with a frame, its route and its price.
local ADDON, ns = ...
-- from the files loaded before this one
local NextPin = ns.NextPin
local Warn    = ns.Warn

local marker = ns.NewMarker()
local selected    -- button, or nil; the game only moves them when the map opens
local tipButton   -- whose tooltip and route we opened

-- The places you can select, and the one you are at. Places you have only heard of
-- are left out: the game shows them just while a route passes through.
local function Places()
    local list, here = {}, nil
    local i = 1
    while _G["TaxiButton" .. i] do
        local button = _G["TaxiButton" .. i]
        if button:IsVisible() and button:GetCenter() then
            local kind = TaxiNodeGetType(i)
            if kind == "CURRENT" then
                here = button
            elseif kind == "REACHABLE" or kind == "UNREACHABLE" then
                list[#list + 1] = button
            end
        end
        i = i + 1
    end
    return list, here
end

local function FlightMapOpen()
    return TaxiFrame:IsVisible() and #Places() > 0
end

local function HideFlightTip()
    if tipButton and GameTooltip:IsOwned(tipButton) then
        tipButton:GetScript("OnLeave")(tipButton)
    end
    tipButton = nil
end

local function HideFlightMarker()
    marker:Hide()
    HideFlightTip()
end

local function RefreshFlightMarker()
    if selected then
        marker:PutOn(selected)
    else
        HideFlightMarker()
    end
end

local function Select(button)
    HideFlightTip()
    selected = button
    RefreshFlightMarker()
    tipButton = button
    button:GetScript("OnEnter")(button)   -- as if the mouse were over it
end

-- the nearest place you can fly to
local function Nearest(list, here)
    local best, bestGap
    local x, y = here:GetCenter()
    for _, button in ipairs(list) do
        if TaxiNodeGetType(button:GetID()) == "REACHABLE" then
            local bx, by = button:GetCenter()
            local gap = (bx - x) ^ 2 + (by - y) ^ 2
            if not best or gap < bestGap then best, bestGap = button, gap end
        end
    end
    return best
end

-- Where to start: from where you are in the direction of the arrow, or else the
-- nearest place.
local function FirstPlace(list, here, dir)
    if not here then return list[1] end
    local button = dir and NextPin(list, here, dir) or here
    if button ~= here then return button end
    return Nearest(list, here) or list[1]
end

-- Arrow key: the first press selects, the next ones move. False when there is
-- nothing further that way.
local function MoveOnFlightMap(dir)
    local list, here = Places()
    if #list == 0 then return false end
    local now = selected
    local to = now and NextPin(list, now, dir) or FirstPlace(list, here, dir)
    Select(to)
    return to ~= now
end

-- shows the selected place, the first one when there is none yet
local function ShowOnFlightMap()
    local list, here = Places()
    local button = selected or (#list > 0 and FirstPlace(list, here))
    if button then Select(button) end
end

-- what Enter has to click to fly there, or nil
local function PressOnFlightMap()
    if not selected or not selected:IsVisible() then return nil end
    if TaxiNodeGetType(selected:GetID()) ~= "REACHABLE" then
        Warn("You can't fly there from here.")
        return nil
    end
    return selected
end

local function ForgetFlight()
    selected = nil
    HideFlightMarker()
end

-- shared with the other KeyboardNavigator files
ns.FlightMapOpen       = FlightMapOpen
ns.FlightSelected      = function() return selected ~= nil end
ns.MoveOnFlightMap     = MoveOnFlightMap
ns.ShowOnFlightMap     = ShowOnFlightMap
ns.PressOnFlightMap    = PressOnFlightMap
ns.RefreshFlightMarker = RefreshFlightMarker
ns.HideFlightMarker    = HideFlightMarker
ns.ForgetFlight        = ForgetFlight
