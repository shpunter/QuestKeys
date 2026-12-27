-- The menus the game opens from a button or a right click, wherever they are: which
-- one is open, its choices, moving through them and pressing one.
local ADDON, ns = ...

-- The game only tells which menu was opened first, not which submenus are open,
-- so they are remembered here, in the order they opened.
local menus = {}
local menuRow = {}   -- how deep -> place of the selected choice

EventRegistry:RegisterCallback("MenuProxy.OnShow", function(_, menu)
    tDeleteItem(menus, menu)
    menus[#menus + 1] = menu
end, menus)

-- the innermost open menu and how deep it is, or nil
local function OpenMenu()
    for i = #menus, 1, -1 do
        if not menus[i]:IsVisible() then table.remove(menus, i) end
    end
    for depth in pairs(menuRow) do
        if depth > #menus then menuRow[depth] = nil end
    end
    return menus[#menus], #menus
end

-- the choices in a menu, from top to bottom
local function MenuItems(menu)
    local list = {}
    for _, item in ipairs({ menu:GetChildren() }) do
        if item:IsVisible() and item.GetElementDescription and item:IsObjectType("Button")
            and item:IsEnabled() and item:GetTop() then
            list[#list + 1] = item
        end
    end
    table.sort(list, function(a, b) return a:GetTop() > b:GetTop() end)
    return list
end

-- place of the selected choice; it starts on the one that is in effect now
local function MenuIndex(items, depth)
    if not menuRow[depth] then
        menuRow[depth] = 1
        for i, item in ipairs(items) do
            local choice = item:GetElementDescription()
            if choice:IsRadio() and choice:IsSelected() then
                menuRow[depth] = i
                break
            end
        end
    end
    return math.min(menuRow[depth], #items)
end

-- Up and down choose, right opens what is behind a choice and left goes back.
local function MoveInMenu(menu, depth, dir)
    local items = MenuItems(menu)
    if #items == 0 then
        menu:Close()
        return
    end
    local index = MenuIndex(items, depth)
    if dir == "UP" then
        menuRow[depth] = math.max(1, index - 1)
    elseif dir == "DOWN" then
        menuRow[depth] = math.min(#items, index + 1)
    elseif dir == "RIGHT" and items[index]:GetElementDescription():CanOpenSubmenu() then
        items[index]:GetElementDescription():ForceOpenSubmenu()
    elseif dir == "LEFT" or depth == 1 then
        menu:Close()
    end
end

local function PressInMenu(menu, depth)
    local items = MenuItems(menu)
    local item = items[1] and items[MenuIndex(items, depth)]
    if not item then return nil end
    local choice = item:GetElementDescription()
    if choice:CanOpenSubmenu() and not choice:HasResponder() then
        choice:ForceOpenSubmenu()
        return nil
    end
    return item
end

-- every menu starts afresh the next time
local function ForgetMenus()
    menuRow = {}
end

-- shared with the other KeyboardNavigator files
ns.OpenMenu    = OpenMenu
ns.MenuItems   = MenuItems
ns.MenuIndex   = MenuIndex
ns.MoveInMenu  = MoveInMenu
ns.PressInMenu = PressInMenu
ns.ForgetMenus = ForgetMenus
