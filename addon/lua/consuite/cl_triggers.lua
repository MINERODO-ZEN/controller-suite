-- Trigger feedback: adaptive triggers of the DualSense and impulse triggers of Xbox pads,
-- by weapon and by the action bound to each trigger.

local OFF, FEEDBACK, WEAPON, VIBRATION = 0, 1, 2, 3

-- Positions are tenths of the trigger's travel, strengths 1-8.
-- click = { start, stop, strength }: resistance that gives way at `stop`; the shot is fired SHOT_AFTER later.
-- hold = { start, strength }: steady resistance.
-- auto = { start, strength, kick, rate }: steady resistance, and `rate` kicks per second while firing.
-- rise = { kick, seconds }: the kick an auto effect grows to while firing goes on.
local SHOT_AFTER = 1.5
local PROFILES = {
    weapon_pistol = { attack = { click = { 2, 3, 3 } } },
    weapon_357 = { attack = { click = { 2, 5, 7 } } },
    weapon_smg1 = { attack = { auto = { 2, 2, 2, 13 }, rise = { 8, ConSuite.FireRamp.smg } }, attack2 = { click = { 2, 5, 6 }, ammo = "secondary" } },
    weapon_ar2 = { attack = { auto = { 2, 3, 2, 10 }, rise = { 8, ConSuite.FireRamp.rifle } }, attack2 = { click = { 2, 6, 8 }, ammo = "secondary" } },
    weapon_shotgun = { attack = { click = { 2, 4, 6 } }, attack2 = { click = { 2, 5, 8 } } },
    weapon_crossbow = { attack = { click = { 2, 4, 5 } } },
    weapon_rpg = { attack = { click = { 2, 5, 6 } } },
    weapon_physcannon = { attack = { click = { 2, 3, 5 } }, attack2 = { hold = { 1, 3 } } },
}

local SIDES = { lt = false, rt = true } -- value: the right one
local sent = {}              -- [button id] = effect the pad has now
local points = {}            -- [button id] = { press, release }
local sentSlot
local firingSince = {}       -- [button id] = time

-- Impulse triggers of Xbox One and Series pads: one motor in each trigger, strength 0..1.
-- The motors are kept alive with a duration, so they stop by themselves if updates stop.
local PULSE_REFRESH_MS = 150
local PULSE_INTERVAL = 0.025
local PULSE_MIN, PULSE_MAX = 0.04, 1
local LOW_AMMO_BOOST = 0.6  -- up to +60% motor strength as the clip empties
local CLICK_SHARE = 0.6     -- share of the resistance feel used before the shot kick
local BURST_GAP = 0.35
local pulses = { lt = {}, rt = {} }
local pulseBurst = { lt = { last = 0, start = 0 }, rt = { last = 0, start = 0 } }
local impulseSlot, impulseLeft, impulseRight, nextImpulseSend
local impulseError

local function supportsImpulse( pad )
    return pad ~= nil and consuite ~= nil and consuite.RumbleTriggers ~= nil and pad.trigger_rumble == true
end

-- Trigger travel at which the button counts as pressed and as released, or nil for the usual values.
function ConSuite.TriggerPoints( pad, id )
    if pad.slot == sentSlot and points[id] then return points[id][1], points[id][2] end
end

local function hasAmmo( ply, weapon, kind )
    if kind ~= "secondary" and weapon:Clip1() >= 0 then return weapon:Clip1() > 0 end
    local ammo = kind == "secondary" and weapon:GetSecondaryAmmoType() or weapon:GetPrimaryAmmoType()
    return ammo < 0 or ply:GetAmmoCount( ammo ) > 0
end

local function ammoScale( weapon, effect )
    if not IsValid( weapon ) or ( effect and effect.ammo == "secondary" ) then return 1 end
    local clip, maxClip = weapon:Clip1(), weapon:GetMaxClip1()
    if clip < 0 or maxClip <= 1 then return 1 end
    return 1 + ( 1 - math.Clamp( clip / maxClip, 0, 1 ) ) * LOW_AMMO_BOOST
end

local function profileEffect( weapon, id )
    local profile = IsValid( weapon ) and PROFILES[weapon:GetClass()]
    return profile and profile[GetConVar( "consuite_tap_" .. id ):GetString()]
end

local function strength( value )
    return math.Clamp( math.Round( value * ConSuite.cvars.triggers:GetFloat() ), 1, 8 )
end

