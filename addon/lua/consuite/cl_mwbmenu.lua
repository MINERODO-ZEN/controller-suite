-- MW Base's customization menu without a pointer. The menu's own files are not changed.
--
-- D-pad or left stick selects, A or RT presses, B goes back one level. X removes the attachment of the selected category.
-- LT runs the right click action (favorite), and so does X in the attachment and preset lists.
-- The menu highlights whatever is under the cursor and places its stat cards there, so the cursor sits hidden on the
-- selected button. Moving the mouse brings the normal cursor control back until the D-pad is used.

local STICK_STEP = 0.5       -- left stick tilt that counts as a direction
local REPEAT_DELAY, REPEAT_INTERVAL = 0.35, 0.12
local MOUSE_SLACK = 3        -- pixels the cursor may be off before it counts as moved by the mouse

local bits = ConSuite.ButtonBits
local PRESS = bit.bor( bits.a, bits.rt, bits.touch_left )
local RIGHT = bit.bor( bits.x, bits.lt, bits.touch_right )

local current                -- the menu the state below belongs to
local selected = {}          -- [menu, popup or "dropdown"] = selected panel
local moved = {}             -- same keys, true once the player has moved the selection
local usingMouse = false
local lastX, lastY           -- where the cursor was put
local hiddenOn = {}          -- panels whose cursor is hidden
local direction, repeatAt = nil, 0

local function noCursor() end

local function hideCursorOn( panel )
    if not IsValid( panel ) or hiddenOn[panel] then return end
    panel:SetCursor( "blank" )
    panel.SetCursor = noCursor -- some of the buttons set it every frame
    hiddenOn[panel] = true
end

local function showCursor()
    for panel in pairs( hiddenOn ) do
        if IsValid( panel ) then
            panel.SetCursor = nil
            panel:SetCursor( "arrow" )
        end
    end
    hiddenOn = {}
end

-- The menu, and the attachment or preset list open over it.
function ConSuite.MwbMenu()
    local menu = MW_CUSTOMIZEMENU
    if not IsValid( menu ) or not menu:IsVisible() then return end
    local popup
    for _, child in ipairs( menu:GetChildren() ) do
        if child.ClassName == "DButton" and child:IsVisible() and child:GetWide() >= ScrW() and child:GetTall() >= ScrH() then popup = child end
    end
    return menu, popup
end

-- Closes the open list. Returns false when there is none.
function ConSuite.CloseMwbList()
    local _, popup = ConSuite.MwbMenu()
    if not popup then return false end
    popup:DoClick()
    return true
end

-- The top entry of the list, or of everything when there is no list.
local function firstItem( items )
    local best
    for _, item in ipairs( items ) do
        if not item.hidden then
            local listed, bestListed = item.scroller ~= nil, best and best.scroller ~= nil
            if not best or listed and not bestListed
                or listed == bestListed and ( item.y1 < best.y1 or item.y1 == best.y1 and item.x1 < best.x1 ) then best = item end
        end
    end
    return best
end

-- The top category. Nil until the list has slid into view: the buttons at the bottom arrive before it.
local function topCategory( items )
    local best
    for _, item in ipairs( items ) do
        if item.scroller and ( not best or item.y1 < best.y1 or item.y1 == best.y1 and item.x1 < best.x1 ) then best = item end
    end
    if best and best.scroller.VBar:GetScroll() ~= 0 then
        best.scroller.VBar:Stop() -- the menu scrolls to where it was last time
        best.scroller.VBar:SetScroll( 0 )
    end
    return best
end

local function nearestItem( items, x, y )
    local best, bestDistance
    for _, item in ipairs( items ) do
        if not item.hidden then
            local distance = math.abs( ( item.x1 + item.x2 ) / 2 - x ) + math.abs( ( item.y1 + item.y2 ) / 2 - y )
            if not best or distance < bestDistance then best, bestDistance = item, distance end
        end
    end
    return best
end

-- Left and right stay on the same row.
local function sameRow( items, from )
    local row = {}
    for _, item in ipairs( items ) do
        if item.y1 < from.y2 and item.y2 > from.y1 then table.insert( row, item ) end
    end
    return row
end

local function findSelected( items, key )
    local item
    if moved[key] then
        for _, other in ipairs( items ) do
            if other.panel == selected[key] then
                if other.hidden then ConSuite.ScrollToItem( other ) end
                return other
            end
        end
        -- Gone or disabled: the closest one.
        item = lastX and nearestItem( items, lastX, lastY ) or firstItem( items )
    elseif key == current then
        item = topCategory( items )
    else
        item = firstItem( items ) -- chosen anew every frame while the list slides and scrolls into place
    end
    selected[key] = item and item.panel
    return item
