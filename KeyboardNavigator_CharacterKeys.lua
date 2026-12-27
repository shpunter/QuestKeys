-- Takes the arrow keys while the character window is open, and Enter, Shift+Enter
-- and Delete once something is selected (until then Enter still opens chat).
-- Gives them back when it closes, in combat, and while a question, a quest, an
-- NPC's lines or another window has the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local ClickButton   = ns.ClickButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

-- Equipment changes, lists are drawn anew, the game opens another page. So the
-- frame around the selection is simply checked all the time, but only while the
-- keys are here.
local LOOK_AGAIN = 0.05   -- seconds
local watch = CreateFrame("Frame")
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    ns.RefreshCharacter(false)
end)

local UpdateCharacterKeys

local function Pressed()
    ns.CharacterPressed()
    UpdateCharacterKeys()   -- the first press also takes Enter
    if ns.viewingCharacter then ns.RefreshCharacter(true) end
end

-- Equipping may be refused to addon code, so the game's own secure buttons do the
-- clicks, and use the items you wear.
local PRESS  = ClickButton("KeyNavButtonCharacterPress", ns.PressInCharacter, Pressed)
local DELETE = ClickButton("KeyNavButtonCharacterDelete", ns.DeleteInCharacter, Pressed)

local USE = "KeyNavButtonCharacterUse"
local use = CreateFrame("Button", USE, nil, "SecureActionButtonTemplate")
use:RegisterForClicks("AnyDown")
use:SetAttribute("useOnKeyDown", true)
use:SetAttribute("type", "item")
use:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local slot = ns.UseInCharacter()
    self:SetAttribute("item", slot and tostring(slot) or nil)
end)

local ARROWS = {}
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = ClickButton("KeyNavButtonCharacter" .. dir, function()
        return ns.MoveInCharacter(dir)
    end, Pressed)
end

-- gives the keys out again from scratch, for whatever is open now
function UpdateCharacterKeys()
    local hasKeys = ns.HasKeys("character")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local viewing = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if viewing then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.CharacterActive() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
            SetOverrideBindingClick(owner, true, "SHIFT-ENTER", USE)
            SetOverrideBindingClick(owner, true, "SHIFT-NUMPADENTER", USE)
            SetOverrideBindingClick(owner, true, "DELETE", DELETE)
        end
        ns.RefreshCharacter(false)
    else
        ns.HideCharacterMarker()
    end
    watch:SetShown(viewing)
    if viewing ~= ns.viewingCharacter then
        ns.viewingCharacter = viewing
        UpdateBagKeys()
    end
end

ns.AddWindow("character", {
    isOpen = ns.CharacterOpen,
    frames = function() return { CharacterFrame } end,
    arrive = function(dir)
        if not ns.CharacterActive() then ns.MoveInCharacter(dir) end
        ns.RefreshCharacter(true)
    end,
})

CharacterFrame:HookScript("OnShow", UpdateCharacterKeys)
CharacterFrame:HookScript("OnHide", function()
    ns.ForgetCharacter()
    UpdateCharacterKeys()
end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateCharacterKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateCharacterKeys = UpdateCharacterKeys