local function chooseEffect( ply, id, state, inMenu )
    if inMenu or not ConSuite.UsingPad or not ConSuite.cvars.enabled:GetBool() or ConSuite.cvars.triggers:GetFloat() <= 0
        or not system.HasFocus() or not ply:Alive() or ply:InVehicle() or ConSuite.WheelOpen() then return OFF end
    local weapon = ply:GetActiveWeapon()
    local effect = profileEffect( weapon, id )
    -- An empty weapon leaves the trigger loose.
    if not effect or not hasAmmo( ply, weapon, effect.ammo ) then return OFF end

    if effect.click then return WEAPON, effect.click[1], effect.click[2], strength( effect.click[3] ) end
    if effect.hold then return FEEDBACK, effect.hold[1], strength( effect.hold[2] ), 0 end
    local auto = effect.auto
    -- The next shot is far off only while reloading or drawing.
    local firing = bit.band( state.buttons, ConSuite.ButtonBits[id] ) ~= 0 and weapon:GetNextPrimaryFire() - CurTime() < 0.3
    if firing then
        firingSince[id] = firingSince[id] or RealTime()
        local kick, rise = auto[3], effect.rise
        if rise then kick = kick + ( rise[1] - kick ) * math.min( ( RealTime() - firingSince[id] ) / rise[2], 1 ) end
        return VIBRATION, auto[1], strength( kick ), auto[4]
    end
    firingSince[id] = nil
    return FEEDBACK, auto[1], strength( auto[2] ), 0
end

local function send( slot, id, mode, a, b, c )
    a, b, c = a or 0, b or 0, c or 0
    local key = mode .. " " .. a .. " " .. b .. " " .. c
    if sent[id] == key then return end
    sent[id] = key
    local ok = consuite.SetTrigger( slot, SIDES[id], mode, a, b, c )
    -- The shot comes after the resistance has given way, and the next one needs the trigger back at its start.
    points[id] = ok and mode == WEAPON and { ( b + SHOT_AFTER ) / 10, a / 10 } or nil
end

local function setSentSlot( slot )
    if slot == sentSlot then return end
    if sentSlot then
        for id in pairs( SIDES ) do consuite.SetTrigger( sentSlot, SIDES[id], OFF, 0, 0, 0 ) end
    end
    sent, points, sentSlot = {}, {}, slot
end

local function shotStrength( id, amount, weapon )
    local effect = profileEffect( weapon, id )
    if not effect then return amount end
    local now = RealTime()
    if effect.click then
        amount = math.max( amount, effect.click[3] / 8 )
    elseif effect.auto then
        local burst = pulseBurst[id]
        if burst.weapon ~= weapon or now - burst.last > BURST_GAP or now < burst.last then
            burst.weapon, burst.start = weapon, now
        end
        burst.last = now
        local kick, rise = effect.auto[3], effect.rise
        if rise then kick = kick + ( rise[1] - kick ) * math.min( ( now - burst.start ) / rise[2], 1 ) end
        amount = math.max( amount, kick / 8 )
    elseif effect.hold then
        amount = math.max( amount, effect.hold[2] / 8 )
    end
    return amount * ammoScale( weapon, effect )
end

