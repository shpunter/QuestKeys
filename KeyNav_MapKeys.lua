-- Takes the arrow keys while the world map shows pins of your quests, and Enter
-- once one is selected (until then Enter still opens chat). Gives them back when
-- the map closes, in combat, and while a question, a quest, an NPC's lines or
-- another window has the keys. Left and right past the last pin go to the window
-- beside the map.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local ARROWS = {}
local PRESS = KeyButton("KeyNavButtonMapPress", ns.PressOnMap)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateMapKeys()
    local hasKeys = ns.HasKeys("map")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local mapping = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if mapping then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.MapSelected() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
        end
        ns.RefreshMapMarker()
    else
        ns.HideMapMarker()
    end
    if mapping ~= ns.mapping then
        ns.mapping = mapping
        UpdateBagKeys()
    end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonMap" .. dir, function()
        local moved = ns.MoveOnMap(dir)
        UpdateMapKeys()   -- the first press also takes Enter
        if not moved then ns.LeaveWindow("map", dir) end
    end)
end

-- a map without pins has no use for the keys
ns.AddWindow("map", {
    isOpen = function()
        return WorldMapFrame ~= nil and WorldMapFrame:IsVisible() and ns.HasMapPins()
    end,
    frames = function() return { WorldMapFrame } end,
    arrive = ns.ShowOnMap,
})

EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", function()
    WorldMapFrame:HookScript("OnShow", UpdateMapKeys)
    WorldMapFrame:HookScript("OnHide", function()
        ns.ForgetMap()
        UpdateMapKeys()
    end)
    -- The game draws the quest pins anew for every map and quest log change. Their
    -- provider is known by its function; calling it fails on some other providers.
    for provider in pairs(WorldMapFrame.dataProviders) do
        if provider.GetPinTemplate == QuestDataProviderMixin.GetPinTemplate then
            hooksecurefunc(provider, "RefreshAllData", UpdateMapKeys)
        end
    end
end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateMapKeys()
end)

-- shared with the other KeyNav files
ns.UpdateMapKeys = UpdateMapKeys
