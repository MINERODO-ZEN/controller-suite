-- Xbox impulse triggers: records what would be sent to the trigger motors.
local pads = { { slot = 1, name = "Simulated", type = "xboxone", transport = "wired", steam_virtual = false, touchpads = 0, trigger_rumble = true } }
local leftPeak, rightPeak, sends, lastLeft, lastRight = 0, 0, 0, 0, 0
local function clear() leftPeak, rightPeak, sends = 0, 0, 0 end
local function result() return ( "left %.2f right %.2f, %d updates" ):format( leftPeak, rightPeak, sends ) end

local function run()
    if not begin() then return end
    local ply = LocalPlayer()
    RunConsoleCommand( "consuite_feedback", "1" )
    RunConsoleCommand( "consuite_trigger_rumble", "1" )
    consuite.RumbleTriggers = function( _, left, right )
        leftPeak, rightPeak, sends = math.max( leftPeak, left ), math.max( rightPeak, right ), sends + 1
        lastLeft, lastRight = left, right
        return true
    end
    consuite.GetPads = function() return pads end
    wait( 1.2 )
    pad.rx = 1 wait( 0.05 ) pad.rx = 0 wait( 0.05 )
    check( "pad reports impulse triggers", ConSuite.GetPad() and ConSuite.GetPad().trigger_rumble == true, ConSuite.ImpulseStatus() )

    clear() ConSuite.PulseTrigger( "lt", 1, 0.3 ) wait( 0.15 )
    check( "left trigger pulses alone", leftPeak > 0.2 and rightPeak == 0, result() )
    wait( 0.4 )
    check( "motors end at zero", lastLeft == 0 and lastRight == 0, result() )
    clear() ConSuite.PulseTrigger( "rt", 1, 0.3 ) wait( 0.15 )
    check( "right trigger pulses alone", rightPeak > 0.2 and leftPeak == 0, result() )
    wait( 0.4 )
    clear() ConSuite.PulseTrigger( "both", 0.7, 0.3 ) wait( 0.15 )
    check( "both triggers pulse", leftPeak > 0.1 and rightPeak > 0.1, result() )
    wait( 0.4 )

    RunConsoleCommand( "consuite_test_arm" ) wait( 0.5 )
    faceOpen()
    local pistol = ply:GetWeapon( "weapon_pistol" )
    input.SelectWeapon( pistol ) wait( 1.1 )
    pad.rx = 1 wait( 0.05 ) pad.rx = 0 wait( 0.05 )
    clear() set( "rt", true ) wait( 0.06 ) set( "rt", false ) wait( 0.4 )
    check( "pistol pulses the right trigger", rightPeak > 0.15 and sends > 0, result() )
    clear() wait( 0.3 )

    clear() pad.rt = 0.32 wait( 0.12 )
    check( "partial pull gives pre-shot resistance", rightPeak > 0.1, result() )
    pad.rt = 0 wait( 0.2 )

    local maxClip = pistol:GetMaxClip1()
    pistol:SetClip1( maxClip ) wait( 0.05 )
    clear() ConSuite.PulseTrigger( "rt", 0.5, 0.12, true ) wait( 0.06 )
    local fullPeak = rightPeak
    wait( 0.25 )
    pistol:SetClip1( 1 ) wait( 0.05 )
    clear() ConSuite.PulseTrigger( "rt", 0.5, 0.12, true ) wait( 0.06 )
    check( "low ammo increases trigger intensity", fullPeak > 0.1 and rightPeak > fullPeak * 1.15, ( "%.2f -> %.2f" ):format( fullPeak, rightPeak ) )
    pistol:SetClip1( maxClip ) wait( 0.05 ) clear() wait( 0.25 )

    local smg = ply:GetWeapon( "weapon_smg1" )
    input.SelectWeapon( smg ) wait( 1.1 )
    clear() set( "lt", true ) wait( 0.06 ) set( "lt", false ) wait( 0.6 )
    check( "SMG alt fire pulses the left trigger", leftPeak > 0.15 and rightPeak == 0, result() )

    smg:SetClip1( smg:GetMaxClip1() ) wait( 0.05 )
    clear() ConSuite.PulseTrigger( "rt", 0.4, 0.12, true ) wait( 0.06 )
    local firstPeak = rightPeak
    wait( 0.4 )
    for _ = 1, 20 do ConSuite.PulseTrigger( "rt", 0.4, 0.12, true ) wait( 0.06 ) end
    clear()
    for _ = 1, 10 do ConSuite.PulseTrigger( "rt", 0.4, 0.12, true ) wait( 0.06 ) end
    check( "auto fire ramps trigger intensity", firstPeak > 0.1 and rightPeak > firstPeak * 1.4, ( "%.2f -> %.2f" ):format( firstPeak, rightPeak ) )
    clear() wait( 0.4 )

    RunConsoleCommand( "consuite_trigger_rumble", "0" ) wait( 0.1 ) clear()
    ConSuite.PulseTrigger( "rt", 1, 0.3 ) wait( 0.2 )
    check( "strength 0 turns impulse triggers off", sends == 0, result() )
    RunConsoleCommand( "consuite_trigger_rumble", "1" ) wait( 0.1 )

    RunConsoleCommand( "consuite_feedback", "0" ) wait( 0.1 ) clear()
    ConSuite.PlayEffect( "pistol", nil, nil, "rt" ) wait( 0.2 )
    check( "feedback off leaves triggers quiet", sends == 0, result() )
    RunConsoleCommand( "consuite_feedback", "1" ) wait( 0.1 )
    log( "failures", failures )
end

start( run )
