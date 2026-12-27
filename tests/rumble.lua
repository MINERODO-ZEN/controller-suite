-- Rumble for HL2 weapons and explosions. Records what would be sent to the pad.
local peakLow, peakHigh, sends, lastLow, lastHigh = 0, 0, 0, 0, 0
local function clear() peakLow, peakHigh, sends = 0, 0, 0 end
local function matches( name, scale )
    local e = ConSuite.Effects[name]
    return math.abs( peakLow - e.low * ( scale or 1 ) ) < 0.06 and math.abs( peakHigh - e.high * ( scale or 1 ) ) < 0.06
end
local function result() return ( "low %.2f high %.2f, %d updates" ):format( peakLow, peakHigh, sends ) end

local function run()
    if not begin() then return end
    consuite.Rumble = function( _, low, high ) peakLow, peakHigh, sends = math.max( peakLow, low ), math.max( peakHigh, high ), sends + 1 lastLow, lastHigh = low, high return true end
    local ply = LocalPlayer()
    local sounds = {}
    hook.Add( "EntityEmitSound", "consuite_test", function( d ) if d.SoundName:lower():find( "expl", 1, true ) then table.insert( sounds, tostring( d.OriginalSoundName ) ) end end )
    RunConsoleCommand( "consuite_feedback", "1" ) RunConsoleCommand( "consuite_test_arm" ) wait( 0.5 )
    faceOpen()
    local yaw = ply:EyeAngles().y
    pad.rx = 1 wait( 0.05 ) pad.rx = 0 -- makes the pad the active device

    local function fire( class, button, effect, pitch, time )
        local weapon = ply:GetWeapon( class )
        if not IsValid( weapon ) then check( class, false, "missing" ) return end
        if ply:GetActiveWeapon() ~= weapon then
            clear() input.SelectWeapon( weapon ) wait( 1.1 )
            check( class .. " deploy is silent", sends == 0, sends > 0 and result() or "" )
        end
        ply:SetEyeAngles( Angle( pitch or -10, yaw, 0 ) ) wait( 0.1 )
        clear() set( button, true ) wait( 0.06 ) set( button, false ) wait( time or 0.45 )
        check( class .. " " .. button .. " plays " .. effect, matches( effect ), result() )
    end
    fire( "weapon_pistol", "rt", "pistol" )
    clear() tap( "b" ) wait( 1.6 ) check( "reload is silent", sends == 0, result() )
    fire( "weapon_357", "rt", "magnum" )
    fire( "weapon_smg1", "rt", "smg" )
    fire( "weapon_smg1", "lt", "launcher", -40, 0.3 ) wait( 1.5 )
    fire( "weapon_ar2", "rt", "rifle" )
    fire( "weapon_ar2", "lt", "energy_ball", -40, 0.9 )
    fire( "weapon_shotgun", "rt", "shotgun", nil, 1 )
    clear() tap( "lt", 0.1 ) wait( 0.5 ) check( "shotgun lt alone does nothing", sends == 0, result() )
    set( "lt", true ) wait( 0.1 ) fire( "weapon_shotgun", "rt", "shotgun_double" ) set( "lt", false )
    -- One pulse per shot, with each trigger also working alone.
    local pulses, play = {}, ConSuite.PlayEffect
    ConSuite.PlayEffect = function( name, scale ) if name then table.insert( pulses, name ) end return play( name, scale ) end
    local function count( label )
        wait( 2.2 ) pulses = {}
        set( "rt", true ) wait( 0.06 ) set( "rt", false ) wait( 0.6 )
        check( label, #pulses == 1 and pulses[1] == "crossbow", table.concat( pulses, "," ) )
    end
    fire( "weapon_crossbow", "rt", "crossbow" )
    check( "crossbow holds one round", ply:GetWeapon( "weapon_crossbow" ):GetMaxClip1() == 1 )
    count( "crossbow pulses once per shot" )
    local weaponMeta, entityMeta = FindMetaTable( "Weapon" ), FindMetaTable( "Entity" )
    local clip1, activity = weaponMeta.Clip1, entityMeta.GetSequenceActivity
    weaponMeta.Clip1 = function() return 1 end count( "crossbow, fire animation alone" ) weaponMeta.Clip1 = clip1
    entityMeta.GetSequenceActivity = function() return -1 end count( "crossbow, ammo count alone" ) entityMeta.GetSequenceActivity = activity
    ConSuite.PlayEffect = play
    fire( "weapon_crowbar", "rt", "swing", -60 )
    fire( "weapon_crowbar", "rt", "melee_hit", 89 )
    fire( "weapon_stunstick", "rt", "stun_hit", 89 )
    fire( "weapon_physcannon", "rt", "gravity_gun", -60 )
    fire( "weapon_bugbait", "rt", "light", -60 )
    fire( "weapon_frag", "rt", "throw", -60, 0.8 ) wait( 2.5 )

    input.SelectWeapon( ply:GetWeapon( "weapon_physcannon" ) ) wait( 1 )
    ply:SetEyeAngles( Angle( 0, yaw, 0 ) )
    for _, kind in ipairs( { "env_explosion", "npc_grenade_frag", "prop_physics" } ) do
        sounds = {} clear() RunConsoleCommand( "consuite_test_boom", kind, "250" ) wait( 1 )
        check( kind .. " nearby rumbles", peakLow > 0.6, result() .. " client sounds: " .. table.concat( sounds, "," ) )
    end
    local near = peakLow
    clear() RunConsoleCommand( "consuite_test_boom", "env_explosion", "900" ) wait( 1 )
    check( "farther is weaker", peakLow > 0.1 and peakLow < near - 0.2, result() )
    clear() RunConsoleCommand( "consuite_test_boom", "env_explosion", "2500" ) wait( 1 )
    check( "out of range is silent", sends == 0, result() )
    check( "motors end at zero", lastLow == 0 and lastHigh == 0 )

    fire( "weapon_rpg", "rt", "rocket", -40, 0.6 ) -- cannot be put away while its rocket flies

    RunConsoleCommand( "consuite_rumble", "0" ) wait( 0.1 ) clear()
    ConSuite.PlayEffect( "explosion" ) wait( 0.7 ) check( "strength 0 turns it off", peakLow == 0 and peakHigh == 0, result() )
    RunConsoleCommand( "consuite_rumble", "1" ) wait( 0.1 ) clear()
    ConSuite.UsingPad = false ConSuite.PlayEffect( "explosion" ) wait( 0.2 )
    check( "silent on keyboard and mouse", sends == 0, result() )
    log( "failures", failures, "focus at end", system.HasFocus() )
end

start( run )
