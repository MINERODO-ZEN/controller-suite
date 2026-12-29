-- Adaptive triggers of the DualSense, by weapon and by the action bound to each trigger.

local OFF, FEEDBACK, WEAPON, VIBRATION = 0, 1, 2, 3

-- Positions are tenths of the trigger's travel, strengths 1-8.
-- click = { start, stop, strength }: resistance that gives way at `stop`; the shot is fired SHOT_AFTER later.
-- hold = { start, strength }: steady resistance.
-- auto = { start, strength, kick, rate }: resistance that gives way at `stop`, then `rate` kicks per second while firing.
-- rise = { kick, seconds }: the kick an auto effect grows to while firing goes on.
local SHOT_AFTER = 1.5
local PROFILES = {
    weapon_pistol = { attack = { click = { 2, 3, 3 } } },
    weapon_357 = { attack = { click = { 2, 5, 7 } } },
    weapon_smg1 = { attack = { auto = { 2, 6, 4, 13 }, stop = 4, rise = { 8, ConSuite.FireRamp.smg } }, attack2 = { click = { 2, 5, 6 } } },
    weapon_ar2 = { attack = { auto = { 2, 7, 4, 10 }, stop = 4, rise = { 8, ConSuite.FireRamp.rifle } }, attack2 = { click = { 2, 6, 8 } } },
    weapon_shotgun = { attack = { click = { 2, 4, 6 } }, attack2 = { click = { 2, 5, 8 } } },
    weapon_crossbow = { attack = { click = { 2, 4, 5 } } },
    weapon_rpg = { attack = { click = { 2, 5, 6 } } },
    weapon_physcannon = { attack = { click = { 2, 3, 5 } }, attack2 = { hold = { 1, 3 } } },
}

-- MW Base guns, by the HL2 effect that fits their ammo.
local MWB_CLICKS = {
    pistol = { 2, 3, 3 }, magnum = { 2, 4, 6 }, smg = { 2, 4, 5 }, rifle = { 2, 4, 5 }, shotgun = { 2, 4, 6 },
    crossbow = { 2, 4, 5 }, rocket = { 2, 5, 6 }, launcher = { 2, 5, 6 },
}
-- { strength, first kick, last kick }. The rate and the time between the kicks come from the gun.
local MWB_AUTOS = {
    pistol = { 4, 3, 6 }, smg = { 6, 4, 8 }, rifle = { 7, 4, 8 },
}
local MWB_AUTO = { 6, 6, 8 }
local MWB_RAMP = 2           -- seconds between first and last kick for guns without a magazine
-- Double action: the hammer follows the trigger through the resistance, and the shot comes at its end.
local MWB_STAGED = { click = { 2, 6, 7 }, staged = true }
local HAMMER_CURVE = 1.6     -- 1 moves the hammer evenly with the trigger, more starts slower and ends faster
local SOUND_FROM = 0.6       -- share of the pull after which the gun plays its trigger sound
local STAGE_FROM = 0.05      -- trigger travel into the resistance that starts the pull

local SIDES = { lt = false, rt = true } -- value: the right one
local sent = {}              -- [button id] = effect the pad has now
local points = {}            -- [button id] = { press, release, travel at which a double action gun fires }
local sentSlot
local firingSince = {}       -- [button id] = time

-- Trigger travel at which the button counts as pressed and as released, or nil for the usual values.
function ConSuite.TriggerPoints( pad, id )
    if pad.slot == sentSlot and points[id] then return points[id][1], points[id][2] end
end

local function strength( value )
    return math.Clamp( math.Round( value * ConSuite.cvars.triggers:GetFloat() ), 1, 8 )
end

-- Rounds in the gun that an attack action fires, whether its trigger is held, and whether it is the right one of a pair.
local function mwbGun( weapon, action )
    if not weapon:IsAkimbo() then return weapon:Clip1(), weapon:HasFlag( "HoldingTrigger" ), false end
    local right = ConSuite.IsRightGun( action )
    return weapon:GetHandClip( right and weapon.AKIMBO_HAND_RIGHT or weapon.AKIMBO_HAND_LEFT ),
        weapon:HasFlag( right and "AkimboRightHeld" or "AkimboLeftHeld" ) and weapon:GetCurrentTask() <= 0, right
