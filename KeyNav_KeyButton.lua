-- One hidden button per action: a key can only be pointed at a button.
local ADDON, ns = ...

function ns.KeyButton(name, action)
    local button = CreateFrame("Button", name)
    button:RegisterForClicks("AnyDown")
    button:SetScript("OnClick", action)
    return name
end
