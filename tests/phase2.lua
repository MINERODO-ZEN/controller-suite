-- Weapon wheel, presets, spawn menu, context menu, pause menu and cursor.
local function glide( finger, dx, dy, time )
    local steps = math.max( 1, math.floor( time / 0.02 ) )
    for _ = 1, steps do finger.x, finger.y = finger.x + dx / steps, finger.y + dy / steps wait( 0.02 ) end
end

local function run()
    if not begin() then return end
    local ply = LocalPlayer()
    local pistol = ply:GetWeapon( "weapon_pistol" )
    input.SelectWeapon( pistol ) wait( 1 )

    -- wheel
    set( "lb", true ) wait( 0.1 )
    check( "wheel waits for the hold time", not ConSuite.WheelOpen() )
    wait( 0.2 ) check( "wheel opens on hold", ConSuite.WheelOpen() )
    local yaw = ply:EyeAngles().y
    pad.ry = 1 wait( 0.2 ) pad.ry = 0
    check( "no look with the wheel open", math.abs( math.AngleDifference( yaw, ply:EyeAngles().y ) ) < 0.1 and math.abs( ply:EyeAngles().p ) < 60 )
    set( "lb", false ) wait( 0.6 )
    local picked = ply:GetActiveWeapon()
    check( "wheel selects the slot pointed at", not ConSuite.WheelOpen() and picked ~= pistol, picked:GetClass() )
    set( "lb", true ) wait( 0.3 ) tap( "rb", 0.05 ) set( "lb", false ) wait( 0.6 )
    check( "RB steps inside the slot", ply:GetActiveWeapon():GetSlot() == picked:GetSlot(), ply:GetActiveWeapon():GetClass() )
    local before = ply:GetActiveWeapon()
    set( "lb", true ) wait( 0.3 ) pad.ry = -1 wait( 0.1 ) pad.ry = 0 tap( "b", 0.05 ) set( "lb", false ) wait( 0.6 )
    check( "B cancels the wheel", ply:GetActiveWeapon() == before )
    tap( "lb", 0.05 ) wait( 0.6 )
    check( "L1 tap still switches", ply:GetActiveWeapon() ~= before )
    RunConsoleCommand( "consuite_preset", "wheel" ) wait( 0.1 )
    set( "lb", true ) wait( 0.05 ) check( "wheel preset opens at once", ConSuite.WheelOpen() ) set( "lb", false ) wait( 0.2 )
    RunConsoleCommand( "consuite_preset", "default" ) wait( 0.1 )

    -- stock spawn menu
    RunConsoleCommand( "consuite_tap_left", "spawnmenu_stock" ) wait( 0.1 )
    tap( "left", 0.1 ) wait( 0.3 )
    check( "spawn menu opens and stays open", g_SpawnMenu:IsVisible() )
    input.SetCursorPos( ScrW() / 2, ScrH() / 2 ) wait( 0.1 )
    local x0, y0 = input.GetCursorPos()
    pad.rx = 1 wait( 0.25 ) pad.rx = 0 wait( 0.05 )
    local x1, y1 = input.GetCursorPos()
    check( "stick moves the cursor right", x1 > x0 + 50 and math.abs( y1 - y0 ) <= 2, ( x1 - x0 ) .. " px" )
    fingers[1] = { down = true, x = 0.6, y = 0.3 } wait( 0.1 )
    glide( fingers[1], -0.2, 0.2, 0.3 ) wait( 0.05 ) fingers[1].down = false wait( 0.05 )
    local x2, y2 = input.GetCursorPos()
    near( "touchpad moves the cursor, x", x2 - x1, -0.2 * ScrW(), 6 )
    near( "touchpad moves the cursor, y", y2 - y1, 0.2 * ScrW() * 0.5, 6 )
    local tab = g_SpawnMenu:GetCreationMenu():GetActiveTab()
    tap( "rb", 0.05 ) wait( 0.4 ) local other = g_SpawnMenu:GetCreationMenu():GetActiveTab()
    tap( "lb", 0.05 ) wait( 0.4 )
    check( "RB and LB switch tabs", other ~= tab and g_SpawnMenu:GetCreationMenu():GetActiveTab() == tab )
    local moves, hits = "", 0
    for _, id in ipairs( { "down", "down", "right", "right", "up", "left", "down", "right" } ) do
        local ox, oy = input.GetCursorPos()
        tap( id, 0.05 ) wait( 0.35 )
        local nx, ny = input.GetCursorPos()
        local hovered = vgui.GetHoveredPanel()
        if ( nx ~= ox or ny ~= oy ) and IsValid( hovered ) and hovered:HasParent( g_SpawnMenu ) then hits = hits + 1 end
        moves = moves .. ( "%s:%s(%d,%d) " ):format( id, IsValid( hovered ) and tostring( hovered.ClassName ) or "-", nx, ny )
    end
    check( "D-pad moves through the spawn menu", hits >= 6 and g_SpawnMenu:IsVisible(), hits .. "/8 " .. moves )
    tap( "b", 0.05 ) wait( 0.4 ) tap( "right", 0.05 ) wait( 0.4 )
    check( "context menu opens", g_ContextMenu:IsVisible() and not g_SpawnMenu:IsVisible() )
    pad.ly = -1 wait( 0.5 ) local speed = ply:GetVelocity():Length2D() pad.ly = 0
    check( "walking works in the context menu", speed > 100, speed )
    tap( "b", 0.05 ) wait( 0.4 )
    check( "B closes the context menu", not g_ContextMenu:IsVisible() )
    tap( "left", 0.05 ) wait( 0.4 ) tap( "b", 0.05 ) wait( 0.4 )
    check( "B closes the spawn menu", not g_SpawnMenu:IsVisible() )

    -- clicks
    local frame, clicks, wheel = vgui.Create( "DFrame" ), {}, 0
    frame:SetSize( 400, 300 ) frame:Center() frame:MakePopup()
    local button = frame:Add( "DButton" ) button:Dock( FILL )
    button.DoClick = function() table.insert( clicks, "L" ) end
    button.DoRightClick = function() table.insert( clicks, "R" ) end
    button.OnMouseWheeled = function( _, d ) wheel = wheel + d return true end
    wait( 0.2 ) input.SetCursorPos( ScrW() / 2, ScrH() / 2 ) wait( 0.2 )
    tap( "a" ) tap( "x" ) tap( "rt" ) tap( "lt" )
    fingers[1] = { down = true, x = 0.25, y = 0.5 } wait( 0.05 ) tap( "touch" ) fingers[1].down = false wait( 0.05 )
    fingers[1] = { down = true, x = 0.75, y = 0.5 } wait( 0.05 ) tap( "touch" ) fingers[1].down = false wait( 0.1 )
    check( "A X RT LT, touchpad left and right press", table.concat( clicks ) == "LRLRLR", table.concat( clicks ) )
    fingers[1], fingers[2] = { down = true, x = 0.4, y = 0.3 }, { down = true, x = 0.6, y = 0.3 } wait( 0.05 )
    for _ = 1, 10 do for _, f in ipairs( fingers ) do f.y = f.y + 0.02 end wait( 0.02 ) end
    fingers[1].down, fingers[2].down = false, false wait( 0.05 )
    check( "two fingers scroll", math.abs( wheel ) >= 3, wheel )
    set( "a", true ) wait( 0.1 ) check( "input.IsMouseDown while A is held", input.IsMouseDown( MOUSE_LEFT ) )
    set( "a", false ) wait( 0.1 ) check( "released", not input.IsMouseDown( MOUSE_LEFT ) )
    tap( "b", 0.05 ) wait( 0.2 ) check( "B closes a window", not IsValid( frame ) or not frame:IsVisible() )
    if IsValid( frame ) then frame:Remove() end

    -- D-pad on a known layout: a 3x3 grid, a long list, a slider and a dropdown
    frame = vgui.Create( "DFrame" ) frame:SetSize( 700, 400 ) frame:Center() frame:MakePopup()
    local grid = {}
    for row = 1, 3 do for col = 1, 3 do
        local b = frame:Add( "DButton" ) b:SetPos( 20 + ( col - 1 ) * 110, 40 + ( row - 1 ) * 50 ) b:SetSize( 100, 40 )
        b.id = row .. col grid[b.id] = b
    end end
    local list = frame:Add( "DScrollPanel" ) list:SetPos( 380, 40 ) list:SetSize( 300, 140 )
    for i = 1, 30 do local b = list:Add( "DButton" ) b:Dock( TOP ) b:SetTall( 24 ) b.id = "row" .. i end
    local slider = frame:Add( "DSlider" ) slider:SetPos( 20, 220 ) slider:SetSize( 320, 20 ) slider:SetSlideX( 0.5 )
    slider.Knob.id = "knob"
    local combo = frame:Add( "DComboBox" ) combo:SetPos( 20, 280 ) combo:SetSize( 200, 24 ) combo.id = "combo"
    combo:SetSortItems( false ) combo:AddChoice( "one" ) combo:AddChoice( "two" ) combo:AddChoice( "three" )
    wait( 0.2 )
    consuite.SetCursor( ScrW(), ScrH(), grid["11"]:LocalToScreen( 50, 20 ) ) wait( 0.1 )
    local function step( id, want, name )
        tap( id, 0.05 ) wait( 0.3 )
        local p = vgui.GetHoveredPanel()
        check( name or "D-pad " .. id .. " to " .. want, IsValid( p ) and p.id == want, IsValid( p ) and tostring( p.id or p.ClassName ) or "nothing" )
    end
    step( "right", "12" ) step( "down", "22" ) step( "left", "21" ) step( "up", "11" )
    step( "right", "12" ) step( "right", "13" ) step( "right", "row1" ) step( "down", "row2" )
    for _ = 1, 9 do tap( "down", 0.05 ) wait( 0.05 ) end wait( 0.3 )
    local p = vgui.GetHoveredPanel()
    check( "D-pad scrolls the list", IsValid( p ) and p.id == "row11" and list:GetVBar():GetScroll() > 0, IsValid( p ) and p.id )
    set( "down", true ) wait( 1.2 ) set( "down", false ) wait( 0.3 ) p = vgui.GetHoveredPanel()
    check( "holding the D-pad repeats", IsValid( p ) and isstring( p.id ) and ( tonumber( p.id:match( "row(%d+)" ) ) or 0 ) >= 15, IsValid( p ) and p.id )
    consuite.SetCursor( ScrW(), ScrH(), grid["32"]:LocalToScreen( 50, 20 ) ) wait( 0.1 )
    step( "down", "knob" )
    set( "a", true ) wait( 0.1 ) set( "right", true ) wait( 0.4 ) set( "right", false ) set( "a", false ) wait( 0.1 )
    check( "D-pad drags a slider while A is held", slider:GetSlideX() > 0.55, slider:GetSlideX() )
    step( "down", "combo" )
    tap( "a" ) wait( 0.3 ) tap( "down", 0.05 ) wait( 0.3 ) tap( "down", 0.05 ) wait( 0.3 ) tap( "a" ) wait( 0.3 )
    check( "D-pad picks from a dropdown", combo:GetSelected() == "two", combo:GetSelected() )
    consuite.SetCursor( ScrW(), ScrH(), combo:LocalToScreen( 100, 12 ) ) wait( 0.1 )
    tap( "a" ) wait( 0.3 ) check( "dropdown open again", ConSuite.IsDropdownOpen() )
    tap( "b", 0.05 ) wait( 0.2 )
    check( "B closes only the dropdown", not ConSuite.IsDropdownOpen() and IsValid( frame ), tostring( ConSuite.IsDropdownOpen() ) .. " " .. tostring( IsValid( frame ) ) )
    if IsValid( frame ) then frame:Remove() end wait( 0.2 )

    -- noclip
    tap( "down" ) wait( 0.4 )
    local function travel( deg, amount )
        ply:SetEyeAngles( Angle( 0, 0, 0 ) )
        pad.lx, pad.ly = math.cos( math.rad( deg ) ) * amount, -math.sin( math.rad( deg ) ) * amount wait( 0.3 )
        local from, time = ply:GetPos(), CurTime() wait( 0.25 )
        local d = ( ply:GetPos() - from ) / ( CurTime() - time )
        pad.lx, pad.ly = -pad.lx, -pad.ly wait( 0.55 ) pad.lx, pad.ly = 0, 0 wait( 0.1 )
        return math.deg( math.atan2( d.x, -d.y ) ), d:Length()
    end
    local full
    for _, deg in ipairs( { 0, 10, 30, 100, -20 } ) do
        local got, speed = travel( deg, 1 )
        full = full or speed
        near( "noclip direction at " .. deg .. " deg", got, deg, 2 )
        near( "noclip speed", speed, full, full * 0.05 )
    end
    local got, speed = travel( 10, 0.55 )
    near( "noclip direction, half stick", got, 10, 2 )
    near( "noclip speed, half stick", speed, full * 0.5, full * 0.05 )
    check( "view not turned by noclip", math.abs( ply:EyeAngles().y ) < 0.1 )
    pad.ly = -1 set( "ls", true ) wait( 0.05 ) set( "ls", false ) wait( 0.3 )
    check( "noclip sprint", ply:GetVelocity():Length() > full * 2, ply:GetVelocity():Length() )
    pad.ly = 1 wait( 0.35 ) pad.ly = 0
    tap( "down" )

    tap( "start", 0.05 ) wait( 0.6 ) check( "Options opens the pause menu", gui.IsGameUIVisible() )
    consuite.SetCursor( ScrW(), ScrH(), ScrW() / 2, ScrH() / 2 ) wait( 0.1 )
    local px = consuite.GetCursor( ScrW(), ScrH() ) pad.rx = 1 wait( 0.2 ) pad.rx = 0 wait( 0.05 )
    local moved = consuite.GetCursor( ScrW(), ScrH() ) - px
    check( "stick moves the cursor in the pause menu", moved > 50, moved )
    tap( "start", 0.05 ) wait( 0.6 ) check( "Options closes it", not gui.IsGameUIVisible() )
    tap( "start", 0.05 ) wait( 0.4 ) tap( "b", 0.05 ) wait( 0.4 ) check( "B closes it", not gui.IsGameUIVisible() )
    log( "failures", failures, "focus at end", system.HasFocus() )
end

start( run )
