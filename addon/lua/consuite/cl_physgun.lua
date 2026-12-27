-- Physgun controls while a prop is held: L1 rotates with the right stick, R1 does the same with angle snapping,
-- D-pad up and down change the distance. The physgun reads these as Use, Sprint, mouse movement and wheel steps.

local HELD_TIMEOUT = 0.15    -- seconds without a beam before the prop counts as dropped
local BUTTONS = { lb = true, rb = true, up = true, down = true }

local prop, seen = nil, 0
local claimed = {}           -- [button id] = true from a press while holding a prop until its release
local restX, restY, restWheel = 0, 0, 0

-- One wheel step moves the prop by physgun_wheelspeed units and there is no smaller step, so the pad needs a low value.
-- The player's own value is put back as soon as the prop is dropped or the mouse is used. The cookie covers a crash.
local PAD_WHEEL_SPEED = 25
local SETTLE_TIME = 0.25     -- seconds for the new value to reach the server
local WHEEL_COOKIE = "consuite_restore_wheelspeed"
local ownWheelSpeed, wheelReadyAt = nil, 0

local function setPadWheelSpeed( on )
    if on == ( ownWheelSpeed ~= nil ) then return end
    if on then
        local convar = GetConVar( "physgun_wheelspeed" )
        if not convar or convar:GetFloat() == PAD_WHEEL_SPEED then return end
        ownWheelSpeed = convar:GetString()
        cookie.Set( WHEEL_COOKIE, ownWheelSpeed )
        RunConsoleCommand( "physgun_wheelspeed", tostring( PAD_WHEEL_SPEED ) )
        wheelReadyAt = RealTime() + SETTLE_TIME
    else
        RunConsoleCommand( "physgun_wheelspeed", ownWheelSpeed )
        ownWheelSpeed = nil
        cookie.Delete( WHEEL_COOKIE )
    end
end

hook.Add( "InitPostEntity", "ConSuite.WheelSpeed", function()
    local saved, convar = cookie.GetString( WHEEL_COOKIE ), GetConVar( "physgun_wheelspeed" )
    if not saved then return end
    -- Any other value was set by the player since then.
    if convar and convar:GetFloat() == PAD_WHEEL_SPEED then RunConsoleCommand( "physgun_wheelspeed", saved ) end
    cookie.Delete( WHEEL_COOKIE )
end )

-- Commands may no longer run this late, so the cookie stays for the next session.
hook.Add( "ShutDown", "ConSuite.WheelSpeed", function()
    if ownWheelSpeed then RunConsoleCommand( "physgun_wheelspeed", ownWheelSpeed ) end
end )

hook.Add( "DrawPhysgunBeam", "ConSuite.Physgun", function( ply, _, on, target )
    if ply ~= LocalPlayer() or not on or not IsValid( target ) then return end
    prop, seen = target, RealTime()
end )

function ConSuite.HeldProp()
    if not IsValid( prop ) or RealTime() - seen > HELD_TIMEOUT then return end
    local weapon = LocalPlayer():GetActiveWeapon()
    if IsValid( weapon ) and weapon:GetClass() == "weapon_physgun" then return prop end
end

-- Returns true when the physgun uses the press, so that the button's normal action does not run.
function ConSuite.PhysgunButton( id )
    if not BUTTONS[id] or not ConSuite.HeldProp() then return false end
    claimed[id] = true
    return true
end

function ConSuite.UpdatePhysgun( buttons )
    setPadWheelSpeed( ConSuite.UsingPad and ConSuite.cvars.enabled:GetBool() and ConSuite.HeldProp() ~= nil )
    for id in pairs( claimed ) do
        if bit.band( buttons, ConSuite.ButtonBits[id] ) == 0 then claimed[id] = nil end
    end
end

function ConSuite.IsRotatingProp()
    return ( claimed.lb or claimed.rb ) and ConSuite.HeldProp() ~= nil or false
end

local function whole( value )
    return value > 0 and math.floor( value ) or math.ceil( value )
end

-- L1: degrees to turn in this command. Holding the stick near its edge speeds the turn up.
local ROTATE_CURVE = 1.5
local RAMP_START, RAMP_TIME, RAMP_SPEED = 0.8, 0.75, 2.5 -- stick share, seconds, times the base speed
local ramp = 0

local function freeTurn( state, dt )
    local x, y, magnitude = ConSuite.ShapeStick( state.rx, state.ry, ConSuite.cvars.deadzone_right:GetFloat(), ROTATE_CURVE )
    ramp = magnitude >= RAMP_START and math.min( ramp + dt / RAMP_TIME, 1 ) or 0
    local speed = ConSuite.cvars.rotate_speed:GetFloat() * Lerp( ramp, 1, RAMP_SPEED ) * dt
    return x * speed, y * speed
end

-- R1: the physgun rounds the angle to the nearest snap step on every command, so smaller turns are lost.
-- One push of the stick turns one whole step around the axis pushed hardest; holding it repeats.
local SNAP_PUSH, SNAP_RELEASE = 0.5, 0.35
local SNAP_DELAY, SNAP_INTERVAL = 0.35, 0.18
local snapHeld, snapAt = false, 0

local function snapTurn( state )
    local x, y = state.rx, state.ry
    local push = math.max( math.abs( x ), math.abs( y ) )
    if push < ( snapHeld and SNAP_RELEASE or SNAP_PUSH ) then
        snapHeld = false
        return 0, 0
    end
    if snapHeld and RealTime() < snapAt then return 0, 0 end
    snapAt = RealTime() + ( snapHeld and SNAP_INTERVAL or SNAP_DELAY )
    snapHeld = true

    local convar = GetConVar( "gm_snapangles" )
    local step = convar and convar:GetFloat() or 45
    if math.abs( x ) >= math.abs( y ) then return x > 0 and step or -step, 0 end
    return 0, y > 0 and step or -step
end

-- Changes the command and returns the keys to send with it. Only real commands reach the physgun.
function ConSuite.ApplyPhysgun( cmd, state, keys, isRealCommand )
    if not ConSuite.HeldProp() then
        restX, restY, restWheel = 0, 0, 0
        return keys
    end
    local dt = engine.TickInterval()

    if ConSuite.IsRotatingProp() then
        keys = bit.bor( bit.band( keys, bit.bnot( IN_SPEED ) ), IN_USE )
        if claimed.rb then keys = bit.bor( keys, IN_SPEED ) end
        if isRealCommand then
            local dx, dy
            if claimed.rb then dx, dy = snapTurn( state ) else dx, dy = freeTurn( state, dt ) end
            local sensitivity = GetConVar( "physgun_rotation_sensitivity" )
            local scale = 1 / math.max( sensitivity and sensitivity:GetFloat() or 0.05, 0.001 )
            restX, restY = restX + dx * scale, restY + dy * scale
            local mx, my = whole( restX ), whole( restY )
            restX, restY = restX - mx, restY - my
            cmd:SetMouseX( mx )
            cmd:SetMouseY( my )
        end
    else
        restX, restY, ramp, snapHeld = 0, 0, 0, false
    end

    local direction = ( claimed.up and 1 or 0 ) - ( claimed.down and 1 or 0 )
    if direction == 0 or RealTime() < wheelReadyAt then
        restWheel = 0
    elseif isRealCommand then
        if restWheel == 0 then restWheel = direction end -- the first step comes at once
        restWheel = restWheel + direction * ConSuite.cvars.prop_distance_speed:GetFloat() * dt
        local steps = whole( restWheel )
        restWheel = restWheel - steps
        if steps ~= 0 then cmd:SetMouseWheel( steps ) end
    end
    return keys
end
