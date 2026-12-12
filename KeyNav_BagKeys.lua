-- Takes the arrow keys while a bag is open, and Enter (alone, with
-- Shift or with Alt) and Delete once a slot
-- is selected (until then Enter still opens chat). Gives them back when the bags close,
-- in combat, and while a quest window, an NPC's lines, a trainer, a vendor's
-- items or the professions window need the same keys.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton      = ns.KeyButton
local AnyBagOpen     = ns.AnyBagOpen
local SelectedButton = ns.SelectedButton
local MoveSelection  = ns.MoveSelection
local RefreshMarker  = ns.RefreshMarker
local HideMarker     = ns.HideMarker
local ClearSelection = ns.ClearSelection
local Warn           = ns.Warn
local VendorOpen     = ns.VendorOpen

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

-- Enter is a right click on the selected slot: use, equip, open. At a vendor a
-- right click would sell, which is Shift+Enter's job, so there it does nothing.
-- Addon code may not use items, so the game's own secure button does the click.
local USE = "KeyNavButtonUseItem"
local use = CreateFrame("Button", USE, nil, "SecureActionButtonTemplate")
use:RegisterForClicks("AnyDown")
use:SetAttribute("useOnKeyDown", true)
use:SetAttribute("type", "click")
use:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local button = SelectedButton()
    if button and not button:HasItem() then button = nil end
    if button and VendorOpen() then
        Warn("Shift+Enter sells. Close the vendor to use items.")
        button = nil
    end
    self:SetAttribute("clickbutton", button)
end)

-- Shift+Enter, Alt+Enter or Delete sells at a vendor and offers to destroy
-- anywhere else. Left Alt+Enter may never reach addons (it is also the window
-- mode shortcut), hence the other keys.
local DROP = KeyButton("KeyNavButtonDropItem", ns.SellOrDestroy)

local ARROWS = {}

-- gives the keys out again from scratch, for whatever is open now
local function UpdateKeys()
    if InCombatLockdown() then return end
    ns.UpdateProfessionKeys()   -- they stand back for the same windows
    ClearOverrideBindings(owner)
    if not AnyBagOpen() then
        ClearSelection()
        return
    end
    if inCombat or ns.questing or ns.talking or ns.training or ns.shopping
        or ns.crafting then
        HideMarker()
        return
    end
    if ns.asking then   -- the "Destroy ...?" question has the keys
        RefreshMarker()
        return
    end
    for key, button in pairs(ARROWS) do
        SetOverrideBindingClick(owner, true, key, button)
    end
    RefreshMarker()
    if SelectedButton() then
        SetOverrideBindingClick(owner, true, "ENTER", USE, "RightButton")
        SetOverrideBindingClick(owner, true, "NUMPADENTER", USE, "RightButton")
        SetOverrideBindingClick(owner, true, "ALT-ENTER", DROP)
        SetOverrideBindingClick(owner, true, "ALT-NUMPADENTER", DROP)
        SetOverrideBindingClick(owner, true, "SHIFT-ENTER", DROP)
        SetOverrideBindingClick(owner, true, "SHIFT-NUMPADENTER", DROP)
        SetOverrideBindingClick(owner, true, "DELETE", DROP)
    end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonBag" .. dir, function()
        local moved = MoveSelection(dir)
        UpdateKeys()   -- the first press also takes Enter
        if not moved and dir == "LEFT" then ns.GoToShop() end
    end)
end

for _, frame in ipairs(ns.BAG_FRAMES) do
    frame:HookScript("OnShow", UpdateKeys)
    frame:HookScript("OnHide", UpdateKeys)
end

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:RegisterEvent("BAG_UPDATE_DELAYED")
owner:SetScript("OnEvent", function(_, event)
    if event == "BAG_UPDATE_DELAYED" then
        -- next frame, when the game has redrawn its slots
        if AnyBagOpen() then C_Timer.After(0, UpdateKeys) end
        return
    end
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateKeys()
end)

-- shared with the other KeyNav files
ns.UpdateBagKeys = UpdateKeys
