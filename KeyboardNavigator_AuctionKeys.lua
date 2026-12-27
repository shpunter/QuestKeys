-- Takes the arrow keys and Enter while the auction house is open, and gives them
-- back when it closes, in combat, and while a question is open or another window
-- has the keys. While you type in one of its boxes, that box has the keys.
-- The auction house opens your bags as well. The keys start here; left and right
-- past its edge go to the window beside it, such as the bags.
-- In the bags Enter puts the selected item up for sale.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local AuctionOpen   = ns.AuctionOpen
local UpdateBagKeys = ns.UpdateBagKeys
local Warn          = ns.Warn

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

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
    local hasKeys = ns.HasKeys("auction")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local auctioning = hasKeys and not inCombat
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

ns.AddWindow("auction", {
    isOpen = AuctionOpen,
    frames = function() return { AuctionHouseFrame } end,
    arrive = function() ns.RefreshAuction(true) end,
})

-- from the bags: puts the item in a slot up for sale and goes on with its price
local function SellAtAuction(button)
    if ns.Protected(button:GetBagID(), button:GetID()) then return end
    if ns.PutUpForSale(button) then ns.GoToWindow("auction") end
end

PRESS = KeyButton("KeyNavButtonAuctionPress", function()
    if ns.PressInAuction() and not ns.GoToWindow("bags") then Warn("Open your bags first.") end
end)
for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonAuction" .. dir, function()
        if not ns.MoveInAuction(dir) then ns.LeaveWindow("auction", dir) end
    end)
end

-- the game loads the auction house when you first visit an auctioneer
EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", function()
    ns.SetUpAuction()
    AuctionHouseFrame:HookScript("OnShow", function()
        UpdateAuctionKeys()
        -- next frame, when the game has cleared what you searched for last time
        C_Timer.After(0, function()
            if ns.HasKeys("auction") and not inCombat then ns.StartAuction() end
        end)
    end)
    AuctionHouseFrame:HookScript("OnHide", function()
        ns.ForgetAuction()
        UpdateAuctionKeys()
        UpdateBagKeys()   -- also when the bags had the keys
    end)
end)

owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateAuctionKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateAuctionKeys = UpdateAuctionKeys
ns.SellAtAuction     = SellAtAuction