end

-- Returns the effect and whether the gun is firing.
local function mwbEffect( weapon, kind, action )
    local akimbo = weapon:IsAkimbo()
    if action ~= "attack" and not ( akimbo and action == "attack2" ) then return end

    local primary, trigger = weapon.Primary, weapon.Trigger or {}
    if not akimbo and weapon:HasFlag( "UsingUnderbarrel" ) then return { click = MWB_CLICKS.launcher } end
    local clip, held = mwbGun( weapon, action )

    if primary.Automatic then
        local auto = MWB_AUTOS[kind] or MWB_AUTO
        local rate = math.Clamp( math.Round( ( primary.RPM or 600 ) / 60 ), 1, 40 )
        return { auto = { 2, auto[1], auto[2], rate }, stop = 4, rise = { auto[3], ConSuite.MwbRamp( weapon ) or MWB_RAMP } }, held and clip ~= 0
    end
    -- Only these guns move their hammer with the trigger.
    if trigger.PressedAnimation and ( trigger.Time or 0 ) > 0 then return MWB_STAGED end
    return { click = MWB_CLICKS[kind] or MWB_CLICKS.rifle }
end

local function chooseEffect( ply, id, state, inMenu )
    -- Kept only while firing goes on, so an empty clip, a reload or another weapon starts the kicks over.
    local since = firingSince[id]
    firingSince[id] = nil
    if inMenu or not ConSuite.UsingPad or not ConSuite.cvars.enabled:GetBool() or ConSuite.cvars.triggers:GetFloat() <= 0
        or not system.HasFocus() or not ply:Alive() or ply:InVehicle() or ConSuite.WheelOpen() then return OFF end
    local weapon = ply:GetActiveWeapon()
    if not IsValid( weapon ) then return OFF end
    local action = GetConVar( "consuite_tap_" .. id ):GetString()
    local profile, mwb = PROFILES[weapon:GetClass()], ConSuite.MwbEffect( weapon )
    local effect, firing
    if mwb then
        effect, firing = mwbEffect( weapon, mwb, action )
    elseif profile and profile[action] then
        effect = profile[action]
        -- The next shot is far off only while reloading or drawing.
        firing = weapon:Clip1() ~= 0 and weapon:GetNextPrimaryFire() - CurTime() < 0.3
    end
    if not effect then return OFF end

    if effect.click then return WEAPON, effect.click[1], effect.click[2], strength( effect.click[3] ), effect.staged end
    if effect.hold then return FEEDBACK, effect.hold[1], strength( effect.hold[2] ), 0 end
    local auto = effect.auto
    if firing and bit.band( state.buttons, ConSuite.ButtonBits[id] ) ~= 0 then
        firingSince[id] = since or RealTime()
        local kick, rise = auto[3], effect.rise
        if rise then kick = kick + ( rise[1] - kick ) * math.min( ( RealTime() - firingSince[id] ) / rise[2], 1 ) end
        return VIBRATION, auto[1], strength( kick ), auto[4]
    end
    return WEAPON, auto[1], effect.stop, strength( auto[2] )
end

local function send( slot, id, mode, a, b, c, staged )
    a, b, c = a or 0, b or 0, c or 0
    local key = mode .. " " .. a .. " " .. b .. " " .. c .. ( staged and " staged" or "" )
    if sent[id] == key then return end
    sent[id] = key
    local ok = consuite.SetTrigger( slot, SIDES[id], mode, a, b, c )
    -- The shot comes after the resistance has given way, and the next one needs the trigger back at its start.
    points[id] = nil
    if not ok or mode ~= WEAPON then return end
    local shot = ( b + SHOT_AFTER ) / 10
    points[id] = staged and { a / 10 + STAGE_FROM, a / 10, shot } or { shot, a / 10 }
end

