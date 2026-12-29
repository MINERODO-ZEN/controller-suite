-- D-pad navigation: finds the clickable panels on screen and picks the nearest one in a direction.

local SIDE_WEIGHT = 3        -- how much sideways distance counts against a panel
local SCROLL_MARGIN = 8
local FOLLOW_TIME = 0.25     -- seconds the cursor follows its target while a list scrolls or lays out

local CLICKABLE = { DTextEntry = true, DListView_Line = true }

local target, followUntil

local function isClickable( panel )
    if not panel:IsMouseInputEnabled() or not panel:IsEnabled() then return false end
    return isfunction( panel.DoClick ) or CLICKABLE[panel.ClassName] or false
end

local function intersect( a, x1, y1, x2, y2 )
    return { x1 = math.max( a.x1, x1 ), y1 = math.max( a.y1, y1 ), x2 = math.min( a.x2, x2 ), y2 = math.min( a.y2, y2 ) }
end

local function isEmpty( r ) return r.x2 - r.x1 < 2 or r.y2 - r.y1 < 2 end

-- Adds the clickable panels under `panel` to `found.items`, or to `found.menus` inside an open dropdown.
-- `clip` is the part of the screen the parents leave visible, `scroller` the closest scrolling list.
-- Only the innermost clickable panels count: tree nodes and sliders are clickable but contain the real button.
local function collect( panel, clip, scroller, found, list )
    if not panel:IsVisible() or panel.ClassName == "DVScrollBar" then return false end

    local x, y = panel:LocalToScreen( 0, 0 )
    local w, h = panel:GetSize()
    local screen = { x1 = 0, y1 = 0, x2 = ScrW(), y2 = ScrH() }
    if panel.ClassName == "DMenu" then
        clip, scroller, list = screen, nil, found.menus
    end
    local visible = intersect( clip, x, y, x + w, y + h )
    if isEmpty( visible ) and not scroller then return false end
    if IsValid( panel.VBar ) and panel.VBar.SetScroll then scroller = panel end

    -- Inside a list the clip is the list itself, so that rows scrolled out of view are still found.
    -- MW Base's own buttons (`bWasHovered`) count as a whole: a preset has its delete button inside.
    local any = false
    if panel.bWasHovered == nil or not isClickable( panel ) then
        for _, child in ipairs( panel:GetChildren() ) do
            if collect( child, visible, scroller, found, list ) then any = true end
        end
    end
    if any then return true end
    if not isClickable( panel ) then return false end

    local item = { panel = panel, scroller = scroller }
    if isEmpty( visible ) then
        item.hidden = true
        item.x1, item.y1, item.x2, item.y2 = x, y, x + w, y + h
        if isEmpty( item ) then return false end
    else
        item.x1, item.y1, item.x2, item.y2 = visible.x1, visible.y1, visible.x2, visible.y2
    end
    table.insert( list, item )
    return true
end

-- `within`: only look inside this panel.
local function getItems( within )
    local found = { items = {}, menus = {} }
    local screen = { x1 = 0, y1 = 0, x2 = ScrW(), y2 = ScrH() }
    -- The spawn menu covers everything else.
    local root = within or IsValid( g_SpawnMenu ) and g_SpawnMenu:IsVisible() and g_SpawnMenu or vgui.GetWorldPanel()
    for _, child in ipairs( root:GetChildren() ) do collect( child, screen, nil, found, found.items ) end

    -- Dropdowns belong to the world panel or to the panel that opened them.
    if root ~= vgui.GetWorldPanel() then
        for _, child in ipairs( vgui.GetWorldPanel():GetChildren() ) do
            if child.ClassName == "DMenu" then collect( child, screen, nil, found, found.menus ) end
        end
    end
    local dropdown = #found.menus > 0
    return dropdown and found.menus or found.items, dropdown
end

local function contains( r, x, y )
    return x >= r.x1 and x < r.x2 and y >= r.y1 and y < r.y2
end

