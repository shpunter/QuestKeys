-- Takes the arrow keys and Enter while a mailbox is open, and gives them back when
-- it closes, in combat, and while a question is open or another window has the
-- keys. While you type in one of its boxes, that box has the keys.
-- The mailbox opens your bags as well. The keys start here; left and right past
-- its edge go to the window beside it, such as the bags.
-- In the bags Enter puts the selected item into the letter you are writing.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local MailOpen      = ns.MailOpen
local UpdateBagKeys = ns.UpdateBagKeys
local Warn          = ns.Warn

local PRESS
ns.mailing = nil   -- kept by keys.Update

-- Letters arrive and go, and what you take out disappears a moment later. So the
-- frame around the selection is simply checked all the time, but only while the
-- keys are here.
local keys = ns.NewWindowKeys("mail", {
    flag = "mailing",
    yieldsTo = "nothing",
    bind = function(Bind)
        Bind("ENTER", PRESS)
        Bind("SHIFT-ENTER", PRESS)
    end,
    refresh = function() ns.RefreshMail(false) end,
    hide = ns.HideMailMarker,
    lookAgain = 0.05,   -- seconds
    watchFirst = true,
})
local UpdateMailKeys = keys.Update

ns.AddWindow("mail", {
    isOpen = MailOpen,
    frames = function() return { MailFrame } end,
    arrive = function() ns.RefreshMail(true) end,
})

PRESS = KeyButton("KeyNavButtonMailPress", function()
    if ns.PressInMail() and not ns.GoToWindow("bags") then Warn("Open your bags first.") end
end)
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    keys.arrows[dir] = KeyButton("KeyNavButtonMail" .. dir, function()
        if not ns.MoveInMail(dir) then ns.LeaveWindow("mail", dir) end
    end)
end

MailFrame:HookScript("OnShow", UpdateMailKeys)
MailFrame:HookScript("OnHide", function()
    ns.ForgetMail()
    UpdateMailKeys()
    UpdateBagKeys()   -- also when the bags had the keys
end)

-- shared with the other KeyboardNavigator files
ns.UpdateMailKeys = UpdateMailKeys
