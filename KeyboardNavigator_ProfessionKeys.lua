-- Takes the arrow keys while the professions window is open, and Enter once
-- something is selected (until then Enter still opens chat). Gives them back
-- when it closes, in combat, and while a question, a quest, an NPC's lines or
-- another window has the keys. Left and right past its edge go to the window
-- beside it.
local ADDON, ns = ...
-- from the files loaded before this one
local KeyButton     = ns.KeyButton
local UpdateBagKeys = ns.UpdateBagKeys

local owner = CreateFrame("Frame")
local inCombat = InCombatLockdown()

-- Going to the overview makes the game refresh its skill buttons. If addon code
-- did that, they would stop working, so the game's secure code turns the page.
local showOverview = CreateFrame("Button", nil, nil, "SecureHandlerClickTemplate")
showOverview:SetAttribute("_onclick", [[
    self:GetFrameRef("overview"):Show(true)
    self:GetFrameRef("recipes"):Hide(true)
]])
local hasPages = false

-- the rest of what a click on the overview's tab does
local function DressOverview()
    local frame = ProfessionsFrame
    frame:SetPortraitToAsset("Interface/ICONS/INV_SideTab_Professions_c60")
    frame:SetTitleFormatted(TRADE_SKILL_TITLE, TRADE_SKILLS)
    frame.ProfessionsOverviewTab:SetChecked(true)
    for _, tab in ipairs(frame.rightProfessionTabs) do tab:SetChecked(false) end
end

-- Addon code may not cast spells, so the game's own secure button does it.
local PRESS = "KeyNavButtonProfessionPress"
local press = CreateFrame("Button", PRESS, nil, "SecureActionButtonTemplate")
press:RegisterForClicks("AnyDown")
press:SetAttribute("useOnKeyDown", true)
press:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    local action, what = ns.PressInProfessions()
    self.toOverview = action == "overview"
    if self.toOverview then
        if not hasPages then
            showOverview:SetFrameRef("overview", ProfessionsFrame.BookPage)
            showOverview:SetFrameRef("recipes", ProfessionsFrame.CraftingPage)
            hasPages = true
        end
        action, what = "click", showOverview
    end
    self:SetAttribute("type", action)
    self:SetAttribute("spell", action == "spell" and what or nil)
    self:SetAttribute("clickbutton", action == "click" and what or nil)
end)
press:SetScript("PostClick", function(self)
    if self.toOverview and ProfessionsFrame.BookPage:IsShown() then DressOverview() end
    self.toOverview = false
    if not InCombatLockdown() then ns.RefreshProfession() end   -- a filter's menu may have changed
end)

local ARROWS = {}

-- gives the keys out again from scratch, for whatever is open now
local function UpdateProfessionKeys()
    local hasKeys = ns.HasKeys("professions")   -- also in combat, to know what opened last
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    local crafting = hasKeys and not (inCombat or ns.asking or ns.questing or ns.talking)
    if crafting then
        for key, button in pairs(ARROWS) do
            SetOverrideBindingClick(owner, true, key, button)
        end
        if ns.ProfessionActive() then
            SetOverrideBindingClick(owner, true, "ENTER", PRESS)
            SetOverrideBindingClick(owner, true, "NUMPADENTER", PRESS)
        end
        ns.RefreshProfession()
    else
        ns.HideProfessionMarker()
    end
    if crafting ~= ns.crafting then
        ns.crafting = crafting
        UpdateBagKeys()
    end
end

for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
    ARROWS[dir] = KeyButton("KeyNavButtonProfession" .. dir, function()
        local moved = ns.MoveInProfessions(dir)
        UpdateProfessionKeys()   -- the first press also takes Enter
        if not moved then ns.LeaveWindow("professions", dir) end
    end)
end

ns.AddWindow("professions", {
    isOpen = function() return ProfessionsFrame ~= nil and ProfessionsFrame:IsVisible() end,
    frames = function() return { ProfessionsFrame } end,
    arrive = function(dir)
        if ns.ProfessionActive() then ns.ShowProfession() else ns.MoveInProfessions(dir) end
    end,
})

-- next frame, when the game has filled the page
local function PageChanged()
    C_Timer.After(0, function()
        if not ProfessionsFrame or not ProfessionsFrame:IsVisible() then return end
        ns.ProfessionPageChanged()
        UpdateProfessionKeys()
    end)
end

-- the game loads the professions window when you first open it
EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
    ProfessionsFrame:HookScript("OnShow", UpdateProfessionKeys)
    ProfessionsFrame:HookScript("OnHide", function()
        ns.ForgetProfession()
        UpdateProfessionKeys()
    end)
    ProfessionsFrame.BookPage:HookScript("OnShow", PageChanged)
    ProfessionsFrame.BookPage:HookScript("OnHide", PageChanged)
    owner:RegisterEvent("TRADE_SKILL_SHOW")   -- from one profession to another
    local function Refresh()
        if ns.crafting and not inCombat then ns.RefreshProfession() end
    end
    local list = ProfessionsFrame.CraftingPage.RecipeList
    -- scrolling and crafting hand the buttons to other lines
    list.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnUpdate, Refresh, owner)
    -- When the game builds the list anew, it selects the recipe again only after
    -- the update above, and OnRecipeSelected below stays silent as it's the same one.
    list.selectionBehavior:RegisterCallback(
        SelectionBehaviorMixin.Event.OnSelectionChanged, Refresh, owner)
    EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", function()
        ns.RecipeSelected()
        Refresh()
    end, owner)

    -- back on the filter once its menu closes, also with Escape or the mouse
    list.FilterDropdown:RegisterCallback(DropdownButtonMixin.Event.OnMenuClose, function()
        C_Timer.After(0, function()
            if ns.crafting and not inCombat then ns.ShowProfession() end
        end)
    end, owner)

    -- While you type, the search box has all keys. Up and down leave it, and so
    -- does Enter, which goes on to what was found.
    local box = list.SearchBox
    box:HookScript("OnEditFocusGained", function()
        if not ProfessionsFrame:IsVisible() or InCombatLockdown() then return end
        ns.SearchFocused()
        if ns.crafting then
            UpdateProfessionKeys()
        else
            ns.GoToWindow("professions")   -- you clicked in it
        end
    end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not ns.crafting or (key ~= "UP" and key ~= "DOWN") then return end
        box:ClearFocus()
        ns.MoveInProfessions(key)
        UpdateProfessionKeys()
    end)
    box:HookScript("OnEnterPressed", function()
        if ns.crafting then ns.SearchDone() end
    end)
end)


owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lock
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    if event == "TRADE_SKILL_SHOW" then
        PageChanged()
        return
    end
    inCombat = event == "PLAYER_REGEN_DISABLED"
    UpdateProfessionKeys()
end)

-- shared with the other KeyboardNavigator files
ns.UpdateProfessionKeys = UpdateProfessionKeys
