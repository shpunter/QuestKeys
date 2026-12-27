-- Takes the arrow keys while the talents window is open, and Enter, Ctrl+Enter,
-- Delete and Backspace once something is selected (until then Enter still opens
-- chat). Gives them back when it closes, in combat, and while a question, a
-- quest, an NPC's lines or another window has the keys. Left and right past its
-- edge go to the window beside it. While you type in the search box, that box has
-- the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

-- The game draws the talents anew whenever they change, some time after the
-- click. So the frame around the selection is simply checked all the time, but
-- only while the keys are here.
local LOOK_AGAIN = 0.05   -- seconds
local watch = CreateFrame("Frame")
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    ns.RefreshTalents(false)
end)

-- Talents changed by addon code could stop working, so the game's own secure
-- button does the clicks.
local function ClickButton(name, findTarget)
    local button = CreateFrame("Button", name, nil, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown")
    button:SetAttribute("useOnKeyDown", true)
    button:SetAttribute("type", "click")
    button:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        self:SetAttribute("clickbutton", findTarget())
    end)
    return name
end

local ARROWS = {}
local PRESS = ClickButton("KeyNavButtonTalentPress", ns.PressInTalents)
local APPLY = ClickButton("KeyNavButtonTalentApply", ns.ApplyTalents)
-- A right click takes a point back. With Shift it would also take back all the
-- talents that need this one, so Shift+Enter is not used here.
local BACK = ClickButton("KeyNavButtonTalentBack", ns.TakeBackTalent)

-- gives the keys out again from scratch, for whatever is open now
local function UpdateTalentKeys()
    local hasKeys = ns.HasKeys("talents")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local choosing = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if choosing then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.TalentsActive() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
            SetOverrideBindingClick(owner, true, "CTRL-ENTER", APPLY)
            SetOverrideBindingClick(owner, true, "CTRL-NUMPADENTER", APPLY)
            SetOverrideBindingClick(owner, true, "DELETE", BACK, "RightButton")
            SetOverrideBindingClick(owner, true, "BACKSPACE", BACK, "RightButton")
        end
        ns.RefreshTalents(false)
    else
        ns.HideTalentMarker()
    end
    watch:SetShown(choosing)
    if choosing ~= ns.choosingTalents then
        ns.choosingTalents = choosing
        UpdateBagKeys()
    end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonTalent" .. dir, function()
        local moved = ns.MoveInTalents(dir)
        UpdateTalentKeys()   -- the first press also takes Enter
        if not moved then ns.LeaveWindow("talents", dir) end
    end)
end

ns.AddWindow("talents", {
    isOpen = ns.TalentsOpen,
    frames = function() return { PlayerSpellsFrame } end,
    arrive = function(dir)
        if ns.TalentsActive() then ns.RefreshTalents(true) else ns.MoveInTalents(dir) end
    end,
})

-- the game loads the talents window when you first open it or the spell book
EventUtil.ContinueOnAddOnLoaded("Blizzard_PlayerSpells", function()
    local window = PlayerSpellsFrame.TalentsFrame
    window:HookScript("OnShow", UpdateTalentKeys)
    window:HookScript("OnHide", function()
        ns.ForgetTalents()
        UpdateTalentKeys()
    end)
end)


owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateTalentKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateTalentKeys = UpdateTalentKeys