-- Distance from `from` to `item` along the direction, or nil when it is not that way.
local function score( from, item, dx, dy )
    local near, far, low, high = "x1", "x2", "y1", "y2"
    if dy ~= 0 then near, far, low, high = "y1", "y2", "x1", "x2" end
    local sign = dx + dy

    local gap = sign > 0 and item[near] - from[far] or from[near] - item[far]
    local overlap = math.min( item[far] - item[near], from[far] - from[near] ) / 2
    local middle = ( item[near] + item[far] - from[near] - from[far] ) / 2 * sign
    if gap < -overlap or middle < 1 then return end

    local side = math.max( item[low] - from[high], from[low] - item[high], 0 )
    local offset = math.abs( item[low] + item[high] - from[low] - from[high] ) / 2
    return math.max( gap, 0 ) + side * SIDE_WEIGHT + offset * 0.1
end

local function scrollTo( item )
    local list = item.scroller
    local _, top = list:LocalToScreen( 0, 0 )
    local bottom = top + list:GetTall()
    if isfunction( list.GetHeaderHeight ) and not list:GetHideHeaders() then top = top + list:GetHeaderHeight() end

    local _, y1 = item.panel:LocalToScreen( 0, 0 )
    local y2 = y1 + item.panel:GetTall()
    local change = 0
    if y1 < top + SCROLL_MARGIN then
        change = y1 - top - SCROLL_MARGIN
    elseif y2 > bottom - SCROLL_MARGIN then
        change = y2 - bottom + SCROLL_MARGIN
    end
    if change ~= 0 then list.VBar:SetScroll( list.VBar:GetScroll() + change ) end
end

-- Middle of the panel's visible part, or nil.
local function centre( panel )
    local x, y = panel:LocalToScreen( 0, 0 )
    local r = { x1 = x, y1 = y, x2 = x + panel:GetWide(), y2 = y + panel:GetTall() }
    local parent = panel:GetParent()
    while IsValid( parent ) and parent ~= vgui.GetWorldPanel() do
        x, y = parent:LocalToScreen( 0, 0 )
        r = intersect( r, x, y, x + parent:GetWide(), y + parent:GetTall() )
        if parent.ClassName == "DMenu" then break end
        parent = parent:GetParent()
    end
    if isEmpty( r ) then return end
    return ( r.x1 + r.x2 ) / 2, ( r.y1 + r.y2 ) / 2
end

-- The closest item from `from` in a direction, or nil.
local function pick( items, from, dx, dy )
    local best, bestScore
    for _, item in ipairs( items ) do
        -- Rows out of view can only be reached from their own list.
        if item ~= from and ( not item.hidden or item.scroller == from.scroller ) then
            local value = score( from, item, dx, dy )
            if value and ( not bestScore or value < bestScore ) then best, bestScore = item, value end
        end
    end
    return best
end

ConSuite.MenuItems, ConSuite.PickItem, ConSuite.ScrollToItem, ConSuite.PanelCentre = getItems, pick, scrollTo, centre

-- Selects the next panel from the cursor position. ConSuite.FollowTarget then gives the position to move to.
function ConSuite.Navigate( x, y, dx, dy )
    local items = getItems()
    local from
    for _, item in ipairs( items ) do
        if not item.hidden and contains( item, x, y ) then
            from = item
            if item.panel == target then break end
        end
    end
    from = from or { x1 = x, y1 = y, x2 = x, y2 = y }

    local best = pick( items, from, dx, dy )
    if not best then return end

    if best.scroller then scrollTo( best ) end
    target, followUntil = best.panel, RealTime() + FOLLOW_TIME
end

function ConSuite.FollowTarget()
    if not followUntil then return end
    if RealTime() > followUntil or not IsValid( target ) then
        followUntil = nil
        return
    end
    return centre( target )
end

function ConSuite.StopFollowing() followUntil = nil end

function ConSuite.IsDropdownOpen()
    local _, dropdown = getItems()
    return dropdown
end
