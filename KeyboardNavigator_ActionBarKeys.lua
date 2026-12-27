-- Takes the arrow keys, Enter and Backspace while a spell from the spellbook is
-- being put on the action bars. Gives them back once that is done, in combat, and
-- while a question, a quest or an NPC's lines have the keys.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton = ns.KeyButton

local PRESS = KeyButton("KeyNavButtonBarsPress", ns.PressInBars)
local DROP  = KeyButton("KeyNavButtonBarsDrop", ns.DropFromCursor)

local keys
keys = ns.NewWindowKeys("actionbars", {
    bind = function(Bind)
        Bind("ENTER", PRESS)
        Bind("BACKSPACE", DROP)
    end,
    refresh = function() ns.ShowBars() end,
    hide = ns.HideBarMarker,
    onCombat = function()
        if keys.inCombat and ns.BarsPlacing() then
            ns.StopPlacing()   -- the bars can't be changed in combat
        else
            keys.Update()
        end
    end,
})

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonBars" .. dir, function()
        ns.MoveInBars(dir)
    end)
end

ns.AddWindow("actionbars", {
    isOpen = ns.BarsPlacing,
    frames = function() return {} end,   -- never beside another window
    arrive = function() ns.ShowBars() end,
})

local changes = CreateFrame("Frame")
changes:RegisterEvent("CURSOR_CHANGED")
changes:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
changes:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
changes:SetScript("OnEvent", function(_, event)
    if event == "CURSOR_CHANGED" then
        ns.BarsCursorChanged()
    elseif ns.BarsPlacing() and not keys.inCombat and ns.HasKeys("actionbars") then
        ns.ShowBars()
    end
end)
