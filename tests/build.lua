-- Physgun and toolgun controls.
local function run()
    if not begin() then return end
    local ply = LocalPlayer()
    faceOpen() ply:SetEyeAngles( Angle( 0, ply:EyeAngles().y, 0 ) ) wait( 0.1 )
    RunConsoleCommand( "consuite_test_prop" ) wait( 0.5 )
    local prop = ply:GetNW2Entity( "consuite_test_prop" )
    local physgun = ply:GetWeapon( "weapon_physgun" )
    input.SelectWeapon( physgun ) wait( 1.2 )
    check( "ready", IsValid( prop ) and ply:GetActiveWeapon() == physgun )
    check( "nothing held yet", ConSuite.HeldProp() == nil )

    RunConsoleCommand( "physgun_wheelspeed", "10000" ) wait( 0.2 ) -- run.sh restores config.cfg
    set( "rt", true ) wait( 0.6 )
    check( "prop held", ConSuite.HeldProp() == prop, tostring( ConSuite.HeldProp() ) )

    local function distance() return ( prop:WorldSpaceCenter() - ply:GetShootPos() ):Length() end
    local view, move = ply:EyeAngles(), ply:GetMoveType()
    local function sameView() return math.abs( math.AngleDifference( view.y, ply:EyeAngles().y ) ) + math.abs( view.p - ply:EyeAngles().p ) < 0.2 end
    -- Sums small steps, so that turns past 180 degrees still count.
    local function turned( time )
        local last, total, stop = prop:GetAngles(), 0, SysTime() + time
        while SysTime() < stop do
            wait( 0.03 )
            local now = prop:GetAngles()
            total = total + math.deg( math.acos( math.Clamp( ( last:Forward():Dot( now:Forward() ) + last:Right():Dot( now:Right() ) + last:Up():Dot( now:Up() ) - 1 ) / 2, -1, 1 ) ) )
            last = now
        end
        return total / time
    end

    set( "lb", true ) wait( 0.1 ) pad.rx = 1 wait( 1.1 )
    near( "rotation with L1, sideways, deg/s", turned( 0.5 ), 600, 60 ) pad.rx = 0 wait( 0.2 )
    pad.ry = 1 wait( 1.1 ) near( "rotation with L1, up and down, deg/s", turned( 0.5 ), 600, 60 ) pad.ry = 0
    check( "wheel stays closed", not ConSuite.WheelOpen() )
    set( "lb", false ) wait( 0.3 )
    check( "view does not turn while rotating", sameView(), tostring( view ) .. " -> " .. tostring( ply:EyeAngles() ) )
    check( "still held", ConSuite.HeldProp() == prop )

    set( "rb", true ) wait( 0.6 )
    local function push( rx, ry, time )
        local from = prop:GetAngles()
        pad.rx, pad.ry = rx, ry wait( time ) pad.rx, pad.ry = 0, 0 wait( 0.5 )
        local now = prop:GetAngles()
        return math.deg( math.acos( math.Clamp( ( from:Forward():Dot( now:Forward() ) + from:Right():Dot( now:Right() ) + from:Up():Dot( now:Up() ) - 1 ) / 2, -1, 1 ) ) )
    end
    for i = 1, 3 do near( "R1 push " .. i .. " turns one step", push( 0.9, 0.3, 0.1 ), GetConVar( "gm_snapangles" ):GetFloat(), 3 ) end
    near( "R1 held turns three steps", push( 0.9, 0, 0.62 ), GetConVar( "gm_snapangles" ):GetFloat() * 3, 3 )
    local a, snap, off = prop:GetAngles(), GetConVar( "gm_snapangles" ):GetFloat(), 0
    for _, v in ipairs( { a.p, a.y, a.r } ) do off = math.max( off, math.abs( v - math.Round( v / snap ) * snap ) ) end
    check( "R1 snaps to gm_snapangles", off < 2, ( "%.1f %.1f %.1f, step %d" ):format( a.p, a.y, a.r, snap ) )
    set( "rb", false ) wait( 0.3 )
    check( "R1 does not switch weapons", ply:GetActiveWeapon() == physgun )

    local function wheelSpeed() return GetConVar( "physgun_wheelspeed" ):GetFloat() end
    check( "wheel speed is 25 while held", wheelSpeed() == 25, wheelSpeed() )
    local d0 = distance()
    set( "up", true ) wait( 0.6 ) set( "up", false ) wait( 0.4 ) local d1 = distance()
    near( "D-pad up pushes away, units in 0.6 s", d1 - d0, 250, 60 )
    set( "down", true ) wait( 0.6 ) set( "down", false ) wait( 0.4 ) local d2 = distance()
    near( "D-pad down pulls closer, units in 0.6 s", d1 - d2, 250, 60 )
    check( "no noclip or undo", ply:GetMoveType() == move and IsValid( prop ) )
    pad.rx = 1 wait( 0.2 ) pad.rx = 0 wait( 0.1 )
    check( "right stick looks again", not sameView() and ConSuite.HeldProp() == prop )

    tap( "lt", 0.1 ) set( "rt", false ) wait( 0.5 )
    check( "L2 freezes the prop", not prop:GetNW2Bool( "consuite_test_moves", true ) )
    check( "released", ConSuite.HeldProp() == nil )
    check( "own wheel speed is back after the drop", wheelSpeed() == 10000 and cookie.GetString( "consuite_restore_wheelspeed" ) == nil, wheelSpeed() )
    consuite.InjectButton( MOUSE_LEFT, true, 2 ) wait( 0.6 )
    check( "own wheel speed is kept when the mouse holds the prop", ConSuite.HeldProp() == prop and not ConSuite.UsingPad and wheelSpeed() == 10000, tostring( ConSuite.HeldProp() ) .. " " .. wheelSpeed() )
    consuite.InjectButton( MOUSE_LEFT, false, 2 ) wait( 0.5 )
    set( "lb", true ) wait( 0.35 ) check( "L1 opens the weapon wheel again", ConSuite.WheelOpen() )
    tap( "b", 0.05 ) set( "lb", false ) wait( 0.2 )

    -- toolgun
    check( "Advanced Toolgun loaded", ConSuite.HasToolList() )
    local toolgun = ply:GetWeapon( "gmod_tool" )
    input.SelectWeapon( toolgun ) wait( 1.2 )
    local function mode() return GetConVar( "gmod_toolmode" ):GetString() end
    local undone = ply:GetMoveType()
    set( "rb", true ) wait( 0.4 ) check( "R1 hold opens the tool list", ConSuite.ToolsOpen() )
    local m0 = mode()
    tap( "down", 0.05 ) wait( 0.4 ) local m1 = mode()
    tap( "down", 0.05 ) wait( 0.4 ) local m2 = mode()
    tap( "up", 0.05 ) wait( 0.4 )
    check( "D-pad down and up pick tools", m1 ~= m0 and m2 ~= m1 and mode() == m1, table.concat( { m0, m1, m2, mode() }, " " ) )
    local steps, last = 0, mode()
    set( "down", true ) local stop = SysTime() + 1
    while SysTime() < stop do wait( 0 ) if mode() ~= last then steps, last = steps + 1, mode() end end
    set( "down", false ) wait( 0.4 )
    check( "holding the D-pad repeats", steps >= 4, steps )
    check( "toolgun uses the picked tool", ply:GetActiveWeapon():GetMode() == mode() and AdvToolgun.Session.activeTool == mode(), mode() )
    tap( "left", 0.05 ) wait( 0.3 ) check( "D-pad left opens Favorites", AdvToolgun.Session.tab == "favorites", AdvToolgun.Session.tab )
    tap( "right", 0.05 ) wait( 0.3 ) check( "D-pad right leaves the tab", AdvToolgun.Session.tab ~= "favorites", AdvToolgun.Session.tab )
    check( "no menu, undo or noclip", not g_SpawnMenu:IsVisible() and not g_ContextMenu:IsVisible() and ply:GetMoveType() == undone )
    set( "rb", false ) wait( 0.6 )
    check( "releasing R1 closes it and keeps the toolgun", not ConSuite.ToolsOpen() and ply:GetActiveWeapon():GetClass() == "gmod_tool" )
    tap( "rb", 0.05 ) wait( 0.7 )
    check( "R1 tap still switches weapons", ply:GetActiveWeapon():GetClass() ~= "gmod_tool", ply:GetActiveWeapon():GetClass() )
    log( "failures", failures, "focus at end", system.HasFocus() )
end

start( run )
