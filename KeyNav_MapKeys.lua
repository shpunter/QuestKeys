-- Takes the arrow keys while the world map shows pins of your quests, and Enter
-- once one is selected (until then Enter still opens chat). Gives them back when
-- the map closes, in combat, and while a question, a quest, an NPC's lines, a
-- trainer, a vendor, the auction house or the mailbox needs the same keys.
-- Meanwhile the bag, profession and talent keys stand back.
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
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local open = WorldMapFrame and WorldMapFrame:IsVisible() and ns.HasMapPins()
    local mapping = open and not (inCombat or ns.asking or ns.questing or ns.talking
        or ns.training or ns.shopping or ns.auctioning or ns.mailing) or false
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
        ns.MoveOnMap(dir)
        UpdateMapKeys()   -- the first press also takes Enter
    end)
end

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