-- Queue a trigger motor pulse: side "lt", "rt" or "both"; amount and duration in seconds.
-- With fromShot, use the active weapon's profile and remaining clip.
function ConSuite.PulseTrigger( side, amount, duration, fromShot )
    if not supportsImpulse( ConSuite.GetPad() ) then return end
    if not ConSuite.cvars.enabled:GetBool() or ConSuite.cvars.trigger_rumble:GetFloat() <= 0
        or ConSuite.cvars.feedback:GetInt() == 0 then return end
    amount = math.Clamp( tonumber( amount ) or 0, 0, PULSE_MAX )
    duration = math.Clamp( tonumber( duration ) or 0.12, PULSE_MIN, 1 )
    if amount <= 0 then return end

    local ply = LocalPlayer()
    local weapon = fromShot and IsValid( ply ) and ply:GetActiveWeapon() or nil
    local start = RealTime()
    local function add( id )
        local value = amount
        if fromShot then value = shotStrength( id, value, weapon ) end
        local list = pulses[id]
        list[#list + 1] = { strength = value, start = start, stop = start + duration }
    end
    if side == "both" or side == "lt" or side == "left" then add( "lt" ) end
    if side == "both" or side == "rt" or side == "right" then add( "rt" ) end
end

function ConSuite.ImpulseStatus()
    if not consuite or not consuite.RumbleTriggers then return "Impulse triggers need a newer module." end
    local pad = ConSuite.GetPad()
    if not pad then return "Connect an Xbox One or Series pad." end
    if not supportsImpulse( pad ) then return "This pad has no impulse triggers." end
    if not ConSuite.cvars.enabled:GetBool() then return "Controller input is off." end
    if ConSuite.cvars.trigger_rumble:GetFloat() <= 0 then return "Impulse triggers are off." end
    if impulseError and impulseError ~= "" then return "Impulse trigger error: " .. impulseError end
    return "Impulse triggers ready."
end

local function pulseLevel( list, now )
    local level = 0
    for i = #list, 1, -1 do
        local item = list[i]
        if now >= item.stop then
            table.remove( list, i )
        else
            level = math.max( level, item.strength * ( item.stop - now ) / ( item.stop - item.start ) )
        end
    end
    return level
end

-- Motor feedback that mirrors the adaptive trigger profiles: pre-shot resistance buzz, steady hold, or auto base.
local function profileLevel( ply, id, state, inMenu )
    if inMenu or not ConSuite.UsingPad or not ConSuite.cvars.enabled:GetBool() or ConSuite.cvars.trigger_rumble:GetFloat() <= 0
        or ConSuite.cvars.feedback:GetInt() == 0 or not system.HasFocus() or not ply:Alive() or ply:InVehicle()
        or ConSuite.WheelOpen() then return 0 end
    local weapon = ply:GetActiveWeapon()
    local effect = profileEffect( weapon, id )
    if not effect or not hasAmmo( ply, weapon, effect.ammo ) then return 0 end

    local travel, level = state[id] or 0, 0
    if effect.click then
        local start, stop = effect.click[1] / 10, effect.click[2] / 10
        if travel > start and travel < stop then
            level = math.Clamp( ( travel - start ) / ( stop - start ), 0, 1 ) * ( effect.click[3] / 8 ) * CLICK_SHARE
        end
    elseif effect.hold then
        if travel > effect.hold[1] / 10 then level = effect.hold[2] / 8 end
    elseif effect.auto then
        if travel > effect.auto[1] / 10 then level = effect.auto[2] / 8 end
    end
    return level * ammoScale( weapon, effect )
end

local function clearImpulse()
    if impulseSlot and consuite.RumbleTriggers then consuite.RumbleTriggers( impulseSlot, 0, 0, 0 ) end
    pulses.lt, pulses.rt = {}, {}
    for _, burst in pairs( pulseBurst ) do burst.weapon, burst.last, burst.start = nil, 0, 0 end
    impulseSlot, impulseLeft, impulseRight, nextImpulseSend = nil, 0, 0, 0
end

local function sendImpulse( slot, left, right )
    left, right = math.Clamp( left, 0, PULSE_MAX ), math.Clamp( right, 0, PULSE_MAX )
    if slot ~= impulseSlot then
        if impulseSlot and consuite.RumbleTriggers then consuite.RumbleTriggers( impulseSlot, 0, 0, 0 ) end
        impulseSlot, impulseLeft, impulseRight, nextImpulseSend = slot, 0, 0, 0
    end
    local now = RealTime()
    local active = left > 0 or right > 0
    local changed = math.abs( left - impulseLeft ) > 0.01 or math.abs( right - impulseRight ) > 0.01
    if active and now < nextImpulseSend then return end
    if not changed and not active then return end
    local ok, err = consuite.RumbleTriggers( slot, left, right, active and PULSE_REFRESH_MS or 0 )
    impulseLeft, impulseRight, nextImpulseSend = left, right, now + PULSE_INTERVAL
    if ok then
        if active then impulseError = nil end
    elseif active then
        impulseError = err ~= "" and err or "RumbleTriggers failed"
    end
end

local function updateImpulse( pad, state, inMenu )
    if not supportsImpulse( pad ) or not ConSuite.cvars.enabled:GetBool() or ConSuite.cvars.trigger_rumble:GetFloat() <= 0
        or ConSuite.cvars.feedback:GetInt() == 0 or not system.HasFocus() then
        if impulseSlot or #pulses.lt > 0 or #pulses.rt > 0 then clearImpulse() end
        return
    end
    local now, scale = RealTime(), ConSuite.cvars.trigger_rumble:GetFloat()
    local left, right = pulseLevel( pulses.lt, now ), pulseLevel( pulses.rt, now )
    local ply = LocalPlayer()
    if IsValid( ply ) then
        left = math.max( left, profileLevel( ply, "lt", state, inMenu ) )
        right = math.max( right, profileLevel( ply, "rt", state, inMenu ) )
    end
    sendImpulse( pad.slot, left * scale, right * scale )
end

function ConSuite.UpdateTriggers( state, inMenu )
    local pad = ConSuite.GetPad()
    local slot = pad and pad.type == "ps5" and pad.slot or nil
    setSentSlot( slot )
    if slot then
        local ply = LocalPlayer()
        for id in pairs( SIDES ) do send( slot, id, chooseEffect( ply, id, state, inMenu ) ) end
    end
    updateImpulse( pad, state, inMenu )
end

-- The pad keeps its last effect after the game is gone.
hook.Add( "ShutDown", "ConSuite.Triggers", function()
    if sentSlot then for id in pairs( SIDES ) do send( sentSlot, id, OFF ) end end
    clearImpulse()
end )
