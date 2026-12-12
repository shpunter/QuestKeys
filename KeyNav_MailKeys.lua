-- Takes the arrow keys and Enter while a mailbox is open, and gives them back when
-- it closes, in combat, and while a question is open. While you type in one of
-- its boxes, that box has the keys.
-- The mailbox opens your bags as well, so the two share the keys: they start
-- here, right past its edge goes to the bags, left past theirs comes back.
-- In the bags Enter puts the selected item into the letter you are writing.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local AnyBagOpen    = ns.AnyBagOpen
local MailOpen      = ns.MailOpen
local UpdateBagKeys = ns.UpdateBagKeys
local Warn          = ns.Warn

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
local inBags = false   -- whether the keys went over to the bags

-- Letters arrive and go, and what you take out disappears a moment later. So the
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
    ns.RefreshMail(false)
end)

local ARROWS = {}
local PRESS

-- gives the keys out again from scratch, for whatever is open now
local function UpdateMailKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if not AnyBagOpen() then inBags = false end
    local mailing = MailOpen() and not inBags and not inCombat
    if mailing and not ns.asking then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        for _, key in ipairs({ "ENTER", "NUMPADENTER", "SHIFT-ENTER", "SHIFT-NUMPADENTER" }) do
            SetOverrideBindingClick(owner, true, key, PRESS)
        end
    end
    watch:SetShown(mailing)
    if mailing then
        ns.RefreshMail(false)
    else
        ns.HideMailMarker()
    end
    if mailing ~= ns.mailing then
        ns.mailing = mailing
        UpdateBagKeys()
    end
end

local function GoToBags()
    if not AnyBagOpen() then
        Warn("Open your bags first.")
        return
    end
    inBags = true
    UpdateMailKeys()
    ns.ShowSelection()
    UpdateBagKeys()   -- a slot is selected now, so this also takes Enter
end

-- from the bags back to the mailbox, if it is open
local function GoToMail()
    if not MailOpen() then return end
    inBags = false
    UpdateMailKeys()
    ns.RefreshMail(true)
end

PRESS = KeyButton("KeyNavButtonMailPress", function()
    if ns.PressInMail() then GoToBags() end
end)
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonMail" .. dir, function()
        if not ns.MoveInMail(dir) and dir == "RIGHT" and AnyBagOpen() then GoToBags() end
    end)
end

MailFrame:HookScript("OnShow", UpdateMailKeys)
MailFrame:HookScript("OnHide", function()
    inBags = false
    ns.ForgetMail()
    UpdateMailKeys()
    UpdateBagKeys()   -- also when the bags had the keys
end)
-- closing the bags hands the keys back to the mailbox
for _, frame in ipairs(ns.BAG_FRAMES) do
    frame:HookScript("OnHide", UpdateMailKeys)
end

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateMailKeys()
end)

-- shared with the other KeyNav files
ns.UpdateMailKeys = UpdateMailKeys
ns.GoToMail       = GoToMail
