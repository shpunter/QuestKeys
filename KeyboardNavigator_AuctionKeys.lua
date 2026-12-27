-- Takes the arrow keys and Enter while the auction house is open, and gives them
-- back when it closes, in combat, and while a question is open or another window
-- has the keys. While you type in one of its boxes, that box has the keys.
-- The auction house opens your bags as well. The keys start here; left and right
-- past its edge go to the window beside it, such as the bags.
-- Up past its top goes to Auction Magic's list of what you put up, if that is there.
-- In the bags Enter puts the selected item up for sale.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local AuctionOpen   = ns.AuctionOpen
local UpdateBagKeys = ns.UpdateBagKeys
local Warn          = ns.Warn

local PRESS
ns.auctioning = nil   -- kept by keys.Update

-- The pages of this window change in many ways: results arrive, auctions end,
-- the game opens another page. So the frame around the selection is simply
-- checked all the time, but only while the keys are here.
local keys = ns.NewWindowKeys("auction", {
    flag = "auctioning",
    yieldsTo = "nothing",
    bind = function(Bind) Bind("ENTER", PRESS) end,
    refresh = function() ns.RefreshAuction(false) end,
    hide = ns.HideAuctionMarker,
    lookAgain = 0.05,   -- seconds
    watchFirst = true,
})
local UpdateAuctionKeys = keys.Update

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
    keys.arrows[dir] = KeyButton("KeyNavButtonAuction" .. dir, function()
        if ns.MoveInAuction(dir) then return end
        if dir == "UP" then
            if not ns.repeating and not ns.auction.filter:IsMenuOpen() then ns.GoToWindow("posted", dir) end
        else
            ns.LeaveWindow("auction", dir)
        end
    end)
end

-- the game loads the auction house when you first visit an auctioneer
EventUtil.ContinueOnAddOnLoaded("Blizzard_AuctionHouseUI", function()
    ns.SetUpAuction()
    AuctionHouseFrame:HookScript("OnShow", function()
        UpdateAuctionKeys()
        -- next frame, when the game has cleared what you searched for last time
        C_Timer.After(0, function()
            if ns.HasKeys("auction") and not keys.inCombat then ns.StartAuction() end
        end)
    end)
    AuctionHouseFrame:HookScript("OnHide", function()
        ns.ForgetAuction()
        UpdateAuctionKeys()
        UpdateBagKeys()   -- also when the bags had the keys
    end)
end)

-- shared with the other KeyboardNavigator files
ns.UpdateAuctionKeys = UpdateAuctionKeys
ns.SellAtAuction     = SellAtAuction
