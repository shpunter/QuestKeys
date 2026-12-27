-- Takes the arrow keys while a flight master's map is open, and Enter once a place
-- is selected (until then Enter still opens chat): Enter flies there. Gives them
-- back when the map closes, in combat, and while a question, a quest, an NPC's
-- lines or another window has the keys. Left and right past the last place go to the
-- window beside the map.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton

-- Taking a flight is left to the game's own secure button, in case it is refused to
-- addon code.
local PRESS = ns.ClickButton("KeyNavButtonFlightPress", ns.PressOnFlightMap, function() end)

local keys = ns.NewWindowKeys("flight", {
    flag = "flying",
    bind = function(Bind)
        if ns.FlightSelected() then Bind("ENTER", PRESS) end
    end,
    refresh = function() ns.RefreshFlightMarker() end,
    hide = ns.HideFlightMarker,
})
local UpdateFlightKeys = keys.Update

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonFlight" .. dir, function()
        local moved = ns.MoveOnFlightMap(dir)
        UpdateFlightKeys()   -- the first press also takes Enter
        if not moved then ns.LeaveWindow("flight", dir) end
    end)
end

ns.AddWindow("flight", {
    isOpen = ns.FlightMapOpen,
    frames = function() return { TaxiFrame } end,
    arrive = ns.ShowOnFlightMap,
})

TaxiFrame:HookScript("OnShow", UpdateFlightKeys)
TaxiFrame:HookScript("OnHide", function()
    ns.ForgetFlight()
    UpdateFlightKeys()
end)
