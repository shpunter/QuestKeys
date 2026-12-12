-- Takes the arrow keys and Enter while the auction house is open, and gives them
-- back when it closes, in combat, and while a question is open. While you type in
-- one of its boxes, that box has the keys.
-- The auction house opens your bags as well, so the two share the keys: they
-- start here, right past its edge goes to the bags, left past theirs comes back.
-- In the bags Enter puts the selected item up for sale.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local AnyBagOpen    = ns.AnyBagOpen
local AuctionOpen   = ns.AuctionOpen
local UpdateBagKeys = ns.UpdateBagKeys
local Warn          = ns.Warn

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()
local inBags = false   -- whether the keys went over to the bags

-- The pages of this window change in many ways: results arrive, auctions end,
-- the game opens another page. So the frame around the selection is simply
-- checked all the time, but only while the keys are here.
local LOOK_AGAIN = 0.05   -- seconds
local watch = CreateFrame("Frame")
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < LOOK_AGAIN then return end
    waited = 0
    ns.RefreshAuction(false)
end)

local ARROWS = {}
local PRESS

-- gives the keys out again from scratch, for whatever is open now
local function UpdateAuctionKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    if not AnyBagOpen() then inBags = false end
    local auctioning = AuctionOpen() and not inBags and not inCombat
    if auctioning and not ns.asking then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        SetOverrideBindingClick(owner, true, "ENTER", PRESS)
        SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
    end
    watch:SetShown(auctioning)
    if auctioning then
        ns.RefreshAuction(false)
    else
        ns.HideAuctionMarker()
    end
    if auctioning ~= ns.auctioning then
        ns.auctioning = auctioning
        UpdateBagKeys()
    end
end

local function GoToBags()
    if not AnyBagOpen() then
        Warn("Open your bags first.")
        return
    end
    inBags = true
    UpdateAuctionKeys()
    ns.ShowSelection()
    UpdateBagKeys()   -- a slot is selected now, so this also takes Enter
end

-- from the bags back to the auction house, if it is open
local function GoToAuction()
    if not AuctionOpen() then return end
    inBags = false
    UpdateAuctionKeys()
    ns.RefreshAuction(true)
end

-- from the bags: puts the item in a slot up for sale and goes on with its price
local function SellAtAuction(button)
    if ns.PutUpForSale(button) then GoToAuction() end
end

PRESS = KeyButton("KeyNavButtonAuctionPress", function()
    if ns.PressInAuction() then GoToBags() end
end)
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonAuction" .. dir, function()
        if not ns.MoveInAuction(dir) and dir == "RIGHT" and AnyBagOpen() then GoToBags() end
    end)
end

-- the game loads the auction house when you first visit an auctioneer
EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", function()
    ns.SetUpAuction()
    AuctionHouseFrame:HookScript("OnShow", function()
        UpdateAuctionKeys()
        -- next frame, when the game has cleared what you searched for last time
        C_Timer.After(0, function()
            if AuctionOpen() and not inBags and not inCombat then ns.StartAuction() end
        end)
    end)
    AuctionHouseFrame:HookScript("OnHide", function()
        inBags = false
        ns.ForgetAuction()
        UpdateAuctionKeys()
        UpdateBagKeys()   -- also when the bags had the keys
    end)
end)
-- closing the bags hands the keys back to the auction house
for _, frame in ipairs(ns.BAG_FRAMES) do
    frame:HookScript("OnHide", UpdateAuctionKeys)
end

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateAuctionKeys()
end)

-- shared with the other KeyNav files
ns.UpdateAuctionKeys = UpdateAuctionKeys
ns.GoToAuction       = GoToAuction
ns.SellAtAuction     = SellAtAuction
