-- Taking the keys for a window and giving them back, the same for every window:
-- it has them while it is the one Windows.lua says has the keys, but not in combat,
-- and not while something that comes before it is open.
-- Your saved key bindings never change.
local ADDON, ns = ...

-- The windows are updated in this order.
local ORDER = {
    "trainer", "shop", "auction", "posted", "hunter", "mail", "bank", "map", "flight", "talents", "spellbook",
    "actionbars", "groups", "finder", "bossnav", "professions", "character",
}
local updates = {}   -- name -> the function that gives out that window's keys

-- What makes a window let go of the keys ("yieldsTo"). With "nothing" the window
-- stays the one with the keys, and only its keys are gone while a question is open.
local YIELDS = {
    all      = function() return ns.asking or ns.questing or ns.talking end,
    question = function() return ns.asking end,
    nothing  = function() return false end,
}

-- Calls "look" again and again while the frame it returns is shown.
local function NewWatch(seconds, look)
    local watch = CreateFrame("Frame")
    watch:Hide()
    local waited = 0
    watch:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited < seconds then return end
        waited = 0
        look()
    end)
    return watch
end

-- Sets up the keys of the window with this name in Windows.lua. "info" has:
--   flag        ns[flag] tells the other files whether the window has the keys now
--   bind        points keys at our buttons, with the function it is given; the arrow
--               keys are done already
--   refresh     shows the selection
--   hide        hides it, when the keys are not here
--   yieldsTo    see YIELDS; "all" when left out
--   lookAgain   seconds between two calls of "look", for a window that changes by
--               itself; only while the keys are here
--   look        "refresh" when left out
--   watchFirst  whether that starts and ends before refresh and hide, not after
--   onCombat    called when combat starts and ends, instead of Update
-- Returns a table with:
--   arrows      to be filled: arrow key -> name of our button
--   inCombat    also true just before the game locks the keys
--   Update      gives the keys out again from scratch, for whatever is open now
function ns.NewWindowKeys(name, info)
    local keys = { arrows = {}, inCombat = InCombatLockdown() }
    local owner = CreateFrame("Frame")
    local watch = info.lookAgain and NewWatch(info.lookAgain, info.look or info.refresh)
    local Yields = YIELDS[info.yieldsTo or "all"]

    -- Enter always means both of them. "..." is the mouse button to click with.
    local function Bind(key, button, ...)
        SetOverrideBindingClick(owner, true, key, button, ...)
        if key:find("ENTER$") then
            SetOverrideBindingClick(owner, true, (key:gsub("ENTER$", "NUMPADENTER")), button, ...)
        end
    end

    function keys.Update()
        local hasKeys = ns.HasKeys(name)   -- also in combat, to know what opened last
        if InCombatLockdown() then return end
        ClearOverrideBindings(owner)
        local here = hasKeys and not (keys.inCombat or Yields())
        if here and not ns.asking then
            for key, button in pairs(keys.arrows) do Bind(key, button) end
            info.bind(Bind)
        end
        if watch and info.watchFirst then watch:SetShown(here) end
        if here then
            if info.refresh then info.refresh() end
        else
            info.hide()
        end
        if watch and not info.watchFirst then watch:SetShown(here) end
        if info.flag and here ~= ns[info.flag] then
            ns[info.flag] = here
            ns.UpdateBagKeys()
        end
    end

    owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
    owner:RegisterEvent("PLAYER_REGEN_ENABLED")
    owner:SetScript("OnEvent", function(_, event)
        keys.inCombat = event == "PLAYER_REGEN_DISABLED"
        if info.onCombat then info.onCombat() else keys.Update() end
    end)

    updates[name] = keys.Update
    return keys
end

-- gives the keys of all these windows out again; only one of them has the keys
function ns.UpdateWindowKeys()
    for _, name in ipairs(ORDER) do updates[name]() end
end
