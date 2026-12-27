-- Takes the arrow keys while the spellbook is open, and Enter once something is
-- selected (until then Enter still opens chat). Gives them back when it closes,
-- in combat, and while a question, a quest, an NPC's lines or another window has
-- the keys. Left and right past the edge of the page turn it; past the first or
-- last page they go to the window beside it. While you type in the search box,
-- that box has the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local SecureClick = ns.SecureClick

-- Casting, switching tabs and turning pages are clicks by the game's own secure
-- button: from addon code the spells could no longer be cast.
local PRESS = SecureClick("KeyNavButtonSpellBookPress", ns.PressInSpellBook, function()
    ns.ShowSpellBook()
end)

-- Alt+Enter takes the spell to the action bars
local PICK_UP = ns.KeyButton("KeyNavButtonSpellBookPickUp", function() ns.PickUpSpell() end)

ns.readingSpells = nil   -- kept by keys.Update
local keys = ns.NewWindowKeys("spellbook", {
    flag = "readingSpells",
    bind = function(Bind)
        if not ns.SpellBookActive() then return end
        Bind("ENTER", PRESS)
        -- Left Alt+Enter may never reach addons (it is also the window mode
        -- shortcut), hence Ctrl+Shift+Enter as well, as in the bags.
        Bind("ALT-ENTER", PICK_UP)
        Bind("CTRL-SHIFT-ENTER", PICK_UP)
    end,
    refresh = function() ns.RefreshSpellBook() end,
    hide = ns.HideSpellBookMarker,
})
local UpdateSpellBookKeys = keys.Update

-- An arrow; at the edge of a page the game turns it. A held key repeats only
-- within the page.
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    local name = "KeyNavButtonSpellBook" .. dir
    keys.arrows[dir] = SecureClick(name, function()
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
        if ns.readingSpells and not keys.inCombat then ns.SpellsChanged() end
    end, keys)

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
            if ns.readingSpells and not keys.inCombat then ns.SpellSearchDone() end
        end)
    end)
end)
