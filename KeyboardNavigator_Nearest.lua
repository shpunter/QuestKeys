-- Where an arrow leads: the thing that is nearest on screen that way. The windows
-- with many kinds of controls use this. A window with rules of its own, such as the
-- auction house, passes them along.
local ADDON, ns = ...

-- The sides of something in screen units, so differently scaled things compare.
-- "last" is another control that lies on its right end, if one does.
local function Sides(frame, last)
    local left, bottom, width, height = frame:GetRect()
    if not left then return nil end
    local over = last and last:GetLeft()
    if over then width = over - left end
    local scale = frame:GetEffectiveScale()
    return { left = left * scale, right = (left + width) * scale,
        bottom = bottom * scale, top = (bottom + height) * scale, scale = scale }
end

-- how far apart two stretches are, 0 when they overlap
local function Gap(low1, high1, low2, high2)
    return math.max(0, low2 - high1, low1 - high2)
end

-- what holds in a window without rules of its own
local function No() return false end
local PLAIN = {
    SidesFrom = function(from) return Sides(from) end,       -- of what you leave
    SidesTo   = function(target) return Sides(target) end,   -- of where you may go
    Skips     = No,   -- (from, target, sideways) whether an arrow never leads there
    AnyHeight = No,   -- (from, target) whether left and right lead there at any height
    IsWide    = No,   -- (target) whether its ends are as near as its middle
}

-- Nearest thing in a direction, or nil. Left and right keep to the same height.
-- "rules" is a window's own set of the functions above; without it, those.
local function Nearest(from, targets, dir, rules)
    rules = rules or PLAIN
    local a = rules.SidesFrom(from)
    if not a then return nil end
    local sideways = dir == "LEFT" or dir == "RIGHT"
    -- the cross that clears the auction house's filters overlaps its button
    local slack = (sideways and 15 or 3) * a.scale
    local best, bestScore
    for _, target in ipairs(targets) do
        local b = target ~= from and rules.SidesTo(target)
        if b and not rules.Skips(from, target, sideways) then
            local ahead, aside, askew
            if dir == "LEFT" then ahead = a.left - b.right
            elseif dir == "RIGHT" then ahead = b.left - a.right
            elseif dir == "UP" then ahead = b.bottom - a.top
            else ahead = a.bottom - b.top end
            if sideways then
                aside = Gap(a.bottom, a.top, b.bottom, b.top)
                askew = math.abs(a.bottom + a.top - b.bottom - b.top) / 2
            else
                aside = Gap(a.left, a.right, b.left, b.right)
                askew = math.abs(a.left + a.right - b.left - b.right) / 2
            end
            if rules.IsWide(target) then askew = 0 end
            if ahead >= -slack and (not sideways or aside == 0 or rules.AnyHeight(from, target)) then
                local score = math.max(0, ahead) + aside + 0.1 * askew
                if not bestScore or score < bestScore then best, bestScore = target, score end
            end
        end
    end
    return best
end

-- shared with the other KeyboardNavigator files
ns.Sides   = Sides
ns.Gap     = Gap
ns.Nearest = Nearest