end

local function readDirection( state, buttons )
    if bit.band( buttons, bits.up ) ~= 0 then return "up" end
    if bit.band( buttons, bits.down ) ~= 0 then return "down" end
    if bit.band( buttons, bits.left ) ~= 0 then return "left" end
    if bit.band( buttons, bits.right ) ~= 0 then return "right" end
    if usingMouse then return end -- the stick scrolls then
    local x, y = ConSuite.ShapeStick( state.lx, state.ly, ConSuite.cvars.deadzone_left:GetFloat(), 1 )
    if math.max( math.abs( x ), math.abs( y ) ) < STICK_STEP then return end
    if math.abs( y ) >= math.abs( x ) then return y < 0 and "up" or "down" end
    return x < 0 and "left" or "right"
end

local STEPS = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

-- True when the selection should move this frame.
local function stepDirection( now )
    if now ~= direction then
        direction, repeatAt = now, RealTime() + REPEAT_DELAY
        return now ~= nil
    end
    if not now or RealTime() < repeatAt then return false end
    repeatAt = RealTime() + REPEAT_INTERVAL
    return true
end

-- Called once per frame from cl_cursor.lua. Returns true when it handled the pad.
function ConSuite.UpdateMwbMenu( state, buttons, pressed )
    local menu, popup = ConSuite.MwbMenu()
    if not menu or gui.IsGameUIVisible() or IsValid( g_SpawnMenu ) and g_SpawnMenu:IsVisible() or IsValid( g_ContextMenu ) and g_ContextMenu:IsVisible() then
        return false
    end
    if menu ~= current then
        current, selected, moved, hiddenOn = menu, {}, {}, {}
        usingMouse, lastX, lastY, direction = not ConSuite.UsingPad, nil, nil, nil
    end

    local cx, cy = consuite.GetCursor( ScrW(), ScrH() )
    if not usingMouse and cx and lastX and ( math.abs( cx - lastX ) > MOUSE_SLACK or math.abs( cy - lastY ) > MOUSE_SLACK ) then
        usingMouse = true
        showCursor()
    end

    local now = readDirection( state, buttons )
    local step = stepDirection( now )
    if usingMouse then
        if not step then return false end
        usingMouse, step = false, false -- the first press only shows the selection
    end

    if bit.band( pressed, bits.b ) ~= 0 then
        ConSuite.CloseMenu()
        lastX, lastY = nil, nil
        return true
    end

    local items, dropdown = ConSuite.MenuItems( popup or menu )
    local key = dropdown and "dropdown" or popup or menu
    if not dropdown then selected.dropdown, moved.dropdown = nil, nil end
    local item = findSelected( items, key )
    if not item then return true end

    if step then
        local best = ConSuite.PickItem( STEPS[now][1] ~= 0 and sameRow( items, item ) or items, item, STEPS[now][1], STEPS[now][2] )
        moved[key] = true
        if best then
            if best.scroller then ConSuite.ScrollToItem( best ) end
            item, selected[key] = best, best.panel
        end
    end

    local panel = item.panel
    local x, y = ConSuite.PanelCentre( panel )
    if x then
        x, y = math.Round( x ), math.Round( y )
        consuite.SetCursor( ScrW(), ScrH(), x, y )
        lastX, lastY = x, y
    end
    hideCursorOn( panel )
    hideCursorOn( vgui.GetHoveredPanel() )

    -- A category has its attachment's button in `inUsePanel`, which is disabled when there is nothing to remove.
    local equipped = key == menu and ( panel.inUsePanel or panel.LastAttachmentIndex and panel )
    if equipped and bit.band( pressed, bits.x ) ~= 0 then
        moved[key] = true
        if IsValid( equipped ) and equipped:IsEnabled() then equipped:DoClick() end
    elseif bit.band( pressed, PRESS ) ~= 0 then
        moved[key] = true
        if panel.DoClickInternal then panel:DoClickInternal() end
        if panel.DoClick then panel:DoClick() end
        if dropdown then CloseDermaMenus() end
    elseif bit.band( pressed, RIGHT ) ~= 0 and panel.DoRightClick then
        panel:DoRightClick()
    end
    return true
end
