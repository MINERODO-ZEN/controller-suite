-- Analog noclip. The engine keeps only the sign of forward and side speed there, which turns any tilt into a full
-- diagonal at full speed. Runs in both realms so that prediction agrees.

local FULL_SPEED = 10000

hook.Add( "SetupMove", "ConSuite.Noclip", function( ply, mv, cmd )
    ply.ConSuiteNoclip = nil
    if ply:GetMoveType() ~= MOVETYPE_NOCLIP or ply:InVehicle() then return end

    local forward, side = mv:GetForwardSpeed(), mv:GetSideSpeed()
    local length = math.sqrt( forward * forward + side * side )
    if length == 0 then return end

    -- Keyboard directions already work and are left alone.
    if forward ~= 0 and side ~= 0 and math.abs( forward ) ~= math.abs( side ) then
        local view = mv:GetMoveAngles()
        mv:SetMoveAngles( ( view:Forward() * forward + view:Right() * side ):Angle() )
        mv:SetForwardSpeed( FULL_SPEED )
        mv:SetSideSpeed( 0 )
    end

    -- cl_move.lua sends the max speed times the stick position for a partly pushed stick.
    local share = length / ply:GetMaxSpeed()
    if share < 0.99 then ply.ConSuiteNoclip = { origin = mv:GetOrigin(), share = share } end
end )

-- The engine has moved the player at full speed by now.
hook.Add( "FinishMove", "ConSuite.Noclip", function( ply, mv )
    local data = ply.ConSuiteNoclip
    if not data then return end
    ply.ConSuiteNoclip = nil
    mv:SetOrigin( LerpVector( data.share, data.origin, mv:GetOrigin() ) )
    mv:SetVelocity( mv:GetVelocity() * data.share )
end )