local broken = {}            -- [button id] = true from the shot of a double action gun until its trigger is let go
local posed = {}             -- [button id] = { viewmodel, sequence name } whose hammer follows the trigger

-- MW Base moves the hammer in an animation that runs on by itself. Here its position comes from the trigger instead.
local function poseHammer( weapon, id, right, share, dry )
    local model = weapon:IsAkimbo() and not right and weapon:GetViewModelLeft() or weapon:GetViewModel()
    if not IsValid( model ) then return end
    local name = weapon:GetTranslatedAnimIndex( weapon.Trigger.PressedAnimation )
    local animation = weapon:GetAnimation( name )
    -- Most guns do not move their hammer when empty.
    if dry and model.m_LastSequenceIndex ~= name then model:PlayAnimation( name, true ) end
    local length = model:SequenceDuration( model:GetSequence() )
    if model.m_LastSequenceIndex ~= name or not animation or length <= 0 then return end
    -- Where the animation is when the gun would fire. At its end the model goes back to idle.
    local cocked = math.min( weapon.Trigger.Time * animation.Fps / 30 / length, 0.9 )
    model:SetPlaybackRate( 0 )
    model:SetCycle( cocked * share ^ HAMMER_CURVE )
    posed[id] = { model, name, animation.Fps / 30 }
end

-- Whether the trigger moves the hammer of this viewmodel now.
function ConSuite.IsHammerPosed( model )
    for _, pose in pairs( posed ) do
        if pose[1] == model then return true end
    end
    return false
end

-- fired: the pull went through, so the animation carries on. Otherwise the hammer goes down again.
local function releaseHammer( id, fired )
    local model, name, rate = unpack( posed[id] or {} )
    posed[id] = nil
    if not IsValid( model ) or model.m_LastSequenceIndex ~= name then return end
    if fired then
        model:SetPlaybackRate( rate )
    elseif IsValid( model:GetOwner() ) then
        model:PlayAnimation( model:GetOwner():GetIdleAnimation(), true )
    end
end

local lightPulls = {}        -- [true for the right gun of a pair] = true

-- Whether the trigger of a double action gun is pulled too little for its sound.
function ConSuite.IsLightPull( right ) return lightPulls[right] or false end

-- Holds back the shot of double action guns until the trigger is through its resistance.
local function updateStages( state )
    local stage = 0
    lightPulls = {}
    for id in pairs( SIDES ) do
        local shot = points[id] and points[id][3]
        local down = bit.band( state.buttons, ConSuite.ButtonBits[id] ) ~= 0
        if not down then broken[id] = nil elseif shot and state[id] >= shot then broken[id] = true end
        if shot and down and not broken[id] then
            local weapon = LocalPlayer():GetActiveWeapon()
            local clip, held, right = mwbGun( weapon, GetConVar( "consuite_tap_" .. id ):GetString() )
            local share = math.Clamp( ( state[id] - points[id][1] ) / ( shot - points[id][1] ), 0, 1 )
            lightPulls[right] = share < SOUND_FROM
            stage = stage + ( lightPulls[right] and 1 or 2 ) * ( right and 3 or 1 )
            poseHammer( weapon, id, right, share, clip == 0 and held )
        elseif posed[id] then
            releaseHammer( id, broken[id] )
        end
    end
    ConSuite.SetTriggerStage( stage )
end

function ConSuite.UpdateTriggers( state, inMenu )
    local pad = ConSuite.GetPad()
    local slot = pad and pad.type == "ps5" and pad.slot or nil
    if slot ~= sentSlot then sent, points, sentSlot = {}, {}, slot end
    if slot then
        for id in pairs( SIDES ) do send( slot, id, chooseEffect( LocalPlayer(), id, state, inMenu ) ) end
    end
    updateStages( state )
end

-- The pad keeps its last effect after the game is gone.
hook.Add( "ShutDown", "ConSuite.Triggers", function()
    if not sentSlot then return end
    for id in pairs( SIDES ) do send( sentSlot, id, OFF ) end
end )
