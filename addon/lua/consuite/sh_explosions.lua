-- Explosions and energy ball hits, taken from their sounds. Most explosion sounds are played by client effects. Energy
-- ball sounds are played by the server, and clients get no hook call for those, so the server forwards them.
-- Gravity gun pickups are known to the server only, too.

local MERGE_TIME = 0.1       -- one event can arrive from both sides

-- The first match counts. Ball sounds have to come before the general one. range: units.
local KINDS = {
    { effect = "ball_explosion", range = 1500, names = { "combineball.explosion", "energy_sing_explosion", "combineball_episodic.explosion" } },
    { effect = "ball_bounce", range = 1000, names = { "combineball.impact", "energy_bounce", "combineball_episodic.impact" } },
    { effect = "ball_kill", range = 1000, names = { "combineball.killimpact" } },
    { effect = "explosion", range = 1500, names = { "expl" } },
}

local function classify( data )
    local name = ( ( data.OriginalSoundName or "" ) .. " " .. ( data.SoundName or "" ) ):lower()
    for index, kind in ipairs( KINDS ) do
        for _, part in ipairs( kind.names ) do
            if name:find( part, 1, true ) then return index end
        end
    end
end

local function soundPos( data )
    if data.Pos then return data.Pos end
    if IsValid( data.Entity ) then return data.Entity:WorldSpaceCenter() end
end

if SERVER then
    util.AddNetworkString( "consuite_explosion" )
    hook.Add( "EntityEmitSound", "ConSuite.Explosions", function( data )
        local index = classify( data )
        local pos = index and soundPos( data )
        if not pos then return end
        local range = KINDS[index].range
        local near = RecipientFilter()
        for _, ply in player.Iterator() do
            if ply:GetPos():DistToSqr( pos ) < range * range then near:AddPlayer( ply ) end
        end
        if near:GetCount() == 0 then return end
        net.Start( "consuite_explosion", true )
        net.WriteUInt( index, 4 )
        net.WriteVector( pos )
        net.Send( near )
    end )

    util.AddNetworkString( "consuite_pickup" )
    hook.Add( "GravGunOnPickedUp", "ConSuite.Pickup", function( ply )
        net.Start( "consuite_pickup", true )
        net.Send( ply )
    end )
    return
end

local lastTime = {}
local function play( index, pos )
    local kind = KINDS[index]
    if not kind or not IsValid( LocalPlayer() ) then return end
    local share = 1 - EyePos():Distance( pos ) / kind.range
    if share <= 0 or RealTime() - ( lastTime[index] or 0 ) < MERGE_TIME then return end
    lastTime[index] = RealTime()
    ConSuite.PlayEffect( kind.effect, share, pos )
end

hook.Add( "EntityEmitSound", "ConSuite.Explosions", function( data )
    local index = classify( data )
    local pos = index and soundPos( data )
    if pos then play( index, pos ) end
end )
net.Receive( "consuite_explosion", function()
    local index = net.ReadUInt( 4 )
    play( index, net.ReadVector() )
end )
net.Receive( "consuite_pickup", function()
    ConSuite.PlayEffect( "gravity_pickup", nil, nil, ConSuite.TriggerForAction and ConSuite.TriggerForAction( "attack2" ) )
end )
