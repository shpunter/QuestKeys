-- Takes the arrow keys while the Looking For Group window is open, and Enter and
-- Shift+Enter once something is selected (until then Enter still opens chat).
-- Gives them back when it closes, in combat, and while a question, a quest, an
-- NPC's lines or another window has the keys. While you type in one of its boxes,
-- that box has the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

-- Results arrive, groups disappear, the game opens another page. So the frame
-- around the selection is simply checked all the time, but only while the keys
-- are here.
local LOOK_AGAIN = 0.05   -- seconds
local watch = CreateFrame("Frame")
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    ns.RefreshGroups(false)
end)

local UpdateGroupKeys

-- Listing yourself, searching and whispering may be refused to addon code, so the
-- game's own secure button does the clicks.
local function ClickButton(name, findTarget, after)
    local button = CreateFrame("Button", name, nil, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown")
    button:SetAttribute("useOnKeyDown", true)
    button:SetAttribute("type", "click")
    -- for a held arrow key; what needs the game's click waits for a real press
    local function Again()
        if findTarget("LeftButton") then return false end
        after()
    end
    button:SetScript("PreClick", function(self, mouseButton)
        if InCombatLockdown() then return end
        ns.StartHold(name, Again)
        self:SetAttribute("clickbutton", findTarget(mouseButton))
    end)
    button:SetScript("PostClick", function()
        if not InCombatLockdown() then after() end
    end)
    return name
end

-- a right click on a player opens the game's menu for them
local PRESS = ClickButton("KeyNavButtonGroupPress", function(mouseButton)
    return ns.PressInGroups(mouseButton == "RightButton")
end, ns.GroupsPressed)

local ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = ClickButton("KeyNavButtonGroup" .. dir, function()
        return ns.MoveInGroups(dir)
    end, function()
        ns.GroupsMoved()
        UpdateGroupKeys()   -- the first press also takes Enter
        if ns.grouping then ns.RefreshGroups(true) end
    end)
end

ns.AddWindow("groups", {
    isOpen = ns.GroupsOpen,
    frames = function() return { LFGParentFrame } end,
    arrive = function(dir)
        if not ns.GroupsActive() then ns.MoveInGroups(dir) end
        ns.RefreshGroups(true)
    end,
})

-- gives the keys out again from scratch, for whatever is open now
function UpdateGroupKeys()
    local hasKeys = ns.HasKeys("groups")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local grouping = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if grouping then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.GroupsActive() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
            SetOverrideBindingClick(owner, true, "SHIFT-ENTER", PRESS, "RightButton")
            SetOverrideBindingClick(owner, true, "SHIFT-NUMPADENTER", PRESS, "RightButton")
        end
        ns.RefreshGroups(false)
    else
        ns.HideGroupMarker()
    end
    watch:SetShown(grouping)
    if grouping ~= ns.grouping then
        ns.grouping = grouping
        UpdateBagKeys()
    end
end

-- the game loads this window when you first open it
EventUtil.ContinueOnAddOnLoaded("Blizzard_GroupFinder_VanillaStyle", function()
    ns.SetUpGroups()
    LFGParentFrame:HookScript("OnShow", UpdateGroupKeys)
    LFGParentFrame:HookScript("OnHide", function()
        ns.ForgetGroups()
        UpdateGroupKeys()
    end)
end)


owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateGroupKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateGroupKeys = UpdateGroupKeys
ns.ClickButton     = ClickButton
