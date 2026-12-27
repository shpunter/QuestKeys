-- Takes the arrow keys while the world map shows pins of your quests or the quest
-- log beside it, and Enter once something is selected (until then Enter still
-- opens chat). Gives them back when the map closes, in combat, and while a
-- question, a quest, an NPC's lines or another window has the keys.
-- Right past the last pin goes to the quest log, left out of the log back to the
-- pins; past those the arrows go to the window beside the map.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local UpdateMapKeys   -- below

-- Enter is a click by the game's own secure button: on a pin it is our left
-- click; in the quest log the game clicks the line or button itself, so that its
-- details leave no addon data in the map's code. With Shift held the game tracks
-- the quest, as with the mouse.
local PRESS = "KeyNavButtonMapPress"
do
    local button = CreateFrame("Button", PRESS, nil, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown")
    button:SetAttribute("useOnKeyDown", true)
    button:SetAttribute("type", "click")
    button:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        local target
        if ns.InList() then
            target = ns.ListTarget()
        else
            ns.PressOnMap()
        end
        self:SetAttribute("clickbutton", target)
    end)
    button:SetScript("PostClick", function()
        if InCombatLockdown() then return end
        UpdateMapKeys()
    end)
end

-- gives the keys out again from scratch, for whatever is open now
function UpdateMapKeys()
    local hasKeys = ns.HasKeys("map")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local mapping = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if mapping and ns.InList() and not ns.HasQuestList() then
        ns.LeaveList()   -- the log was closed
    end
    if mapping then
        for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
            SetOverrideBindingClick(owner, true, dir, "KeyNavButtonMap" .. dir)
        end
        local inList = ns.InList()
        if (inList and ns.ListSelected()) or (not inList and ns.MapSelected()) then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
            if inList then
                SetOverrideBindingClick(owner, true, "SHIFT-ENTER", PRESS)
                SetOverrideBindingClick(owner, true, "SHIFT-NUMPADENTER", PRESS)
            end
        end
        if inList then
            ns.HideMapMarker()
            ns.RefreshList()
        else
            ns.HideListMarker()
            ns.RefreshMapMarker()
        end
    else
        ns.HideMapMarker()
        ns.HideListMarker()
    end
    if mapping ~= ns.mapping then
        ns.mapping = mapping
        UpdateBagKeys()
    end
end

local function ToList()
    ns.HideMapMarker()
    ns.ShowList()
end

local function ToPins()
    ns.LeaveList()
    ns.ShowOnMap()
end

-- An arrow. A key that is only held stays where it is, in the pins or the log.
local function Move(dir)
    local moved
    if ns.InList() then
        moved = ns.MoveInList(dir)
        if not moved and dir == "LEFT" and not ns.repeating and ns.HasPinsInSight() then
            ToPins()
            moved = true
        end
    elseif not ns.HasPinsInSight() then
        if ns.HasQuestList() then ToList() end
        moved = ns.InList()
    else
        moved = ns.MoveOnMap(dir)
        if not moved and dir == "RIGHT" and not ns.repeating and ns.HasQuestList() then
            ToList()
            moved = true
        end
    end
    UpdateMapKeys()   -- the first press also takes Enter
    if not moved then ns.LeaveWindow("map", dir) end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    KeyButton("KeyNavButtonMap" .. dir, function() Move(dir) end)
end

-- a map without pins and without its quest log has no use for the keys
ns.AddWindow("map", {
    isOpen = function()
        return WorldMapFrame ~= nil and WorldMapFrame:IsVisible()
            and (ns.HasMapPins() or ns.HasQuestList())
    end,
    frames = function() return { WorldMapFrame } end,
    -- from a window on the right into the log, from the left onto the map
    arrive = function(dir)
        local list = ns.HasQuestList()
        if list and (dir == "LEFT" or ns.InList() or not ns.HasPinsInSight()) then
            ToList()
        else
            ns.LeaveList()
            ns.ShowOnMap()
        end
    end,
})

EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", function()
    WorldMapFrame:HookScript("OnShow", UpdateMapKeys)
    WorldMapFrame:HookScript("OnHide", function()
        ns.ForgetMap()
        ns.ForgetList()
        UpdateMapKeys()
    end)
    -- The game draws the quest pins anew for every map and quest log change. Their
    -- provider is known by its function; calling it fails on some other providers.
    for provider in pairs(WorldMapFrame.dataProviders) do
        if provider.GetPinTemplate == QuestDataProviderMixin.GetPinTemplate then
            hooksecurefunc(provider, "RefreshAllData", UpdateMapKeys)
        end
    end
    -- the quest log: shown or hidden beside the map, its lines drawn anew, a
    -- quest's details opened or closed
    if QuestMapFrame then
        QuestMapFrame:HookScript("OnShow", UpdateMapKeys)
        QuestMapFrame:HookScript("OnHide", UpdateMapKeys)
        hooksecurefunc("QuestLogQuests_Update", function()
            if WorldMapFrame:IsVisible() then UpdateMapKeys() end
        end)
        local details = QuestMapFrame.DetailsFrame
        local function Changed()
            if InCombatLockdown() then return end
            ns.DetailsChanged()
            UpdateMapKeys()
        end
        details:HookScript("OnShow", Changed)
        details:HookScript("OnHide", Changed)
    end
end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateMapKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateMapKeys = UpdateMapKeys
