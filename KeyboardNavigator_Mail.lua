-- Everything you can press at a mailbox: which letter, button or box is selected,
-- moving the selection and pressing it, exactly like a mouse click.
-- There are two windows: the mailbox itself, with its pages Inbox and Send Mail,
-- and next to it the letter you are reading. An arrow goes to whatever is
-- nearest that way in its own window, and left and right also cross over.
local ADDON, ns = ...
-- from the files loaded before this one
local Nearest = ns.Nearest
local Warn    = ns.Warn

local marker = ns.NewMarker()
local selected         -- what an arrow key or the cursor chose last, or nil to start afresh
local reading = false  -- whether the selection is in the letter next to the mailbox
local place = 1        -- the letter to come back to, counted from the top of the page
local marked           -- what the frame is on
local tipFor, tipState -- what our tooltip was last shown for
local tipOwner         -- what our tooltip is attached to

local BODY = SendMailScrollFrame   -- stands for the text of your letter, which scrolls in it
local SEND = SendMailMailButton
local OPEN_ALL = InboxFrame.OpenAllMail
local PREV, NEXT = InboxFrame.PrevPageButton, InboxFrame.NextPageButton

local letters = {}       -- the lines of the inbox
local letterPlace = {}   -- line -> its place on the page
for i = 1, INBOXITEMS_TO_DISPLAY do
    letters[i] = _G["MailItem" .. i]
    letterPlace[letters[i]] = i
end

local slots = {}         -- where the items go that you send
local isSlot = {}
for i = 1, ATTACHMENTS_MAX_SEND do
    slots[i] = SendMailFrame.SendMailAttachments[i]
    isSlot[slots[i]] = true
end

