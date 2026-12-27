-- Takes the arrow keys while a bag is open, and Enter (alone, with
-- Shift, Alt or Ctrl), Delete and Backspace once a slot
-- is selected (until then Enter still opens chat). Gives them back when the bags close,
-- in combat, and while a quest window, an NPC's lines or another window has the
-- keys. Left and right past the edge go to the window beside the bags.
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
-- At the auction house it puts the item up for sale, and into the letter you are
-- writing at a mailbox. At the bank it goes into the bank, or a bag into the bank's
-- bag slot you chose for it.
-- Addon code may not use items, so the game's own secure button does the click.
local USE = "KeyNavButtonUseItem"
local use = CreateFrame("Button", USE, nil, "SecureActionButtonTemplate")
use:RegisterForClicks("AnyDown")
use:SetAttribute("useOnKeyDown", true)
use:SetAttribute("type", "click")
use:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local button = SelectedButton()
    if button and button.bagAction then   -- a Bag addon button, such as "Disenchant all"
        self:SetAttribute("clickbutton", button)
        return
    end
    if button and not button:HasItem() then button = nil end
    -- a spell that waits for an item, such as Disenchant from the spellbook
    if button and SpellIsTargeting() and ns.Protected(button:GetBagID(), button:GetID()) then
        button = nil
    end
    if button and VendorOpen() then
        Warn("Shift+Enter sells. Close the vendor to use items.")
        button = nil
    end
    if button and ns.AuctionOpen() then
        ns.SellAtAuction(button)
        button = nil
    end
    if button and ns.SendPageOpen() then
        ns.AttachToMail(button)
        button = nil
    end
    if button and ns.PlaceBankBag(button) then button = nil end
    self:SetAttribute("clickbutton", button)
end)

-- Shift+Enter or Delete sells at a vendor or the auction house and offers to
-- destroy anywhere else. So does Alt+Enter when the Bag addon is not there.
local DROP = KeyButton("KeyNavButtonDropItem", ns.SellOrDestroy)

-- Ctrl+Enter disenchants. Casting is also left to the game's own secure button:
-- it casts the spell and then, only if that waits for an item, gives it this one.
local DISENCHANT = "KeyNavButtonDisenchantItem"
local disenchant = CreateFrame("Button", DISENCHANT, nil, "SecureActionButtonTemplate")
disenchant:RegisterForClicks("AnyDown")
disenchant:SetAttribute("useOnKeyDown", true)
disenchant:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local spell, bag, slot = ns.ItemToDisenchant()
    self:SetAttribute("type", spell and "spell" or nil)
    self:SetAttribute("spell", spell)
    self:SetAttribute("target-bag", bag)
    self:SetAttribute("target-slot", slot)
end)
disenchant:SetScript("PostClick", function(self)
    if self:GetAttribute("type") and SpellIsTargeting() then
        Warn("Disenchant is still on your cursor. Escape puts it away.")
    end
end)

-- Alt+Enter marks the item as trash and Backspace as protected; the same key again
-- removes the mark. The Bag addon keeps the marks. Left Alt+Enter may never reach addons (it is also the window mode
-- shortcut), hence Ctrl+Shift+Enter as well.
local TRASH = KeyButton("KeyNavButtonTrashItem", function()
    ns.MarkSelected(BagTrash_ToggleTrash)
end)
local PROTECT = KeyButton("KeyNavButtonProtectItem", function()
    ns.MarkSelected(BagTrash_ToggleProtected)
end)

local ARROWS = {}

-- gives the keys out again from scratch, for whatever is open now
local function UpdateKeys()
    local hasKeys = ns.HasKeys("bags")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ns.UpdateTrainerKeys()   -- only one of these windows has the keys
    ns.UpdateMerchantKeys()
    ns.UpdateAuctionKeys()
    ns.UpdateMailKeys()
    ns.UpdateBankKeys()
    ns.UpdateMapKeys()
    ns.UpdateFlightKeys()
    ns.UpdateTalentKeys()
    ns.UpdateSpellBookKeys()
    ns.UpdateActionBarKeys()
    ns.UpdateGroupKeys()
    ns.UpdateFinderKeys()
    ns.UpdateBossNavKeys()
    ns.UpdateProfessionKeys()
    ns.UpdateCharacterKeys()
    ClearOverrideBindings(owner)
    if not AnyBagOpen() then
        ClearSelection()
        return
    end
    if not hasKeys or inCombat or ns.questing or ns.talking then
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
    local selected = SelectedButton()
    if selected and selected.bagAction then
        -- a Bag addon button, such as "Disenchant all": Enter presses it, the
        -- other keys are for items
        SetOverrideBindingClick(owner, true, "ENTER", selected:GetName(), "LeftButton")
        SetOverrideBindingClick(owner, true, "NUMPADENTER", selected:GetName(), "LeftButton")
    elseif selected then
        SetOverrideBindingClick(owner, true, "ENTER", USE, "RightButton")
        SetOverrideBindingClick(owner, true, "NUMPADENTER", USE, "RightButton")
        local altEnter = BagTrash_ToggleTrash and TRASH or DROP
        SetOverrideBindingClick(owner, true, "ALT-ENTER", altEnter)
        SetOverrideBindingClick(owner, true, "ALT-NUMPADENTER", altEnter)
        SetOverrideBindingClick(owner, true, "SHIFT-ENTER", DROP)
        SetOverrideBindingClick(owner, true, "SHIFT-NUMPADENTER", DROP)
        SetOverrideBindingClick(owner, true, "DELETE", DROP)
        SetOverrideBindingClick(owner, true, "CTRL-ENTER", DISENCHANT)
        SetOverrideBindingClick(owner, true, "CTRL-NUMPADENTER", DISENCHANT)
        if BagTrash_ToggleTrash then
            SetOverrideBindingClick(owner, true, "BACKSPACE", PROTECT)
            SetOverrideBindingClick(owner, true, "CTRL-SHIFT-ENTER", TRASH)
            SetOverrideBindingClick(owner, true, "CTRL-SHIFT-NUMPADENTER", TRASH)
        end
    end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonBag" .. dir, function()
        local moved = MoveSelection(dir)
        UpdateKeys()   -- the first press also takes Enter
        if not moved then ns.LeaveWindow("bags", dir) end
    end)
end

ns.AddWindow("bags", {
    quiet = true,
    isOpen = AnyBagOpen,
    frames = function() return ns.BAG_FRAMES end,
    arrive = ns.ShowSelection,
})

for _, frame in ipairs(ns.BAG_FRAMES) do
    frame:HookScript("OnShow", UpdateKeys)
    frame:HookScript("OnHide", UpdateKeys)
end

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:RegisterEvent("BAG_UPDATE_DELAYED")
owner:SetScript("OnEvent", function(_, event)
    if event == "BAG_UPDATE_DELAYED" then
        -- next frame, when the game has redrawn its slots and the Bag addon has
        -- put them in its windows (it loads first, so its own wait ends first)
        if AnyBagOpen() then
            C_Timer.After(0, function()
                ns.KeepWindow()
                UpdateKeys()
            end)
        end
        return
    end
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateBagKeys = UpdateKeys
