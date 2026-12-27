-- One hidden button per action: a key can only be pointed at a button.
-- The game presses it once, however long the key is down. So an arrow key that is
-- held repeats its action here, faster and faster, until it is let go, its button
-- loses the key, or a text box gets the keys.
-- What the game refuses to addon code is left to its own secure buttons.
local ADDON, ns = ...

local ARROW_KEYS = { "UP", "DOWN", "LEFT", "RIGHT", "ALT-CTRL-LEFT", "ALT-CTRL-RIGHT" }

-- seconds
local FIRST_WAIT = 0.3     -- until a held key starts to repeat
local SLOWEST    = 0.1     -- between the first repeats
local FASTEST    = 0.035   -- between the last ones
local SPEED_UP   = 0.9     -- each wait is this much of the one before

local hold = CreateFrame("Frame")
hold:Hide()
local heldKey, heldName, heldAction, wait, left

-- whether a key is pointed at one of our buttons at this moment
local function LeadsTo(key, name)
    return GetBindingAction(key, true):find("CLICK " .. name .. ":", 1, true) == 1
end

local function IsHeld(key)
    if key:find("ALT-CTRL-", 1, true) and not (IsAltKeyDown() and IsControlKeyDown()) then
        return false
    end
    return IsKeyDown(key:match("%a+$"))
end

-- Call this when a button is pressed, before it does anything: that may give the
-- key to another button. Only arrow keys repeat. "action" is what to repeat;
-- returning false ends it.
function ns.StartHold(name, action)
    hold:Hide()
    ns.repeating = false
    for _, key in ipairs(ARROW_KEYS) do
        if LeadsTo(key, name) then
            heldKey, heldName, heldAction = key, name, action
            wait, left = SLOWEST, FIRST_WAIT
            hold:Show()
            return
        end
    end
end

hold:SetScript("OnUpdate", function(self, elapsed)
    if InCombatLockdown() or GetCurrentKeyBoardFocus() or not IsHeld(heldKey)
        or not LeadsTo(heldKey, heldName) then
        self:Hide()
        return
    end
    left = left - elapsed
    if left > 0 then return end
    left = wait
    wait = math.max(FASTEST, wait * SPEED_UP)
    self:Hide()   -- an error in the action must not repeat as well
    ns.repeating = true   -- a held key stays in its window
    local goOn = heldAction() ~= false
    ns.repeating = false
    if goOn then self:Show() end
end)

function ns.KeyButton(name, action)
    local button = CreateFrame("Button", name)
    button:RegisterForClicks("AnyDown")
    local function Again() action() end   -- what it returns means nothing here
    button:SetScript("OnClick", function(...)
        ns.StartHold(name, Again)
        action(...)
    end)
    return name
end

-- The same with one of the game's own secure buttons, for clicks that may be refused
-- to addon code. "findTarget" gets the mouse button and returns the button to click,
-- or nil; "after" runs once the game has handled the click. Nothing repeats here.
function ns.SecureClick(name, findTarget, after)
    local button = CreateFrame("Button", name, nil, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown")
    button:SetAttribute("useOnKeyDown", true)
    button:SetAttribute("type", "click")
    button:SetScript("PreClick", function(self, mouseButton)
        if InCombatLockdown() then return end
        self:SetAttribute("clickbutton", findTarget(mouseButton))
    end)
    if after then
        button:SetScript("PostClick", function()
            if not InCombatLockdown() then after() end
        end)
    end
    return name
end

-- The same for a key that may be an arrow: held down, it repeats what doesn't need
-- the game's click.
function ns.ClickButton(name, findTarget, after)
    local function Again()
        if findTarget("LeftButton") then return false end   -- waits for a real press
        after()
    end
    return ns.SecureClick(name, function(mouseButton)
        ns.StartHold(name, Again)
        return findTarget(mouseButton)
    end, after)
end
