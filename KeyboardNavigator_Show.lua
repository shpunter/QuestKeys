-- What all windows show things with: the red text for what isn't possible, and
-- the frame around whatever is selected.
local ADDON, ns = ...

local function Warn(text)
    UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1)
end

-- a frame to put around a selected button
local function NewMarker()
    local marker = CreateFrame("Frame")
    marker:Hide()
    local ring = marker:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\SelectedSlot")   -- white, rounded corners
    ring:SetVertexColor(0.2, 0.9, 1)
    ring:SetAllPoints()

    -- left and right move those sides of the frame to the right, for a button
    -- that looks narrower or wider than it is
    function marker:PutOn(button, left, right)
        -- on a wide button only the middle stretches, not the corners
        if button:GetWidth() > 1.5 * button:GetHeight() then
            ring:SetTextureSliceMargins(10, 10, 10, 10)
        else
            ring:ClearTextureSlice()
        end
        self:SetParent(button)
        self:SetFrameLevel(button:GetFrameLevel() + 10)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", button, -2 + (left or 0), 2)
        self:SetPoint("BOTTOMRIGHT", button, 2 + (right or 0), -2)
        self:Show()
    end
    return marker
end

-- shared with the other KeyboardNavigator files
ns.Warn      = Warn
ns.NewMarker = NewMarker
