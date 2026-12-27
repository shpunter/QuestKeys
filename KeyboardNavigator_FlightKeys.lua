-- Takes the arrow keys while a flight master's map is open, and Enter once a place
-- is selected (until then Enter still opens chat): Enter flies there. Gives them
-- back when the map closes, in combat, and while a question, a quest, an NPC's
-- lines or another window has the keys. Left and right past the last place go to the
-- window beside the map.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local ARROWS = {}

-- Taking a flight is left to the game's own secure button, in case it is refused to
-- addon code.
local PRESS = ns.ClickButton("KeyNavButtonFlightPress", ns.PressOnFlightMap, function() end)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateFlightKeys()
    local hasKeys = ns.HasKeys("flight")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local flying = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if flying then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.FlightSelected() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
        end
        ns.RefreshFlightMarker()
    else
        ns.HideFlightMarker()
    end
    if flying ~= ns.flying then
        ns.flying = flying
        UpdateBagKeys()
    end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonFlight" .. dir, function()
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

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateFlightKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateFlightKeys = UpdateFlightKeys
