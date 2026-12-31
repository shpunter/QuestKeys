-- The groups the game found, in the Looking For Group window: what it keeps secret
-- about them during a boss fight, and a search that must not wait forever.
local ADDON, ns = ...
-- from the files loaded before this one
local Warn   = ns.Warn
local groups = ns.groups

local NO_ANSWER = 6   -- seconds until a search without an answer is given up

---------------------------------------------------------------- boss fights

-- During a boss fight or a PvP match the game keeps what it knows about a listing
-- secret from addons. Once our keys scrolled the results, the game's own list counts
-- as addon data, so its code would raise an error on every line it fills, even with
-- the window closed: a search can still be answered, and every line listens for
-- changes to its listing. So once our keys were used here, the page shows no groups
-- and is deaf until the secrecy ends.
local LINE_EVENT = "LFG_LIST_SEARCH_RESULT_UPDATED"
local ANSWERS = { "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED" }
local HIDDEN = "The game hides the groups during this fight."
local touched = false   -- whether our keys were ever used in this window
local secrecy = false   -- whether it is on, or about to be
local deaf = false      -- whether the page and its lines are deaf now
local giveUp            -- timer, while a search has no answer
local resultLines = {}  -- every line the game has made for the results

local function Secret()
    return secrecy or C_ChatInfo.InChatMessagingLockdown()
end

local function Deafen(line)
    line:UnregisterEvent(LINE_EVENT)
    line:EnableMouse(false)   -- its tooltip and a click on it need the secrets too
end

local function DeafenResults()
    if deaf or not touched or not Secret() then return end
    deaf = true
    for line in pairs(resultLines) do Deafen(line) end
    for _, event in ipairs(ANSWERS) do groups.browse:UnregisterEvent(event) end
    groups.browse.searching = true   -- as long as this is set the game fills no lines
    groups.browse:UpdateResults()    -- takes away those that are there
end

-- the game has shown the results, or that it is searching
local function ResultsShown()
    if not deaf then return end
    groups.browse.SearchingSpinner:Hide()
    groups.browse.NoResultsFound:SetText(HIDDEN)
    groups.browse.NoResultsFound:Show()
end

-- our keys are about to change something in this window
local function Touch()
    touched = true
    DeafenResults()
end

-- the secrecy is over: the page listens again and shows what it missed
local function WakeResults()
    if not deaf or Secret() then return end
    deaf = false
    for line in pairs(resultLines) do
        line:RegisterEvent(LINE_EVENT)
        line:EnableMouse(true)
    end
    for _, event in ipairs(ANSWERS) do groups.browse:RegisterEvent(event) end
    groups.browse.NoResultsFound:Hide()
    groups.browse.searching = giveUp ~= nil   -- a search may still be on its way
    groups.browse:UpdateResultList()
end

-- comes just before the secrecy starts and after it ends
local function SecrecyChanged(_, _, kind, state)
    if kind ~= Enum.AddOnRestrictionType.Chat then return end
    secrecy = state ~= Enum.AddOnRestrictionState.Inactive
    if secrecy then
        DeafenResults()
    else
        C_Timer.After(0, WakeResults)
    end
end

local function LineFilled(line)
    resultLines[line] = true
    if deaf then Deafen(line) end
end

---------------------------------------------------------------- searching

-- Once you are listed the game searches for the same activities by itself. That
-- is not during a key press, and what was chosen with our keys counts as addon
-- data by then, so the game may refuse its own search without noticing: the page
-- would say "Searching..." forever and Refresh would stay greyed out. So the
-- search is sent here, while Enter is still being handled.
local ahead        -- our search: "sent", "found" or "failed"; nil when it is dealt with

local function StopWaiting()
    if giveUp then giveUp:Cancel() end
    giveUp = nil
end

-- ends "Searching..." with what is known now
local function EndSearch(failed)
    StopWaiting()
    Touch()
    groups.browse.searchFailed = failed
    if deaf then return end   -- WakeResults does the rest
    groups.browse.searching = false
    groups.browse:UpdateResultList()
end

local function AwaitAnswer()
    StopWaiting()
    giveUp = C_Timer.NewTimer(NO_ANSWER, function()
        giveUp, ahead = nil, nil
        if not groups.browse.searching then return end
        EndSearch(true)
        if not groups.browse:IsVisible() then return end
        groups.selected = groups.browse.RefreshButton
        Warn("The search got no answer. Refresh the list.")
    end)
end

-- right after List Self was pressed
local function SearchAhead()
    local ids = {}
    for id, chosen in pairs(groups.listing.activities) do
        if chosen then ids[#ids + 1] = id end
    end
    local category = groups.listing:GetCategorySelection()
    if not category or #ids == 0 then return end   -- you took yourself off the list
    ahead = "sent"
    groups.browse.searching, groups.browse.searchFailed = true, false   -- keeps the game from sending another
    AwaitAnswer()
    C_LFGList.Search(category, 0, 0, nil, false, nil, ids)
end

-- the game has tried to search
local function GameSearched()
    if deaf then   -- it did not: it believes a search is on its way
        ahead = nil
        return
    end
    if not groups.browse.searching then return end
    if ahead == "found" or ahead == "failed" then
        -- Ours was answered before you were listed, so nothing more will come.
        -- The game tries twice in a row: wait until it is done.
        C_Timer.After(0, function()
            if not ahead then return end
            local failed = ahead == "failed"
            ahead = nil
            EndSearch(failed)
        end)
        return
    end
    ahead = nil
    if not giveUp then AwaitAnswer() end
end

local function SearchAnswered(_, event)
    StopWaiting()
    local failed = event == "LFG_LIST_SEARCH_FAILED"
    if deaf then   -- the game's page did not hear it
        ahead = nil
        EndSearch(failed)
    elseif ahead then
        ahead = failed and "failed" or "found"
    end
end

-- once, when the game has loaded the window
local function WatchResults()
    hooksecurefunc("LFGBrowseSearchEntry_Init", LineFilled)
    hooksecurefunc(groups.browse, "UpdateResults", ResultsShown)
    local secrets = CreateFrame("Frame")
    secrets:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    secrets:SetScript("OnEvent", SecrecyChanged)

    hooksecurefunc("LFGBrowse_DoSearch", GameSearched)
    local answers = CreateFrame("Frame")
    for _, event in ipairs(ANSWERS) do answers:RegisterEvent(event) end
    answers:SetScript("OnEvent", SearchAnswered)
end

-- shared with the other KeyboardNavigator_Group files
groups.Secret       = Secret
groups.HIDDEN       = HIDDEN
groups.Touch        = Touch
groups.SearchAhead  = SearchAhead
groups.WatchResults = WatchResults
