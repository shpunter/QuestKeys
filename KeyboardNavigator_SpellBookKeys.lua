-- Takes the arrow keys while the spellbook is open, and Enter once something is
-- selected (until then Enter still opens chat). Gives them back when it closes,
-- in combat, and while a question, a quest, an NPC's lines or another window has
-- the keys. Left and right past the edge of the page turn it; past the first or
-- last page they go to the window beside it. While you type in the search box,
-- that box has the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

local UpdateSpellBookKeys   -- below

-- Casting, switching tabs and turning pages are clicks by the game's own secure
-- button: from addon code the spells could no longer be cast. "findTarget"
-- returns the button to click, or nil.
local function ClickButton(name, findTarget, after)
    local button = CreateFrame("Button", name, nil, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown")
    button:SetAttribute("useOnKeyDown", true)
    button:SetAttribute("type", "click")
    button:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        self:SetAttribute("clickbutton", findTarget())
    end)
    button:SetScript("PostClick", function()
        if InCombatLockdown() then return end
        if after then after() end
    end)
    return name
end

local ARROWS = {}
local PRESS = ClickButton("KeyNavButtonSpellBookPress", ns.PressInSpellBook, function()
    ns.ShowSpellBook()
end)

-- Alt+Enter takes the spell to the action bars
local PICK_UP = ns.KeyButton("KeyNavButtonSpellBookPickUp", function() ns.PickUpSpell() end)

-- gives the keys out again from scratch, for whatever is open now
function UpdateSpellBookKeys()
    local hasKeys = ns.HasKeys("spellbook")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local reading = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if reading then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.SpellBookActive() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
            -- Left Alt+Enter may never reach addons (it is also the window mode
            -- shortcut), hence Ctrl+Shift+Enter as well, as in the bags.
            for _, key in ipairs({ "ALT-ENTER", "ALT-NUMPADENTER", "CTRL-SHIFT-ENTER", "CTRL-SHIFT-NUMPADENTER" }) do
                SetOverrideBindingClick(owner, true, key, PICK_UP)
            end
        end
        ns.RefreshSpellBook()
    else
        ns.HideSpellBookMarker()
    end
    if reading ~= ns.readingSpells then
        ns.readingSpells = reading
        UpdateBagKeys()
    end
end

-- An arrow; at the edge of a page the game turns it. A held key repeats only
-- within the page.
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    local name = "KeyNavButtonSpellBook" .. dir
    ARROWS[dir] = ClickButton(name, function()
        ns.StartHold(name, function()
            return (ns.MoveInSpellBook(dir, false))
        end)
        local moved, page = ns.MoveInSpellBook(dir, true)
        UpdateSpellBookKeys()   -- the first press also takes Enter
        if not moved then ns.LeaveWindow("spellbook", dir) end
        return page
    end, ns.AfterTurn)
end

ns.AddWindow("spellbook", {
    isOpen = ns.SpellBookOpen,
    frames = function() return { PlayerSpellsFrame } end,
    arrive = function(dir)
        if ns.SpellBookActive() then ns.ShowSpellBook() else ns.MoveInSpellBook(dir, false) end
    end,
})

-- the game loads the spellbook when you first open it or the talents
EventUtil.ContinueOnAddOnLoaded("Blizzard_PlayerSpells", function()
    local window = PlayerSpellsFrame.SpellBookFrame
    window:HookScript("OnShow", UpdateSpellBookKeys)
    window:HookScript("OnHide", function()
        ns.ForgetSpellBook()
        UpdateSpellBookKeys()
    end)
    -- another page or tab, a search, a spell learned
    EventRegistry:RegisterCallback("PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged", function()
        if ns.readingSpells and not inCombat then ns.SpellsChanged() end
    end, owner)

    -- While you type, the search box has all keys; its up and down go through
    -- what it suggests. Enter goes on to what was found.
    local box = window.SearchBox
    box:HookScript("OnEditFocusGained", function()
        if not window:IsVisible() or InCombatLockdown() then return end
        ns.SpellSearchFocused()
        if ns.readingSpells then
            UpdateSpellBookKeys()
        else
            ns.GoToWindow("spellbook")   -- you clicked in it
        end
    end)
    box:HookScript("OnEnterPressed", function()
        if not ns.readingSpells then return end
        C_Timer.After(0, function()   -- once the game shows what was found
            if ns.readingSpells and not inCombat then ns.SpellSearchDone() end
        end)
    end)
end)


owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateSpellBookKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateSpellBookKeys = UpdateSpellBookKeys
