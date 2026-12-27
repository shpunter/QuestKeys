-- Takes the arrow keys while the character window is open, and Enter, Shift+Enter
-- and Delete once something is selected (until then Enter still opens chat).
-- Gives them back when it closes, in combat, and while a question, a quest, an
-- NPC's lines or another window has the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local ClickButton = ns.ClickButton

local PRESS, DELETE
local USE = "KeyNavButtonCharacterUse"
ns.viewingCharacter = nil   -- kept by keys.Update

-- Equipment changes, lists are drawn anew, the game opens another page. So the
-- frame around the selection is simply checked all the time, but only while the
-- keys are here.
local keys = ns.NewWindowKeys("character", {
    flag = "viewingCharacter",
    bind = function(Bind)
        if not ns.CharacterActive() then return end
        Bind("ENTER", PRESS)
        Bind("SHIFT-ENTER", USE)
        Bind("DELETE", DELETE)
    end,
    refresh = function() ns.RefreshCharacter(false) end,
    hide = ns.HideCharacterMarker,
    lookAgain = 0.05,   -- seconds
})
local UpdateCharacterKeys = keys.Update

local function Pressed()
    ns.CharacterPressed()
    UpdateCharacterKeys()   -- the first press also takes Enter
    if ns.viewingCharacter then ns.RefreshCharacter(true) end
end

-- Equipping may be refused to addon code, so the game's own secure buttons do the
-- clicks, and use the items you wear.
PRESS  = ClickButton("KeyNavButtonCharacterPress", ns.PressInCharacter, Pressed)
DELETE = ClickButton("KeyNavButtonCharacterDelete", ns.DeleteInCharacter, Pressed)

local use = CreateFrame("Button", USE, nil, "SecureActionButtonTemplate")
use:RegisterForClicks("AnyDown")
use:SetAttribute("useOnKeyDown", true)
use:SetAttribute("type", "item")
use:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local slot = ns.UseInCharacter()
    self:SetAttribute("item", slot and tostring(slot) or nil)
end)

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = ClickButton("KeyNavButtonCharacter" .. dir, function()
        return ns.MoveInCharacter(dir)
    end, Pressed)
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