-- what is inside the letter you are reading
local contents = { OpenMailLetterButton, OpenMailMoneyButton }
for i = 1, ATTACHMENTS_MAX_RECEIVE do
    contents[#contents + 1] = OpenMailFrame.OpenMailAttachments[i]
end
local isContent = {}
for _, button in ipairs(contents) do isContent[button] = true end

-- target -> the box to type in
local boxes = { [BODY] = SendMailBodyEditBox }
for _, box in ipairs({ SendMailNameEditBox, SendMailSubjectEditBox,
    SendMailMoneyGold, SendMailMoneySilver, SendMailMoneyCopper }) do
    boxes[box] = box
end

-- how far the border of a box sticks out on the left and on the right
local BORDER = {
    [SendMailNameEditBox]    = { -8, 0 },
    [SendMailSubjectEditBox] = { -8, 9 },
    [SendMailMoneyGold]      = { -5, 0 },
    [SendMailMoneySilver]    = { -5, 0 },
    [SendMailMoneyCopper]    = { -5, 0 },
}

local HINTS = {
    [SendMailNameEditBox]    = "Enter: type who to send it to",
    [SendMailSubjectEditBox] = "Enter: type the subject",
    [BODY]                   = "Enter: type your letter",
    [SendMailMoneyGold]      = "Enter: type an amount of gold",
    [SendMailMoneySilver]    = "Enter: type an amount of silver",
    [SendMailMoneyCopper]    = "Enter: type an amount of copper",
}

---------------------------------------------------------------- what there is

local function MailOpen()
    return MailFrame:IsVisible()
end

local function SendPageOpen()
    return SendMailFrame:IsVisible()
end

local function IsReading()
    return reading and OpenMailFrame:IsVisible()
end

-- everything that can be selected in the window you are in
local function Targets()
    local list = {}
    local function Add(button)
        if button:IsVisible() then list[#list + 1] = button end
    end
    local function AddEnabled(button)
        if button:IsEnabled() then Add(button) end
    end

    if IsReading() then
        for _, button in ipairs(contents) do Add(button) end
        AddEnabled(OpenMailReplyButton)
        Add(OpenMailDeleteButton)
        Add(OpenMailCancelButton)
        return list
    end
    for _, letter in ipairs(letters) do   -- an empty line has no button
        if letter.Button:IsVisible() then list[#list + 1] = letter end
    end
    Add(OPEN_ALL)
    AddEnabled(PREV)
    AddEnabled(NEXT)
    for target in pairs(boxes) do Add(target) end
    for _, slot in ipairs(slots) do Add(slot) end
    Add(SendMailSendMoneyButton)
    AddEnabled(SendMailCODButton)
    Add(SEND)
    Add(SendMailCancelButton)
    AddEnabled(MailFrameTab1)   -- the tab you are on is switched off
    AddEnabled(MailFrameTab2)
    return list
end

-- the last letter on this page, or nil
local function LastLetter()
    for i = #letters, 1, -1 do
        if letters[i].Button:IsVisible() then return letters[i] end
    end
    return nil
end

---------------------------------------------------------------- where it starts

-- In a letter: the first thing to take out, or else closing it. In the inbox: the
-- letter you were on, or the last one when there are fewer now.
local function Start()
    if IsReading() then
        for _, button in ipairs(contents) do
            if button:IsVisible() then return button end
        end
        return OpenMailCancelButton
    end
    if SendPageOpen() then return SendMailNameEditBox end
    local last = LastLetter()
    if last then return letters[math.min(place, letterPlace[last])] end
    if PREV:IsVisible() and PREV:IsEnabled() then return PREV end   -- this page is empty now
    return OPEN_ALL
end

-- What is selected and everything else there is. When the selected thing is
-- gone, because you took it or another page opened, the selection starts afresh.
local function Current()
    if reading and not OpenMailFrame:IsVisible() then
        reading, selected = false, nil
    end
    local targets = Targets()
    if selected and not tContains(targets, selected) then selected = nil end
    return selected or Start(), targets
end

---------------------------------------------------------------- showing it

local function HideMailTip()
    if tipOwner and GameTooltip:IsOwned(tipOwner) then
        if tipOwner ~= marker then
            tipOwner:GetScript("OnLeave")(tipOwner)
        else
            GameTooltip:Hide()
        end
    end
    tipOwner, tipFor, tipState = nil, nil, nil
end

-- what can change about a selected thing so that it needs another tooltip
local function TipState(target)
    if boxes[target] then return boxes[target]:HasFocus() end
    if isSlot[target] then return HasSendMailItem(target:GetID()) end
    return nil
end

local function ShowMailTip(target)
    HideMailTip()
    tipFor, tipState = target, TipState(target)
    local hint = HINTS[target]
    if isSlot[target] and not tipState then hint = "Enter: choose items from your bags" end
    if hint then
        if boxes[target] and tipState then return end   -- you are typing already
        tipOwner = marker
        GameTooltip:SetOwner(marker, "ANCHOR_RIGHT")
        GameTooltip:SetText(hint)
        GameTooltip:Show()
    elseif letterPlace[target] or isSlot[target] or isContent[target] then
        -- the game's own tooltip, as if the mouse were over it
        tipOwner = target.Button or target
        tipOwner:GetScript("OnEnter")(tipOwner)
    end
end

local function HideMailMarker()
    HideMailTip()
    marker:Hide()
    marked = nil
end

-- Puts the frame on whatever is selected. This runs many times a second, so it
-- only touches what changed. "moved" is whether a key was pressed; otherwise a
-- tooltip the mouse opened is left alone.
local function RefreshMail(moved)
    local target = Current()
    if not target:IsVisible() then
        HideMailMarker()
        return
    end
    if target ~= marked or not marker:IsShown() then
        local border = BORDER[target]
        marker:PutOn(target, border and border[1], border and border[2])
        marked = target
    end
    local free = not GameTooltip:IsShown() or (tipOwner and GameTooltip:IsOwned(tipOwner))
    if moved or (free and (tipFor ~= target or tipState ~= TipState(target))) then
        ShowMailTip(target)
    end
end

---------------------------------------------------------------- moving

local function Select(target)
    selected = target
    if letterPlace[target] then place = letterPlace[target] end
    RefreshMail(true)
end

-- to the letter next to the mailbox, or back
local function GoTo(letter)
    reading, selected = letter, nil
    RefreshMail(true)
end

-- Up from the first letter and down from the last one turn the page, and where
-- there is no other page they go to the buttons below. False when neither.
local function LeaveLetters(target, dir)
    local last = LastLetter()
    if dir == "UP" and target == letters[1] then
        if PREV:IsVisible() and PREV:IsEnabled() then
            PREV:Click()
            Select(LastLetter() or OPEN_ALL)
        else
            Select(OPEN_ALL)
        end
        return true
    elseif dir == "DOWN" and target == last and NEXT:IsVisible() and NEXT:IsEnabled() then
        NEXT:Click()
        Select(letters[1])
        return true
    end
    return false
end

-- the slot for the next item, or nil when all are taken
local function FreeSlot()
    for _, slot in ipairs(slots) do
        if not HasSendMailItem(slot:GetID()) then return slot end
    end
    return nil
end

-- Arrow key. False when there is nothing further that way.
local function MoveInMail(dir)
    local target, targets = Current()
    if letterPlace[target] and LeaveLetters(target, dir) then return true end

    local to = Nearest(target, targets, dir)
    if target == BODY and dir == "DOWN" then   -- not the slot in the middle
        local slot = FreeSlot()
        to = slot and slot:IsVisible() and slot or slots[1]
    end
    if to then
        Select(to)
        return true
    end

    if IsReading() then
        if dir == "LEFT" then
            GoTo(false)
            return true
        elseif dir == "UP" or dir == "DOWN" then   -- a long letter
            OpenMailScrollFrame.ScrollBar:ScrollStepInDirection(dir == "UP" and -1 or 1)
            return true
        end
    elseif dir == "RIGHT" and OpenMailFrame:IsVisible() then
        GoTo(true)
        return true
    end
    return false
end

---------------------------------------------------------------- pressing

-- Enter opens a letter and goes on with what is in it. Shift+Enter is the game's
-- shortcut that also takes everything out, and stays in the inbox for the next one.
local function PressLetter(letter)
    local button = letter.Button
    local takeAll = IsModifiedClick("MAILAUTOLOOTTOGGLE")
    -- pressing the open letter again would close it
    local isOpen = OpenMailFrame:IsVisible() and InboxFrame.openMailID == button.index
    if takeAll or not isOpen then button:Click() end
    if not takeAll and OpenMailFrame:IsVisible() then GoTo(true) end
end

-- Enter presses whatever is selected, or puts the cursor in it. Returns whether
-- the next step is in the bags.
local function PressInMail()
    local target = Current()
    if not target:IsVisible() then return false end
    if letterPlace[target] then
        Select(target)
        PressLetter(target)
        return false
    end
    if IsModifierKeyDown() then
        Warn("Press Enter alone here.")
        return false
    end
    if boxes[target] then
        boxes[target]:SetFocus()
    elseif isSlot[target] then
        if not HasSendMailItem(target:GetID()) then return true end
        target:Click("RightButton")   -- takes the item out again
    elseif not target:IsEnabled() then
        if target == SEND and (SendMailNameEditBox:GetText() == "" or SendMailSubjectEditBox:GetText() == "") then
            Warn("Fill in who to send it to and a subject first.")
        else
            Warn("That isn't possible right now.")
        end
    else
        if not isContent[target] then selected = target end
        target:Click()
        if target == OpenMailReplyButton then reading = false end   -- the cursor is in your answer
    end
    RefreshMail(true)
    return false
end

-- from the bags: puts the item of a slot into the letter you are writing
local function AttachToMail(button)
    if CursorHasItem() or SpellIsTargeting() then
        Warn("Put down what is on your cursor first.")
        return
    end
    local bag, slot = button:GetBagID(), button:GetID()
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then
        Warn("This slot is empty.")
        return
    elseif info.isLocked then
        Warn("That item is already in your letter, or busy.")
        return
    end
    local free = FreeSlot()
    if not free then
        Warn("Your letter can't hold more items.")
        return
    end
    local index = free:GetID()
    C_Container.PickupContainerItem(bag, slot)
    ClickSendMailItemButton(index)
    -- the game refuses some items and says why; then it goes back to its bag
    if CursorHasItem() and not HasSendMailItem(index) and not SendMailFrameLockSendMail:IsShown() then
        ClearCursor()
    end
end

---------------------------------------------------------------- typing

-- While you type, the box has all keys. Up and down leave it, except where the
-- game needs them: in its list of names, and between the lines of your letter.
local function MayLeave(box, key)
    if AutoCompleteBox:IsShown() and AutoCompleteBox.parent == box then return false end
    if box ~= SendMailBodyEditBox then return true end
    return box:GetCursorPosition() == (key == "UP" and 0 or #box:GetText())
end

for target, box in pairs(boxes) do
    box:HookScript("OnEditFocusGained", function()
        if not MailOpen() then return end
        reading, selected = false, target
        -- you clicked in it, or the game did this after sending
        if not ns.mailing and not InCombatLockdown() then ns.GoToWindow("mail") end
    end)
    box:HookScript("OnArrowPressed", function(_, key)
        if not ns.mailing or (key ~= "UP" and key ~= "DOWN") or not MayLeave(box, key) then return end
        box:ClearFocus()
        MoveInMail(key)
    end)
end
-- Enter goes from box to box by itself; after the last one the game would start
-- over with the name
SendMailMoneyCopper:HookScript("OnEnterPressed", function()
    if not SendPageOpen() then return end
    SendMailNameEditBox:ClearFocus()
    Select(SEND)
end)

local function ForgetMail()
    selected, reading, place = nil, false, 1
    HideMailMarker()
end

-- shared with the other KeyboardNavigator files
ns.MailOpen       = MailOpen
ns.SendPageOpen   = SendPageOpen
ns.ForgetMail     = ForgetMail
ns.RefreshMail    = RefreshMail
ns.HideMailMarker = HideMailMarker
ns.MoveInMail     = MoveInMail
ns.PressInMail    = PressInMail
ns.AttachToMail   = AttachToMail
