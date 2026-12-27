-- Movement, look, shooting and actions.
local function peakSpeed( time )
    local peak, stop = 0, SysTime() + time
    while SysTime() < stop do peak = math.max( peak, LocalPlayer():GetVelocity():Length2D() ) wait( 0 ) end
    return peak
end
local function turnRate( axis, time )
    local ply, last, total, start = LocalPlayer(), LocalPlayer():EyeAngles(), 0, SysTime()
    while SysTime() - start < time do
        wait( 0 )
        local now = ply:EyeAngles()
        total = total + math.AngleDifference( now[axis], last[axis] )
        last = now
    end
    return total / ( SysTime() - start )
end

local function run()
    local ply = LocalPlayer()
    RunConsoleCommand( "joystick", "1" )
    wait( 0.1 )
    if not begin() then return end
    check( "engine joystick turned off", GetConVar( "joystick" ):GetInt() == 0 )

    local walk, sprint = ply:GetWalkSpeed(), ply:GetRunSpeed()
    pad.lx = 0.1 near( "stick drift ignored", peakSpeed( 0.3 ), 0, 1 ) pad.lx = 0
    faceOpen() pad.ly = -1
    near( "walk, full stick", peakSpeed( 0.8 ), walk, walk * 0.05 )
    pad.ly = -0.5 wait( 0.5 )
    near( "walk, half stick", peakSpeed( 0.3 ), walk * ( 0.5 - 0.15 ) / 0.8, walk * 0.06 )
    check( "IN_FORWARD set at half stick", serverKey( IN_FORWARD ) )
    faceOpen() pad.ly = -1 tap( "ls" )
    near( "sprint toggle", peakSpeed( 1 ), sprint, sprint * 0.05 )
    pad.ly = 0 wait( 0.6 ) faceOpen() pad.ly = -1
    near( "sprint ends when the stick is released", peakSpeed( 0.8 ), walk, walk * 0.05 )
    pad.ly = 0 wait( 0.4 )

    ply:SetEyeAngles( Angle( 0, 0, 0 ) ) wait( 0.05 )
    pad.rx = 1 near( "look right deg/s", turnRate( "y", 1 ), -200, 6 ) pad.rx = 0
    pad.ry = -1 near( "look up deg/s", turnRate( "p", 0.4 ), -130, 8 ) pad.ry = 0
    RunConsoleCommand( "consuite_invert_y", "1" ) wait( 0.1 )
    pad.ry = -1 near( "look inverted deg/s", turnRate( "p", 0.4 ), 130, 8 ) pad.ry = 0
    RunConsoleCommand( "consuite_invert_y", "0" )

    local pistol = ply:GetWeapon( "weapon_pistol" )
    input.SelectWeapon( pistol ) wait( 1.2 )
    check( "pistol out", ply:GetActiveWeapon() == pistol )
    local clip = pistol:Clip1()
    set( "rt", true ) wait( 0 ) set( "rt", false ) wait( 0.4 )
    check( "one-frame trigger press fires once", pistol:Clip1() == clip - 1, clip .. " -> " .. pistol:Clip1() )
    tap( "b" ) wait( 2 )
    check( "reload", pistol:Clip1() == clip, pistol:Clip1() )
    set( "lt", true ) wait( 0.25 ) local aim = serverKey( IN_ATTACK2 )
    set( "lt", false ) wait( 0.25 )
    check( "secondary attack held and released", aim and not serverKey( IN_ATTACK2 ) )

    set( "a", true ) local up = false
    for _ = 1, 20 do wait( 0.01 ) up = up or ply:GetVelocity().z > 50 end
    set( "a", false ) wait( 0.8 )
    check( "jump", up )
    tap( "rs" ) wait( 0.6 ) local ducked = ply:Crouching()
    tap( "rs" ) wait( 0.6 )
    check( "crouch toggle", ducked and not ply:Crouching() )
    tap( "y" ) wait( 0.3 ) local on = ply:FlashlightIsOn()
    tap( "y" ) wait( 0.3 )
    check( "flashlight", on and not ply:FlashlightIsOn() )

    local before = ply:GetActiveWeapon()
    tap( "rb", 0.05 ) wait( 0.7 ) local one = ply:GetActiveWeapon()
    tap( "rb", 0.05 ) wait( 0.7 ) local two = ply:GetActiveWeapon()
    tap( "lb", 0.02 ) tap( "lb", 0.02 ) wait( 0.7 )
    check( "next weapon twice, then two quick presses back", one ~= before and two ~= one and two ~= before and ply:GetActiveWeapon() == before,
        table.concat( { before:GetClass(), one:GetClass(), two:GetClass(), ply:GetActiveWeapon():GetClass() }, " " ) )

    tap( "down" ) wait( 0.3 ) local clipping = ply:GetMoveType() == MOVETYPE_NOCLIP
    tap( "down" ) wait( 0.5 )
    check( "noclip", clipping and ply:GetMoveType() ~= MOVETYPE_NOCLIP )

    local shown, hidden = 0, 0
    hook.Add( "ScoreboardShow", "consuite_test", function() shown = shown + 1 end )
    hook.Add( "ScoreboardHide", "consuite_test", function() hidden = hidden + 1 end )
    set( "back", true ) wait( 0.5 )
    check( "scoreboard stays open while held", shown == 1 and hidden == 0, shown .. " " .. hidden )
    set( "back", false ) wait( 0.3 )
    check( "scoreboard closes on release", hidden == 1, hidden )

    input.SelectWeapon( pistol ) wait( 1 )
    clip = pistol:Clip1()
    local frame = vgui.Create( "DFrame" )
    frame:SetSize( 300, 200 ) frame:Center() frame:MakePopup() wait( 0.1 )
    pad.ly = -1 set( "rt", true ) wait( 0.4 )
    check( "no firing or movement in a menu", pistol:Clip1() == clip and ply:GetVelocity():Length2D() < 1 )
    pad.ly = 0 frame:Remove() wait( 0.4 )
    check( "button held while the menu closed is ignored", pistol:Clip1() == clip )
    set( "rt", false ) wait( 0.1 ) set( "rt", true ) wait( 0.1 ) set( "rt", false ) wait( 0.3 )
    check( "fires again after release", pistol:Clip1() < clip )

    ConSuite.UsingPad = false set( "x", true ) wait( 0.05 ) set( "x", false )
    check( "pad becomes the active device", ConSuite.UsingPad )
    RunConsoleCommand( "consuite_tap_left", "jump" ) wait( 0.1 )
    set( "left", true ) up = false
    for _ = 1, 20 do wait( 0.01 ) up = up or ply:GetVelocity().z > 50 end
    set( "left", false ) RunConsoleCommand( "consuite_tap_left", "none" )
    check( "rebind", up )

    RunConsoleCommand( "consuite_enabled", "0" ) wait( 0.3 )
    check( "engine joystick restored when disabled", GetConVar( "joystick" ):GetInt() == 1 )
    pad.rx = 1 near( "disabled: no look", turnRate( "y", 0.3 ), 0, 0.1 ) pad.rx = 0
    RunConsoleCommand( "consuite_enabled", "1" )
    RunConsoleCommand( "joystick", "0" )
    wait( 0.2 )
    log( "failures", failures, "focus at end", system.HasFocus() )
end

start( run )
